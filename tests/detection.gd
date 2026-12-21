extends SceneTree
var failures := 0
func check(value: bool, label: String) -> void:
	if not value:
		failures += 1
		push_error(label)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var city := (load("res://city.tscn") as PackedScene).instantiate()
	root.add_child(city)
	for i in 20:
		await physics_frame
	var detector = city.get_node("Deteccion")
	var crowd = city.get_node("Peatones")
	var player = city.get_node("Explorador")
	check(crowd.walkers.size() == 528, "528 peatones")
	check(crowd.VARIANTS == 20, "20 perfiles")
	var eligible_count := 0
	for npc in crowd.walkers:
		if detector.eligible(npc):
			eligible_count += 1
			check(npc.type % 2 == 0 and crowd.GARMENTS[npc.type] == "deportivo", "Atributos y ropa coinciden")
	check(eligible_count > 0, "Hay objetivos")
	var example: Dictionary = crowd.walkers[0]
	var sample: Dictionary = example.duplicate()
	sample.adult = true
	sample.presentation = "mujer"
	sample.abdomen_expuesto = true
	sample.pancita_visible = true
	sample.abdomen_plano = true
	sample.abdominales = false
	sample.piercing = "aro_plata"
	sample.tatuaje = "luna"
	check(detector.value(sample) == 300, "Puntos acumulables")
	sample.abdominales = true
	sample.abdomen_plano = false
	check(detector.value(sample) == 350, "Abdominales")
	sample.presentation = "hombre"
	check(not detector.eligible(sample), "Hombre excluido")
	sample.presentation = "mujer"
	sample.adult = false
	check(not detector.eligible(sample), "Menor excluido")
	sample.adult = true
	sample.abdomen_expuesto = false
	check(not detector.eligible(sample), "Abdomen cubierto excluido")
	sample.abdomen_expuesto = true
	# Isolated target and camera positions avoid assumptions about street layout.
	sample.render_pos = Vector2(0,0)
	sample.floor_y = 0.0
	sample.tall = 1.0
	sample.wide = 1.0
	sample.yaw = 0.0
	sample.serial = 9999
	player.position = Vector3(0,0,-4)
	player.head.rotation.x = 0
	player.rotation.y = PI
	await physics_frame
	check(detector.visible_candidate(sample,player.camera), "Frente visible a cuatro metros")
	sample.yaw = PI
	check(not detector.visible_candidate(sample,player.camera), "Espalda excluida")
	sample.yaw = 0.0
	player.position.z = -17.0
	await physics_frame
	check(not detector.visible_candidate(sample,player.camera), "Más de quince metros excluido")
	player.position = Vector3(0,0,-4)
	player.rotation.y = 0
	await physics_frame
	check(not detector.visible_candidate(sample,player.camera), "Fuera de pantalla excluido")
	player.rotation.y = PI
	var obstacle := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1,3,0.2)
	shape.shape = box
	obstacle.add_child(shape)
	obstacle.position = Vector3(0,1,-2)
	city.add_child(obstacle)
	await physics_frame
	check(not detector.visible_candidate(sample,player.camera), "Obstáculo excluido")
	obstacle.queue_free()
	await physics_frame
	check(detector.visible_candidate(sample,player.camera), "Recupera línea de visión")
	crowd.in_range.append(sample)
	player.locked = true
	detector._process(0.4)
	check(detector.total == 0 and detector.held < 1.0, "Mirada breve sin puntuar")
	detector._process(0.4)
	check(detector.total == 0, "Aún no se cumple un segundo")
	detector._process(0.21)
	check(detector.total == 350 and detector.alert_time == 1.0, "Puntos y alerta simultáneos")
	detector._confirm(sample)
	check(detector.total == 350 and detector.scored.has(9999), "No duplica puntos")
	print("Detección: ", "OK" if failures == 0 else "%d fallos" % failures)
	quit(0 if failures == 0 else 1)
