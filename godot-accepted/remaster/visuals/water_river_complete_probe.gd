extends SceneTree
## Sample the native raft route and shore geometry with real neutral input.
const GameScene := preload("res://reference/main.tscn")
const CAMERA_TICKS := [51, 325, 520, 720, 860, 1000, 1175, 1400, 1560, 1750, 1950, 2200, 2425, 2660, 2900, 3120, 3300, 3540, 3775, 4000]

func _initialize() -> void:
	call_deferred("run")

func _xyz(point: Vector3) -> Array:
	return [point.x, point.y, point.z]

func run() -> void:
	var destination := ""
	for opt in OS.get_cmdline_user_args():
		if opt.begins_with("--out="):
			destination = opt.trim_prefix("--out=")
	if destination.is_empty():
		quit(2)
		return
	var game := GameScene.instantiate()
	game.auto_start = false
	game.automatic_simulation = false
	game.native_audio_enabled = false
	root.add_child(game)
	if not game.start_level("TRR01", "RU"):
		push_error(game.last_error)
		quit(1)
		return
	var record := {"shore": [], "route": [], "solid_at_water": [], "native_level": game.scene_info.get("level", "")}
	for batch: Dictionary in game.scene_info.get("static_meshes", []):
		if not str(batch.get("name", "")).begins_with("world1/"):
			continue
		var is_foam := str(batch.get("name", "")).contains("/link214/")
		if not is_foam and int(batch.get("blend", -1)) != 0:
			continue
		var triangles: Array = record.shore if is_foam else record.solid_at_water
		var points: PackedVector3Array = batch.get("vertices", PackedVector3Array())
		var indices: PackedInt32Array = batch.get("indices", PackedInt32Array())
		for offset in range(0, indices.size(), 3):
			var a := points[indices[offset]]
			var b := points[indices[offset + 1]]
			var c := points[indices[offset + 2]]
			var low := minf(a.y, minf(b.y, c.y))
			var high := maxf(a.y, maxf(b.y, c.y))
			if low > 5.06 or high < 4.78:
				continue
			triangles.append([_xyz(a), _xyz(b), _xyz(c)])
	for i in range(1, 4051):
		var frame: Dictionary = game.bridge.call("step", 0, 0)
		if not frame.get("ok", false) or frame.get("level", "TRR01") != "TRR01":
			break
		if i % 20 != 0 and not CAMERA_TICKS.has(i):
			continue
		var camera: Dictionary = frame.get("camera", {})
		var player: Dictionary = {}
		for actor: Dictionary in frame.get("actors", []):
			if actor.get("uid") == 0:
				player = actor
				break
		record.route.append({"tick": i, "eye": _xyz(camera.get("eye", Vector3.ZERO)),
			"look": _xyz(camera.get("look", Vector3.ZERO)), "player": _xyz(player.get("position", Vector3.ZERO)),
			"state": player.get("state", -1)})
	var output := FileAccess.open(destination, FileAccess.WRITE)
	if output == null:
		quit(3)
		return
	output.store_string(JSON.stringify(record))
	output.close()
	print("TRR01 native route samples: ", record.route.size(), " shore triangles: ", record.shore.size(),
		" solids near water height: ", record.solid_at_water.size())
	quit(0 if record.route.size() > 100 and not record.shore.is_empty() else 1)
