extends CanvasLayer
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
	for item in [["N U E V O   D I S T R I T O     /     0 1", 16, Color("#6cebf1")], ["CAZANDO PANCITAS", 48, Color("#f0f6f7")], ["Exploración urbana en primera persona", 20, Color("#a5bccb")], [("Clic para mirar y jugar" if OS.has_feature("web") else "Volvé a la ventana para retomar"), 24, Color("#ffd78a")], ["WASD o flechas  ·  Ratón para mirar  ·  Shift para correr  ·  Esc para %s" % ("liberar el ratón" if OS.has_feature("web") else "salir del juego"), 15, Color("#bcd3df")]]:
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
	bottom.text = "DISTRITO 01    /    Esc para %s" % ("liberar el ratón" if OS.has_feature("web") else "salir del juego")
	bottom.add_theme_color_override("font_color", Color("#d3e5e9"))
	bottom.add_theme_constant_override("outline_size", 6)
	bottom.add_theme_color_override("font_outline_color", Color("#172330"))
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bottom)
	update_state(false)

func update_state(locked: bool) -> void:
	shade.visible = not locked
	cross.visible = locked
	bottom.visible = locked
