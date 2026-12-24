extends Node3D
## Shared glTF meshes and GPU skinning. See ARTE_PEATONES.md.
# Includes the full stride, arm swing, head and the largest body scale.
const BODY_BOUNDS := AABB(Vector3(-1.1, -0.25, -1.1), Vector3(2.2, 2.65, 2.2))
const WALK_OFFSET := 7.70
const DISTANT_DRAW_M := 56.0
const BASE_PEDESTRIAN_COUNT := 528
const PREVIOUS_EXTRA := 108
const EXTRA_PEDESTRIANS := 372
const PEDESTRIAN_COUNT := BASE_PEDESTRIAN_COUNT + EXTRA_PEDESTRIANS
const EXTRA_TARGET_STYLES := [0,2,4,12,16]
# City geometry: road top 0, sidewalk top .1455, market podium top .29.
const PAVEMENT := 0.1455
const MARKET_TOP := 0.29
const GRID_STEP := 48.0
const Paths := preload("res://pedestrian_paths.gd")
const SPACE_CELL := 1.60
const SPACE_TARGET := 0.82
const PASSING_GAP := 0.74
const SPACE_RANGE := 1.60
const SPACE_TIME := 0.48
const SPACE_NEIGHBORS := [Vector2i(-1,-1),Vector2i(-1,0),Vector2i(-1,1),
	Vector2i(0,-1),Vector2i(0,0),Vector2i(0,1),Vector2i(1,-1),Vector2i(1,0),Vector2i(1,1)]
const VARIANTS := 20
const STREET_STYLES := ["comun","punk","hippie","deportivo"]
const NEAR_LOD_M := 7.5
const LOD_HYSTERESIS_M := 1.0
const PIERCINGS := ["","aro_plata","barra_dorada","gema_azul"]
const TATTOOS := ["","luna","ramita","flores_cintura"]
const GARMENTS := ["deportivo","remera","deportivo","camisa","deportivo","traje","falda","jean","casual","abrigo","casual","camisa","deportivo","jardinero","casual","manga_larga","deportivo","remera","falda","abrigo"]
# Hair catalogue matches scripts/humans.py; the short silhouettes are afro01
# (profile 6, compact natural hair) and bob02 (profile 12, chin-length bob).
const SHORT_HAIR_STYLES := [1,3,5,6,7,9,11,12,13,15,17,19]
const AGES := [26,30,23,42,33,39,38,31,45,40,68,72,28,47,37,32,25,27,41,35]
const MID_LOD_M := 23.0
const FADE_START := 0.38
const FADE_END := 0.82
const SIGHT_RANGE := 16.0 # 15 m plus a margin for body width and animated offsets.

static func material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://people.gdshader")
	mat.set_shader_parameter("atlas",load("res://assets/peatones/atlas.webp"))
	mat.set_shader_parameter("abdomen_map",load("res://assets/peatones/abdomen.res"))
	mat.set_shader_parameter("walk",load("res://assets/peatones/walk.res"))
	mat.set_shader_parameter("fade_range", Vector2(FADE_START, FADE_END))
	return mat

var navigation: Paths
var lod_distances := Vector3(NEAR_LOD_M, MID_LOD_M, DISTANT_DRAW_M)
var shared_material: ShaderMaterial
var player: Node3D
var rng := RandomNumberGenerator.new()
var route_rng := RandomNumberGenerator.new()
var route_shift := Vector3i.ZERO
var batches: Array[MultiMesh] = []
var walkers: Array[Dictionary] = []
var visible_slots := PackedInt32Array()
var batch_bounds: Array[AABB] = []
var in_range: Array[Dictionary] = []
var nearby: Array[Dictionary] = []
# Fictional arcade targets on the floor, separate from active pedestrians.
var down_nearby: Array[Dictionary] = []
var sight_range := SIGHT_RANGE
var walk_time := 0.0
var dirty := false
const FALL_SECONDS := 0.78
var defeated := {}

func defeat(npc: Dictionary) -> bool:
	if defeated.has(npc.serial):
		return false
	defeated[npc.serial] = 0.0
	var gait: Color = npc.gait
	npc.fall_phase = fposmod(walk_time*gait.g + gait.r,1.0)
	# Alternate a slight left/right twist without changing the route RNG.
	npc.fall_turn = 0.32 if int(npc.serial)%2 else -0.32
	npc.fall_axis = Basis(Vector3.UP,npc.yaw + npc.fall_turn).z
	npc.contacts.clear()
	dirty = true
	return true
var space_grid := {}
var space_bins: Array[Array] = []
var space_tick := 0
var empty_space_bin: Array = []
var previous_view := Transform3D()
var previous_projection := Projection()


func _style_for(serial: int) -> int:
	if serial >= BASE_PEDESTRIAN_COUNT:
		var extra := serial - BASE_PEDESTRIAN_COUNT
		if extra >= PREVIOUS_EXTRA:
			# One third of the new population is detectable; keep the other
			# characters varied, without diluting the previous target ratio.
			var added := extra - PREVIOUS_EXTRA
			if added % 3 == 0:
				return EXTRA_TARGET_STYLES[int(added / 3) % EXTRA_TARGET_STYLES.size()]
			if added % 3 == 1 and int(added / 3) % 3 == 0:
				return [6,8,10,14,18][int(added / 9) % 5]
			return 1 + (added * 7 % (VARIANTS / 2)) * 2
		# Add five targets per nine extra walkers, across every route group.
		var slot := extra * 4 % 9
		if slot < EXTRA_TARGET_STYLES.size():
			return EXTRA_TARGET_STYLES[(slot + int(extra / 9)) % EXTRA_TARGET_STYLES.size()]
		return 1 + (extra * 7 % (VARIANTS / 2)) * 2
	return (serial*9+int(serial/VARIANTS)*7) % VARIANTS

func _route_for(serial: int) -> Dictionary:
	if serial < BASE_PEDESTRIAN_COUNT:
		return route_at(serial)
	# Same safe sidewalk network; pick a different set of outgoing lanes per session.
	var extra := serial - BASE_PEDESTRIAN_COUNT
	var base := 0
	if extra >= PREVIOUS_EXTRA:
		var added := extra - PREVIOUS_EXTRA
		# Spread the denser crowd across the long, already validated lanes;
		# leave the short market and crossings at their existing population.
		if added < 56:
			base = (added*53 + route_shift.x + 17) % 144
		elif added < 200:
			base = 144 + ((added-56)*37 + route_shift.y + 29) % 208
		else:
			base = 352 + ((added-200)*33 + route_shift.z + 13) % 104
	elif extra < 48:
		base = (extra*37 + route_shift.x) % 144
	elif extra < 96:
		base = 144 + ((extra-48)*17 + route_shift.y) % 208
	else:
		base = 352 + ((extra-96)*17 + route_shift.z) % 104
	var route := route_at(base)
	var stride := float(route.hi-route.lo) / (18.0 if base < 144 else 13.0)
	var phase := route_rng.randf_range(0.42,0.49) if extra < PREVIOUS_EXTRA else route_rng.randf_range(-0.40,-0.30)
	route.at = clampf(route.at+stride*phase,route.lo+0.3,route.hi-0.3)
	route.speed += route_rng.randf_range(-0.055,0.055)
	return route

func setup(target: Node3D, count: int = PEDESTRIAN_COUNT) -> void:
	if not walkers.is_empty():
		return
	player = target
	if navigation == null:
		navigation = Paths.new()
	rng.seed = 952438
	# Reproducible tests; normal sessions start with a new lane shuffle.
	if DisplayServer.get_name() == "headless":
		route_rng.seed = 1020
	else:
		route_rng.randomize()
	route_shift = Vector3i(route_rng.randi_range(0,143),route_rng.randi_range(0,207),route_rng.randi_range(0,103))
	visible_slots.resize(VARIANTS*3)
	batch_bounds.resize(VARIANTS*3)
	shared_material = material()
	var slots := PackedInt32Array()
	slots.resize(VARIANTS)
	for i in count:
		slots[_style_for(i)] += 1
	for batch in range(VARIANTS*3):
		var style := batch%VARIANTS
		var level := int(batch/VARIANTS)
		if OS.has_feature("web") and batch>0 and batch%8==0:
			await get_tree().process_frame
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		var source := mesh_asset(style,level)
		mm.mesh = load(source) as ArrayMesh
		mm.instance_count = slots[style]
		mm.visible_instance_count = 0
		var mesh := MultiMeshInstance3D.new()
		mesh.name = "Pedestrians_%02d_%s" % [style,["near","mid","far"][level]]
		mesh.material_override = shared_material
		mesh.multimesh = mm
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if level>0 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(mesh)
		batches.append(mm)
	for i in count:
		var route := _route_for(i)
		var type := _style_for(i)
		var appearance := _look(type)
		var marks := abdomen_details(i,appearance.abdomen_expuesto)
		navigation.spawn(route,Vector2(player.global_position.x,player.global_position.z))
		_advance(route,0.0)
		route.render_pos = route.route_pos
		route.floor_y = surface_height(route.route_pos)
		route.merge({"type":type,"lod":2,"age":appearance.age,"serial":i,"space_offset":Vector2.ZERO,"space_bend":Vector2.ZERO,"space_ready":false,"contacts":[],
			"adult":appearance.adult,"presentation":appearance.presentation,"abdomen_expuesto":appearance.abdomen_expuesto,
			"pelo_corto":type in SHORT_HAIR_STYLES,
			"tall":rng.randf_range(0.92,1.07) * (0.98 if appearance.presentation == "mujer" else 1.03),
			"wide":rng.randf_range(0.94,1.09)},true)
		route.merge(marks,true)
		var phase := rng.randf()
		var wardrobe_roll := rng.randf()
		var wardrobe := 0 if wardrobe_roll < .53 else (1 if wardrobe_roll < .67 else (2 if wardrobe_roll < .82 else 3))
		route.street_style = STREET_STYLES[wardrobe]
		# Compatibility quantizes instance data; leave a margin between wardrobe bands.
		route.gait = Color(phase,route.speed/(1.23*route.wide),
			(wardrobe + .04 + .92 * wardrobe_roll)/4.0,appearance_code(marks))
		walkers.append(route)
	navigation.starts.clear()

# Draw from independent paired lanes, with longitudinal spacing inside a lane
# and opposite directions on the sidewalk. Some routes use the marked crossings.
func route_at(i: int) -> Dictionary:
	var region := "centro"
	var track := 0
	var slot := 0
	var per_lane := 0
	var phase := 0
	var along_z := true
	var base := 0.0
	var lo := -52.0
	var hi := 53.0
	var speed_base := 1.24
	if i < 144:
		track = i % 4
		slot = int(i/8)
		phase = int(i/4) % 2
		per_lane = 18
		along_z = track < 2
		base = (-1.0 if track % 2 == 0 else 1.0)*WALK_OFFSET
	elif i < 352:
		region = "laterales"
		var local := i-144
		track = local % 8
		slot = int(local/16)
		phase = int(local/8)%2
		per_lane = 13
		along_z = track < 4
		base = (-48.0 if track % 4 < 2 else 48.0) + (-1.0 if track % 2 == 0 else 1.0)*WALK_OFFSET
		lo = -94.0
		hi = 94.0
	elif i < 456:
		region = "perimetro"
		var local := i-352
		track = local % 4
		slot = int(local/8)
		phase = int(local/4)%2
		per_lane = 13
		along_z = track < 2
		base = (-1.0 if track%2 == 0 else 1.0)*(96.0-WALK_OFFSET)
		lo = -92.0
		hi = 92.0
	elif i < 496:
		region = "mercado"
		var local := i-456
		track = local % 2
		slot = int(local/4)
		phase = int(local/2)%2
		per_lane = 10
		along_z = false
		base = -10.1 if track == 0 else -20.2
		lo = 11.85
		hi = 21.95
		speed_base = 0.91
	else:
		region = "cruces"
		var local := i-496
		track = local % 4
		slot = int(local/8)
		phase = int(local/4)%2
		per_lane = 4
		along_z = track >= 2
		base = -6.35 if track%2 == 0 else 6.35
		lo = -12.3
		hi = 12.3
		speed_base = 1.41
	var sign_move := 1.0 if phase == 0 else -1.0
	var spread := (hi-lo)/float(per_lane)
	var phase_shift := 0.32 if phase == 0 else 0.68
	var at := lo+(float(slot)+phase_shift)*spread+rng.randf_range(-0.11,0.11)*spread
	# Leave room for the player to start walking without spawning inside anyone.
	if region == "centro" and track == 1 and absf(at-21.0)<2.3:
		at += 2.6 if at >= 21.0 else -2.6
	# Similar speed inside each flow avoids chains of followers bunching together.
	var pace := speed_base + float(track%3)*0.035
	return {"along_z":along_z,"at":at,"lane_base":base,
		"lo":lo,"hi":hi,"speed":pace,"sign":sign_move,"region":region}

# Sample by distance so that corners and detours preserve walking speed.
func _advance(npc: Dictionary, delta: float) -> void:
	var curve: Curve2D = npc.curve
	var travel := fmod(npc.travel + delta*npc.speed,npc.length)
	var here := curve.sample_baked(travel)
	var ahead := curve.sample_baked(fmod(travel+0.18,npc.length))
	var forward := (ahead-here).normalized()
	var yaw := atan2(-forward.x,-forward.y)
	npc.yaw = lerp_angle(npc.yaw,yaw,minf(1.0,delta*10.0)) if delta > 0 else yaw
	npc.route_velocity = forward * float(npc.speed)
	npc.travel = travel
	npc.route_pos = here
	npc.at = here.y if npc.along_z else here.x
	npc.fixed = here.x if npc.along_z else here.y

func _physics_process(delta: float) -> void:
	if walkers.is_empty() or not is_instance_valid(player):
		return
	in_range.clear()
	nearby.clear()
	down_nearby.clear()
	space_grid.clear()
	space_tick = 1-space_tick
	var space_bin_count := 0
	dirty = true
	var target := Vector2(player.global_position.x, player.global_position.z)
	var working_range := lod_distances.z+SPACE_RANGE
	var working_range_squared := working_range*working_range
	var draw_range_squared := lod_distances.z*lod_distances.z
	for npc in walkers:
		if defeated.has(npc.serial):
			var progress: float = defeated[npc.serial]
			if progress < 1.0:
				defeated[npc.serial] = minf(1.0,progress+delta/FALL_SECONDS)
			var down_distance: float = npc.render_pos.distance_squared_to(target)
			if down_distance <= draw_range_squared:
				if down_distance <= (sight_range + 2.0)*(sight_range + 2.0):
					down_nearby.append(npc)
				npc.lod = 0 if down_distance < lod_distances.x*lod_distances.x else (1 if down_distance < lod_distances.y*lod_distances.y else 2)
				in_range.append(npc)
			continue
		_advance(npc,delta)
		var here: Vector2 = npc.route_pos
		var distance_squared := here.distance_squared_to(target)
		if distance_squared <= working_range_squared:
			var bucket := _spatial_cell(here)
			npc.space_cell = bucket
			if not space_grid.has(bucket):
				if space_bin_count == space_bins.size():
					space_bins.append([])
				var bin := space_bins[space_bin_count]
				bin.clear()
				space_grid[bucket] = bin
				space_bin_count += 1
			space_grid[bucket].append(npc)
		if distance_squared <= draw_range_squared:
			if distance_squared <= sight_range * sight_range:
				nearby.append(npc)
			var near_limit := lod_distances.x + (LOD_HYSTERESIS_M if npc.lod==0 else -LOD_HYSTERESIS_M)
			var mid_limit := lod_distances.y + (LOD_HYSTERESIS_M if npc.lod<2 else -LOD_HYSTERESIS_M)
			npc.lod = 0 if distance_squared<near_limit*near_limit else (1 if distance_squared<mid_limit*mid_limit else 2)
			in_range.append(npc)
		else:
			npc.render_pos = here
			npc.space_offset = Vector2.ZERO
			npc.space_ready = false
	for npc in in_range:
		if defeated.has(npc.serial):
			continue
		# Alternate adjacent walkers to spread neighbor-query cost; movement stays per tick.
		if not npc.space_ready or (int(npc.serial) & 1) == space_tick:
			npc.space_bend = _separation(npc)
			npc.space_ready = true
		var bend: Vector2 = npc.space_bend
		npc.space_offset = npc.space_offset.move_toward(bend,delta*1.15)
	# Two neighbors avoiding a third can step towards each other. Resolve each
	# local pair once, at a bounded speed and inside the obstacle-free corridor.
	for npc in in_range:
		if defeated.has(npc.serial):
			continue
		var here: Vector2 = npc.route_pos + npc.space_offset
		for other in npc.contacts:
			if defeated.has(other.serial):
				continue
			var away: Vector2 = here - (other.route_pos + other.space_offset)
			var gap := away.length()
			if gap >= PASSING_GAP or gap < 0.0001:
				continue
			var shift := away * (minf(delta*2.4, (PASSING_GAP-gap)*0.5) / gap)
			npc.space_offset = (npc.space_offset + shift).limit_length(Paths.SIDESTEP)
			other.space_offset = (other.space_offset - shift).limit_length(Paths.SIDESTEP)
			here = npc.route_pos + npc.space_offset
	for npc in in_range:
		if defeated.has(npc.serial):
			continue
		npc.render_pos = npc.route_pos + npc.space_offset
		npc.floor_y = surface_height(npc.render_pos)

static func _spatial_cell(pos: Vector2) -> Vector2i:
	return Vector2i(floori(pos.x/SPACE_CELL),floori(pos.y/SPACE_CELL))

# Visual-only anticipatory sidestep; the population paths and player physics
# do not interact. Work is bounded to nearby grid buckets.
func _separation(npc: Dictionary) -> Vector2:
	var here: Vector2 = npc.route_pos
	var own_v: Vector2 = npc.route_velocity
	var cell: Vector2i = npc.space_cell
	var serial: int = npc.serial
	var push := Vector2.ZERO
	npc.contacts.clear()
	for offset in SPACE_NEIGHBORS:
		var neighbors: Array = space_grid.get(cell+offset,empty_space_bin)
		for other in neighbors:
			var other_serial: int = other.serial
			if serial == other_serial:
				continue
			var away: Vector2 = here - other.route_pos
			var distance_squared := away.length_squared()
			if distance_squared > SPACE_RANGE * SPACE_RANGE:
				continue
			if serial < other_serial:
				npc.contacts.append(other)
			var dv: Vector2 = own_v - other.route_velocity
			var speed_squared := dv.length_squared()
			var projection := away.dot(dv)
			var closest := away
			if speed_squared > 0.09:
				closest = away+dv*clampf(-projection/speed_squared,0.0,SPACE_TIME)
			var gap_squared := closest.length_squared()
			if gap_squared >= SPACE_TARGET * SPACE_TARGET:
				continue
			# Rejection before sqrt/normalization: nearby does not imply a sidestep.
			var axis := away.normalized()
			if speed_squared > 0.09 and (projection < 0.03 or distance_squared < 0.15):
				var lateral := dv.normalized().orthogonal()
				var side := away.dot(lateral)
				if absf(side) < 0.012:
					side = 1.0 if (serial+other_serial)%2==0 else -1.0
				axis = lateral*signf(side)
			if axis.is_zero_approx():
				axis = Vector2.RIGHT if serial<other_serial else Vector2.LEFT
			push += axis*(SPACE_TARGET-sqrt(gap_squared))*0.60
	return push.limit_length(Paths.SIDESTEP)

static func surface_height(pos: Vector2) -> float:
	var across := absf(fposmod(pos.x+GRID_STEP*0.5,GRID_STEP)-GRID_STEP*0.5)
	var along := absf(fposmod(pos.y+GRID_STEP*0.5,GRID_STEP)-GRID_STEP*0.5)
	var sidewalk := smoothstep(6.32,6.89,minf(across,along))
	var edge := maxf(absf(pos.x-16.0)-6.5,absf(pos.y+16.0)-6.45)
	var market := 1.0-smoothstep(-0.16,0.19,edge)
	return lerpf(PAVEMENT*sidewalk,MARKET_TOP,market)

# Update once per rendered frame even when several physics steps are needed.
# Recheck after a mouse turn between ticks, so newly exposed people never pop in.
func _process(delta: float) -> void:
	if walkers.is_empty():
		return
	walk_time += delta
	shared_material.set_shader_parameter("walk_time", walk_time)
	var camera := get_viewport().get_camera_3d()
	var planes: Array[Plane] = []
	if camera:
		var view := camera.get_camera_transform()
		var projection := camera.get_camera_projection()
		if not dirty and view == previous_view and projection == previous_projection:
			return
		previous_view = view
		previous_projection = projection
		planes = camera.get_frustum()
	dirty = false
	visible_slots.fill(0)
	for npc in in_range:
		var here: Vector2 = npc.render_pos
		# Near meshes can cast visible shadows even outside the view.
		if npc.lod != 0 and not planes.is_empty():
			var center := Vector3(here.x, float(npc.floor_y)+1.05, here.y)
			if _outside_view(center, planes):
				continue
		_push_visible(npc, here, npc.lod)
	for style in range(VARIANTS*3):
		if visible_slots[style] > 0:
			batches[style].custom_aabb = batch_bounds[style]
		if batches[style].visible_instance_count != visible_slots[style]:
			batches[style].visible_instance_count = visible_slots[style]

func _outside_view(center: Vector3, planes: Array[Plane]) -> bool:
	# Sphere enclosing BODY_BOUNDS, including the animated vertices.
	for plane in planes:
		if plane.distance_to(center) > 2.1:
			return true
	return false

# Pack only nearby pedestrians into the shared meshes. Off-range walkers still
# advance on their routes, but don't submit even hidden or degenerate triangles.
func _push_visible(npc: Dictionary, here: Vector2, level: int) -> void:
	var style: int = npc.type + VARIANTS*level
	var slot := visible_slots[style]
	visible_slots[style] += 1
	var bounds := BODY_BOUNDS
	bounds.position += Vector3(here.x,npc.floor_y,here.y)
	batch_bounds[style] = bounds if slot == 0 else batch_bounds[style].merge(bounds)
	var rot := Basis(Vector3.UP,npc.yaw).scaled_local(Vector3(npc.wide,npc.tall,npc.wide))
	var gait: Color = npc.gait
	var origin := Vector3(here.x,npc.floor_y,here.y)
	if defeated.has(npc.serial):
		var t: float = defeated[npc.serial]
		if not npc.has("rest_pose"):
			var pose := _fall_pose(npc,t)
			rot = pose.basis
			origin = pose.origin
			if t >= 1.0:
				npc.rest_pose = pose
		else:
			rot = npc.rest_pose.basis
			origin = npc.rest_pose.origin
		# Negative speed encodes a frozen stride, preserving the appearance channels.
		var phase: float = npc.fall_phase
		var rest := 0.28 if phase < 0.5 else 0.78
		gait.g = -1.0-lerpf(phase,rest,smoothstep(0.06,0.65,t))
		# Include the horizontal figure in this batch's culling bounds.
		batch_bounds[style] = batch_bounds[style].merge(AABB(origin-Vector3(2.0,0.2,2.0),Vector3(4.0,2.6,4.0)))
	batches[style].set_instance_custom_data(slot,gait)
	batches[style].set_instance_transform(slot,Transform3D(rot,origin))

# Brief stagger, accelerating descent, then a small damped rebound.
func _fall_pose(npc: Dictionary, t: float) -> Transform3D:
	var stagger := sin(PI*minf(t/0.30,1.0))
	var drop := clampf((t-0.10)/0.62,0.0,1.0)
	var settle := clampf((t-0.72)/0.28,0.0,1.0)
	var bounce := sin(PI*settle)*(1.0-settle)
	var lean := 0.11*stagger + PI*0.5*drop*drop - 0.085*bounce
	var turn: float = npc.fall_turn*smoothstep(0.0,0.72,t)
	var rot := Basis(Vector3.UP,npc.yaw+turn)*Basis(Vector3.RIGHT,lean)
	var origin := Vector3(npc.render_pos.x,npc.floor_y,npc.render_pos.y)
	origin += npc.fall_axis*(0.08*stagger-0.25*drop)
	origin.y += 0.175*sin(lean)*npc.wide + 0.045*bounce
	return Transform3D(rot.scaled_local(Vector3(npc.wide,npc.tall,npc.wide)),origin)

static func mesh_asset(style: int, level: int) -> String:
	return "res://assets/peatones/humano_%02d_%s.res" % [style,["cerca","medio","lejos"][level]]

func _look(style: int) -> Dictionary:
	return {"garment":GARMENTS[style],"age":AGES[style],"adult":true,
		"presentation":"mujer" if style%2==0 else "hombre","abdomen_expuesto":GARMENTS[style]=="deportivo"}

# Seven bits fit in the existing MultiMesh channel, including on Compatibility.
static func appearance_code(marks: Dictionary) -> float:
	if not marks.pancita_visible:
		return 0.0
	var bits := 64 | (32 if marks.abdomen_plano else 0) | (16 if marks.abdominales else 0)
	bits |= PIERCINGS.find(marks.piercing)*4 | TATTOOS.find(marks.tatuaje)
	return float(bits)/128.0

func abdomen_details(serial: int, visible: bool) -> Dictionary:
	var roll := absi((serial*17431) ^ (serial*serial*19) ^ (serial>>2))
	var athletic := visible and roll % 9 < 3
	var pierce := int(roll/11.0) % 4 if visible and roll % 7 < 4 else 0
	var ink := int(roll/61.0) % 4 if visible and roll % 10 < 5 else 0
	# Keep the rare triple on just four of the base city's genuine candidates.
	if athletic and pierce > 0 and ink > 0 and (serial >= BASE_PEDESTRIAN_COUNT or int(roll/101.0) % 8 >= 4):
		if serial % 2 == 0:
			ink = 0
		else:
			pierce = 0
	return {"pancita_visible":visible,"abdomen_plano":visible and not athletic,"abdominales":athletic,"piercing":PIERCINGS[pierce],
		"tatuaje":TATTOOS[ink],"adornment":ink+4*pierce+(16 if athletic else 0)}
