extends SceneTree

var errors := 0
var player: CharacterBody3D
var crowd

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		errors += 1
		push_error(message)

func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func look(dx: float, dy: float = 0.0) -> void:
	var event := InputEventMouseMotion.new()
	event.screen_relative = Vector2(dx,dy)
	player._unhandled_input(event)

func step(count: int) -> void:
	for i in count:
		await physics_frame

func run() -> void:
	var city := (load("res://city.tscn") as PackedScene).instantiate()
	root.add_child(city)
	await step(14)
	player = city.get_node("Explorador")
	crowd = city.get_node("Peatones")
	player.locked = true
	check(crowd.walkers.size() == 352, "Se mantienen exactamente 352 peatones")
	look(player.rotation.y / 0.0022)
	await step(8)
	var initial := player.global_position
	var contacts := {}
	var min_v := INF
	key(KEY_W,true)
	for frame in range(385):
		await physics_frame
		var p := player.global_position
		var at := Vector2(p.x,p.z)
		for i in range(crowd.walkers.size()):
			var npc = crowd.walkers[i]
			var pedestrian := Vector2(npc.fixed,npc.at) if npc.along_z else Vector2(npc.at,npc.fixed)
			if pedestrian.distance_squared_to(at) < 0.55*0.55:
				contacts[i] = true
				min_v = minf(min_v,absf(player.velocity.z))
		check(absf(p.x-initial.x) < 0.025, "Un peatón desvió la marcha recta")
		if p.z <= 0.45:
			break
	key(KEY_W,false)
	await step(16)
	check(player.global_position.z <= 0.5, "La multitud no deja llegar al cruce")
	check(contacts.size() >= 3 and min_v >= 3.8, "No atravesó tres peatones sin pérdida de velocidad")
	print("Salida a cruce: ",contacts.size()," peatones atravesados; mínima velocidad de contacto: ", "%.2f m/s" % min_v)

	var junction := player.global_position
	look(PI/2.0/0.0022,48.0)
	var east := player.rotation.y
	check(absf(east+PI/2.0) < 0.015 and player.head.rotation.x < -0.06, "El ratón no permite mirar y girar libremente")
	await step(20)
	check(absf(player.rotation.y-east) < 0.0001, "La vista se centra sola al dejar de mover el ratón")
	key(KEY_UP,true)
	await step(230)
	key(KEY_UP,false)
	await step(18)
	check(player.global_position.x > junction.x+12.0 and absf(player.global_position.z-junction.z)<0.05, "No pudo doblar y recorrer la calle transversal")
	print("Giro del cruce: de ",junction," a ",player.global_position)
	look(east/0.0022)
	look(player.pitch/0.0022)
	player.global_position = Vector3(5.2,0.02,32.0)
	player.velocity = Vector3.ZERO
	await step(10)
	var wall_query := PhysicsRayQueryParameters3D.create(Vector3(5.2,1.1,32.0),Vector3(18.0,1.1,32.0),1,[player.get_rid()])
	var solid_wall := player.get_world_3d().direct_space_state.intersect_ray(wall_query)
	key(KEY_D,true)
	await step(130)
	key(KEY_D,false)
	await step(10)
	check(not solid_wall.is_empty() and absf(player.global_position.x-(solid_wall.position.x-0.36))<0.18, "El jugador debe seguir chocando con edificios")
	print("Pared intacta: ",player.global_position)
	print("Exploración libre: ", "OK" if errors == 0 else "Fallos: %d" % errors)
	quit(0 if errors == 0 else 1)