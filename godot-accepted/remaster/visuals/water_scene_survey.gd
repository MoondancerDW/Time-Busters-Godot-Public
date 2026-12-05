extends SceneTree
## Compare the legacy water trigger planes with actually visible horizontal mesh batches.
## Shader placement still needs a color/geometry review in the live renderer.

const GAME := preload("res://reference/main.tscn")
const ZONE_SOURCE := "E:/TimeBusters/previews/regions/qa/zones.json"
const LEVELS := ["ARBOSS01", "ARCA04", "ARQ02", "AZBOSS01", "AZQ01", "GRANNY", "TRQ01", "TRQ02",
	"TRR01", "VICA01", "VICASG04", "VIQ01", "VIQ02"]

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var zones: Variant = JSON.parse_string(FileAccess.get_file_as_string(ZONE_SOURCE))
	if not zones is Dictionary:
		quit(2)
		return
	var game := GAME.instantiate()
	game.auto_start = false
	game.automatic_simulation = false
	game.native_audio_enabled = false
	root.add_child(game)
	var coverage := {}
	for level in LEVELS:
		if not game.start_level(level, "RU"):
			coverage[level] = {"error": game.last_error}
			continue
		var hits: Array = []
		for zone: Array in zones.get(level, []):
			var origin := Vector3(zone[0][0], zone[0][1], zone[0][2])
			var u := Vector3(zone[1][0], zone[1][1], zone[1][2]) - origin
			var v := Vector3(zone[3][0], zone[3][1], zone[3][2]) - origin
			var matches := _matches(game.scene_info.get("static_meshes", []), origin, u, v)
			hits.append({"origin": zone[0], "u": zone[1], "v": zone[3], "matches": matches})
		coverage[level] = hits
		await process_frame
	print(WATER_SURVEY_START)
	print(JSON.stringify(coverage, "\t"))
	quit(0)

const WATER_SURVEY_START := "WATER_GEOMETRY_SURVEY"

func _matches(array: Array, origin: Vector3, u: Vector3, v: Vector3) -> Array:
	var by_mesh := {}
	var local_u := u.normalized()
	var local_v := v.normalized()
	for batch: Dictionary in array:
		var positions: PackedVector3Array = batch.get("vertices", PackedVector3Array())
		var indices: PackedInt32Array = batch.get("indices", PackedInt32Array())
		var area := 0.0
		var nearest := INF
		var aggregate_y := 0.0
		var count := 0
		for i in range(0, indices.size() - 2, 3):
			var a := positions[indices[i]]
			var b := positions[indices[i + 1]]
			var c := positions[indices[i + 2]]
			var center := (a + b + c) / 3.0
			if maxf(absf(a.y - b.y), absf(a.y - c.y)) > 0.045:
				continue
			var gap := absf(center.y - origin.y)
			if gap > 0.11:
				continue
			var relative := center - origin
			var x := relative.dot(local_u)
			var z := relative.dot(local_v)
			if x < -0.45 or z < -0.45 or x > u.length() + 0.45 or z > v.length() + 0.45:
				continue
			area += absf((b - a).cross(c - a).y) * 0.5
			aggregate_y += center.y
			count += 1
			nearest = minf(nearest, gap)
		if area > 0.02:
			var name: String = batch.get("name", "")
			by_mesh[name] = {"name": name, "sum_area": snappedf(area, 0.001), "mean_y": snappedf(aggregate_y / maxf(count, 1.0), 0.001),
				"delta": snappedf(nearest, 0.001), "blend": batch.get("blend", 0), "texture": batch.get("texture", -1),
				"texture_anim": batch.get("texture_anim", -1), "triangles": count}
	var list := by_mesh.values()
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.sum_area > b.sum_area)
	return list.slice(0, 6)

