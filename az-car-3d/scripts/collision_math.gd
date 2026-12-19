extends RefCounted
# Swept horizontal vehicle footprint; rejects stationary contacts and distant vertical separation.
static func swept_hit(point: Vector3,previous: Vector3,current: Vector3,forward: Vector3,half_width: float,half_length: float) -> bool:
	if absf(point.y-current.y)>2.0: return false
	var f:=Vector3(forward.x,0,forward.z).normalized()
	if f.length_squared()<0.5: return false
	var right:=Vector3(f.z,0,-f.x)
	var p:=point-current
	var a:=previous-current
	var local_p:=Vector2(p.dot(right),p.dot(f))
	var local_a:=Vector2(a.dot(right),a.dot(f))
	var motion:=local_a.length()
	if motion>15.0: return false
	# Segment against expanded oriented vehicle rectangle in local coordinates.
	var lo:=0.0
	var hi:=1.0
	var extent:=Vector2(half_width+0.25,half_length+0.25)
	for axis in range(2):
		var start:=local_p[axis]-local_a[axis]
		var change:=local_a[axis]
		if absf(change)<0.0001:
			if absf(start)>extent[axis]: return false
		else:
			var t1:=(-extent[axis]-start)/change
			var t2:=(extent[axis]-start)/change
			lo=maxf(lo,minf(t1,t2))
			hi=minf(hi,maxf(t1,t2))
			if lo>hi: return false
	return true

static func launch_velocity(velocity: Vector3) -> Vector3:
	var flat:=Vector3(velocity.x,0,velocity.z)
	var speed:=flat.length()
	if speed<0.01: return Vector3.ZERO
	return flat.normalized()*minf(speed*0.46,14.0)+Vector3.UP*clampf(speed*0.15,0.8,4.8)
