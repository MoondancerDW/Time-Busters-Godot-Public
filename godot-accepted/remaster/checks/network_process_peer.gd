extends SceneTree
## Two independent engine processes exercise the same frontend paths as players.

const Game := preload("res://reference/main.tscn")
const AudioProbe := preload("res://remaster/checks/network_audio_probe.gd")
const PAD := 7
const RIGHT := 0x2000
const LEFT := 0x8000
const PAUSE := 0x0800
const ROOM_KEY := "test-local-coop"
const WORLD := "VICA01"
const HOCKEY := "VICASG01"
const TEMPLE := "AZBOSS01"
const VIKING_INTRO := "CCVIIN01"

var game
var output := ""
var role := ""
var port := 0
var address := ""
var test_audio := false
var checks: Dictionary = {}
var metrics: Dictionary = {}
var errors: Array[String] = []
var host_positions: Dictionary = {}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			output = arg.trim_prefix("--out=")
		elif arg.begins_with("--role="):
			role = arg.trim_prefix("--role=")
		elif arg.begins_with("--port="):
			port = int(arg.trim_prefix("--port="))
		elif arg == "--test-audio":
			test_audio = true
	address = OS.get_environment("TB_COOP_TEST_ADDRESS")
	if role not in ["host", "guest"] or output.is_empty() or address.is_empty() or port < 1024:
		quit(2)
		return
	# Sample each authoritative tick even on a busy acceptance-test machine.
	Engine.max_physics_steps_per_frame = 1
	game = Game.instantiate()
	game.auto_start = false
	game.automatic_simulation = false
	game.native_audio_enabled = test_audio
	root.add_child(game)
	game.checkpoint_directory = "user://network-process-proof"
	game.remaster_preferences.set_preferences({"show_performance": true})
	game.restore_input_focus()
	if role == "host":
		await _host()
	else:
		await _guest()
	game.remaster_link.close()
	for i in range(3):
		await process_frame
	_mark(role + "-result", {
		"pid": OS.get_process_id(),
		"role": role,
		"errors": errors,
		"checks": checks,
		"metrics": metrics,
	})
	print("COOP TWO PROCESS ", role, " ", JSON.stringify({"checks": checks, "errors": errors, "metrics": metrics}))
	quit(0 if errors.is_empty() else 1)


func _expect(condition: bool, label: String) -> bool:
	checks[label] = condition
	if not condition:
		errors.append(label)
	return condition


func _wait(test: Callable, seconds: float = 8.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if test.call():
			return true
		await process_frame
	return false


func _mark(key: String, data: Dictionary = {}) -> void:
	var path := output.path_join(key + ".json")
	var file := FileAccess.open(path + ".pending", FileAccess.WRITE)
	if file == null:
		errors.append("could not write " + key)
		return
	file.store_string(JSON.stringify(data, "\t") + "\n")
	file.close()
	if DirAccess.rename_absolute(path + ".pending", path) != OK:
		errors.append("could not finish " + key)


func _has(key: String) -> bool:
	return FileAccess.file_exists(output.path_join(key + ".json"))


func _read(key: String) -> Dictionary:
	var path := output.path_join(key + ".json")
	var parser := JSON.new()
	for i in range(15):
		var data := FileAccess.get_file_as_string(path)
		if not data.is_empty() and parser.parse(data) == OK and parser.data is Dictionary:
			return parser.data
		await process_frame
	return {}


func _p2(frame: Dictionary) -> Vector3:
	var actors: Array = frame.get("actors", [])
	return actors[1].get("position", Vector3.INF) if actors.size() >= 2 else Vector3.INF


func _tick() -> int:
	return int(game.last_frame.get("tick", -1))


func _level() -> String:
	return str(game.scene_info.get("level", "")).to_upper()


func _position_array(position: Vector3) -> Array:
	return [position.x, position.y, position.z] if position.is_finite() else []


func _sample_host() -> void:
	host_positions[_tick()] = _position_array(_p2(game.last_frame))
	var native_zones: PackedInt32Array = game.last_frame.get("world_draw_zones", PackedInt32Array())
	var known := _visible_zones()
	if not native_zones.is_empty() and not known.get("hidden", []).is_empty():
		metrics["host_static_zones"] = known


func _visible_zones() -> Dictionary:
	var visible: Array = []
	var hidden: Array = []
	for zone in game._world_zone_meshes:
		var meshes: Array = game._world_zone_meshes[zone]
		if meshes.is_empty():
			continue
		if meshes[0].visible:
			visible.append(zone)
		else:
			hidden.append(zone)
	return {"visible": visible, "hidden": hidden}


func _gamepad_axis(axis: JoyAxis, value: float) -> void:
	var motion := InputEventJoypadMotion.new()
	motion.device = PAD
	motion.axis = axis
	motion.axis_value = value
	Input.parse_input_event(motion)
	Input.flush_buffered_events()


func _host() -> void:
	if not _expect(game.start_level(WORLD, "RU"), "host loads Viking Village"):
		return
	game._host_online(address, port, ROOM_KEY)
	if not _expect(game.remaster_link.role == "host" and game.cooperative, "host opens co-op"):
		return
	for i in range(260):
		if i % 16 == 0:
			game.request_speech_skip()
		game.advance_frame(0x40 if i % 16 == 5 else 0, 0)
		if i > 60 and not game._needs_authored_camera(game.last_frame):
			break
	if not _expect(not game._needs_authored_camera(game.last_frame), "host reaches playable camera"):
		return
	var start := _p2(game.last_frame)
	_mark("host-ready", {"tick": _tick(), "origin": _position_array(start)})
	game.automatic_simulation = true
	var max_motion: float = 0.0
	var received := false
	var looked := false
	var finished: bool = await _wait(func() -> bool:
		_sample_host()
		return _has("guest-moved"), 12.0)
	var initial_audio_blocks: int = game.remaster_guest_audio.blocks_sent
	# Guest holds a second burst to prove the normal auto-physics host consumes the input.
	if finished:
		var burst_origin := _p2(game.last_frame)
		if test_audio:
			_expect(AudioProbe.play_on_host(game), "host plays the audio-bus probe")
		_mark("host-motion-ready")
		var seconds := Time.get_ticks_msec() + 14500
		while Time.get_ticks_msec() < seconds:
			_sample_host()
			received = received or game.remaster_link.remote_mask() in [RIGHT, LEFT]
			looked = looked or absf(game.remaster_link.remote_look.x) > 0.02
			var current := _p2(game.last_frame)
			if received and current.is_finite() and burst_origin.is_finite():
				max_motion = maxf(max_motion, Vector2(current.x - burst_origin.x, current.z - burst_origin.z).length())
			if _has("guest-motion-end"):
				break
			await process_frame
	metrics["p2_horizontal_motion"] = max_motion
	if test_audio:
		var audio_blocks: int = game.remaster_guest_audio.blocks_sent - initial_audio_blocks
		metrics["audio_blocks_sent_during_probe"] = audio_blocks
		_expect(audio_blocks > 0, "host sends audio mix blocks during playback")
	_expect(finished, "guest receives live native frames")
	_expect(received and max_motion > 0.03, "real guest gamepad moves host player two")
	_expect(looked, "guest right stick reaches host")
	_expect(game.remaster_link.latency_ms() >= 0, "host gets measured round trip")
	var guest_sample := await _read("guest-motion-end")
	var matched: Array = host_positions.get(int(guest_sample.get("tick", -1)), [])
	var transmitted: Array = guest_sample.get("player_two", [])
	metrics["matched_host_position"] = matched
	metrics["matched_guest_position"] = transmitted
	metrics["matched_tick"] = int(guest_sample.get("tick", -1))
	_expect(matched.size() == 3 and transmitted.size() == 3 and Vector3(matched[0], matched[1], matched[2]).is_equal_approx(
		Vector3(transmitted[0], transmitted[1], transmitted[2])), "shared native P2 coordinate matches at equal tick")
	if game.remaster_link.role != "host":
		return
	game.automatic_simulation = false
	game.advance_frame(0, 0)
	game.advance_frame(PAUSE, 0)
	var save: Dictionary = game.save_checkpoint("slot1")
	metrics["save"] = {"ok": bool(save.get("ok", false)), "error": str(save.get("error", ""))}
	_expect(save.get("ok", false), "host writes native paused checkpoint")
	var save_file := str(save.get("path", ProjectSettings.globalize_path("user://network-process-proof/slot1.json")))
	var save_sha := FileAccess.get_sha256(save_file) if FileAccess.file_exists(save_file) else ""
	_expect(not save_sha.is_empty(), "host checkpoint is on host filesystem")
	if not _expect(game.start_level(HOCKEY, "EN"), "host changes to English hockey"):
		return
	game.automatic_simulation = true
	_mark("host-hockey")
	_expect(await _wait(func() -> bool: return _has("guest-hockey")), "guest receives new resource and language")
	_expect(await _wait(func() -> bool: return game.remaster_link.remote_mask() == RIGHT, 4.0), "guest input survives scene change")
	_mark("host-disconnect-ready", {"tick": _tick()})
	_expect(await _wait(func() -> bool: return not game.remaster_link.verified and _has("guest-left")), "host observes peer leave")
	_expect(game.remaster_link.remote_mask() == 0, "disconnected guest input is neutral")
	for i in range(20):
		await physics_frame
	var old_tick := _tick()
	_mark("host-rejoin-ready", {"tick": old_tick})
	_expect(await _wait(func() -> bool: return game.remaster_link.verified and _has("guest-rejoined")), "guest rejoins separate host process")
	_expect(_tick() > old_tick and _level() == HOCKEY, "host keeps live hockey session across reconnect")
	_expect(not save_sha.is_empty() and FileAccess.get_sha256(save_file) == save_sha, "guest cannot change host checkpoint")
	if not _expect(game.start_level(TEMPLE, "RU"), "host loads multi-zone temple"):
		return
	var temple_delay := int(_tick() + 5)
	if _expect(await _wait(func() -> bool: return _tick() >= temple_delay and not _visible_zones()["hidden"].is_empty()),
		"host authored camera retains zone culling"):
		metrics["temple_static_zones"] = _visible_zones()
		_mark("host-temple", metrics["temple_static_zones"])
	_expect(await _wait(func() -> bool: return _has("guest-temple")), "guest tests its independent temple view")
	game.automatic_simulation = false
	if not _expect(game.start_level(VIKING_INTRO, "RU"), "host opens authored Viking introduction"):
		return
	game.advance_frame(0, 0)
	if _expect(await _wait(func() -> bool: return _has("guest-intro")), "guest receives authored introduction"):
		var intro_exit_tick := -1
		for i in range(180):
			if i % 16 == 0:
				game.request_speech_skip()
			game.advance_frame(0x40 if i % 16 == 5 else 0, 0)
			if _level() == WORLD:
				intro_exit_tick = i + 1
				break
			await physics_frame
		metrics["intro_exit_after_ticks"] = intro_exit_tick
		if _expect(intro_exit_tick > 0, "host follows actual native exit from introduction to village"):
			_mark("host-intro-transition")
			game.automatic_simulation = true
			var guest_finished := await _wait(func() -> bool: return _has("guest-intro-finished"), 22.0)
			game.automatic_simulation = false
			var guest_ack: Dictionary = await _read("guest-intro-finished") if guest_finished else {}
			_expect(guest_ack.get("transitioned", false),
				"native introduction transitions to village on both processes")
	_mark("host-complete")
	if _expect(await _wait(func() -> bool: return _has("guest-awaits-host-shutdown")), "guest is ready for host shutdown"):
		game.remaster_link.close()
		_mark("host-closed")


func _guest() -> void:
	if not _expect(game.start_level("GRANNY", "RU"), "guest initially loads a different resource"):
		return
	if not _expect(await _wait(func() -> bool: return _has("host-ready"), 14.0), "host becomes ready"):
		return
	game._join_online(address, port, ROOM_KEY)
	if not _expect(await _wait(func() -> bool:
		return game.remaster_link.verified and _level() == WORLD and not game._needs_authored_camera(game.last_frame) and _tick() > 70), "guest enters the host's playable resource"):
		return
	var first_generation: int = game.remaster_link.generation
	var first_tick := _tick()
	var devices: Array[int] = [PAD]
	game.remaster_input.configure_devices(devices)
	game.remaster_input.assign_gamepad(0, PAD)
	_gamepad_axis(JOY_AXIS_RIGHT_X, 0.7)
	_expect(await _wait(func() -> bool: return absf(game._camera_offsets[0].x) > 0.15), "right stick turns guest camera")
	_gamepad_axis(JOY_AXIS_RIGHT_X, 0.0)
	_expect(await _wait(func() -> bool: return _tick() >= first_tick + 12), "snapshots advance from the separate host")
	var authored_eye: Vector3 = game.last_frame.get("camera", {}).get("eye", Vector3.INF)
	var camera_to: Transform3D = game._camera_to
	var hero := _p2(game.last_frame)
	_expect(authored_eye.is_finite() and hero.is_finite() and camera_to.origin.distance_to(authored_eye) > 0.1
		and camera_to.basis.z.dot((camera_to.origin - hero - Vector3.UP * 0.56).normalized()) > 0.99,
		"guest personal camera follows player two")
	metrics["guest_static_zones"] = _visible_zones()
	metrics["guest_authored_zones"] = Array(game.last_frame.get("world_draw_zones", PackedInt32Array()))
	_expect(metrics["guest_static_zones"]["hidden"].is_empty(), "guest personal camera has no authored zone omissions")
	_expect(await _wait(func() -> bool: return game.remaster_link.latency_ms() >= 0 and game._performance_label.text.contains(" мс"), 5.0),
		"guest gets measured round trip and HUD ping")
	var slot_path := "user://network-process-proof/slot1.json"
	_expect(not game.save_checkpoint("slot1").ok and not game.load_checkpoint("slot1").ok and not FileAccess.file_exists(slot_path),
		"guest cannot write or replace checkpoint")
	_mark("guest-moved")
	if not _expect(await _wait(func() -> bool: return _has("host-motion-ready")), "host begins motion measurement"):
		return
	_gamepad_axis(JOY_AXIS_LEFT_X, 1.0)
	var motion_tick := _tick()
	var first_motion: bool = await _wait(func() -> bool: return _tick() >= motion_tick + 21, 8.0)
	_gamepad_axis(JOY_AXIS_LEFT_X, -1.0)
	var reverse_tick := _tick()
	_expect(await _wait(func() -> bool: return _tick() >= reverse_tick + 17, 6.0) and first_motion,
		"guest holds and reverses input across gameplay ticks")
	if test_audio:
		_expect(await _wait(func() -> bool:
			return game.remaster_guest_audio.blocks_played > 0 and game.remaster_guest_audio.peak_played > 0.02, 5.0),
			"guest plays a non-silent received audio mix")
		metrics["audio_blocks_played"] = game.remaster_guest_audio.blocks_played
		metrics["audio_playback_peak"] = game.remaster_guest_audio.peak_played
	_mark("guest-motion-end", {"tick": _tick(), "player_two": _position_array(_p2(game.last_frame))})
	_gamepad_axis(JOY_AXIS_LEFT_X, 0.0)
	_gamepad_axis(JOY_AXIS_RIGHT_X, 0.0)
	if not _expect(await _wait(func() -> bool:
		return _level() == HOCKEY and str(game.scene_info.get("language", "")) == "EN" and _tick() > 8, 12.0), "guest follows host to English hockey"):
		return
	metrics["initial_generation"] = first_generation
	metrics["hockey_generation"] = game.remaster_link.generation
	_expect(game.remaster_link.generation > first_generation, "network generation changes with native resource")
	_expect(game.last_frame.get("resource_sha256") == game.scene_info.get("source_sha256"), "new level matches the verified native resource")
	_expect(game._needs_authored_camera(game.last_frame), "hockey uses its authored camera")
	_mark("guest-hockey")
	game.remaster_input.configure_devices(devices)
	game.remaster_input.assign_gamepad(0, PAD)
	_gamepad_axis(JOY_AXIS_LEFT_X, 1.0)
	if not _expect(await _wait(func() -> bool: return _has("host-disconnect-ready")), "host receives held hockey input"):
		return
	_gamepad_axis(JOY_AXIS_LEFT_X, 0.0)
	game._leave_online()
	_mark("guest-left")
	if not _expect(await _wait(func() -> bool: return _has("host-rejoin-ready")), "host keeps running while guest is absent"):
		return
	var rejoin_state := await _read("host-rejoin-ready")
	var rejoin_tick: int = int(rejoin_state.get("tick", -1))
	_expect(rejoin_tick >= 0, "guest knows the host tick before reconnect")
	game._join_online(address, port, ROOM_KEY)
	_expect(await _wait(func() -> bool: return game.remaster_link.verified and _level() == HOCKEY and _tick() >= rejoin_tick),
		"guest reconnects to the same live round")
	_mark("guest-rejoined", {"tick": _tick()})
	if _expect(await _wait(func() -> bool: return _level() == TEMPLE and _has("host-temple")), "guest follows host to multi-zone temple"):
		var host_zones := await _read("host-temple")
		var guest_zones := _visible_zones()
		metrics["temple_static_zones"] = guest_zones
		var host_hidden: Array = host_zones.get("hidden", [])
		var guest_visible: Array = guest_zones["visible"]
		var overlap := host_hidden.filter(func(zone: Variant) -> bool: return guest_visible.has(int(zone)))
		_expect(not host_hidden.is_empty() and overlap.size() == host_hidden.size() and guest_zones["hidden"].is_empty(),
			"guest renders real temple zones hidden from host authored camera")
		_mark("guest-temple")
	if _expect(await _wait(func() -> bool: return _level() == VIKING_INTRO), "guest sees the authored introduction"):
		var generation: int = game.remaster_link.generation
		_expect(game._needs_authored_camera(game.last_frame), "guest preserves authored introduction camera")
		_mark("guest-intro")
		_expect(await _wait(func() -> bool: return _has("host-intro-transition"), 22.0),
			"host completes the native introduction")
		var transitioned := _expect(await _wait(func() -> bool: return _level() == WORLD and game.remaster_link.generation > generation, 18.0),
			"guest follows actual native exit from introduction to village")
		_mark("guest-intro-finished", {"transitioned": transitioned})
	if _expect(await _wait(func() -> bool: return _has("host-complete"), 22.0), "both peers finish protocol"):
		_mark("guest-awaits-host-shutdown")
		_expect(await _wait(func() -> bool:
			return (_has("host-closed") and game.remaster_link.role.is_empty()
				and not game.remaster_link.verified and game.remaster_link.peer_id == 0), 15.0),
			"guest stops polling after host shutdown")

