extends Node3D
## Deterministic procedural pedestrians. A handful of MultiMeshes keeps draw calls low;
## the shader articulates shoulders, hips and knees on the GPU, with separate gait phases.
## All geometry and clothes are original, generated here.
const CITY_LIMIT := 100.0
const WALK_OFFSET := 7.70
const DISTANT_DRAW_M := 76.0
const PEDESTRIAN_COUNT := 352
const GROUND := 0.16
const VARIANTS := 12
const BODY_RADIUS := 0.31
const PLAYER_CLEARANCE := 0.69
const BODY_SYNC_M := 5.0
const SKINS := ["#f2bc97", "#bc7952", "#85503a", "#d7a279", "#d9ac87", "#603e34"]
const HAIRS := ["#2a211f", "#221a1e", "#734a36", "#c5a373", "#3e393d", "#16191b"]
const TOPS := ["#647c77", "#ce573a", "#3b748d", "#e2c59a", "#242d40", "#896b83",
	"#c49b4d", "#576452", "#cfcbd1", "#496596", "#9a504e", "#7f7f6e"]
const PANTS := ["#303c49", "#4d505c", "#596054", "#26333e", "#725b50", "#3f4754"]
const WALK_SHADER := """
shader_type spatial;
render_mode cull_back;
varying vec4 cloth;
vec2 turn(vec2 v, float a) {
	return mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a))) * v;
}
void hinge(inout vec3 p, inout vec3 n, float pivot, float angle) {
	p.yz = turn(p.yz-vec2(pivot,0.0),angle)+vec2(pivot,0.0);
	n.yz=turn(n.yz,angle);
}
void vertex(){
	float cycle=TIME*(3.8+INSTANCE_CUSTOM.g*2.4)+INSTANCE_CUSTOM.r*6.283185;
	float side=(UV2.x==1.0 || UV2.x==3.0)?1.0:-1.0;
	float swing=sin(cycle)*side;
	float amp=(0.72+INSTANCE_CUSTOM.b*0.28)*INSTANCE_CUSTOM.a;
	if(UV2.x==1.0 || UV2.x==2.0){
		if(VERTEX.y<0.54){ hinge(VERTEX,NORMAL,0.54,-max(0.0,-swing)*0.60*amp); }
		hinge(VERTEX,NORMAL,0.94,swing*0.38*amp);
	} else if(UV2.x==3.0 || UV2.x==4.0){
		if(VERTEX.y<1.02){ hinge(VERTEX,NORMAL,1.02,0.13+max(0.0,swing)*0.12); }
		hinge(VERTEX,NORMAL,1.40,-swing*0.30*amp);
	}
	VERTEX.y += (0.012+0.012*abs(cos(cycle*2.0+0.4)))*INSTANCE_CUSTOM.a;
	cloth=COLOR;
}
void fragment(){
	ALBEDO=cloth.rgb;
	ROUGHNESS=0.84;
	SPECULAR=0.29;
}
"""
var player: CharacterBody3D
var shared_body_shape: CapsuleShape3D
var side_preference := 1.0
var passing_id := -1
var rng := RandomNumberGenerator.new()
var batches: Array[MultiMesh] = []
var walkers: Array[Dictionary] = []
var nearby: Array[Dictionary] = []
var visible_slots := PackedInt32Array()

func setup(target: CharacterBody3D, count: int = PEDESTRIAN_COUNT) -> void:
	if not walkers.is_empty():
		return
	player = target
	player.crowd = self
	process_physics_priority = -1
	shared_body_shape = CapsuleShape3D.new()
	shared_body_shape.radius = BODY_RADIUS
	shared_body_shape.height = 1.55
	rng.seed = 952438
	visible_slots.resize(VARIANTS)
	var shader := Shader.new()
	shader.code = WALK_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = shader
	for style in VARIANTS:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = _person(style, mat)
		mm.instance_count = maxi(0,int(ceil(float(count - style) / float(VARIANTS))))
		mm.visible_instance_count = 0
		var mesh := MultiMeshInstance3D.new()
		mesh.name = "Pedestrians_%02d" % style
		mesh.multimesh = mm
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		# Shared generous bounds guarantee moving NPCs remain inside their batch AABB.
		mm.custom_aabb = AABB(Vector3(-CITY_LIMIT-8, -0.5, -CITY_LIMIT-8),
			Vector3(2*CITY_LIMIT+16, 4, 2*CITY_LIMIT+16))
		add_child(mesh)
		batches.append(mm)
	for i in count:
		var route := route_at(i % PEDESTRIAN_COUNT)
		var type := i % VARIANTS
		var sign_move: float = route.sign
		var yaw := (PI if sign_move > 0 else 0.0) if route.along_z else (-PI/2 if sign_move > 0 else PI/2)
		route.merge({"type":type,"id":i,"yaw":yaw,"stopped":false,"lane_shift":false,
			"tall":rng.randf_range(0.88,1.12),"wide":rng.randf_range(0.88,1.13)},true)
		route.gait = Color(rng.randf(),route.speed/1.75,rng.randf(),1.0)
		route.body = make_body()
		walkers.append(route)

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
	var lane_width := 0.39
	var lo := -52.0
	var hi := 53.0
	var speed_base := 1.24
	if i < 96:
		track = i % 4
		slot = int(i/8)
		phase = int(i/4) % 2
		per_lane = 12
		along_z = track < 2
		base = (-1.0 if track % 2 == 0 else 1.0)*WALK_OFFSET
	elif i < 240:
		region = "laterales"
		var local := i-96
		track = local % 8
		slot = int(local/16)
		phase = int(local/8)%2
		per_lane = 9
		along_z = track < 4
		base = (-48.0 if track % 4 < 2 else 48.0) + (-1.0 if track % 2 == 0 else 1.0)*WALK_OFFSET
		lo = -94.0
		hi = 94.0
	elif i < 312:
		region = "perimetro"
		var local := i-240
		track = local % 4
		slot = int(local/8)
		phase = int(local/4)%2
		per_lane = 9
		along_z = track < 2
		base = (-1.0 if track%2 == 0 else 1.0)*(96.0-WALK_OFFSET)
		lo = -92.0
		hi = 92.0
	elif i < 336:
		region = "mercado"
		var local := i-312
		track = local % 2
		slot = int(local/4)
		phase = int(local/2)%2
		per_lane = 6
		along_z = false
		base = -12.75 if track == 0 else -20.2
		lo = 10.8
		hi = 22.2
		lane_width = 0.37
		speed_base = 0.91
	else:
		region = "cruces"
		var local := i-336
		track = local % 4
		slot = int(local/8)
		phase = int(local/4)%2
		per_lane = 2
		along_z = track >= 2
		base = -6.35 if track%2 == 0 else 6.35
		lo = -12.3
		hi = 12.3
		lane_width = 0.37
		speed_base = 1.41
	var sign_move := 1.0 if phase == 0 else -1.0
	var spread := (hi-lo)/float(per_lane)
	var phase_shift := 0.32 if phase == 0 else 0.68
	var at := lo+(float(slot)+phase_shift)*spread+rng.randf_range(-0.11,0.11)*spread
	# Leave room for the player to start walking without spawning inside anyone.
	if region == "centro" and track == 1 and absf(at-21.0)<2.3:
		at += 2.6 if at >= 21.0 else -2.6
	var fixed_at := base + lane_width*sign_move
	# Similar speed inside each flow avoids chains of followers bunching together.
	var pace := speed_base + float(track%3)*0.035 + float(phase)*0.033
	return {"along_z":along_z,"at":at,"fixed":fixed_at,"lane":lane_width,"lane_base":base,
		"lo":lo,"hi":hi,"speed":pace,"sign":sign_move,"region":region}

func make_body() -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 0
	body.collision_mask = 0
	var collision := CollisionShape3D.new()
	collision.shape = shared_body_shape
	collision.position.y = 0.82
	body.add_child(collision)
	add_child(body)
	return body

func center(npc: Dictionary, path_at: float) -> Vector2:
	return Vector2(npc.fixed, path_at) if npc.along_z else Vector2(path_at, npc.fixed)

# Preserve the player's forward intent. Only bend it around a nearby person
# in the intended path, choosing the open side when a facade blocks the other.
func steer_player(desired: Vector3, speed: float) -> Vector3:
	var toward := Vector2(desired.x, desired.z).normalized()
	var right := Vector2(-toward.y, toward.x)
	var origin := Vector2(player.global_position.x, player.global_position.z)
	var look := 1.34 + speed * 0.12
	var nearest := {}
	var nearest_cost := INF
	var forward := 0.0
	var beside := 0.0
	for npc in nearby:
		var offset := center(npc, npc.at) - origin
		var longitudinal := toward.dot(offset)
		var lateral := right.dot(offset)
		if longitudinal < -0.06 or longitudinal >= look or absf(lateral) >= PLAYER_CLEARANCE + 0.09:
			continue
		var cost := longitudinal + absf(lateral) * 0.75
		if cost < nearest_cost:
			nearest_cost = cost
			nearest = npc
			forward = longitudinal
			beside = lateral
	if nearest.is_empty():
		passing_id = -1
		return desired
	if passing_id != nearest.id:
		passing_id = nearest.id
		side_preference = -1.0 if beside > 0.10 else 1.0
	var across := Vector3(right.x, 0, right.y)
	var preferred := across * side_preference
	if player.test_move(player.global_transform, preferred * 0.72):
		if not player.test_move(player.global_transform, -preferred * 0.72):
			side_preference = -side_preference
		else:
			return desired
	var urgency := clampf((look-forward)/maxf(look-0.54,0.2),0.0,1.0)
	var lateral_gain := (0.45 + urgency*1.63) * clampf(1.0-absf(beside)*0.6,0.48,1.0)
	var steered := toward + right*side_preference*lateral_gain
	return Vector3(steered.x,0.0,steered.y).normalized()*desired.length()

func _physics_process(delta: float) -> void:
	if walkers.is_empty() or not is_instance_valid(player):
		return
	nearby.clear()
	visible_slots.fill(0)
	var target := Vector2(player.global_position.x, player.global_position.z)
	for npc in walkers:
		var here := center(npc,npc.at)
		var next_at: float = npc.at + delta * npc.speed * npc.sign
		if next_at > npc.hi or next_at < npc.lo:
			npc.sign = -npc.sign
			npc.lane_shift = true
			next_at = clampf(next_at,npc.lo,npc.hi)
		var next_fixed: float = npc.fixed
		if npc.lane_shift:
			var lane_goal: float = npc.lane_base+npc.lane*npc.sign
			next_fixed = move_toward(npc.fixed,lane_goal,delta*1.12)
			if is_equal_approx(next_fixed,lane_goal):
				npc.lane_shift = false
		var next := Vector2(next_fixed,next_at) if npc.along_z else Vector2(next_at,next_fixed)
		var prior_distance := here.distance_squared_to(target)
		var next_distance := next.distance_squared_to(target)
		# Stop before walking into a stationary player; render and physics share the position.
		npc.stopped = next_distance < PLAYER_CLEARANCE*PLAYER_CLEARANCE and next_distance < prior_distance
		if not npc.stopped:
			npc.at = next_at
			npc.fixed = next_fixed
			here = next
		var yaw: float = (PI if npc.sign > 0 else 0.0) if npc.along_z else (-PI/2 if npc.sign > 0 else PI/2)
		npc.yaw = lerp_angle(npc.yaw,yaw,minf(1.0,delta*5.0))
		var distance := here.distance_squared_to(target)
		var body: StaticBody3D = npc.body
		if distance <= BODY_SYNC_M*BODY_SYNC_M:
			nearby.append(npc)
			body.position = Vector3(here.x,GROUND,here.y)
			if body.collision_layer != 2:
				body.collision_layer = 2
		elif body.collision_layer != 0:
			body.collision_layer = 0
		if distance <= DISTANT_DRAW_M*DISTANT_DRAW_M:
			_push_visible(npc,here)
	for style in VARIANTS:
		if batches[style].visible_instance_count != visible_slots[style]:
			batches[style].visible_instance_count = visible_slots[style]

# Pack only nearby pedestrians into the shared meshes. Off-range walkers still
# advance on their routes, but don't submit even hidden or degenerate triangles.
func _push_visible(npc: Dictionary, here: Vector2) -> void:
	var style: int = npc.type
	var slot := visible_slots[style]
	visible_slots[style] += 1
	var rot := Basis(Vector3.UP,npc.yaw).scaled_local(Vector3(npc.wide,npc.tall,npc.wide))
	var gait: Color = npc.gait
	gait.a = 0.0 if npc.stopped else 1.0
	batches[style].set_instance_custom_data(slot,gait)
	batches[style].set_instance_transform(slot,Transform3D(rot,Vector3(here.x,GROUND,here.y)))

# Loft surfaces use elliptical hand-authored profiles for human silhouettes. Each
# ring is [height, half-width, half-depth, center-x, center-z]; part tags feed gait.
func _loft(s: SurfaceTool, rings: Array, tint: Color, limb: int, segments: int = 12) -> void:
	s.set_color(tint)
	s.set_uv2(Vector2(float(limb),0))
	for j in range(rings.size()-1):
		for n in segments:
			var a := _point(rings[j],n,segments)
			var b := _point(rings[j],n+1,segments)
			var c := _point(rings[j+1],n+1,segments)
			var d := _point(rings[j+1],n,segments)
			s.add_vertex(a); s.add_vertex(b); s.add_vertex(d)
			s.add_vertex(b); s.add_vertex(c); s.add_vertex(d)
	# Closed ends are important at wrists, ankles, and shoes.
	for n in segments:
		var first: Array = rings[0]
		s.add_vertex(Vector3(first[3],first[0],first[4]))
		s.add_vertex(_point(first,n+1,segments)); s.add_vertex(_point(first,n,segments))
		var last: Array = rings[-1]
		s.add_vertex(Vector3(last[3],last[0],last[4]))
		s.add_vertex(_point(last,n,segments)); s.add_vertex(_point(last,n+1,segments))

func _point(r: Array, n: int, segments: int) -> Vector3:
	var angle := TAU*float(n)/float(segments)
	return Vector3(r[3]+cos(angle)*r[1],r[0],r[4]+sin(angle)*r[2])

func _ellipsoid(s: SurfaceTool, center: Vector3, radii: Vector3, color: Color, limb: int, steps: int=8, segments: int=10) -> void:
	var rings := []
	for k in range(steps+1):
		var a := -PI/2+PI*float(k)/float(steps)
		var r := maxf(0.001,cos(a))
		rings.append([center.y+radii.y*sin(a),radii.x*r,radii.z*r,center.x,center.z])
	_loft(s,rings,color,limb,segments)

func _person(style: int, mat: Material) -> ArrayMesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	s.set_material(mat)
	var skin := Color(SKINS[style % SKINS.size()])
	var hair := Color(HAIRS[(style*5+1) % HAIRS.size()])
	var shirt := Color(TOPS[style])
	var pants := Color(PANTS[(style*3 + int(style/3)) % PANTS.size()])
	var shoes := Color("#272a2b") if style % 3 == 0 else Color("#b4b0a6") if style % 3 == 1 else Color("#423d3a")
	var narrow: float = 0.88 if style % 3 == 1 else 1.0 if style % 3 == 0 else 1.08
	var jacket := style % 4 in [0,2]
	var short_sleeve := not jacket
	var torso_dark := shirt.darkened(0.13)
	# Pants hips, torso, collar; shoulder silhouette differs among builds.
	_loft(s,[[0.84,.146*narrow,.094,0,0],[0.91,.19*narrow,.121,0,.008],
		[1.02,.168*narrow,.104,0,.009],[1.065,.151*narrow,.102,0,0]],pants,0)
	_loft(s,[[.98,.161*narrow,.105,0,0],[1.05,.171*narrow,.107,0,.006],
		[1.15,.158*narrow,.106,0,.010],[1.31,.198*narrow,.126,0,.003],
		[1.39,.221*narrow,.098,0,.006],[1.43,.147*narrow,.080,0,.005],
		[1.455,.078,.064,0,.001]],shirt,0)
	_loft(s,[[1.442,.081,.065,0,.003],[1.475,.066,.059,0,0]],torso_dark,0)
	_loft(s,[[1.45,.061,.055,0,0],[1.55,.060,.058,0,-.002]],skin,0)
	# Hair/head/face, nose and ears. Front faces local -Z.
	_loft(s,[[1.526,.056,.053,0,-.008],[1.549,.083,.074,0,-.014],
		[1.59,.091,.084,0,-.015],[1.648,.098,.088,0,-.009],
		[1.696,.094,.082,0,-.004],[1.735,.075,.066,0,.001],
		[1.759,.035,.035,0,.003]],skin,0,14)
	_loft(s,[[1.676,.099,.091,0,.008],[1.72,.103,.099,0,.009],
		[1.763,.085,.077,0,.009],[1.786,.034,.034,0,.009]],
		hair,0,14)
	for side in [-1.0,1.0]:
		_ellipsoid(s,Vector3(side*.095,1.625,-.003),Vector3(.015,.026,.014),skin.darkened(.08),0,4,7)
		_ellipsoid(s,Vector3(side*.036,1.650,-.095),Vector3(.013,.006,.004),Color("#42322c"),0,4,7)
	_ellipsoid(s,Vector3(0,1.621,-.103),Vector3(.016,.023,.017),skin,0,5,8)
	_ellipsoid(s,Vector3(0,1.578,-.088),Vector3(.022,.004,.004),skin.darkened(.31),0,3,7)
	if style in [1,7,10]:
		_ellipsoid(s,Vector3(0,1.633,.075),Vector3(.082,.11,.065),hair,0,7,9)
	if style in [2,8]:
		_loft(s,[[1.73,.108,.10,0,0],[1.755,.108,.10,0,0],
			[1.815,.092,.079,0,0],[1.837,.035,.030,0,0]],shirt.darkened(.38),0)
		_ellipsoid(s,Vector3(0,1.749,-.10),Vector3(.095,.012,.072),shirt.darkened(.38),0,4,10)
	# Upper garments, sleeves, elbows and hands. Legs formed in the same way.
	for side in [-1.0,1.0]:
		var arm := 3 if side < 0 else 4
		var leg := 1 if side < 0 else 2
		var sx: float = side*.227*narrow
		_loft(s,[[1.02,.045,.047,sx+side*.043,0],[1.135,.064,.060,sx+side*.037,.005],
			[1.25,.078,.072,sx+side*.022,.008],[1.37,.078,.067,sx,.001],
			[1.423,.043,.044,sx-side*.025,0]],shirt,arm,10)
		var sleeve := skin if short_sleeve else shirt
		_loft(s,[[.795,.034,.036,sx+side*.057,-.018],
			[.88,.044,.046,sx+side*.053,-.012],[.991,.047,.049,sx+side*.043,0],
			[1.065,.051,.049,sx+side*.037,.004]],sleeve,arm,10)
		_ellipsoid(s,Vector3(sx+side*.056,.744,-.020),Vector3(.038,.075,.035),skin,arm,7,9)
		_ellipsoid(s,Vector3(sx+side*.026,.759,-.037),Vector3(.016,.041,.014),skin,arm,5,7)
		var lx: float = side*.104*narrow
		_loft(s,[[.126,.061,.067,lx,0],[.20,.069,.072,lx,.011],
			[.37,.083,.084,lx,.010],[.535,.085,.085,lx,.007],
			[.69,.10,.102,lx,0],[.86,.112,.119,lx-side*.010,0],
			[.95,.104,.107,lx-side*.009,.007]],pants,leg,12)
		_loft(s,[[.023,.072,.131,lx,-.054],[.041,.078,.14,lx,-.059],
			[.060,.078,.137,lx,-.059]],Color("#292b2f"),leg,10)
		_loft(s,[[.060,.076,.134,lx,-.058],[.102,.073,.13,lx,-.054],
			[.14,.066,.101,lx,-.025],[.18,.059,.069,lx,.002]],shoes,leg,10)
	# Clothing seams, pockets, a small backpack or contrasting shirt placket.
	if jacket:
		_loft(s,[[1.04,.012,.008,0,-.11],[1.16,.012,.008,0,-.11],
			[1.32,.013,.008,0,-.13],[1.41,.012,.008,0,-.091]],shirt.lightened(.23),0,7)
		for side in [-1.0,1.0]:
			_ellipsoid(s,Vector3(side*.102,1.13,-.105),Vector3(.040,.055,.012),torso_dark,0,5,8)
	if style in [3,6,9]:
		_ellipsoid(s,Vector3(0,1.20,.14),Vector3(.152,.226,.092),Color("#363d48"),0,8,12)
		for side in [-1.0,1.0]:
			_loft(s,[[1.03,.025,.013,side*.13,-.083],[1.18,.024,.012,side*.13,-.103],
				[1.37,.025,.013,side*.13,-.080],[1.424,.028,.017,side*.12,-.046]],Color("#4b4d55"),0,7)
	s.generate_normals()
	s.index()
	return s.commit()
