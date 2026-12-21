extends SceneTree

var city
var player: CharacterBody3D
var crowd
var actors: Array[Dictionary] = []
var errors := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, text: String) -> void:
	if not ok:
		errors += 1
		push_error(text)

func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func step(count: int) -> void:
	for i in range(count):
		await physics_frame

func set_walkers(specs: Array) -> void:
	for npc in crowd.walkers:
		npc.body.collision_layer = 0
	crowd.walkers.clear()
	for i in range(specs.size()):
		var npc := actors[i]
		npc.along_z = true
		npc.fixed = specs[i][0]
		npc.at = specs[i][1]
		npc.speed = specs[i][2]
		npc.sign = specs[i][3]
		npc.lo = 0.0
		npc.hi = 60.0
		crowd.walkers.append(npc)

func run_route(name: String, specs: Array, sprint := false, wall := false) -> void:
	set_walkers(specs)
	player.locked = true
	player.global_position = Vector3(0,0.02,30.0)
	player.rotation.y = 0.0
	player.velocity = Vector3.ZERO
	crowd.passing_id = -1
	await step(8)
	var maximum_step := 0.0
	var minimum_gap := INF
	var min_x := 0.0
	var max_x := 0.0
	var previous := player.global_position
	key(KEY_SHIFT,sprint)
	key(KEY_W,true)
	for i in range(215):
		await physics_frame
		var current := player.global_position
		maximum_step = maxf(maximum_step, previous.distance_to(current))
		previous = current
		min_x = minf(min_x,current.x)
		max_x = maxf(max_x,current.x)
		for npc in crowd.walkers:
			minimum_gap = minf(minimum_gap,Vector2(current.x,current.z).distance_to(crowd.center(npc,npc.at)))
	key(KEY_W,false)
	key(KEY_SHIFT,false)
	check(player.global_position.z < 23.0, "%s: no pasó al peatón" % name)
	check(maxf(-min_x,max_x) >= 0.28, "%s: no hubo desvío lateral" % name)
	check(minimum_gap >= 0.655, "%s: invadió un cuerpo (%.3f)" % [name,minimum_gap])
	check(maximum_step < 0.135, "%s: desplazamiento discontinuo (%.3f)" % [name,maximum_step])
	if wall:
		check(min_x < -0.44 and max_x < 0.23, "%s: no eligió el lado libre de la pared" % name)
	print("%s: posición %s, separación %.3f m, desplazamiento máximo %.3f m/paso" % [name,player.global_position,minimum_gap,maximum_step])
	await step(12)

func run() -> void:
	city = (load("res://city.tscn") as PackedScene).instantiate()
	root.add_child(city)
	await step(14)
	player = city.get_node("Explorador")
	crowd = city.get_node("Peatones")
	for i in range(4):
		actors.append(crowd.walkers[i])
	var start := player.global_position
	player.locked = true
	key(KEY_W,true)
	await step(125)
	key(KEY_W,false)
	check(player.global_position.z < start.z-3.0, "La multitud real de la salida impide caminar")
	set_walkers([[0.0,26.5,0.0,1.0]])
	player.global_position = Vector3(0,0.02,30.0)
	player.velocity = Vector3.ZERO
	await step(5)
	var collision := KinematicCollision3D.new()
	check(player.test_move(player.global_transform,Vector3(0,0,-4.0),collision)
		and collision.get_collider() == actors[0].body,
		"Falta una colisión física del peatón, además del desvío")
	await run_route("Quieto de frente",[[0.0,26.5,0.0,1.0]])
	await run_route("En movimiento de frente",[[0.0,24.0,1.44,1.0]])
	await run_route("Oblicuo",[[0.4,26.5,0.55,1.0]])
	await run_route("Tres peatones corriendo",[[0.0,27.0,0.45,1.0],[0.65,24.8,0.4,1.0],[-0.4,22.6,0.65,1.0]],true)
	var wall := StaticBody3D.new()
	var wall_shape := CollisionShape3D.new()
	var volume := BoxShape3D.new()
	volume.size = Vector3(0.36,3.0,12.0)
	wall_shape.shape = volume
	wall.add_child(wall_shape)
	wall.position = Vector3(0.76,1.48,26.5)
	city.add_child(wall)
	await run_route("Pared a la derecha",[[0.0,26.5,0.0,1.0]],false,true)
	wall.queue_free()
	set_walkers([[0.0,27.0,1.48,1.0]])
	player.global_position = Vector3(0,0.02,30.0)
	player.rotation.y = 0.0
	player.velocity = Vector3.ZERO
	await step(150)
	check(actors[0].stopped and actors[0].at < 29.36,"El peatón invade al jugador parado")
	print("Jugador parado: peatón detuvo su avance a %.3f m" % (30.0-actors[0].at))
	var motion := InputEventMouseMotion.new()
	motion.screen_relative = Vector2(40.0,-20.0)
	player._unhandled_input(motion)
	check(absf(player.rotation.y)>0.05,"Ratón no gira la cámara")
	print("Peatones: %s" % ("OK" if errors == 0 else "%d fallos" % errors))
	quit(0 if errors == 0 else 1)