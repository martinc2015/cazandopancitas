extends Node3D
## Deterministic procedural pedestrians. A handful of MultiMeshes keeps draw calls low;
## the shader articulates shoulders, hips and knees on the GPU, with separate gait phases.
## All geometry and clothes are original, generated here.
const NpcFace := preload("res://npc_face.gd")
const CITY_LIMIT := 100.0
const WALK_OFFSET := 7.70
const DISTANT_DRAW_M := 56.0
const PEDESTRIAN_COUNT := 528
const GROUND := 0.16
const VARIANTS := 16
const NEAR_LOD_M := 11.5
const LOD_HYSTERESIS_M := 1.0
const PIERCINGS := ["","aro_plata","barra_dorada","gema_azul"]
const TATTOOS := ["","luna","ramita","flores_cintura"]
const LOOKS := [
	["tank",   "#eab18b", "#3d2822", "#a99bd6", "#43658c", Vector3(.192,.126,.192), "bun"],
	["polo",   "#d7a17b", "#32231d", "#28616b", "#a58d66", Vector3(.224,.160,.192), "short"],
	["crop",   "#f0c199", "#a87b44", "#e4dedc", "#5781a1", Vector3(.185,.129,.186), "waves"],
	["hoodie", "#d29b78", "#4b3025", "#666976", "#355675", Vector3(.239,.177,.199), "short"],
	["sport",  "#a66747", "#28201d", "#297e74", "#656956", Vector3(.213,.140,.200), "braid"],
	["office", "#d8ae88", "#201c19", "#3c4d75", "#32353d", Vector3(.218,.152,.183), "short"],
	["dress",  "#925b43", "#30221e", "#daac42", "#876135", Vector3(.192,.134,.201), "curls"],
	["shorts", "#cc9875", "#39291e", "#a64a4a", "#414148", Vector3(.233,.162,.189), "cap"],
	["blouse", "#deb394", "#362724", "#88474d", "#384252", Vector3(.181,.133,.197), "bob"],
	["jacket", "#905c43", "#26221d", "#b5b1ac", "#35465f", Vector3(.232,.167,.197), "beard"],
	["denim",  "#d5ae92", "#77757a", "#5380a6", "#344d71", Vector3(.189,.145,.188), "silver"],
	["office", "#cda98c", "#a2a1a0", "#a3916b", "#53483e", Vector3(.216,.165,.190), "short"],
	["crop",   "#b77b5d", "#412921", "#bd6b72", "#303c4f", Vector3(.198,.133,.211), "bob"],
	["overshirt","#b7896c","#342820","#80795b","#504758",Vector3(.248,.179,.212),"beard"],
	["denim",  "#a37057", "#4a362f", "#565376", "#6d6957", Vector3(.215,.174,.234), "curls"],
	["polo",   "#d3a68a", "#493132", "#8c5059", "#3f5259", Vector3(.214,.155,.184), "short"],
]
const WALK_SHADER := """
shader_type spatial;
render_mode cull_back;
varying vec4 cloth;
varying vec3 surface_pos;
varying float fabric;
varying float adornment;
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
	adornment=floor(INSTANCE_CUSTOM.a*32.0+0.5);
	if(fabric>6.5 && fabric<7.5 && VERTEX.z < -0.045 && adornment>=16.0){
		float lobe=exp(-pow((abs(VERTEX.x)-0.035)*44.0,2.0));
		float row=cos((VERTEX.y-1.122)*108.0)*0.42+0.58;
		VERTEX.z-=lobe*row*0.006;
	}
	vec3 rest = VERTEX;
	float cycle=TIME*(3.35+INSTANCE_CUSTOM.g*2.9)+INSTANCE_CUSTOM.r*6.283185;
	float side=(UV2.x==1.0 || UV2.x==3.0)?1.0:-1.0;
	float swing=sin(cycle)*side;
	float amp=0.83+INSTANCE_CUSTOM.b*0.30;
	if(UV2.x==1.0 || UV2.x==2.0){
		if(rest.y<0.17){ hinge(VERTEX,NORMAL,0.13,clamp(-swing*0.30, -0.12, 0.24)); }
		if(rest.y<0.53){ hinge(VERTEX,NORMAL,0.53,-pow(max(0.0,-swing),1.48)*0.64*amp); }
		hinge(VERTEX,NORMAL,0.94,swing*0.33*amp);
	} else if(UV2.x==3.0 || UV2.x==4.0){
		if(rest.y<1.04){ hinge(VERTEX,NORMAL,1.04,0.14+max(0.0,swing)*0.17); }
		hinge(VERTEX,NORMAL,1.39,-swing*0.26*amp);
	}
	// Gentle contralateral torso rotation and pelvis weight shift; head stays level.
	float upper=smoothstep(0.88,1.40,rest.y);
	float chest=upper*(1.0-0.62*smoothstep(1.45,1.69,rest.y));
	float torsion=sin(cycle+0.25)*chest*0.075*amp;
	VERTEX.xz=turn(VERTEX.xz,torsion);
	NORMAL.xz=turn(NORMAL.xz,torsion);
	VERTEX.x+=cos(cycle)*0.014*upper;
	VERTEX.y+=0.018+0.010*cos(cycle*2.0-0.35)*amp;
	cloth=vec4(UV,mod(UV2.y,2.0),1.0);
}
void fragment(){
	vec3 tint=cloth.rgb;
	float detail=1.0-smoothstep(3.8,11.0,length(VERTEX));
	float rough=0.73;
	float spec=0.30;
	vec3 p=surface_pos;
	if(fabric<0.5 || fabric>6.5){
		float soft=sin(p.x*62.0+p.z*47.0)*sin(p.y*69.0);
		tint*=1.0+0.024*soft*detail;
		rough=0.59;
		spec=0.32;
	} else if(fabric<3.5){
		float weave=sin((p.x+p.z)*104.0)*sin(p.y*124.0);
		float fold=sin(p.y*29.0+p.x*13.0+sin(p.x*20.0)*0.72)*sin(p.y*47.0-p.z*17.0);
		tint*=1.0+(0.019*weave+0.031*fold)*detail;
		if(fabric>2.5){
			tint*=1.0+0.09*clamp(0.85-abs(p.z)*4.3,0.0,1.0)*detail;
			rough=0.86;
		} else if(fabric>1.5){
			vec2 floral=fract(vec2(atan(p.x,p.z)*2.2,p.y*27.0))-0.5;
			float flower=1.0-smoothstep(0.10,0.24,length(floral)+0.050*cos(atan(floral.y,floral.x)*5.0));
			tint=mix(tint,vec3(0.92,0.83,0.56),flower*0.63*detail);
		}
	} else if(fabric<4.5){
		float strand=sin(atan(p.x,p.z)*53.0+p.y*29.0)*sin(p.y*81.0);
		tint*=1.0+0.082*strand*detail;
		rough=0.52;
		spec=0.46;
	} else if(fabric<5.5){
		tint*=1.0+0.055*sin(p.z*169.0)*detail;
		rough=0.86;
	} else {
		tint*=1.0+0.04*sin((p.z+p.y)*145.0)*detail;
		rough=0.42;
		spec=0.43;
	}
	if(fabric>6.5 && fabric<7.5 && p.z < -0.052 && detail>0.06){
		float tattoo=mod(adornment,4.0);
		float pierce=mod(floor(adornment/4.0),4.0);
		if(adornment>=16.0){
			float lobe=exp(-pow((abs(p.x)-0.038)*29.0,2.0));
			float row=cos((p.y-1.128)*112.0);
			tint*=1.0+(0.044*row*lobe-0.052*exp(-pow(p.x*70.0,2.0)))*detail;
		}
		float ink=0.0;
		if(tattoo>0.5 && tattoo<1.5){
			vec2 q=vec2(p.x+0.052,p.y-1.154);
			ink=(1.0-smoothstep(.011,.014,length(q)))*smoothstep(.009,.013,length(q-vec2(.004,.003)));
		} else if(tattoo>1.5 && tattoo<2.5){
			vec2 q=vec2(p.x-0.047,p.y-1.117);
			float stem=abs(q.x-q.y*.54);
			ink=(1.0-smoothstep(.001,.003,stem))*(1.0-smoothstep(.021,.027,abs(q.y)));
			for(int k=0;k<3;k++){
				vec2 leaf=q-vec2((float(k)-1.0)*.013,(float(k)-1.0)*.013);
				ink=max(ink,(1.0-smoothstep(.008,.012,length(leaf*vec2(.85,1.72))))*.85);
			}
		} else if(tattoo>2.5){
			vec2 q=vec2(p.x-0.074,p.y-1.115);
			float a=atan(q.y,q.x);
			float petal=abs(length(q)-(.021+.006*cos(a*5.0)));
			ink=(1.0-smoothstep(.0018,.0036,petal))*(1.0-smoothstep(.045,.056,length(q)));
			ink=max(ink,(1.0-smoothstep(.002,.004,abs(q.y+q.x*.44)))*(1.0-smoothstep(.034,.046,abs(q.x))));
		}
		tint=mix(tint,vec3(.107,.126,.145),ink*detail*.77);
		float jewel=0.0;
		vec3 metal=vec3(.73,.83,.87);
		vec2 navel=vec2(p.x,p.y-1.128);
		if(pierce>0.5 && pierce<1.5){
			jewel=(1.0-smoothstep(.0011,.0024,abs(length(navel-vec2(0,-.006))-.0065)))*step(-.012,navel.y);
		} else if(pierce>1.5 && pierce<2.5){
			metal=vec3(.86,.66,.27);
			jewel=max(1.0-smoothstep(.003,.005,length(navel-vec2(0,.007))),1.0-smoothstep(.0035,.0054,length(navel+vec2(0,.006))));
		} else if(pierce>2.5){
			metal=vec3(.26,.69,.82);
			jewel=1.0-smoothstep(.005,.0075,abs(navel.x)+abs(navel.y+.004));
		}
		tint=mix(tint,metal,jewel*max(detail*.88,0.13));
		rough=mix(rough,.27,jewel);
		spec=mix(spec,.65,jewel);
	}
	ALBEDO=tint;
	EMISSION=tint*(0.15+0.035*step(0.5,fabric));
	ROUGHNESS=rough;
	SPECULAR=spec;
}
"""
var player: Node3D
var rng := RandomNumberGenerator.new()
var batches: Array[MultiMesh] = []
var walkers: Array[Dictionary] = []
var visible_slots := PackedInt32Array()
var mesh_far := false

func setup(target: Node3D, count: int = PEDESTRIAN_COUNT) -> void:
	if not walkers.is_empty():
		return
	player = target
	rng.seed = 952438
	visible_slots.resize(VARIANTS*2)
	var shader := Shader.new()
	shader.code = WALK_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = shader
	for batch in range(VARIANTS*2):
		var style := batch%VARIANTS
		var far := batch>=VARIANTS
		if OS.has_feature("web") and batch>0 and batch%8==0:
			await get_tree().process_frame
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		var source := mesh_asset(style,far)
		mm.mesh = load(source) as ArrayMesh if ResourceLoader.exists(source) else _person(style,null,far)
		mm.instance_count = maxi(0,int(ceil(float(count) / float(VARIANTS))))
		mm.visible_instance_count = 0
		var mesh := MultiMeshInstance3D.new()
		mesh.name = "Pedestrians_%02d_%s" % [style,"far" if far else "near"]
		mesh.material_override = mat
		mesh.multimesh = mm
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if far else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		# Shared generous bounds guarantee moving NPCs remain inside their batch AABB.
		mm.custom_aabb = AABB(Vector3(-CITY_LIMIT-8, -0.5, -CITY_LIMIT-8),
			Vector3(2*CITY_LIMIT+16, 4, 2*CITY_LIMIT+16))
		add_child(mesh)
		batches.append(mm)
	for i in count:
		var route := route_at(i % PEDESTRIAN_COUNT)
		# Mix appearances per lane without changing the balanced per-style capacities.
		var type := (i*9+int(i/VARIANTS)*7) % VARIANTS
		var appearance := _look(type)
		var marks := abdomen_details(i,appearance.abdomen_expuesto)
		var sign_move: float = route.sign
		var yaw := (PI if sign_move > 0 else 0.0) if route.along_z else (-PI/2 if sign_move > 0 else PI/2)
		route.merge({"type":type,"yaw":yaw,"lane_shift":false,"far_lod":true,
			"adult":appearance.adult,"presentation":appearance.presentation,"abdomen_expuesto":appearance.abdomen_expuesto,
			"tall":rng.randf_range(0.87,1.13) * (0.98 if appearance.presentation == "mujer" else 1.03),
			"wide":rng.randf_range(0.86,1.16)},true)
		route.merge(marks,true)
		route.gait = Color(rng.randf(),route.speed/1.75,rng.randf(),float(marks.adornment)/32.0)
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
		var distance_squared := here.distance_squared_to(target)
		if distance_squared <= DISTANT_DRAW_M*DISTANT_DRAW_M:
			var threshold := NEAR_LOD_M - LOD_HYSTERESIS_M if npc.far_lod else NEAR_LOD_M + LOD_HYSTERESIS_M
			npc.far_lod = distance_squared > threshold*threshold
			_push_visible(npc,here,npc.far_lod)
	for style in range(VARIANTS*2):
		if batches[style].visible_instance_count != visible_slots[style]:
			batches[style].visible_instance_count = visible_slots[style]

# Pack only nearby pedestrians into the shared meshes. Off-range walkers still
# advance on their routes, but don't submit even hidden or degenerate triangles.
func _push_visible(npc: Dictionary, here: Vector2, far: bool) -> void:
	var style: int = npc.type + (VARIANTS if far else 0)
	var slot := visible_slots[style]
	visible_slots[style] += 1
	var rot := Basis(Vector3.UP,npc.yaw).scaled_local(Vector3(npc.wide,npc.tall,npc.wide))
	batches[style].set_instance_custom_data(slot,npc.gait)
	batches[style].set_instance_transform(slot,Transform3D(rot,Vector3(here.x,GROUND,here.y)))

static func mesh_asset(style: int, far: bool) -> String:
	return "res://assets/peatones/modelo_%02d_%s.res" % [style,"lejos" if far else "cerca"]

# Loft surfaces use elliptical hand-authored profiles for human silhouettes. Each
# ring is [height, half-width, half-depth, center-x, center-z]; part tags feed gait.
func _loft(s: SurfaceTool, rings: Array, tint: Color, limb: int, segments: int = 12, fabric: float = 0.0) -> void:
	if mesh_far:
		segments = maxi(4,int(ceil(float(segments)*0.56)))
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

func _ellipsoid(s: SurfaceTool, center: Vector3, radii: Vector3, color: Color, limb: int, steps: int=8, segments: int=10, fabric: float=0.0) -> void:
	if mesh_far:
		steps = maxi(2,int(ceil(float(steps)*0.62)))
	var rings := []
	for k in range(steps+1):
		var a := -PI/2+PI*float(k)/float(steps)
		var r := maxf(0.001,cos(a))
		rings.append([center.y+radii.y*sin(a),radii.x*r,radii.z*r,center.x,center.z])
	_loft(s,rings,color,limb,segments,fabric)

func _look(style: int) -> Dictionary:
	var row: Array = LOOKS[style]
	var woman := style in [0,2,4,6,8,10,12,14]
	var exposed: bool = woman and row[0] in ["tank","crop","sport"]
	return {"garment":row[0], "skin":Color(row[1]), "hair":Color(row[2]),
		"top":Color(row[3]), "bottom":Color(row[4]), "body":row[5], "haircut":row[6],
		"adult":true,"presentation":"mujer" if woman else "hombre","abdomen_expuesto":exposed}

# Independent, deterministic visual traits, suitable for game logic later.
func abdomen_details(serial: int, visible: bool) -> Dictionary:
	var roll := absi((serial*17431) ^ (serial*serial*19) ^ (serial>>2))
	var athletic := visible and roll % 9 < 3
	var pierce := int(roll/11.0) % 4 if visible and roll % 7 < 4 else 0
	var ink := int(roll/61.0) % 4 if visible and roll % 10 < 5 else 0
	return {"pancita_visible":visible,"abdominales":athletic,"piercing":PIERCINGS[pierce],
		"tatuaje":TATTOOS[ink],"adornment":ink+4*pierce+(16 if athletic else 0)}

func _person(style: int, mat: Material, far_lod := false) -> ArrayMesh:
	mesh_far = far_lod
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	if mat != null:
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
	var cropped: bool = look.abdomen_expuesto
	var dress := kind == "dress"
	var short_legs := kind in ["sport","shorts","dress"] or style == 2
	var long_sleeves := kind in ["hoodie","denim","jacket","blouse","office","overshirt"]
	var sleeveless := kind in ["tank","sport","dress"]
	var bottom_line := 1.072
	var shoe := Color("#e5e3d9") if kind in ["tank","crop","sport","hoodie","shorts","jacket"] else Color("#47332a")
	var material_id := 2.0 if dress else 3.0 if kind == "denim" else 1.0
	var trousers_fabric := 3.0 if style in [0,2,3,8,9,10,12] else 1.0
	# Separate body and fitted garment surfaces: no photographic planes or projections.
	_loft(s, [[.86,hips*.87,.108,0,0],[.94,hips,.121,0,.007],
		[1.025,hips*.91,.103,0,.007],[1.058,waist+.017,.101,0,.005]],pants,0,12,trousers_fabric)
	if cropped:
		_loft(s,[[bottom_line,waist+.016,.099,0,.005],[1.094,waist+.002,.103,0,.001],
			[1.116,waist+.001,.099,0,0],[1.135,waist,.098,0,0],[1.160,waist+.002,.099,0,0],[1.181,waist+.007,.103,0,.001],
			[1.203,waist+.010,.105,0,0],[1.223,waist+.015,.108,0,0]],skin,0,20,7.0)
		_loft(s,[[1.058,waist+.017,.101,0,.005],[1.071,waist+.016,.099,0,.005]],pants.darkened(.16),0,12,trousers_fabric)
		# Small soft-ring recess defined in 3D; not a sticker across the whole torso.
		if not mesh_far:
			_ellipsoid(s,Vector3(0,1.128,-.096),Vector3(.010,.007,.003),skin.darkened(.13),0,4,9,7.0)
			_ellipsoid(s,Vector3(0,1.129,-.098),Vector3(.0048,.0034,.0024),skin.darkened(.30),0,3,7,7.0)
	var hem := 1.221 if cropped else (1.098 if dress else .994)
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
	if kind in ["polo","office","blouse","denim","jacket","hoodie","overshirt"]:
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
	NpcFace.append_head(s, style, skin, hair, cut, kind, mesh_far)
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
		if sleeveless:
			_ellipsoid(s,Vector3(sx-side*.016,1.36,.004),Vector3(.050,.062,.058),skin,arm,5,10)
		if sleeve_end > .818:
			_loft(s,[[.791,.030,.033,sx+side*.053,-.017],[lerpf(.791,sleeve_end,.40),.040,.043,sx+side*.047,-.009],
				[lerpf(.791,sleeve_end,.78),.046,.046,sx+side*.039,-.002],[sleeve_end+.011,arm_r*.74,arm_r*.77,sx+side*.034,.004]],
				skin,arm,10)
		_make_hand(s,Vector3(sx+side*.053,.781,-.017),side,skin,arm,style)
		var lx: float = side*hips*.57
		var shin := .058 if hips <= .191 else .065
		var fabric_start := .735 if kind in ["crop","dress"] else .596 if short_legs else .134
		if short_legs:
			_loft(s,[[.133,shin*.76,.058,lx,.002],[.266,shin,.066,lx,.013],
				[.483,shin*1.16,.071,lx,.008],[fabric_start+.007,.091,.095,lx,0]],skin,leg,10)
		_loft(s,[[fabric_start,shin if not short_legs else .094,.081,lx,.005],
			[maxf(fabric_start+.019,.412),.086,.087,lx,.010],
			[maxf(fabric_start+.032,.663),.096,.098,lx,.004],[.864,.107,.112,lx-side*.007,0],
			[.934,.092,.104,lx-side*.017,.004]],pants,leg,10,trousers_fabric)
		_make_shoe(s,lx,shoe,leg,kind)
		if kind in ["jacket","overshirt","denim"]:
			_ellipsoid(s,Vector3(side*.088,1.21,-.104),Vector3(.039,.046,.008),collar,0,4,8)
			_ellipsoid(s,Vector3(side*.088,1.255,-.111),Vector3(.043,.013,.009),top.lightened(.16),0,3,7)
	if not mesh_far:
		_style_seams(s,kind,style,top,pants,waist,hips,hem)
	s.generate_normals()
	s.index()
	return s.commit()

func _make_hand(s: SurfaceTool, at: Vector3, side: float, skin: Color, arm: int, style: int) -> void:
	_loft(s,[[at.y-.052,.021,.020,at.x,at.z-.011],[at.y-.030,.028,.021,at.x,at.z-.003],
		[at.y+.010,.026,.024,at.x,at.z],[at.y+.037,.024,.025,at.x-side*.004,at.z+.002]],skin,arm,9)
	_ellipsoid(s,at+Vector3(-side*.024,-.018,-.014),Vector3(.011,.026,.012),skin.lightened(.035),arm,4,7)
	if mesh_far:
		return
	for finger in range(4):
		var x := at.x+(float(finger)-1.5)*.012
		var y := at.y-.050-.005*float(2-abs(1-finger))
		_loft(s,[[y-.020,.0047,.0056,x-side*.002,at.z-.021],[y-.003,.0060,.0076,x,at.z-.013],
			[y+.021,.0070,.0078,x,at.z-.005]],skin,arm,6)
	if style in [1,4,7,11,13] and side < 0.0:
		_ellipsoid(s,at+Vector3(0,.024,0),Vector3(.027,.009,.028),Color("#343642"),arm,4,7)
		_ellipsoid(s,at+Vector3(-.009,.025,-.026),Vector3(.012,.009,.004),Color("#a9b3b0"),arm,3,6)

func _make_shoe(s: SurfaceTool, lx: float, tint: Color, leg: int, kind: String) -> void:
	var sneaker := kind in ["tank","crop","sport","hoodie","shorts","jacket","denim"]
	var sole := Color("#dad6c7") if sneaker else Color("#302925")
	_loft(s,[[.023,.064,.121,lx,-.048],[.040,.072,.132,lx,-.053],[.057,.070,.129,lx,-.053]],sole,leg,11,5.0)
	_loft(s,[[.055,.070,.129,lx,-.051],[.083,.069,.125,lx,-.053],
		[.115,.062,.109,lx,-.033],[.146,.054,.076,lx,-.007],[.168,.052,.064,lx,.001]],tint,leg,11,5.0 if sneaker else 6.0)
	if mesh_far:
		return

	if sneaker:
		for k in range(3):
			_ellipsoid(s,Vector3(lx,.111+float(k)*.009,-.097+float(k)*.025),
				Vector3(.027,.0032,.0038),sole.darkened(.10),leg,3,6)
	else:
		_ellipsoid(s,Vector3(lx,.123,-.069),Vector3(.043,.006,.021),tint.darkened(.19),leg,3,7)

func _style_seams(s: SurfaceTool, kind: String, style: int, top: Color, pants: Color, waist: float, hips: float, hem: float) -> void:
	if kind in ["polo","office","blouse","denim","overshirt"]:
		for k in range(4 if kind != "polo" else 2):
			var y := 1.388 - float(k)*.088
			_ellipsoid(s,Vector3(0,y,-.121),Vector3(.008,.008,.004),top.lightened(.36),0,3,7)
	var trim := top.darkened(.11)
	if kind not in ["dress","tank","crop","sport"]:
		_loft(s,[[hem+.005,waist+.021,.112,0,.002],[hem+.013,waist+.021,.114,0,.002]],trim,0,12,1.0)
	if kind in ["polo","office","blouse","overshirt"]:
		_loft(s,[[1.047,waist+.018,.104,0,.004],[1.063,waist+.018,.104,0,.004]],pants.darkened(.21),0,12,6.0)
		_ellipsoid(s,Vector3(0,1.057,-.100),Vector3(.021,.010,.007),Color("#b6a386"),0,3,7)
	if kind in ["sport","shorts","overshirt"]:
		for side in [-1.0,1.0]:
			var x: float=side*hips*.70
			_ellipsoid(s,Vector3(x,.778,-.091),Vector3(.044,.052,.009),pants.darkened(.15),0,4,8)
			_ellipsoid(s,Vector3(x,.813,-.101),Vector3(.045,.013,.006),pants.lightened(.12),0,3,7)
	if style == 3:
		for side in [-1.0,1.0]:
			var x: float=side*.029
			_loft(s,[[1.277,.005,.004,x*1.08,-.128],[1.408,.005,.004,x,-.092]],top.lightened(.44),0,5,1.0)