extends Control
## The city auto-walks on touch devices; one finger owns the camera until release.
var look_delta := Vector2.ZERO
var look_id := -1
var learned := false

static func enabled() -> bool:
	if OS.has_feature("web"):
		return bool(JavaScriptBridge.eval("matchMedia('(pointer: coarse)').matches && navigator.maxTouchPoints > 0"))
	return OS.has_feature("android") or OS.has_feature("ios")

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(clear)
	visibility_changed.connect(clear)

func clear() -> void:
	look_id = -1
	look_delta = Vector2.ZERO
	queue_redraw()

func take_look() -> Vector2:
	var d := look_delta
	look_delta = Vector2.ZERO
	return d

func _input(event: InputEvent) -> void:
	if not visible or get_tree().paused:
		return
	if event is InputEventScreenTouch:
		if not event.pressed or event.canceled:
			if event.index == look_id:
				look_id = -1
		elif look_id == -1:
			look_id = event.index
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		if event.index == look_id:
			look_delta += event.relative * (720.0 / maxf(480.0, size.x))
			if not learned:
				learned = true
				queue_redraw()
		get_viewport().set_input_as_handled()

func _draw() -> void:
	if not learned:
		var font := ThemeDB.fallback_font
		var hint := "Arrastrá para mirar"
		var origin := Vector2(20, 53)
		draw_string_outline(font, origin, hint, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 22, 6, Color("#172330"))
		draw_string(font, origin, hint, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 22, Color.WHITE)
