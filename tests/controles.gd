extends SceneTree

var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func send_key(code: Key, pressed: bool, repeat := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	event.echo = repeat
	root.push_input(event, true)

func send_mouse(relative: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.relative = relative
	motion.screen_relative = relative
	root.push_input(motion, true)

func frames(count: int) -> void:
	for i in range(count):
		await process_frame

func run() -> void:
	var gameplay := "--partida" in OS.get_cmdline_user_args()
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	await frames(3)
	check(current_scene.scene_file_path == "res://main_menu.tscn", "Falta la portada de inicio")
	var menu := current_scene
	send_key(KEY_ESCAPE,true)
	await frames(2)
	check(current_scene == menu and not paused and menu.get_node("Jugar").has_focus(), "Esc modificó la portada")
	send_key(KEY_F2,true)
	send_key(KEY_F2,true)
	check(menu.options.visible, "F2 no debe cerrar Configuracion")
	send_key(KEY_ESCAPE,true)
	check(not menu.options.visible and not paused and menu.get_node("Jugar").has_focus(), "Esc no volvio a la portada")
	if gameplay:
		current_scene.get_node("Jugar").pressed.emit()
		await scene_changed
		await frames(3)
		check(current_scene.scene_file_path == "res://game_session.tscn", "Jugar no entra al distrito")
		var player = current_scene.get_node_or_null("Distrito/Explorador")
		var obelisk := current_scene.get_node_or_null("Distrito/PerimetroVisual/Obelisco") as Node3D
		check(obelisk != null and obelisk.position.z < -104.0 and obelisk.get_child_count() == 6, "OBELISK: missing landmark")
		if obelisk:
			for part in obelisk.get_children():
				check(part is MeshInstance3D, "OBELISK: added physics to the skyline")
		var music: AudioStreamPlayer = current_scene.get_node("Musica")
		check(music.playing and music.stream.loop and music.volume_db < -14, "Falta música de fondo en bucle")
		if player == null:
			quit(1)
			return
		check(player.locked and player.wants_control, "El arranque no activa el ratón sin un clic extra")
		var start_forward: Vector3 = player.transform.basis.z
		# Many relative events represent a full turn plus 90 degrees; yaw never clamps.
		for i in range(80):
			send_mouse(Vector2((2.0*TAU+PI/2.0)/(80.0*0.0022),0.0))
		check(absf(start_forward.dot(player.transform.basis.z)) < 0.01, "No gira libremente en horizontal")
		send_mouse(Vector2(0,6000.0))
		check(is_equal_approx(player.head.rotation.x,-1.45), "Mirada hacia arriba no respeta el límite")
		send_mouse(Vector2(0,-12000.0))
		check(is_equal_approx(player.head.rotation.x,1.45), "Mirada hacia abajo no respeta el límite")
		var prior: Basis=player.transform.basis
		root.focus_exited.emit()
		check(not player.locked and player.wants_control, "Se pierde la intención de captura al cambiar de ventana")
		send_mouse(Vector2(220.0,0.0))
		check(player.transform.basis.is_equal_approx(prior), "La cámara se mueve fuera de foco")
		root.focus_entered.emit()
		check(player.locked, "No se reactiva el ratón al volver, sin clic")
		send_mouse(Vector2(-200.0,0.0))
		check(not player.transform.basis.is_equal_approx(prior), "El ratón ya no mueve la cámara al retomar")
		print("MOUSE LOOK Y RECAPTURA: OK")
		var eye: float = player.head.position.y
		for key in [KEY_CTRL, KEY_C]:
			var evt := InputEventKey.new()
			evt.keycode = key
			evt.physical_keycode = key
			evt.pressed = true
			Input.parse_input_event(evt)
			Input.flush_buffered_events()
			for i in range(24):
				player._physics_process(1.0 / 60.0)
			check(player.crouching and player.head.position.y < eye - 0.5, "CROUCH: camera did not lower")
			var released := evt.duplicate() as InputEventKey
			released.pressed = false
			Input.parse_input_event(released)
			Input.flush_buffered_events()
			for i in range(24):
				player._physics_process(1.0 / 60.0)
			check(not player.crouching and absf(player.head.position.y - eye) < 0.02, "CROUCH: camera did not recover")
		print("CROUCH CTRL/C: OK")
		for i in range(40):
			await physics_frame
		check(player.is_on_floor(), "JUMP: did not start on ground")
		var takeoff: float = player.position.y
		send_key(KEY_SPACE,true)
		for i in range(12):
			await physics_frame
		check(player.position.y > takeoff + 0.40, "JUMP: space did not cause ascent")
		var airborne_y: float = player.position.y
		send_key(KEY_SPACE,true,true)
		for i in range(60):
			await physics_frame
		check(player.is_on_floor() and absf(player.position.y-takeoff) < .05 and airborne_y > takeoff, "JUMP: did not land or repeated")
		send_key(KEY_SPACE,false)
		print("JUMP SPACE: OK")
		var hud = current_scene.get_node("Distrito/Pausa")
		var crowd = current_scene.get_node("Distrito/Peatones")
		var detector = current_scene.get_node("Distrito/Deteccion")
		detector.target = crowd.walkers[0]
		detector.held = 0.64
		detector.alert_time = 0.7
		player.velocity.x = 2.0
		var before: Transform3D = player.transform
		var at: float = crowd.walkers[0].at
		send_key(KEY_ESCAPE,true)
		send_key(KEY_ESCAPE,false)
		send_key(KEY_ESCAPE,true,true)
		send_mouse(Vector2(100,200))
		var clock: float = crowd.walk_time
		await frames(4)
		check(paused and hud.pause_panel.visible and not player.locked, "Esc debe pausar")
		check(music.stream_paused, "La música sigue en pausa")
		check(crowd.walk_time == clock and crowd.walkers[0].at == at, "La multitud sigue avanzando en pausa")
		check(player.transform == before and player.velocity.x == 2.0, "Movimiento en pausa")
		check(detector.held == 0.64 and detector.alert_time == 0.7 and detector.total == 0, "Cambió la detección en pausa")
		send_key(KEY_F2,true)
		check(hud.options.visible, "Falta configuración en pausa")
		send_key(KEY_F2,true)
		check(hud.options.visible and paused, "F2 no debe cerrar Configuracion de pausa")
		send_key(KEY_ESCAPE,true)
		check(paused and hud.pause_panel.visible and not hud.options.visible, "Esc debe volver a pausa sin reanudar")
		send_key(KEY_ESCAPE,true)
		check(not paused and player.locked, "No reanuda con Esc")
		check(music.playing and not music.stream_paused, "No se reanudó la música")
		check(detector.held == 0.64 and detector.target.serial == crowd.walkers[0].serial, "Se perdió el progreso")
		await frames(3)
		check(crowd.walk_time > clock and detector.alert_time < 0.7, "Los relojes no se reanudaron")
		send_key(KEY_ESCAPE,true)
		hud.pause_panel.find_child("Menú principal",true,false).pressed.emit()
		await scene_changed
		await frames(3)
		check(not paused and current_scene.has_node("Jugar"), "No volvió a la portada")
		print("PAUSA Y REGRESO AL MENÚ: ", "OK" if failures == 0 else "ERROR")
	send_key(KEY_ESCAPE,false)
	send_key(KEY_ESCAPE,true,true)
	await frames(3)
	send_key(KEY_ESCAPE,true)
	await frames(3)
	check(not paused and current_scene.has_node("Jugar"), "Esc debe ignorarse en portada")
	print("ESC EN PORTADA: ", "OK" if failures == 0 else "ERROR")
	# Let the dummy audio mixer retire the Ogg stream after leaving the city.
	await create_timer(0.16).timeout
	quit(0 if failures == 0 else 1)
