extends SceneTree
## Exercise the same command-line path that an unpacked viewer uses.
func _initialize() -> void:
	verify.call_deferred()

func verify() -> void:
	var level := "TRCA01"
	var landmark := "eyes"
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--level="):
			level = arg.trim_prefix("--level=").to_upper()
		elif arg.begins_with("--view="):
			landmark = arg.trim_prefix("--view=")
	var viewer = preload("res://remaster/viewer/location_viewer.tscn").instantiate()
	root.add_child(viewer)
	for tick in 180:
		await process_frame
		if not viewer.loading_location and viewer.current_location == level:
			break
	var points: Array = viewer.NAMED_VIEWS.get(level, {}).get(landmark, [])
	var aligned := false
	if viewer.current_location == level and points.size() == 2:
		var camera: Camera3D = viewer._game._camera
		var eye: Vector3 = points[0]
		var target: Vector3 = points[1]
		aligned = camera.global_position.distance_to(eye) < .005 and (-camera.global_basis.z).dot(eye.direction_to(target)) > .999
	var has_content: bool = landmark != "eyes" or viewer._game.remaster_window_eyes.pairs.size() > 0
	var time: float = viewer._presentation_time
	for tick in 8:
		await process_frame
	var running: bool = viewer._presentation_time > time
	print("Viewer camera ", level, "/", landmark, " aligned=", aligned, " time running=", running)
	viewer.free()
	await process_frame
	quit(0 if aligned and running and has_content else 2)
