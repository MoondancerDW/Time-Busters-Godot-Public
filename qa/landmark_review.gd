extends SceneTree
## Exercise the public location viewer's named entry points and optionally film them.
const ViewerScene := preload("res://remaster/viewer/location_viewer.tscn")
const FPS := 24

var output := OS.get_environment("TB_LANDMARK_OUT")
var film := OS.get_environment("TB_LANDMARK_FILM") == "1"
var viewer
var shots: Array[Dictionary] = []
var errors: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if output.is_empty():
		quit(2)
		return
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = Vector2i.ZERO
	viewer = ViewerScene.instantiate()
	root.add_child(viewer)
	viewer.set_process(false)
	viewer._interface.hide()
	viewer._game.remaster_preferences.set_preferences({"remaster_enabled":true})
	for level: String in viewer.NAMED_VIEWS:
		if not viewer.load_location(level):
			errors.append("Load " + level)
			continue
		for landmark: String in viewer.NAMED_VIEWS[level]:
			if landmark == "eyes":
				continue
			await inspect(level, landmark)
	var report := FileAccess.open(output.path_join("landmarks.json"), FileAccess.WRITE)
	if report == null:
		quit(2)
		return
	report.store_string(JSON.stringify({"shots":shots, "errors":errors,"fps":FPS}, "\t"))
	report.close()
	viewer.free()
	await process_frame
	quit(0 if errors.is_empty() and not shots.is_empty() else 1)

func inspect(level: String, landmark: String) -> void:
	var places: PopupMenu = viewer._landmarks.get_popup()
	var entry := -1
	for index in places.item_count:
		if str(places.get_item_metadata(index)) == landmark:
			entry = index
			break
	if entry < 0 or not viewer._landmarks.visible:
		errors.append("Menu " + level + "/" + landmark)
		return
	places.index_pressed.emit(entry)
	if not viewer.show_landmark(landmark):
		errors.append("Missing " + level + "/" + landmark)
		return
	var camera: Camera3D = viewer._game._camera
	var points: Array = viewer.NAMED_VIEWS[level][landmark]
	var pos: Vector3 = points[0]
	var focus: Vector3 = points[1]
	if pos.distance_to(camera.global_position) > .005 or (-camera.global_basis.z).dot(pos.direction_to(focus)) < .999:
		errors.append("Camera " + level + "/" + landmark)
		return
	var folder := output.path_join(level + "-" + landmark)
	var frames := 96 if landmark.begins_with("rift") else 72
	shots.append({"level":level, "landmark":landmark, "frames":frames if film else 0,"eye":str(pos), "target":str(focus)})
	if not film:
		return
	DirAccess.make_dir_recursive_absolute(folder)
	for control: Control in [viewer._game._panel_toggle,viewer._game._hud,viewer._game._status]:
		control.hide()
	viewer._game._fade.hide()
	var offset := pos - focus
	var base_time := float(viewer._game.last_frame.get("tick",0)) / 30.0
	for i in frames:
		var progress := float(i) / float(frames - 1)
		# Keep the opening seconds steady so time distortion is distinguishable from camera motion.
		var angle := smoothstep(.30, 1.0, progress) * minf(.16, .60 / maxf(.10, offset.length()))
		camera.global_position = focus + offset.rotated(Vector3.UP, angle)
		camera.look_at(focus)
		viewer._update_camera_view()
		viewer._game.remaster_atmosphere.set_presentation_time(base_time + float(i) / FPS)
		viewer._game.remaster_window_eyes.set_presentation_time(base_time + float(i) / FPS)
		await process_frame
		await RenderingServer.frame_post_draw
		var frame := root.get_texture().get_image()
		if frame == null or frame.get_size() != Vector2i(1920,1080) or frame.save_jpg(folder.path_join("%04d.jpg" % i),.92) != OK:
			errors.append("Frame " + level + "/" + landmark + "/" + str(i))
			return
	print("Landmark ",level,"/",landmark," ",frames," frames")
