extends SceneTree

const Crowd := preload("res://crowd.gd")

func _initialize() -> void:
	call_deferred("bake")

func bake() -> void:
	var ok := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/peatones"))
	if ok != OK:
		push_error(error_string(ok))
		quit(1)
		return
	var crowd := Crowd.new()
	var near_tri := 0
	var far_tri := 0
	for style in Crowd.VARIANTS:
		for far in [false,true]:
			var asset: ArrayMesh = crowd._person(style,null,far)
			var file := Crowd.mesh_asset(style,far)
			var count := asset.surface_get_array_index_len(0)/3
			if far:
				far_tri += count
			else:
				near_tri += count
			var status := ResourceSaver.save(asset,file,ResourceSaver.FLAG_COMPRESS)
			if status != OK:
				push_error("%s: %s" % [file,error_string(status)])
				crowd.free()
				quit(1)
				return
	crowd.free()
	print("NPC bake: %d modelos cerca/lejos; %d triángulos cerca, %d lejos" % [Crowd.VARIANTS*2,near_tri,far_tri])
	quit()