extends SceneTree
## Isolate the landing in a real native level. Position Bugs above each dolmen
## with the bounded rest-point hook, then release him to native gravity. No pad
## input, restore, positioning or progress writes occur during the actual flip.

var game
var frame: Dictionary
var output: String
var render := false
var classic := false
var issues: Array[String] = []
var rows: Array = []

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	output = OS.get_environment("TB_SURFACE_OUT")
	classic = OS.get_cmdline_user_args().has("--classic")
	render = DisplayServer.get_name() != "headless"
	game = preload("res://reference/main.tscn").instantiate()
	game.auto_start = false
	game.automatic_simulation = false
	game.native_audio_enabled = false
	root.add_child(game)
	game.set_host_panel_visible(false)
	game._panel_toggle.hide()
	if not game.start_level("VIQ01", "RU"):
		quit(1)
		return
	for tick in 130:
		frame = game.bridge.call("step", 0, 0)
	var progress: PackedByteArray = frame.game_data.duplicate()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--save="):
			var path := arg.trim_prefix("--save=")
			if not FileAccess.file_exists(path):
				push_error("Cannot open Moon Valley QA save " + path)
				quit(1)
				return
			var save: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
			progress = Marshalls.base64_to_raw(JSON.parse_string(save.payload_json).game_data_base64)
	progress[621] = progress[621] & ~56
	if not game.bridge.call("load_saved_level", game.game_root, "VIQ01", "RU", progress, game.scene_info.source_sha256).get("ok",false):
		quit(1)
		return
	for tick in 145:
		frame = game.bridge.call("step", 0, 0)
	game.remaster_preferences.set_preferences({"remaster_enabled":not classic, "lighting_enabled":true, "show_performance":false})
	for src in [247, 248, 249]:
		await flip(src)
	for tick in 110:
		frame = game.bridge.call("step", 0, 0)
	var bridge := -1
	for actor: Dictionary in game.bridge.call("get_review_frame").actors:
		if actor.source_id == 250:
			bridge = actor.state
	if bridge != 497 or int(frame.script_state[122]) != 3 or (int(frame.game_data[621]) & 56) != 56:
		issues.append("Bridge did not open")
	# After the original bridge-opening sequence, confirm that the player's
	# ordinary movement input is accepted again, with all three lights latched.
	var focus := int(frame.focus)
	var player_start: Vector3 = frame.actors[focus].position
	var control_trace: Array = []
	var travelled := 0.0
	for step in 36:
		frame = game.bridge.call("step", 0x1000, 0)
		var actor: Dictionary = frame.actors[focus]
		travelled = maxf(travelled, player_start.distance_to(actor.position))
		control_trace.append([step, focus, actor.state, str(actor.raw_position), frame.game_data[621]])
	if travelled < 0.05 or (int(frame.game_data[621]) & 56) != 56:
		issues.append("Player control after third flip")
	var file := FileAccess.open(output.path_join("live-flips.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify({"method":"Position above each plate, release to gravity, zero controller input; no progress writes after initialization.",
		"classic":classic,"focus":focus,"movement_trace":control_trace,"player_travel_after":travelled,"lights":rows,"bridge_state":bridge,"count":frame.script_state[122],"errors":issues}, "\t"))
	print("Native landings ", rows.size(), " bridge ", bridge, " errors ", issues)
	game.free()
	quit(0 if issues.is_empty() else 1)

func flip(src: int) -> void:
	var pivot := Vector3.INF
	for actor: Dictionary in game.bridge.call("get_review_frame").actors:
		if actor.source_id == src:
			pivot = actor.position
	if not pivot.is_finite():
		issues.append("Missing dolmen %d" % src)
		return
	var start: Vector3 = frame.actors[0].position
	var uid: int = frame.actors[0].uid
	for target: Vector3 in [start + Vector3.UP * 1.1,
			Vector3(pivot.x, maxf(start.y + 1.3, pivot.y + 1.15), pivot.z), pivot + Vector3.UP * 0.63]:
		for step in 180:
			var here: Vector3 = frame.actors[0].position
			if target.distance_to(here) < 0.035:
				break
			frame = game.bridge.call("step_with_resting_players", 0, 0, {uid:here.move_toward(target, 0.45)})
	var initial := int(frame.game_data[621]) & 56
	var observed := {}
	var axes: Array[float] = []
	var stone_axes: Array[float] = []
	var missing_beam: Array[int] = []
	var normal_sign := 0.0
	var missed := 0
	var bit := 8 << (src - 247)
	for tick in 84:
		frame = game.bridge.call("step", 0, 0)
		# The capture uses a different camera than the simulated player. Select
		# the complete authored mesh for that camera, like the location viewer.
		var presentation: Dictionary = game.bridge.call("get_review_frame")
		var emitter: Dictionary = {}
		for actor: Dictionary in presentation.actors:
			if actor.source_id == src:
				emitter = actor
				break
		if emitter.is_empty():
			missed += 1
			continue
		observed[str(emitter.state)] = true
		game.last_frame = presentation
		game._present(presentation)
		if render:
			await capture(src, tick, pivot)
		var native_beam := false
		for part: Dictionary in emitter.meshes:
			if int(part.texture) == 19:
				var pts: PackedVector3Array = part.vertices
				var tri: PackedInt32Array = part.indices
				var normal := (pts[tri[2]] - pts[tri[0]]).cross(pts[tri[1]] - pts[tri[0]]).normalized()
				if tick == 0:
					normal_sign = signf(normal.y)
				stone_axes.append(normal.y * normal_sign)
			if int(part.texture) != 296:
				continue
			native_beam = true
			var pose: Dictionary = game.remaster_moon_lights._measure_aperture(part.vertices, part.uvs)
			var dy := float(pose.beam_axis.y)
			axes.append(dy)
			if not classic:
				var actual: Vector3 = game.remaster_moon_lights.lamps[src].materials[0].get_shader_parameter("beam_axis")
				if actual.distance_to(pose.beam_axis) > 0.001:
					issues.append("Visual orientation at %d+%d" % [src,tick])
		if not native_beam:
			missing_beam.append(tick)
			if not classic:
				var stone: Node3D = game._actor_nodes[emitter.uid]
				var lamp: Dictionary = game.remaster_moon_lights.lamps[src]
				if missing_beam.size() == 1:
					game.remaster_preferences.set_preferences({"remaster_enabled":false})
					if stone.get_child(1).material_overlay != null:
						issues.append("Classic carving still glows during native pause")
					game.remaster_preferences.set_preferences({"remaster_enabled":true})
				if stone.get_child(1).material_overlay != null or lamp.enabled or (is_instance_valid(lamp.receiver) and lamp.receiver.visible):
					issues.append("Light survived original pause")
	var final_mask := int(frame.game_data[621]) & 56
	var crosses_horizontal := false
	for dy in stone_axes:
		if absf(dy) < 0.1:
			crosses_horizontal = true
	if missing_beam != (range(18,32) if src == 247 else []):
		issues.append("Unexpected native light interval %d" % src)
	if stone_axes.size() != 84 or absf(stone_axes[0] - 1.0) > 0.01 or absf(stone_axes[-1] + 1.0) > 0.01:
		issues.append("Incomplete original stone rotation")
	if (initial & bit) or final_mask != (initial | bit) or not observed.has("348") or not observed.has("371") or not crosses_horizontal or missed:
		issues.append("Incomplete landing %d" % src)
	rows.append({"id":src,"mask_before":initial,"mask_after":final_mask,"native_states":observed.keys(),"missing_actor":missed,"missing_native_beam_ticks":missing_beam,"stone_axis_y":stone_axes,"axis_y":axes,"count":frame.script_state[122]})

func capture(source: int, tick: int, pivot: Vector3) -> void:
	var t := smoothstep(5.0, 70.0, float(tick))
	var offset := Vector3(1.4, lerpf(0.56, -1.03, t), 2.7)
	if source == 248:
		offset.x = -0.95
	elif source == 249:
		offset.x = -1.55
		offset.z = -2.85
	game._camera.global_position = pivot + offset
	game._camera.look_at(pivot + Vector3.UP * lerpf(0.32, -0.69, t))
	game._camera.near = 0.035
	game._sky.position = game._camera.position
	game._backdrop.follow()
	for node: Control in [game._status,game._hud,game._panel_toggle,game._native_hud_sprites,game._fade,game._top_bar,game._bottom_bar]:
		node.hide()
	game._native_overlay.hide()
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.save_jpg(output.path_join("flip-%03d.jpg" % ((source - 247) * 84 + tick)), 0.94)
