extends SceneTree

var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		if failures <= 5:
			push_error(label)

func run() -> void:
	var city := (load("res://city.tscn") as PackedScene).instantiate()
	root.add_child(city)
	var crowd = city.get_node("Peatones")
	check_paths(crowd)
	await check_motion(crowd, city.player)
	print("Navegación: ", "OK" if failures == 0 else "%d fallos" % failures)
	quit(0 if failures == 0 else 1)

func check_paths(crowd) -> void:
	var nav = crowd.navigation
	check(crowd.walkers.size() == 528 and nav.paths.size() == 22, "Población y rutas")
	check(nav.obstacles.size() > 1000, "Faltan obstáculos")
	var spawned: Array[Vector2] = []
	var nearest := INF
	for npc in crowd.walkers:
		var pos: Vector2 = npc.render_pos
		check(pos.is_equal_approx(npc.curve.sample_baked(npc.travel)), "Aparición fuera de la ruta")
		for other in spawned:
			nearest = minf(nearest,pos.distance_to(other))
		spawned.append(pos)
	check(nearest > 0.70,"Apariciones superpuestas")
	print("Separación inicial mínima %.3f m" % nearest)
	var segments := 0
	var margin: float = nav.BODY_RADIUS + nav.SIDESTEP
	# A segment's bounding box includes the entire linear interpolation.
	# Expand by the maximum sidestep in any direction, even at U-turns.
	for key in nav.paths:
		var curve: Curve2D = nav.paths[key]
		var points := curve.get_baked_points()
		check(points[0].is_equal_approx(points[-1]), "Recorrido abierto")
		var nearby := {}
		var last_cell := Vector2i(999,999)
		for i in range(1,points.size()):
			var here := points[i-1]
			var cell: Vector2i = nav.bucket(here)
			if cell != last_cell:
				last_cell = cell
				var span: Vector2 = Vector2.ONE * nav.CELL
				nearby = nav.query(Rect2(Vector2(cell)*nav.CELL,span).grow(margin+0.4))
			var swept := Rect2(here,Vector2.ZERO).expand(points[i]).grow(margin-0.0001)
			check(here.distance_to(points[i]) < 0.4,"Salto de ruta")
			for obstacle: Rect2 in nearby.values():
				check(not swept.intersects(obstacle), "Ruta %s en %s contra %s" % [key,here,obstacle])
			segments += 1
	print("Mapa: %d recorridos, %d tramos, %d obstáculos" % [nav.paths.size(),segments,nav.obstacles.size()])

func check_motion(crowd, player) -> void:
	var closest := INF
	var snapshots := 0
	var last := {}
	for center in [Vector2(8,8), Vector2(16,-16), Vector2(9,-35.7), Vector2(-24,39), Vector2(88,-72)]:
		player.position = Vector3(center.x,0.2,center.y)
		last.clear()
		for tick in 12:
			await physics_frame
			if tick < 2:
				continue
			var group: Array[Vector2] = []
			for npc in crowd.nearby:
				var p: Vector2 = npc.render_pos
				if last.has(npc.serial):
					var prior: Vector3 = last[npc.serial]
					var step: float = npc.route_pos.distance_to(Vector2(prior.x,prior.y))
					check(step > 0.005 and step < 0.04, "Atasco o salto en ruta")
					check(absf(angle_difference(prior.z,npc.yaw)) < 0.15, "Giro brusco")
				last[npc.serial] = Vector3(npc.route_pos.x,npc.route_pos.y,npc.yaw)
				check(p.distance_to(npc.route_pos) <= crowd.navigation.SIDESTEP + 0.0001, "Desvío excesivo")
				for other in group:
					closest = minf(closest,p.distance_to(other))
				group.append(p)
			snapshots += 1
	print("Proximidad: %d muestras, mínima %.3f m" % [snapshots,closest])
	check(closest > 0.50 and closest < INF, "Superposición en el recorrido")
