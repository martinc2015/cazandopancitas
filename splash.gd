extends CanvasLayer
var options: ColorRect
var choices: Array[Button] = []
var status: Label
var shade: ColorRect
var cross: Label
var bottom: Label

func _ready() -> void:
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
	for item in [["N U E V O   D I S T R I T O     /     0 1", 16, Color("#6cebf1")], ["CAZANDO PANCITAS", 48, Color("#f0f6f7")], ["Exploración urbana en primera persona", 20, Color("#a5bccb")], [("Clic para mirar y jugar" if OS.has_feature("web") else "Volvé a la ventana para retomar"), 24, Color("#ffd78a")], ["F2  ·  Opciones gráficas    /    WASD o flechas  ·  Ratón para mirar  ·  Shift para correr  ·  Esc para %s" % ("liberar el ratón" if OS.has_feature("web") else "salir del juego"), 15, Color("#bcd3df")]]:
		var label := Label.new()
		label.text = item[0]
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
	bottom.text = "DISTRITO 01    /    F2  Opciones gráficas    /    Esc para %s" % ("liberar el ratón" if OS.has_feature("web") else "salir del juego")
	bottom.add_theme_color_override("font_color", Color("#d3e5e9"))
	bottom.add_theme_constant_override("outline_size", 6)
	bottom.add_theme_color_override("font_outline_color", Color("#172330"))
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bottom)
	build_options()
	update_state(false)

func update_state(locked: bool) -> void:
	shade.visible = not locked
	cross.visible = locked
	bottom.visible = locked

func build_options() -> void:
	options = ColorRect.new()
	options.color = Color("#071019e8")
	options.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	options.hide()
	add_child(options)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	options.add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 18)
	center.add_child(box)
	var graphics = get_parent().graphics
	var platform := "WEB  /  WebGL 2.0" if graphics.web else "WINDOWS  /  " + RenderingServer.get_current_rendering_method().replace("forward_plus","Forward+").replace("gl_compatibility","Compatibility")
	option_label(box, platform, 16, Color("#6cebf1"))
	option_label(box, "Opciones gráficas", 36, Color.WHITE)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	var group := ButtonGroup.new()
	for i in 3:
		var button := Button.new()
		button.text = "%d   %s" % [i+1, graphics.LABELS[i]]
		button.custom_minimum_size = Vector2(146,52)
		button.toggle_mode = true
		button.button_group = group
		button.add_theme_color_override("font_pressed_color",Color("#6cebf1"))
		button.pressed.connect(select_level.bind(i))
		row.add_child(button)
		choices.append(button)
	status = option_label(box, "", 16, Color("#d3e5e9"))
	var resume := Button.new()
	resume.text = "Volver al juego   ·   F2"
	resume.custom_minimum_size.y = 46
	resume.pressed.connect(toggle_options)
	box.add_child(resume)

func option_label(parent: Control, text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label

func select_level(index: int) -> void:
	var graphics = get_parent().graphics
	graphics.apply(get_parent(), index)
	choices[index].button_pressed = true
	choices[index].grab_focus()
	status.text = "Perfil %s guardado" % graphics.LABELS[index] if graphics.save_level() == OK else "Aplicado solo para esta sesión"

func toggle_options() -> void:
	var city = get_parent()
	options.visible = not options.visible
	city.player.options_open = options.visible
	city.player.set_locked(not options.visible)
	update_state(city.player.locked)
	if options.visible:
		shade.hide()
		var index: int = city.graphics.level
		choices[index].button_pressed = true
		choices[index].grab_focus()
		status.text = "Perfil activo · %s" % city.graphics.LABELS[index]

func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode == KEY_F2 or (options.visible and event.keycode == KEY_ESCAPE):
		toggle_options()
	elif options.visible and event.keycode in [KEY_1,KEY_2,KEY_3]:
		select_level(event.keycode - KEY_1)
	else:
		return
	get_viewport().set_input_as_handled()
