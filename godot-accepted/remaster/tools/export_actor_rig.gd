extends SceneTree
## Export the live native transforms an artist needs to set a GLB up.

var game


func _initialize() -> void:
	run.call_deferred()


func _matrix(value: Transform3D) -> Array:
	var columns := []
	for vector: Vector3 in [value.basis.x, value.basis.y, value.basis.z, value.origin]:
		columns.append([vector.x, vector.y, vector.z])
	return columns


func _fail(message: String) -> void:
	push_error(message)
	quit(1)


func _record(actor: Dictionary, model: Dictionary) -> Dictionary:
	var parts := []
	for part: Dictionary in model.parts:
		parts.append({
			"slot": part.id, "parent_slot": part.parent, "native_object": part.object,
			"visible": part.visible, "glb_node_or_bone": "part_%d" % int(part.id),
			"transform_in_actor_space": _matrix(part.transform)
		})
	return {
		"source_id": actor.source_id, "source_chunk": actor.source_chunk, "player": actor.player,
		"state": actor.state, "animation": actor.anim, "frame": actor.anim_frame,
		"model_asset": model.model_asset, "skeleton_asset": model.skeleton_asset,
		"model_objects": model.model_objects, "root": _matrix(model.root), "parts": parts
	}


func run() -> void:
	var args := {}
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--") and "=" in arg:
			var split := arg.substr(2).split("=", true, 1)
			args[split[0]] = split[1]
	var level := str(args.get("level", "GRANNY")).to_upper()
	var language := str(args.get("language", "RU")).to_upper()
	var source := str(args.get("actor", "2"))
	var chunk := str(args.get("chunk", "-1"))
	if not level.is_valid_identifier() or language not in ["RU", "EN"] or (source != "all" and not source.is_valid_int()) or not chunk.is_valid_int():
		_fail("Use a native location code, RU or EN, an actor source ID or 'all', and an optional numeric chunk.")
		return
	var ticks := str(args.get("tick", "160"))
	if not ticks.is_valid_int() or int(ticks) < 0 or int(ticks) > 1200:
		_fail("Tick must be from 0 to 1200.")
		return

	game = load("res://reference/main.tscn").instantiate()
	game.auto_start = false
	game.automatic_simulation = false
	game.native_audio_enabled = false
	root.add_child(game)
	if not game.start_level(level, language, true):
		_fail(str(game.last_error))
		return
	var bridge: Object = game.bridge
	if not bridge.has_method("set_actor_mod_pose_enabled"):
		_fail("Install the remaster native module with actor model poses.")
		return
	bridge.call("set_actor_mod_pose_enabled", true)
	var frame: Dictionary = bridge.call("get_frame")
	for step in int(ticks):
		if game.scene_info.get("level") != level or not frame.get("ok", false):
			_fail("The requested scene is no longer active.")
			return
		frame = bridge.call("step", 0, 0)
		if step % 50 == 0:
			await process_frame
	if not frame.get("ok", false):
		_fail("The native level could not run until the requested tick.")
		return

	var actors := []
	for actor: Dictionary in frame.actors:
		if source != "all" and int(actor.source_id) != int(source):
			continue
		if int(chunk) >= 0 and int(actor.source_chunk) != int(chunk):
			continue
		var model: Dictionary = actor.get("actor_model_pose", {})
		if not model.is_empty() and not model.parts.is_empty():
			actors.append(_record(actor, model))
	if actors.is_empty():
		_fail("No rendered rig matches the requested actors at this tick.")
		return

	var report := {
		"level": frame.level, "language": language, "tick": frame.tick, "actors": actors,
		"layout": "Godot meters and axes. The transforms list X, Y, Z and origin columns."
	}
	var output := str(args.get("out", ""))
	var json := JSON.stringify(report, "  ", false, true) + "\n"
	if output.is_empty():
		print(json)
	else:
		var file := FileAccess.open(output, FileAccess.WRITE)
		if file == null:
			_fail("Could not write " + output)
			return
		file.store_string(json)
		file.close()
	quit(0)
