extends SceneTree
const Crowd := preload("res://crowd.gd")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var crowd := Crowd.new()
	var shader := Shader.new()
	shader.code = Crowd.WALK_SHADER
	var material := ShaderMaterial.new()
	material.shader = shader
	var triangles := 0
	var bands := {}
	for i in Crowd.VARIANTS:
		var model := crowd._person(i, material)
		var count := model.surface_get_array_index_len(0) / 3
		if count < 100 or count > 4200:
			push_error("Triángulos inesperados: %d" % count)
			quit(1)
			return
		triangles += count
		var look: Dictionary = crowd._look(i)
		bands[look.garment] = true
		var piece := MeshInstance3D.new()
		piece.mesh = model
		piece.position = Vector3(float(i % 6) * 1.08 - 2.70, 2.05 if i < 6 else 0.0, 0)
		world.add_child(piece)
	print("SKINS: %d variantes, %d atuendos, %d triángulos agregados" % [Crowd.VARIANTS,bands.size(),triangles])
	crowd.free()
	if bands.size() < 10 or Crowd.VARIANTS != 12:
		quit(1)
		return
	if DisplayServer.get_name() == "headless":
		quit(0)
		return
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#516277")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("#f1f1f4")
	env.environment.ambient_light_energy = 0.83
	world.add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-25,145,-10)
	key.light_energy = 1.6
	world.add_child(key)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 4.2
	world.add_child(cam)
	cam.current = true
	var folder := OS.get_environment("CAZANDO_SKINS_CAPTURE")
	cam.look_at_from_position(Vector3(.0,1.93,-7),Vector3(.0,1.93,0))
	await process_frame
	await RenderingServer.frame_post_draw
	if root.get_texture().get_image().save_png(folder.path_join("skins-frente.png")) != OK:
		quit(1)
		return
	for piece in world.get_children():
		if piece is MeshInstance3D:
			piece.rotation_degrees.y = 135
	await process_frame
	await RenderingServer.frame_post_draw
	if root.get_texture().get_image().save_png(folder.path_join("skins-tres-cuartos.png")) != OK:
		quit(1)
		return
	quit(0)
