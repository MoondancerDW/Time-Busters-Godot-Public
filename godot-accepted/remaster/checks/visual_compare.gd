extends SceneTree

const GameScene := preload("res://reference/main.tscn")
const SceneryProfiles := preload("res://remaster/visuals/scenery_profiles.gd")
const VIEWS := {
	"GRANNY": [Vector3(17.65, 3.0, -5.0), Vector3(21.9, 1.42, -7.7)],
	"VICA01": [Vector3(-0.49, -0.56, 4.08), Vector3(1.18, -0.88, 5.77)],
	"VIQ01": [Vector3(14.72, 0.72, 0.93), Vector3(19.35, 0.65, 5.7)],
	"VIQ02": [Vector3(-8.649, 1.095, -7.414), Vector3(-9.645, 1.01, -6.749)],
	"VICASG01": [Vector3(5.122, 1.07, -3.031), Vector3(4.711, 0.669, -2.272)],
	"VICASG03": [Vector3(0.369, 0.18, -0.19), Vector3(0.771, 0.222, -1.319)],
	"AZCA01": [Vector3(11.7, 2.55, -6.5), Vector3(1.1, 2.25, -7.4)],
	"AZQ01": [Vector3(9.03, 1.17, -5.52), Vector3(10.33, 0.42, -1.58)],
	"ARCA01": [Vector3(0.0, 4.4, 0.0), Vector3(-5.0, 3.23, -5.0)],
	"ARCA04": [Vector3(6.69, -4.19, 21.64), Vector3(9.85, -5.02, 20.83)],
	"ARCASG01": [Vector3(3.201, 0.512, -2.661), Vector3(3.969, 0.185, -3.522)],
	"TRCASG01": [Vector3(4.087, 0.625, -2.951), Vector3(6.167, -0.889, -1.074)],
	"TRCA01": [Vector3(-12.3, 1.71, 3.15), Vector3(-10.0, 1.6, 3.08)],
	"TRQ01": [Vector3(-4.65, 1.27, -13.33), Vector3(-4.4, 0.68, -8.33)],
	"TRQ02": [Vector3(-4.65, 1.27, -13.33), Vector3(-4.4, 0.68, -8.33)],
	"TRR01": [Vector3(12.219, 5.488, -27.572), Vector3(12.211, 5.387, -26.308)],
}

var game
var output := ""
var requested: PackedStringArray = []
var length_frames := 30
var rows: Dictionary = {}
var errors: Array[String] = []
var extra_views: Dictionary = {}
var keep_existing := false

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			output = arg.trim_prefix("--out=")
		elif arg.begins_with("--ids="):
			requested = arg.trim_prefix("--ids=").split(",", false)
		elif arg.begins_with("--frames="):
			length_frames = clampi(int(arg.trim_prefix("--frames=")), 3, 120)
		elif arg.begins_with("--shots="):
			var parsed = JSON.parse_string(FileAccess.get_file_as_string(arg.trim_prefix("--shots=")))
			if parsed is Dictionary:
				extra_views = parsed
		elif arg == "--keep-existing":
			keep_existing = true
	if output.is_empty() or requested.is_empty():
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(output)
	var receipt := output.path_join("capture.json")
	if keep_existing and FileAccess.file_exists(receipt):
		var previous = JSON.parse_string(FileAccess.get_file_as_string(receipt))
		if previous is Dictionary and previous.get("frames") == length_frames and previous.get("errors") == []:
			rows = previous.get("scenes", {})
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = Vector2i.ZERO
	game = GameScene.instantiate()
	game.auto_start = false
	game.automatic_simulation = false
	game.native_audio_enabled = false
	root.add_child(game)
	game.set_host_panel_visible(false)
	game._panel_toggle.hide()
	for level in requested:
		if level == "SHADOW":
			await check_shadow_motion()
		else:
			await compare(level)
	var report := FileAccess.open(receipt, FileAccess.WRITE)
	report.store_string(JSON.stringify({"frames": length_frames, "scenes": rows, "errors": errors}, "\t"))
	quit(0 if errors.is_empty() else 1)

func open_level(level: String, steps: int, route: String = "", input_windows: Array = []) -> bool:
	if not game.start_level(level, "RU"):
		errors.append(level + " load")
		return false
	var native_only := route == "raft-west" or not input_windows.is_empty()
	var state: Dictionary = {}
	for tick in range(steps):
		if level == "GRANNY" and tick % 16 == 0:
			game.request_speech_skip()
		var buttons := 0x40 if level == "GRANNY" and tick % 16 == 5 else 0
		if route == "carpet":
			if tick > 250:
				buttons = 0x1000 if tick < 370 else 0x4000
			else:
				buttons = 0x40 if tick % 9 == 0 else 0
		elif route == "raft-west" and tick + 1 >= 1320 and tick + 1 < 1420:
			buttons = 0x2000
		var partner_buttons := 0
		for window: Array in input_windows:
			if window.size() != 4 or tick + 1 < int(window[0]) or tick + 1 >= int(window[1]):
				continue
			if int(window[3]) == 2:
				partner_buttons |= int(window[2])
			else:
				buttons |= int(window[2])
		if native_only:
			state = game.bridge.call("step", buttons, partner_buttons)
		else:
			state = game.advance_frame(buttons, 0)
		if not state.get("ok", false) or str(state.get("level", level)).to_upper() != level:
			errors.append(level + " left scene during warmup at step " + str(tick))
			return false
	if native_only and not state.is_empty():
		game.last_frame = state
		game._present(state)
	return true

func clean_view() -> void:
	game._status.hide()
	game._hud.hide()
	game._status.modulate.a = 0.0
	game._hud.modulate.a = 0.0
	game._native_overlay.hide()
	game._native_hud_sprites.hide()
	game._top_bar.hide()
	game._bottom_bar.hide()
	game._fade.hide()

func set_pose(eye: Vector3, aim: Vector3) -> void:
	game._camera.global_position = eye
	if eye.distance_squared_to(aim) > 0.001:
		game._camera.look_at(aim)
	game._camera.near = 0.035
	game._sky.position = eye
	game._backdrop.follow()

func save(path: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var picture := root.get_texture().get_image()
	if picture == null or picture.get_size() != Vector2i(1920, 1080) or picture.save_jpg(path, 0.91) != OK:
		errors.append(path)

func options(enabled: bool, texture_only: bool = false) -> void:
	game.remaster_preferences.set_preferences({"remaster_enabled": enabled or texture_only, "lighting_enabled": true,
		"water_enabled": true, "weather_enabled": true, "high_resolution_textures": enabled, "show_performance": false})

func _vector_from(values: Variant, fallback: Vector3) -> Vector3:
	if not values is Array or values.size() != 3:
		return fallback
	var direction := Vector3(float(values[0]), float(values[1]), float(values[2]))
	return direction if direction.is_finite() else fallback

func compare(shot: String) -> void:
	var instructions: Dictionary = extra_views.get(shot, {})
	var level := str(instructions.get("level", shot))
	var texture_only: bool = instructions.get("comparison", "") == "textures"
	options(true)
	var input_windows: Array = extra_views.get("_input_tapes", {}).get(instructions.get("input_tape", ""), [])
	if not open_level(level, clampi(int(instructions.get("steps", 102)), 0, 6500),
			str(instructions.get("route", "")), input_windows):
		return
	if instructions.get("show_all_zones", false):
		game._present_world_zones(PackedInt32Array())
	var camera: Dictionary = game.last_frame.get("camera", {})
	var angles: Array = VIEWS.get(level, [camera.get("eye", Vector3(0, 3, 4)), camera.get("look", Vector3.ZERO)])
	if not VIEWS.has(level) and SceneryProfiles.SITES.has(level):
		angles = SceneryProfiles.SITES[level][0].slice(0, 2)
	if instructions.get("camera") == "native":
		angles = [camera.get("eye", angles[0]), camera.get("look", angles[1])]
	var eye := _vector_from(instructions.get("eye"), angles[0])
	var aim := _vector_from(instructions.get("target"), angles[1])
	var move := _vector_from(instructions.get("travel"), Vector3(0, 0, 3.8) if level == "TRR01" else Vector3.ZERO)
	var tick: int = game.last_frame.get("tick", -1)
	var stats: Dictionary = game.remaster_scenery.statistics()
	var layer: Node = game.remaster_atmosphere.get_node_or_null("RegionalRipples")
	var water_present: bool = layer != null and layer.surface_mesh(0) != null
	var reflection_frames := 0
	for take in ["before", "after"]:
		var enhanced: bool = take == "after"
		options(enhanced, texture_only)
		var path := output.path_join(shot).path_join(take)
		DirAccess.make_dir_recursive_absolute(path)
		set_pose(eye, aim)
		clean_view()
		for warmup in range(8):
			await process_frame
			await RenderingServer.frame_post_draw
		for i in range(length_frames):
			var t := float(i) / float(maxi(1, length_frames - 1))
			var offset := (eye - aim).rotated(Vector3.UP, lerpf(-0.077, 0.077, smoothstep(0.0, 1.0, t)))
			var moving_aim := aim + move * t
			set_pose(moving_aim + offset * lerpf(1.03, 0.97, t), moving_aim)
			game.remaster_atmosphere.set_presentation_time(float(i) / 18.0)
			await save(path.path_join("%04d.jpg" % i))
			if enhanced and water_present:
				var water: Node = game.remaster_atmosphere.get_node_or_null("RegionalRipples")
				var surface: MeshInstance3D = water.surface_mesh(0) if water != null else null
				if surface != null and surface.material_override.get_shader_parameter("mirror_ready"):
					reflection_frames += 1
	if tick != int(game.last_frame.get("tick", -1)):
		errors.append(shot + " simulation stepped between takes")
	rows[shot] = {"level": level, "title": instructions.get("title", ""), "tick": tick, "eye": str(eye), "native_eye": str(camera.get("eye", Vector3.ZERO)), "water": water_present, "reflection_frames": reflection_frames, "scenery": stats, "comparison": "textures" if texture_only else "visuals"}
	print("COMPARED ", shot, " ", rows[shot])

func check_shadow_motion() -> void:
	options(true)
	if not open_level("GRANNY", 226):
		return
	var folder := output.path_join("SHADOW")
	DirAccess.make_dir_recursive_absolute(folder)
	var start: Array = game.last_frame.get("actors", [])
	var origin: Vector3 = start[0].get("position", Vector3.ZERO) if not start.is_empty() else Vector3.ZERO
	var eye := origin + Vector3(2.2, 2.45, 2.23)
	var aim := origin + Vector3(0.16, 0.28, 0.05)
	var key: DirectionalLight3D = game.remaster_lighting.get_node("RemasterKey")
	var poses := []
	var caster_counts: Array[int] = []
	for pose in range(2):
		if pose > 0:
			for i in range(48):
				game.advance_frame(0x2000, 0)
		var actors: Array = game.last_frame.get("actors", [])
		poses.append(str(actors[0].get("position", Vector3.ZERO)) if not actors.is_empty() else "")
		var casters: Array[MeshInstance3D] = []
		for index in range(mini(2, actors.size())):
			var actor: Node3D = game._actor_nodes.get(int(actors[index].get("uid", -1)))
			if actor != null:
				for mesh: MeshInstance3D in actor.get_children():
					if mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
						casters.append(mesh)
		caster_counts.append(casters.size())
		for shadows in [false, true]:
			for caster in casters:
				caster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			set_pose(eye, aim)
			clean_view()
			for i in range(3):
				await process_frame
				await RenderingServer.frame_post_draw
			await save(folder.path_join("%d-%s.jpg" % [pose, "on" if shadows else "off"]))
	key.shadow_enabled = true
	rows["SHADOW"] = {"positions": poses, "moves": poses.size() == 2 and poses[0] != poses[1], "moving_casters": caster_counts}
	print("SHADOW ", rows["SHADOW"])

