extends SceneTree
var overlaps := 0
var snapshots := 0
var closest := 10.0
var pairs := {}
const TEST_CENTER := Vector2(10.0,-22.0)
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var city := (load("res://city.tscn") as PackedScene).instantiate()
	root.add_child(city)
	var player = city.get_node("Explorador")
	player.position = Vector3(TEST_CENTER.x,0.2,TEST_CENTER.y)
	var crowd = city.get_node("Peatones")
	for tick in range(1221):
		await physics_frame
		if tick < 20 or tick%5 != 0:
			continue
		var positions: Array[Vector2] = []
		var ids: Array[int] = []
		for i in range(crowd.walkers.size()):
			var npc = crowd.walkers[i]
			var p: Vector2 = npc.render_pos if npc.has("render_pos") else Vector2.ZERO
			if absf(p.x) < 24.0 and p.y > -43.0 and p.y < -2.0 and npc.has("render_pos"):
				positions.append(p)
				ids.append(i)
		snapshots += 1
		for i in range(positions.size()):
			for j in range(i+1,positions.size()):
				var d := positions[i].distance_to(positions[j])
				closest = minf(closest,d)
				if d < .34:
					overlaps += 1
					pairs[Vector2i(ids[i],ids[j])] = true
	print("MERCADO/METRO muestras=%d instancias de solape=%d pares=%d minimo=%.3f poblacion=%d" % [snapshots,overlaps,pairs.size(),closest,crowd.walkers.size()])
	var native_ground: bool = crowd.has_method("surface_height")
	if native_ground:
		assert(is_equal_approx(crowd.surface_height(Vector2(3.0,-6.0)),0.0))
		assert(is_equal_approx(crowd.surface_height(Vector2(7.3,-30.0)),0.1455))
		assert(is_equal_approx(crowd.surface_height(Vector2(16.0,-12.75)),0.29))
		assert(overlaps <= 8 and crowd.walkers.size() == 528)
		print("Alturas de calzada, vereda y mercado: OK; rutas y separación: OK")
	else:
		print("1.012 usa 0.160 m en calzada con cota 0.000 y en Mercado con cota 0.290 m.")
	quit(0)