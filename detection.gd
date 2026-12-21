extends CanvasLayer
## One target at a time. The crowd's nearby render list limits candidate work.
const Sight := preload("res://pedestrian_sight.gd")
const HINT_PATH := "user://gaze_hint_seen"
const MAX_DISTANCE := 15.0
const HOLD_SECONDS := 1.0
const SAMPLE_SECONDS := 0.05
const AIM_RADIUS_PX := 90.0
const BASE_POINTS := 100
const FLAT_BONUS := 50
const ABS_BONUS := 100
const PIERCING_BONUS := 75
const TATTOO_BONUS := 75

var max_distance := MAX_DISTANCE
var hold_seconds := HOLD_SECONDS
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
var overlay: Control
var sound: AudioStreamPlayer

func setup(the_player: CharacterBody3D, the_people: Node3D) -> void:
	player = the_player
	people = the_people
	sight = Sight.new(people)
	ray.exclude = [player.get_rid()]
	ray.hit_from_inside = true
	hint_pending = DisplayServer.get_name() != "headless" and not FileAccess.file_exists(HINT_PATH)
	player.state_changed.connect(_control_changed)

func _control_changed(locked: bool) -> void:
	visible = locked
	if not locked:
		_reset()
	elif hint_pending:
		hint_pending = false
		hint_time = 5.0
		var file := FileAccess.open(HINT_PATH, FileAccess.WRITE)
		if file:
			file.store_8(1)

func _ready() -> void:
	overlay = Control.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.draw.connect(_draw_overlay)
	add_child(overlay)
	sound = AudioStreamPlayer.new()
	sound.stream = _alert_sound()
	sound.volume_db = -14.0
	add_child(sound)

static func eligible(npc: Dictionary) -> bool:
	return npc.adult and npc.presentation == "mujer" and npc.abdomen_expuesto and npc.pancita_visible

func value(npc: Dictionary) -> int:
	return points.base + (points.flat if npc.abdomen_plano else 0) + (points.abs if npc.abdominales else 0) + (points.piercing if npc.piercing != "" else 0) + (points.tattoo if npc.tatuaje != "" else 0)

func _project_visible(npc: Dictionary, camera: Camera3D) -> Vector2:
	if not eligible(npc) or scored.has(npc.serial):
		return Vector2.INF
	var eye := camera.global_position
	if Sight.faded(npc,eye):
		return Vector2.INF
	var belly := sight.abdomen(npc)
	if eye.distance_squared_to(belly) > max_distance * max_distance:
		return Vector2.INF
	var facing := Basis(Vector3.UP, float(npc.yaw)) * Vector3.FORWARD
	if facing.dot((eye - belly).normalized()) < 0.35 or not camera.is_position_in_frustum(belly):
		return Vector2.INF
	var screen := camera.unproject_position(belly)
	var error := screen.distance_squared_to(overlay.size * 0.5)
	if error > AIM_RADIUS_PX * AIM_RADIUS_PX:
		return Vector2.INF
	ray.from = eye
	ray.to = belly
	if not player.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
		return Vector2.INF
	if sight.blocked(eye,belly,npc.serial):
		return Vector2.INF
	return screen

func visible_candidate(npc: Dictionary, camera: Camera3D) -> bool:
	return _project_visible(npc,camera).is_finite()

func _choose() -> Dictionary:
	var best: Dictionary = {}
	var best_error := INF
	for npc in people.nearby:
		var screen := _project_visible(npc,player.camera)
		var error := screen.distance_squared_to(overlay.size * 0.5)
		if error < best_error:
			best = npc
			best_error = error
			marker = screen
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
		if not marker.is_finite():
			_reset()
			return
	held += delta
	if held >= hold_seconds:
		_confirm(target)

func _process(delta: float) -> void:
	if not is_instance_valid(player) or not is_instance_valid(people) or people.walkers.is_empty():
		return
	displayed = move_toward(displayed, float(total), maxf(150.0, absf(total-displayed)*7.0) * delta)
	if alert_time > 0.0:
		alert_time = maxf(0.0, alert_time-delta)
	if not player.locked or player.options_open:
		_reset()
	else:
		hint_time = maxf(0.0,hint_time-delta)
		_track(delta)
	overlay.queue_redraw()

func _confirm(npc: Dictionary) -> void:
	if scored.has(npc.serial):
		return
	scored[npc.serial] = true
	alert = npc
	alert_points = value(npc)
	alert_time = 1.0
	total += alert_points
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
	var score := "PUNTOS  %d" % roundi(displayed)
	var origin := Vector2(overlay.size.x - 254, 34)
	overlay.draw_string_outline(font, origin, score, HORIZONTAL_ALIGNMENT_RIGHT, 235, 25, 6, dark)
	overlay.draw_string(font, origin, score, HORIZONTAL_ALIGNMENT_RIGHT, 235, 25, green)
	if hint_time > 0.0:
		var tip := "Mantené la mirada en el objetivo durante 1 segundo"
		var at := Vector2(0,overlay.size.y-46)
		overlay.draw_string_outline(font,at,tip,HORIZONTAL_ALIGNMENT_CENTER,overlay.size.x,20,6,dark)
		overlay.draw_string(font,at,tip,HORIZONTAL_ALIGNMENT_CENTER,overlay.size.x,20,Color.WHITE)
	if marker_ready and not target.is_empty():
		var progress := clampf(held/hold_seconds, 0.0, 1.0)
		overlay.draw_arc(marker,26,0,TAU,64,dark,7.0,true)
		if progress > 0:
			overlay.draw_arc(marker,26,-PI/2,-PI/2+TAU*progress,64,green,4.0,true)
		for x in [-1, 1]:
			for y in [-1, 1]:
				var corner := marker + Vector2(x*17,y*17)
				var bracket := PackedVector2Array([corner+Vector2(-x*9,0),corner,corner+Vector2(0,-y*9)])
				overlay.draw_polyline(bracket,dark,5.0,true)
				overlay.draw_polyline(bracket,green,2.5,true)
	if alert_time > 0 and not alert.is_empty() and not Sight.faded(alert,player.camera.global_position):
		var head := sight.head_position(alert)
		if player.camera.is_position_in_frustum(head):
			var screen: Vector2 = player.camera.unproject_position(head)
			var opacity := minf(1.0,alert_time*4.0)
			var red := Color(1,0.16,0.17,opacity)
			dark.a = opacity
			# Anchor the actual dot, independent of font baseline and display scale.
			var dot := screen - Vector2(0,7)
			overlay.draw_circle(dot,5,dark,true,-1,true)
			overlay.draw_circle(dot,3,red,true,-1,true)
			overlay.draw_line(dot-Vector2(0,9),dot-Vector2(0,29),dark,10,true)
			overlay.draw_line(dot-Vector2(0,11),dot-Vector2(0,27),red,6,true)
			var bonus := "+%d" % alert_points
			var at := dot + Vector2(11,-4)
			overlay.draw_string_outline(font,at,bonus,HORIZONTAL_ALIGNMENT_LEFT,-1,23,5,dark)
			overlay.draw_string(font,at,bonus,HORIZONTAL_ALIGNMENT_LEFT,-1,23,Color(0.33,1,0.53,opacity))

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
