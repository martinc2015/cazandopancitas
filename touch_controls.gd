extends Control
## The city auto-walks on touch devices; one finger owns the camera until release.
var look_delta := Vector2.ZERO
var look_id := -1
var learned := false
var fire_enabled := false
var fire_id := -1

func fire_box() -> Rect2:
	return Rect2(size-Vector2(152,126),Vector2(128,102))

func firing() -> bool:
	return fire_enabled and fire_id >= 0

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
	fire_id = -1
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
			if event.index == fire_id:
				fire_id = -1
				queue_redraw()
		elif fire_enabled and fire_id == -1 and fire_box().has_point(event.position):
			fire_id = event.index
			queue_redraw()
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
	if fire_enabled:
		var box := fire_box()
		draw_circle(box.get_center(),46,Color("#dd384aaf") if firing() else Color("#9b2836b8"))
		draw_arc(box.get_center(),46,0.0,TAU,40,Color("#fff2e5"),3.0,true)
		draw_string(ThemeDB.fallback_font,box.position+Vector2(11,59),"DISPARAR",HORIZONTAL_ALIGNMENT_CENTER,106,20,Color.WHITE)
	if not learned:
		var font := ThemeDB.fallback_font
		var hint := "Arrastrá para mirar"
		var origin := Vector2(20, 53)
		draw_string_outline(font, origin, hint, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 22, 6, Color("#172330"))
		draw_string(font, origin, hint, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 22, Color.WHITE)
