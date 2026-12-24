extends Node2D
## Cached canvas commands. The origin is the emitter, so the flash and the
## moving shell stay aligned at every aspect ratio.
const INK := Color("#0a1124")
const LIGHT := Color("#91ffff")
const TEAL := Color("#08cbd9")
const ORANGE := Color("#ff883d")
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
	# Ceramic emitter collar and glowing induction bands.
	_panel([Vector2(-23,25),Vector2(-21,4),Vector2(-12,-5),Vector2(12,-5),
		Vector2(24,3),Vector2(44,25),Vector2(33,50),Vector2(-18,50)],Color("#334667"),4)
	for i in 3:
		var v := Vector2(4*i,8*i)
		draw_polyline([Vector2(-19,14)+v,Vector2(-10,5)+v,Vector2(13,5)+v,
			Vector2(26,14)+v],TEAL,5,true)
		draw_line(Vector2(-10,4)+v,Vector2(12,4)+v,LIGHT,2,true)
	# Rear housing, shadow face and two flared fins.
	_panel([Vector2(-32,40),Vector2(-15,24),Vector2(39,24),Vector2(72,43),
		Vector2(182,210),Vector2(-55,210)],Color("#19263d"),5)
	_panel([Vector2(-42,89),Vector2(-37,40),Vector2(-22,27),Vector2(-8,27),
		Vector2(-17,96),Vector2(-43,134)],Color("#86a0b6"),3)
	_panel([Vector2(-37,42),Vector2(-22,27),Vector2(-8,27),Vector2(-20,42)],Color("#eff9ff"),0)
	_panel([Vector2(42,26),Vector2(60,30),Vector2(87,47),Vector2(184,172),
		Vector2(147,172)],Color("#587395"),4)
	_panel([Vector2(42,26),Vector2(60,30),Vector2(87,47),Vector2(67,46)],Color("#bccfe3"),0)
	draw_line(Vector2(69,54),Vector2(132,134),ORANGE,7,true)
	# Recessed energy channel between the fins.
	_panel([Vector2(-6,32),Vector2(35,32),Vector2(82,87),Vector2(-13,87)],Color("#425774"))
	_panel([Vector2(3,36),Vector2(28,36),Vector2(55,76),Vector2(5,76)],INK)
	for i in 4:
		var d := float(i)*9.0
		draw_line(Vector2(8+d*0.15,42+d),Vector2(27+d*0.66,42+d),LIGHT if i<2 else TEAL,4,true)
	# Faceted ivory shell wraps around the backlit infinity display.
	_panel([Vector2(-54,140),Vector2(-32,98),Vector2(-8,76),Vector2(76,76),
		Vector2(113,97),Vector2(191,201),Vector2(-58,201)],Color("#8098b4"),4)
	_panel([Vector2(-32,98),Vector2(-8,76),Vector2(76,76),Vector2(113,97),
		Vector2(83,103),Vector2(-9,103)],Color("#e0edf5"))
	draw_line(Vector2(-6,80),Vector2(74,80),Color.WHITE,3,true)
	_panel([Vector2(112,100),Vector2(190,200),Vector2(132,200),Vector2(86,105)],Color("#3d506f"))
	_panel([Vector2(-16,90),Vector2(75,90),Vector2(110,117),Vector2(149,206),
		Vector2(-44,206),Vector2(-35,115)],Color("#283950"),4)
	_panel([Vector2(-6,100),Vector2(70,100),Vector2(92,118),Vector2(101,148),
		Vector2(-18,148),Vector2(-18,117)],INK)
	draw_polyline([Vector2(-13,127),Vector2(-13,117),Vector2(-4,105),
		Vector2(68,105),Vector2(84,118)],TEAL,2,true)
	var symbol := PackedVector2Array()
	for i in 49:
		var a := i*TAU/48.0
		symbol.append(Vector2(36+21*sin(a),126+9*sin(2*a)))
	draw_polyline(symbol,Color("#0f687e"),9,true)
	draw_polyline(symbol,LIGHT,4,true)
	for i in 3:
		var offset := Vector2(i*6,i*12)
		draw_line(Vector2(116,122)+offset,Vector2(122,118)+offset,INK,6,true)
	draw_line(Vector2(-37,112),Vector2(-50,157),ORANGE,7,true)
	if detail >= 2:
		# Small inlaid lines and a soft perimeter glint in the desktop tiers.
		draw_polyline([Vector2(-41,137),Vector2(-24,106),Vector2(-13,101)],Color("#cfdee9"),2,true)
		draw_polyline([Vector2(89,101),Vector2(107,117),Vector2(134,176)],Color("#9bb6cf"),2,true)
		draw_line(Vector2(-28,144),Vector2(-35,173),Color("#e4b077"),1.5,true)
	if detail == 3:
		for i in 3:
			var v := Vector2(i*3,i*6)
			draw_line(Vector2(13,153)+v,Vector2(80,153)+v,Color("#7f9db3"),1.0,true)
		draw_line(Vector2(116,108),Vector2(143,145),Color("#759aaf"),2,true)
