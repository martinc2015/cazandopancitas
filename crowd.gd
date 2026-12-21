extends Node3D
## Deterministic procedural pedestrians. A handful of MultiMeshes keeps draw calls low;
## the shader articulates shoulders, hips and knees on the GPU, with separate gait phases.
## All geometry and clothes are original, generated here.
const CITY_LIMIT := 100.0
const WALK_OFFSET := 7.70
const DISTANT_DRAW_M := 56.0
const PEDESTRIAN_COUNT := 528
const GROUND := 0.16
const VARIANTS := 12
const LOOKS := [
	["tank",   "#eab18b", "#3d2822", "#a99bd6", "#43658c", Vector3(.192,.126,.192), "bun"],
	["polo",   "#d7a17b", "#32231d", "#28616b", "#a58d66", Vector3(.224,.160,.192), "short"],
	["crop",   "#f0c199", "#a87b44", "#e4dedc", "#5781a1", Vector3(.185,.129,.186), "waves"],
	["hoodie", "#d29b78", "#4b3025", "#666976", "#355675", Vector3(.239,.177,.199), "short"],
	["sport",  "#a66747", "#28201d", "#297e74", "#656956", Vector3(.213,.140,.200), "braid"],
	["office", "#d8ae88", "#201c19", "#3c4d75", "#32353d", Vector3(.218,.152,.183), "short"],
	["dress",  "#925b43", "#30221e", "#daac42", "#876135", Vector3(.192,.134,.201), "curls"],
	["shorts", "#cc9875", "#39291e", "#a64a4a", "#414148", Vector3(.233,.162,.189), "cap"],
	["blouse", "#deb394", "#362724", "#88474d", "#384252", Vector3(.185,.138,.191), "bob"],
	["jacket", "#905c43", "#26221d", "#b5b1ac", "#35465f", Vector3(.232,.167,.197), "beard"],
	["denim",  "#d5ae92", "#77757a", "#5380a6", "#344d71", Vector3(.189,.145,.188), "silver"],
	["office", "#cda98c", "#a2a1a0", "#a3916b", "#53483e", Vector3(.216,.165,.190), "short"],
]
const WALK_SHADER := """
shader_type spatial;
render_mode cull_back;
varying vec4 cloth;
varying vec3 surface_pos;
varying float fabric;
vec2 turn(vec2 v, float a) {
	return mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a))) * v;
}
void hinge(inout vec3 p, inout vec3 n, float pivot, float angle) {
	p.yz = turn(p.yz-vec2(pivot,0.0),angle)+vec2(pivot,0.0);
	n.yz=turn(n.yz,angle);
}
void vertex(){
	surface_pos=VERTEX;
	fabric=floor(UV2.y*0.5);
	float cycle=TIME*(3.8+INSTANCE_CUSTOM.g*2.4)+INSTANCE_CUSTOM.r*6.283185;
	float side=(UV2.x==1.0 || UV2.x==3.0)?1.0:-1.0;
	float swing=sin(cycle)*side;
	float amp=0.72+INSTANCE_CUSTOM.b*0.28;
	if(UV2.x==1.0 || UV2.x==2.0){
		if(VERTEX.y<0.54){ hinge(VERTEX,NORMAL,0.54,-max(0.0,-swing)*0.60*amp); }
		hinge(VERTEX,NORMAL,0.94,swing*0.38*amp);
	} else if(UV2.x==3.0 || UV2.x==4.0){
		if(VERTEX.y<1.02){ hinge(VERTEX,NORMAL,1.02,0.13+max(0.0,swing)*0.12); }
		hinge(VERTEX,NORMAL,1.40,-swing*0.30*amp);
	}
	VERTEX.y += 0.012+0.012*abs(cos(cycle*2.0+0.4));
	cloth=vec4(UV,mod(UV2.y,2.0),1.0);
}
void fragment(){
	vec3 tint=cloth.rgb;
	float detail=1.0-smoothstep(5.0,14.0,length(VERTEX));
	if(fabric > 0.5){
		float weave=sin((surface_pos.x+surface_pos.z)*87.0)*sin(surface_pos.y*103.0);
		tint*=1.0+0.018*weave*detail;
	}
	if(fabric > 1.5){
		vec2 floral=fract(vec2(atan(surface_pos.x,surface_pos.z)*2.1,surface_pos.y*23.0))-0.5;
		float spot=1.0-smoothstep(0.13,0.25,length(floral));
		tint=mix(tint,vec3(0.92,0.83,0.56),spot*0.55*detail);
	}
	ALBEDO=tint;
	// A small ambient floor keeps fabric colors readable in deep street shadows.
	EMISSION=tint*0.17;
	ROUGHNESS=0.84;
	SPECULAR=0.29;
}
"""
var player: Node3D
var rng := RandomNumberGenerator.new()
var batches: Array[MultiMesh] = []
var walkers: Array[Dictionary] = []
var visible_slots := PackedInt32Array()

func setup(target: Node3D, count: int = PEDESTRIAN_COUNT) -> void:
	if not walkers.is_empty():
		return
	player = target
	rng.seed = 952438
	visible_slots.resize(VARIANTS)
	var shader := Shader.new()
	shader.code = WALK_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = shader
	for style in VARIANTS:
		if OS.has_feature("web") and style > 0 and style % 4 == 0:
			await get_tree().process_frame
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
		route.merge({"type":type,"yaw":yaw,"lane_shift":false,
			"tall":rng.randf_range(0.88,1.12),"wide":rng.randf_range(0.88,1.13)},true)
		route.gait = Color(rng.randf(),route.speed/1.75,rng.randf(),1.0)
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
		base = -12.75 if track == 0 else -20.2
		lo = 10.8
		hi = 22.2
		lane_width = 0.37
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

func _physics_process(delta: float) -> void:
	if walkers.is_empty() or not is_instance_valid(player):
		return
	visible_slots.fill(0)
	var target := Vector2(player.global_position.x, player.global_position.z)
	for npc in walkers:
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
		# Pedestrians are visual inhabitants. They neither impede nor steer the player.
		npc.at = next_at
		npc.fixed = next_fixed
		var here := Vector2(next_fixed,next_at) if npc.along_z else Vector2(next_at,next_fixed)
		var yaw: float = (PI if npc.sign > 0 else 0.0) if npc.along_z else (-PI/2 if npc.sign > 0 else PI/2)
		npc.yaw = lerp_angle(npc.yaw,yaw,minf(1.0,delta*5.0))
		if here.distance_squared_to(target) <= DISTANT_DRAW_M*DISTANT_DRAW_M:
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
	batches[style].set_instance_custom_data(slot,npc.gait)
	batches[style].set_instance_transform(slot,Transform3D(rot,Vector3(here.x,GROUND,here.y)))

# Loft surfaces use elliptical hand-authored profiles for human silhouettes. Each
# ring is [height, half-width, half-depth, center-x, center-z]; part tags feed gait.
func _loft(s: SurfaceTool, rings: Array, tint: Color, limb: int, segments: int = 12, fabric: float = 0.0) -> void:
	# Store color in mesh attributes independently of MultiMesh instance colors on WebGL.
	s.set_uv(Vector2(tint.r,tint.g))
	s.set_uv2(Vector2(float(limb),fabric*2.0+tint.b))
	# Every contour point is shared by up to six triangles. Compute it once.
	var points := PackedVector3Array()
	points.resize(rings.size()*segments)
	for j in rings.size():
		for n in segments:
			points[j*segments+n] = _point(rings[j], n, segments)
	for j in range(rings.size()-1):
		var row := j*segments
		var upper := row+segments
		for n in segments:
			var next := (n+1)%segments
			var a := points[row+n]
			var b := points[row+next]
			var c := points[upper+next]
			var d := points[upper+n]
			s.add_vertex(a); s.add_vertex(b); s.add_vertex(d)
			s.add_vertex(b); s.add_vertex(c); s.add_vertex(d)
	var first: Array = rings[0]
	var last: Array = rings[-1]
	var bottom_center := Vector3(first[3],first[0],first[4])
	var top_center := Vector3(last[3],last[0],last[4])
	var top_row := (rings.size()-1)*segments
	for n in segments:
		var next := (n+1)%segments
		s.add_vertex(bottom_center)
		s.add_vertex(points[next]); s.add_vertex(points[n])
		s.add_vertex(top_center)
		s.add_vertex(points[top_row+n]); s.add_vertex(points[top_row+next])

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

func _look(style: int) -> Dictionary:
	var row: Array = LOOKS[style]
	return {"garment":row[0], "skin":Color(row[1]), "hair":Color(row[2]),
		"top":Color(row[3]), "bottom":Color(row[4]), "body":row[5], "haircut":row[6]}

func _person(style: int, mat: Material) -> ArrayMesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	s.set_material(mat)
	var look := _look(style)
	var kind: String = look.garment
	var skin: Color = look.skin
	var hair: Color = look.hair
	var top: Color = look.top
	var pants: Color = look.bottom
	var cut: String = look.haircut
	var frame: Vector3 = look.body # shoulders, waist, hips
	var shoulders := frame.x
	var waist := frame.y
	var hips := frame.z
	var cropped := kind in ["tank", "crop", "sport"]
	var dress := kind == "dress"
	var short_legs := kind in ["sport","crop","shorts","dress"]
	var long_sleeves := kind in ["hoodie","denim","jacket","blouse","office"]
	var sleeveless := kind in ["tank","sport","dress"]
	var bottom_line := 1.02 if cropped else 1.04
	var shoe := Color("#e5e3d9") if kind in ["tank","crop","sport","hoodie","shorts","jacket"] else Color("#47332a")
	var material_id := 2.0 if dress else 1.0
	# Separate body and fitted garment surfaces: no photographic planes or projections.
	_loft(s, [[.86,hips*.87,.108,0,0],[.94,hips,.121,0,.007],
		[1.025,hips*.91,.103,0,.007],[1.06,waist+.014,.097,0,.005]],pants,0,12,1.0)
	if cropped:
		_loft(s,[[bottom_line,waist+.014,.099,0,.005],[1.112,waist,.099,0,.004],
			[1.197,waist+.010,.109,0,.000],[1.222,waist+.018,.113,0,.000]],skin,0)
		_loft(s,[[1.051,waist+.019,.102,0,.005],[1.074,waist+.014,.100,0,.005]],pants.darkened(.16),0,12,1.0)
	var hem := 1.208 if cropped else (1.098 if dress else .994)
	_loft(s,[[hem,waist+.017,.113,0,.003],[maxf(hem+.025,1.163),waist+.019,.113,0,0],
		[1.303,shoulders*.88,.132,0,-.007],[1.377,shoulders,.100,0,.002],
		[1.434,shoulders*.72,.073,0,.003],[1.463,.075,.063,0,.001]],top,0,12,material_id)
	if dress:
		_loft(s,[[.663,hips*1.34,.174,0,.005],[.705,hips*1.29,.170,0,.005],
			[.825,hips*1.13,.145,0,.005],[.975,hips*.99,.127,0,.005],
			[1.110,waist+.021,.114,0,.004]],top,0,14,2.0)
	# Different necklines and collar/fastener details distinguish similar colors at street distance.
	_loft(s,[[1.455,.059,.058,0,0],[1.548,.057,.056,0,-.004]],skin,0,10)
	var collar := top.darkened(.19)
	if kind in ["polo","office","blouse","denim","jacket","hoodie"]:
		_loft(s,[[1.417,.105,.076,0,.005],[1.481,.085,.070,0,.006]],collar,0,10,1.0)
		_loft(s,[[1.035,.010,.013,0,-.105],[1.185,.009,.011,0,-.116],
			[1.343,.009,.010,0,-.114],[1.421,.009,.011,0,-.076]],top.lightened(.30),0,6,1.0)
	if kind == "hoodie":
		_loft(s,[[1.344,.101,.070,0,.068],[1.444,.111,.082,0,.073],
			[1.502,.083,.064,0,.062]],collar,0,10,1.0)
	if kind in ["tank","sport","dress"]:
		for side in [-1.0,1.0]:
			_loft(s,[[1.394,.022,.007,side*.100,-.077],[1.457,.025,.012,side*.101,-.030],
				[1.471,.022,.012,side*.091,.027]],top.lightened(.07),0,6,material_id)
	# Face volume, protruding nose and ears, and individual hair silhouettes.
	_loft(s,[[1.524,.046,.054,0,-.011],[1.552,.072,.072,0,-.015],
		[1.594,.090,.086,0,-.011],[1.651,.094,.088,0,-.009],[1.701,.086,.079,0,.000],
		[1.737,.067,.065,0,.005],[1.762,.035,.032,0,.006]],skin,0,14)
	_loft(s,[[1.676,.097,.089,0,.009],[1.716,.101,.099,0,.011],
		[1.762,.081,.074,0,.011],[1.785,.036,.034,0,.012]],hair,0,14)
	for side in [-1.0,1.0]:
		_ellipsoid(s,Vector3(side*.091,1.621,-.003),Vector3(.015,.024,.014),skin.darkened(.07),0,3,7)
		_ellipsoid(s,Vector3(side*.035,1.647,-.091),Vector3(.014,.006,.005),Color("#ddd6c9"),0,3,7)
		_ellipsoid(s,Vector3(side*.036,1.647,-.095),Vector3(.006,.006,.004),hair.darkened(.28),0,3,6)
		_ellipsoid(s,Vector3(side*.035,1.664,-.090),Vector3(.016,.003,.004),hair.darkened(.17),0,3,6)
	_ellipsoid(s,Vector3(0,1.620,-.103),Vector3(.015,.022,.016),skin,0,4,8)
	_ellipsoid(s,Vector3(0,1.574,-.081),Vector3(.018,.005,.006),skin.darkened(.27),0,3,7)
	match cut:
		"bun":
			_ellipsoid(s,Vector3(0,1.784,.051),Vector3(.053,.049,.055),hair,0,5,9)
		"waves", "bob", "silver", "curls", "braid":
			var length_h := .18 if cut in ["waves","braid"] else .105
			_ellipsoid(s,Vector3(0,1.613,.066),Vector3(.097,length_h,.063),hair,0,5,9)
			for side in [-1.0,1.0]:
				_ellipsoid(s,Vector3(side*.081,1.611,.010),Vector3(.039,length_h*.78,.050),hair,0,5,8)
				if cut == "curls":
					_ellipsoid(s,Vector3(side*.092,1.684,.012),Vector3(.046,.057,.048),hair.lightened(.06),0,4,7)
			if cut == "braid":
				_loft(s,[[1.315,.020,.018,-.131,-.078],[1.399,.029,.024,-.133,-.069],
					[1.505,.039,.032,-.107,-.047],[1.625,.041,.037,-.083,0]],hair,0,8)
		"cap":
			_loft(s,[[1.715,.107,.099,0,0],[1.745,.108,.104,0,0],
				[1.790,.083,.074,0,0],[1.805,.041,.038,0,0]],Color("#263449"),0,12,1.0)
			_ellipsoid(s,Vector3(0,1.731,.106),Vector3(.090,.011,.069),Color("#263449"),0,4,8)
		"beard":
			_ellipsoid(s,Vector3(0,1.556,-.036),Vector3(.065,.029,.055),hair,0,4,8)
	# Same limb tags and pivots as before; separate cloth from the exposed arms and knees.
	for side in [-1.0,1.0]:
		var arm := 3 if side < 0 else 4
		var leg := 1 if side < 0 else 2
		var sx: float = side*(shoulders-.013)
		var sleeve_end := 1.150
		if sleeveless:
			sleeve_end = 1.352
		elif long_sleeves:
			sleeve_end = .816 if kind in ["hoodie","denim","jacket"] else .945
		var arm_r := .065 if shoulders <= .21 else .074
		_loft(s,[[sleeve_end,arm_r*.75,arm_r*.78,sx+side*.035,.004],
			[maxf(sleeve_end+.026,1.245),arm_r,arm_r*.92,sx+side*.021,.007],
			[1.374,arm_r*.91,arm_r*.88,sx,.000],
			[1.417,arm_r*.64,arm_r*.69,sx-side*.021,.001],
			[1.441,arm_r*.27,arm_r*.38,sx-side*.030,.004]],skin if sleeveless else top,arm,10,0.0 if sleeveless else 1.0)
		if sleeve_end > .818:
			_loft(s,[[.791,.030,.033,sx+side*.053,-.017],[lerpf(.791,sleeve_end,.40),.040,.043,sx+side*.047,-.009],
				[lerpf(.791,sleeve_end,.78),.046,.046,sx+side*.039,-.002],[sleeve_end+.011,arm_r*.74,arm_r*.77,sx+side*.034,.004]],
				skin,arm,10)
		_ellipsoid(s,Vector3(sx+side*.050,.750,-.019),Vector3(.032,.064,.031),skin,arm,5,8)
		var lx: float = side*hips*.57
		var shin := .058 if hips <= .191 else .065
		var fabric_start := .735 if kind in ["crop","dress"] else .596 if short_legs else .134
		if short_legs:
			_loft(s,[[.133,shin*.76,.058,lx,.002],[.266,shin,.066,lx,.013],
				[.483,shin*1.16,.071,lx,.008],[fabric_start+.007,.091,.095,lx,0]],skin,leg,10)
		_loft(s,[[fabric_start,shin if not short_legs else .094,.081,lx,.005],
			[maxf(fabric_start+.019,.412),.086,.087,lx,.010],
			[maxf(fabric_start+.032,.663),.096,.098,lx,.004],[.864,.107,.112,lx-side*.007,0],
			[.934,.092,.104,lx-side*.017,.004]],pants,leg,10,1.0)
		_loft(s,[[.023,.071,.126,lx,-.050],[.051,.075,.133,lx,-.056],[.068,.074,.133,lx,-.056]],
			Color("#46444a"),leg,9)
		_loft(s,[[.067,.074,.131,lx,-.054],[.109,.071,.127,lx,-.051],
			[.144,.064,.096,lx,-.026],[.168,.056,.069,lx,.002]],shoe,leg,9)
		if kind == "jacket":
			_ellipsoid(s,Vector3(side*.088,1.16,-.109),Vector3(.041,.042,.008),collar,0,4,7)
	s.generate_normals()
	s.index()
	return s.commit()
