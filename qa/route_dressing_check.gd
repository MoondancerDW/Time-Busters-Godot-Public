extends SceneTree

const Game := preload("res://reference/main.tscn")
const Dressing := preload("res://remaster/visuals/route_dressing.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var game = Game.instantiate()
	game.auto_start = false
	game.automatic_simulation = false
	game.native_audio_enabled = false
	root.add_child(game)
	game.remaster_preferences.set_preferences({"remaster_enabled": true})
	var failures: Array[String] = []
	var counts := {}
	for level: String in Dressing.PROFILES:
		if not game.start_level(level, "RU"):
			failures.append(level + " did not load")
			continue
		var scenery = game.remaster_scenery
		var before := placed(scenery)
		var details: int = scenery.statistics().get("route_dressing", 0)
		counts[level] = {"breakables": before.size(), "groups": details}
		for i: int in range(8):
			game.advance_frame(0x1000, 0)
		game.remaster_preferences.set_preferences({"remaster_enabled": false})
		game.remaster_preferences.set_preferences({"remaster_enabled": true})
		if before != placed(scenery):
			failures.append(level + " changed placements after the graphics toggle")
		if details > int(Dressing.PROFILES[level][2]):
			failures.append(level + " exceeded the placement profile")
		if Dressing.PROFILES[level].size() > 3 and not before.is_empty():
			failures.append(level + " added breakable bonuses to a protected arena")
		await process_frame
	print(JSON.stringify({"route_props": counts, "errors": failures}))
	game.free()
	await process_frame
	quit(0 if failures.is_empty() else 1)

func placed(scenery: Node) -> Dictionary:
	var results := {}
	for prop: Dictionary in scenery.breakable_props():
		if prop.has("dressing_zone"):
			results[prop.id] = prop.position
	return results
