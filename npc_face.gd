extends RefCounted
## Original parametric adult head geometry, appended to the existing shared NPC surface.
## All pieces use the crowd's UV-packed RGB and static body tag (UV2.x = 0).
## Hair and anatomy share the same material / mesh, so they do not add draw calls.

static func append_head(s: SurfaceTool, style: int, skin: Color, hair: Color, cut: String, kind: String, far_lod: bool = false) -> void:
	var female: bool = kind in ["tank","crop","sport","dress","blouse","denim"]
	var broad: float = 0.95 if female else 1.0
	broad += 0.016 * float((style % 3) - 1)
	var jaw: float = 0.89 if female else 1.04
	var nose: float = 0.9 + float(style % 4) * 0.075
	var rings: Array = [
		[1.522,.040*broad*jaw,.047,-.008],[1.538,.055*broad*jaw,.060,-.013],
		[1.554,.071*broad*jaw,.073,-.014],[1.573,.080*broad,.080,-.012],
		[1.592,.087*broad,.085,-.010],[1.612,.090*broad,.087,-.009],
		[1.631,.092*broad,.087,-.008],[1.650,.093*broad,.088,-.008],
		[1.669,.091*broad,.085,-.004],[1.688,.089*broad,.081,.001],
		[1.711,.082*broad,.074,.004],[1.733,.068*broad,.062,.007],
		[1.750,.045*broad,.043,.008],[1.762,.002,.002,.009]]
	if far_lod:
		rings = [rings[0],rings[2],rings[4],rings[7],rings[9],rings[11],rings[13]]
	_head(s, rings, skin, nose, 22 if not far_lod else 12)
	# Nose tip, nostril wings, and shallow chin contours are contiguous with the sculpted face.
	_oval(s,Vector3(0,1.616,-.113-(nose-1.0)*.016),Vector3(.013*nose,.013,.012),skin.lightened(.025),4,9)
	for sign_x in [-1.0,1.0]:
		var side: float = float(sign_x)
		_oval(s,Vector3(side*.011*nose,1.607,-.106),Vector3(.009,.006,.008),skin.darkened(.045),3,8)
		if not far_lod:
			_oval(s,Vector3(side*.011*nose,1.602,-.111),Vector3(.004,.002,.002),skin.darkened(.53),3,6)
		_ear(s,side,broad,skin,far_lod)
		_eye(s,side,style,broad,skin,hair,female,far_lod)
	_mouth(s,style,skin,female,far_lod)
	if cut == "beard" or style == 11:
		_beard(s,hair,skin,broad,style == 11,far_lod)
	_hair(s,style,skin,hair,cut,broad,far_lod)
	if style == 11 and not far_lod:
		_glasses(s,broad)

static func _tint(s: SurfaceTool, tint: Color, fabric: float = 0.0) -> void:
	s.set_uv(Vector2(tint.r,tint.g))
	s.set_uv2(Vector2(0.0,fabric*2.0+tint.b))

static func _tri(s: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color_a: Color, color_b: Color, color_c: Color, fabric: float = 0.0) -> void:
	_tint(s,color_a,fabric); s.add_vertex(a)
	_tint(s,color_b,fabric); s.add_vertex(b)
	_tint(s,color_c,fabric); s.add_vertex(c)

static func _bell(x: float, y: float, cx: float, cy: float, sx: float, sy: float) -> float:
	var u := (x-cx)/sx
	var v := (y-cy)/sy
	return exp(-0.5*(u*u+v*v))

static func _head_point(r: Array, n: int, count: int, nose: float) -> Vector3:
	var angle: float = TAU*float(n)/float(count)
	var x: float = cos(angle)*float(r[1])
	var y: float = r[0]
	var z: float = float(r[3])+sin(angle)*float(r[2])
	var front := maxf(0.0,-sin(angle))
	# Nose bridge, cheekbone and jaw volumes, with physically recessed eye sockets.
	var sculpt := .015*nose*_bell(x,y,0,1.635,.015,.026)
	sculpt += .008*_bell(absf(x),y,.052,1.617,.026,.017)
	sculpt += .004*_bell(x,y,0,1.580,.032,.015)
	sculpt -= .006*_bell(absf(x),y,.036,1.648,.017,.009)
	z -= sculpt*front*front
	return Vector3(x,y,z)

static func _skin_tone(p: Vector3, skin: Color) -> Color:
	var cheek := _bell(absf(p.x),p.y,.055,1.613,.022,.016)
	var sockets := _bell(absf(p.x),p.y,.039,1.649,.018,.011)
	var front := clampf((-p.z-.01)*12.0,0.0,1.0)
	var warm := skin.lerp(Color(skin.r*1.03,skin.g*.89,skin.b*.85),cheek*.28*front)
	return warm.darkened(sockets*.09*front)

static func _head(s: SurfaceTool, rings: Array, skin: Color, nose: float, segments: int) -> void:
	for j in range(rings.size()-1):
		for n in range(segments):
			var a := _head_point(rings[j],n,segments,nose)
			var b := _head_point(rings[j],n+1,segments,nose)
			var c := _head_point(rings[j+1],n+1,segments,nose)
			var d := _head_point(rings[j+1],n,segments,nose)
			_tri(s,a,b,d,_skin_tone(a,skin),_skin_tone(b,skin),_skin_tone(d,skin))
			_tri(s,b,c,d,_skin_tone(b,skin),_skin_tone(c,skin),_skin_tone(d,skin))
	# Chin and crown are closed; neck intersects the chin base.
	for n in range(segments):
		var a := _head_point(rings[0],n,segments,nose)
		var b := _head_point(rings[0],n+1,segments,nose)
		_tri(s,Vector3(0,float(rings[0][0]),float(rings[0][3])),b,a,skin,skin,skin)
		var c := _head_point(rings[-1],n,segments,nose)
		var d := _head_point(rings[-1],n+1,segments,nose)
		_tri(s,Vector3(0,float(rings[-1][0]),float(rings[-1][3])),c,d,skin,skin,skin)

static func _rings_point(center: Vector3, axes: Vector3, row: int, rows: int, col: int, cols: int) -> Vector3:
	var v := -PI*.5+PI*float(row)/float(rows)
	var angle := TAU*float(col)/float(cols)
	var r := maxf(.001,cos(v))
	return center+Vector3(axes.x*cos(angle)*r,axes.y*sin(v),axes.z*sin(angle)*r)

static func _oval(s: SurfaceTool, center: Vector3, axes: Vector3, tint: Color, rows: int, cols: int, fabric: float = 0.0) -> void:
	_tint(s,tint,fabric)
	for j in range(rows):
		for n in range(cols):
			var a := _rings_point(center,axes,j,rows,n,cols)
			var b := _rings_point(center,axes,j,rows,n+1,cols)
			var c := _rings_point(center,axes,j+1,rows,n+1,cols)
			var d := _rings_point(center,axes,j+1,rows,n,cols)
			s.add_vertex(a); s.add_vertex(b); s.add_vertex(d)
			s.add_vertex(b); s.add_vertex(c); s.add_vertex(d)

# A narrow swept ellipsoid tube following a line in the face plane; optional varying thickness.
static func _stroke(s: SurfaceTool, points: Array[Vector3], widths: PackedFloat32Array, depth: float, tint: Color, segments: int = 6, fabric: float = 0.0) -> void:
	_tint(s,tint,fabric)
	for i in range(points.size()-1):
		for n in range(segments):
			var a := _stroke_point(points,widths,depth,i,n,segments)
			var b := _stroke_point(points,widths,depth,i,n+1,segments)
			var c := _stroke_point(points,widths,depth,i+1,n+1,segments)
			var d := _stroke_point(points,widths,depth,i+1,n,segments)
			# Stroke rings use a side vector perpendicular to the path.
			s.add_vertex(a); s.add_vertex(b); s.add_vertex(d)
			s.add_vertex(b); s.add_vertex(c); s.add_vertex(d)

static func _stroke_point(points: Array[Vector3], widths: PackedFloat32Array, depth: float, i: int, n: int, segments: int) -> Vector3:
	var tangent: Vector3 = points[mini(i+1,points.size()-1)]-points[maxi(i-1,0)]
	var side := Vector3(tangent.y,-tangent.x,0).normalized()
	var angle := TAU*float(n)/float(segments)
	return points[i]+side*cos(angle)*widths[i]+Vector3(0,0,sin(angle)*depth)

static func _ear(s: SurfaceTool, side: float, broad: float, skin: Color, far_lod: bool) -> void:
	_oval(s,Vector3(side*.091*broad,1.623,-.001),Vector3(.018,.027,.018),skin,5,9)
	if not far_lod:
		_oval(s,Vector3(side*.102*broad,1.623,-.011),Vector3(.008,.016,.009),skin.darkened(.20),4,7)
		_oval(s,Vector3(side*.103*broad,1.610,-.014),Vector3(.009,.010,.007),skin.lightened(.03),4,7)
		_oval(s,Vector3(side*.096*broad,1.622,-.020),Vector3(.006,.006,.008),skin,3,7)

static func _eye(s: SurfaceTool, side: float, style: int, broad: float, skin: Color, hair: Color, female: bool, far_lod: bool) -> void:
	var cx := side*.035*broad
	var cy := 1.647+(float(style%3)-1.0)*.0014
	var half := .0168*broad
	var h_up := .0051 if female else .0044
	var h_down := .0043
	var tilt := side*(.04 if style % 3 != 1 else -.028)
	var surface_z := -.100
	var white := skin.lerp(Color("#d9cdbd"),.70)
	var perimeter: Array[Vector3] = []
	for i in range(13):
		var a := TAU*float(i)/12.0
		var x := cos(a)*half
		var y := sin(a)*(h_up if sin(a)>0.0 else h_down)
		var z := surface_z+.010*pow(cos(a),2.0)
		perimeter.append(Vector3(cx+x,cy+y+x*tilt,z))
	for i in range(12):
		_tri(s,Vector3(cx,cy,surface_z-.002),perimeter[i],perimeter[i+1],white,white,white)
	# Subdued iris variation, not unnaturally white or staring eyes.
	var iris: Color = [Color("#624b31"),Color("#536252"),Color("#555b68"),Color("#443025")][style%4]
	_oval(s,Vector3(cx+side*.0008,cy-.0001,-.1025),Vector3(.0047,.0047,.0014),iris,4,10)
	_oval(s,Vector3(cx+side*.0008,cy-.0001,-.104),Vector3(.0021,.0028,.0009),Color("#171412"),3,8)
	if not far_lod:
		_oval(s,Vector3(cx-.0015,cy+.0019,-.1048),Vector3(.0009,.0011,.0006),Color("#d3c8b7"),3,6)
		var upper: Array[Vector3] = []
		var lower: Array[Vector3] = []
		for k in range(7):
			upper.append(perimeter[k])
			lower.append(perimeter[k+6])
		_stroke(s,upper,PackedFloat32Array([.0007,.0019,.0022,.0020,.0018,.0015,.0005]),.0017,skin.darkened(.31 if female else .21))
		_stroke(s,lower,PackedFloat32Array([.0004,.0011,.0014,.0015,.0013,.0008,.0004]),.0014,skin.darkened(.09))
		var crease: Array[Vector3] = [Vector3(cx-half*.87,cy+.006,-.094),Vector3(cx,cy+.009,-.099),Vector3(cx+half*.79,cy+.007,-.094)]
		_stroke(s,crease,PackedFloat32Array([.0003,.0007,.0003]),.0006,skin.darkened(.14))
	# Tapered individual arched brow, independent of eyelid shape.
	var brow: Array[Vector3] = [Vector3(cx-half,cy+.016,-.089),Vector3(cx-half*.55,cy+.020,-.093),Vector3(cx,cy+.021,-.095),Vector3(cx+half*.51,cy+.018,-.092),Vector3(cx+half,cy+.012,-.087)]
	_stroke(s,brow,PackedFloat32Array([.0005,.0023,.0025,.0018,.0003]),.0015,hair.darkened(.11 if female else .03))

static func _mouth(s: SurfaceTool, style: int, skin: Color, female: bool, far_lod: bool) -> void:
	var w := .0195 if female else .022
	var y := 1.577+float(style%3)*.0009
	var shade := skin.lerp(Color("#995a54"),.23 if female else .13)
	var seam: Array[Vector3] = [Vector3(-w,y+.002,-.086),Vector3(-w*.49,y,-.095),Vector3(0,y-.001,-.098),Vector3(w*.51,y,-.095),Vector3(w,y+.001,-.086)]
	var lip: Array[Vector3] = [Vector3(-w,y+.002,-.087),Vector3(-w*.54,y+.003,-.095),Vector3(-w*.16,y+.005,-.098),Vector3(0,y+.0034,-.099),Vector3(w*.16,y+.005,-.098),Vector3(w*.57,y+.003,-.095),Vector3(w,y+.001,-.087)]
	_stroke(s,lip,PackedFloat32Array([.0005,.0022,.0024,.0018,.0024,.0022,.0005]),.0022,shade)
	var lower: Array[Vector3] = [Vector3(-w,y+.001,-.087),Vector3(-w*.52,y-.004,-.096),Vector3(0,y-.0044,-.099),Vector3(w*.53,y-.004,-.096),Vector3(w,y+.001,-.087)]
	_stroke(s,lower,PackedFloat32Array([.0004,.0022,.0032,.0022,.0004]),.002,shade.lightened(.06))
	_stroke(s,seam,PackedFloat32Array([.0004,.0008,.0009,.0008,.0004]),.0014,shade.darkened(.43))
	if not far_lod:
		var philtrum: Array[Vector3] = [Vector3(-.006,1.589,-.095),Vector3(0,1.586,-.096),Vector3(.006,1.589,-.095)]
		_stroke(s,philtrum,PackedFloat32Array([.0004,.0007,.0004]),.0006,skin.darkened(.055))

static func _beard(s: SurfaceTool, hair: Color, skin: Color, broad: float, grey: bool, far_lod: bool) -> void:
	var col := skin.lerp(hair,.77)
	# Beard along jaw and sideburns, leaving lips exposed.
	_oval(s,Vector3(0,1.548,-.040),Vector3(.070*broad,.028,.043),col,4,12,4.0)
	for sign_x in [-1.0,1.0]:
		var side: float = float(sign_x)
		var line: Array[Vector3] = [Vector3(side*.081*broad,1.631,-.038),Vector3(side*.077*broad,1.589,-.063),Vector3(side*.057*broad,1.561,-.080),Vector3(side*.026,1.550,-.087)]
		_stroke(s,line,PackedFloat32Array([.010,.015,.016,.012]),.006,col,7,4.0)
		var moustache: Array[Vector3] = [Vector3(0,1.589,-.098),Vector3(side*.013,1.590,-.098),Vector3(side*.026,1.581,-.089)]
		_stroke(s,moustache,PackedFloat32Array([.002,.006,.003]),.003,col.lightened(.08 if grey else .01),7,4.0)
	if not far_lod:
		var under: Array[Vector3] = [Vector3(-.011,1.563,-.086),Vector3(0,1.563,-.087),Vector3(.011,1.563,-.086)]
		_stroke(s,under,PackedFloat32Array([.002,.005,.002]),.002,col,6,4.0)

# Hair scalp ring height follows a natural hairline, with asymmetric part and
# side/back coverage. Subtle contour bands read as locks instead of a flat cap.
static func _scalp_point(style: int, cut: String, broad: float, j: int, rows: int, n: int, segments: int) -> Vector3:
	var a := TAU*float(n)/float(segments)
	var front := maxf(0.0,-sin(a))
	var low := 1.582 + .126*pow(front,2.2) + .023*absf(cos(a))
	var part: float = sin(a*2.0+float(style)*.7)*.012*front
	if cut in ["short","beard"]:
		low += .017
	elif cut == "bob" or cut == "silver":
		low -= .010
	var fraction := float(j)/float(rows)
	var y := lerpf(low+part,1.797,fraction)
	var radial := sqrt(maxf(.0002,1.0-pow((y-1.65)/.151,2.0)))
	var ridge := 1.0+.045*sin(a*13.0+fraction*5.0)+.025*sin(a*7.0-fraction*3.0)
	var x := cos(a)*.103*broad*radial*ridge+sin(fraction*PI)*.005*sin(float(style))
	var z := .010+sin(a)*.104*radial*ridge
	return Vector3(x,y,z)

static func _scalp(s: SurfaceTool, style: int, cut: String, broad: float, hair: Color, far_lod: bool) -> void:
	var rows := 7 if not far_lod else 4
	var segments := 30 if not far_lod else 14
	for j in range(rows):
		for n in range(segments):
			var a := _scalp_point(style,cut,broad,j,rows,n,segments)
			var b := _scalp_point(style,cut,broad,j,rows,n+1,segments)
			var c := _scalp_point(style,cut,broad,j+1,rows,n+1,segments)
			var d := _scalp_point(style,cut,broad,j+1,rows,n,segments)
			var band := hair.lightened(.035+.035*sin(float(n)*1.73+float(j)*.7))
			_tri(s,a,b,d,band,band,band,4.0)
			_tri(s,b,c,d,band,band,band,4.0)
	for n in range(segments):
		var a := _scalp_point(style,cut,broad,rows,rows,n,segments)
		var b := _scalp_point(style,cut,broad,rows,rows,n+1,segments)
		_tri(s,Vector3(0,1.800,.010),a,b,hair,hair,hair,4.0)

# A curved hanging lock built as changing elliptical rings.
static func _lock(s: SurfaceTool, points: Array[Vector3], widths: PackedFloat32Array, depth_ratio: float, tint: Color, seg: int = 8) -> void:
	_tint(s,tint,4.0)
	for i in range(points.size()-1):
		for k in range(seg):
			var a := _lock_point(points,widths,depth_ratio,i,k,seg)
			var b := _lock_point(points,widths,depth_ratio,i,k+1,seg)
			var c := _lock_point(points,widths,depth_ratio,i+1,k+1,seg)
			var d := _lock_point(points,widths,depth_ratio,i+1,k,seg)
			s.add_vertex(a); s.add_vertex(b); s.add_vertex(d)
			s.add_vertex(b); s.add_vertex(c); s.add_vertex(d)

static func _lock_point(p: Array[Vector3], w: PackedFloat32Array, depth_ratio: float, i: int, k: int, seg: int) -> Vector3:
	var angle := TAU*float(k)/float(seg)
	return p[i]+Vector3(cos(angle)*w[i],0,sin(angle)*w[i]*depth_ratio)

static func _hair(s: SurfaceTool, style: int, skin: Color, hair: Color, cut: String, broad: float, far_lod: bool) -> void:
	if cut == "cap":
		var cloth := Color("#263449")
		_oval(s,Vector3(0,1.732,.005),Vector3(.107,.080,.100),cloth,6,16,1.0)
		_oval(s,Vector3(0,1.730,.100),Vector3(.089,.012,.077),cloth.darkened(.12),4,12,1.0)
		_oval(s,Vector3(0,1.805,.008),Vector3(.009,.008,.009),cloth.lightened(.15),3,7,1.0)
		for sign_x in [-1.0,1.0]:
			_oval(s,Vector3(float(sign_x)*.083,1.655,.024),Vector3(.015,.045,.036),hair,4,8,4.0)
		return
	_scalp(s,style,cut,broad,hair,far_lod)
	match cut:
		"bun":
			_oval(s,Vector3(0,1.790,.060),Vector3(.058,.045,.054),hair.darkened(.08),7,12,4.0)
			_oval(s,Vector3(.010,1.816,.058),Vector3(.046,.032,.045),hair.lightened(.045),5,11,4.0)
			if not far_lod:
				for sign_x in [-1.0,1.0]:
					var side: float = float(sign_x)
					var strand: Array[Vector3] = [Vector3(side*.081,1.589,-.031),Vector3(side*.095,1.637,-.037),Vector3(side*.083,1.683,-.045),Vector3(side*.059,1.734,-.054)]
					_lock(s,strand,PackedFloat32Array([.002,.008,.012,.013]),.68,hair.lightened(.035))
		"waves", "bob", "silver":
			var length_y: float = 1.443 if cut == "waves" else 1.555 if cut == "bob" else 1.511
			for sign_x in [-1.0,1.0]:
				var side: float = float(sign_x)
				var tail := length_y+(.021 if side>0 else 0.0)
				var loc: Array[Vector3] = [Vector3(side*.084,tail,-.004),Vector3(side*.104,tail+.048,.008),Vector3(side*.084,1.621,.018),Vector3(side*.092,1.693,.006),Vector3(side*.047,1.759,.005)]
				_lock(s,loc,PackedFloat32Array([.002,.032,.041,.036,.019]),1.15,hair,10)
				if not far_lod:
					for k in range(3):
						var offset := float(k)*.009
						var wave: Array[Vector3] = [Vector3(side*(.072+offset),tail+.02,-.025),Vector3(side*(.101+offset),tail+.058,-.018),Vector3(side*(.073+offset),1.648,-.022),Vector3(side*(.079+offset),1.705,-.019),Vector3(side*(.042+offset),1.754,-.005)]
						_lock(s,wave,PackedFloat32Array([.001,.013,.014,.011,.004]),.58,hair.lightened(.045+float(k)*.025),7)
			_oval(s,Vector3(0,(1.73+length_y)*.5,.066),Vector3(.087,(1.73-length_y)*.52,.057),hair.darkened(.035),6,13,4.0)
		"braid":
			_oval(s,Vector3(-.080,1.646,.024),Vector3(.035,.079,.041),hair,5,10,4.0)
			var braid: Array[Vector3] = [Vector3(-.133,1.314,-.074),Vector3(-.145,1.380,-.080),Vector3(-.132,1.466,-.066),Vector3(-.114,1.550,-.033),Vector3(-.083,1.647,.012)]
			_lock(s,braid,PackedFloat32Array([.007,.018,.022,.026,.030]),.79,hair,11)
			if not far_lod:
				for i in range(13):
					var t := float(i)/12.0
					var pos := Vector3(-.139+.046*t,1.350+.27*t,-.084+.078*t)
					pos.x += .009*sin(float(i)*PI*.5)
					_oval(s,pos,Vector3(.015+.012*t,.017,.013+.009*t),hair.lightened(.027+float(i%2)*.028),4,8,4.0)
		"curls":
			var steps := 13 if not far_lod else 7
			for i in range(steps):
				var a := TAU*float(i)/float(steps)
				var front := sin(a)
				var y := 1.689+.023*maxf(0.0,-front)
				var center := Vector3(cos(a)*.103,y,.018+sin(a)*.088)
				var radius := .030+.006*sin(a*7.0)
				_oval(s,center,Vector3(radius*1.08,.039,radius*.86),hair.lightened(.014+.024*float(i%3)),5,8,4.0)
				if absf(cos(a))>.45 or front>0.0:
					center.y -= .083
					_oval(s,center,Vector3(radius*.86,.039,radius*.91),hair,5,8,4.0)
			_oval(s,Vector3(0,1.766,.009),Vector3(.102,.040,.079),hair,5,10,4.0)
		_:
			# Distinct short cuts: swept fringe, textured crop, neat side part, silver.
			var side := -1.0 if style%2 == 0 else 1.0
			var fringe: Array[Vector3] = [Vector3(side*.073,1.691,-.058),Vector3(side*.050,1.733,-.076),Vector3(-side*.018,1.778,-.048)]
			_lock(s,fringe,PackedFloat32Array([.003,.024,.033]),.60,hair.lightened(.045),10)
			if not far_lod:
				var n := 4 if style != 3 else 7
				for j in range(n):
					var x := -.058+.116*float(j)/float(maxi(1,n-1))
					_oval(s,Vector3(x,1.759+.016*(1.0-absf(x)*14.0),-.038),Vector3(.022,.025,.048),hair.lightened(.025+float(j%2)*.025),5,8,4.0)

static func _glasses(s: SurfaceTool, broad: float) -> void:
	var frame := Color("#4a4844")
	for sign_x in [-1.0,1.0]:
		var side: float = float(sign_x)
		var points: Array[Vector3] = []
		for i in range(17):
			var a := TAU*float(i)/16.0
			points.append(Vector3(side*.035*broad+cos(a)*.022,1.647+sin(a)*.014,-.106+.007*absf(cos(a))))
		var widths := PackedFloat32Array()
		widths.resize(17)
		widths.fill(.0019)
		_stroke(s,points,widths,.0017,frame)
	var bridge: Array[Vector3] = [Vector3(-.014,1.652,-.106),Vector3(0,1.654,-.111),Vector3(.014,1.652,-.106)]
	_stroke(s,bridge,PackedFloat32Array([.0018,.0015,.0018]),.0015,frame)
