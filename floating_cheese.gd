extends Node3D
## The DLC2 targets share the existing obstacle-safe curves and one low-poly
## mesh. Only nearby visible instances are drawn; no collision bodies.
const Crowd := preload("res://crowd.gd")
const COUNT := 72
const FIRST_ID := 10000
const SIZE_SCALE := 0.25
const CENTRAL_COUNT := 16
const SPAWN_CLEARANCE := 20.0
# Float at roughly the pedestrian navel (about 1.07 m above the pavement).
const HOVER_MIN := 1.02
const HOVER_MAX := 1.15
const BOB_AMPLITUDE := 0.08
const RADIUS := 0.57 * SIZE_SCALE
const DRAW_RANGE := 45.0
const SIGHT_RANGE := 19.0
var targets: Array[Dictionary] = []
var nearby: Array[Dictionary] = []
var player: Node3D
var meshes: Array[MeshInstance3D] = []
var visible_count := 0
var clock := 0.0

func setup(the_player: Node3D, people: Crowd) -> void:
	player = the_player
	var rng := RandomNumberGenerator.new()
	if DisplayServer.get_name() == "headless":
		rng.seed = 1034
	else:
		rng.randomize()
	# Select from the validated city routes (central, side streets, perimeter).
	# Reuse their baked curves, but offset starting distances and pace.
	var start := Vector2(player.global_position.x,player.global_position.z)
	for i in COUNT:
		# Fewer targets in the central circuit; more on the side streets.
		var serial := (i*17 + rng.randi_range(0,7)) % 144 if i < CENTRAL_COUNT else 144 + ((i*23 + rng.randi_range(0,13)) % 312)
		var source: Dictionary = people.walkers[serial]
		var curve: Curve2D = source.curve
		var length: float = source.length
		var phase := rng.randf_range(0,TAU)
		var travel := fposmod(float(source.travel)+rng.randf_range(1.5,5.0),length)
		# No guaranteed starter targets in immediate view or scoring range.
		# Shift only at setup, then walk naturally along the same safe curve.
		for attempt in ceili(length / 2.0):
			if curve.sample_baked(travel).distance_squared_to(start) >= SPAWN_CLEARANCE*SPAWN_CLEARANCE:
				break
			travel = fposmod(travel+2.0,length)
		var item := {"serial":FIRST_ID+i,"quesito":true,"curve":curve,"length":length,
			"travel":travel,
			"speed":rng.randf_range(0.84,1.24),"phase":phase,
			"hover":rng.randf_range(HOVER_MIN,HOVER_MAX),"position":Vector3.ZERO}
		targets.append(item)
	var shared := _cheese_mesh()
	for item in targets:
		var node := MeshInstance3D.new()
		node.name = "Quesito_%d" % int(item.serial)
		node.mesh = shared
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visible = false
		add_child(node)
		meshes.append(node)
	_physics_process(0.0)

func _physics_process(delta: float) -> void:
	if meshes.is_empty() or not is_instance_valid(player):
		return
	clock += delta
	nearby.clear()
	visible_count = 0
	var camera := player.get_viewport().get_camera_3d()
	for i in targets.size():
		var item: Dictionary = targets[i]
		var mesh := meshes[i]
		var curve: Curve2D = item.curve
		item.travel = fposmod(float(item.travel)+delta*float(item.speed),float(item.length))
		var ground := curve.sample_baked(item.travel)
		var center := Vector3(ground.x,Crowd.surface_height(ground)+float(item.hover)+BOB_AMPLITUDE*sin(clock*2.3+float(item.phase)),ground.y)
		item.position = center
		var distance := center.distance_squared_to(player.global_position)
		if distance <= (SIGHT_RANGE+1.0)*(SIGHT_RANGE+1.0):
			nearby.append(item)
		var show_target := distance <= DRAW_RANGE*DRAW_RANGE and (not camera or not camera.is_position_behind(center))
		mesh.visible = show_target
		if show_target:
			mesh.transform = Transform3D(render_basis(float(item.phase)),center)
			visible_count += 1


func render_basis(phase: float) -> Basis:
	var rotation := Basis(Vector3.UP,clock*0.72+phase) * Basis(Vector3.RIGHT,0.40) * Basis(Vector3.FORWARD,0.08*sin(clock*1.7+phase))
	return rotation.scaled(Vector3.ONE * SIZE_SCALE)

# A rounded-back wedge of cheese with two golden cut faces and small
# inset-looking holes made of shaded concentric disks. All geometry is shared.
func _cheese_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := Color("#ffe15e")
	var cut := Color("#ffbb25")
	var rind := Color("#e38b0e")
	var base := Color("#eeb131")
	var rim := PackedVector3Array([Vector3(0,0,-0.47)])
	for i in 7:
		var angle := lerpf(-0.70,0.70,float(i)/6.0)
		rim.append(Vector3(sin(angle)*0.86,0,cos(angle)*0.86-0.47))
	for i in range(1,rim.size()-1):
		_tri(st,rim[0]+Vector3.UP*0.25,rim[i]+Vector3.UP*0.25,rim[i+1]+Vector3.UP*0.25,Vector3.UP,top)
		_tri(st,rim[0]-Vector3.UP*0.25,rim[i+1]-Vector3.UP*0.25,rim[i]-Vector3.UP*0.25,Vector3.DOWN,base)
	for i in rim.size():
		var a := rim[i]
		var b := rim[(i+1)%rim.size()]
		var normal := (b-a).cross(Vector3.UP).normalized()
		var color := cut if i == 0 or i == rim.size()-1 else rind
		_quad(st,a-Vector3.UP*0.25,b-Vector3.UP*0.25,b+Vector3.UP*0.25,a+Vector3.UP*0.25,normal,color)
	# Shaded circles on the top, plus cut side holes. Very low triangle count.
	_disk(st,Vector3(0,0.252,0.07),Vector3.RIGHT,Vector3.FORWARD,0.105)
	_disk(st,Vector3(-0.21,0.252,0.24),Vector3.RIGHT,Vector3.FORWARD,0.085)
	_disk(st,Vector3(0.24,0.252,0.25),Vector3.RIGHT,Vector3.FORWARD,0.071)
	for edge in [0,rim.size()-1]:
		var a := rim[edge]
		var b := rim[(edge+1)%rim.size()]
		var tangent := (b-a).normalized()
		var normal := tangent.cross(Vector3.UP)
		_disk(st,a.lerp(b,0.48)+normal*0.003+Vector3.UP*0.04,tangent,Vector3.UP,0.093)
		_disk(st,a.lerp(b,0.80)+normal*0.003-Vector3.UP*0.09,tangent,Vector3.UP,0.063)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.roughness = 0.74
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(mat)
	return st.commit()

func _tri(st: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,n: Vector3,color: Color) -> void:
	for p in [a,b,c]:
		st.set_color(color)
		st.set_normal(n)
		st.add_vertex(p)

func _quad(st: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,d: Vector3,n: Vector3,color: Color) -> void:
	_tri(st,a,b,c,n,color)
	_tri(st,a,c,d,n,color)

func _disk(st: SurfaceTool,center: Vector3,u: Vector3,v: Vector3,radius: float) -> void:
	var normal := u.cross(v).normalized()
	for i in 12:
		var a := TAU*float(i)/12.0
		var b := TAU*float(i+1)/12.0
		var x := u*cos(a)+v*sin(a)
		var y := u*cos(b)+v*sin(b)
		_quad(st,center+x*radius*0.72,center+x*radius,center+y*radius,center+y*radius*0.72,normal,Color("#e2a02b"))
		_tri(st,center,center+x*radius*0.72,center+y*radius*0.72,normal,Color("#915000"))
