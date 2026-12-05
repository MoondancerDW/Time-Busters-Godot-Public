extends SceneTree
const GameScene := preload("res://reference/main.tscn")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			output = arg.trim_prefix("--out=")
	var game := GameScene.instantiate()
	game.auto_start = false
	game.automatic_simulation = false
	game.native_audio_enabled = false
	root.add_child(game)
	if not game.start_level("VICA01", "RU"):
		quit(1)
		return
	for i in range(50):
		game.advance_frame(0, 0)
	var samples: Array = []
	var failures: Array = []
	var screen := DisplayServer.screen_get_refresh_rate(root.current_screen)
	var settings = game.remaster_preferences
	for vsync: bool in [true, false]:
		for target: int in [60, 120, 144, 165]:
			settings.set_preferences({"fps_limit": target, "vsync": vsync, "show_performance": true})
			settings.apply_visual_settings(root)
			await create_timer(0.35).timeout
			var count := Engine.get_process_frames()
			var start := Time.get_ticks_usec()
			await create_timer(1.1).timeout
			var elapsed := float(Time.get_ticks_usec() - start) / 1000000.0
			var measured := float(Engine.get_process_frames() - count) / elapsed
			var driver_mode := DisplayServer.window_get_vsync_mode(root.get_window_id())
			var expected_mode := DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED
			var verified := Engine.max_fps == target and driver_mode == expected_mode and Engine.physics_ticks_per_second == 30
			samples.append({"fps_cap": Engine.max_fps, "vsync": vsync, "vsync_driver": driver_mode,
				"measured_fps_paused_vica01": snappedf(measured, 0.1), "tick_hz": Engine.physics_ticks_per_second,
				"overlay": game._performance_label.text, "verified": verified})
			if not verified or not game._performance_label.text.contains("FPS") or not game._performance_label.text.contains("Пинг"):
				failures.append([target, vsync])
	if not output.is_empty():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(output.path_join("fps-overlay.png"))
		var proof := FileAccess.open(output.path_join("fps-check.json"), FileAccess.WRITE)
		proof.store_string(JSON.stringify({"display_hz": screen, "samples": samples, "failures": failures}, "\t"))
		game._open_preferences()
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(output.path_join("settings-1080.png"))
	print("RATE_MODES ", JSON.stringify(samples))
	quit(0 if failures.is_empty() else 1)

