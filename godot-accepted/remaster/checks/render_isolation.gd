extends SceneTree

## Compare the same real input and native state with presentation on and off.
const LEVELS := ["GRANNY", "VICA01", "AZBOSS01", "TRR01", "ARR01", "TRCA02"]
const KEY_FRAMES := [0, 29, 59, 89, 119, 149]
var destination := ""
var errors: Array[String] = []
var rows: Dictionary = {}
var game

func _initialize() -> void:
	call_deferred("verify")

func verify() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			destination = arg.trim_prefix("--out=")
	for level in LEVELS:
		var first: Array = await simulate(level, false)
		var second: Array = await simulate(level, true)
		if first.is_empty() or first != second:
			errors.append(level + " differs")
		rows[level] = {"equal": first == second and not first.is_empty(), "samples": second}
		print("RENDER_ISOLATION ", level, " ", rows[level].equal)
	if not destination.is_empty():
		var file := FileAccess.open(destination, FileAccess.WRITE)
		file.store_string(JSON.stringify({"native_steps_per_take": 150, "rows": rows, "errors": errors}, "\t"))
	quit(0 if errors.is_empty() else 1)

func simulate(level: String, enabled: bool) -> Array:
	game = load("res://reference/main.tscn").instantiate()
	game.auto_start = false
	game.automatic_simulation = false
	game.native_audio_enabled = false
	root.add_child(game)
	if not game.start_level(level, "RU"):
		game.queue_free()
		return []
	game.remaster_preferences.set_preferences({
		"remaster_enabled": enabled, "water_enabled": true, "weather_enabled": true,
		"lighting_enabled": true, "show_performance": false,
	})
	var samples := []
	for tick in range(150):
		if tick % 23 == 7:
			game.request_speech_skip()
		var buttons := 0
		if tick in [52, 94, 118]:
			buttons = 0x40
		elif tick >= 63 and tick < 88:
			buttons = 0x1000
		elif tick >= 122 and tick < 137:
			buttons = 0x2000
		var frame: Dictionary = game.advance_frame(buttons, 0)
		if not frame.get("ok", false):
			game.queue_free()
			return []
		if tick in KEY_FRAMES:
			var native_bytes: PackedByteArray = frame.get("game_data", PackedByteArray())
			var script_bytes: PackedByteArray = frame.get("script_state", PackedByteArray())
			var actors: Array = frame.get("actors", [])
			var point := str(actors[0].get("position", "")) if not actors.is_empty() else ""
			samples.append([frame.get("tick", -1), str(game.scene_info.get("level", "")),
				digest(native_bytes), digest(script_bytes), point])
		if tick % 25 == 0:
			await process_frame
	game.queue_free()
	await process_frame
	return samples

func digest(data: PackedByteArray) -> String:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(data)
	return hash.finish().hex_encode()

