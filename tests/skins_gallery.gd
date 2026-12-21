extends SceneTree

const Crowd := preload("res://crowd.gd")
const CASES := [
	["01-proporciones",[0,1,4],0.88,2.02,0.0],
	["02-rostros",[0,9,11],1.64,.55,.0],
	["03-peinados",[2,4,6],1.65,.55,-.73],
	["04-manos",[0],.78,.33,-.03],
	["05-calzado",[2,5],.14,.40,-.36],
	["06-ropa",[1,8,10],1.19,1.07,-.24],
	["07-abdomen",[0,2,4],1.09,.57,0.0],
	["08-piercing-tatuaje",[0,2,4],1.076,.65,0.0],
	["09-marcha",[0,5,7],.83,1.93,-.82],
	["10-lod",[2,5,8],.87,2.05,-.44],
]

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var crowd := Crowd.new()
	var shared := Crowd.material()
	var args := OS.get_cmdline_user_args()
	var pilot := args.has("pilot")
	var catalog := []
	var near_count := 0
	var far_count := 0
	var types := {}
	var skin_count := 0
	var profiles := {}
	for style in (2 if pilot else Crowd.VARIANTS):
		var near_mesh: ArrayMesh = load(Crowd.mesh_asset(style,0))
		var mid_mesh: ArrayMesh = load(Crowd.mesh_asset(style,1))
		var far_mesh: ArrayMesh = load(Crowd.mesh_asset(style,2))
		if not is_instance_valid(near_mesh) or not is_instance_valid(mid_mesh) or not is_instance_valid(far_mesh):
			push_error("Falta el mesh horneado para %d" % style)
			crowd.free()
			quit(1)
			return
		var n := near_mesh.surface_get_array_index_len(0)/3
		var f := far_mesh.surface_get_array_index_len(0)/3
		if f < 100 or mid_mesh.surface_get_array_index_len(0)/3 <= f or mid_mesh.surface_get_array_index_len(0)/3 >= n:
			push_error("LOD inesperado en %d: %d / %d" % [style,n,f])
			crowd.free()
			quit(1)
			return
		near_count += n
		far_count += f
		catalog.append([near_mesh,far_mesh,mid_mesh])
		var look: Dictionary = crowd._look(style)
		types[look.garment] = true
		if look.get("abdomen_expuesto"):
			skin_count += 1
		profiles[look.presentation] = profiles.get(look.presentation,0)+1
	if pilot:
		crowd.free()
		if DisplayServer.get_name() != "headless" and args.size() > 1:
			await gallery(catalog,shared,args[0],[["piloto",[0,1],.88,2.0,0.0],["perfil",[0,1],.88,2.0,1.4],["caras",[0,1],1.62,.48,0.0]])
		quit(0)
		return
	if profiles.size() != 2 or Crowd.VARIANTS < 20:
		push_error("Faltan perfiles adultos")
		quit(1)
		return
	else:
		var combinations := {}
		var piercings := {}
		var tattoos := {}
		var athletic := {}
		for i in range(300):
			var shown: Dictionary = crowd.call("abdomen_details",i,true)
			var hidden: Dictionary = crowd.call("abdomen_details",i,false)
			if hidden.adornment != 0 or hidden.pancita_visible or shown != crowd.call("abdomen_details",i,true):
				push_error("Atributos no deterministas o decoraciones visibles con camisa")
				crowd.free()
				quit(1)
				return
			combinations[shown.adornment] = true
			piercings[shown.piercing] = true
			tattoos[shown.tatuaje] = true
			athletic[shown.abdominales] = true
		if skin_count != 5 or profiles != {"mujer":10,"hombre":10} or combinations.size() < 20 or piercings.size() != 4 or tattoos.size() != 4 or athletic.size() != 2:
			push_error("Falta diversidad visual: %s, %s" % [profiles,combinations])
			crowd.free()
			quit(1)
			return
		print("COMBINACIONES: %d, piercings %s, tatuajes %s, tipos de abdomen %s" % [combinations.size(),piercings.keys(),tattoos.keys(),athletic.keys()])
	print("SKINS: %d variantes, %d atuendos, %d triángulos cerca, %d lejos" % [Crowd.VARIANTS,types.size(),near_count,far_count])
	crowd.free()
	if DisplayServer.get_name() == "headless" or args.is_empty():
		quit(0)
		return
	await gallery(catalog, shared, args[0])
	quit(0)

func gallery(catalog: Array, material: Material, folder: String, cases := CASES) -> void:
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#24344b")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("#dcecff")
	env.environment.ambient_light_energy = .52
	world.add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-28.0,155.0,-12.0)
	key.light_energy = 1.03
	world.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-50,-38,0)
	rim.light_energy = .56
	rim.light_color = Color("#a6d4ff")
	world.add_child(rim)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	world.add_child(cam)
	cam.current = true
	var actors := Node3D.new()
	world.add_child(actors)
	for scene in cases:
		for level in [0,1,2]:
			for n in actors.get_children():
				n.free()
			var styles: Array = scene[1]
			var zoom: float = scene[3]
			var view: float = scene[2]
			var focus_x := 0.28 if scene[0] == "04-manos" else 0.0
			for i in range(styles.size()):
				var model := MultiMeshInstance3D.new()
				var batch := MultiMesh.new()
				batch.transform_format = MultiMesh.TRANSFORM_3D
				batch.use_custom_data = true
				batch.mesh = catalog[styles[i]][level]
				batch.instance_count = 1
				var marks: float = [5.0,26.0,15.0][i%3] if scene[0] == "08-piercing-tatuaje" else 0.0
				batch.set_instance_custom_data(0,Color(float(i)*.20,.73,.14,marks/32.0))
				batch.set_instance_transform(0,Transform3D.IDENTITY)
				model.multimesh = batch
				model.material_override = material
				actors.add_child(model)
				model.position.x = (float(i)-float(styles.size()-1)/2.0)*maxf(zoom*.48,.36 if scene[0].begins_with("08") else .30)
				model.rotation.y = scene[4]
			cam.size = zoom
			var distance: float = [2.5,28.0,13.0][level]
			cam.look_at_from_position(Vector3(focus_x,view,-distance),Vector3(focus_x,view,0))
			await process_frame
			await RenderingServer.frame_post_draw
			var path := folder.path_join("%s-%s-%s.png" % ["nuevo",scene[0],["cerca","lejos","medio"][level]])
			if root.get_texture().get_image().save_png(path) != OK:
				push_error("No se guardó " + path)
