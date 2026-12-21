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
	if gameplay:
		current_scene.get_node("Jugar").pressed.emit()
		await scene_changed
		await frames(3)
		check(current_scene.scene_file_path == "res://game_session.tscn", "Jugar no entra al distrito")
		var player = current_scene.get_node_or_null("Distrito/Explorador")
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
		var hud = current_scene.get_node("Distrito/Pausa")
		var crowd = current_scene.get_node("Distrito/Peatones")
		send_key(KEY_ESCAPE,true)
		send_key(KEY_ESCAPE,false)
		var clock: float = crowd.walk_time
		await frames(4)
		check(paused and hud.pause_panel.visible and not player.locked, "Esc debe pausar")
		check(crowd.walk_time == clock, "La multitud sigue avanzando en pausa")
		send_key(KEY_F2,true)
		check(hud.options.visible, "Falta configuración en pausa")
		send_key(KEY_ESCAPE,true)
		check(paused and hud.pause_panel.visible and not hud.options.visible, "Cerrar configuración perdió la pausa")
		send_key(KEY_ESCAPE,true)
		check(not paused and player.locked, "No reanuda con Esc")
		send_key(KEY_ESCAPE,true)
		hud.pause_panel.find_child("Menú principal",true,false).pressed.emit()
		await scene_changed
		await frames(3)
		check(not paused and current_scene.has_node("Jugar"), "No volvió a la portada")
		print("PAUSA Y REGRESO AL MENÚ: ", "OK" if failures == 0 else "ERROR")
	send_key(KEY_ESCAPE,false)
	send_key(KEY_ESCAPE,true,true)
	await frames(3)
	if failures > 0:
		quit(1)
		return
	print("ESC ENVIADO DESDE ", "PARTIDA" if gameplay else "PORTADA")
	send_key(KEY_ESCAPE,true)
	await frames(8)
	push_error("Escape no cerró el juego")
	quit(1)