extends SceneTree
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		push_error(detail)

func run() -> void:
	change_scene_to_file("res://main_menu.tscn")
	await scene_changed
	await process_frame
	var menu := current_scene
	var dlc3: Button = menu.get_node("DLC3")
	check(dlc3.get_global_rect().position.x > menu.get_node("DLC2").get_global_rect().end.x,"DLC3 al costado")
	dlc3.pressed.emit()
	await scene_changed
	await process_frame
	await physics_frame
	var city := current_scene.get_node("Distrito")
	var action := city.get_node("Accion")
	var crowd := city.get_node("Peatones")
	var player := city.get_node("Explorador")
	check(city.game_mode == "dlc3" and not city.has_node("Deteccion") and not city.has_node("Quesitos"),"Modo separado")
	check(root.title == "DLC3 · Acción","Título")
	current_scene.get_node("Musica").stop()
	action.set_physics_process(false)
	player.set_physics_process(false)
	crowd.set_physics_process(false)
	crowd.set_process(false)
	player.position = Vector3(0,0,-6)
	player.rotation.y = PI
	player.head.rotation.x = atan2(1.13-player.camera.global_position.y,6.0)
	player.locked = true
	action._control_changed(true)
	var npc: Dictionary = crowd.walkers[0]
	npc.render_pos = Vector2.ZERO
	npc.floor_y = 0.0
	npc.yaw = 0.0
	crowd.nearby.clear()
	crowd.nearby.append(npc)
	await physics_frame
	action.shoot()
	check(action.total == 1 and crowd.defeated.has(npc.serial),"Impacto y personaje caído")
	check(action.flash > 0.0 and action.hit > 0.0 and action.effects.size() == 1 and action.marks.size() == 1,"Pulso e impacto")
	check(action.sound.stream is AudioStreamWAV and action.sound.max_polyphony == 3 and action.sound.playing,"Muestra de disparo limitada")
	var initial: Transform3D = crowd._fall_pose(npc,0.0)
	var falling: Transform3D = crowd._fall_pose(npc,0.52)
	var landed: Transform3D = crowd._fall_pose(npc,1.0)
	check(initial.basis.y.y > falling.basis.y.y and falling.basis.y.y > 0.0 and is_zero_approx(landed.basis.y.y),"Caída por etapas")
	check(landed.origin.y > npc.floor_y and landed.basis.y.normalized().is_equal_approx(npc.fall_axis),"Dirección y altura final")
	for i in 50:
		action.shoot()
	check(action.shots == 51 and action.total == 1,"Munición infinita sin doble conteo")
	player.set_locked(false)
	check(not action.sound.playing and action.flash == 0.0 and action.hit == 0.0 and not action.visible,"Pausa limpia los efectos")
	action.shoot()
	check(action.shots == 51,"No dispara pausado")
	var touch = preload("res://touch_controls.gd").new()
	touch.fire_enabled = true
	root.add_child(touch)
	await process_frame
	var finger := InputEventScreenTouch.new()
	finger.index = 1
	finger.position = touch.fire_box().get_center()
	finger.pressed = true
	touch._input(finger)
	check(touch.firing() and touch.look_id == -1,"Disparo táctil")
	player.touch_controls = touch
	player.touch_mode = true
	player.set_locked(true)
	action._physics_process(0.01)
	action._physics_process(0.04)
	check(action.shots == 52,"Respeta el intervalo entre pulsos")
	action._physics_process(0.09)
	check(action.shots == 53,"Disparo sostenido")
	var look := InputEventScreenTouch.new()
	look.index = 2
	look.position = Vector2(30,100)
	look.pressed = true
	touch._input(look)
	check(touch.firing() and touch.look_id == 2,"Mirar mientras dispara")
	finger.pressed = false
	touch._input(finger)
	check(not touch.firing() and touch.look_id == 2,"Liberar disparo")
	action._physics_process(0.3)
	check(action.shots == 53 and action.flash == 0.0,"Cesa al soltar el botón")
	check(action.detail_for(true,2,false) == 1 and action.detail_for(true,0,true) == 0,"Límite gráfico móvil")
	check(action.detail_for(false,2,false) == 3 and action.detail_for(false,0,false) == 0,"Perfiles gráficos de escritorio")
	player.touch_mode = false
	action.graphics.level = 2
	action._update_quality()
	for i in 12:
		action._burst(Vector3.ZERO)
	check(action.effects.size() == 9 and action.effects.back().amount == 52 and action.blaster.detail == 3,"Alto: ráfagas y carcasa detalladas con tope")
	action.graphics.level = 0
	action._update_quality()
	action._burst(Vector3.ZERO)
	check(action.effects.size() == 4 and action.effects.back().amount == 10 and action.blaster.detail == 0,"Bajo: reutilización y menor carga")
	player.touch_mode = false
	player.touch_controls = null
	touch.queue_free()
	crowd.set_physics_process(true)
	crowd.set_process(true)
	await create_timer(0.85).timeout
	check(crowd.defeated[npc.serial] == 1.0 and npc.has("rest_pose"),"La pose queda estable")
	city.get_node("Pausa")._return_to_menu()
	await scene_changed
	await process_frame
	check(root.title == ProjectSettings.get_setting("application/config/name"),"Regresa al menú")
	await create_timer(0.15).timeout
	print("DLC3: ", "OK" if failures == 0 else "%d fallos" % failures)
	quit(0 if failures == 0 else 1)
