extends SceneTree

const Scenery = preload("res://remaster/visuals/scenery.gd")
const Profiles = preload("res://remaster/visuals/scenery_profiles.gd")

func _initialize() -> void:
	call_deferred("_survey")

func _survey() -> void:
	var game = load("res://reference/main.gd").new()
	game.auto_start = false
	game.automatic_simulation = false
	game.native_audio_enabled = false
	root.add_child(game)
	var placement := Scenery.new()
	var levels: Array[String] = ["AZQ01", "ARCA01", "VIQ02", "VICASG01", "VICASG03", "ARCASG01", "TRCASG01"]
	for level in levels:
		if not game.start_level(level, "RU"):
			printerr(level, ": FAILED")
			continue
		for step in 44:
			game.advance_frame()
		var eye: Vector3 = game.last_frame.camera.eye
		var aim: Vector3 = game.last_frame.camera.look
		if Profiles.SITES.has(level):
			eye = Profiles.SITES[level][0][0]
			aim = Profiles.SITES[level][0][1]
		var direction := Vector3(aim.x - eye.x, 0, aim.z - eye.z).normalized()
		var right := direction.cross(Vector3.UP)
		var state := PackedStringArray()
		for actor: Dictionary in game.last_frame.get("actors", []):
			if int(actor.get("player", 0)) > 0:
				state.append(str(actor.get("position")))
		var level_shapes: Array = game.scene_info.static_meshes
		placement._level = level
		placement._surveyed_floor.clear()
		placement._collect_floors(level_shapes, [[eye, aim, eye.y - 0.5, 12.0]])
		print("SITE ", level, " eye=", eye, " aim=", aim, " player=", state, " far=", placement._outer_edge(level_shapes, eye, direction))
		for depth: float in [0.75, 1.25, 1.9, 2.7, 3.3, 4.5, 5.6]:
			var row := PackedStringArray()
			for lateral: float in [-4.0, -3.1, -2.4, -1.6, -0.9, 0.9, 1.6, 2.4, 3.1, 4.0]:
				var sample := eye + direction * depth + lateral * right
				var height := placement._ground_height(sample, eye.y - 0.6, 12)
				if is_finite(height):
					row.append("%.2f@%.2f/%.2f" % [height, sample.x, sample.z])
				else:
					row.append("none")
			print("Y ", depth, " ", " ".join(row))
		await process_frame
	placement.free()
	quit()

