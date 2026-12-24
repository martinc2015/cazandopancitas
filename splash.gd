extends CanvasLayer
const Touch := preload("res://touch_controls.gd")
const Options := preload("res://graphics_options.gd")
const CONTROLS := "DISTRITO 01    /    F2  Opciones gráficas    /    Esc para pausar"
var options: Options
var from_pause := false
var pause_panel: CenterContainer
var resume: Button
var shade: ColorRect
var game_title: Label
var cross: Label
var bottom: Label
var touch: Touch

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 2
	shade = ColorRect.new()
	shade.color = Color("#071019d9")
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var cent := CenterContainer.new()
	cent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cent.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.add_child(cent)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 15)
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cent.add_child(stack)
	for item in [["N U E V O   D I S T R I T O     /     0 1", 16, Color("#6cebf1")], [("DLC3 · ACCIÓN" if get_parent().game_mode == "dlc3" else ("CAZANDO QUESITOS" if get_parent().game_mode == "dlc2" else ("CAZANDO TOMBOYS" if get_parent().tomboy_mode else "CAZANDO PANCITAS"))), 48, Color("#f0f6f7")], ["Exploración urbana en primera persona", 20, Color("#a5bccb")], [("Clic para mirar y jugar" if OS.has_feature("web") else "Volvé a la ventana para retomar"), 24, Color("#ffd78a")], ["F2  ·  Opciones gráficas    /    WASD o flechas  ·  Ratón para mirar  ·  Shift para correr / Ctrl o C para agacharte / Espacio para saltar  ·  Esc para pausar", 15, Color("#bcd3df")]]:
		var label := Label.new()
		label.text = item[0]
		if item[1] == 48:
			game_title = label
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_theme_font_size_override("font_size", item[1])
		label.add_theme_color_override("font_color", item[2])
		stack.add_child(label)
	cross = Label.new()
	cross.text = "·"
	cross.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cross.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cross.add_theme_font_size_override("font_size", 24)
	cross.add_theme_color_override("font_color", Color("#f8ffffff"))
	cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cross.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(cross)
	bottom = Label.new()
	bottom.position = Vector2(24.0, 21.0)
	bottom.text = CONTROLS
	bottom.add_theme_color_override("font_color", Color("#d3e5e9"))
	bottom.add_theme_constant_override("outline_size", 6)
	bottom.add_theme_color_override("font_outline_color", Color("#172330"))
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bottom)
	pause_panel = CenterContainer.new()
	pause_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(pause_panel)
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#0a0e17f5")
	style.set_corner_radius_all(14)
	style.set_content_margin_all(28)
	panel.add_theme_stylebox_override("panel", style)
	pause_panel.add_child(panel)
	var buttons := VBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	panel.add_child(buttons)
	var title := Label.new()
	title.text = "Pausa"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 32)
	buttons.add_child(title)
	resume = _button(buttons, "Continuar   ·   Esc", _resume)
	_button(buttons, "Configuración", _configure)
	_button(buttons, "Menú principal", _return_to_menu)
	pause_panel.hide()
	options = Options.new(get_parent().graphics)
	add_child(options)
	options.quality_changed.connect(func(index: int): get_parent().apply_quality(index))
	options.closed.connect(_close_options)
	if get_parent().player.touch_mode:
		touch = Touch.new()
		touch.name = "ControlesTactiles"
		touch.fire_enabled = get_parent().game_mode == "dlc3"
		add_child(touch)
		get_parent().player.touch_controls = touch
	update_state(false)

func _button(parent: Control, caption: String, callback: Callable) -> Button:
	var button := Button.new()
	button.name = caption
	button.text = caption
	button.custom_minimum_size = Vector2(300, 48)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(callback)
	parent.add_child(button)
	return button

func update_state(locked: bool) -> void:
	shade.visible = not locked and not get_tree().paused
	cross.visible = locked
	bottom.visible = locked and touch == null
	if touch:
		touch.visible = locked and not get_tree().paused
	bottom.text = (CONTROLS + "    /    Clic sostenido: disparar" if get_parent().game_mode == "dlc3" else CONTROLS) + ("    /    Clic para capturar el ratón" if locked and get_parent().player.web_free_look else "")

func _pause() -> void:
	var player = get_parent().player
	get_tree().paused = true
	player.options_open = true
	player.set_locked(false)
	shade.hide()
	pause_panel.show()
	resume.grab_focus()

func _resume() -> void:
	var player = get_parent().player
	pause_panel.hide()
	get_tree().paused = false
	player.options_open = false
	player.set_locked(true, true)
	update_state(player.locked)

func _configure() -> void:
	from_pause = pause_panel.visible
	if not from_pause:
		_pause()
	pause_panel.hide()
	options.open()

func _close_options() -> void:
	if from_pause:
		pause_panel.show()
		resume.grab_focus()
	else:
		_resume()

func _return_to_menu() -> void:
	var music := get_parent().get_parent().get_node_or_null("Musica") as AudioStreamPlayer
	if music:
		music.stop()
	get_tree().paused = false
	get_tree().change_scene_to_file("res://main_menu.tscn")

func _input(event: InputEvent) -> void:
	if touch != null or options.visible or not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode == KEY_F2:
		_configure()
	elif event.keycode == KEY_ESCAPE:
		if pause_panel.visible:
			_resume()
		elif get_parent().player.locked:
			_pause()
	else:
		return
	get_viewport().set_input_as_handled()
