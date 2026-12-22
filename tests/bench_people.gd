extends SceneTree

func _initialize():
	call_deferred("run")

func run():
	root.borderless = true
	root.size = Vector2i(1920,1080)
	Engine.max_fps=0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var start=Time.get_ticks_usec()
	var city=load("res://city.tscn").instantiate()
	root.add_child(city)
	await process_frame
	print("startup ms ",(Time.get_ticks_usec()-start)/1000)
	var player=city.get_node("Explorador")
	var crowd=city.get_node("Peatones")
	await create_timer(1).timeout
	print("viewport ",root.size," renderer ",RenderingServer.get_current_rendering_method())
	for level in 3:
		city.graphics.apply(city,level)
		print("profile ",city.graphics.LABELS[level]," msaa ",root.msaa_3d," LOD ",crowd.lod_distances)
		if crowd.walkers.size()!=900 or crowd.batches.size()!=60 or root.msaa_3d!=city.graphics.WINDOWS[level][5]:
			push_error("Perfil o población incorrectos")
			quit(1)
			return
		for pos in [Vector3(7.7,0,21),Vector3(7.7,.2,7.7)]:
			player.global_position=pos
			var samples=[]
			for i in 300:
				var t=Time.get_ticks_usec()
				await process_frame
				if i>=30: samples.append(Time.get_ticks_usec()-t)
			samples.sort()
			print("position ",pos," fps ",1e6*samples.size()/samples.reduce(func(a,b):return a+b)," p95 ms ",samples[256]/1000.0," visible ",Array(crowd.visible_slots).reduce(func(a,b):return a+b)," tris ",RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	quit()
