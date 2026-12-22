extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func press(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		root.push_input(event, true)

func run() -> void:
	var city = load("res://city.tscn").instantiate()
	root.add_child(city)
	await process_frame
	var graphics = city.graphics
	graphics.config_path = "user://profile-test-%s.cfg" % OS.get_process_id()
	var crowd = city.get_node("Peatones")
	var ok: bool = graphics.read_level() == 2
	graphics.section = "web_touch"
	ok = ok and graphics.read_level() == 0
	graphics.level = 1
	ok = ok and graphics.save_level() == OK and graphics.read_level() == 1
	graphics.section = "web"
	ok = ok and graphics.read_level() == 2
	graphics.level = 0
	ok = ok and graphics.save_level() == OK
	graphics.section = "windows"
	ok = ok and graphics.read_level() == 2
	for level in 3:
		press(KEY_F2)
		press(KEY_1 + level)
		await process_frame
		ok = ok and city.player.options_open and not city.player.locked
		ok = ok and graphics.read_level() == level and graphics.level == level
		ok = ok and crowd.walkers.size() == 900 and crowd.batches.size() == 60
		ok = ok and crowd.lod_distances == graphics.WINDOWS[level][7]
		ok = ok and city.sun.directional_shadow_max_distance == graphics.WINDOWS[level][1]
		ok = ok and city.environment.ssao_enabled == (level == 2 and RenderingServer.get_current_rendering_method() == "forward_plus")
		ok = ok and crowd.shared_material.get_shader_parameter("mip_bias") == graphics.WINDOWS[level][6]
		ok = ok and city.lamps[0].visible == (level > 0)
		press(KEY_F2)
		ok = ok and paused and city.player.options_open and city.get_node("Pausa").options.visible
		press(KEY_ESCAPE)
		await process_frame
		ok = ok and not city.player.options_open
		print("quality ", level, " saved ", graphics.read_level(), " checks ",ok)
	graphics.section = "web"
	ok = ok and graphics.read_level() == 0
	ok = ok and check_adaptation()
	graphics.web = true
	graphics.touch_web = true
	graphics.mobile_economy = true
	graphics.apply(city,0)
	ok = ok and is_equal_approx(root.scaling_3d_scale,.48)
	ok = ok and root.msaa_3d == Viewport.MSAA_DISABLED and not city.sun.shadow_enabled
	ok = ok and crowd.lod_distances == Vector3(3.2,8.5,27.0)
	graphics.mobile_economy = false
	graphics.apply(city,1)
	ok = ok and is_equal_approx(root.scaling_3d_scale,.77) and root.msaa_3d == Viewport.MSAA_DISABLED
	graphics.apply(city,2)
	ok = ok and is_equal_approx(root.scaling_3d_scale,.92) and root.msaa_3d == Viewport.MSAA_2X
	print("MOBILE TIER AND 3D SCALE: ", "OK" if ok else "FAIL")
	DirAccess.remove_absolute(graphics.config_path)
	quit(0 if ok else 1)

func check_adaptation() -> bool:
	const Mobile := preload("res://mobile_quality.gd")
	var ok := Mobile.start_tier(4,2.0) == 0 and Mobile.start_tier(4,4.0) == 1
	ok = ok and Mobile.start_tier(8,4.0) == 2 and Mobile.start_tier(8,8.0) == 3
	ok = ok and Mobile.start_tier(6,0.0) == 2
	var coach := Mobile.new()
	coach.tier = 3
	for i in 320:
		coach.update_frame(1.0/30.0)
	ok = ok and coach.tier == 2
	for i in 550:
		coach.update_frame(1.0/60.0)
	ok = ok and coach.tier == 2
	for i in 575:
		coach.update_frame(1.0/60.0)
	ok = ok and coach.tier == 3
	coach.update_frame(2.0)
	return ok and coach.tier == 3 and coach.warm == Mobile.WARMUP
