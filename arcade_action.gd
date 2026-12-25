extends CanvasLayer
## Optional fictional arcade mode. No real-world weapon simulation.
const RANGE := 18.0
const STEP := 0.115
# Economy / mobile / desktop medium / desktop high. Both the burst pools
# and the number of particles per burst are capped.
const BURST_LIMITS := [4,5,7,9]
const DROP_COUNTS := [12,22,40,62]
const MARK_LIMITS := [14,26,44,60]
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
var mists: Array[CPUParticles3D] = []
var red_mat := StandardMaterial3D.new()
var mist_mat := StandardMaterial3D.new()
var drop_mesh := SphereMesh.new()
var mist_mesh := SphereMesh.new()
var marks: Array[MeshInstance3D] = []
var mark_mesh := ArrayMesh.new()
var mark_by_serial := {}
var muzzle_light: OmniLight3D
var muzzle_light_t := 0.0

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
	red_mat.albedo_color = Color("#ffffff")
	red_mat.roughness = 0.78
	red_mat.metallic = 0.0
	red_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	red_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	mist_mat.vertex_color_use_as_albedo = true
	mist_mat.albedo_color = Color("#ffffff")
	mist_mat.roughness = 1.0
	mist_mat.metallic = 0.0
	mist_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mist_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mist_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	drop_mesh.radius = 0.046
	drop_mesh.height = 0.12
	drop_mesh.radial_segments = 5
	drop_mesh.rings = 2
	mist_mesh.radius = 0.06
	mist_mesh.height = 0.12
	mist_mesh.radial_segments = 4
	mist_mesh.rings = 1
	_build_splatter()
	muzzle_light = OmniLight3D.new()
	muzzle_light.light_color = Color("#ffbf7a")
	muzzle_light.light_energy = 0.0
	muzzle_light.omni_range = 3.6
	muzzle_light.shadow_enabled = false
	muzzle_light.visible = false
	add_child(muzzle_light)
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
	while mists.size() > BURST_LIMITS[detail]:
		mists.pop_front().queue_free()
	while marks.size() > MARK_LIMITS[detail]:
		var old: MeshInstance3D = marks.pop_front()
		_forget_mark(old)
		old.queue_free()

func _control_changed(value: bool) -> void:
	visible = value
	clock = 0.0
	flash = 0.0
	hit = 0.0
	muzzle_light_t = 0.0
	if is_instance_valid(muzzle_light):
		muzzle_light.visible = false
		muzzle_light.light_energy = 0.0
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
	if muzzle_light_t > 0.0:
		muzzle_light_t = maxf(0.0,muzzle_light_t-delta)
		muzzle_light.light_energy = 2.2 * (muzzle_light_t / PULSE)
		muzzle_light.visible = muzzle_light_t > 0.0
	if flash > 0.0 or hit > 0.0:
		flash = maxf(0.0,flash-delta)
		hit = maxf(0.0,hit-delta)
		_update_blaster()
		overlay.queue_redraw()
	var firing: bool = player.touch_mode or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	if firing and clock <= 0.0:
		clock = STEP
		shoot()

func _target_pose(npc: Dictionary) -> Array[Vector3]:
	if crowd.defeated.has(npc.serial):
		var pose: Transform3D = crowd.fall_pose_current(npc)
		return [pose*Vector3(0,1.02,0),pose*Vector3(0,1.63,0),pose*Vector3(0,0.12,0)]
	return [sight.body_center(npc),sight.head_position(npc),sight.body_feet(npc)]

func candidate() -> Dictionary:
	var camera: Camera3D = player.camera
	var center := overlay.size*0.5
	var best: Dictionary = {}
	var best_distance := RANGE+1.0
	for npc: Dictionary in crowd.nearby + crowd.down_nearby:
		if not npc.get("adult",false):
			continue
		var points := _target_pose(npc)
		var point := points[0]
		var d := camera.global_position.distance_to(point)
		if d > RANGE or d >= best_distance or not camera.is_position_in_frustum(point):
			continue
		var h := camera.unproject_position(points[1])
		var f := camera.unproject_position(points[2])
		var width := maxf(8.0,h.distance_to(f)*0.24)
		if crowd.defeated.has(npc.serial):
			# Select the visible floor silhouette instead of its old upright rectangle.
			var near := Geometry2D.get_closest_point_to_segment(center,h,f)
			if center.distance_to(near) > maxf(9.0,width):
				continue
		else:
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
	if not npc.is_empty():
		var cam_pos: Vector3 = player.camera.global_position
		var cam_dir: Vector3 = -player.camera.global_transform.basis.z.normalized()
		var hit_info: Dictionary = sight.classify_hit(npc,cam_pos,cam_dir)
		var point: Vector3 = hit_info.get("point",_target_pose(npc)[0])
		var result: Dictionary = crowd.receive_hit(npc,int(hit_info.get("zone",1)),int(hit_info.get("side",0)),cam_dir,point)
		var first: bool = bool(result.defeated_now)
		if first:
			total += 1
		hit = CONFIRM
		_spawn_muzzle_light(point)
		_burst(point,bool(result.already_down))
		var feet := Vector3(npc.render_pos.x,npc.floor_y+0.016,npc.render_pos.y)
		var on_ground: bool = first or bool(result.already_down)
		var stain: Vector3 = feet + npc.fall_axis * 0.75 if on_ground and npc.has("fall_axis") else Vector3(point.x,feet.y,point.z)
		_mark(stain,npc.serial)
	overlay.queue_redraw()

func _spawn_muzzle_light(point: Vector3) -> void:
	if detail < 2 or not is_instance_valid(muzzle_light):
		return
	muzzle_light.global_position = point + (player.camera.global_position-point).normalized()*0.35
	muzzle_light.light_energy = 2.2
	muzzle_light_t = PULSE
	muzzle_light.visible = true

func _burst(point: Vector3, down := false) -> void:
	# Recycle a small ring, including during sustained fire.
	var p: CPUParticles3D
	if effects.size() >= BURST_LIMITS[detail]:
		p = effects.pop_front()
	else:
		p = CPUParticles3D.new()
		p.emitting = false
		p.one_shot = true
		p.explosiveness = 0.98
		p.randomness = 0.3
		p.spread = 78.0
		p.gravity = Vector3(0,-9.5,0)
		p.damping_min = 1.2
		p.damping_max = 3.2
		p.angle_min = -180.0
		p.angle_max = 180.0
		p.scale_amount_min = 0.38
		p.scale_amount_max = 1.35
		p.particle_flag_align_y = true
		p.color_ramp = Gradient.new()
		p.color_ramp.colors = PackedColorArray([Color("#a1121d"),Color("#5a0a12")])
		p.mesh = drop_mesh
		p.material_override = red_mat
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		crowd.add_child(p)
	effects.append(p)
	p.emitting = false
	p.amount = DROP_COUNTS[detail]
	p.global_position = point
	p.lifetime = 0.92 if down else 0.64
	p.initial_velocity_min = 0.6 if down else 1.3
	p.initial_velocity_max = 2.8 if down else 4.2
	p.scale_amount_min = 0.3 if down else 0.38
	p.scale_amount_max = 1.1 if down else 1.35
	p.spread = 84.0 if down else 72.0
	p.direction = Vector3.UP + (point-player.camera.global_position).normalized() * 0.22 if down else (point-player.camera.global_position).normalized() + Vector3.UP * 0.6
	p.restart()
	p.emitting = true
	_spawn_mist(point,down)

func _spawn_mist(point: Vector3, down := false) -> void:
	if detail < 1:
		return
	var m: CPUParticles3D
	if mists.size() >= BURST_LIMITS[detail]:
		m = mists.pop_front()
	else:
		m = CPUParticles3D.new()
		m.emitting = false
		m.one_shot = true
		m.explosiveness = 0.92
		m.randomness = 0.4
		m.spread = 52.0
		m.gravity = Vector3(0,-1.2,0)
		m.damping_min = 0.8
		m.damping_max = 2.0
		m.scale_amount_min = 0.4
		m.scale_amount_max = 1.1
		m.color_ramp = Gradient.new()
		m.color_ramp.colors = PackedColorArray([Color("#8f1a22cc"),Color("#4a080d00")])
		m.mesh = mist_mesh
		m.material_override = mist_mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		crowd.add_child(m)
	mists.append(m)
	m.emitting = false
	m.amount = 4 if detail == 1 else (7 if detail == 2 else 10)
	m.global_position = point
	m.lifetime = 0.34 if down else 0.28
	m.initial_velocity_min = 0.25
	m.initial_velocity_max = 1.1 if down else 1.7
	m.direction = Vector3.UP + (point-player.camera.global_position).normalized() * 0.12
	m.restart()
	m.emitting = true

func _build_splatter() -> void:
	# A single shared surface includes the scalloped edge and satellite drops.
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_normal(Vector3.UP)
	for i in 10:
		var angle := i * 2.4
		var offset := Vector3(cos(angle),0,sin(angle)) * (0.57 + 0.09*sin(i)) if i else Vector3.ZERO
		var count := 6 if i else 36
		var radius := (0.03 + 0.014*(i%4)) if i else 0.4
		for j in count:
			surface.set_color(Color("#6a0d14"))
			surface.add_vertex(offset)
			for k: int in [j,j+1]:
				var a := TAU*k/count
				var r := radius if i else radius*(1.0+0.18*sin(7*a)+0.11*cos(11*a))
				surface.set_color(Color("#a51622"))
				surface.add_vertex(offset + Vector3(cos(a),0,sin(a))*r)
	mark_mesh = surface.commit()

func _forget_mark(mark: MeshInstance3D) -> void:
	var old: int = mark.get_meta("serial",-1)
	if mark_by_serial.get(old) == mark:
		mark_by_serial.erase(old)
	if mark.has_meta("spread"):
		(mark.get_meta("spread") as Tween).kill()

func _mark(pos: Vector3, serial: int) -> void:
	var mark: MeshInstance3D = mark_by_serial.get(serial)
	var volume := 1.0
	if is_instance_valid(mark):
		# One bounded, slowly spreading stain per actor, not one mesh per shot.
		marks.erase(mark)
		volume = minf(3.4 if detail >= 2 else 2.4,float(mark.get_meta("volume",1.0))+0.22)
		_forget_mark(mark)
	else:
		if marks.size() >= MARK_LIMITS[detail]:
			mark = marks.pop_front()
			_forget_mark(mark)
		else:
			mark = MeshInstance3D.new()
			mark.mesh = mark_mesh
			mark.material_override = red_mat
			mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			crowd.add_child(mark)
		mark.global_position = pos
		mark.rotation.y = serial * 2.4
		mark.scale = Vector3(0.28,1,0.2)
	marks.append(mark)
	mark.set_meta("serial",serial)
	mark.set_meta("volume",volume)
	mark_by_serial[serial] = mark
	var spread := mark.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	mark.set_meta("spread",spread)
	spread.tween_property(mark,"scale",Vector3(1.45*volume,1,0.95*volume),0.55)

func _update_blaster() -> void:
	var sz := overlay.size
	var unit := minf(sz.x,sz.y)/720.0
	var x := sz.x*0.59
	if player.touch_mode:
		x = minf(sz.x*0.65,sz.x-unit*184.0)
	var kick := sin(PI*flash/PULSE)
	blaster.scale = Vector2.ONE*unit
	blaster.position = Vector2(x,sz.y-157.0*unit) + Vector2(5,9)*unit*kick
	blaster.rotation = -0.034*kick

func _draw_hud() -> void:
	var font := ThemeDB.fallback_font
	var center := overlay.size*0.5
	var origin := Vector2(20,94 if player.touch_mode else 72)
	var label := ("DLC3   ·   %d   /   ∞   ·   AUTO" if player.touch_mode else "DLC3   ·   %d   /   ∞") % total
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
	# A brief discrete warm streak, not a continuous light beam.
	var direction := (center-source).normalized()
	var end := source.lerp(center,1.0-energy)
	var start := end-direction*minf(26.0*unit,source.distance_to(end))
	overlay.draw_line(start,end,Color(1.0,0.74,0.30,energy*0.72),maxf(1.0,1.9*unit),true)
	var radius := unit*energy
	if detail >= 2:
		for i in 5:
			var drift := Vector2.RIGHT.rotated(i*TAU/5.0+shots*2.4)
			overlay.draw_circle(source+drift*unit*(39.0-14.0*energy),2.1*radius,Color(1.0,0.62,0.20,energy*0.8))
	if detail == 3:
		overlay.draw_circle(source+Vector2(10,-14)*unit,unit*(24-8*energy),Color(0.50,0.44,0.38,0.10*energy))
	var rays := 8 if detail >= 2 else 5
	for i in rays:
		var ray := Vector2.RIGHT.rotated(i*TAU/rays+shots*2.4)
		var spread := ray.orthogonal()*radius*6
		var tip := source+ray*radius*(38 if i%2 else 24)
		overlay.draw_colored_polygon([source-spread,tip,source+spread],Color(1.0,0.56,0.16,energy*0.9))
	overlay.draw_circle(source,13*radius,Color(1.0,0.80,0.35,energy))
	overlay.draw_circle(source,7*radius,Color(1.0,0.96,0.78,energy))
