extends SceneTree
## Static relief in millimetres around the navel. Run with --headless --script.
## RG = height gradient, B = broad modelling, A = crease occlusion.

const SIZE := 256
const STEP := 320.0 / SIZE

func bell(t: float) -> float:
	return exp(-t*t)

func field(x: float, y: float) -> Vector3:
	var a := absf(x)
	var side := signf(x)
	var center := bell((x - 1.6*sin(y*.035)) / 7.0)
	var width := 64.0 + 10.0 * sin((y+28.0)*.016)
	var wall := bell((a-width) / 11.0)
	var band := bell((a - width*.49) / 31.0)
	var envelope := smoothstep(-56.0, 38.0, y)
	# Curved, slightly staggered tendinous intersections fade at the sides.
	var rib := y + 0.008*(a-27.0)*(a-27.0)
	var cuts := (bell((rib-23.0-side*3.2)/8.5) + bell((rib-77.0+side*3.5)/9.0)
		+ .62*bell((rib-125.0-side*4.0)/9.0)) * band
	var ridges := band * (.78*bell((y+15.0)/52.0)
		+ bell((rib-46.0-side)/30.0) + .86*bell((rib-101.0+side)/29.0))
	var oblique := bell((a-99.0+.18*y)/23.0) * bell((y-5.0)/75.0)
	var hip := bell((y+98.0-.67*a)/10.0) * bell((a-87.0)/36.0)
	var folds := (.75*center + .86*wall)*envelope + .81*cuts + .51*hip
	var mass := ridges + .81*oblique
	var fade := smoothstep(-122.0,-72.0,y)*(1.0-smoothstep(126.0,158.0,y))*(1.0-smoothstep(118.0,155.0,a))
	return Vector3(5.4*mass - 2.1*folds, mass, folds)*fade

func _initialize() -> void:
	var map := Image.create(SIZE,SIZE,false,Image.FORMAT_RGBA8)
	for j in SIZE:
		var y := (j+.5-SIZE*.5)*STEP
		for i in SIZE:
			var x := (i+.5-SIZE*.5)*STEP
			var shape := field(x,y)
			var dx := (field(x+STEP,y).x-field(x-STEP,y).x)/(2.0*STEP)
			var dy := (field(x,y+STEP).x-field(x,y-STEP).x)/(2.0*STEP)
			map.set_pixel(i,j,Color(.502+dx,.502+dy,shape.y,shape.z))
	map.generate_mipmaps()
	var result := ResourceSaver.save(ImageTexture.create_from_image(map),
		"res://assets/peatones/abdomen.res", ResourceSaver.FLAG_COMPRESS)
	quit(0 if result == OK else 1)
