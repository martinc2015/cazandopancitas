extends RefCounted
## Shared, closed walking lanes. Bake the static detours once, before spawning.
const CELL := 6.0
const BODY_RADIUS := 0.70 # Baked stride reaches ~0.644 m at 1.09 scale, plus posture and margin.
const SIDESTEP := 0.43
const LANE := 0.46
const APPROACH := 4.6
const STEP := 0.20
const TURN_STEPS := 12
var obstacles: Array[Rect2] = []
var grid := {}
var paths := {}
var starts := {}

static func bucket(p: Vector2) -> Vector2i:
	return Vector2i((p / CELL).floor())

func register(pos: Vector3, size: Vector3, spin := 0.0) -> void:
	# Road markings, pavement and elevated structures leave the path clear.
	if pos.y + size.y * 0.5 <= 0.30 or pos.y - size.y * 0.5 > 2.40:
		return
	var half := Vector2(size.x, size.z) * 0.5
	if spin != 0.0:
		half = half * absf(cos(spin)) + Vector2(half.y,half.x) * absf(sin(spin))
	var rect := Rect2(Vector2(pos.x,pos.z) - half, half * 2.0)
	var first := bucket(rect.position)
	var last := bucket(rect.end)
	for x in range(first.x,last.x+1):
		for y in range(first.y,last.y+1):
			var key := Vector2i(x,y)
			if not grid.has(key):
				grid[key] = []
			grid[key].append(obstacles.size())
	obstacles.append(rect)

func query(area: Rect2) -> Dictionary:
	var found := {}
	var first := bucket(area.position)
	var last := bucket(area.end)
	for x in range(first.x,last.x+1):
		for y in range(first.y,last.y+1):
			var key := Vector2i(x,y)
			if grid.has(key):
				for id in grid[key]:
					if not found.has(id) and area.intersects(obstacles[id],true):
						found[id] = obstacles[id]
	return found

static func point(along_z: bool, at: float, lateral: float) -> Vector2:
	return Vector2(lateral, at) if along_z else Vector2(at, lateral)

func path_for(route: Dictionary) -> Curve2D:
	var key := Vector4(route.lane_base, float(route.along_z), route.lo, route.hi)
	if not paths.has(key):
		paths[key] = _bake(route.along_z, route.lane_base, route.lo, route.hi)
	return paths[key]

func _bake(along_z: bool, base: float, lo: float, hi: float) -> Curve2D:
	var count := ceili((hi - lo) / STEP)
	var step := (hi - lo) / count
	var centers := PackedFloat32Array()
	centers.resize(count+1)
	centers.fill(base)
	var clearance := BODY_RADIUS + SIDESTEP + LANE
	var strip := Rect2(point(along_z,lo,base), point(along_z,hi-lo,0)).grow(clearance)
	# All sidewalks have an open street side. Route both lanes around the
	# same side of each obstruction, reserving room for passing pedestrians.
	var street := signf(roundf(base / 48.0) * 48.0 - base)
	for rect: Rect2 in query(strip).values():
		var low := rect.position.y if along_z else rect.position.x
		var high := rect.end.y if along_z else rect.end.x
		var edge := rect.end.x if along_z else rect.end.y
		if street < 0:
			edge = rect.position.x if along_z else rect.position.y
		var shift := (edge - base) * street + clearance
		if shift <= 0:
			continue
		var reach := APPROACH + clearance + STEP
		var start := maxi(0, floori((low - reach - lo) / step))
		var end := mini(count, ceili((high + reach - lo) / step))
		for i in range(start,end+1):
			var at := lo + i * step
			var gap := maxf(low - at, at - high)
			var weight := 1.0 - smoothstep(clearance + STEP, reach, gap)
			var bend := maxf((centers[i] - base) * street, shift * weight)
			centers[i] = base + street * bend
	# Blend joins between adjacent detours, keeping the reserved clearance.
	var curve := Curve2D.new()
	curve.bake_interval = 0.32
	for direction in [1,-1]:
		for k in count + 1:
			var i: int = k if direction == 1 else count-k
			var mid := (centers[maxi(0,i-1)] + 2.0*centers[i] + centers[mini(count,i+1)]) * 0.25
			curve.add_point(point(along_z,lo+i*step,mid+direction*LANE))
		var end_at := hi if direction == 1 else lo
		var center := centers[count] if direction == 1 else centers[0]
		for k in range(1,TURN_STEPS):
			var angle := PI*k/TURN_STEPS
			curve.add_point(point(along_z,end_at+direction*LANE*sin(angle),center+direction*LANE*cos(angle)))
	curve.add_point(curve.get_point_position(0))
	return curve

func spawn(route: Dictionary, player: Vector2) -> void:
	var curve := path_for(route)
	var length := curve.get_baked_length()
	var fraction := inverse_lerp(route.lo,route.hi,route.at) * 0.5
	var distance := length * (fraction if route.sign > 0 else 1.0-fraction)
	var best := -1.0
	# Resolve crossing conflicts before the first visible frame, never by
	# jumping to a different point during play.
	for attempt in 33:
		var offset := ceilf(attempt * 0.5) * (0.25 if attempt%2 else -0.25)
		var candidate := fposmod(distance + offset,length)
		var pos := curve.sample_baked(candidate)
		var cell := Vector2i(pos.floor())
		var gap := pos.distance_squared_to(player)
		for x in range(cell.x-1,cell.x+2):
			for y in range(cell.y-1,cell.y+2):
				var key := Vector2i(x,y)
				if starts.has(key):
					for other in starts[key]:
						gap = minf(gap,pos.distance_squared_to(other))
		if gap > best:
			best = gap
			route.travel = candidate
			route.route_pos = pos
		if best >= 0.80 * 0.80:
			break
	var key := Vector2i(route.route_pos.floor())
	if not starts.has(key):
		starts[key] = []
	starts[key].append(route.route_pos)
	route.curve = curve
	route.length = length
