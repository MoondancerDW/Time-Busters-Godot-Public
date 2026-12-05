extends SceneTree
## Exercises every saved orientation of the three real VIQ01 dolmens. Each case
## uses a private progress buffer, then lets the original level VM initialise it.

var game
var output: String
var errors: Array[String] = []
var cases: Array = []
var pictures := false
const STONES := {247:8, 248:16, 249:32}

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	output = OS.get_environment("TB_SURFACE_OUT")
	pictures = DisplayServer.get_name() != "headless"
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
	for tick in 120:
		game.bridge.call("step", 0, 0)
	var progress: PackedByteArray = game.bridge.call("get_review_frame").game_data
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--save="):
			var source := arg.trim_prefix("--save=")
			if not FileAccess.file_exists(source):
				push_error("Cannot open Moon Valley QA save " + source)
				quit(1)
				return
			var stored: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(source))
			progress = Marshalls.base64_to_raw(JSON.parse_string(stored.payload_json).game_data_base64)
	for mask in [0, 8, 16, 24, 32, 40, 48, 56]:
		await examine(progress, mask)
	if not game.start_level("VIQ02", "RU") or not game.remaster_moon_lights.lamps.is_empty():
		errors.append("Light survived transition to the ship")
	var report := FileAccess.open(output.path_join("lights.json"), FileAccess.WRITE)
	report.store_string(JSON.stringify({"cases":cases, "errors":errors}, "\t"))
	print("Moon-stone configurations ", cases.size(), "; errors ", errors)
	game.free()
	quit(0 if errors.is_empty() else 1)

func examine(progress: PackedByteArray, mask: int) -> void:
	var copy := progress.duplicate()
	copy[621] = (copy[621] & ~56) | mask
	var result: Dictionary = game.bridge.call("load_saved_level", game.game_root, "VIQ01", "RU", copy, game.scene_info.source_sha256)
	if not result.get("ok", false):
		errors.append("Load %d" % mask)
		return
	for tick in 140:
		game.bridge.call("step", 0, 0)
	var frame: Dictionary = game.bridge.call("get_review_frame")
	game.last_frame = frame
	var prefs: Dictionary = {"remaster_enabled": true, "lighting_enabled": true, "show_performance": false}
	game.remaster_preferences.set_preferences(prefs)
	game._present(frame)
	var mechanism := {"mask":mask, "native_mask":int(frame.game_data[621]) & 56, "count":int(frame.script_state[122]), "stones":[]}
	var expected_count := 0
	for bit: int in STONES.values():
		expected_count += int(bool(mask & bit))
	if mechanism.native_mask != mask or mechanism.count != expected_count:
		errors.append("Native progress %d" % mask)
	for actor: Dictionary in frame.actors:
		var id := int(actor.source_id)
		if id == 250:
			mechanism.bridge_state = actor.state
		if not STONES.has(id):
			continue
		if not game.remaster_moon_lights.lamps.has(id):
			errors.append("Missing material on %d/%d" % [mask, id])
			continue
		var lamp: Dictionary = game.remaster_moon_lights.lamps[id]
		var axis: Vector3 = lamp.basis.beam_axis
		var flipped := bool(mask & int(STONES[id]))
		var shape := str(lamp.basis.radii)
		# A fresh native save may still be in the downward intro pose (state 3)
		# with no progress bit set. Compare against the actual native geometry.
		var native_dy := _native_rim_height_difference(actor.meshes)
		var material_axis: Vector3 = lamp.materials[0].get_shader_parameter("beam_axis")
		if absf(native_dy) < 1.0 or signf(native_dy) * axis.y < 0.99 or axis.distance_to(material_axis) > 0.001:
			errors.append("Misaligned beam %d/%d: native delta %f, shader %s" % [mask, id, native_dy, material_axis])
		if lamp.cone.material_override != lamp.materials[0]:
			errors.append("Wrong beam material %d/%d" % [mask, id])
		if not is_instance_valid(lamp.receiver) or not lamp.receiver.is_visible_in_tree():
			errors.append("Missing receiving stone %d/%d" % [mask, id])
		if flipped != (int(actor.state) == 371):
			errors.append("Native flip %d/%d" % [mask, id])
		mechanism.stones.append({"id":id, "native_state":actor.state, "axis_y":axis.y, "native_rim_delta_y":native_dy, "radii":shape,
			"receiving_vertices":lamp.receiver.mesh.surface_get_array_len(0) if is_instance_valid(lamp.receiver) else 0})
		if pictures and mask in [0,56]:
			await capture(actor, mask, "remaster")
	if mask == 56 and mechanism.get("bridge_state") != 497:
		errors.append("Final bridge state")
	# UI settings switch without stepping or editing any original gameplay data.
	prefs.remaster_enabled = false
	game.remaster_preferences.set_preferences(prefs)
	for actor: Dictionary in frame.actors:
		var id := int(actor.source_id)
		if not STONES.has(id) or not game.remaster_moon_lights.lamps.has(id):
			continue
		var lamp: Dictionary = game.remaster_moon_lights.lamps[id]
		var stone: Node3D = game._actor_nodes[actor.uid]
		if lamp.cone.material_override is ShaderMaterial or stone.get_child(1).material_overlay != null or (is_instance_valid(lamp.receiver) and lamp.receiver.visible):
			errors.append("Classic restore %d/%d" % [mask, id])
		if pictures and mask in [0,56]:
			await capture(actor, mask, "classic")
	if game.bridge.call("get_review_frame").game_data != frame.game_data:
		errors.append("Presentation mutated VM data")
	cases.append(mechanism)

func _native_rim_height_difference(parts: Array) -> float:
	for part: Dictionary in parts:
		if int(part.texture) != 296 or int(part.blend) != 3:
			continue
		var uvs: PackedVector2Array = part.uvs
		var points: PackedVector3Array = part.vertices
		var near_height := INF
		var far_height := INF
		for index in uvs.size():
			if uvs[index].y > 0.96:
				near_height = points[index].y
			elif uvs[index].y < 0.04:
				far_height = points[index].y
			if is_finite(near_height) and is_finite(far_height):
				return far_height - near_height
	return 0.0

func capture(actor: Dictionary, mask: int, version: String) -> void:
	var lamp: Dictionary = game.remaster_moon_lights.lamps[int(actor.source_id)]
	var pivot: Vector3 = actor.position
	var dirs := [Vector3(1.5, 0.4, 2.5), Vector3(-1.65, 0.55, -2.4), Vector3(1.5, 2.2, -1.8), Vector3(-0.8, -1.10, 2.35)]
	for i in dirs.size():
		game._present_world_zones(PackedInt32Array([int(actor.get("review_zone",1))]))
		game._camera.global_position = pivot + dirs[i]
		var height := (-0.70 if i == 3 else -0.24) if mask else 0.27
		game._camera.look_at(pivot + Vector3.UP * height)
		game._camera.near = 0.035
		game._sky.position = game._camera.position
		game._backdrop.follow()
		for node: Control in [game._status, game._hud, game._panel_toggle, game._native_hud_sprites, game._fade, game._top_bar, game._bottom_bar]:
			node.hide()
		game._native_overlay.hide()
		game.remaster_moon_lights.set_presentation_time(1.2)
		await process_frame
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.save_jpg(output.path_join("%d-%02d-%d-%s.jpg" % [actor.source_id, mask, i, version]), 0.94)
		if i == 3 and mask == 56 and version == "remaster":
			lamp.receiver.hide()
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_jpg(output.path_join("%d-receiver-off.jpg" % actor.source_id), 0.94)
			lamp.receiver.show()
		if i == 0 and version == "remaster":
			game.remaster_moon_lights.set_presentation_time(1.95)
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_jpg(output.path_join("%d-%02d-%d-motion.jpg" % [actor.source_id, mask, i]), 0.94)
