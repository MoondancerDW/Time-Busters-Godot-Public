extends SceneTree

const VIEWER := preload("res://remaster/viewer/location_viewer.tscn")
var _issues: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(value: bool, title: String) -> void:
	if not value:
		_issues.append(title)
		push_error(title)


func _check_review_models(viewer: Node, level: String) -> void:
	var game = viewer._game
	var native: Dictionary = game.bridge.call("get_frame")
	var preview: Dictionary = game.last_frame
	for key: String in ["tick", "level", "script_state", "game_data"]:
		_check(preview.get(key) == native.get(key), "Review keeps native %s in %s." % [key, level])
	var native_meshes := {}
	for actor: Dictionary in native.get("actors", []):
		native_meshes[actor.uid] = actor.meshes.size()
	var restored := 0
	var pillars := 0
	var moon_cover := false
	for actor: Dictionary in preview.get("actors", []):
		if actor.meshes.is_empty() or native_meshes.get(actor.uid, 0) != 0:
			continue
		var node := game._actor_nodes.get(actor.uid) as Node3D
		if node != null and node.visible and node.get_child_count() > 0:
			restored += 1
			if actor.source_id == 150:
				pillars += 1
			if actor.source_id == 245:
				moon_cover = true
	_check(restored > 0, "Review presents previously camera-culled native objects in %s." % level)
	if level == "GRANNY":
		_check(pillars == 3, "The three original pillars are present in their terrain cutouts.")
	if level == "VIQ01":
		_check(moon_cover, "The original turf cover beside the dolmen is present.")
	print("REVIEW MODELS · %s · %d restored · %d pillars" % [level, restored, pillars])


func _run() -> void:
	var viewer := VIEWER.instantiate()
	root.add_child(viewer)
	var snapshot := ""
	var graphical := DisplayServer.get_name() != "headless"
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--viewer-screenshot="):
			snapshot = argument.trim_prefix("--viewer-screenshot=")
	_check(viewer.locations.size() == 58, "All 58 bundled locations are in the viewer catalog.")
	viewer._filter_locations("лунная")
	_check(viewer._shown.size() == 2, "Russian search finds both Moon Valley resources.")
	viewer._filter_locations("GRANNY")
	_check(viewer._shown.size() == 1, "Search accepts resource IDs.")
	viewer._filter_locations("")

	var wanted := ["GRANNY", "AZCASG05", "AZQ01", "VICA01", "VIQ01", "TRCA02", "CREDITS"] if graphical else []
	var visited := 0
	for item: Dictionary in viewer.locations:
		var level: String = item["id"]
		if not wanted.is_empty() and not level in wanted:
			continue
		if not viewer.load_location(level):
			_check(false, "Native resources load for %s." % level)
			continue
		visited += 1
		_check(str(viewer._game.scene_info.get("level", "")).to_upper() == level, "The loaded resource is %s." % level)
		_check(not viewer._game.scene_info.get("placeholder", true), "Original data for %s, not a placeholder." % level)
		_check(not viewer._game._native_overlay.visible or level in ["CREDITS", "RETRY"], "The native gameplay HUD is hidden.")
		_check(viewer._game._camera.global_transform.is_finite(), "Finite camera for %s." % level)
		if level in ["GRANNY", "AZCASG05", "AZQ01", "VIQ01"]:
			_check_review_models(viewer, level)
		_check(not viewer._all_zones.button_pressed, "Normal view hides detached interiors in %s." % level)
		viewer._all_zones.button_pressed = true
		_check(viewer._game._drawn_world_zones.is_empty(), "Diagnostic view can reveal every zone in %s." % level)
		viewer._all_zones.button_pressed = false
		viewer.reset_camera()
		_check(not viewer._all_zones.button_pressed, "Reset retains the zone visibility selection in %s." % level)
		_check(viewer._game._hud.self_modulate.a == 0.0, "The game status footer stays invisible.")
		if int(item["group"]) < 5:
			_check(viewer._bounds_valid, "The view can frame the playable geometry in %s." % level)
		await process_frame

	viewer._request_location("VIQ01")
	while viewer.loading_location:
		await process_frame
	_check(viewer.current_location == "VIQ01", "The UI route enters the selected level.")
	var start: Transform3D = viewer._game._camera.global_transform
	viewer._toggle_remaster(false)
	_check(not viewer._game.remaster_preferences.get_value("remaster_enabled"), "Original visual mode is enabled.")
	viewer._toggle_remaster(true)
	_check(viewer._game._camera.global_transform.is_equal_approx(start), "The graphics toggle retains the current view.")
	viewer.frame_location()
	_check(not viewer._game._camera.global_transform.is_equal_approx(start), "Overview frames the entire world.")
	viewer.reset_camera()
	_check(viewer._game._camera.global_transform.is_equal_approx(start), "Reset returns the camera to its original position.")
	var look := InputEventMouseButton.new()
	look.button_index = MOUSE_BUTTON_RIGHT
	look.pressed = true
	viewer._unhandled_input(look)
	_check(viewer._looking, "Holding the right mouse button enters free-look.")
	var mouse := InputEventMouseMotion.new()
	mouse.relative = Vector2(45, -21)
	viewer._input(mouse)
	_check(not viewer._game._camera.global_transform.basis.is_equal_approx(start.basis), "Mouse input turns and pitches the camera.")
	look.pressed = false
	viewer._input(look)
	_check(not viewer._looking, "Releasing the right mouse button ends free-look.")
	viewer.reset_camera()
	var position: Vector3 = viewer._game._camera.global_position
	var direction := InputEventKey.new()
	direction.physical_keycode = KEY_W
	direction.pressed = true
	Input.parse_input_event(direction)
	Input.flush_buffered_events()
	viewer._process(0.05)
	var released := InputEventKey.new()
	released.physical_keycode = KEY_W
	Input.parse_input_event(released)
	Input.flush_buffered_events()
	_check(not viewer._game._camera.global_position.is_equal_approx(position), "W moves the free camera in the direction of its view.")

	var next := InputEventKey.new()
	next.physical_keycode = KEY_PAGEDOWN
	next.pressed = true
	viewer._unhandled_input(next)
	while viewer.loading_location:
		await process_frame
	_check(viewer.current_location == "VIQ02", "Next location follows the catalog order.")
	viewer._switch_location(-1)
	while viewer.loading_location:
		await process_frame
	_check(viewer.current_location == "VIQ01", "Previous location returns to the selected level.")

	if graphical and not snapshot.is_empty():
		for _frame in range(3):
			await process_frame
			await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		_check(image != null and not image.is_empty() and image.save_png(snapshot) == OK, "Saved a rendered frame of Moon Valley.")

	print("LOCATION VIEWER · %d catalog resources · %d checked loads · %d failures" % [viewer.locations.size(), visited, _issues.size()])
	viewer.free()
	await process_frame
	quit(0 if _issues.is_empty() else 1)

