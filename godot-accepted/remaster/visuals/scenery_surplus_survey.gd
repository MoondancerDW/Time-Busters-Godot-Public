extends SceneTree
## Light headless camera and floor scout for additional scenery profiles.
## It reads one real native scene at a time and creates no render targets.

const Scenery = preload("res://remaster/visuals/scenery.gd")
const Profiles = preload("res://remaster/visuals/scenery_profiles.gd")
const LEVELS: Array[String] = ["VICASG04", "VIR01", "AZCASG05", "AZQ02", "ARR01", "ARQ01", "TRR01"]

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var extension: GDExtension = load("res://native/tb_reference.gdextension")
	if extension == null or not extension.is_library_open():
		printerr("Scenery survey could not load the native extension")
		quit(2)
		return
	var bridge: RefCounted = ClassDB.instantiate("TbReferenceBridge")
	bridge.call("set_audio_output_enabled", false)
	var placement := Scenery.new()
	root.add_child(placement)
	var failed := false
	var verify := "--validate" in OS.get_cmdline_user_args()
	for level: String in LEVELS:
		var result: Dictionary = bridge.call("load_level", ProjectSettings.globalize_path("res://bundled/TimeBusters"), level, "RU")
		if not bool(result.get("ok", false)):
			printerr(level, " ", result)
			failed = true
			continue
		var scene: Dictionary = bridge.call("get_scene")
		if verify:
			placement.configure(scene, true, true)
			var stats := placement.statistics()
			if Profiles.SITES.has(level):
				var site: Array = Profiles.SITES[level][0]
				stats["visible_background_samples"] = _sample_visibility(placement.get_node_or_null("RegionBackdrop"), scene["static_meshes"], site)
				stats["visible_foreground_samples"] = _sample_visibility(placement.get_node_or_null("ScenicForeground"), scene["static_meshes"], site)
			print("VERIFY ", level, " ", JSON.stringify(stats))
			if level == "ARR01" and not Profiles.BACKDROPS.has(level):
				print("DEFER ARR01: the sampled chase entrance is enclosed. Confirm an exterior sight line later in the race.")
			elif not Profiles.SITES.has(level) or not Profiles.BACKDROPS.has(level) or placement.required_far() <= 0.0:
				failed = true
			elif float(stats.get("first_backdrop", 0)) <= float(stats.get("stock_edge", 0)):
				failed = true
			elif int(stats.get("visible_background_samples", 0)) == 0:
				failed = true
			elif level in ["AZQ02", "ARQ01"] and int(stats.get("groups", 0)) < 4:
				failed = true
			elif level in ["VICASG04", "VIR01", "AZCASG05", "TRR01"] and int(stats.get("groups", 0)) != 0:
				failed = true
			if not placement.find_children("*", "CollisionObject3D", true, false).is_empty():
				failed = true
			placement.configure({}, false)
			if placement.get_child_count() != 0:
				failed = true
		else:
			_survey(placement, bridge, scene, level)
		await process_frame
	placement.queue_free()
	quit(1 if failed else 0)

func _sample_visibility(node: MeshInstance3D, world: Array, site: Array) -> int:
	if node == null:
		return 0
	var origin: Vector3 = site[0]
	var aim: Vector3 = site[1]
	var forward := (aim - origin).normalized()
	var right := forward.cross(Vector3.UP).normalized()
	var up := right.cross(forward).normalized()
	var mesh := node.mesh
	var count := 0
	for number in mesh.get_surface_count():
		var points: PackedVector3Array = mesh.surface_get_arrays(number)[Mesh.ARRAY_VERTEX]
		var stride := maxi(1, ceili(points.size() / 112.0))
		for i in range(0, points.size(), stride):
			var delta := node.global_transform * points[i] - origin
			var depth := forward.dot(delta)
			if depth < 0.03 or absf(delta.dot(right)) / depth > 0.98 or absf(delta.dot(up)) / depth > 0.60:
				continue
			if _is_open(world, origin, delta.normalized(), delta.length() - 0.003):
				count += 1
	return count

func _survey(placement: Node3D, bridge: RefCounted, scene: Dictionary, level: String) -> void:
	var samples := [44, 95, 145, 250, 390] if level in ["ARR01", "TRR01"] else [44, 95, 145]
	for number in range(int(samples.back()) + 1):
		var frame: Dictionary = bridge.call("step", 0, 0)
		if not samples.has(number):
			continue
		var camera: Dictionary = frame.get("camera", {})
		var eye: Vector3 = camera.get("eye", Vector3.ZERO)
		var aim: Vector3 = camera.get("look", Vector3.ZERO)
		var delta := aim - eye
		var forward := Vector3(delta.x, 0.0, delta.z).normalized()
		var zones: PackedInt32Array = frame.get("world_draw_zones", PackedInt32Array())
		var actors: Array = frame.get("actors", [])
		var player: Vector3 = actors[0].get("position", Vector3.INF) if not actors.is_empty() else Vector3.INF
		if forward.length_squared() < 0.5:
			print("VIEW ", level, " tick=", number, " sky/down vertical")
			continue
		var world: Array = scene.get("static_meshes", [])
		var edge: float = placement._outer_edge(world, eye, forward)
		print("VIEW ", level, " tick=", number, " eye=", eye, " aim=", aim, " player=", player, " edge=", snappedf(edge, 0.02), " zones=", zones)
		var openness := PackedStringArray()
		for turn: float in [-0.52, -0.26, 0.0, 0.26, 0.52]:
			var heading := forward.rotated(Vector3.UP, turn)
			var curve := ""
			for pitch: float in [0.0, 0.13, 0.25, 0.42]:
				curve += "o" if _is_open(world, eye, heading + Vector3.UP * pitch) else "x"
			openness.append(curve)
		print("OPEN ", level, " tick=", number, " sky rays=", " ".join(openness))
		if number != 44:
			continue
		placement._level = level
		placement._surveyed_floor.clear()
		placement._collect_floors(world, [[eye, aim, eye.y - 0.5, 12.0]])
		var side := forward.cross(Vector3.UP)
		for depth: float in [1.0, 1.8, 2.7, 3.7, 5.0, 6.2]:
			var row := PackedStringArray()
			for lateral: float in [-3.0, -2.2, -1.4, -0.8, 0.8, 1.4, 2.2, 3.0]:
				var horizontal := eye + forward * depth + side * lateral
				var floor_y: float = placement._ground_height(horizontal, eye.y - 0.5, 12.0)
				if is_finite(floor_y):
					row.append("%.2f@%.2f/%.2f" % [floor_y, horizontal.x, horizontal.z])
				else:
					row.append("-")
			print("FLOOR ", level, " d=", depth, " ", " ".join(row))

func _is_open(world: Array, origin: Vector3, direction: Vector3, length := INF) -> bool:
	for batch: Dictionary in world:
		if int(batch.get("blend", 0)) != 0:
			continue
		var vertices: PackedVector3Array = batch["vertices"]
		var triangles: PackedInt32Array = batch["indices"]
		for index in range(0, triangles.size() - 2, 3):
			var intersection: Variant = Geometry3D.ray_intersects_triangle(origin, direction, vertices[triangles[index]], vertices[triangles[index + 1]], vertices[triangles[index + 2]])
			if intersection != null and origin.distance_squared_to(Vector3(intersection)) <= length * length:
				return false
	return true

