extends RefCounted
## Read the same two animation frames as people.gdshader, only for a target
## or walkers intersecting the narrow corridor between the eye and the target.
const Crowd := preload("res://crowd.gd")
var crowd: Crowd
var palette: Image

func _init(people: Crowd) -> void:
	crowd = people
	palette = crowd.shared_material.get_shader_parameter("walk").get_image()

func _bone(row: int, bone: int, p: Vector3) -> Vector3:
	var v := Vector4(p.x,p.y,p.z,1.0)
	var a := palette.get_pixel(bone*3,row)
	var b := palette.get_pixel(bone*3+1,row)
	var c := palette.get_pixel(bone*3+2,row)
	return Vector3(Vector4(a.r,a.g,a.b,a.a).dot(v),Vector4(b.r,b.g,b.b,b.a).dot(v),Vector4(c.r,c.g,c.b,c.a).dot(v))

func _pose(npc: Dictionary, bone: int, p: Vector3) -> Vector3:
	var gait: Color = npc.gait
	var phase := fposmod(crowd.walk_time*gait.g + gait.r,1.0)*32.0
	var first := int(npc.type)*32
	var a := _bone(first+int(phase),bone,p)
	var b := _bone(first+(int(phase)+1)%32,bone,p)
	var point := a.lerp(b,phase-int(phase))*Vector3(-1,1,-1)
	var posture := gait.b-0.5
	point.z += posture*0.062*maxf(0.0,point.y-0.92)
	point.x += posture*0.018*sin(phase*0.19635)*smoothstep(0.15,1.3,point.y)
	return point

static func _transform(npc: Dictionary) -> Transform3D:
	var rot := Basis(Vector3.UP,npc.yaw).scaled_local(Vector3(npc.wide,npc.tall,npc.wide))
	return Transform3D(rot, Vector3(npc.render_pos.x,npc.floor_y,npc.render_pos.y))

func head_position(npc: Dictionary) -> Vector3:
	var height := crowd.batches[npc.type].mesh.get_aabb().end.y
	return _transform(npc) * _pose(npc,2,Vector3(0,height,0.05))

func body_center(npc: Dictionary) -> Vector3:
	return _transform(npc) * _pose(npc,1,Vector3(0,1.13,0.0))

func body_feet(npc: Dictionary) -> Vector3:
	return Vector3(npc.render_pos.x,npc.floor_y+0.06,npc.render_pos.y)

func abdomen(npc: Dictionary) -> Vector3:
	# Navel in the sports mesh (spine and pelvis weights from UV2).
	var p := Vector3(0,1.073,0.154)
	return _transform(npc) * _pose(npc,0,p).lerp(_pose(npc,1,p),226.0/255.0)

static func faded(npc: Dictionary, eye: Vector3) -> bool:
	var pos: Vector2 = npc.render_pos
	return pos.distance_squared_to(Vector2(eye.x,eye.z)) <= pow(Crowd.FADE_START*npc.wide,2)

static func _capsule(from: Vector3, to: Vector3, a: Vector3, b: Vector3, radius: float) -> bool:
	var pair := Geometry3D.get_closest_points_between_segments(from,to,a,b)
	return pair[0].distance_squared_to(pair[1]) <= radius*radius

func _intersects(npc: Dictionary, eye: Vector3, goal: Vector3) -> bool:
	# Test in unscaled model space. Separate the arms from the torso so a
	# narrow gap remains visible when a pedestrian swings an arm forward.
	var inv := _transform(npc).affine_inverse()
	var a := inv*eye
	var b := inv*goal
	var waist := _pose(npc,0,Vector3(0,0.91,0.02))
	var chest := _pose(npc,1,Vector3(0,1.32,0.025))
	if _capsule(a,b,waist,chest,0.155):
		return true
	var head := _pose(npc,2,Vector3(0,1.65,0.05))
	if _capsule(a,b,chest,head,0.105):
		return true
	for side in [1,-1]:
		var arm := 6 if side == 1 else 12
		var shoulder := _pose(npc,arm,Vector3(side*0.19,1.40,0.03))
		var elbow := _pose(npc,arm,Vector3(side*0.24,1.16,0.025))
		var hand := _pose(npc,arm+1,Vector3(side*0.28,0.94,0.2))
		if _capsule(a,b,shoulder,elbow,0.063) or _capsule(a,b,elbow,hand,0.05):
			return true
	return false

func blocked(eye: Vector3, goal: Vector3, serial: int) -> bool:
	var start := Vector2(eye.x,eye.z)
	var end := Vector2(goal.x,goal.z)
	for other in crowd.nearby:
		if other.serial == serial:
			continue
		var center: Vector2 = other.render_pos
		var closest := Geometry2D.get_closest_point_to_segment(center,start,end)
		if center.distance_squared_to(closest) > 0.36 or faded(other,eye):
			continue
		if _intersects(other,eye,goal):
			return true
	return false
