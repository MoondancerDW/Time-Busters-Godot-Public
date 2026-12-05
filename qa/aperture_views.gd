extends SceneTree
func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var path := OS.get_environment("TB_SURFACE_OUT")
	var source := OS.get_environment("TB_APERTURE_ANGLES")
	if source.is_empty():
		source = get_script().resource_path.get_base_dir().path_join("fixtures/aperture-angles.json")
	var angles: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(source))
	var viewer = preload("res://remaster/viewer/location_viewer.tscn").instantiate()
	root.add_child(viewer)
	viewer._interface.hide()
	for lv: String in angles:
		if not viewer.load_location(lv): quit(1); return
		var game = viewer._game
		if game._facade_instances.is_empty(): quit(2); return
		for shot: Array in angles[lv]:
			var cam: Camera3D = game._camera
			var eye: Array = shot[1]
			var target: Array = shot[2]
			cam.position=Vector3(eye[0],eye[1],eye[2])
			cam.look_at(Vector3(target[0],target[1],target[2]))
			viewer._update_camera_view()
			for active in [false,true]:
				game.remaster_preferences.set_preferences({"high_resolution_textures":active})
				for facade: MeshInstance3D in game._facade_instances:
					facade.mesh=facade.get_meta("recessed_facade" if active else "flat_facade")
				await process_frame
				await RenderingServer.frame_post_draw
				var img := root.get_texture().get_image()
				if img.save_jpg(path.path_join("%s-%s-%s.jpg"%[lv,shot[0],"after" if active else "before"]),0.95)!=OK:
					quit(3); return
		print("apertures ",lv," batches=",game._facade_instances.size())
	viewer.free()
	await process_frame
	quit()
