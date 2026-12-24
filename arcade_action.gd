extends CanvasLayer
## Optional fictional arcade mode. No real-world weapon simulation.
const RANGE := 18.0
const STEP := 0.115
# Economy / mobile / desktop medium / desktop high. Both the burst pools
# and the number of particles per burst are capped.
const BURST_LIMITS := [4,5,7,9]
const DROP_COUNTS := [10,18,34,52]
const MARK_LIMITS := [10,20,34,44]
const Graphics := preload("res://graphics.gd")
const PULSE := 0.11
const CONFIRM := 0.18
var hit := 0.0
var blaster := preload("res://arcade_blaster.gd").new()
var sound := AudioStreamPlayer.new()
var graphics: Graphics
var detail := 0
var player: CharacterBody3D
var crowd: Node3D
var sight: RefCounted
var overlay: Control
var clock := 0.0
var flash := 0.0
var total := 0
var shots := 0
var effects: Array[CPUParticles3D] = []
var red_mat := StandardMaterial3D.new()
var drop_mesh := SphereMesh.new()
var marks: Array[MeshInstance3D] = []
var mark_mesh := ArrayMesh.new()

func setup(p: CharacterBody3D, people: Node3D, settings: Graphics) -> void:
	player = p
	crowd = people
	graphics = settings
	sight = preload("res://pedestrian_sight.gd").new(crowd)
	layer = 1
	# One short Sound sample, with at most three overlapping tails.
	sound.stream = load("res://assets/audio/pulso.wav")
	sound.max_polyphony = 3
	sound.volume_db = -7.0
	add_child(sound)
	red_mat.vertex_color_use_as_albedo = true
	red_mat.roughness = 0.85
	red_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	drop_mesh.radius = 0.044
	drop_mesh.height = 0.115
	drop_mesh.radial_segments = 5
	drop_mesh.rings = 2
	_build_splatter()
	overlay = Control.new()
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(overlay)
	overlay.add_child(blaster)
	_update_quality()
	overlay.resized.connect(_update_blaster)
	overlay.draw.connect(_draw_hud)
	player.state_changed.connect(_control_changed)
	_control_changed(player.locked)

static func detail_for(touch: bool, level: int, economy: bool) -> int:
	if touch:
		return 0 if economy or level == 0 else 1
	return clampi(level+1,0,3) if level > 0 else 0

func _update_quality() -> void:
	var next := detail_for(player.touch_mode,graphics.level,graphics.mobile_economy)
	if next == detail:
		return
	detail = next
	blaster.set_detail(detail)
	while effects.size() > BURST_LIMITS[detail]:
		effects.pop_front().queue_free()
	while marks.size() > MARK_LIMITS[detail]:
		marks.pop_front().queue_free()

func _control_changed(value: bool) -> void:
	visible = value
	clock = 0.0
	flash = 0.0
	hit = 0.0
	if not value:
		sound.stop()
	_update_blaster()
	if is_instance_valid(overlay):
		overlay.queue_redraw()

func _physics_process(delta: float) -> void:
	if not is_instance_valid(player) or not player.locked or player.options_open:
		return
	_update_quality()
	clock = maxf(0.0,clock-delta)
	if flash > 0.0 or hit > 0.0:
		flash = maxf(0.0,flash-delta)
		hit = maxf(0.0,hit-delta)
		_update_blaster()
		overlay.queue_redraw()
	var firing: bool = player.touch_controls.firing() if player.touch_mode and is_instance_valid(player.touch_controls) else Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	if firing and clock <= 0.0:
		clock = STEP
		shoot()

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
	flash = PULSE
	sound.play()
	_update_blaster()
	var npc := candidate()
	if not npc.is_empty() and crowd.defeat(npc):
		total += 1
		hit = CONFIRM
		_burst(sight.body_center(npc))
		var feet := Vector3(npc.render_pos.x,npc.floor_y+0.012,npc.render_pos.y)
		_mark(feet + npc.fall_axis * 0.75)
	overlay.queue_redraw()

func _burst(point: Vector3) -> void:
	# Recycle a small ring, including during sustained fire.
	var p: CPUParticles3D
	if effects.size() >= BURST_LIMITS[detail]:
		p = effects.pop_front()
	else:
		p = CPUParticles3D.new()
		p.emitting = false
		p.lifetime = 0.59
		p.one_shot = true
		p.explosiveness = 1.0
		p.spread = 78.0
		p.gravity = Vector3(0,-10,0)
		p.initial_velocity_min = 1.2
		p.initial_velocity_max = 3.9
		p.scale_amount_min = 0.35
		p.scale_amount_max = 1.25
		p.particle_flag_align_y = true
		p.color_ramp = Gradient.new()
		p.color_ramp.colors = PackedColorArray([Color("#ff3043"),Color("#830b30")])
		p.mesh = drop_mesh
		p.material_override = red_mat
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		crowd.add_child(p)
	effects.append(p)
	p.emitting = false
	p.amount = DROP_COUNTS[detail]
	p.global_position = point
	p.direction = (point-player.camera.global_position).normalized() + Vector3.UP * 0.6
	p.restart()
	p.emitting = true

func _build_splatter() -> void:
	# A single shared surface includes the scalloped edge and satellite drops.
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_normal(Vector3.UP)
	for i in 10:
		var angle := i * 2.4
		var offset := Vector3(cos(angle),0,sin(angle)) * (0.57 + 0.09*sin(i)) if i else Vector3.ZERO
		var count := 6 if i else 36
		var radius := (0.028 + 0.013*(i%4)) if i else 0.38
		for j in count:
			surface.set_color(Color("#830b25"))
			surface.add_vertex(offset)
			for k: int in [j,j+1]:
				var a := TAU*k/count
				var r := radius if i else radius*(1.0+0.18*sin(7*a)+0.11*cos(11*a))
				surface.set_color(Color("#ce1732"))
				surface.add_vertex(offset + Vector3(cos(a),0,sin(a))*r)
	mark_mesh = surface.commit()

func _mark(pos: Vector3) -> void:
	var mark: MeshInstance3D
	if marks.size() >= MARK_LIMITS[detail]:
		mark = marks.pop_front()
	else:
		mark = MeshInstance3D.new()
		mark.mesh = mark_mesh
		mark.material_override = red_mat
		mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		crowd.add_child(mark)
	marks.append(mark)
	mark.global_position = pos
	mark.rotation.y = total * 2.4
	mark.scale = Vector3(0.20,1,0.15)
	var spread := mark.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	spread.tween_property(mark,"scale",Vector3(1.32,1,0.85),0.42).set_delay(0.26)

func _update_blaster() -> void:
	var sz := overlay.size
	var unit := minf(sz.x,sz.y)/720.0
	var x := sz.x*0.59
	if player.touch_mode:
		x = minf(x,sz.x-158.0-unit*184.0)
	var kick := sin(PI*flash/PULSE)
	blaster.scale = Vector2.ONE*unit
	blaster.position = Vector2(x,sz.y-157.0*unit) + Vector2(5,9)*unit*kick
	blaster.rotation = -0.034*kick

func _draw_hud() -> void:
	var font := ThemeDB.fallback_font
	var center := overlay.size*0.5
	var origin := Vector2(20,94 if player.touch_mode else 72)
	var label := "DLC3   ·   %d   /   ∞" % total
	overlay.draw_string_outline(font,origin,label,HORIZONTAL_ALIGNMENT_LEFT,-1,24,6,Color("#131c25"))
	overlay.draw_string(font,origin,label,HORIZONTAL_ALIGNMENT_LEFT,-1,24,Color.WHITE)
	var energy := flash/PULSE
	if energy > 0.0:
		_draw_pulse(center,energy)
	for direction in [Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN]:
		var inner: Vector2 = center+direction*(5+energy*4)
		var outer: Vector2 = inner+direction*8
		overlay.draw_line(inner,outer,Color("#091626df"),4,true)
		overlay.draw_line(inner,outer,Color.WHITE,2,true)
		if hit > 0.0:
			var diagonal: Vector2 = direction.rotated(PI/4.0)
			overlay.draw_line(center+diagonal*9,center+diagonal*18,Color(1,0.21,0.31,hit/CONFIRM),3,true)

func _draw_pulse(center: Vector2, energy: float) -> void:
	var source := blaster.position
	var unit := blaster.scale.x
	var start := source.lerp(center,1.0-energy)
	var end := source.lerp(center,minf(1.0,1.48-energy))
	overlay.draw_line(start,end,Color(0,0.86,1,0.42*energy),8*unit,true)
	overlay.draw_line(start,end,Color(0.90,1,1,energy),3*unit,true)
	var radius := unit*energy
	if detail == 3:
		# Extra halo and echo on Alto; no full-screen flash.
		overlay.draw_line(source.lerp(center,maxf(0.0,0.90-energy)),end,Color(0.20,0.78,1,0.13*energy),15*unit,true)
		overlay.draw_arc(source,(60-28*energy)*unit,0,TAU,28,Color(0.16,0.70,1,0.25*energy),2.0*unit,true)
		for i in 5:
			var fling := Vector2.RIGHT.rotated(i*TAU/5+shots*2.4)
			overlay.draw_circle(source+fling*unit*(64.0-18.0*energy),2.4*radius,Color(0.5,0.97,1,energy))
	overlay.draw_circle(source,54*radius,Color(0.12,0.85,1,0.18*energy))
	overlay.draw_arc(source,(45-26*energy)*unit,0,TAU,24,Color(0.50,1,1,energy),2*unit,true)
	var rays := 10 if detail == 3 else (6 if detail > 0 else 4)
	for i in rays:
		var ray := Vector2.RIGHT.rotated(i*TAU/rays+shots*2.4)
		var spread := ray.orthogonal()*radius*8
		var tip := source+ray*radius*(48 if i%2 else 29)
		overlay.draw_colored_polygon([source-spread,tip,source+spread],Color(0.18,0.94,1,energy))
	overlay.draw_circle(source,16*radius,Color(0.98,1,0.9,energy))
