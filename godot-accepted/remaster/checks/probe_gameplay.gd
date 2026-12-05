extends SceneTree
const S := preload("res://reference/main.tscn")

func _initialize() -> void:
	call_deferred("scan")

func scan() -> void:
	var game := S.instantiate()
	game.auto_start = false
	game.automatic_simulation = false
	game.native_audio_enabled = false
	root.add_child(game)
	for level: String in ["GRANNY", "VICA01", "AZCA01"]:
		if not game.start_level(level, "RU"):
			continue
		game.set_coop(true)
		for i in range(360):
			if i % 16 == 0:
				game.request_speech_skip()
			var frame: Dictionary = game.advance_frame(0x40 if i % 16 == 5 else 0, 0)
			if i % 90 == 0 or (i > 12 and not game._needs_authored_camera(frame)):
				var state: PackedByteArray = frame.get("script_state", PackedByteArray())
				print(level, " | ", i, " tick=", frame.get("tick"), " bars=", frame.get("bars"), " native_menu=", state[9] if state.size() > 9 else -1, " ok=", frame.get("ok"))
				if i > 12 and not game._needs_authored_camera(frame):
					break
			if i % 25 == 0:
				await process_frame
	quit()

