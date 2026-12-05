extends SceneTree

const GameScene := preload("res://reference/main.tscn")
const TUTORIAL_GEARS := [283, 284, 285, 286, 288, 289, 290, 291, 292]
var game

func _initialize() -> void:
	call_deferred("verify")

func visible_gears(frame: Dictionary, present := false) -> Dictionary:
	var found := {}
	if present:
		game.last_frame = frame
		game._present(frame)
	for actor: Dictionary in frame.get("actors", []):
		var source := int(actor.get("source_id", -1))
		if source not in TUTORIAL_GEARS:
			continue
		if actor.get("visible", false) and not actor.get("meshes", []).is_empty():
			if present:
				var node: Node3D = game._actor_nodes.get(int(actor.uid))
				if node == null or not node.visible or node.get_child_count() == 0:
					continue
			found[str(source)] = int(actor.uid)
	return found

func verify() -> void:
	var tape_path := ""
	var output_path := ""
	var save_path := ""
	for option in OS.get_cmdline_user_args():
		if option.begins_with("--tape="):
			tape_path = option.trim_prefix("--tape=")
		elif option.begins_with("--out="):
			output_path = option.trim_prefix("--out=")
		elif option.begins_with("--save-dir="):
			save_path = option.trim_prefix("--save-dir=")
	var tape: Variant = JSON.parse_string(FileAccess.get_file_as_string(tape_path))
	if not tape is Dictionary or not tape.has("inputs") or output_path.is_empty() or save_path.is_empty():
		quit(2)
		return
	game = GameScene.instantiate()
	game.auto_start = false
	game.automatic_simulation = false
	game.native_audio_enabled = false
	root.add_child(game)
	game.checkpoint_directory = save_path
	if not game.start_level("CCINTRO", "RU"):
		quit(2)
		return
	var tick := 0
	var last_count := 0
	var last_visible: Dictionary = {}
	var previous_frame: Dictionary = {}
	var result := {"event": {}, "final_rendered": {}, "sha256_dll": FileAccess.get_sha256("res://bin/tb_reference.dll")}
	for segment: Dictionary in tape.inputs:
		for _step in range(int(segment.ticks)):
			var frame: Dictionary = game.bridge.call("step", int(segment.p1), int(segment.p2))
			tick += 1
			if not frame.get("ok", false):
				quit(2)
				return
			if frame.level != "GRANNY":
				continue
			if previous_frame.is_empty():
				game._clear_world()
				if not game._install_loaded_world():
					quit(2)
					return
			var progress: PackedByteArray = frame.game_data
			var count := progress.decode_u16(0x86)
			var visible := visible_gears(frame)
			if count > last_count and not previous_frame.is_empty():
				var before := visible_gears(previous_frame, true)
				var after := visible_gears(frame, true)
				result.event = {"tick": tick, "gears_before": last_count, "gears_after": count,
					"bit47": bool(progress[505] & 0x80), "before": before, "after": after}
			last_count = count
			last_visible = visible
			previous_frame = frame
			if tick % 200 == 0:
				await process_frame
	if not previous_frame.is_empty():
		result.final_rendered = visible_gears(previous_frame, true)
	var event: Dictionary = result.event
	var removed: Array[String] = []
	for source: String in event.get("before", {}):
		if not event.get("after", {}).has(source) and not last_visible.has(source) and not result.final_rendered.has(source):
			removed.append(source)
	result["removed"] = removed
	for settle in range(660):
		var state: PackedByteArray = game.last_frame.get("script_state", PackedByteArray())
		if state.size() > 9 and state[9] == 1:
			break
		game.last_frame = game.bridge.call("step", 0x800 if settle % 48 == 0 else 0, 0)
	var saved: Dictionary = game.save_checkpoint("slot1")
	var restored: Dictionary = game.load_checkpoint("slot1") if saved.get("ok", false) else {}
	if restored.get("ok", false):
		for _settle in range(60):
			game.last_frame = game.bridge.call("step", 0, 0)
	var persistent: PackedByteArray = game.last_frame.get("game_data", PackedByteArray())
	var after_reload := visible_gears(game.last_frame, true)
	var persisted: bool = restored.get("ok", false) and persistent.size() > 505 \
		and persistent.decode_u16(0x86) == 1 and bool(persistent[505] & 0x80)
	result["checkpoint"] = {"saved": saved.get("ok", false), "loaded": restored.get("ok", false),
		"reward_persisted": persisted, "rendered_after_reload": after_reload,
		"error": saved.get("error", restored.get("error", ""))}
	result["passed"] = int(event.get("gears_after", 0)) == 1 and event.get("bit47", false) \
		and removed.size() == 1 and persisted and not after_reload.has(removed[0])
	var output := FileAccess.open(output_path, FileAccess.WRITE)
	if output == null:
		quit(2)
		return
	output.store_string(JSON.stringify(result, "\t"))
	output.close()
	print(JSON.stringify(result))
	quit(0 if result.passed else 1)
