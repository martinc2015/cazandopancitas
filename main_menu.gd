extends Control

const COVER := preload("res://assets/portada/portada2.png")

const Touch := preload("res://touch_controls.gd")
const Options := preload("res://graphics_options.gd")
var graphics := preload("res://graphics.gd").new()
var options := Options.new(graphics)
var starting := false
var cover_view: TextureRect
var play: Button
var footer: Label

func _set_game_title(mode: String) -> void:
	match mode:
		"dlc3": get_window().title = "DLC3 · Acción"
		"dlc2": get_window().title = "Cazando Quesitos"
		"dlc": get_window().title = "Cazando Tomboys"
		_: get_window().title = str(ProjectSettings.get_setting("application/config/name"))
	if OS.has_feature("web"):
		JavaScriptBridge.get_interface("window").call("cazandoSetMode", mode)

func _ready() -> void:
	_set_game_title("original")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if OS.has_feature("web") and Touch.enabled():
		Engine.max_fps = 60
		get_window().content_scale_size = Vector2i(720, 640)
		get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	var backdrop := ColorRect.new()
	backdrop.color = Color("#0a0e17")
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	cover_view = TextureRect.new()
	cover_view.name = "ImagenPortada"
	cover_view.texture = COVER
	cover_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	cover_view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	cover_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(cover_view)
	cover_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cover_view.offset_left = 24
	cover_view.offset_right = -24
	cover_view.offset_top = 18
	cover_view.offset_bottom = -184

	var web := OS.has_feature("web")
	play = _button("Jugar", -112 if web else 0, true)
	var settings := _button("Configuración", 112 if web else -224)
	settings.pressed.connect(options.open)
	if not web:
		_button("Salir", 224).pressed.connect(get_tree().quit)
	# DLCs share the second row underneath Jugar and settings.
	for child in get_children():
		if child is Button:
			child.offset_top -= 58
			child.offset_bottom -= 58
	var dlc := _button("DLC", -224, true)
	dlc.pressed.connect(_start_game.bind("dlc"))
	var dlc2 := _button("DLC2", 0, true)
	dlc2.pressed.connect(_start_game.bind("dlc2"))
	var dlc3 := _button("DLC3", 224, true)
	dlc3.pressed.connect(_start_game.bind("dlc3"))
	play.pressed.connect(_start_game.bind("original"))
	play.grab_focus()

	footer = Label.new()
	footer.name = "DatosVersion"
	footer.text = _build_caption()
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	footer.add_theme_font_size_override("font_size", 17)
	footer.add_theme_color_override("font_color", Color("#9caec4"))
	add_child(footer)
	footer.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	footer.offset_top = -38
	footer.offset_bottom = -10

	graphics.level = graphics.read_level()
	add_child(options)
	options.visibility_changed.connect(_update_buttons)
	options.closed.connect(play.grab_focus)
	if web:
		JavaScriptBridge.get_interface("window").call("cazandoLoadStage", "portada")

func _update_buttons() -> void:
	for child in get_children():
		if child is Button:
			child.disabled = options.visible

func _button(caption: String, x: int, primary := false) -> Button:
	var button := Button.new()
	button.name = caption
	button.text = caption
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size", 26 if primary else 21)
	for item in [["normal", "#17684b"], ["hover", "#20865f"], ["pressed", "#12533d"]]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color(item[1]) if primary else Color(item[1]).lerp(Color("#263349"), .76)
		style.set_corner_radius_all(10)
		button.add_theme_stylebox_override(item[0], style)
	add_child(button)
	button.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	button.offset_left = x - 104
	button.offset_right = x + 104
	button.offset_top = -107
	button.offset_bottom = -53
	return button

func _input(event: InputEvent) -> void:
	if starting or options.visible or not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode == KEY_F2:
		options.open()
	else:
		return
	get_viewport().set_input_as_handled()

func _build_caption() -> String:
	const BUILD := "res://build_info.json"
	if FileAccess.file_exists(BUILD):
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(BUILD))
		if data is Dictionary and data.has_all(["version", "date", "author"]):
			return "v%s   •   %s   •   %s" % [data.version, data.date, data.author]
	return "Versión de desarrollo · datos de commit no disponibles"

func _start_game(mode := "original") -> void:
	if starting:
		return
	starting = true
	_set_game_title(mode)
	if OS.has_feature("web"):
		if Touch.enabled():
			JavaScriptBridge.get_interface("window").call("cazandoMusic", "start")
		else:
			# Request pointer lock during the gesture, before loading the district.
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		if not ResourceLoader.exists("res://assets/peatones/humano_00_cerca.res"):
			var browser := JavaScriptBridge.get_interface("window")
			var state: Variant = browser.call("cazandoDistrict", "play")
			while state == "loading":
				await get_tree().process_frame
				state = browser.call("cazandoDistrict", "state")
			if state != "ready" or not ProjectSettings.load_resource_pack("/tmp/sano-district.pck", false):
				browser.call("cazandoMusic", "stop")
				browser.call("cazandoDistrict", "error")
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
				starting = false
				return
	var tree := get_tree()
	var session := (load("res://game_session.tscn") as PackedScene).instantiate()
	session.get_node("Distrito").game_mode = mode
	session.get_node("Distrito").tomboy_mode = mode == "dlc"
	var error := tree.change_scene_to_node(session)
	if error != OK:
		session.free()
		if OS.has_feature("web") and Touch.enabled():
			JavaScriptBridge.get_interface("window").call("cazandoMusic", "stop")
		starting = false
		_set_game_title("original")
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		push_error("No se pudo abrir el distrito: %s" % error_string(error))
		return
