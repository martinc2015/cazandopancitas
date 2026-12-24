extends Node2D
## Cached, fictional arcade prop silhouette. No real weapon model.
const INK := Color("#101217")
const METAL := Color("#343b41")
const EDGE := Color("#7c858a")
const DARK := Color("#20262b")
const AMBER := Color("#e5ba75")
var detail := 0

func set_detail(value: int) -> void:
	if detail != value:
		detail = value
		queue_redraw()

func _panel(points: PackedVector2Array, color: Color, edge := 2.0) -> void:
	draw_colored_polygon(points,color)
	if edge > 0.0:
		points.append(points[0])
		draw_polyline(points,INK,edge,true)

func _draw() -> void:
	# Long, matte charcoal silhouette, with bright edges separating the faces.
	_panel([Vector2(-13,-4),Vector2(13,-4),Vector2(23,15),Vector2(57,91),Vector2(23,99),Vector2(-17,23)],DARK,4)
	_panel([Vector2(-7,0),Vector2(8,0),Vector2(17,14),Vector2(44,84),Vector2(18,78)],METAL,0)
	draw_line(Vector2(5,4),Vector2(36,77),EDGE,3,true)
	_panel([Vector2(-20,58),Vector2(23,38),Vector2(48,44),Vector2(91,118),Vector2(22,143),Vector2(-29,91)],METAL,4)
	_panel([Vector2(-19,58),Vector2(23,38),Vector2(48,44),Vector2(29,66),Vector2(-21,82)],EDGE,1)
	for i in 4:
		var k := Vector2(7*i,10*i)
		draw_line(Vector2(-13,86)+k,Vector2(16,73)+k,INK,6,true)
	# The main prop and graphic lower grip form a recognisable automatic arcade silhouette.
	_panel([Vector2(-28,97),Vector2(31,66),Vector2(70,78),Vector2(96,113),Vector2(159,195),Vector2(-44,215)],DARK,5)
	_panel([Vector2(-26,97),Vector2(31,66),Vector2(70,78),Vector2(82,98),Vector2(26,108),Vector2(-29,121)],Color("#677175"),2)
	_panel([Vector2(71,103),Vector2(98,117),Vector2(170,201),Vector2(121,213),Vector2(67,145)],Color("#151b20"),4)
	_panel([Vector2(-16,113),Vector2(40,94),Vector2(81,107),Vector2(117,164),Vector2(87,199),Vector2(-42,211)],METAL,4)
	_panel([Vector2(-10,122),Vector2(36,110),Vector2(72,117),Vector2(96,150),Vector2(-17,163)],Color("#424b50"),2)
	_panel([Vector2(-25,149),Vector2(-43,211),Vector2(1,214),Vector2(27,166)],Color("#171e22"),4)
	_panel([Vector2(54,156),Vector2(108,146),Vector2(150,212),Vector2(90,230)],Color("#252b30"),4)
	draw_line(Vector2(63,161),Vector2(94,218),EDGE,2,true)
	# A small fictional counter plate; the actual ammunition is infinite.
	_panel([Vector2(8,126),Vector2(52,116),Vector2(67,135),Vector2(17,149)],INK,2)
	var symbol := PackedVector2Array()
	for i in 33:
		var a := i*TAU/32.0
		symbol.append(Vector2(36+18*sin(a),133+7*sin(2*a)-4*sin(a)))
	draw_polyline(symbol,AMBER,2.6,true)
	if detail >= 2:
		draw_polyline([Vector2(-28,177),Vector2(-14,151),Vector2(-7,149)],EDGE,1.8,true)
		draw_polyline([Vector2(82,108),Vector2(99,120),Vector2(119,149)],EDGE,1.7,true)
		for i in 3:
			var offset := Vector2(i*12,-i*3)
			draw_circle(Vector2(2,117)+offset,2,Color("#b7bfc0"))
	if detail == 3:
		for i in 5:
			var k := Vector2(i*4,i*7)
			draw_line(Vector2(82,161)+k,Vector2(100,155)+k,Color("#4a5256"),1.4,true)
		draw_line(Vector2(-8,52),Vector2(18,95),Color("#b0b7ba"),1.3,true)
