extends ColorRect

const Graphics := preload("res://graphics.gd")
signal quality_changed(index: int)
signal closed
var choices: Array[Button] = []
var status: Label
var automatic: Button
var graphics: Graphics

func _init(settings: Graphics) -> void:
	graphics = settings
	name = "OpcionesGraficas"
	color = Color("#071019f5")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 18)
	center.add_child(box)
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
	automatic = Button.new()
	automatic.text = "Auto"
	automatic.custom_minimum_size = Vector2(116,52)
	automatic.toggle_mode = true
	automatic.button_group = group
	automatic.pressed.connect(select_auto)
	row.add_child(automatic)
	status = option_label(box, "", 16, Color("#d3e5e9"))
	var resume := Button.new()
	resume.text = "Volver   ·   Esc"
	resume.custom_minimum_size.y = 46
	resume.pressed.connect(close)
	box.add_child(resume)
	# Keep keyboard navigation inside the visible panel.
	resume.focus_next = resume.get_path_to(choices[0])
	choices[0].focus_previous = choices[0].get_path_to(resume)

func option_label(parent: Control, text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label

func select_auto() -> void:
	graphics.enable_auto()
	quality_changed.emit(graphics.level)
	automatic.button_pressed = true
	status.text = "Auto: " + graphics.effective_label()

func select_level(index: int) -> void:
	if graphics.touch_web:
		graphics.mobile_auto = false
		graphics.mobile_economy = false
	else:
		graphics.desktop_auto = false
	graphics.level = index
	quality_changed.emit(index)
	choices[index].button_pressed = true
	choices[index].grab_focus()
	status.text = "Perfil %s guardado" % graphics.LABELS[index] if graphics.save_level() == OK else "Aplicado solo para esta sesión"

func open() -> void:
	show()
	if automatic and graphics.is_auto():
		automatic.button_pressed = true
		automatic.grab_focus()
		status.text = "Auto: " + graphics.effective_label()
		return
	choices[graphics.level].button_pressed = true
	choices[graphics.level].grab_focus()
	status.text = "Perfil activo · %s" % graphics.LABELS[graphics.level]

func close() -> void:
	hide()
	closed.emit()

func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close()
		return
	elif event.keycode in [KEY_1, KEY_2, KEY_3]:
		select_level(event.keycode - KEY_1)
	else:
		return
	get_viewport().set_input_as_handled()
