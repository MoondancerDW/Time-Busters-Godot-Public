extends SceneTree
const Scene := preload("res://reference/main.tscn")
const Network := preload("res://remaster/link_session.gd")
var errors: PackedStringArray = []
var output := ""

func _initialize() -> void:
	call_deferred("run")

func expect(condition: bool, label: String) -> void:
	if not condition:
		errors.append(label)

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			output = arg.trim_prefix("--out=")
	var game := Scene.instantiate()
	game.auto_start = false
	game.automatic_simulation = false
	game.native_audio_enabled = false
	root.add_child(game)
	expect(game.start_level("GRANNY", "RU"), "game loads")
	if not game.loaded:
		quit(1)
		return
	game.set_coop(true)
	var snap: Dictionary
	for i in range(360):
		if i % 16 == 0:
			game.request_speech_skip()
		snap = game.advance_frame(0x40 if i % 16 == 5 else 0, 0)
		if i > 60 and not game._needs_authored_camera(snap):
			break
	expect(not game._needs_authored_camera(snap), "reached interactive camera")
	game._on_host_panel_toggle()
	game._panel_toggle.hide()
	var v = game.remaster_views
	v.set_look(1, PI * 0.7, 0.15)
	for mode: String in ["split_side_by_side", "split_stacked", "two_windows"]:
		v.set_mode(mode)
		game.restore_input_focus()
		Input.action_press("tb_p1_up")
		Input.action_press("tb_p2_up")
		var p1 := int(game.get_input_mask(0))
		var p2 := int(game.get_input_mask(1))
		Input.action_release("tb_p1_up")
		Input.action_release("tb_p2_up")
		expect((p1 & 0xf000) != 0 and (p2 & 0xf000) != 0 and p1 != p2, mode + " forward is relative to both views")
		for i in range(5):
			snap = game.advance_frame(p1, p2)
			await process_frame
		expect(snap.get("ok", false) and snap.get("coop", false), mode + " gameplay")
		expect(v.viewports().size() == 2, mode + " two targets")
		expect(v.camera_for(0) != v.camera_for(1), mode + " independent cameras")
		expect(v.camera_yaw(0) != v.camera_yaw(1), mode + " distinct look")
		if mode == "two_windows" and DisplayServer.get_name() != "headless":
			expect(is_instance_valid(v._secondary) and v._secondary.get_window_id() != root.get_window_id(), "two system window IDs")
			for on: bool in [false, true]:
				v.set_vsync_enabled(on)
				var mode_driver := DisplayServer.window_get_vsync_mode(v._secondary.get_window_id())
				expect(mode_driver == (DisplayServer.VSYNC_ENABLED if on else DisplayServer.VSYNC_DISABLED), "secondary window VSync")
		if DisplayServer.get_name() != "headless" and not output.is_empty():
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(output.path_join(mode + ".png"))
			v.viewports()[1].get_texture().get_image().save_png(output.path_join(mode + "_player2.png"))
	v.set_mode("single")
	var host := Network.new()
	var guest := Network.new()
	root.add_child(host)
	root.add_child(guest)
	var receives: Array[int] = []
	guest.remote_frame.connect(func(_level: String, _lang: String, frame: Dictionary): receives.append(int(frame.tick)))
	expect(host.host("127.0.0.1", 29873, "local-test") == OK, "host ENet")
	expect(guest.join("127.0.0.1", 29873, "local-test") == OK, "guest ENet")
	for i in range(120):
		await create_timer(0.01).timeout
		host.publish("GRANNY", "RU", snap)
		if not receives.is_empty():
			guest.send_input(0x2040, Vector2(0.7, 0.1))
		if host.remote_mask() == 0x2040:
			break
	expect(host.verified and guest.verified and not receives.is_empty(), "native snapshot at loopback guest")
	expect(host.remote_mask() == 0x2040 and absf(host.remote_look.x - 0.7) < 0.01, "guest mask and camera at host")
	expect(host.latency_ms() >= 0 and guest.latency_ms() >= 0, "RTT available at both ends")
	var received_count := receives.size()
	guest.close()
	for i in range(40):
		await create_timer(0.01).timeout
	expect(host.remote_mask() == 0, "disconnected input cleared")
	expect(guest.join("127.0.0.1", 29873, "local-test") == OK, "guest rejoin")
	for i in range(120):
		await create_timer(0.01).timeout
		host.publish("GRANNY", "RU", snap)
		if receives.size() > received_count:
			break
	expect(receives.size() > received_count, "fresh snapshot after same-host rejoin")
	guest.close()
	host.close()
	var status := {"errors": errors, "window_driver": DisplayServer.get_name(), "frames_from_network": receives.size(), "level": "GRANNY", "simulation_hz": Engine.physics_ticks_per_second}
	if not output.is_empty():
		var file := FileAccess.open(output.path_join("native-smoke.json"), FileAccess.WRITE)
		file.store_string(JSON.stringify(status, "\t"))
	print(JSON.stringify(status))
	quit(0 if errors.is_empty() else 1)

