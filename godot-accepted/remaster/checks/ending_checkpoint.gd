extends SceneTree

## Continue from a copy of the accepted campaign ending slot using normal input.
var save_dir := ""
var destination := ""
var capture := ""
var skip := false
var game

func _initialize() -> void:
	call_deferred("verify")

func verify() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--save-dir="):
			save_dir = arg.trim_prefix("--save-dir=")
		elif arg.begins_with("--out="):
			destination = arg.trim_prefix("--out=")
		elif arg.begins_with("--capture="):
			capture = arg.trim_prefix("--capture=")
		elif arg == "--skip-dialogue":
			skip = true
	if save_dir.is_empty() or not FileAccess.file_exists(save_dir.path_join("slot2.json")):
		quit(2)
		return
	game = load("res://reference/main.tscn").instantiate()
	game.auto_start = false
	game.automatic_simulation = false
	game.native_audio_enabled = false
	root.add_child(game)
	game.checkpoint_directory = save_dir
	var restored: Dictionary = game.load_checkpoint("slot2")
	var entry := str(game.scene_info.get("level", ""))
	var current := entry
	var events := []
	var final_tick := 0
	var choice_tick := 0
	var confirmed := 0
	var declined_save := 0
	var leave_ending := 0
	var last_buttons := 0
	var credits_glyphs := 0
	if restored.get("ok", false) and entry == "CCEND":
		for count in range(6400):
			var buttons := 0
			var choice := _ending_choice(game.last_frame)
			var epilogue := _epilogue_state(game.last_frame)
			var state: PackedByteArray = game.last_frame.get("script_state", PackedByteArray())
			var save_choice := int(state[0x11]) if state.size() > 0x11 else 0
			if choice > 0 and choice_tick == 0:
				choice_tick = count
			if last_buttons == 0 and choice == 1:
				buttons = 0x2000
			elif last_buttons == 0 and choice == 2 and confirmed == 0:
				buttons = 0x40
				confirmed = count
			elif last_buttons == 0 and epilogue in [288, 394] and declined_save == 0:
				if save_choice == 1:
					buttons = 0x2000
				elif save_choice == 2:
					buttons = 0x40
					declined_save = count
			elif last_buttons == 0 and epilogue == 317 and save_choice == 2 and leave_ending == 0:
				buttons = 0x40
				leave_ending = count
			elif skip and choice == 0 and count > 120 and count % 31 == 6:
				game.request_speech_skip()
			last_buttons = buttons
			var frame: Dictionary = game.advance_frame(buttons, 0)
			final_tick = count + 1
			var next := str(game.scene_info.get("level", ""))
			if next != current:
				events.append({"from": current, "to": next, "input_tick": final_tick})
				current = next
			if current != entry or not frame.get("ok", false):
				break
			if count % 25 == 0:
				await process_frame
	if current == "CREDITS":
		for count in range(120):
			game.advance_frame(0, 0)
			var overlay: Dictionary = game.last_frame.get("overlay", {})
			credits_glyphs = maxi(credits_glyphs, overlay.get("glyphs", []).size())
		if not capture.is_empty() and DisplayServer.get_name() != "headless":
			game.set_host_panel_visible(false)
			game._panel_toggle.hide()
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(capture)
	var data := {"restored":bool(restored.get("ok", false)), "entry":entry, "destination":current,
		"events":events, "input_ticks":final_tick, "credits": current == "CREDITS",
		"skip_dialogue": skip,
		"choice_first_seen": choice_tick, "choice_two_confirmed": confirmed, "credits_glyphs": credits_glyphs,
		"save_declined": declined_save, "exit_confirmed": leave_ending,
		"restore_error": str(restored.get("error", ""))}
	if not destination.is_empty():
		var report := FileAccess.open(destination, FileAccess.WRITE)
		report.store_string(JSON.stringify(data,"\t"))
	print("ENDING ", JSON.stringify(data))
	quit(0 if data.credits and credits_glyphs > 0 else 1)


func _ending_choice(frame: Dictionary) -> int:
	var state: PackedByteArray = frame.get("script_state", PackedByteArray())
	if state.size() <= 122:
		return 0
	for actor: Dictionary in frame.get("actors", []):
		if actor.get("source_id") == 93 and actor.get("state") == 395:
			return int(state[122])
	return 0


func _epilogue_state(frame: Dictionary) -> int:
	for actor: Dictionary in frame.get("actors", []):
		if actor.get("source_id") == 235:
			return int(actor.get("state", 0))
	return 0

