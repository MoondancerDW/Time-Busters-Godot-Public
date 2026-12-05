extends SceneTree
## A synthetic world exercises local view rules without requiring campaign data or a window manager.

const Views = preload("res://remaster/coop_views.gd")
var _failures: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		_failures.append(label)


func _run() -> void:
	var world := Node3D.new()
	var terrain := Node3D.new()
	root.add_child(world)
	world.add_child(terrain)
	var native_camera := Camera3D.new()
	world.add_child(native_camera)
	native_camera.make_current()
	var eye := Vector3(0.0, 0.56, 4.0)
	var look := Vector3(0.0, 0.56, 0.0)
	native_camera.position = eye
	native_camera.look_at(look)

	var wall := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(1.0, 2.0, 0.15)
	wall.mesh = box
	wall.position = Vector3(0.0, 0.56, 1.5)
	terrain.add_child(wall)

	var sky := Node3D.new()
	world.add_child(sky)
	var views := Views.new()
	world.add_child(views)
	views.configure(native_camera, sky)
	views.prepare_collision(terrain)
	var frame := {
		"actors": [{"position": Vector3.ZERO}, {"position": Vector3(6.0, 0.0, 0.0)}],
		"camera": {"eye": eye, "look": look},
	}
	views.set_mode(Views.SIDE_BY_SIDE)
	views.set_look(1, PI, 0.0)
	views.set_backdrop_active(true, 800.0)
	views.present(frame)
	await physics_frame
	await physics_frame
	views.present(frame)

	var targets := views.viewports()
	var c0 := views.camera_for(0)
	var c1 := views.camera_for(1)
	_check(targets.size() == 2 and targets[0] != targets[1], "two separate texture targets")
	_check(targets[0].find_world_3d() == root.find_world_3d(), "shared 3D world for player one")
	_check(targets[1].find_world_3d() == root.find_world_3d(), "shared 3D world for player two")
	_check(targets[0].get_camera_3d() == c0 and targets[1].get_camera_3d() == c1, "two current cameras")
	_check(absf(absf(angle_difference(views.camera_yaw(0), views.camera_yaw(1))) - PI) < 0.01, "opposite facing cameras")
	_check(c0.global_position.z < 1.5, "camera one stops at opaque wall")
	_check(c1.global_position.x > 5.9 and c1.global_position.z < -3.5, "camera two follows its own hero")
	_check(c1.global_transform.is_equal_approx(views.personal_transform(1, frame, PI, 0.0)), "remote pose matches local view")
	_check(views.is_personal_view(), "personal view selected")
	var full := Vector2i(root.get_visible_rect().size)
	if full.x > 8 and full.y > 8:
		_check(targets[0].size.x <= full.x / 2 and targets[0].size.y == full.y, "left and right composition")
		views.set_mode(Views.STACKED)
		_check(targets[0].size.x == full.x and targets[0].size.y <= full.y / 2, "upper and lower composition")
		var first_top := (views._surfaces[0] as Control).position.y
		views.swap_views()
		_check((views._surfaces[0] as Control).position.y > first_top, "player sides can be swapped")
	views.present(frame, true)
	_check(not views.is_personal_view(), "scripted view selected")
	_check(c0.global_position.is_equal_approx(eye) and c1.global_position.is_equal_approx(eye), "scripted cameras share authored framing")
	if DisplayServer.get_name() != "headless":
		await _check_native_windows(views)
	views.set_mode(Views.SINGLE)
	_check(not root.disable_3d, "root viewport restored")
	_check(targets[0].render_target_update_mode == SubViewport.UPDATE_DISABLED, "unused views stop updating")
	_check(c1.global_transform.origin.distance_to(views.personal_transform(1, frame, PI, 0.0).origin) > 1.0,
		"remote view independent of display mode")
	views.clear_collision()

	if _failures.is_empty():
		print("coop views headless checks passed")
	else:
		push_error("coop views check failures: %s" % str(_failures))
	quit(0 if _failures.is_empty() else 1)


func _check_native_windows(views: Node) -> void:
	var prior := views.mode as String
	views.set_mode(Views.TWO_WINDOWS)
	await process_frame
	var secondary := views._secondary as Window
	_check(secondary != null, "secondary native window is created")
	if secondary == null:
		return
	_check(secondary.get_window_id() != root.get_window_id(), "distinct native window IDs")
	_check(secondary.visible, "secondary window is visible")
	var before := (views._surfaces[0] as TextureRect).get_window()
	views.swap_views()
	_check((views._surfaces[0] as TextureRect).get_window() != before, "swap moves view across windows")
	secondary.close_requested.emit()
	_check(views.mode == prior, "closing second window restores last split orientation")
	_check((views._surfaces[0] as TextureRect).get_window() == root, "first view returned to main window")
	_check((views._surfaces[1] as TextureRect).get_window() == root, "second view returned to main window")
