extends Node3D

const Graphics := preload("res://graphics.gd")
var graphics := Graphics.new()
var game_mode := "original"
var tomboy_mode := false
var mobile_quality: Graphics.Mobile
var desktop_quality: Graphics.Desktop
var mobile_frame_us := 0
var sun: DirectionalLight3D
var environment: Environment
var lamps: Array[OmniLight3D] = []
const Player := preload("res://player.gd")
const Splash := preload("res://splash.gd")
const Cheese := preload("res://floating_cheese.gd")
const Detection := preload("res://detection.gd")
const Arcade := preload("res://arcade_action.gd")
const Surface := preload("res://surface.gdshader")
const HORIZON := preload("res://horizon_building.gdshader")
const GRID := 48.0
const SIDE := 6.6
const LIMIT := 104.0
const TITLES := ["KIOSKO 24H","MERCADO","METRO 01","NODO 07","NEÓN BLANCO","CIUDAD SUR","TALLER M8","GARAJE","LÍNEA A","AZOTEA","VÉRTICE","CAFÉ LUNA"]
var mats := {}
var batches := {}
var cell := Vector2i.ZERO
var meshes := {}
var rng := RandomNumberGenerator.new()
var player: CharacterBody3D
var sight_bodies := {}
var pedestrian_paths := preload("res://pedestrian_paths.gd").new()

func _process(_delta: float) -> void:
	if not is_instance_valid(player):
		return
	var now := Time.get_ticks_usec()
	var dt := float(now-mobile_frame_us)/1000000.0
	mobile_frame_us = now
	if not player.locked:
		return
	if mobile_quality != null and graphics.mobile_auto and mobile_quality.update_frame(dt):
		graphics.mobile_economy = mobile_quality.tier == 0
		graphics.apply(self, maxi(0,mobile_quality.tier - 1))
	elif desktop_quality != null and graphics.desktop_auto and graphics.level > 0 and desktop_quality.should_reduce(dt):
		graphics.apply(self,graphics.level-1)

func apply_quality(quality: int) -> void:
	graphics.apply(self,quality)
	# Auto can be re-enabled from Configuration at any time.
	_start_quality_monitor()

func _start_quality_monitor() -> void:
	mobile_quality = null
	desktop_quality = null
	mobile_frame_us = Time.get_ticks_usec()
	if graphics.touch_web and graphics.mobile_auto:
		mobile_quality = Graphics.Mobile.new()
		mobile_quality.ceiling = graphics.mobile_ceiling
		mobile_quality.tier = graphics.mobile_start
	elif not graphics.touch_web and graphics.desktop_auto:
		desktop_quality = Graphics.Desktop.new()
	set_process(mobile_quality != null or desktop_quality != null)

func _web_loading(stage: String) -> void:
	if OS.has_feature("web"):
		var browser := JavaScriptBridge.get_interface("window")
		browser.call("cazandoLoadStage", stage)

func _ready() -> void:
	if OS.has_feature("web"):
		hide()
		_web_loading("preparacion")
		await get_tree().process_frame
	rng.seed = 918302
	build_materials()
	build_atmosphere()
	build_road_grid()
	if OS.has_feature("web"):
		_web_loading("edificios")
		await get_tree().process_frame
	build_blocks()
	build_transit()
	build_visual_horizon()
	submit_batches()
	player = Player.new()
	player.name = "Explorador"
	player.arcade_mode = game_mode == "dlc3"
	player.position = Vector3(7.7, 0.23, 21.0)
	player.rotation.y = 0.26
	add_child(player)
	if OS.has_feature("web"):
		_web_loading("peatones")
		await get_tree().process_frame
	if ResourceLoader.exists("res://crowd.gd"):
		var people = load("res://crowd.gd").new()
		people.name = "Peatones"
		people.navigation = pedestrian_paths
		people.sight_range = Arcade.RANGE + 1.0 if game_mode == "dlc3" else (Detection.DLC_DISTANCE + 1.0 if tomboy_mode or game_mode == "dlc2" else people.SIGHT_RANGE)
		add_child(people)
		if OS.has_feature("web"):
			await people.setup(player)
		else:
			people.setup(player)
	var cheese: Node3D
	if game_mode == "dlc2":
		cheese = Cheese.new()
		cheese.name = "Quesitos"
		add_child(cheese)
		cheese.setup(player,get_node("Peatones"))
	apply_quality(graphics.read_level())
	var hud := Splash.new()
	hud.name = "Pausa"
	add_child(hud)
	player.state_changed.connect(hud.update_state)
	player.pause_requested.connect(hud._pause)
	if game_mode == "dlc3":
		var arcade := Arcade.new()
		arcade.name = "Accion"
		add_child(arcade)
		arcade.setup(player,get_node("Peatones"),graphics)
	else:
		var detection := Detection.new()
		detection.name = "Deteccion"
		detection.configure_mode(tomboy_mode,game_mode == "dlc2")
		add_child(detection)
		detection.setup(player, get_node("Peatones"))
		detection.cheeses = cheese
	if OS.has_feature("web"):
		if player.touch_mode or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			player.set_locked(true)
		show()
		_web_loading("ciudad_lista")

func material(key: String, hue: String, metallic := 0.0, rough := 0.7, emission := 0.0) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(hue)
	m.metallic = metallic
	m.roughness = rough
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = Color(hue)
		m.emission_energy_multiplier = emission
	mats[key] = m

func surface(key: String, hue: String, rough: float, tile: Vector2, groove: float) -> void:
	var m := ShaderMaterial.new()
	m.shader = Surface
	m.set_shader_parameter("base", Color(hue))
	m.set_shader_parameter("rough", rough)
	m.set_shader_parameter("tile", tile)
	m.set_shader_parameter("groove", groove)
	mats[key] = m

func build_materials() -> void:
	meshes["box"] = BoxMesh.new()
	var sphere := SphereMesh.new()
	sphere.radial_segments = 8
	sphere.rings = 4
	meshes["sphere"] = sphere
	surface("road", "#343e4b", 0.85, Vector2(0.09, 0.09), 0.02)
	surface("walk", "#8b969d", 0.83, Vector2(1.1, 0.53), 0.27)
	surface("stone", "#526576", 0.7, Vector2(0.38, 0.45), 0.25)
	surface("concrete", "#75808a", 0.82, Vector2(0.26, 0.35), 0.19)
	surface("ochre", "#826752", 0.75, Vector2(0.98, 1.65), 0.20)
	surface("steel", "#3d4f64", 0.52, Vector2(0.62, 0.36), 0.16)
	material("trim", "#142332", 0.48)
	material("rail", "#3e4953", 0.77, 0.35)
	material("curb", "#a5b0ae", 0.0, 0.95)
	material("ground_yellow", "#e3b85d")
	material("ground_white", "#c6d7dc")
	material("glass", "#35576d", 0.55, 0.31)
	material("glass2", "#455c70", 0.44, 0.48)
	material("window_warm", "#ffca87", 0.0, 0.55, 0.75)
	material("window_cool", "#8cdbf2", 0.0, 0.49, 0.65)
	material("cyan", "#40deef", 0.0, 0.4, 1.20)
	material("pink", "#ff589d", 0.0, 0.5, 1.18)
	material("gold", "#ffd18c", 0.0, 0.51, 0.9)
	material("red", "#e64849", 0.0, 0.55, 1.1)
	material("leaf1", "#557054", 0.0, 0.92)
	material("leaf2", "#344c44", 0.0, 0.95)
	material("leaf3", "#718466", 0.0, 0.95)
	material("wood", "#715443", 0.0, 0.9)

func shape(pos: Vector3, size: Vector3, mat: String, spin := 0.0, form := "box") -> void:
	# The only spheres are tree crowns, circular in the horizontal plane.
	pedestrian_paths.register(pos,size,spin if form == "box" else 0.0)
	var key := "%d:%d:%s:%s" % [cell.x, cell.y, mat, form]
	if not batches.has(key):
		batches[key] = [mat, form, []]
	var basis := Basis(Vector3.UP, spin).scaled_local(size)
	batches[key][2].append(Transform3D(basis, pos))
	# Street furniture and facade details are rendered without player collisions.
	# Only boxes crossing a possible eye-to-waist ray need a query shape.
	if form == "box" and pos.y + size.y*0.5 >= 0.93 and pos.y - size.y*0.5 <= 2.0 and minf(size.x,size.z) < 3.0:
		if not sight_bodies.has(cell):
			var body := StaticBody3D.new()
			body.collision_layer = 2
			body.collision_mask = 0
			add_child(body)
			sight_bodies[cell] = body
		var box := BoxShape3D.new()
		box.size = size
		var proxy := CollisionShape3D.new()
		proxy.shape = box
		proxy.position = pos
		proxy.rotation.y = spin
		sight_bodies[cell].add_child(proxy)

func submit_batches() -> void:
	for a in batches.values():
		var cloud := MultiMesh.new()
		cloud.transform_format = MultiMesh.TRANSFORM_3D
		cloud.mesh = meshes[a[1]]
		cloud.instance_count = a[2].size()
		for i in range(a[2].size()):
			cloud.set_instance_transform(i, a[2][i])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = cloud
		mi.material_override = mats[a[0]]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if a[0] not in ["ochre","stone","concrete","steel","leaf1","leaf2","leaf3"] else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(mi)
	batches.clear()

func solid(pos: Vector3, size: Vector3) -> void:
	pedestrian_paths.register(pos,size)
	var body := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var volume := BoxShape3D.new()
	volume.size = size
	collision.shape = volume
	body.position = pos
	body.add_child(collision)
	add_child(body)

func build_atmosphere() -> void:
	var world_env := WorldEnvironment.new()
	var e := Environment.new()
	var s := Sky.new()
	var atmosphere := ProceduralSkyMaterial.new()
	atmosphere.sky_top_color = Color("#1e3f66")
	atmosphere.sky_horizon_color = Color("#c8b6a2")
	atmosphere.ground_horizon_color = Color("#9a8f8a")
	atmosphere.ground_bottom_color = Color("#2a3138")
	atmosphere.sun_angle_max = 18.0
	atmosphere.sun_curve = 0.18
	s.sky_material = atmosphere
	e.sky = s
	e.background_mode = Environment.BG_SKY
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_color = Color("#c6d6ee")
	e.ambient_light_sky_contribution = 0.85
	e.ambient_light_energy = 0.42
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.tonemap_exposure = 1.02
	e.tonemap_white = 1.05
	e.fog_enabled = true
	e.fog_light_color = Color("#8fa3b8")
	e.fog_light_energy = 1.0
	e.fog_density = 0.0048
	e.fog_aerial_perspective = 0.45
	e.fog_sky_affect = 0.18
	e.fog_height = 0.0
	e.fog_height_density = 0.01
	e.adjustment_enabled = true
	e.adjustment_brightness = 1.01
	e.adjustment_contrast = 1.08
	e.adjustment_saturation = 0.96
	environment = e
	world_env.environment = e
	add_child(world_env)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-34, -52, 0)
	sun.light_color = Color("#ffd7a6")
	sun.light_energy = 1.45
	sun.light_angular_distance = 0.6
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 84.0
	sun.shadow_reverse_cull_face = true
	add_child(sun)

# Scenery only: cadence is separate from the district RNG and no collision is added.
func build_visual_horizon() -> void:
	var backdrop := Node3D.new()
	backdrop.name = "PerimetroVisual"
	add_child(backdrop)
	var plane := PlaneMesh.new()
	plane.size = Vector2(840.0, 840.0)
	var apron := MeshInstance3D.new()
	apron.name = "SueloLejano"
	apron.mesh = plane
	apron.position.y = -0.12
	apron.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var apron_mat := StandardMaterial3D.new()
	apron_mat.albedo_color = Color("#495767")
	apron_mat.roughness = 1.0
	apron.material_override = apron_mat
	backdrop.add_child(apron)

	var distant := ShaderMaterial.new()
	distant.shader = HORIZON
	var palette := [Color("#5c6c7f"), Color("#647b8b"), Color("#54657b"),
		Color("#768087"), Color("#6e737c"), Color("#626477")]
	var sides := [Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT]
	var far_rng := RandomNumberGenerator.new()
	far_rng.seed = 162701
	var street_transforms: Array[Transform3D] = []
	for side in 4:
		var outward: Vector3 = sides[side]
		var lateral := Vector3(-outward.z, 0, outward.x)
		var tfs: Array[Transform3D] = []
		var colors: Array[Color] = []
		for row in 2:
			for column in range(-9,10):
				# The first rows continue the three avenues and obscure the far end with staggered blocks.
				if row == 0 and column % 3 == 0:
					continue
				var along := float(column)*16.0 + (7.5 if row == 1 else 0.0)
				var depth := LIMIT + (25.0 if row == 0 else 72.0)
				var position_2d := outward*(depth + far_rng.randf_range(-3,3)) + lateral*along
				var height := far_rng.randf_range(13.0,36.0) + row*5.0
				var width := far_rng.randf_range(10.5,14.8)
				var size := Vector3(width,height,far_rng.randf_range(13.0,21.0))
				if absf(outward.x) > 0.5:
					size = Vector3(size.z,size.y,size.x)
				var tint: Color = palette[far_rng.randi_range(0,palette.size()-1)]
				tfs.append(Transform3D(Basis.from_scale(size),position_2d+Vector3.UP*(height*0.5-0.09)))
				colors.append(tint)
				if column % 2 != 0:
					var top := Vector3(size.x*0.67,3.3,size.z*0.67)
					tfs.append(Transform3D(Basis.from_scale(top),position_2d+Vector3.UP*(height+1.56)))
					colors.append(tint.darkened(0.12))
		_add_backdrop_batch(backdrop,"PerfilUrbano%d"%side,tfs,distant,colors)
		for avenue in [-48.0,0.0,48.0]:
			var size := Vector3(12.5,0.06,114.0)
			if absf(outward.x) > 0.5:
				size = Vector3(size.z,size.y,size.x)
			street_transforms.append(Transform3D(Basis.from_scale(size),
				outward*(LIMIT+56.8)+lateral*avenue+Vector3.DOWN*0.067))
	_add_backdrop_batch(backdrop,"CalzadasLejanas",street_transforms,mats["road"],[])
	_add_obelisk(backdrop)

# A distant landmark, not a navigation obstacle.
func _add_obelisk(parent: Node3D) -> void:
	var monument := Node3D.new()
	monument.name = "Obelisco"
	monument.position = Vector3(0.0, -0.09, -LIMIT - 13.0)
	parent.add_child(monument)
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color("#d4ccbc")
	stone.roughness = 0.86

	# The four-sided frustum and tip line up on all faces.
	for i in range(2):
		var body := CylinderMesh.new()
		body.radial_segments = 4
		body.rings = 0
		body.bottom_radius = 5.0 if i == 0 else 2.15
		body.top_radius = 2.15 if i == 0 else 0.0
		body.height = 61.5 if i == 0 else 5.8
		var piece := MeshInstance3D.new()
		piece.mesh = body
		piece.material_override = stone
		piece.rotation.y = PI / 4.0
		piece.position.y = 30.75 if i == 0 else 64.4
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		monument.add_child(piece)

	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color("#4d4d50")
	dark.roughness = 1.0
	var slit := BoxMesh.new()
	slit.size = Vector3(0.55, 1.65, 0.065)
	for i in range(4):
		var inset := MeshInstance3D.new()
		inset.mesh = slit
		inset.material_override = dark
		inset.rotation.y = i * PI / 2.0
		inset.position = Vector3(0.0, 58.35, 0.0) + Vector3.BACK.rotated(Vector3.UP, inset.rotation.y) * 1.65
		inset.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		monument.add_child(inset)

func _add_backdrop_batch(parent: Node3D, label: String, transforms: Array[Transform3D],
		material: Material, colors: Array[Color]) -> void:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = not colors.is_empty()
	batch.mesh = meshes["box"]
	batch.instance_count = transforms.size()
	for i in transforms.size():
		batch.set_instance_transform(i,transforms[i])
		if batch.use_colors:
			batch.set_instance_color(i,colors[i])
	var visual := MultiMeshInstance3D.new()
	visual.name = label
	visual.multimesh = batch
	visual.material_override = material
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(visual)

func build_road_grid() -> void:
	cell = Vector2i(50, 50)
	shape(Vector3(0,-0.24,0), Vector3(LIMIT*2.0,0.48,LIMIT*2.0),"road")
	solid(Vector3(0,-0.26,0),Vector3(LIMIT*2.0,0.52,LIMIT*2.0))
	for i in range(-2, 3):
		for j in range(-2, 3):
			cell = Vector2i(i,j)
			var x := i * GRID
			var z := j * GRID
			var near := absi(i) <= 2 and absi(j) <= 2
			if j < 2:
				for k in range(7):
					var at := z + 9.0 + k * 4.65
					shape(Vector3(x-0.12,0.013,at),Vector3(0.10,0.012,2.0),"ground_yellow")
					shape(Vector3(x+0.12,0.013,at),Vector3(0.10,0.012,2.0),"ground_yellow")
				for d in [-1,1]:
					shape(Vector3(x+d*5.40,0.017,z+24),Vector3(0.10,0.014,34.0),"ground_white")
					if near:
						shape(Vector3(x+d*4.62,0.023,z+17.2),Vector3(0.51,0.029,0.94),"rail")
						for slot in range(5):
							shape(Vector3(x+d*4.62,0.038,z+16.86+slot*0.16),Vector3(0.41,0.015,0.079),"trim")
			if i < 2:
				for k in range(7):
					shape(Vector3(x+9.0+k*4.65,0.015,z),Vector3(2.0,0.01,0.10),"ground_yellow")
				for d in [-1,1]:
					shape(Vector3(x+24,0.017,z+d*5.4),Vector3(34.0,0.012,0.10),"ground_white")
			if near:
				for side in [-1,1]:
					for k in range(11):
						var q := -5.75 + k*1.15
						shape(Vector3(x+q,0.025,z+side*6.35),Vector3(0.62,0.014,1.27),"ground_yellow")
						shape(Vector3(x+side*6.35,0.025,z+q),Vector3(1.27,0.014,0.62),"ground_yellow")
				set_corner(Vector3(x+7.45,0,z+8.15))
				if abs(i) + abs(j) <= 2:
					set_corner(Vector3(x-7.45,0,z-8.15))
	for side in [-1,1]:
		solid(Vector3(side * LIMIT,2.2,0),Vector3(1,4.4,2*LIMIT))
		solid(Vector3(0,2.2,side * LIMIT),Vector3(2*LIMIT,4.4,1))

func set_corner(p: Vector3) -> void:
	shape(p+Vector3(0, 2.35, 0),Vector3(0.18,4.7,0.18),"trim")
	shape(p+Vector3(0,4.60,-0.62),Vector3(0.2,0.16,1.18),"rail")
	shape(p+Vector3(0,4.57,-1.20),Vector3(0.31,0.12,0.73),"gold")
	shape(p+Vector3(0.10,2.42,0.1),Vector3(0.35,0.70,0.36),"trim")
	shape(p+Vector3(0.10,2.6,0.293),Vector3(0.15,0.16,0.06),"red")
	shape(p+Vector3(0.10,2.22,0.293),Vector3(0.15,0.17,0.06),"cyan")
	if p.length() < 43.0:
		var glow := OmniLight3D.new()
		glow.position = p+Vector3(0.0,4.15,-1.20)
		glow.light_color = Color("#ffcf9d")
		glow.light_energy = 1.1
		glow.omni_range = 13.0
		lamps.append(glow)
		add_child(glow)

func build_blocks() -> void:
	for i in range(-2,2):
		for j in range(-2,2):
			cell = Vector2i(i,j)
			var x := (i+0.5)*GRID
			var z := (j+0.5)*GRID
			shape(Vector3(x,0.073,z),Vector3(34.9,0.145,34.9),"walk")
			# Curb has a capped bevel-looking strip; the sidewalk itself stays traversable.
			for d in [-1,1]:
				shape(Vector3(x+d*17.53,0.081,z),Vector3(0.20,0.16,34.8),"curb")
				shape(Vector3(x,0.081,z+d*17.53),Vector3(34.8,0.16,0.20),"curb")
			var special_market := i == 0 and j == -1
			for qx in [-1,1]:
				for qz in [-1,1]:
					if special_market and qx == -1 and qz == 1:
						market(Vector3(x-8.0,0,z+8.0))
						continue
					var bx := x + float(qx)*8.0
					var bz := z + float(qz)*8.0
					var w := rng.randf_range(12.4,14.9)
					var d := rng.randf_range(12.4,14.9)
					var h := rng.randf_range(17,42)
					if rng.randf() < 0.22:
						h += rng.randf_range(9,24)
					var near := absf(x) < 80.0 and absf(z) < 80.0
					var job := rng.randi_range(0,3)
					building(Vector3(bx,0,bz),w,d,h,float(qx),float(qz),job,near)
			if abs(i) <= 2 and abs(j) <= 2:
				tree(Vector3(x-15.6,0,z+3.2))
				if (i+j) % 3 == 0:
					tree(Vector3(x+2.2,0,z-15.0))
				props(Vector3(x+15.7,0,z-2.0))

func building(p: Vector3, w: float, d: float, h: float, sx: float, sz: float, typ: int, detail: bool) -> void:
	var facing_z := sz
	var facing_x := sx
	var cladding: String = ["stone", "concrete", "ochre", "steel"][typ]
	var ground := 4.05
	var tower := h*0.72
	shape(p+Vector3(0,ground*0.5,0),Vector3(w,ground,d),cladding)
	shape(p+Vector3(0,tower*0.5+ground,0),Vector3(w-0.55,tower,d-0.55),cladding)
	shape(p+Vector3(0,(h-ground-tower)*0.5+ground+tower,0),Vector3(w*0.78,h-ground-tower,d*0.72),cladding)
	shape(p+Vector3(0,ground,0),Vector3(w+0.35,0.26,d+0.35),"trim")
	shape(p+Vector3(0,tower+ground,0),Vector3(w+0.07,0.16,d+0.07),"rail")
	shape(p+Vector3(0,h,0),Vector3(w*0.84,0.34,d*0.79),"trim")
	solid(p+Vector3(0,h*0.47,0),Vector3(w,h*0.94,d))
	for i in range(3):
		shape(p+Vector3((i-1)*w*0.17,h+0.55,d*0.11),Vector3(1.7,1.1,2.25),"rail")
	if typ == 3:
		shape(p+Vector3(w*0.17,h+3.75,-d*0.16),Vector3(0.23,7.5,0.23),"trim")
		shape(p+Vector3(w*0.17,h+7.59,-d*0.16),Vector3(0.36,0.25,0.36),"red")
	var window_step := 2.55 if detail else 3.30
	var n := 5 if detail else 3
	for f in range(int((h-4.6)/window_step)):
		var y := 5.18 + f*window_step
		var floor_w := w-0.55 if y < tower+ground else w*0.78
		var floor_d := d-0.55 if y < tower+ground else d*0.72
		for ix in range(n):
			var m := "glass" if typ % 2 == 0 else "glass2"
			if rng.randf() < 0.26:
				m = "window_warm" if rng.randf() < 0.60 else "window_cool"
			var xx := (float(ix)+0.5)/float(n) - 0.5
			var size := Vector3(floor_w/n*(0.66 if typ != 3 else 0.85), 1.46 if detail else 1.88, 0.075)
			shape(p+Vector3(xx*floor_w,y,floor_d*0.5+0.045),size,m)
			shape(p+Vector3(-xx*floor_w,y,-floor_d*0.5-0.045),size,m)
			var side_size := Vector3(0.075,size.y,floor_d/n*0.69)
			shape(p+Vector3(floor_w*0.5+0.045,y,xx*floor_d),side_size,m)
			shape(p+Vector3(-floor_w*0.5-0.045,y,-xx*floor_d),side_size,m)
		if detail and (f % 2 == 0 or typ == 3):
			shape(p+Vector3(0,y-1.02,0),Vector3(floor_w+0.10,0.11,floor_d+0.10),"trim")
	if not detail:
		return
	for k in range(4):
		var offset := (k-1.5)*w*0.203
		shape(p+Vector3(offset,1.72,facing_z*(d*0.5+0.03)),Vector3(w*0.172,2.5,0.10),"trim")
		shape(p+Vector3(offset,1.74,facing_z*(d*0.5+0.09)),Vector3(w*0.148,2.3,0.11),"glass" if k == 2 else "window_cool" if typ==3 else "window_warm")
		shape(p+Vector3(facing_x*(w*0.5+0.05),1.75,offset),Vector3(0.11,2.64,w*0.17),"glass2")
		shape(p+Vector3(facing_x*(w*0.5+0.12),0.45,offset),Vector3(0.23,0.20,w*0.19),"trim")
		shape(p+Vector3(facing_x*(w*0.5+0.10),1.63,offset-w*0.071),Vector3(0.18,2.44,0.13),"rail")
		shape(p+Vector3(facing_x*(w*0.5+0.10),1.63,offset+w*0.071),Vector3(0.18,2.44,0.13),"rail")
		shape(p+Vector3(facing_x*(w*0.5+0.10),2.95,offset),Vector3(0.18,0.105,w*0.162),"trim")
	var neon: String = ["cyan","gold","pink","cyan"][typ]
	shape(p+Vector3(0,3.22,facing_z*(d*0.5+0.65)),Vector3(w*0.88,0.18,1.34),"trim")
	shape(p+Vector3(0,3.16,facing_z*(d*0.5+1.34)),Vector3(w*0.87,0.09,0.05),neon)
	shape(p+Vector3(facing_x*(w*0.5+0.29),3.26,0),Vector3(0.72,0.18,d*0.78),"trim")
	shape(p+Vector3(facing_x*(w*0.5+0.65),3.18,0),Vector3(0.06,0.10,d*0.77),neon)
	shape(p+Vector3(0,3.57,facing_z*(d*0.5+1.30)),Vector3(w*0.62,0.52,0.21),"trim")
	if p.length() < 82:
		var title: String = TITLES[rng.randi_range(0,TITLES.size()-1)]
		place_sign(title,p+Vector3(0,3.58,facing_z*(d*0.5+1.43)),0.0 if facing_z > 0 else PI,26,0.027,neon)
	var corner := p+Vector3(facing_x*(w*0.5-0.31),h*0.355,facing_z*(d*0.5+0.12))
	shape(corner,Vector3(0.2,h*0.46,0.11),neon)
	shape(p+Vector3(facing_x*(w*0.5+0.09),h*0.38,facing_z*(d*0.5-0.37)),Vector3(0.10,h*0.51,0.21),neon)
	if p.length() < 63.0 and typ % 2 == 0:
		billboard(p+Vector3(0,maxf(8.5,h*0.30),facing_z*(d*0.5+0.38)),facing_z,typ)

func place_sign(caption: String, at: Vector3, yaw: float, size: int, scale_px: float, accent: String) -> void:
	var label := Label3D.new()
	label.text = caption
	label.font_size = size
	label.pixel_size = scale_px
	label.modulate = (mats[accent] as StandardMaterial3D).albedo_color
	label.outline_size = 4
	label.outline_modulate = Color("#111c29")
	label.position = at
	label.rotation.y = yaw
	label.shaded = false
	add_child(label)

func billboard(at: Vector3, side: float, typ: int) -> void:
	var neon := "cyan" if typ == 0 else "pink"
	shape(at,Vector3(6.9,4.0,0.33),"trim")
	shape(at+Vector3(0,1.84,side*0.19),Vector3(6.6,0.12,0.08),neon)
	shape(at+Vector3(0,-1.84,side*0.19),Vector3(6.6,0.12,0.08),"gold")
	for i in range(7):
		shape(at+Vector3(-2.78+i*0.14,-0.76,side*0.20),Vector3(0.08,1.58+i*0.17,0.07),neon)
	var yaw := 0.0 if side > 0.0 else PI
	place_sign("NUEVO DISTRITO" if typ == 0 else "VÉRTICE / 07",at+Vector3(0.35,0.47,side*0.2),yaw,39,0.028,neon)
	place_sign("CONEXIÓN URBANA",at+Vector3(0.35,-0.65,side*0.2),yaw,24,0.020,"gold")

func tree(p: Vector3) -> void:
	shape(p+Vector3(0,0.33,0),Vector3(2.05,0.40,2.05),"trim")
	shape(p+Vector3(0,1.55,0),Vector3(0.24,2.8,0.24),"wood")
	for k in range(7):
		var offset := Vector3(rng.randf_range(-0.95,0.95), rng.randf_range(2.65,4.35), rng.randf_range(-0.95,0.95))
		var foliage: String = ["leaf1","leaf2","leaf3"][k%3]
		shape(p+offset,Vector3(1.85,1.72,1.83),foliage,rng.randf()*PI,"sphere")

func props(p: Vector3) -> void:
	shape(p+Vector3(0,0.45,0),Vector3(0.63,0.77,0.69),"trim")
	shape(p+Vector3(0,0.88,0),Vector3(0.66,0.13,0.73),"rail")
	for offset in [-0.57,0.57]:
		shape(p+Vector3(-0.08,0.31,offset+2.95),Vector3(0.40,0.44,0.2),"trim")
	shape(p+Vector3(0,0.53,2.95),Vector3(0.58,0.11,1.92),"wood")
	shape(p+Vector3(-0.22,0.9,2.95),Vector3(0.14,0.45,1.90),"wood")

func market(p: Vector3) -> void:
	shape(p+Vector3(0,0.18,0),Vector3(13,0.22,12.9),"walk")
	for i in range(3):
		var o := p + Vector3(-3.25+i*3.3,0.0,-0.25)
		shape(o+Vector3(0,1.08,0),Vector3(2.7,1.8,2.2),"stone")
		shape(o+Vector3(0,2.72,0),Vector3(3.13,0.25,3.30),"trim")
		shape(o+Vector3(0,2.55,1.62),Vector3(3.10,0.38,0.11),"gold" if i==1 else "cyan")
		shape(o+Vector3(0,1.54,1.18),Vector3(2.35,1.00,0.15),"window_warm")
		solid(o+Vector3(0,0.99,0),Vector3(2.7,1.8,2.22))
	tree(p+Vector3(-1.55,0,4.55))
	tree(p+Vector3(4.1,0,4.2))
	place_sign("MERCADO / 24H",p+Vector3(0,3.37,-0.9),0,32,0.028,"gold")

func build_transit() -> void:
	# Elevated public transit across the main avenue, distinct silhouette in the approach.
	cell = Vector2i(0,-1)
	var y := 8.6
	var z := -35.7
	for i in range(-4,5):
		var x := i*14.2
		shape(Vector3(x,y,z),Vector3(14.2,0.80,4.6),"steel")
		shape(Vector3(x,y+0.88,z+2.22),Vector3(14.2,1.08,0.28),"rail")
		shape(Vector3(x,y+0.88,z-2.22),Vector3(14.2,1.08,0.28),"rail")
		shape(Vector3(x,y+1.39,z+2.39),Vector3(14.13,0.11,0.14),"cyan")
		shape(Vector3(x,y-0.37,z+1.95),Vector3(13.9,0.07,0.10),"gold")
	for side in [-1,1]:
		var x := float(side)*9.28
		shape(Vector3(x,y*0.48,z),Vector3(1.1,y*0.96,1.2),"concrete")
		solid(Vector3(x,3.9,z),Vector3(1.1,7.8,1.2))
	shape(Vector3(0,y-0.86,z+2.42),Vector3(8.6,0.82,0.3),"trim")
	place_sign("METRO 01    /    NUEVO DISTRITO",Vector3(0,y-0.87,z+2.59),0.0,26,0.022,"cyan")
