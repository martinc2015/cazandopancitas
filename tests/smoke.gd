extends SceneTree
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func send_key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func step(count: int) -> void:
	for i in range(count):
		await physics_frame

func run() -> void:
	var city := (load("res://city.tscn") as PackedScene).instantiate()
	root.add_child(city)
	await step(16)
	var player := city.get_node("Explorador") as CharacterBody3D
	check(player.is_on_floor(), "El jugador cae al piso y queda parado")
	check(player.get_viewport().get_camera_3d() != null, "Cámara en primera persona activa")
	var people = city.get_node("Peatones")
	check(people.walkers.size() == 636, "Hay 636 peatones")
	var counts := {}
	var near := 0
	var hub := 0
	var packed := 0
	var on_screen := 0
	var in_range := 0
	var camera := player.get_viewport().get_camera_3d()
	for npc in people.walkers:
		var pos := Vector2(npc.fixed, npc.at) if npc.along_z else Vector2(npc.at, npc.fixed)
		if pos.distance_to(Vector2(player.position.x, player.position.z)) <= people.lod_distances.z:
			in_range += 1
			if npc.lod == 0 or camera.is_position_in_frustum(Vector3(pos.x,1.1,pos.y)):
				on_screen += 1
		counts[npc.region] = counts.get(npc.region,0)+1
		if pos.distance_to(Vector2(player.position.x,player.position.z)) < 32.0:
			near += 1
		if absf(pos.x)<13.0 and absf(pos.y)<13.0:
			hub += 1
	for batch in people.batches:
		packed += batch.visible_instance_count
	print("Densidad: salida (32 m) %d | cruce central %d | enviados a render %d" % [near,hub,packed])
	check(counts == {"centro":192,"laterales":256,"perimetro":116,"mercado":40,"cruces":32}, "El flujo cubre todas las zonas")
	check(near >= 55 and hub >= 30, "Gente en torno a la salida y en el cruce")
	check(on_screen > 0 and packed >= on_screen and packed < in_range, "El lote visible descarta peatones distantes")
	var start_at: float = people.walkers[0].at
	await step(16)
	check(absf(people.walkers[0].at - start_at) > 0.1, "La gente realmente se mueve")
	var saved := player.global_position
	player.locked = true
	send_key(KEY_W,true)
	await step(32)
	send_key(KEY_W,false)
	check(player.global_position.z < saved.z - 1.1, "W mueve al jugador hacia delante")
	var walk_speed := 0.0
	send_key(KEY_W,true)
	await step(26)
	walk_speed = absf(player.velocity.z)
	send_key(KEY_SHIFT,true)
	await step(19)
	check(absf(player.velocity.z) > walk_speed + 1.1, "Shift acelera")
	send_key(KEY_SHIFT,false)
	send_key(KEY_W,false)
	player.rotation.y = 0.0
	player.global_position = Vector3(0.0,0.02,10.0)
	player.velocity = Vector3.ZERO
	send_key(KEY_UP,true)
	await step(30)
	send_key(KEY_UP,false)
	check(player.global_position.z < 8.8, "La flecha arriba también mueve al jugador")
	var wall_ray := PhysicsRayQueryParameters3D.create(Vector3(5.2,1.1,32.0),Vector3(18.0,1.1,32.0),1,[player.get_rid()])
	var wall := player.get_world_3d().direct_space_state.intersect_ray(wall_ray)
	player.global_position = Vector3(5.2,0.02,32.0)
	player.velocity = Vector3.ZERO
	send_key(KEY_D,true)
	await step(110)
	send_key(KEY_D,false)
	check(not wall.is_empty() and absf(player.global_position.x - (wall.position.x-0.36)) < 0.18, "El edificio detiene al jugador")
	player.global_position = Vector3(101.0,0.02,0.0)
	player.velocity = Vector3.ZERO
	send_key(KEY_D,true)
	await step(70)
	send_key(KEY_D,false)
	check(player.global_position.x > 102.0 and player.global_position.x < 103.5, "El límite de la ciudad no se atraviesa")
	var trees := 0
	for child in city.get_children():
		if child is MultiMeshInstance3D:
			trees += child.multimesh.instance_count
	check(trees > 7000, "La geometría de ciudad instanciada está presente")
	if "--capture" in OS.get_cmdline_user_args():
		player.global_position = Vector3(7.7,0.02,21.0)
		player.rotation.y = 0.26
		await step(8)
		city.get_child(city.get_child_count()-1).update_state(true)
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		check(image.save_png("/tmp/cazando-visual.png") == OK, "Captura privada")
	print("Cazando Pancitas smoke: ", "OK" if failures == 0 else "Fallos: %d" % failures, " | piezas instanciadas: ", trees)
	quit(0 if failures == 0 else 1)
