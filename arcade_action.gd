extends CanvasLayer
## Optional fictional arcade mode. No real-world weapon simulation.
const RANGE := 18.0
const STEP := 0.115
const MAX_EFFECTS := 18
var player: CharacterBody3D
var crowd: Node3D
var sight: RefCounted
var overlay: Control
var clock := 0.0
var flash := 0.0
var total := 0
var shots := 0
var effects: Array[Node3D] = []
var red_mat := StandardMaterial3D.new()
var drop_mesh := SphereMesh.new()
var marks: Array[MeshInstance3D] = []
var mark_mesh := CylinderMesh.new()

func setup(p: CharacterBody3D, people: Node3D) -> void:
	player = p
	crowd = people
	sight = preload("res://pedestrian_sight.gd").new(crowd)
	layer = 1
	red_mat.albedo_color = Color("#b91b30")
	red_mat.roughness = 1.0
	drop_mesh.radius = 0.033
	drop_mesh.height = 0.066
	drop_mesh.radial_segments = 5
	drop_mesh.rings = 3
	mark_mesh.top_radius = 0.34
	mark_mesh.bottom_radius = 0.34
	mark_mesh.height = 0.006
	mark_mesh.radial_segments = 10
	mark_mesh.rings = 1
	overlay = Control.new()
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(overlay)
	overlay.draw.connect(_draw_hud)
	player.state_changed.connect(_control_changed)
	_control_changed(player.locked)

func _control_changed(value: bool) -> void:
	visible = value
	clock = 0.0
	flash = 0.0
	if is_instance_valid(overlay):
		overlay.queue_redraw()

func _physics_process(delta: float) -> void:
	if not is_instance_valid(player) or not player.locked or player.options_open:
		return
	clock = maxf(0.0,clock-delta)
	flash = maxf(0.0,flash-delta)
	var firing: bool = player.touch_controls.firing() if player.touch_mode and is_instance_valid(player.touch_controls) else Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	if firing and clock <= 0.0:
		clock = STEP
		shoot()
	overlay.queue_redraw()

func candidate() -> Dictionary:
	var camera: Camera3D = player.camera
	var center := overlay.size*0.5
	var best: Dictionary = {}
	var best_distance := RANGE+1.0
	for npc: Dictionary in crowd.nearby:
		if crowd.defeated.has(npc.serial) or not npc.get("adult",false):
			continue
		var point: Vector3 = sight.body_center(npc)
		var d := camera.global_position.distance_to(point)
		if d > RANGE or d >= best_distance or not camera.is_position_in_frustum(point):
			continue
		var top: Vector3 = sight.head_position(npc)
		var foot: Vector3 = sight.body_feet(npc)
		var h := camera.unproject_position(top)
		var f := camera.unproject_position(foot)
		var width := maxf(8.0,h.distance_to(f)*0.24)
		var box := Rect2(h,Vector2.ZERO).expand(f).expand(camera.unproject_position(point)).grow_individual(width,4,width,4)
		if not box.has_point(center):
			continue
		var ray := PhysicsRayQueryParameters3D.create(camera.global_position,point)
		ray.exclude = [player.get_rid()]
		if not player.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			continue
		best = npc
		best_distance = d
	return best

func shoot() -> void:
	if not player.locked or player.options_open:
		return
	shots += 1
	flash = 0.055
	var npc := candidate()
	if not npc.is_empty() and crowd.defeat(npc):
		total += 1
		_burst(sight.body_center(npc))
		_mark(Vector3(npc.render_pos.x,npc.floor_y+0.012,npc.render_pos.y))
	overlay.queue_redraw()

func _burst(point: Vector3) -> void:
	while effects.size() >= MAX_EFFECTS:
		var old: Node3D = effects.pop_front()
		if is_instance_valid(old):
			old.queue_free()
	var p := CPUParticles3D.new()
	p.amount = 26 if not player.touch_mode else 14
	p.lifetime = 0.55
	p.one_shot = true
	p.explosiveness = 1.0
	p.spread = 180.0
	p.gravity = Vector3(0,-7.0,0)
	p.initial_velocity_min = 0.9
	p.initial_velocity_max = 3.1
	p.mesh = drop_mesh
	p.material_override = red_mat
	p.emitting = false
	crowd.add_child(p)
	p.global_position = point
	effects.append(p)
	p.emitting = true
	p.finished.connect(_remove_effect.bind(p))

func _mark(pos: Vector3) -> void:
	while marks.size() >= 40:
		var old: MeshInstance3D = marks.pop_front()
		if is_instance_valid(old):
			old.queue_free()
	var mark := MeshInstance3D.new()
	mark.mesh = mark_mesh
	mark.material_override = red_mat
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	crowd.add_child(mark)
	mark.global_position = pos
	mark.scale = Vector3(1.3,1.0,0.78)
	marks.append(mark)

func _remove_effect(p: Node3D) -> void:
	effects.erase(p)
	if is_instance_valid(p):
		p.queue_free()

func _draw_hud() -> void:
	var font := ThemeDB.fallback_font
	var sz := overlay.size
	var center := sz*0.5
	overlay.draw_string_outline(font,Vector2(20,78 if player.touch_mode else 64),"DLC3   ·   %d   /   ∞" % total,HORIZONTAL_ALIGNMENT_LEFT,-1,24,6,Color("#131c25"))
	overlay.draw_string(font,Vector2(20,78 if player.touch_mode else 64),"DLC3   ·   %d   /   ∞" % total,HORIZONTAL_ALIGNMENT_LEFT,-1,24,Color.WHITE)
	for side in [-1.0,1.0]:
		overlay.draw_line(center+Vector2(side*5,0),center+Vector2(side*12,0),Color.WHITE,2)
		overlay.draw_line(center+Vector2(0,side*5),center+Vector2(0,side*12),Color.WHITE,2)
	# Fictional compact arcade blaster, drawn in screen space to stay independent
	# of character/terrain assets and keep mobile rendering inexpensive.
	var root := Vector2(sz.x*0.65,sz.y+8)
	var unit := minf(sz.x,sz.y)*0.25
	var bob := 7.0 if flash > 0 else 0.0
	overlay.draw_colored_polygon(PackedVector2Array([root+Vector2(-unit*0.45,0),root+Vector2(-unit*0.38,-unit*0.36+bob),root+Vector2(-unit*0.10,-unit*0.85+bob),root+Vector2(unit*0.12,-unit*0.85+bob),root+Vector2(unit*0.35,-unit*0.28+bob),root+Vector2(unit*0.48,0)]),Color("#1b283a"))
	overlay.draw_colored_polygon(PackedVector2Array([root+Vector2(-unit*0.20,-unit*0.4+bob),root+Vector2(-unit*0.08,-unit*0.82+bob),root+Vector2(unit*0.08,-unit*0.82+bob),root+Vector2(unit*0.19,-unit*0.4+bob)]),Color("#5a718e"))
	overlay.draw_line(root+Vector2(0,-unit*0.76+bob),root+Vector2(0,-unit*0.47+bob),Color("#55ddec"),4.0)
	if flash > 0.0:
		overlay.draw_circle(root+Vector2(0,-unit*0.88),unit*0.10,Color("#ffd679d0"))
