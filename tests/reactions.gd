extends SceneTree
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		push_error(detail)

func _plan_checks() -> void:
	var R = load("res://hit_reactions.gd")
	for zone in 5:
		var seen := {}
		for serial in 100:
			for seq in [1, 2, 3]:
				seen[R.variant_for(zone, serial, seq)] = true
		check(seen.size() == 5, "Cinco variantes zona %d" % zone)
		var dirs := {}
		for serial in 40:
			var plan: Dictionary = R.plan(zone, 1, serial, 1, 0.7, Vector3(0, 0, 1), Vector2(0, 1.2), 0.0, 100, 6.0)
			var fall_dir: Vector3 = plan.fall_dir
			check(is_zero_approx(fall_dir.y) and is_equal_approx(fall_dir.length(), 1.0), "Direccion de caida horizontal zona %d" % zone)
			check(int(plan.zone) == zone and int(plan.code) >= 0, "Plan coherente zona %d" % zone)
			check(bool(plan.lethal) == (zone <= 1 or zone == 4), "Letalidad inicial zona %d" % zone)
			dirs[(fall_dir*20.0).round()] = true
		check(dirs.size() > 3, "Caidas variadas zona %d" % zone)
	# Wounds accumulate until a limb hit kills.
	var legs: Dictionary = R.plan(2, -1, 7, 3, 0.0, Vector3(0, 0, 1), Vector2.ZERO, 0.0, 30, 6.0)
	check(bool(legs.lethal) and int(legs.hp_after) == 0, "Piernas: la tercera herida mata")
	# Movement and turning bend the fall.
	var found := false
	for serial in 60:
		if R.variant_for(2, serial, 1) != 1:
			continue
		var still: Dictionary = R.plan(2, 1, serial, 1, 0.0, Vector3(0, 0, -1), Vector2.ZERO, 0.0, 100)
		var moving: Dictionary = R.plan(2, 1, serial, 1, 0.0, Vector3(0, 0, -1), Vector2(0, 1.4), 0.0, 100)
		check(Vector3(moving.fall_dir).dot(Vector3(0, 0, 1)) > Vector3(still.fall_dir).dot(Vector3(0, 0, 1)), "Tropezon sigue la velocidad")
		found = true
		break
	check(found, "Variante de tropezon presente")
	var calm: Dictionary = R.plan(1, 0, 3, 1, 0.0, Vector3(0, 0, 1), Vector2.ZERO, 0.0, 100)
	var turning: Dictionary = R.plan(1, 0, 3, 1, 0.0, Vector3(0, 0, 1), Vector2.ZERO, 2.0, 100)
	check(not Vector3(calm.fall_dir).is_equal_approx(Vector3(turning.fall_dir)), "El giro del NPC curva la caida")

func _place(crowd, npc: Dictionary) -> void:
	npc.render_pos = Vector2.ZERO
	npc.floor_y = 0.0
	npc.yaw = 0.0
	npc.erase("hp")
	npc.erase("shot_seq")
	npc.erase("limp_legs")
	npc.erase("wounded_leg_side")
	npc.erase("reaction")
	npc.erase("reaction_t")
	npc.erase("reaction_phase")
	npc.erase("rest_pose")
	npc.erase("fall_sim")
	npc.erase("fall_plan")
	crowd.defeated.erase(npc.serial)
	crowd.active_falls.erase(npc.serial)
	crowd.nearby.clear()
	crowd.down_nearby.clear()
	crowd.nearby.append(npc)

func _aim(player, point: Vector3) -> void:
	player.position = Vector3(0, 0, -6)
	player.rotation.y = PI
	await physics_frame
	var aim: Vector3 = point - player.camera.global_position
	player.rotation.y = atan2(-aim.x, -aim.z)
	player.head.rotation.x = atan2(aim.y, Vector2(aim.x, aim.z).length())
	await physics_frame

func _find_seq(R, zone: int, serial: int, variant: int) -> int:
	for seq in range(1, 400):
		if R.variant_for(zone, serial, seq) == variant:
			return seq
	return -1

func _box_min_y(crowd, basis: Basis) -> float:
	var box: AABB = crowd.BODY_BOX
	var m := 1e9
	for cx in [box.position.x, box.end.x]:
		for cy in [box.position.y, box.end.y]:
			for cz in [box.position.z, box.end.z]:
				m = minf(m, (basis * Vector3(cx, cy, cz)).y)
	return m

# Mass audit: hitbox classification over many posed walkers, 200 simulated
# falls (every zone/variant against varied shot angles, speeds and turns),
# simultaneous falls, an obstacle collision and consecutive-hit stability.
func _audit(crowd, sight, R) -> void:
	var zone_names := ["cabeza", "torso", "piernas", "brazos", "pies"]
	var ok_count := [0, 0, 0, 0, 0]
	var tot_count := [0, 0, 0, 0, 0]
	var side_ok := 0
	var side_tot := 0
	var breakdown := {}
	for idx in range(24):
		var npc: Dictionary = crowd.walkers[60 + idx]
		for yaw in [0.0, 0.9, 2.4]:
			npc.render_pos = Vector2.ZERO
			npc.floor_y = 0.0
			npc.yaw = yaw
			var xf: Transform3D = sight._transform(npc)
			var parts := [
				[0, 0, xf * sight._pose(npc, 2, Vector3(0, 1.58, 0.05))],
				[1, 0, xf * sight._pose(npc, 1, Vector3(0, 1.15, 0.02))],
				[1, 0, xf * sight._pose(npc, 1, Vector3(0.13, 1.22, 0.03))],
				[3, 1, xf * sight._pose(npc, 6, Vector3(0.25, 1.16, 0.03))],
				[3, -1, xf * sight._pose(npc, 12, Vector3(-0.25, 1.16, 0.03))],
				[3, 1, xf * sight._pose(npc, 6, Vector3(0.20, 1.38, 0.03))],
				[2, 1, xf * sight._pose(npc, 3, Vector3(0.11, 0.48, 0.03))],
				[2, -1, xf * sight._pose(npc, 10, Vector3(-0.11, 0.25, 0.02))],
				[4, 1, xf * sight._pose(npc, 5, Vector3(0.11, 0.05, 0.18))],
				[4, -1, xf * sight._pose(npc, 11, Vector3(-0.11, 0.05, 0.18))],
			]
			for pi in parts.size():
				var part: Array = parts[pi]
				for ang in [0.0, PI * 0.5, PI, PI * 1.5]:
					for dist in [2.5, 9.0]:
						var off: Vector3 = Basis(Vector3.UP, yaw + ang) * Vector3(0, 0, dist)
						var cam_pos: Vector3 = part[2] + off + Vector3(0, 0.25, 0)
						var dir: Vector3 = (Vector3(part[2]) - cam_pos).normalized()
						# Skip legitimately occluded aims: another capsule is
						# genuinely entered before the pointed part is reached
						# (far arm behind torso, torso flank behind swung arm).
						var aim_t: float = (Vector3(part[2]) - cam_pos).dot(dir)
						var occluded := false
						for box in sight._standing_hitboxes(npc):
							if int(box[3]) == int(part[0]) and int(box[4]) == int(part[1]):
								continue
							if sight._ray_entry(cam_pos, dir, box[0], box[1], float(box[2]), aim_t + 1.0) < aim_t - 0.05:
								occluded = true
								break
						if occluded:
							continue
						var hit: Dictionary = sight.classify_hit(npc, cam_pos, dir)
						tot_count[int(part[0])] += 1
						var bkey := "%d/%d/%.0f" % [int(part[0]), pi, rad_to_deg(ang)]
						if not breakdown.has(bkey):
							breakdown[bkey] = [0, 0, {}]
						breakdown[bkey][1] += 1
						breakdown[bkey][2][int(hit.zone)] = int(breakdown[bkey][2].get(int(hit.zone), 0)) + 1
						if int(hit.zone) == int(part[0]):
							breakdown[bkey][0] += 1
							ok_count[int(part[0])] += 1
							if int(part[1]) != 0:
								side_tot += 1
								if int(hit.side) == int(part[1]):
									side_ok += 1
	for zone in 5:
		print("AUDIT clasif ", zone_names[zone], " ", ok_count[zone], "/", tot_count[zone])
		check(tot_count[zone] > 0 and float(ok_count[zone]) / float(tot_count[zone]) >= 0.9, "Clasificacion %s >=90%%" % zone_names[zone])
	for bkey in breakdown:
		var b: Array = breakdown[bkey]
		if int(b[0]) < int(b[1]):
			print("AUDIT detalle ", bkey, " ok=", b[0], "/", b[1], " zonas=", b[2])
	print("AUDIT lados ", side_ok, "/", side_tot)
	check(side_tot == 0 or float(side_ok) / float(side_tot) >= 0.9, "Lado correcto >=90%")
	# 200 simulated falls.
	var velocities := [Vector2.ZERO, Vector2(0.9, 0), Vector2(0, 1.3), Vector2(-1.2, 0.8), Vector2(0, 2.4)]
	var rates := [0.0, 1.2, -1.5, 0.4, 0.0]
	var max_ticks := 0
	var max_slide := 0.0
	var settled_count := 0
	var pen_fail := false
	for i in 200:
		var zone := i % 5
		var variant := (i / 5) % 5
		var npc: Dictionary = crowd.walkers[120 + i]
		_place(crowd, npc)
		npc.yaw = float(i) * 0.7
		npc.route_velocity = velocities[i % velocities.size()]
		npc.yaw_rate = rates[i % rates.size()]
		npc.hp = 1
		var seq := _find_seq(R, zone, int(npc.serial), variant)
		check(seq > 0, "Secuencia para variante %d" % variant)
		npc.shot_seq = seq - 1
		var shot_dir := Vector3(cos(float(i) * 0.785), 0, sin(float(i) * 0.785))
		var result: Dictionary = crowd.receive_hit(npc, zone, (i % 3) - 1, shot_dir, Vector3(0, 1.1, 0))
		check(bool(result.defeated_now) and int(npc.fall_plan.variant) == variant and int(npc.fall_plan.zone) == zone, "Sim %d zona/variante" % i)
		var start_xz: Vector2 = Vector2(npc.fall_sim.origin.x, npc.fall_sim.origin.z)
		var ticks := 0
		var settled := false
		while ticks < 200 and not settled:
			settled = crowd._step_fall(npc, 1.0 / 60.0)
			var pose: Transform3D = crowd.fall_pose_current(npc)
			var floor_y: float = crowd.surface_height(Vector2(pose.origin.x, pose.origin.z))
			if pose.origin.y + _box_min_y(crowd, pose.basis) < floor_y - 0.04:
				pen_fail = true
			ticks += 1
		if settled:
			crowd.active_falls.erase(npc.serial)
			settled_count += 1
			max_ticks = maxi(max_ticks, ticks)
			var rest: Transform3D = npc.rest_pose
			var slide: float = Vector2(rest.origin.x, rest.origin.z).distance_to(start_xz)
			max_slide = maxf(max_slide, slide)
			check(rest.basis.y.normalized().angle_to(Vector3(npc.fall_axis)) < 0.03, "Sim %d postura final" % i)
			check(rest.origin.is_finite() and slide <= 3.2, "Sim %d deslizamiento" % i)
			check(rest.origin.y - float(npc.floor_y) <= 0.40, "Sim %d flotacion" % i)
		else:
			check(false, "Sim %d sin estabilizar" % i)
	print("AUDIT caidas consolidadas ", settled_count, "/200 max_ticks=", max_ticks, " max_slide=", max_slide)
	check(settled_count == 200 and max_ticks <= 115, "200 caidas estabilizan a tiempo")
	check(not pen_fail, "Sin penetracion del suelo en 200 caidas")
	# Obstacle: fall toward the nearest registered scenery face.
	var rect := Rect2()
	var found_rect := false
	for candidate_rect: Rect2 in crowd.navigation.obstacles:
		if candidate_rect.size.x < 25.0 and candidate_rect.size.y < 25.0 and candidate_rect.size.x > 1.0:
			rect = candidate_rect
			found_rect = true
			break
	check(found_rect, "Obstaculo para la prueba")
	if found_rect:
		var npc: Dictionary = crowd.walkers[400]
		_place(crowd, npc)
		var center_y := rect.get_center().y
		npc.render_pos = Vector2(rect.position.x - 0.62, center_y)
		npc.floor_y = crowd.surface_height(npc.render_pos)
		npc.yaw = -PI * 0.5
		npc.route_velocity = Vector2.ZERO
		npc.yaw_rate = 0.0
		npc.hp = 100
		var seq := -1
		for v in 5:
			var s := _find_seq(R, 1, int(npc.serial), v)
			var trial: Dictionary = R.plan(1, 0, int(npc.serial), s, npc.yaw, Vector3(1, 0, 0), Vector2.ZERO, 0.0, 100)
			if Vector3(trial.fall_dir).dot(Vector3(1, 0, 0)) > 0.85:
				seq = s
				break
		check(seq > 0, "Variante hacia la pared")
		npc.shot_seq = seq - 1
		crowd.receive_hit(npc, 1, 0, Vector3(1, 0, 0), Vector3(npc.render_pos.x, npc.floor_y + 1.1, npc.render_pos.y))
		var ticks := 0
		var settled := false
		while ticks < 200 and not settled:
			settled = crowd._step_fall(npc, 1.0 / 60.0)
			ticks += 1
		check(settled, "Caida contra obstaculo se estabiliza")
		var rest: Transform3D = npc.rest_pose
		var head_world: Vector3 = rest * Vector3(0, 1.72, 0.05)
		check(not rect.grow(0.02).has_point(Vector2(head_world.x, head_world.z)), "La cabeza no penetra el obstaculo")
		var before: Transform3D = npc.rest_pose
		var again: Dictionary = crowd.receive_hit(npc, 0, 0, Vector3(1, 0, 0), Vector3.ONE)
		check(bool(again.already_down) and npc.rest_pose == before, "Impactos tras la caida no reinician la pose")
	# Non-lethal reactions expire through the real physics loop.
	for k in 6:
		var npc: Dictionary = crowd.walkers[430 + k]
		_place(crowd, npc)
		npc.route_velocity = Vector2(0, 1.1)
		crowd.receive_hit(npc, 2 if k % 2 == 0 else 3, 1, Vector3(0, 0, 1), Vector3(0, 0.6, 0))
		check(npc.has("reaction") and not crowd.defeated.has(npc.serial), "Reaccion no letal %d" % k)
		npc.reaction_t = float(npc.reaction.duration)
	crowd._physics_process(0.016)
	for k in 6:
		var npc: Dictionary = crowd.walkers[430 + k]
		check(not npc.has("reaction") and float(npc.gait.g) >= 0.0, "La reaccion %d expira y el paso se reanuda" % k)
	# Thirty simultaneous falls through the real loop.
	var crowd_npcs: Array = []
	for k in 30:
		var npc: Dictionary = crowd.walkers[460 + k]
		_place(crowd, npc)
		npc.render_pos = Vector2((k % 6 - 2.5) * 1.4, (k / 6 - 2) * 1.4)
		npc.floor_y = crowd.surface_height(npc.render_pos)
		npc.yaw = float(k) * 0.9
		npc.route_velocity = Vector2(0, 1.0)
		npc.hp = 10 # every zone lethal, including limbs
		crowd_npcs.append(npc)
	for npc in crowd_npcs:
		crowd.receive_hit(npc, k_zone(crowd_npcs.find(npc)), 0, Vector3(0, 0, 1), Vector3(npc.render_pos.x, npc.floor_y + 1.1, npc.render_pos.y))
	crowd.set_physics_process(true)
	await create_timer(1.8).timeout
	crowd.set_physics_process(false)
	for npc in crowd_npcs:
		check(npc.has("rest_pose") and float(crowd.defeated[npc.serial]) == 1.0 and not crowd.active_falls.has(npc.serial), "Caida simultanea estabilizada y simulacion apagada")
	
func k_zone(i: int) -> int:
	return i % 5

func run() -> void:
	_plan_checks()
	change_scene_to_file("res://main_menu.tscn")
	await scene_changed
	await process_frame
	var menu := current_scene
	menu.get_node("DLC3").pressed.emit()
	await scene_changed
	await process_frame
	await physics_frame
	var city := current_scene.get_node("Distrito")
	var action := city.get_node("Accion")
	var crowd := city.get_node("Peatones")
	var player := city.get_node("Explorador")
	current_scene.get_node("Musica").stop()
	action.set_physics_process(false)
	player.set_physics_process(false)
	crowd.set_physics_process(false)
	crowd.set_process(false)
	player.locked = true
	action._control_changed(true)
	var sight = action.sight
	# Torso: lethal, staged parametric fall.
	var torso_npc: Dictionary = crowd.walkers[1]
	_place(crowd, torso_npc)
	await _aim(player, sight.body_center(torso_npc))
	var total_before: int = action.total
	action.shoot()
	check(bool(torso_npc.fall_plan.lethal) and int(torso_npc.fall_plan.zone) == 1, "Torso letal")
	check(crowd.defeated.has(torso_npc.serial) and action.total == total_before + 1, "Torso suma uno")
	var p0: Transform3D = crowd._fall_pose(torso_npc, 0.0)
	var p1: Transform3D = crowd._fall_pose(torso_npc, 0.55)
	var p2: Transform3D = crowd._fall_pose(torso_npc, 1.0)
	check(p0.basis.y.y > p1.basis.y.y and p1.basis.y.y > 0.0 and is_zero_approx(p2.basis.y.y), "Caida del torso por etapas")
	check(p2.basis.y.normalized().is_equal_approx(Vector3(torso_npc.fall_axis)) and p2.origin.y > torso_npc.floor_y, "Aterrizaje del torso")
	# Head: immediate lethal zone.
	var head_npc: Dictionary = crowd.walkers[2]
	_place(crowd, head_npc)
	await _aim(player, sight.head_position(head_npc))
	action.shoot()
	check(int(head_npc.get("fall_plan", {}).get("zone", -1)) == 0 and crowd.defeated.has(head_npc.serial), "Cabeza letal por zona")
	# Legs: survives twice with a reaction, the third wound brings it down.
	var leg_npc: Dictionary = crowd.walkers[3]
	_place(crowd, leg_npc)
	var leg_point: Vector3 = sight._transform(leg_npc) * sight._pose(leg_npc, 3, Vector3(0.11, 0.45, 0.03))
	await _aim(player, leg_point)
	var leg_total: int = action.total
	action.shoot()
	check(int(leg_npc.get("hit_plan", {}).get("zone", -1)) == 2, "Zona de piernas detectada")
	check(not crowd.defeated.has(leg_npc.serial) and leg_npc.has("reaction") and int(leg_npc.hp) == 58 and action.total == leg_total, "Primera herida de pierna: sobrevive y reacciona")
	check(absi(int(leg_npc.get("wounded_leg_side", 0))) == 1, "La pierna herida queda registrada por lado")
	action.shoot()
	check(crowd.defeated.has(leg_npc.serial) and int(leg_npc.fall_plan.zone) == 2 and action.total == leg_total + 1, "Segunda herida en la misma pierna: pierde el apoyo y cae")
	# Arm: survives with a flinch.
	var arm_npc: Dictionary = crowd.walkers[4]
	_place(crowd, arm_npc)
	var arm_point: Vector3 = sight._transform(arm_npc) * sight._pose(arm_npc, 6, Vector3(0.25, 1.16, 0.025))
	await _aim(player, arm_point)
	var arm_total: int = action.total
	action.shoot()
	check(int(arm_npc.get("hit_plan", {}).get("zone", -1)) == 3, "Zona de brazo detectada")
	check(not crowd.defeated.has(arm_npc.serial) and arm_npc.has("reaction") and action.total == arm_total, "Brazo: sobrevive sin sumar")
	# Foot: support is lost at once — collapse, never a mere limp.
	var foot_npc: Dictionary = crowd.walkers[5]
	_place(crowd, foot_npc)
	var foot_point: Vector3 = sight._transform(foot_npc) * sight._pose(foot_npc, 5, Vector3(0.11, 0.05, 0.18))
	await _aim(player, foot_point)
	var foot_total: int = action.total
	action.shoot()
	check(int(foot_npc.get("fall_plan", {}).get("zone", -1)) == 4, "Zona de pie detectada")
	check(crowd.defeated.has(foot_npc.serial) and action.total == foot_total + 1, "Pie: colapsa en el acto")
	# Live simulation settles and freezes; the arm reaction expires.
	crowd.set_physics_process(true)
	crowd.set_process(true)
	await create_timer(1.9).timeout
	crowd.set_physics_process(false)
	crowd.set_process(false)
	check(float(crowd.defeated[torso_npc.serial]) == 1.0 and torso_npc.has("rest_pose"), "El torso se estabiliza")
	check(not crowd.active_falls.has(torso_npc.serial), "La simulacion se detiene al estabilizar")
	check(torso_npc.rest_pose.basis.y.normalized().is_equal_approx(Vector3(torso_npc.fall_axis)), "Pose final alineada con la caida")
	check(not arm_npc.has("reaction"), "La reaccion del brazo termina y sigue caminando")
	check(float(torso_npc.rest_pose.origin.y) >= float(torso_npc.floor_y), "Sin hundirse en el suelo")
	await _audit(crowd, sight, load("res://hit_reactions.gd"))
	city.get_node("Pausa")._return_to_menu()
	await scene_changed
	await process_frame
	print("REACCIONES: ", "OK" if failures == 0 else "%d fallos" % failures)
	quit(0 if failures == 0 else 1)
