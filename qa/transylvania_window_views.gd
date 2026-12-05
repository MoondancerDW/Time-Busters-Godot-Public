extends SceneTree
func _initialize(): run.call_deferred()
func run():
	var path:=OS.get_environment("TB_SURFACE_OUT")
	var angles:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(get_script().resource_path.get_base_dir().path_join("fixtures/transylvania-window-angles.json")))
	var viewer=preload("res://remaster/viewer/location_viewer.tscn").instantiate()
	root.add_child(viewer)
	viewer._interface.hide()
	var only:=OS.get_environment("TB_WINDOW_SHOT")
	for level: String in angles:
		if not only.is_empty() and not only.begins_with(level+"/"):continue
		if not viewer.load_location(level):quit(1);return
		var game=viewer._game
		game.remaster_preferences.set_preferences({"remaster_enabled":true})
		var faces:Array[MeshInstance3D]=[]
		faces.append_array(game._facade_instances)
		for actor in game._actors.get_children():
			for part in actor.get_children():
				if part.has_meta("recessed_facade"):faces.append(part)
		for shot in angles[level]:
			if not only.is_empty() and only!=level+"/"+shot[0]:continue
			var eye=shot[1];var target=shot[2]
			game._camera.global_position=Vector3(eye[0],eye[1],eye[2])
			game._camera.look_at(Vector3(target[0],target[1],target[2]))
			viewer._sync_angles(); viewer._set_native_overlay(false);viewer._update_camera_view()
			for active in [false,true]:
				for part in faces:
					part.mesh=part.get_meta("recessed_facade" if active else "flat_facade")
				await process_frame; await RenderingServer.frame_post_draw
				var img:=root.get_texture().get_image()
				var name: String=level+"-"+shot[0]+("-after.jpg" if active else "-before.jpg")
				if img.save_jpg(path.path_join(name),.96)!=OK:quit(2);return
	viewer.free();await process_frame;quit()
