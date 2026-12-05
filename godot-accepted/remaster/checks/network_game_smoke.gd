extends SceneTree
const S := preload("res://reference/main.tscn")
const GUEST_PAD := 7
const RIGHT := 0x2000
var errors: Array[String] = []

func _initialize() -> void:
	call_deferred("check")

func make_game() -> Node3D:
	var viewport := SubViewport.new()
	viewport.world_3d = World3D.new()
	root.add_child(viewport)
	var game := S.instantiate()
	game.auto_start = false
	game.automatic_simulation = false
	game.native_audio_enabled = false
	viewport.add_child(game)
	return game

func assert_case(condition: bool, label: String) -> void:
	if not condition:
		errors.append(label)

func guest_direction(value: float) -> void:
	var motion := InputEventJoypadMotion.new()
	motion.device = GUEST_PAD
	motion.axis = JOY_AXIS_LEFT_X
	motion.axis_value = value
	Input.parse_input_event(motion)
	Input.flush_buffered_events()

func check() -> void:
	var port := 29874
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			port = clampi(int(arg.trim_prefix("--port=")), 1024, 65535)
	var host := make_game()
	var guest := make_game()
	assert_case(host.start_level("VICA01", "RU"), "host opens VICA01")
	assert_case(guest.start_level("GRANNY", "RU"), "guest initially on another level")
	host._host_online("127.0.0.1", port, "local-preview")
	guest._join_online("127.0.0.1", port, "local-preview")
	host.remaster_preferences.set_preferences({"show_performance": true})
	guest.remaster_preferences.set_preferences({"show_performance": true})
	var received_guest_direction := false
	var devices: Array[int] = [GUEST_PAD]
	var assigned_guest_pad := false
	for i in range(180):
		await create_timer(1.0 / 30.0).timeout
		if i % 16 == 0:
			host.request_speech_skip()
		if guest._playing_from_host and not assigned_guest_pad:
			guest.restore_input_focus()
			guest.remaster_input.configure_devices(devices)
			guest.remaster_input.assign_gamepad(0, GUEST_PAD)
			guest_direction(1.0)
			assigned_guest_pad = true
		var network_mask: int = host.remaster_link.remote_mask()
		received_guest_direction = received_guest_direction or network_mask == RIGHT
		host.advance_frame(0x40 if i % 16 == 5 else 0, network_mask)
		if i > 110 and int(guest.last_frame.get("tick", 0)) > 65 and received_guest_direction:
			break
	assert_case(str(guest.scene_info.get("level", "")).to_upper() == "VICA01", "guest loaded the host level")
	var joined_tick := int(guest.last_frame.get("tick", 0))
	assert_case(guest._playing_from_host and joined_tick > 60, "delivered live native ticks to guest")
	assert_case(received_guest_direction, "guest gamepad input reached host simulation")
	assert_case(guest._camera.position.distance_to(host._camera.position) > 0.01, "guest renders player two's view")
	var host_overlay: String = host._performance_label.text
	var guest_overlay: String = guest._performance_label.text
	assert_case(host_overlay.contains(" мс") and guest_overlay.contains(" мс"), "both games show measured local RTT")
	assert_case(not guest.save_checkpoint("slot1").ok, "guest profile cannot overwrite host progress")
	var progress_tick := int(guest.last_frame.get("tick", 0))
	assert_case(progress_tick <= int(host.last_frame.get("tick", 0)), "host remains authoritative")
	guest.remaster_link.close()
	guest_direction(0.0)
	for i in range(35):
		await create_timer(1.0 / 30.0).timeout
		host.advance_frame(0, host.remaster_link.remote_mask())
	assert_case(host.remaster_link.remote_mask() == 0, "guest disconnect clears movement")
	guest._join_online("127.0.0.1", port, "local-preview")
	for i in range(85):
		await create_timer(1.0 / 30.0).timeout
		host.advance_frame(0, host.remaster_link.remote_mask())
	assert_case(int(guest.last_frame.get("tick", 0)) > progress_tick, "guest rejoined live world without restart")
	guest.remaster_link.close()
	host.remaster_link.close()
	var data := {"errors": errors, "scope": "two independent game viewports over loopback", "host_tick": host.last_frame.get("tick", 0), "guest_tick": guest.last_frame.get("tick", 0), "guest_tick_before_reconnect": joined_tick, "gamepad_input_reached_host": received_guest_direction, "displayed_host_stats": host_overlay, "displayed_guest_stats": guest_overlay}
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			var proof := FileAccess.open(arg.trim_prefix("--out=").path_join("network-game-smoke.json"), FileAccess.WRITE)
			proof.store_string(JSON.stringify(data, "\t"))
	print(JSON.stringify(data))
	quit(0 if errors.is_empty() else 1)

