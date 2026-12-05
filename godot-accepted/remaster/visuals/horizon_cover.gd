extends RefCounted
## Classifies camera positions beneath native roof triangles for exterior scenery.
## The per-level roof material slots live with the scenery profile.

const CELL_SIZE := 2.0
const COVER_DEPTH := 4.0
const OFFSET := 0.20
const SAMPLES := [Vector3.ZERO, Vector3(OFFSET, 0, 0), Vector3(-OFFSET, 0, 0),
	Vector3(0, 0, OFFSET), Vector3(0, 0, -OFFSET)]

var _cells: Dictionary = {}


func configure(world: Array, roof_materials: Array) -> void:
	_cells.clear()
	if roof_materials.is_empty():
		return
	for surface: Dictionary in world:
		if int(surface.get("blend", -1)) != 0 or not roof_materials.has(int(surface.get("texture", -1))):
			continue
		var vertices: PackedVector3Array = surface.vertices
		var indices: PackedInt32Array = surface.indices
		for i in range(0, indices.size() - 2, 3):
			var a := vertices[indices[i]]
			var b := vertices[indices[i + 1]]
			var c := vertices[indices[i + 2]]
			var normal := (b - a).cross(c - a).normalized()
			if absf(normal.y) < 0.35:
				continue
			var first := cell(a.min(b).min(c))
			var last := cell(a.max(b).max(c))
			var triangle := PackedVector3Array([a, b, c])
			for x in range(first.x, last.x + 1):
				for z in range(first.y, last.y + 1):
					var key := Vector2i(x, z)
					if not _cells.has(key):
						_cells[key] = []
					_cells[key].append(triangle)


func is_configured() -> bool:
	return not _cells.is_empty()


func covers(eye: Vector3) -> bool:
	var hits := 0
	# A majority around the eye keeps the doorway edge stable on slanted roofs.
	for offset: Vector3 in SAMPLES:
		var origin := eye + offset + Vector3.UP * 0.05
		var endpoint := origin + Vector3.UP * COVER_DEPTH
		for triangle: PackedVector3Array in _cells.get(cell(origin), []):
			if Geometry3D.segment_intersects_triangle(origin, endpoint, triangle[0], triangle[1], triangle[2]) is Vector3:
				hits += 1
				break
		if hits >= 3:
			return true
	return false


static func cell(position: Vector3) -> Vector2i:
	return Vector2i(floori(position.x / CELL_SIZE), floori(position.z / CELL_SIZE))
