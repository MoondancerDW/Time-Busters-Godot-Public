extends SceneTree
## Geometry and render evidence for the route on the surface of TRR01.
const GameScene := preload("res://reference/main.tscn")

func _initialize() -> void:
	call_deferred("run")

func vector(value: Vector3) -> Array:
	return [value.x, value.y, value.z]

func describe(batch: Dictionary) -> Dictionary:
	var positions: PackedVector3Array = batch.get("vertices", PackedVector3Array())
	var indices: PackedInt32Array = batch.get("indices", PackedInt32Array())
	var bounds := AABB()
	if not positions.is_empty():
		bounds = AABB(positions[0], Vector3.ZERO)
		for p: Vector3 in positions:
			bounds = bounds.expand(p)
	var planes := {}
	for i in range(0, indices.size() - 2, 3):
		var first := positions[indices[i]]
		var second := positions[indices[i + 1]]
		var third := positions[indices[i + 2]]
		var area := absf((second - first).cross(third - first).y) * 0.5
		if maxf(absf(first.y - second.y), absf(first.y - third.y)) < 0.034 and area > 0.001:
			var level := str(snappedf((first.y + second.y + third.y) / 3.0, 0.05))
			planes[level] = float(planes.get(level, 0.0)) + area
	var record := {
		"name": batch.get("name", ""),
		"texture": batch.get("texture", -1),
		"link": batch.get("texture_anim", -1),
		"blend": batch.get("blend", -1),
		"bounds_min": vector(bounds.position),
		"bounds_max": vector(bounds.end),
		"horizontal_area_by_height": planes,
		"vertices": positions.size(), "indices": indices.size(),
	}
	if str(batch.get("name", "")).contains("/link214/"):
		record["positions"] = []
		for pos: Vector3 in positions:
			record.positions.append(vector(pos))
		record["index_buffer"] = Array(indices)
	return record

func run() -> void:
	var game := GameScene.instantiate()
	game.auto_start = false
	game.automatic_simulation = false
	game.native_audio_enabled = false
	root.add_child(game)
	if not game.start_level("TRR01", "RU"):
		push_error(game.last_error)
		quit(1)
		return
	var result := {"static": [], "sky": [], "observed_frames": []}
	var water := (game as Node3D).find_child("RegionalRipples", true, false)
	var river: MeshInstance3D = water.call("surface_mesh", 0) if water != null and water.has_method("surface_mesh") else null
	if river != null:
		var waters := river.get_aabb()
		result["configured_shader_bounds"] = [vector(waters.position), vector(waters.end)]
		result["configured_shader"] = river.material_override.shader.resource_path
	for batch: Dictionary in game.scene_info.get("static_meshes", []):
		result.static.append(describe(batch))
	for batch: Dictionary in game.scene_info.get("sky_meshes", []):
		result.sky.append(describe(batch))
	for i in range(150):
		game.advance_frame(0, 0)
		if i not in [0, 22, 43, 79, 110, 149]:
			continue
		var frame: Dictionary = game.last_frame
		var cameras: Dictionary = frame.get("camera", {})
		var observed := {"tick": i + 1, "level": game.scene_info.get("level"), "camera": vector(cameras.get("eye", Vector3.ZERO)), "look": vector(cameras.get("look", Vector3.ZERO)), "mesh": []}
		var actors: Array = frame.get("actors", [])
		for a: Dictionary in actors:
			var meshes: Array = a.get("meshes", [])
			if not a.get("visible", false) or meshes.is_empty():
				continue
			observed.mesh.append({"uid": a.get("uid"), "source_id": a.get("source_id"), "position": vector(a.get("position", Vector3.ZERO)), "state": a.get("state"), "materials": meshes.map(func(m: Dictionary): return [m.get("texture", -1), m.get("texture_anim", -1), m.get("blend", -1)])})
		observed["effects"] = []
		for m: Dictionary in frame.get("effects_meshes", []):
			observed.effects.append(describe(m))
		result.observed_frames.append(observed)
		await process_frame
	print("RIVER_PROBE_START")
	print(JSON.stringify(result, "\t"))
	quit(0 if river != null else 2)

