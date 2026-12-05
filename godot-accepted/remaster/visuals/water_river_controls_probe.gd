extends SceneTree
## Replays ordinary button schedules from the river's own entry.
const AssetLayout := preload("res://reference/asset_layout.gd")

func _initialize() -> void:
	call_deferred("run")

func _vec(point: Vector3) -> Array:
	return [point.x, point.y, point.z]

func run() -> void:
	var plan_path := ""
	var destination := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--plans="):
			plan_path = arg.trim_prefix("--plans=")
		elif arg.begins_with("--out="):
			destination = arg.trim_prefix("--out=")
	if plan_path.is_empty() or destination.is_empty():
		quit(2)
		return
	var plans: Variant = JSON.parse_string(FileAccess.get_file_as_string(plan_path))
	if not plans is Array or plans.is_empty():
		quit(2)
		return
	var library := load("res://native/tb_reference.gdextension") as GDExtension
	if library == null or not library.is_library_open() or not ClassDB.class_exists("TbReferenceBridge"):
		quit(2)
		return
	var data_root := AssetLayout.default_data_root()
	var result := []
	for plan: Dictionary in plans:
		var bridge := ClassDB.instantiate("TbReferenceBridge") as RefCounted
		bridge.call("set_audio_output_enabled", false)
		var loaded: Dictionary = bridge.call("load_level", data_root, "TRR01", "RU")
		if not loaded.get("ok", false):
			push_error(str(loaded.get("error", "Native river failed to load")))
			quit(1)
			return
		bridge.call("set_session_enabled", true)
		var samples := []
		var x_min := 100.0
		var terminal := {}
		for tick in range(1, int(plan.get("steps", 1600)) + 1):
			var pad := 0
			for window: Array in plan.get("buttons", []):
				if tick >= int(window[0]) and tick < int(window[1]) and ((tick - int(window[0])) % maxi(1, int(window[3])) == 0):
					pad |= int(window[2])
			var frame: Dictionary = bridge.call("step", pad, 0)
			if not frame.get("ok", false) or frame.get("level", "TRR01") != "TRR01":
				terminal = {"tick": tick, "level": frame.get("level"), "ok": frame.get("ok"),
					"events": frame.get("events", []), "session": bridge.call("get_session_status")}
				break
			var watch: Array = plan.get("watch", [])
			var inspect := watch.size() == 2 and tick >= int(watch[0]) and tick <= int(watch[1]) and tick % 5 == 0
			if not inspect and (tick % 20 != 0 or tick < 1000):
				continue
			var player: Dictionary = {}
			for actor: Dictionary in frame.get("actors", []):
				if actor.get("uid") == 0:
					player = actor
					break
			var position: Vector3 = player.get("position", Vector3.ZERO)
			var camera: Dictionary = frame.get("camera", {})
			x_min = minf(x_min, position.x)
			var sample := {"tick": tick, "pad": pad, "position": _vec(position), "state": player.get("state", -1),
				"eye": _vec(camera.get("eye", Vector3.ZERO)), "look": _vec(camera.get("look", Vector3.ZERO))}
			var data: PackedByteArray = frame.get("game_data", PackedByteArray())
			if data.size() > 0xa6:
				sample["health"] = [data[0xa5], data[0xa6]]
			if inspect:
				var nearby := []
				for actor: Dictionary in frame.get("actors", []):
					var at: Vector3 = actor.get("position", Vector3.INF)
					if actor.get("uid") != 0 and position.distance_squared_to(at) < 16.0:
						nearby.append({"uid": actor.get("uid"), "id": actor.get("source_id"),
							"state": actor.get("state"), "position": _vec(at)})
				sample["nearby"] = nearby
			samples.append(sample)
		result.append({"name": plan.get("name"), "buttons": plan.get("buttons"), "most_west": x_min,
			"samples": samples, "terminal": terminal})
		print("TRR01 controls ", plan.get("name"), " west=", x_min, " terminal=", terminal)
		await process_frame
	var output := FileAccess.open(destination, FileAccess.WRITE)
	if output == null:
		quit(3)
		return
	output.store_string(JSON.stringify(result))
	output.close()
	quit()
