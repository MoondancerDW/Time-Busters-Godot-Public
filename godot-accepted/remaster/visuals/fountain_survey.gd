extends SceneTree
## Read-only inspection of the authored basin, moving actors and native render state.

const GameScene := preload("res://reference/main.tscn")
const CENTER := Vector3(-2.9, -3.616, -1.69)
const STEPS := [0, 1, 2, 15, 30, 60, 100, 179]

func _initialize() -> void:
	call_deferred("run")

func point(p: Vector3) -> Array:
	return [p.x, p.y, p.z]

func batch_info(mesh: Dictionary, near_basin: bool) -> Dictionary:
	var points: PackedVector3Array = mesh.get("vertices", PackedVector3Array())
	if points.is_empty():
		return {}
	var bounds := AABB(points[0], Vector3.ZERO)
	var nearby := 0
	for p in points:
		bounds = bounds.expand(p)
		if absf(p.y - CENTER.y) <= 1.45 and Vector2(p.x - CENTER.x, p.z - CENTER.z).length() <= 4.2:
			nearby += 1
	if near_basin and nearby == 0:
		return {}
	return {
		"name": mesh.get("name"),
		"texture": mesh.get("texture"),
		"link": mesh.get("texture_anim"),
		"blend": mesh.get("blend"),
		"bounds": [point(bounds.position), point(bounds.end)],
		"nearby": nearby,
		"first_vertices": Array(points.slice(0, 3)).map(point)
	}

func unobstructed_fraction(eye: Vector3, static_meshes: Array) -> float:
	var open := 0
	for x: float in [-5.6, -4.3, -2.9, -1.6, -0.2]:
		for z: float in [-0.4, -1.65, -3.0]:
			var target := Vector3(x, -3.59, z)
			var blocked := false
			for batch: Dictionary in static_meshes:
				if not str(batch.get("name", "")).begins_with("world10/") or batch.get("blend", 0) > 1:
					continue
				var vertices: PackedVector3Array = batch.vertices
				var indices: PackedInt32Array = batch.indices
				for index in range(0, indices.size(), 3):
					var hit: Variant = Geometry3D.segment_intersects_triangle(eye, target,
						vertices[indices[index]], vertices[indices[index + 1]], vertices[indices[index + 2]])
					if hit != null:
						blocked = true
						break
				if blocked:
					break
			if not blocked:
				open += 1
	return open / 15.0
func run() -> void:
	var game := GameScene.instantiate()
	game.auto_start = false
	game.automatic_simulation = false
	game.native_audio_enabled = false
	root.add_child(game)
	if not game.start_level("AZBOSS01", "RU"):
		push_error(game.last_error)
		quit(1)
		return

	var report := {"scenes": game.scene_info.keys(), "nearby_static": [], "camera_candidates": [], "frames": []}
	for mesh: Dictionary in game.scene_info.get("static_meshes", []):
		var details := batch_info(mesh, true)
		if not details.is_empty():
			report.nearby_static.append(details)

	for eye: Vector3 in [
		Vector3(-2.9, -2.35, 3.1), Vector3(-2.9, -2.1, 2.5), Vector3(-2.9, -2.14, 1.50),
		Vector3(-4.95, -2.20, 1.0), Vector3(-0.85, -2.10, 1.2), Vector3(-2.90, -2.2, -4.0),
		Vector3(-4.75, -2.25, -3.84), Vector3(-2.90, -2.28, -0.65)
	]:
		report.camera_candidates.append({"eye": point(eye),
			"clear_fraction": unobstructed_fraction(eye, game.scene_info.get("static_meshes", []))})
	for i in range(STEPS[-1] + 1):
		if i > 0:
			game.advance_frame(0, 0)
		if i not in STEPS:
			continue
		var frame: Dictionary = game.last_frame
		var camera: Dictionary = frame.get("camera", {})
		var detail := {"step": i, "tick": frame.get("tick"), "view": [
			point(camera.get("eye", Vector3.ZERO)), point(camera.get("look", Vector3.ZERO))],
			"zones": Array(frame.get("world_draw_zones", PackedInt32Array())),
			"actors": [], "effects": []}
		for actor: Dictionary in frame.get("actors", []):
			var pos: Vector3 = actor.get("position", Vector3.INF)
			if pos.distance_to(CENTER) > 6.25 and not actor.get("player", false):
				continue
			var debug: Dictionary = actor.get("research_debug", {})
			var record := {
				"id": actor.get("source_id"), "uid": actor.get("uid"), "chunk": actor.get("source_chunk"),
				"pos": point(pos), "yaw": debug.get("yaw"), "pitch": debug.get("pitch"),
				"state": actor.get("state"), "anim": actor.get("anim"), "anim_frame": actor.get("anim_frame"),
				"visible": actor.get("visible"), "meshes": []}
			for mesh: Dictionary in actor.get("meshes", []):
				record.meshes.append(batch_info(mesh, false))
			detail.actors.append(record)
		for mesh: Dictionary in frame.get("effects_meshes", []):
			var details := batch_info(mesh, true)
			if not details.is_empty():
				detail.effects.append(details)
		report.frames.append(detail)
		await process_frame
	print("FOUNTAIN_GEOMETRY")
	print(JSON.stringify(report))
	quit(0)

