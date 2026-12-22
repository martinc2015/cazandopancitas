extends SceneTree

var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func settle() -> void:
	for frame in range(4):
		await process_frame

func run() -> void:
	for method in ["key", "mouse"]:
		change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
		await scene_changed
		await settle()
		var menu := current_scene
		var play: Button = menu.get_node("Jugar")
		var picture: TextureRect = menu.get_node("ImagenPortada")
		var footer: Label = menu.get_node("DatosVersion")
		check(picture.texture == preload("res://assets/portada/portada2.png"), "No se cargó portada2")
		check(picture.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "La portada no conserva proporción")
		check(not footer.text.is_empty(), "Falta el pie de versión")
		check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "Cursor capturado antes de Jugar")
		check(play.has_focus(), "Jugar sin foco de teclado")
		check(menu.has_node("Salir") == (not OS.has_feature("web")), "Salir en plataforma incorrecta")
		menu.get_node("Configuración").pressed.emit()
		var options = menu.get_node("OpcionesGraficas")
		check(options.visible and (options.automatic.button_pressed if menu.graphics.is_auto() else options.choices[menu.graphics.read_level()].button_pressed), "Perfil inicial")
		options.close()
		await settle()
		check(play.has_focus(), "Falta foco al cerrar configuración")
		if method == "key" and DisplayServer.get_name() != "headless" and OS.has_environment("CAZANDO_MENU_CAPTURE"):
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(OS.get_environment("CAZANDO_MENU_CAPTURE"))
		if method == "key":
			for down in [true, false]:
				var key := InputEventKey.new()
				key.keycode = KEY_ENTER
				key.physical_keycode = KEY_ENTER
				key.pressed = down
				Input.parse_input_event(key)
				Input.flush_buffered_events()
				await process_frame
		else:
			var center := play.get_global_rect().get_center()

			var motion := InputEventMouseMotion.new()
			motion.position = center
			motion.global_position = center
			root.push_input(motion, true)
			Input.flush_buffered_events()
			await process_frame
			for down in [true, false]:
				var mouse := InputEventMouseButton.new()
				mouse.position = center
				mouse.global_position = center
				mouse.button_index = MOUSE_BUTTON_LEFT
				mouse.pressed = down
				root.push_input(mouse, true)
				Input.flush_buffered_events()
				await process_frame
		await settle()
		check(current_scene.scene_file_path == "res://game_session.tscn", "No inicia la ciudad con: " + method)
		var explorer := current_scene.get_node_or_null("Distrito/Explorador")
		check(explorer != null and (DisplayServer.get_name() == "headless" or explorer.get("locked")), "No captura el cursor al jugar con: " + method)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		current_scene.get_node("Musica").stop()
		await create_timer(0.1).timeout
	print("CONFIGURACION PORTADA: %s" % ("OK (Enter y clic)" if failures == 0 else "%d fallas" % failures))
	quit(0 if failures == 0 else 1)
