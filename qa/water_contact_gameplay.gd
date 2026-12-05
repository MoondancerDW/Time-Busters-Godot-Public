extends SceneTree
## Exercise both reduced and full splashes through the actual game screen, with
## ordinary controller input. Use a disposable profile and the bundled native data.
const Game := preload("res://reference/main.tscn")
const Buttons := [0x1000, 0x2000, 0x8000, 0x4000]
const Routes := {
	"GRANNY": [Vector2(14.5,-8.38), Vector2(12.0,-8.52), Vector2(10.86,-8.58)],
	"AZQ01": [Vector2(13,7.8), Vector2(11.4,5.1), Vector2(10,1), Vector2(8.55,-3.7), Vector2(8.0,-4.73)]
}
var failures := PackedStringArray()

func _initialize() -> void:
	run.call_deferred()

func _direction(frame: Dictionary, target: Vector2) -> int:
	var actor: Dictionary = frame.actors[frame.focus]
	var delta := target - Vector2(actor.position.x, actor.position.z)
	var heading: Vector3 = frame.camera.look - frame.camera.eye
	var forward := Vector2(heading.x, heading.z)
	var along := delta.dot(forward)
	var side := -delta.cross(forward)
	var pad := 0
	if absf(along) > 0.414 * absf(side):
		pad |= 0x1000 if along > 0 else 0x4000
	if absf(side) > 0.414 * absf(along):
		pad |= 0x2000 if side > 0 else 0x8000
	return pad

func _play(game: Node, level: String) -> void:
	if not game.start_level(level,"RU"):
		failures.append("Failed to load " + level)
		return
	var water: Node = game.remaster_atmosphere.get_node("RegionalRipples")
	var frame: Dictionary = game.last_frame
	var next := 0
	var observations := {}
	var route: Array = Routes.get(level,[])
	for tick in (124 if route.is_empty() else 760):
		var pad := 0
		var pos: Vector3 = frame.actors[frame.focus].position
		if route.is_empty():
			if tick >= 48:
				var i := tick - 48
				pad = Buttons[(i / 38) * 2 + int(i % 38 >= 25)]
				if i % 38 == 21:
					pad |= 0x40
		elif tick < 100 or (int(frame.script_state[3]) & 0x0c) or frame.game_data[0x9f]:
			if tick % 15 == 11:
				pad = 0x40
				game.request_speech_skip()
		else:
			if Vector2(pos.x,pos.z).distance_to(route[next]) < 0.25 and next < route.size()-1:
				next += 1
			pad = _direction(frame,route[next])
			if tick % 59 == 23:
				pad |= 0x40
		var prior: int = water.contacts.contact_count
		frame = game.advance_frame(pad,0)
		if not frame.get("ok") or frame.get("level") != level:
			failures.append("Unexpected transition in " + level)
			return
		if water.contacts.contact_count > prior:
			var event: Dictionary = water.contacts.last_contact
			if event.uid in [0, 1] and not observations.has(event.kind):
				observations[event.kind] = event.duplicate()
		if tick % 40 == 0:
			await process_frame
		if observations.has("curtain") and observations.has("surface"):
			break
	if not observations.has("surface") or (not route.is_empty() and not observations.has("curtain")):
		failures.append("Failed to reach the original water in " + level)
	if water.contacts.contact_count != water.contacts.sound_count:
		failures.append("A splash has no audio at " + level)
	print("Water contacts ", level, " ", observations, " bursts ",water.contacts.contact_count," sounds ",water.contacts.sound_count)

func run() -> void:
	var game := Game.instantiate()
	game.auto_start = false
	game.automatic_simulation = false
	game.native_audio_enabled = true
	root.add_child(game)
	game.remaster_preferences.set_preferences({"remaster_enabled": true, "water_enabled": true})
	for level: String in ["ARQ02","GRANNY","AZQ01"]:
		await _play(game,level)
	game.free()
	await process_frame
	print("Water gameplay failures ",failures)
	quit(0 if failures.is_empty() else 1)

