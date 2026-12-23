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
	check(dlc2.get_global_rect().position.x > dlc.get_global_rect().end.x and is_equal_approx(dlc2.position.y,dlc.position.y), "DLC2 al costado de DLC")
	check(dlc.get_global_rect().position.y > play.get_global_rect().end.y, "DLC debajo de Jugar")
	dlc.pressed.emit()
	await scene_changed
	for frame in 5:
		await physics_frame
	var city = current_scene.get_node("Distrito")
	var detector = city.get_node("Deteccion")
	check(root.title == "Cazando Tomboys" and city.get_node("Pausa").game_title.text == "CAZANDO TOMBOYS", "Título DLC")
	var crowd = city.get_node("Peatones")
	var player = city.get_node("Explorador")
	check(not city.has_node("Quesitos") and not detector.cheese_mode,"DLC original no tiene quesitos")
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
	check(not city.has_node("Quesitos") and not detector.cheese_mode,"Jugar no tiene quesitos")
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
	check(city.game_mode == "dlc2" and detector.cheese_mode and not detector.tomboy_mode and detector.max_distance == 18.0 and detector.total == 0,"DLC2 detecta quesitos")
	var cheese = city.get_node("Quesitos")
	crowd = city.get_node("Peatones")
	check(cheese.targets.size() == 72 and crowd.walkers.size() == 900, "72 quesitos además de 900 peatones")
	var ids := {}
	for npc in cheese.targets:
		ids[npc.serial] = true
		check(detector.eligible(npc) and detector.value(npc) == 1,"Quesito único, un punto")
		var relative_height: float = npc.position.y - crowd.surface_height(Vector2(npc.position.x,npc.position.z))
		check(relative_height >= 0.93 and relative_height <= 1.24,"Quesito flotante a la altura del abdomen")
		check(Vector2(npc.position.x,npc.position.z).distance_to(npc.curve.sample_baked(npc.travel)) < 0.001,"Quesito en ruta segura")
	check(ids.size() == 72,"IDs únicos")
	player = city.get_node("Explorador")
	for npc in cheese.targets:
		var separation := Vector2(npc.position.x,npc.position.z).distance_to(Vector2(player.global_position.x,player.global_position.z))
		check(separation > 19.0,"No hay quesitos regalados al iniciar")
	for npc in crowd.walkers:
		check(not detector.eligible(npc) and detector.value(npc) == 0,"Peatones no cuentan en DLC2")
	var before: Vector3 = cheese.targets[0].position
	for frame in 20:
		await physics_frame
	check(cheese.targets[0].position.distance_to(before) > 0.1,"Quesito en movimiento")
	check(cheese.meshes.size() == 72 and cheese.visible_count > 0,"Quesos renderizados con malla compartida")
	check(is_equal_approx(cheese.render_basis(0.0).get_scale().x,0.25),"Quesito a la mitad de la escala anterior")
	for i in cheese.meshes.size():
		if cheese.meshes[i].visible:
			check(cheese.meshes[i].position.distance_to(cheese.targets[i].position) < 0.001 and cheese.meshes[i].mesh == cheese.meshes[0].mesh,"Geometría y detección alineadas")
	# Isolate one cheese to verify distance, pedestrian occlusion, hold and dedup.
	player = city.get_node("Explorador")
	player.set_physics_process(false)
	crowd.set_physics_process(false)
	crowd.set_process(false)
	crowd.nearby.clear()
	cheese.set_physics_process(false)
	detector.set_process(false)
	var target_cheese: Dictionary = cheese.targets[0].duplicate()
	target_cheese.position = Vector3(0,1.10,0)
	player.position = Vector3(0,0,-17)
	player.rotation.y = PI
	player.head.rotation.x = atan2(target_cheese.position.y-player.camera.global_position.y,17.0)
	await physics_frame
	check(detector.visible_candidate(target_cheese,player.camera),"Quesito visible a 17 m")
	player.position.z = -19
	await physics_frame
	check(not detector.visible_candidate(target_cheese,player.camera),"Quesito fuera de alcance")
	player.position.z = -6
	player.head.rotation.x = atan2(target_cheese.position.y-player.camera.global_position.y,6.0)
	await physics_frame
	var guard: Dictionary = crowd.walkers[0].duplicate()
	guard.serial = 7890
	guard.render_pos = Vector2(0,-3)
	guard.floor_y = 0.0
	guard.yaw = 0.0
	crowd.nearby.append(guard)
	check(not detector.visible_candidate(target_cheese,player.camera),"Peatón tapa quesito")
	crowd.nearby.clear()
	cheese.nearby.clear()
	cheese.nearby.append(target_cheese)
	player.locked = true
	detector._process(0.06)
	detector._process(0.99)
	check(detector.total == 0 and detector.marker_ready,"Se mantiene un segundo de mirada")
	detector._process(0.02)
	check(detector.total == 1 and detector.alert_points == 1,"Detecta quesito")
	detector._confirm(target_cheese)
	check(detector.total == 1,"No duplica quesito")
	detector.sound.stop()
	await create_timer(0.15).timeout
	player.touch_mode = true
	detector.configure_input(true)
	var second: Dictionary = target_cheese.duplicate()
	second.serial += 1
	cheese.nearby.clear()
	cheese.nearby.append(second)
	detector._process(0.06)
	detector._process(0.64)
	check(detector.total == 1,"Táctil respeta tiempo")
	detector._process(0.02)
	check(detector.total == 2,"Táctil cuenta otro quesito")
	detector.sound.stop()
	current_scene.get_node("Musica").stop()
	await create_timer(0.25).timeout
	city.get_node("Pausa")._return_to_menu()
	await scene_changed
	await create_timer(0.25).timeout
	check(root.title == ProjectSettings.get_setting("application/config/name"), "Título restaurado desde DLC2")
	print("DLC y DLC2: ", "OK" if failures == 0 else "%d fallos" % failures)
	quit(0 if failures == 0 else 1)
