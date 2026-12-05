extends SceneTree

const SCENE := preload("res://reference/main.tscn")
const EFFECT_ANGLES := {
	"GRANNY": [Vector3(17.65, 3.0, -5.0), Vector3(21.9, 1.42, -7.7)],
	"VICA01": [Vector3(-0.49, -0.56, 4.08), Vector3(1.18, -0.88, 5.77)],
	"VIQ01": [Vector3(14.72, 0.72, 0.93), Vector3(19.35, 0.65, 5.7)],
	"AZQ01": [Vector3(9.03, 1.17, -5.52), Vector3(10.33, 0.42, -1.58)],
	"TRCA01": [Vector3(-12.3, 1.71, 3.15), Vector3(-10.0, 1.60, 3.08)],
	"TRQ02": [Vector3(-4.65, 1.27, -13.33), Vector3(-4.40, 0.68, -8.33)]
}
const REVIEW_TICKS := {"GRANNY": 100, "TRCA01": 100, "TRQ02": 100, "TRCA02": 155,
	"VICASG05": 185, "TRR01": 860, "ARR01": 1201}
var out := ""
var levels: Array = []
var failures: Array = []
var filmed: Array = []
var frames_per_scene := 30
var game: Node3D

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--ids="):
			levels.assign(arg.trim_prefix("--ids=").split(",", false))
		elif arg.begins_with("--frames="):
			frames_per_scene = clampi(int(arg.trim_prefix("--frames=")), 12, 120)
	if out.is_empty() or levels.is_empty():
		quit(2)
		return
	get_root().size = Vector2i(1920, 1080)
	get_root().content_scale_size = Vector2i.ZERO
	game = SCENE.instantiate()
	game.auto_start = false
	game.automatic_simulation = false
	game.native_audio_enabled = false
	get_root().add_child(game)
	game._on_host_panel_toggle()
	game._panel_toggle.hide()
	game._status.hide()
	game._hud.hide()
	for level: String in levels:
		await record(level)
	var report := FileAccess.open(out.path_join("capture.json"), FileAccess.WRITE)
	report.store_string(JSON.stringify({"filmed": filmed, "failures": failures, "frames": frames_per_scene, "size": [1920, 1080], "camera": "short path around authored camera"}, "\t"))
	quit(0 if failures.is_empty() else 1)

func record(level: String) -> void:
	if not game.start_level(level, "RU"):
		failures.append([level, game.last_error])
		return
	var warmup: int = REVIEW_TICKS.get(level, 44)
	for step in range(warmup):
		var dialogue := level in ["TRCA02", "GRANNY"]
		if dialogue and step % 18 == 0:
			game.request_speech_skip()
		var buttons := 0x40 if dialogue and step % 18 == 7 else 0
		if level == "ARR01":
			if step > 250:
				buttons = 0x1000 if step < 370 else 0x4000
			else:
				buttons = 0x40 if step % 9 == 0 else 0
		var current: Dictionary = game.advance_frame(buttons, 0)
		if not current.get("ok", false) or str(game.scene_info.get("level", "")).to_upper() != level:
			break
	game._status.hide()
	game._hud.hide()
	var directory := out.path_join(level)
	DirAccess.make_dir_recursive_absolute(directory)
	var authored_position: Vector3 = game._camera.position
	var native_view: Dictionary = game.last_frame.get("camera", {})
	var target: Vector3 = native_view.get("look", authored_position + Vector3.FORWARD)
	if EFFECT_ANGLES.has(level):
		authored_position = EFFECT_ANGLES[level][0]
		target = EFFECT_ANGLES[level][1]
	game._native_overlay.visible = not EFFECT_ANGLES.has(level)
	game._native_hud_sprites.visible = not EFFECT_ANGLES.has(level)
	game._top_bar.visible = not EFFECT_ANGLES.has(level)
	game._bottom_bar.visible = not EFFECT_ANGLES.has(level)
	if EFFECT_ANGLES.has(level):
		game._camera.near = 0.03
	var path := authored_position - target
	var cinematic := level.begins_with("CC") or level in ["CREDITS", "RETRY"]
	for i in range(frames_per_scene):
		var t := float(i) / float(frames_per_scene - 1)
		if cinematic:
			game.advance_frame(0, 0)
		elif path.length_squared() > 0.001:
			var sweep := lerpf(-0.12, 0.21, smoothstep(0.0, 1.0, t))
			var scale_factor := lerpf(1.0, 0.94, smoothstep(0.0, 1.0, t))
			game._camera.position = target + path.rotated(Vector3.UP, sweep) * scale_factor
			if game._camera.position.distance_squared_to(target) > 0.001:
				game._camera.look_at(target)
				game._sky.position = game._camera.position
				game._backdrop.follow()
		game._status.hide()
		game._hud.hide()
		game.remaster_atmosphere.set_presentation_time(float(i) / 15.0)
		await process_frame
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		if image == null or image.get_size() != Vector2i(1920, 1080) or image.save_jpg(directory.path_join("%04d.jpg" % i), 0.87) != OK:
			failures.append([level, "capture failed", i, root.size])
			return
	filmed.append(level)
	print("FILMED ", level)

