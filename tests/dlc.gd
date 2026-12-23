extends SceneTree

var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func run() -> void:
	change_scene_to_file("res://main_menu.tscn")
	await scene_changed
	var menu := current_scene
	var play: Button = menu.get_node("Jugar")
	var dlc: Button = menu.get_node("DLC")
	var dlc2: Button = menu.get_node("DLC2")
	check(dlc2.get_global_rect().position.y > dlc.get_global_rect().end.y and dlc2.position.x == dlc.position.x, "DLC2 debajo de DLC")
	check(dlc.get_global_rect().position.y > play.get_global_rect().end.y and dlc.position.x == play.position.x, "DLC debajo de Jugar")
	dlc.pressed.emit()
	await scene_changed
	for frame in 5:
		await physics_frame
	var city = current_scene.get_node("Distrito")
	var detector = city.get_node("Deteccion")
	check(root.title == "Cazando Tomboys" and city.get_node("Pausa").game_title.text == "CAZANDO TOMBOYS", "Título DLC")
	var crowd = city.get_node("Peatones")
	var player = city.get_node("Explorador")
	check(city.tomboy_mode and detector.tomboy_mode and detector.max_distance == 18.0 and crowd.sight_range == 19.0,"DLC en la misma ciudad")
	var count := 0
	var covered := 0
	var sample: Dictionary = {}
	for npc in crowd.walkers:
		if detector.eligible(npc):
			count += 1
			check(npc.type in [6,12] and detector.value(npc) == 1,"Pelo corto auténtico, una detección")
			if not npc.pancita_visible:
				covered += 1
				if sample.is_empty():
					sample = npc.duplicate()
		else:
			check(detector.value(npc) == 0,"No puntúa otro perfil")
	print("DLC objetivos=%d, de abdomen cubierto=%d" % [count,covered])
	check(count > 60 and covered > 0 and crowd.walkers.size() == 900,"Misma población con objetivos variados")
	crowd.set_physics_process(false)
	crowd.set_process(false)
	crowd.nearby.clear()
	player.set_physics_process(false)
	detector.set_process(false)
	sample.serial = 20001
	sample.render_pos = Vector2(0,0)
	sample.floor_y = 0.0
	sample.tall = 1.0
	sample.wide = 1.0
	sample.yaw = 0.0
	player.position = Vector3(0,0,-17)
	player.head.rotation.x = 0
	player.rotation.y = PI
	await physics_frame
	check(detector.visible_candidate(sample,player.camera),"Detección DLC a 17 m")
	player.position.z = -19
	await physics_frame
	check(not detector.visible_candidate(sample,player.camera),"Límite 18 m")
	player.position.z = -17
	await physics_frame
	sample.pelo_corto = false
	check(not detector.visible_candidate(sample,player.camera),"Pelo largo no detectado")
	sample.pelo_corto = true
	sample.presentation = "hombre"
	check(not detector.visible_candidate(sample,player.camera),"Hombre con pelo corto no detectado")
	sample.presentation = "mujer"
	var blocker := sample.duplicate()
	blocker.serial += 1
	blocker.render_pos = Vector2(0,-10)
	crowd.nearby.append(blocker)
	check(not detector.visible_candidate(sample,player.camera),"Oclusión por peatón")
	crowd.nearby.clear()
	var obstacle := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1,3,0.2)
	shape.shape = box
	obstacle.add_child(shape)
	obstacle.position = Vector3(0,1,-7)
	city.add_child(obstacle)
	await physics_frame
	check(not detector.visible_candidate(sample,player.camera),"Oclusión por pared")
	obstacle.queue_free()
	await physics_frame
	check(detector.visible_candidate(sample,player.camera),"Línea de visión recuperada")
	crowd.nearby.append(sample)
	player.locked = true
	detector._process(0.06)
	detector._process(0.99)
	check(detector.total == 0 and detector.marker_ready and detector.marker_box.size.y > 0,"Recuadro completo y tiempo de mirada")
	detector._process(0.02)
	check(detector.total == 1 and detector.alert_points == 1 and detector.scored.size() == 1,"Premio DLC")
	detector._process(1.1)
	detector._confirm(sample)
	check(detector.total == 1,"No duplica el premio")
	detector.sound.stop()
	await create_timer(0.15).timeout
	detector.configure_input(true)
	player.touch_mode = true
	sample.serial += 10
	detector._process(0.06)
	detector._process(0.64)
	check(detector.total == 1,"Táctil conserva el tiempo de mirada")
	detector._process(0.02)
	check(detector.total == 2 and detector.scored.size() == 2,"DLC táctil: una detección a los 0.65 s")
	detector.sound.stop()
	await create_timer(0.15).timeout
	var third := sample.duplicate()
	third.serial += 10
	crowd.nearby.clear()
	crowd.nearby.append(third)
	detector._process(0.06)
	detector._process(0.66)
	check(detector.total == 3 and detector.scored.size() == 3 and detector.alert_points == 1,"Contador 1, 2, 3")
	detector._confirm(third)
	check(detector.total == 3,"No duplica tercera detección")
	detector.sound.stop()
	current_scene.get_node("Musica").stop()
	await create_timer(0.25).timeout
	city.get_node("Pausa")._return_to_menu()
	await scene_changed
	check(root.title == ProjectSettings.get_setting("application/config/name"), "Título restaurado al volver a portada")
	current_scene.get_node("Jugar").pressed.emit()
	await scene_changed
	for frame in 5:
		await physics_frame
	city = current_scene.get_node("Distrito")
	detector = city.get_node("Deteccion")
	check(city.get_node("Pausa").game_title.text == "CAZANDO PANCITAS", "Título modo original")
	check(not city.tomboy_mode and not detector.tomboy_mode and detector.total == 0 and detector.max_distance == 15.0, "Jugar conserva reglas y puntos propios")
	check(city.get_node("Peatones").sight_range == 16.0,"Jugar conserva rango original")
	city.get_node("Pausa")._return_to_menu()
	await scene_changed
	await create_timer(0.25).timeout
	current_scene.get_node("DLC2").pressed.emit()
	await scene_changed
	for frame in 5:
		await physics_frame
	city = current_scene.get_node("Distrito")
	detector = city.get_node("Deteccion")
	check(root.title == "Cazando Quesitos" and city.get_node("Pausa").game_title.text == "CAZANDO QUESITOS", "Título DLC2")
	check(city.game_mode == "dlc2" and detector.tomboy_mode and detector.max_distance == 18.0 and detector.total == 0,"DLC2 replica el primer DLC")
	var same_count := 0
	for npc in city.get_node("Peatones").walkers:
		if detector.eligible(npc):
			same_count += 1
			check(detector.value(npc) == 1,"DLC2 conserva el contador")
	check(same_count == count,"DLC2 conserva los objetivos")
	city.get_node("Pausa")._return_to_menu()
	await scene_changed
	await create_timer(0.25).timeout
	check(root.title == ProjectSettings.get_setting("application/config/name"), "Título restaurado desde DLC2")
	print("DLC y DLC2: ", "OK" if failures == 0 else "%d fallos" % failures)
	quit(0 if failures == 0 else 1)
