extends "res://remaster/checks/network_process_peer.gd"
## Test the normal guest gamepad route and the host seat state on two engines.
const USE := 0x20

func seats() -> Dictionary:
	return game.last_frame.get("bench_seats", {})

func use_guest_button(pressed: bool) -> void:
	var button := InputEventJoypadButton.new()
	button.device = PAD
	button.button_index = JOY_BUTTON_B
	button.pressed = pressed
	Input.parse_input_event(button)
	Input.flush_buffered_events()

func _host() -> void:
	if not _expect(game.start_level("GRANNY","RU"), "host opens garden"):
		return
	game._host_online(address, port, ROOM_KEY)
	var tape_path: String = get_script().resource_path.get_base_dir().path_join("fixtures/granny-bench-approach.json")
	var tape: Variant = JSON.parse_string(FileAccess.get_file_as_string(tape_path))
	if not _expect(tape is Array, "two-player controller recording loaded"):
		return
	var elapsed := 0
	for segment: Array in tape:
		for i in int(segment[0]):
			if elapsed<253 and elapsed%24==1:
				game.request_speech_skip()
			game.advance_frame(int(segment[1]), int(segment[2]))
			elapsed += 1
	game.advance_frame(0, 0)
	game.advance_frame(USE, 0)
	if not _expect(seats().size() == 1, "host sits before guest joins"):
		metrics["host_tick"] = _tick()
		return
	var host_uid: int = seats().keys()[0]
	var host_slot: int = seats()[host_uid]
	metrics["host_slot"] = host_slot
	_mark("host-ready")
	game.automatic_simulation = true
	if not _expect(await _wait(func(): return seats().size() == 2, 45.0), "guest's gamepad seats Taz on host"):
		return
	metrics["both"] = seats().duplicate()
	var different_places := false
	for uid in seats():
		if int(uid) != host_uid and int(seats()[uid]) != host_slot:
			different_places = true
	_expect(different_places, "two adjacent places have different actors")
	_mark("both-sat")
	if not _expect(await _wait(func(): return _has("guest-stood") and seats().size() == 1, 22.0), "guest stands independently"):
		return
	_expect(seats().has(host_uid) and int(seats()[host_uid]) == host_slot, "host kept his place")
	game.automatic_simulation = false
	game.advance_frame(0, 0)
	game.advance_frame(USE, 0)
	game.advance_frame(0, 0)
	_expect(seats().is_empty(), "host releases last place")
	game.automatic_simulation = true
	_expect(await _wait(func():return _has("guest-saw-empty"), 15.0), "guest observes last stand")

func _guest() -> void:
	if not _expect(await _wait(func():return _has("host-ready"), 75.0),"two-player approach finished"):
		return
	game._join_online(address, port, ROOM_KEY)
	if not _expect(await _wait(func(): return game.remaster_link.verified and seats().size() == 1, 25.0), "late guest sees the already seated host"):
		return
	game.restore_input_focus()
	var devices: Array[int] = [PAD]
	game.remaster_input.configure_devices(devices)
	game.remaster_input.assign_gamepad(0, PAD)
	use_guest_button(true)
	if not _expect(await _wait(func():return _has("both-sat") and seats().size() == 2, 22.0), "shared seated poses received"):
		return
	var from_tick := _tick()
	if not _expect(await _wait(func():return _tick() > from_tick + 12, 8.0) and seats().size()==2, "holding the button keeps both seated"):
		return
	use_guest_button(false)
	from_tick = _tick()
	await _wait(func():return _tick() > from_tick + 7)
	use_guest_button(true)
	if not _expect(await _wait(func():return seats().size() == 1, 10.0), "second gamepad press stands up"):
		return
	use_guest_button(false)
	_mark("guest-stood")
	if not _expect(await _wait(func():return seats().is_empty(), 12.0), "both seats freed on guest"):
		return
	_mark("guest-saw-empty")
