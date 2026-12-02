extends Node
# Original procedural PCM loops; native Godot mixing, no per-sample render loop.
const RATE := 16000
const RecordedMotor=preload("res://assets/audio/engine-recording.wav")
const RECORDING_FREQUENCY := 42.8
static var cache := {}
var car: VehicleBody3D
var engine_volume := 1.0
var road_volume := 1.0
var effects_volume := 1.0
var layers: Array[AudioStreamPlayer] = []
var references := PackedFloat32Array()
var noises := {}
var starter: AudioStreamPlayer
var recorded_motor: AudioStreamPlayer
var lifecycle: AudioStreamPlayer
var ignition: AudioStreamPlayer
var last_ignition := 0
var last_stall := 0
var last_shutdown := 0
var frequency := 0.0
var audible_rpm := 800.0
var engine_mix := 0.0
# Boost perceived engine loudness while limiting peaks from simultaneous layers.
const ENGINE_GAIN = 3.2
const MASTER_HEADROOM = 0.96
var layer_weights := PackedFloat32Array()
func _ready() -> void:
	# A dedicated bus controls the sum of layers and transient sounds.
	if AudioServer.get_bus_index("AZ Vehicle")<0:
		AudioServer.add_bus()
		var bus := AudioServer.bus_count-1
		AudioServer.set_bus_name(bus,"AZ Vehicle")
		var filter := AudioEffectLowPassFilter.new()
		filter.cutoff_hz=4200
		filter.resonance=0.5
		AudioServer.add_bus_effect(bus,filter)
		var compressor := AudioEffectCompressor.new()
		compressor.threshold=-5
		compressor.ratio=8
		compressor.attack_us=100
		compressor.release_ms=90
		AudioServer.add_bus_effect(bus,compressor)
	references=car.transmission.config.audio_references
	layer_weights.resize(references.size())
	for i in range(references.size()):
		layers.append(_player(_stream("engine"+str(i),references[i]*car.transmission.config.engine_cylinders/120.0,1.5,true)))
	for kind in ["rolling","loose","wind","horn"]:
		noises[kind]=_player(_stream(kind,0,1.5,true))
	var recording := RecordedMotor.duplicate() as AudioStreamWAV
	recording.loop_mode=AudioStreamWAV.LOOP_FORWARD
	recording.loop_end=recording.data.size()/2
	recorded_motor=_player(recording)
	starter=_player(_stream("starter",0,1.5,true))
	lifecycle=_player(_stream("stall",0,0.4,false),false)
	ignition=_player(_stream("ignition",0,0.10,false),false)
	last_ignition=car.transmission.engine.ignition_serial
	last_stall=car.transmission.engine.stall_serial
	last_shutdown=car.transmission.engine.shutdown_serial
func _player(stream: AudioStreamWAV,looping: bool = true) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream=stream
	p.bus="AZ Vehicle"
	p.volume_db=-80
	add_child(p)
	if looping: p.play()
	return p
static func _stream(kind: String,hz: float,duration: float,looping: bool) -> AudioStreamWAV:
	var key := kind+str(hz)+str(duration)
	if cache.has(key): return cache[key]
	var bytes := PackedByteArray()
	var frames := roundi(duration*RATE)
	bytes.resize(frames*2)
	var rng := RandomNumberGenerator.new()
	rng.seed=32003
	var filtered := 0.0
	for i in range(frames):
		var time := float(i)/RATE
		var phase := TAU*(roundf(hz*duration)/duration if looping else hz)*time
		var n := rng.randf_range(-1,1)
		filtered=lerpf(filtered,n,0.14 if kind!="wind" else 0.025)
		var v := 0.0
		if kind.begins_with("engine"):
			var index := int(kind.trim_prefix("engine"))
			var pulse := phase + 0.13*sin(phase*2.0-0.45)
			var exhaust := sin(pulse-0.35)*0.16 + sin(pulse*2.0+0.32)*0.063
			var intake := sin(phase*3.0+0.72)*0.031 + sin(phase*4.0-0.6)*(0.008+index*0.009)
			var vibration := sin(phase*5.0+1.1)*0.009 + sin(phase*7.0)*index*0.004
			v=exhaust+intake+vibration
		elif kind=="horn": v=(sin(TAU*440*time)+sin(TAU*554*time))*0.16
		elif kind=="impact": v=(filtered*0.82+sin(TAU*(72.0*time-88.0*time*time))*0.48)*exp(-time*19.0)
		elif kind=="starter": v=sin(TAU*45*time)*0.1+sin(TAU*130*time)*0.08+filtered*0.12
		elif kind=="loose": v=filtered*0.41 + n*0.048
		elif kind=="rolling": v=filtered*0.31
		elif kind=="wind": v=filtered*0.41
		elif kind.begins_with("step_"):
			var soft := kind=="step_soft"
			var envelope := minf(1.0,time*230.0)*exp(-time*(38.0 if soft else 56.0))
			v=(filtered*(0.44 if soft else 0.96)+sin(TAU*(58.0 if soft else 116.0)*time)*0.19)*envelope
		elif kind=="ignition": v=filtered*0.5*exp(-time*45)
		elif kind=="stall" or kind=="shutdown": v=sin(TAU*(40*time-30*time*time))*0.25*exp(-time*8)+filtered*0.08
		else: v=filtered*0.5
		# Noise loops have short edge fades; the harmonic engine loops have
		# integer cycle counts and are inherently continuous at their seam.
		if not kind.begins_with("engine"):
			v*=minf(1,minf(float(i)/80,float(frames-1-i)/80))
		var sample := roundi(clampf(v,-1,1)*32767)
		bytes[i*2]=sample&255
		bytes[i*2+1]=(sample>>8)&255
	var stream := AudioStreamWAV.new()
	stream.format=AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate=RATE
	stream.data=bytes
	if looping:
		stream.loop_mode=AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin=0
		stream.loop_end=frames
	cache[key]=stream
	return stream
func _volume(p: AudioStreamPlayer,target: float,delta: float,rate: float = 14.0) -> void:
	target=clampf(target*MASTER_HEADROOM,0.0,0.92) # Keep individual layers below full scale.
	var gain := db_to_linear(p.volume_db)
	gain=lerpf(gain,target,1-exp(-delta*rate))
	p.volume_db=linear_to_db(maxf(0.00001,gain))
	if target>0.0001 and not p.playing: p.play()
	elif target==0 and gain<0.0001 and p.playing: p.stop()
func _process(delta: float) -> void:
	if not is_instance_valid(car): return
	var t = car.transmission
	var e = t.engine
	if e.ignition_serial!=last_ignition:
		ignition.volume_db=-10+linear_to_db(maxf(0.00001,effects_volume))
		ignition.play()
	audible_rpm=lerpf(audible_rpm,maxf(100,e.rpm),1-exp(-delta*8))
	frequency=audible_rpm*car.transmission.config.engine_cylinders/120.0
	var load := clampf(absf(e.load),0,1)
	engine_mix=(0.60+load*0.28+e.throttle*0.12) if e.running else 0.0
	if e.ignition_cut and not t.fixed_drive: engine_mix*=0.06
	var recorded_weight := 0.38*(1.0-smoothstep(125.0,173.0,frequency)) if t.fixed_drive else 0.0
	recorded_motor.pitch_scale=clampf(frequency/RECORDING_FREQUENCY,0.25,4.0)
	_volume(recorded_motor,recorded_weight*engine_mix*engine_volume,delta)
	for i in range(layers.size()):
		var weight := 0.0
		if i==0 and audible_rpm<=references[0]: weight=1
		elif i==layers.size()-1 and audible_rpm>=references[i]: weight=1
		elif audible_rpm>=references[i] and i+1<layers.size(): weight=1-clampf((audible_rpm-references[i])/(references[i+1]-references[i]),0,1)
		elif i>0 and audible_rpm<=references[i]: weight=clampf((audible_rpm-references[i-1])/(references[i]-references[i-1]),0,1)
		layer_weights[i]=weight
		layers[i].pitch_scale=clampf(audible_rpm/references[i],0.25,4)
		_volume(layers[i],weight*engine_mix*ENGINE_GAIN*engine_volume*(1.0-recorded_weight),delta)
	_volume(starter,0.75*engine_volume if e.state==1 else 0.0,delta)
	starter.pitch_scale=clampf(maxf(150,e.rpm)/400,0.5,1.7)
	if e.stall_serial!=last_stall or e.shutdown_serial!=last_shutdown:
		var stalled: bool=e.stall_serial!=last_stall
		last_stall=e.stall_serial
		last_shutdown=e.shutdown_serial
		lifecycle.stream=_stream("stall" if stalled else "shutdown",0,0.4,false)
		lifecycle.volume_db=-6+linear_to_db(maxf(0.00001,effects_volume))
		lifecycle.play()
	last_ignition=e.ignition_serial
	var speed := car.linear_velocity.length()
	var road := clampf(speed/45,0,1) if car.wheel_physics.grounded else 0.0
	var loose_contacts := 0
	for wheel: VehicleWheel3D in car.wheels:
		var surface := wheel.get_contact_body() if wheel.is_in_contact() else null
		if is_instance_valid(surface) and surface.get_meta("surface","") in ["grass","sand"]:
			loose_contacts+=1
	var loose := float(loose_contacts)/4.0
	_volume(noises.rolling,road*0.27*(1.0-loose*0.7)*road_volume,delta)
	_volume(noises.loose,road*0.38*loose*road_volume,delta)
	noises.rolling.pitch_scale=clampf(speed/16,0.5,2.0)
	_volume(noises.wind,pow(clampf(speed/65,0,1),1.7)*0.10*road_volume,delta)
	_volume(noises.horn,0.8*effects_volume if car.horn>0 and car.controls_enabled else 0.0,delta,25)
