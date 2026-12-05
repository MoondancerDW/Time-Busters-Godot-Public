extends SceneTree
func _initialize() -> void:
	run.call_deferred()

func first_hit(mesh: ArrayMesh, start: Vector3, finish: Vector3) -> float:
	var points := mesh.get_faces()
	var nearest := INF
	for i in range(0,points.size(),3):
		var point = Geometry3D.segment_intersects_triangle(start,finish,points[i],points[i+1],points[i+2])
		if point != null:
			nearest = minf(nearest,start.distance_to(point))
	return nearest

func run() -> void:
	var game = preload("res://reference/main.tscn").instantiate()
	game.auto_start=false
	game.automatic_simulation=false
	root.add_child(game)
	var source := OS.get_environment("TB_APERTURE_ANGLES")
	if source.is_empty():
		source = get_script().resource_path.get_base_dir().path_join("fixtures/aperture-angles.json")
	var angles: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(source))
	var checks := []
	var failures := []
	for level: String in angles:
		if not game.start_level(level,"RU"): quit(1); return
		for shot: Array in angles[level]:
			var eye := Vector3(shot[1][0],shot[1][1],shot[1][2])
			var target := Vector3(shot[2][0],shot[2][1],shot[2][2])
			var finish := target + eye.direction_to(target)*1.5
			var flat := INF
			var recessed := INF
			for facade: MeshInstance3D in game._facade_instances:
				flat = minf(flat,first_hit(facade.get_meta("flat_facade"),eye,finish))
				recessed = minf(recessed,first_hit(facade.get_meta("recessed_facade"),eye,finish))
			var diff := recessed-flat
			checks.append([level,shot[0],diff])
			if not is_finite(diff) or diff < 0.035 or diff > 1.1:
				failures.append([level,shot[0],diff])
	var file := FileAccess.open(OS.get_environment("TB_SURFACE_OUT").path_join("rays.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify({"measurements":checks,"failures":failures},"  "))
	file.close()
	print("Measured recess rays ",checks.size()," failures ",failures)
	game.free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
