extends SceneTree

const Game := preload("res://reference/main.tscn")
const Catalog := "res://remaster/viewer/locations.json"
const Warmup := {"GRANNY": 110, "TRCA02": 160, "TRR01": 200, "VICASG05": 185}
# These entries leave their native resource before the default third photograph.
# Schedule distinct views ahead of the transitions measured in the cold route.
const ShortEntries := {"CCERACUT":[4,6,5], "TRBOSS01":[34,22,18],
	"VICASG02":[48,38,34], "ARCASG03":[48,38,34]}
const SkipSpeech := 0x10000
const Buttons := [0x1000, 0x2000, 0x8000, 0x4000]
var game
var output := ""
var results: Array[Dictionary] = []
var failures: Array[String] = []
var route_end := {}
var controls := PackedInt32Array()
var requests: Array[Dictionary] = []
var replays: Array[Dictionary] = []


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	output = OS.get_environment("TB_PLAYER_VIEW")
	if output.is_empty():
		quit(2)
		return
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = Vector2i.ZERO
	open_game()
	var levels: Array = JSON.parse_string(FileAccess.get_file_as_string(Catalog))
	var selection := OS.get_environment("TB_PLAYER_LEVELS").split(",", false)
	for item: Dictionary in levels:
		if selection.is_empty() or String(item.id) in selection:
			await survey(item)
	# Extra stills run in a fresh bridge after every primary route has finished.
	# A previous tick is never applied to the real route or to later geometry.
	if not replays.is_empty():
		game.free()
		await process_frame
		open_game()
		for replay in replays:
			await capture_supplements(replay)
	var report := FileAccess.open(output.path_join("survey.json"), FileAccess.WRITE)
	report.store_string(JSON.stringify({"locations": results, "errors": failures}, "\t"))
	report.close()
	game.free()
	await process_frame
	quit(0 if failures.is_empty() and not results.is_empty() else 1)


func open_game() -> void:
	game = Game.instantiate()
	game.auto_start = false
	game.automatic_simulation = false
	game.native_audio_enabled = false
	root.add_child(game)
	game.set_host_panel_visible(false)
	game._panel_toggle.hide()
	game._hud.self_modulate.a = 0.0
	game._status.self_modulate.a = 0.0
	game.remaster_preferences.set_preferences({
		"remaster_enabled": true, "weather_enabled": true, "water_enabled": true,
		"lighting_enabled": true, "show_performance": false,
	})


func survey(item: Dictionary) -> void:
	var level: String = item.id
	if not game.start_level(level, "RU"):
		failures.append("%s: %s" % [level, game.last_error])
		return
	var cinematic := int(item["group"]) == 5
	var current: Dictionary = game.last_frame
	route_end = {}
	controls = PackedInt32Array()
	requests = []
	var last_clear := current if transmission(current).x >= 190 else {}
	var intervals: Array = ShortEntries.get(level,[int(Warmup.get(level,48)),38,38])
	for index: int in range(int(intervals[0])):
		var skip := level in ["GRANNY", "TRCA02", "TRCA01"] and index % 18 == 0
		var next := native_step(level, 0x40 if skip else 0, skip)
		if next.is_empty():
			failures.append(level + ": left resource before entry view")
			return
		current = next
		if transmission(current).x >= 190: last_clear=current
	var shots: Array[Dictionary] = []
	shots.append(await primary(level,"a-entry",current,last_clear))
	for segment: int in range(2):
		for index: int in range(int(intervals[segment+1])):
			# Early pictures must keep the same pad timeline as the ordinary route.
			var original_index := controls.size() - int(Warmup.get(level,48))
			var button := 0
			if not cinematic and original_index >= 0:
				var leg := floori(original_index / 38.0)
				var offset := original_index % 38
				button = Buttons[(leg*2 + int(offset >= 25)) % Buttons.size()]
				if offset == 21: button |= 0x40
			var next := native_step(level, button)
			if next.is_empty():
				failures.append(level + ": left resource before turn view")
				return
			current = next
			if transmission(current).x >= 190: last_clear=current
		shots.append(await primary(level,"b-travel" if segment == 0 else "c-turn",current,last_clear))
	var overlays: Dictionary = game.remaster_scenery.statistics()
	var weather: Node = game.remaster_atmosphere.get_node_or_null("LocalWeather")
	var water: Node = game.remaster_atmosphere.get_node_or_null("RegionalRipples")
	var rain_origins: PackedVector3Array = game.remaster_atmosphere._rain_origins
	var rain_bounds := AABB()
	if not rain_origins.is_empty():
		rain_bounds.position = rain_origins[0]
		for origin: Vector3 in rain_origins:
			rain_bounds = rain_bounds.expand(origin)
	var weather_count := 0
	if weather is MultiMeshInstance3D:
		weather_count = weather.multimesh.instance_count
	var visuals := {"details": overlays, "sky": game._sky.get_child_count(), "lighting": game.remaster_lighting.is_active(),
		"weather": weather_count, "rain_bounds": str(rain_bounds), "water": water != null}
	game.remaster_preferences.set_preferences({"remaster_enabled": false})
	var classic := await primary(level,"d-classic-same-camera",current,last_clear)
	if classic.get("eye") != shots[-1].get("eye") or classic.get("look") != shots[-1].get("look"):
		failures.append(level + ": comparison changed the native camera")
	game.remaster_preferences.set_preferences({"remaster_enabled": true})
	var route_views: Array[Dictionary] = []
	if not cinematic and level not in ["CREDITS", "RETRY"]:
		var ended := false
		for leg: int in 2:
			for tick: int in 210:
				var pad: int = 0x1000 if leg == 0 else 0x2000
				if tick % 64 >= 33:
					pad |= 0x8000 if leg == 0 else 0x1000
				var state: PackedByteArray = current.get("script_state", PackedByteArray())
				var dialog := state.size() > 3 and (int(state[3]) & 0x0c) != 0
				if tick % 31 == 6:
					pad |= 0x40
				var next := native_step(level, pad, dialog and tick % 31 == 6)
				if next.is_empty():
					ended = true
					break
				current = next
				if transmission(current).x >= 190: last_clear=current
			if ended: break
			route_views.append(await primary(level,"e-route" if leg == 0 else "f-return",current,last_clear))
	var moved := false
	for shot: Dictionary in shots + route_views:
		if shot.get("player") != shots[0].get("player"):
			moved = true
	var extra: Array[Dictionary] = []
	if not requests.is_empty():
		replays.append({"level":level,"controls":controls,"requests":requests,"output":extra})
	results.append({"id": level, "name": item["name"], "cinematic": cinematic, "player_moved": moved,
		"visuals": visuals, "native_views": shots, "route_views": route_views, "comparison": classic, "supplemental_views":extra, "route_end":route_end})
	print("PLAYER VIEW ", level, " · ", shots[-1].get("tick"), " · moved=", moved,
		" · details=", overlays.get("groups", 0), " · weather=", weather_count)


# The PC renderer multiplies the image by RGB only when overlay alpha is set.
# In particular dark=0xe00 with mode=0 is still a completely unobscured frame.
func transmission(frame: Dictionary) -> Vector2i:
	var rgba: PackedByteArray = frame.get("visual",{}).get("fade",{}).get("overlay_rgba8",PackedByteArray())
	if rgba.size() == 4:
		if rgba[3] == 0: return Vector2i(255,255)
		return Vector2i(mini(rgba[0],mini(rgba[1],rgba[2])),maxi(rgba[0],maxi(rgba[1],rgba[2])))
	var scale := roundi(255.0*(1.0-clampf(float(frame.get("fade_dark",0))/4096.0,0.,1.)))
	return Vector2i(scale,scale)


func primary(level: String, name: String, current: Dictionary, last_clear: Dictionary) -> Dictionary:
	var shot := await capture(level,name,current)
	var same_visit: bool = current.get("session",{}).get("generation",0) == last_clear.get("session",{}).get("generation",-1)
	if not shot.is_empty() and transmission(current).y <= 48 and not last_clear.is_empty() and same_visit:
		requests.append({"primary":shot,"step":int(last_clear.get("survey_step",0)),"tick":int(last_clear.tick),
			"eye":last_clear.camera.eye,"look":last_clear.camera.look,"game_data":last_clear.game_data,
			"script_state":last_clear.script_state,"classic":name.begins_with("d-classic"),"name":name+"-last-visible"})
	return shot


func native_step(level: String, buttons: int, skip := false) -> Dictionary:
	if skip: game.request_speech_skip()
	var frame: Dictionary = game.bridge.call("step", buttons, 0)
	if not frame.get("ok", false):
		if frame.get("quit_requested",false):
			route_end = {"reason":"native_front_end","after_inputs":controls.size()}
		else:
			failures.append(level + ": " + str(frame.get("error","native step failed")))
		return {}
	if str(frame.get("level", "")).to_upper() != level:
		route_end = {"reason":"level_transition","next":frame.get("level",""),"after_inputs":controls.size()}
		return {}
	controls.append(buttons | (SkipSpeech if skip else 0))
	frame.survey_step = controls.size()
	return frame


func capture_supplements(replay: Dictionary) -> void:
	var level := str(replay.level)
	if not game.start_level(level,"RU"):
		failures.append(level + ": supplemental replay failed to open")
		return
	var sample: Dictionary = game.last_frame
	var step := 0
	for request: Dictionary in replay.requests:
		while step < request.step:
			var input := int(replay.controls[step])
			if input & SkipSpeech: game.request_speech_skip()
			sample = game.bridge.call("step", input & 0xffff, 0)
			step += 1
			if not sample.get("ok",false) or sample.get("level","") != level:
				failures.append(level + ": supplemental replay left resource")
				return
		if sample.tick != request.tick or sample.camera.eye != request.eye or sample.camera.look != request.look or sample.game_data != request.game_data or sample.script_state != request.script_state:
			failures.append(level + ": supplemental replay diverged at tick " + str(request.tick))
			return
		game.last_frame = sample
		game.remaster_preferences.set_preferences({"remaster_enabled":not bool(request.classic)})
		var shot := await capture(level,request.name,sample)
		if not shot.is_empty():
			replay.output.append({"primary":request.primary,"last_visible":shot})


func capture(level: String, shot: String, frame: Dictionary) -> Dictionary:
	var status: Dictionary = game.bridge.call("get_status")
	if not status.get("loaded",false) or status.get("level","") != level or status.get("tick",-1) != frame.get("tick",-2) or game.scene_info.get("source_sha256","") != status.get("source_sha256",""):
		failures.append(level + ": wrong live world or tick for " + shot)
		return {}
	game.last_frame = frame
	game._present(frame)
	await process_frame
	await RenderingServer.frame_post_draw
	if str(frame.get("level", "")).to_upper() != level:
		failures.append(level + ": unexpected source resource during capture " + shot)
	var filename := "%s-%s.jpg" % [level, shot]
	var image: Image = root.get_texture().get_image()
	if image == null or image.get_size() != Vector2i(1920, 1080) or image.save_jpg(output.path_join(filename), 0.86) != OK:
		failures.append(level + ": screenshot " + shot)
	var camera: Dictionary = frame.get("camera", {})
	var actors: Array = frame.get("actors", [])
	var player: Vector3 = actors[0].get("position", Vector3.ZERO) if not actors.is_empty() else Vector3.ZERO
	return {"image": filename, "tick": frame.get("tick", -1), "eye": str(camera.get("eye")), "look": str(camera.get("look")),
		"player": str(player), "native_actor_count":actors.size(),"fade_dark":frame.get("fade_dark",0),
		"visit":frame.get("session",{}).get("generation",0),
		"overlay_rgba8":Array(frame.get("visual",{}).get("fade",{}).get("overlay_rgba8",PackedByteArray()))}
