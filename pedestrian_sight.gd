extends RefCounted
## Read the same two animation frames as people.gdshader, only for a target
## or walkers intersecting the narrow corridor between the eye and the target.
const Crowd := preload("res://crowd.gd")
const Reactions := preload("res://hit_reactions.gd")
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
	# Mirror the shader's effective stride: frozen during reactions (the dict
	# gait stays positive there), frozen-phase for falls, else the walk cycle
	# scaled by any wound speed factor, exactly as crowd packs it per frame.
	var phase_frac: float
	if npc.has("reaction") and npc.has("reaction_phase"):
		phase_frac = float(npc.reaction_phase)
	elif gait.g < 0.0:
		phase_frac = fposmod(-1.0-gait.g,1.0)
	elif npc.has("stride_phase"):
		phase_frac = float(npc.stride_phase)
	else:
		phase_frac = fposmod(crowd.walk_time*gait.g + gait.r,1.0)
	var phase := phase_frac*32.0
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

# Independent capsule hitboxes per body zone, tested against the shot ray in
# the same posed space the shader draws. Returns zone/side/world hit point.
func _standing_hitboxes(npc: Dictionary) -> Array:
	var boxes := []
	var neck := _transform(npc)*_pose(npc,1,Vector3(0,1.36,0.02))
	var crown := _transform(npc)*_pose(npc,2,Vector3(0,1.70,0.05))
	boxes.append([neck,crown,0.145,Reactions.ZONE_HEAD,0])
	var waist := _transform(npc)*_pose(npc,0,Vector3(0,0.90,0.01))
	var chest := _transform(npc)*_pose(npc,1,Vector3(0,1.34,0.02))
	boxes.append([waist,chest,0.205,Reactions.ZONE_TORSO,0])
	for side in [1,-1]:
		var arm := 6 if side == 1 else 12
		var shoulder := _transform(npc)*_pose(npc,arm,Vector3(side*0.19,1.40,0.03))
		var elbow := _transform(npc)*_pose(npc,arm,Vector3(side*0.25,1.16,0.025))
		var hand := _transform(npc)*_pose(npc,arm+1,Vector3(side*0.29,0.94,0.18))
		boxes.append([shoulder,elbow,0.075,Reactions.ZONE_ARMS,side])
		boxes.append([elbow,hand,0.065,Reactions.ZONE_ARMS,side])
		var thigh := 3 if side == 1 else 9
		var calf := 4 if side == 1 else 10
		var hip := _transform(npc)*_pose(npc,0,Vector3(side*0.10,0.92,0.01))
		var knee := _transform(npc)*_pose(npc,thigh,Vector3(side*0.11,0.48,0.03))
		var ankle := _transform(npc)*_pose(npc,calf,Vector3(side*0.11,0.07,0.02))
		boxes.append([hip,knee,0.095,Reactions.ZONE_LEGS,side])
		boxes.append([knee,ankle,0.075,Reactions.ZONE_LEGS,side])
		var foot_bone := 5 if side == 1 else 11
		var toe := _transform(npc)*_pose(npc,foot_bone,Vector3(side*0.11,0.04,0.20))
		boxes.append([ankle,toe,0.07,Reactions.ZONE_FEET,side])
	return boxes

func _down_hitboxes() -> Array:
	# Model-space capsules in the lying rest pose.
	var boxes := [[Vector3(0,1.40,0.03),Vector3(0,1.72,0.05),0.15,Reactions.ZONE_HEAD,0],
		[Vector3(0,0.90,0.02),Vector3(0,1.36,0.02),0.22,Reactions.ZONE_TORSO,0]]
	for side in [1,-1]:
		boxes.append([Vector3(side*0.20,1.40,0.03),Vector3(side*0.27,1.16,0.08),0.08,Reactions.ZONE_ARMS,side])
		boxes.append([Vector3(side*0.11,0.92,0.01),Vector3(side*0.11,0.48,0.04),0.10,Reactions.ZONE_LEGS,side])
		boxes.append([Vector3(side*0.11,0.48,0.04),Vector3(side*0.11,0.07,0.02),0.08,Reactions.ZONE_LEGS,side])
		boxes.append([Vector3(side*0.11,0.07,0.02),Vector3(side*0.11,0.04,0.20),0.07,Reactions.ZONE_FEET,side])
	return boxes

# Exact ray-vs-capsule entry: march the ray against each segment (coarse
# step plus bisection). The first capsule entered wins, which is how a real
# shot picks a swung arm in front of the torso — or the torso in front of a
# raised/back arm — instead of whichever capsule is merely widest.
static func _seg_distance(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b-a
	var denom := ab.length_squared()
	var t := 0.0 if denom < 0.000001 else clampf((p-a).dot(ab)/denom,0.0,1.0)
	return p.distance_to(a+ab*t)

static func _ray_entry(origin: Vector3, dir: Vector3, a: Vector3, b: Vector3, radius: float, max_t: float) -> float:
	var step := 0.05
	var t := 0.0
	var prev := 0.0
	while t <= max_t:
		if _seg_distance(origin+dir*t,a,b) <= radius:
			var lo := prev
			var hi := t
			for _i in 10:
				var mid := (lo+hi)*0.5
				if _seg_distance(origin+dir*mid,a,b) <= radius:
					hi = mid
				else:
					lo = mid
			return hi
		prev = t
		t += step
	return 1e9

func _classify_boxes(origin: Vector3, dir: Vector3, boxes: Array, max_t: float) -> Dictionary:
	var best := {"entry":1e9,"zone":Reactions.ZONE_TORSO,"side":0}
	for box in boxes:
		var entry := _ray_entry(origin,dir,box[0],box[1],float(box[2]),max_t)
		if entry < float(best.entry):
			best = {"entry":entry,"zone":int(box[3]),"side":int(box[4])}
	if float(best.entry) >= 1e8:
		# No capsule entered (e.g. through the gap between the legs): fall
		# back to the nearest capsule instead of a generic torso point.
		var end := origin+dir*max_t
		var near := {"miss":1e9,"zone":Reactions.ZONE_TORSO,"side":0,"point":origin}
		for box in boxes:
			var pair := Geometry3D.get_closest_points_between_segments(origin,end,box[0],box[1])
			var miss: float = pair[0].distance_to(pair[1]) - float(box[2])
			if miss < float(near.miss):
				near = {"miss":miss,"zone":int(box[3]),"side":int(box[4]),"point":pair[0]}
		if float(near.miss) > 0.6:
			return {}
		return {"zone":int(near.zone),"side":int(near.side),"point":near.point}
	best.point = origin+dir*float(best.entry)
	return best

func classify_hit(npc: Dictionary, origin: Vector3, dir: Vector3) -> Dictionary:
	var best := {"zone":Reactions.ZONE_TORSO,"side":0,"point":body_center(npc)}
	if crowd.defeated.has(npc.serial):
		var pose: Transform3D = crowd.fall_pose_current(npc)
		var inv := pose.affine_inverse()
		var local_origin := inv*origin
		var local_dir: Vector3 = (inv*(origin+dir)-local_origin).normalized()
		var win := _classify_boxes(local_origin,local_dir,_down_hitboxes(),local_origin.length()+3.0)
		if win.is_empty():
			return best
		best.zone = win.zone
		best.side = win.side
		best.point = pose*win.point
		return best
	var npc_pos := Vector3(npc.render_pos.x,float(npc.floor_y)+1.0,npc.render_pos.y)
	var win := _classify_boxes(origin,dir,_standing_hitboxes(npc),origin.distance_to(npc_pos)+2.5)
	if win.is_empty():
		# The crosshair box already validated the target; keep the old torso aim.
		var center := body_center(npc)
		var t := (center-origin).dot(dir)
		best.point = origin + dir*maxf(t,0.0)
		return best
	best.zone = win.zone
	best.side = win.side
	best.point = win.point
	if int(best.zone) == Reactions.ZONE_HEAD or int(best.zone) == Reactions.ZONE_TORSO:
		var hit_point: Vector3 = best.point
		var local: Vector3 = _transform(npc).affine_inverse()*hit_point
		best.side = 1 if local.x > 0.09 else (-1 if local.x < -0.09 else 0)
	return best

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
