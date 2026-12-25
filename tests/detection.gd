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
	check(crowd.walkers.size() == 900, "900 peatones")
	check(crowd.VARIANTS == 20, "20 perfiles")
	var ids := {}
	crowd.set_physics_process(false)
	crowd.set_process(false)
	crowd.nearby.clear()
	player.set_physics_process(false)
	detector.set_process(false)
	var eligible_count := 0
	var triple_count := 0
	var extra_men := 0
	var extra_covered := 0
	var extra_by_region := {}
	var extra_styles := {}
	var categories := {}
	var looks := {}
	for npc in crowd.walkers:
		ids[npc.serial] = true
		looks[npc.street_style] = looks.get(npc.street_style,0)+1
		check(crowd.STREET_STYLES[mini(3,int(npc.gait.b*4.0))] == npc.street_style, "Street style channel")
		if npc.serial >= crowd.BASE_PEDESTRIAN_COUNT and npc.presentation == "hombre":
			extra_men += 1
		if npc.serial >= crowd.BASE_PEDESTRIAN_COUNT and npc.presentation == "mujer" and not detector.eligible(npc):
			extra_covered += 1
		var bits := roundi(npc.gait.a * 128)
		check(bool(bits & 64) == npc.pancita_visible and bool(bits & 32) == npc.abdomen_plano
			and bool(bits & 16) == npc.abdominales, "Tipo de abdomen enviado al shader")
		check(crowd.PIERCINGS[(bits >> 2) & 3] == npc.piercing and crowd.TATTOOS[bits & 3] == npc.tatuaje,
			"Accesorios enviados al shader")
		if detector.eligible(npc):
			eligible_count += 1
			if npc.serial >= crowd.BASE_PEDESTRIAN_COUNT:
				extra_by_region[npc.region] = extra_by_region.get(npc.region,0)+1
				extra_styles[npc.type] = true
			var combo_key := int(npc.abdominales)*4 + int(npc.piercing!="")*2 + int(npc.tatuaje!="")
			categories[combo_key] = categories.get(combo_key,0)+1
			if detector._triple(npc):
				triple_count += 1
			check(npc.type % 2 == 0 and crowd.GARMENTS[npc.type] == "deportivo", "Atributos y ropa coinciden")
	check(ids.size() == 900, "Identificadores únicos")
	check(looks.size() == 4 and looks.values().min() > 50, "Four street styles represented")
	print("Estilos: ", looks)
	check(eligible_count == 281 and extra_men == 194 and extra_covered == 30, "281 objetivos, 194 hombres y 30 mujeres cubiertas adicionales")
	check(triple_count == 4 and categories.size() == 8 and categories.values().min() == 4, "Triple is the rarest")
	check(extra_styles.size() == 5 and extra_by_region.size() == 3
		and extra_by_region.get("centro",0) >= 45, "Nuevos objetivos repartidos, incluso en el centro")
	print("281 objetivos, 4 triples; nuevos por zona: ", extra_by_region)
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
	check(detector.value(sample) == 375, "Puntos acumulables")
	sample.abdominales = true
	sample.abdomen_plano = false
	check(detector.value(sample) == 700, "Abdominales")
	sample.presentation = "hombre"
	check(not detector.eligible(sample), "Hombre excluido")
	sample.presentation = "mujer"
	sample.adult = false
	check(not detector.eligible(sample), "Menor excluido")
	sample.adult = true
	sample.abdomen_expuesto = false
	check(not detector.eligible(sample) and detector.value(sample) == 0, "Abdomen cubierto excluido")
	sample.abdomen_expuesto = true
	sample.pancita_visible = false
	check(not detector.eligible(sample), "Visibilidad independiente")
	sample.pancita_visible = true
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
	var expanded := false
	for i in range(1,41):
		sample.render_pos.x = i * 0.035
		detector.configure_input(false)
		if not detector.visible_candidate(sample,player.camera):
			detector.configure_input(true)
			if detector.visible_candidate(sample,player.camera):
				expanded = true
				break
	check(expanded, "Margen tactil mas amplio para el mismo objetivo")
	sample.render_pos.x = 0.0
	detector.configure_input(false)
	sample.yaw = PI
	check(not detector.visible_candidate(sample,player.camera), "Espalda excluida")
	sample.yaw = 0.0
	var goal: Vector3 = detector.sight.abdomen(sample)
	var head: Vector3 = detector.sight.head_position(sample)
	check(head.y > 1.68 and head.y < 1.85, "Altura de cabeza animada")
	sample.tall = 0.92
	check(is_equal_approx(detector.sight.head_position(sample).y,head.y*0.92), "Escala individual")
	sample.tall = 1.0
	var _old_stride = sample.get("stride_phase", null)
	sample["stride_phase"] = float(sample.get("stride_phase", crowd.walk_time * 2.5)) + 0.2
	crowd.walk_time += 0.2
	check(not detector.sight.head_position(sample).is_equal_approx(head),"La cabeza acompaña la marcha")
	crowd.walk_time -= 0.2
	if _old_stride == null:
		sample.erase("stride_phase")
	else:
		sample["stride_phase"] = _old_stride
	check(detector.Sight.faded(sample,Vector3(0,1.7,0.2)), "Interior oculto")
	check(not detector.Sight.faded(sample,Vector3(0,1.7,1.0)), "Visible a un metro")
	player.position = goal - player.head.position - Vector3(0,0,15)
	check(detector.visible_candidate(sample,player.camera), "Límite inclusivo a 15 m")
	player.position.z -= 0.001
	check(not detector.visible_candidate(sample,player.camera), "15,001 m excluidos")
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
	# Same line through a decorative lamp post, invisible to the player's mask.
	player.position = Vector3(7.45,0,6.15)
	sample.render_pos = Vector2(7.45,10.15)
	check(not detector.visible_candidate(sample,player.camera), "Poste visual bloquea la mirada")
	var pass_ray := PhysicsRayQueryParameters3D.create(player.camera.global_position,detector.sight.abdomen(sample),player.collision_mask,[player.get_rid()])
	check(player.get_world_3d().direct_space_state.intersect_ray(pass_ray).is_empty(), "Poste no bloquea al jugador")
	player.position = Vector3(0,0,-4)
	sample.render_pos = Vector2.ZERO
	crowd.nearby.append(sample)
	player.locked = true
	var blocker := sample.duplicate()
	blocker.serial = 1234
	blocker.presentation = "hombre"
	blocker.render_pos = Vector2(0,-2)
	crowd.nearby.append(blocker)
	for i in 12:
		detector._process(0.1)
	check(detector.total == 0 and not detector.marker_ready and not detector.sound.playing,"Peatón ocluye sin premio ni sonido")
	blocker.render_pos.x = 0.8
	detector._process(0.06)
	detector._process(0.99)
	check(detector.marker_ready and detector.total == 0 and not detector.sound.playing,"Progreso sin premio")
	blocker.render_pos.x = 0
	detector.sample_clock = 0.0
	detector._process(0.005)
	check(detector.held == 0 and detector.target.is_empty() and not detector.marker_ready,"Oclusión entre muestreos reinicia la mirada")
	blocker.render_pos = Vector2(0,1)
	detector._process(0.06)
	detector._process(0.5)
	check(detector.held == 0.5,"El peatón detrás no bloquea")
	var hud = city.get_node("Pausa")
	hud._pause()
	detector._process(0.01)
	detector._confirm(sample)
	check(detector.held == 0.5 and detector.total == 0,"Pausa conserva la mirada y bloquea puntos")
	hud._resume()
	detector._process(0.1)
	check(is_equal_approx(detector.held,0.6),"Se reanuda la misma detección")
	var twin := sample.duplicate()
	twin.serial = 10000
	twin.render_pos.x = 0.4
	crowd.nearby.append(twin)
	detector._process(0.06)
	detector._process(0.20)
	check(detector.target.serial == sample.serial,"Primer objetivo centrado")
	sample.render_pos.x = -0.4
	twin.render_pos.x = 0
	detector._process(0.4)
	check(detector.target.serial == twin.serial and detector.held == 0,"Cambiar de peatón no hereda progreso")
	detector._process(0.99)
	check(detector.total == 0 and not detector.sound.playing,"Aún no se cumple un segundo")
	var finished := [0]
	detector.sound.finished.connect(func(): finished[0] += 1)
	AudioServer.set_bus_volume_db(0,-6.0)
	detector._process(0.01)
	check(detector.total == 700 and detector.alert_time == 1.0 and detector.sound.playing,"Puntos y alerta simultáneos")
	check(is_equal_approx(AudioServer.get_bus_volume_db(0),-6.0),"Respeta el volumen")
	await settle_audio(detector.sound)
	detector._confirm(twin.duplicate())
	check(detector.total == 700 and not detector.sound.playing and finished[0] == 1,"Un premio y un sonido por ID")
	sample.render_pos.x = 0
	twin.render_pos = Vector2(0,-2)
	detector._process(0.1)
	check(detector.target.is_empty(), "Un peatón puntuado sigue tapando a otro")
	twin.render_pos.x = 1
	detector._process(0.1)
	detector._process(1.0)
	await settle_audio(detector.sound)
	check(detector.total == 1400 and detector.scored.size() == 2 and finished[0] == 2,"Dos idénticos puntúan una vez cada uno")
	detector._process(1.1)
	check(detector.total == 1400 and not detector.sound.playing,"No repite al mantener la mirada")
	check_combinations(detector, sample)
	await settle_audio(detector.sound)
	detector.configure_input(true)
	var touch_npc := sample.duplicate()
	touch_npc.serial = 30000
	touch_npc.render_pos = Vector2.ZERO
	crowd.nearby.clear()
	crowd.nearby.append(touch_npc)
	blocker.render_pos = Vector2(0,-2)
	crowd.nearby.append(blocker)
	var mobile_total: int = detector.total
	var mobile_sounds: int = finished[0]
	detector._process(0.8)
	check(detector.total == mobile_total and not detector.sound.playing, "Tactil no detecta a traves de peatones")
	blocker.render_pos = Vector2(0,1)
	detector._process(0.06)
	detector._process(0.64)
	check(detector.total == mobile_total and not detector.sound.playing, "Tactil: sin puntuar antes de 0.65 s")
	# Add a slightly larger tick so binary rounding cannot put us under 0.65.
	detector._process(0.011)
	check(detector.total == mobile_total + 700 and detector.sound.playing, "Tactil: puntua a los 0.65 s")
	await settle_audio(detector.sound)
	detector._process(0.70)
	check(detector.total == mobile_total + 700 and finished[0] == mobile_sounds + 1, "Tactil: una deteccion por peaton")
	print("TOUCH: wider aim, 0.65 s, occlusion and dedup OK")
	print("Detección: ", "OK" if failures == 0 else "%d fallos" % failures)
	quit(0 if failures == 0 else 1)

func settle_audio(sound: AudioStreamPlayer) -> void:
	# Dummy audio buffering and GPU/CI scheduling can outlast the clip duration.
	var deadline := Time.get_ticks_msec() + 1800
	while sound.playing and Time.get_ticks_msec() < deadline:
		await process_frame
	check(not sound.playing, "Audio did not finish before the deadline")
	await process_frame

func check_combinations(detector, sample: Dictionary) -> void:
	var sums := [100,150,250,300,250,300,400,450,175,225,325,375,325,375,700,750]
	var sounds := [0,0,1,1,1,1,2,2,0,0,1,1,1,1,3,3]
	var accumulated: int = detector.total
	check(detector.sound.max_polyphony == 1, "Alerta monofónica")
	for cue in detector.cues:
		var data: PackedByteArray = cue.data
		var peak := 0
		var energy := 0.0
		for i in range(0,data.size(),2):
			var amplitude := absi(data.decode_s16(i))
			peak = maxi(peak, amplitude)
			energy += amplitude * amplitude
		var rms := sqrt(energy * 2.0 / data.size())
		check(peak < 31000 and rms > 4000 and rms < 7000, "Nivel de audio")
		print("Audio %.3f s, pico %d, RMS %.0f" % [cue.get_length(),peak,rms])
	check(detector.cues[0].data == detector._alert_sound().data, "Sonido habitual")
	check(detector.cues[0].data != detector.cues[1].data and detector.cues[1].data != detector.cues[2].data
		and detector.cues[0].data != detector.cues[2].data, "Tres sonidos clasicos distintos")
	check(detector.cues[3].get_length() > detector.cues[2].get_length(), "Fanfare has its own cue")
	for i in 3:
		check(detector.cues[3].data != detector.cues[i].data, "Exclusive triple cue")
	for mask in 16:
		var combo := sample.duplicate()
		combo.serial = 20000 + mask
		combo.abdomen_plano = bool(mask & 1)
		combo.abdominales = bool(mask & 2)
		combo.piercing = "aro_plata" if mask & 4 else ""
		combo.tatuaje = "luna" if mask & 8 else ""
		accumulated += sums[mask]
		detector._confirm(combo)
		detector._confirm(combo.duplicate())
		check(detector.total == accumulated and detector.alert_points == sums[mask], "Combinación %d" % mask)
		check(detector.alert_cue == sounds[mask] and detector.sound.stream == detector.cues[sounds[mask]]
			and detector.sound.playing, "Alerta %d" % mask)
	print("16 combinaciones de puntos y sonidos comprobadas")
