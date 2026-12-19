extends Node2D
signal changed(value: Vector2)
const RADIUS:=68.0
const TRAVEL:=48.0
const DEADZONE:=0.13
var finger:=-1
var knob:=Vector2.ZERO
var value:=Vector2.ZERO
func begin(point: Vector2,index: int) -> bool:
	if finger!=-1 or not is_visible_in_tree() or point.length()>RADIUS+12: return false
	finger=index
	drag_to(point)
	return true
func drag_to(point: Vector2) -> void:
	knob=point.limit_length(TRAVEL)
	var raw:=knob/TRAVEL
	var strength:=raw.length()
	value=raw.normalized()*clampf((strength-DEADZONE)/(1.0-DEADZONE),0.0,1.0) if strength>DEADZONE else Vector2.ZERO
	changed.emit(value)
	queue_redraw()
func cancel() -> void:
	finger=-1
	knob=Vector2.ZERO
	value=Vector2.ZERO
	changed.emit(value)
	queue_redraw()
func _input(event: InputEvent) -> void:
	if not is_visible_in_tree(): return
	var inverse:=get_global_transform_with_canvas().affine_inverse()
	if event is InputEventScreenTouch:
		if event.pressed:
			if begin(inverse*event.position,event.index): get_viewport().set_input_as_handled()
		elif event.index==finger:
			cancel()
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and event.index==finger:
		drag_to(inverse*event.position)
		get_viewport().set_input_as_handled()
func _notification(what: int) -> void:
	if what==NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree(): cancel()
	elif what in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_APPLICATION_PAUSED]: cancel()
func _draw() -> void:
	draw_circle(Vector2.ZERO,RADIUS,Color(0.025,0.06,0.085,0.50))
	draw_arc(Vector2.ZERO,RADIUS,0,TAU,64,Color(0.82,0.9,0.96,0.55),2.5,true)
	draw_circle(knob,24,Color(0.70,0.83,0.90,0.72))
	draw_arc(knob,24,0,TAU,48,Color(0.94,0.98,1.0,0.9),2,true)
