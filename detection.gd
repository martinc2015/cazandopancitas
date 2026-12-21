extends CanvasLayer
## One target at a time. The crowd's nearby render list limits candidate work.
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

static func abdomen(npc: Dictionary) -> Vector3:
	var facing := Basis(Vector3.UP, float(npc.yaw)) * Vector3(0, 0, -1)
	var pos: Vector2 = npc.render_pos
	return Vector3(pos.x, float(npc.floor_y) + 1.12 * float(npc.tall), pos.y) + facing * (0.16 * float(npc.wide))

static func head_position(npc: Dictionary) -> Vector3:
	var pos: Vector2 = npc.render_pos
	return Vector3(pos.x, float(npc.floor_y) + 2.18 * float(npc.tall), pos.y)

func visible_candidate(npc: Dictionary, camera: Camera3D) -> bool:
	if not eligible(npc) or scored.has(npc.serial):
		return false
	var belly := abdomen(npc)
	var eye := camera.global_position
	if eye.distance_squared_to(belly) > max_distance * max_distance:
		return false
	var facing := Basis(Vector3.UP, float(npc.yaw)) * Vector3(0, 0, -1)
	if facing.dot((eye - belly).normalized()) < 0.35:
		return false
	if camera.is_position_behind(belly):
		return false
	var screen := camera.unproject_position(belly)
	var size := overlay.size
	if screen.x < 16 or screen.y < 16 or screen.x > size.x - 16 or screen.y > size.y - 16:
		return false
	if screen.distance_to(size * 0.5) > AIM_RADIUS_PX:
		return false
	var query := PhysicsRayQueryParameters3D.create(eye, belly)
	query.exclude = [player.get_rid()]
	if not player.get_world_3d().direct_space_state.intersect_ray(query).is_empty():
		return false
	return true

func _candidates() -> Array:
	var result: Array = []
	var here := Vector2(player.global_position.x, player.global_position.z)
	for npc in people.in_range:
		if eligible(npc) and not scored.has(npc.serial) and npc.render_pos.distance_squared_to(here) <= max_distance * max_distance:
			result.append(npc)
	return result

func _choose() -> Dictionary:
	var camera := player.camera as Camera3D
	var best: Dictionary = {}
	var best_error := INF
	for npc in _candidates():
		if not visible_candidate(npc, camera):
			continue
		var error := camera.unproject_position(abdomen(npc)).distance_squared_to(overlay.size * 0.5)
		if error < best_error:
			best = npc
			best_error = error
	return best

func _process(delta: float) -> void:
	if not is_instance_valid(player) or not is_instance_valid(people) or people.walkers.is_empty():
		return
	displayed = move_toward(displayed, float(total), maxf(150.0, absf(total-displayed)*7.0) * delta)
	if alert_time > 0.0:
		alert_time = maxf(0.0, alert_time-delta)
	if not player.locked or player.options_open:
		target = {}
		held = 0.0
		marker_ready = false
	else:
		sample_clock += delta
		if sample_clock >= SAMPLE_SECONDS:
			sample_clock = fmod(sample_clock, SAMPLE_SECONDS)
			var chosen := _choose()
			if chosen.is_empty() or (not target.is_empty() and chosen.serial != target.serial):
				held = 0.0
			target = chosen
		if not target.is_empty():
			if visible_candidate(target, player.camera):
				held += delta
				var next_pos: Vector2 = player.camera.unproject_position(abdomen(target))
				marker = marker.lerp(next_pos, minf(1.0, delta*18.0)) if marker_ready else next_pos
				marker_ready = true
				if held >= hold_seconds:
					_confirm(target)
			else:
				target = {}
				held = 0.0
				marker_ready = false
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
	target = {}
	held = 0.0
	marker_ready = false

func _draw_overlay() -> void:
	var center := overlay.size * 0.5
	var green := Color("#54f58b")
	overlay.draw_circle(center, 2.1, Color("#eafff1"))
	var font := ThemeDB.fallback_font
	var score := "PUNTOS  %d" % roundi(displayed)
	overlay.draw_string(font, Vector2(overlay.size.x - 254, 34), score, HORIZONTAL_ALIGNMENT_RIGHT, 235, 25, green)
	if marker_ready and not target.is_empty():
		var r := 19.0
		for x in [-1, 1]:
			for y in [-1, 1]:
				var corner := marker + Vector2(x*r, y*r)
				overlay.draw_line(corner, corner + Vector2(-x*10,0), green, 2.4)
				overlay.draw_line(corner, corner + Vector2(0,-y*10), green, 2.4)
		var progress := clampf(held/hold_seconds, 0.0, 1.0)
		overlay.draw_arc(marker, 26, -PI/2, -PI/2 + TAU*progress, 32, green, 3.0)
	if alert_time > 0 and not alert.is_empty():
		var head := head_position(alert)
		if not player.camera.is_position_behind(head):
			var screen: Vector2 = player.camera.unproject_position(head)
			var age := 1.0-alert_time
			var opacity := minf(1.0, alert_time*4.0)
			var bounce := sin(minf(1.0,age*6.0)*PI) * 14.0
			overlay.draw_string(font, screen+Vector2(-13,-22-bounce), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 48, Color(1,0.16,0.17,opacity))
			overlay.draw_string(font, screen+Vector2(-38,11-bounce), "+%d" % alert_points, HORIZONTAL_ALIGNMENT_LEFT, -1, 23, Color(0.33,1,0.53,opacity))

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
