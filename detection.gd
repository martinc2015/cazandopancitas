extends CanvasLayer
## One target at a time. The crowd's nearby render list limits candidate work.
const Cheese := preload("res://floating_cheese.gd")
const Sight := preload("res://pedestrian_sight.gd")
const HINT_PATH := "user://gaze_hint_seen"
const MAX_DISTANCE := 15.0
const DLC_DISTANCE := 18.0
const DLC_POINTS := 1
const CHEESE_HINT_PATH := "user://cheese_hint_seen"
const DLC_HINT_PATH := "user://tomboy_hint_seen"
const HOLD_SECONDS := 1.0
const TOUCH_HOLD_SECONDS := 0.65
const SAMPLE_SECONDS := 0.05
const AIM_RADIUS_PX := 90.0
const TOUCH_AIM_RADIUS_PX := 112.0
const BASE_POINTS := 100
const FLAT_BONUS := 50
const ABS_BONUS := 150
const PIERCING_BONUS := 150
const TATTOO_BONUS := 75
const TRIPLE_BONUS := 225
enum Cue { NORMAL, SPECIAL, DOUBLE, TRIPLE }
static var cues: Array[AudioStreamWAV] = []

var cheese_mode := false
var cheeses: Node3D
var tomboy_mode := false
var max_distance := MAX_DISTANCE
var body_box := Rect2()
var marker_box := Rect2()
var hold_seconds := HOLD_SECONDS
var aim_radius_px := AIM_RADIUS_PX
var points := {"base": BASE_POINTS, "flat": FLAT_BONUS, "abs": ABS_BONUS,
	"piercing": PIERCING_BONUS, "tattoo": TATTOO_BONUS}
var player: CharacterBody3D
var people: Node3D
var sight: Sight
var hint_time := 0.0
var hint_pending := false
var ray := PhysicsRayQueryParameters3D.new()
var target: Dictionary = {}
var scored := {}
var total := 0
var displayed := 0.0
var held := 0.0
var sample_clock := 0.0
var marker := Vector2.ZERO
var marker_ready := false
var alert: Dictionary = {}
var alert_time := 0.0
var alert_points := 0
var alert_cue := Cue.NORMAL
var overlay: Control
var sound: AudioStreamPlayer

func setup(the_player: CharacterBody3D, the_people: Node3D) -> void:
	player = the_player
	configure_input(player.touch_mode)
	people = the_people
	sight = Sight.new(people)
	ray.exclude = [player.get_rid()]
	ray.hit_from_inside = true
	hint_pending = DisplayServer.get_name() != "headless" and not FileAccess.file_exists(CHEESE_HINT_PATH if cheese_mode else (DLC_HINT_PATH if tomboy_mode else HINT_PATH))
	player.state_changed.connect(_control_changed)

func configure_mode(dlc: bool, cheese := false) -> void:
	tomboy_mode = dlc
	cheese_mode = cheese
	max_distance = DLC_DISTANCE if dlc or cheese else MAX_DISTANCE

func configure_input(touch: bool) -> void:
	hold_seconds = TOUCH_HOLD_SECONDS if touch else HOLD_SECONDS
	aim_radius_px = TOUCH_AIM_RADIUS_PX if touch else AIM_RADIUS_PX

func _control_changed(locked: bool) -> void:
	visible = locked
	if not locked and not get_tree().paused:
		_reset()
	elif locked and hint_pending:
		hint_pending = false
		hint_time = 5.0
		var file := FileAccess.open(CHEESE_HINT_PATH if cheese_mode else (DLC_HINT_PATH if tomboy_mode else HINT_PATH), FileAccess.WRITE)
		if file:
			file.store_8(1)

func _ready() -> void:
	overlay = Control.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.draw.connect(_draw_overlay)
	add_child(overlay)
	if cues.is_empty():
		cues.assign([_alert_sound(), _chime([659.25, 987.77]), _chime([659.25, 987.77, 1318.51]), _rare_fanfare()])
	sound = AudioStreamPlayer.new()
	sound.max_polyphony = 1
	sound.volume_db = -14.0
	add_child(sound)

func eligible(npc: Dictionary) -> bool:
	if cheese_mode:
		return npc.get("quesito",false)
	if npc.get("quesito",false):
		return false
	if tomboy_mode:
		return npc.adult and npc.presentation == "mujer" and npc.get("pelo_corto",false)
	return npc.adult and npc.presentation == "mujer" and npc.abdomen_expuesto and npc.pancita_visible

static func _triple(npc: Dictionary) -> bool:
	return npc.abdominales and npc.piercing != "" and npc.tatuaje != ""

func value(npc: Dictionary) -> int:
	if not eligible(npc):
		return 0
	if tomboy_mode or cheese_mode:
		return DLC_POINTS
	return (points.base + (points.flat if npc.abdomen_plano else 0)
		+ (points.abs if npc.abdominales else 0)
		+ (points.piercing if npc.piercing != "" else 0)
		+ (points.tattoo if npc.tatuaje != "" else 0)
		+ (TRIPLE_BONUS if _triple(npc) else 0))

func _project_visible(npc: Dictionary, camera: Camera3D) -> Vector2:
	if not eligible(npc) or scored.has(npc.serial):
		return Vector2.INF
	var eye := camera.global_position
	if cheese_mode:
		return _project_cheese(npc,camera,eye)
	if Sight.faded(npc,eye):
		return Vector2.INF
	if tomboy_mode:
		return _project_body(npc,camera,eye)
	var belly := sight.abdomen(npc)
	if eye.distance_squared_to(belly) > max_distance * max_distance:
		return Vector2.INF
	var facing := Basis(Vector3.UP, float(npc.yaw)) * Vector3.FORWARD
	if facing.dot((eye - belly).normalized()) < 0.35 or not camera.is_position_in_frustum(belly):
		return Vector2.INF
	var screen := camera.unproject_position(belly)
	var error := screen.distance_squared_to(overlay.size * 0.5)
	if error > aim_radius_px * aim_radius_px:
		return Vector2.INF
	ray.from = eye
	ray.to = belly
	if not player.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
		return Vector2.INF
	if sight.blocked(eye,belly,npc.serial):
		return Vector2.INF
	return screen

func _clear_line(eye: Vector3, point: Vector3, serial: int) -> bool:
	ray.from = eye
	ray.to = point
	return player.get_world_3d().direct_space_state.intersect_ray(ray).is_empty() and not sight.blocked(eye,point,serial)

func _project_cheese(npc: Dictionary, camera: Camera3D, eye: Vector3) -> Vector2:
	var p: Vector3 = npc.position
	if eye.distance_squared_to(p) > max_distance*max_distance or not camera.is_position_in_frustum(p):
		return Vector2.INF
	var screen := camera.unproject_position(p)
	var edge := camera.unproject_position(p+camera.global_basis.x*Cheese.RADIUS)
	var radius := maxf(8.0,screen.distance_to(edge))
	var bounds := Rect2(screen-Vector2(radius,radius*0.75),Vector2(radius*2,radius*1.5))
	var gaze := overlay.size*0.5
	var nearest := gaze.clamp(bounds.position,bounds.end)
	var margin := 20.0 if player.touch_mode else 12.0
	if gaze.distance_squared_to(nearest) > margin*margin or not _clear_line(eye,p,npc.serial):
		return Vector2.INF
	body_box = bounds
	return screen

func _project_body(npc: Dictionary, camera: Camera3D, eye: Vector3) -> Vector2:
	var chest := sight.body_center(npc)
	var head := sight.head_position(npc)
	var feet := sight.body_feet(npc)
	if eye.distance_squared_to(chest) > max_distance * max_distance:
		return Vector2.INF
	if not camera.is_position_in_frustum(head) or not camera.is_position_in_frustum(chest) or not camera.is_position_in_frustum(feet):
		return Vector2.INF
	var top := camera.unproject_position(head)
	var bottom := camera.unproject_position(feet)
	var middle := camera.unproject_position(chest)
	var width := maxf(10.0, top.distance_to(bottom)*0.27)
	var bounds := Rect2(top,Vector2.ZERO).expand(bottom).expand(middle)
	bounds = Rect2(bounds.position-Vector2(width,4),bounds.size+Vector2(width*2,8))
	# Accept the entire figure, not just the abdomen. A small aiming margin
	# helps touch users, but occlusion must clear both head and torso.
	var gaze := overlay.size*0.5
	var nearest := gaze.clamp(bounds.position,bounds.end)
	var margin := 20.0 if player.touch_mode else 12.0
	if gaze.distance_squared_to(nearest) > margin*margin:
		return Vector2.INF
	if not _clear_line(eye,head,npc.serial) or not _clear_line(eye,chest,npc.serial):
		return Vector2.INF
	body_box = bounds
	return bounds.get_center()

func visible_candidate(npc: Dictionary, camera: Camera3D) -> bool:
	return _project_visible(npc,camera).is_finite()

func _choose() -> Dictionary:
	var best: Dictionary = {}
	var best_error := INF
	var candidates: Array = cheeses.nearby if cheese_mode and is_instance_valid(cheeses) else people.nearby
	for npc in candidates:
		var screen := _project_visible(npc,player.camera)
		var error := screen.distance_squared_to(overlay.size * 0.5)
		if error < best_error:
			best = npc
			best_error = error
			marker = screen
			if tomboy_mode or cheese_mode:
				marker_box = body_box
	return best

func _reset() -> void:
	target = {}
	held = 0.0
	marker_ready = false

func _track(delta: float) -> void:
	sample_clock += delta
	if sample_clock >= SAMPLE_SECONDS:
		sample_clock = fmod(sample_clock,SAMPLE_SECONDS)
		var chosen := _choose()
		if chosen.is_empty():
			_reset()
			return
		if target.is_empty() or chosen.serial != target.serial:
			# The preceding frame's interval does not belong to the new target.
			target = chosen
			held = 0.0
			marker_ready = true
			return
	elif target.is_empty():
		return
	else:
		marker = _project_visible(target,player.camera)
		if tomboy_mode or cheese_mode:
			marker_box = body_box
		if not marker.is_finite():
			_reset()
			return
	held += delta
	if held >= hold_seconds:
		_confirm(target)

func _process(delta: float) -> void:
	if not is_instance_valid(player) or not is_instance_valid(people) or people.walkers.is_empty() or player.options_open:
		return
	displayed = move_toward(displayed, float(total), maxf(150.0, absf(total-displayed)*7.0) * delta)
	if alert_time > 0.0:
		alert_time = maxf(0.0, alert_time-delta)
	if not player.locked:
		_reset()
	else:
		hint_time = maxf(0.0,hint_time-delta)
		_track(delta)
	overlay.queue_redraw()

func _confirm(npc: Dictionary) -> void:
	if player.options_open or scored.has(npc.serial) or not eligible(npc):
		return
	scored[npc.serial] = true
	alert = npc
	alert_points = value(npc)
	alert_time = 1.0
	total += alert_points
	alert_cue = Cue.SPECIAL if tomboy_mode or cheese_mode else (Cue.TRIPLE if _triple(npc) else int(npc.abdominales) + int(npc.piercing != ""))
	sound.stream = cues[alert_cue]
	sound.play()
	hint_time = 0.0
	_reset()

func _draw_overlay() -> void:
	if not player.locked or player.options_open:
		return
	var center := overlay.size * 0.5
	var green := Color("#54f58b")
	var dark := Color("#071019dd")
	overlay.draw_circle(center, 2.1, Color("#eafff1"))
	var font := ThemeDB.fallback_font
	var score := ("QUESITOS  %d" if cheese_mode else ("TOMBOYS  %d" if tomboy_mode else "PUNTOS  %d")) % roundi(displayed)
	var origin := Vector2(overlay.size.x - 254, 34)
	overlay.draw_string_outline(font, origin, score, HORIZONTAL_ALIGNMENT_RIGHT, 235, 25, 6, dark)
	overlay.draw_string(font, origin, score, HORIZONTAL_ALIGNMENT_RIGHT, 235, 25, green)
	if hint_time > 0.0:
		var tip := "Buscá los quesitos flotantes" if cheese_mode else ("Buscá mujeres de pelo corto (DLC)" if tomboy_mode else ("Apuntá al objetivo un instante" if player.touch_mode else "Mantené la mirada en el objetivo durante 1 segundo"))
		var at := Vector2(0,overlay.size.y-46)
		overlay.draw_string_outline(font,at,tip,HORIZONTAL_ALIGNMENT_CENTER,overlay.size.x,20,6,dark)
		overlay.draw_string(font,at,tip,HORIZONTAL_ALIGNMENT_CENTER,overlay.size.x,20,Color.WHITE)
	if marker_ready and not target.is_empty():
		var progress := clampf(held/hold_seconds, 0.0, 1.0)
		if tomboy_mode or cheese_mode:
			overlay.draw_rect(marker_box,dark,false,5.0)
			overlay.draw_rect(marker_box,green,false,2.0)
			var bar := Rect2(marker_box.position-Vector2(0,9),Vector2(marker_box.size.x,4))
			overlay.draw_rect(bar,dark)
			bar.size.x *= progress
			overlay.draw_rect(bar,green)
		else:
			_draw_belly_marker(progress,green,dark)
	if alert_time <= 0 or alert.is_empty():
		return
	_draw_alert(font,dark)

func _draw_belly_marker(progress: float, green: Color, dark: Color) -> void:
	overlay.draw_arc(marker,26,0,TAU,64,dark,7.0,true)
	if progress > 0:
		overlay.draw_arc(marker,26,-PI/2,-PI/2+TAU*progress,64,green,4.0,true)
	for x in [-1, 1]:
		for y in [-1, 1]:
			var corner := marker + Vector2(x*17,y*17)
			var bracket := PackedVector2Array([corner+Vector2(-x*9,0),corner,corner+Vector2(0,-y*9)])
			overlay.draw_polyline(bracket,dark,5.0,true)
			overlay.draw_polyline(bracket,green,2.5,true)

func _draw_alert(font: Font, dark: Color) -> void:
	var opacity := minf(1.0,alert_time*4.0)
	dark.a = opacity
	var at := Vector2(overlay.size.x - 95, 100)
	if cheese_mode or not Sight.faded(alert,player.camera.global_position):
		var head: Vector3 = alert.position+Vector3.UP*(0.40*Cheese.SIZE_SCALE) if cheese_mode else sight.head_position(alert)
		if player.camera.is_position_in_frustum(head):
			var screen: Vector2 = player.camera.unproject_position(head)
			var red := Color(1,0.16,0.17,opacity)
			# Anchor the actual dot, independent of font baseline and display scale.
			var dot := screen - Vector2(0,7)
			overlay.draw_circle(dot,5,dark,true,-1,true)
			overlay.draw_circle(dot,3,red,true,-1,true)
			overlay.draw_line(dot-Vector2(0,9),dot-Vector2(0,29),dark,10,true)
			overlay.draw_line(dot-Vector2(0,11),dot-Vector2(0,27),red,6,true)
			var offset := 84.0 if alert_cue != Cue.NORMAL else 55.0
			if dot.x + offset * 2 > overlay.size.x:
				offset = -offset
			at = (dot + Vector2(offset,-12)).clamp(Vector2(65,100),overlay.size - Vector2(65,24))
	_draw_points(font, at, dark, opacity)

func _draw_points(font: Font, at: Vector2, dark: Color, opacity: float) -> void:
	var bonus := "+%d" % alert_points
	var color := Color(0.33,1,0.53,opacity)
	var size := 23
	var scale := 1.0
	if alert_cue != Cue.NORMAL:
		var age := 1.0 - alert_time
		var pulse := sin(PI * minf(age / 0.28, 1.0))
		at.y -= 26.0 * (1.0 - pow(1.0 - age, 3))
		scale += 0.22 * pulse
		size = 34 if alert_cue == Cue.DOUBLE else 30
		color = Color(1.0,0.84,0.32,opacity)
		if alert_cue == Cue.TRIPLE:
			size = 39
			color = Color(0.43,1.0,0.96,opacity)
		# Short rays around the award leave the reticle clear.
		if age < 0.28:
			var glow := Color(color.r,color.g,color.b,0.9 * pulse)
			for i in 10:
				var dir := Vector2.from_angle(TAU * i / 10.0)
				var start := at + dir * Vector2(55,25) * (1.0 + age)
				overlay.draw_line(start, start + dir * 12.0 * pulse, glow, 3.0, true)
	overlay.draw_set_transform(at, 0.0, Vector2.ONE * scale)
	var baseline := Vector2(-55, size * 0.34)
	overlay.draw_string_outline(font,baseline,bonus,HORIZONTAL_ALIGNMENT_CENTER,110,size,5,dark)
	overlay.draw_string(font,baseline,bonus,HORIZONTAL_ALIGNMENT_CENTER,110,size,color)
	overlay.draw_set_transform(Vector2.ZERO)

# Render the rising notes into a single mono clip, once per application.
static func _chime(notes: Array) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.mix_rate = 22050
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	var frames := int((0.23 + 0.065 * (notes.size() - 1)) * stream.mix_rate)
	var bytes := PackedByteArray()
	bytes.resize(frames * 2)
	for i in frames:
		var t := float(i) / stream.mix_rate
		var sample := 0.0
		for j in notes.size():
			var age := t - 0.065 * j
			if age < 0 or age >= 0.23:
				continue
			var phase := TAU * float(notes[j]) * age
			var envelope := smoothstep(0.0, 0.008, age) * pow(1.0 - age / 0.23, 2)
			sample += envelope * (sin(phase) + 0.22 * sin(phase * 2.0))
		bytes.encode_s16(i * 2, roundi(13500 * sample))
	stream.data = bytes
	return stream

# Four synth notes resolve into a bright chord, rendered to one clip.
static func _rare_fanfare() -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.mix_rate = 22050
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	var frames := int(0.49 * stream.mix_rate)
	var bytes := PackedByteArray()
	bytes.resize(frames * 2)
	var notes := [523.25, 659.25, 783.99, 1046.5, 1318.51, 1567.98]
	var starts := [0.0, 0.067, 0.134, 0.201, 0.201, 0.201]
	for i in frames:
		var at := float(i) / stream.mix_rate
		var signal_value := 0.0
		for j in notes.size():
			var age: float = at - starts[j]
			if age < 0.0:
				continue
			var env := smoothstep(0.0, 0.008, age) * exp(-age * (15.5 if j < 3 else 9.5))
			var phase: float = TAU * notes[j] * age
			signal_value += env * (sin(phase) + 0.19 * sin(phase * 2.0) + 0.08 * sin(phase * 3.0)) * (1.0 if j < 3 else 0.65)
		var end_fade := 1.0 - smoothstep(0.37, 0.489, at)
		bytes.encode_s16(i*2, roundi(tanh(signal_value * 0.55) * 20300.0 * end_fade))
	stream.data = bytes
	return stream

static func _alert_sound() -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.mix_rate = 22050
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	var bytes := PackedByteArray()
	for i in 4000:
		var time := float(i)/22050.0
		var envelope := sin(PI*float(i)/4000.0)
		var sample := int(9000.0*envelope*(sin(TAU*(670.0*time+520.0*time*time))+0.3*sin(TAU*1340.0*time)))
		bytes.append(sample & 255)
		bytes.append((sample >> 8) & 255)
	stream.data = bytes
	return stream
