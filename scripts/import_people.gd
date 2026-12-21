extends SceneTree

func _initialize():
	var args = OS.get_cmdline_user_args()
	var folder = args[0]
	var count = int(args[1])
	var output = "res://assets/peatones/"
	var palette = Image.create_from_data(45,32*count,false,Image.FORMAT_RGBAF,FileAccess.get_file_as_bytes(folder+"/walk.raw"))
	ResourceSaver.save(ImageTexture.create_from_image(palette),output+"walk.res",ResourceSaver.FLAG_COMPRESS)
	for i in count:
		var state = GLTFState.new()
		var doc = GLTFDocument.new()
		state.handle_binary_image = GLTFState.HANDLE_BINARY_DISCARD_TEXTURES
		if doc.append_from_file(folder+"/%d.gltf"%i,state)!=OK:
			quit(1)
			return
		var mesh = state.get_meshes()[0].mesh
		var a = mesh.get_surface_arrays(0)
		print(i," ",a[0].size()," ",a[0][0]," ",a[10].slice(0,4)," ",a[12].slice(0,3))
		var blink = FileAccess.get_file_as_bytes(folder+"/%d-blink.raw"%i).to_float32_array()
		var colors = PackedColorArray()
		for j in a[0].size():
			var w = a[11][4*j]
			var w2 = a[11][4*j+1]
			colors.append(Color8(a[10][4*j],a[10][4*j+1],roundi(255*w/maxf(.0001,w+w2)),roundi(a[5][j].x*8)))
		for level in [0,5200,980]:
			var idx = a[12] if level==0 else FileAccess.get_file_as_bytes(folder+"/%d-%d.raw"%[i,level]).to_int32_array()
			# Godot imports glTF with reversed winding. Match it in both external LODs.
			if level != 0:
				idx.reverse()
			var out = []
			out.resize(Mesh.ARRAY_MAX)
			out[0]=PackedVector3Array()
			out[1]=PackedVector3Array()
			out[4]=PackedVector2Array()
			out[5]=PackedVector2Array()
			var morph := PackedFloat32Array()
			var remap = {}
			for t in idx.size():
				var j = idx[t]
				if not remap.has(j):
					remap[j]=remap.size()
					out[0].append(a[0][j])
					out[1].append(a[1][j])
					out[4].append(a[4][j])
					if level==0:
						for axis in 3:
							morph.append(blink[3*j+axis])
					var c = colors[j]
					out[5].append(Vector2(i*256+c.r8*16+c.g8,c.a8*256+c.b8))
				idx[t]=remap[j]
			out[12]=idx
			var result=ArrayMesh.new()
			var flags := 0
			if level==0:
				out[Mesh.ARRAY_CUSTOM0]=morph
				flags=Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
			result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,out,[],{},flags)
			var suffix = {0:"cerca",5200:"medio",980:"lejos"}[level]
			ResourceSaver.save(result,output+"humano_%02d_%s.res"%[i,suffix],ResourceSaver.FLAG_COMPRESS)
	quit()
