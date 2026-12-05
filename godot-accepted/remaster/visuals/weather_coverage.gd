extends RefCounted
## Sample upward-facing outdoor surfaces in world space. The topmost solid
## surface in a cell blocks rain beneath roofs, bridges and tunnels.


static func rain_origins(meshes: Array, spacing: float) -> PackedVector3Array:
	var cells: Dictionary[Vector2i, Vector3] = {}
	for mesh: Dictionary in meshes:
		if int(mesh.get("blend", 0)) > 1:
			continue
		var vertices: PackedVector3Array = mesh["vertices"]
		var indices: PackedInt32Array = mesh["indices"]
		for index: int in range(0, indices.size() - 2, 3):
			_fill_triangle(cells, vertices[indices[index]], vertices[indices[index + 1]],
				vertices[indices[index + 2]], spacing)
	var points := PackedVector3Array()
	for point: Vector3 in cells.values():
		points.append(point + Vector3.UP * 0.05)
	return points


static func _fill_triangle(cells: Dictionary[Vector2i, Vector3], a: Vector3, b: Vector3, c: Vector3, spacing: float) -> void:
	var u := Vector2(b.x - a.x, b.z - a.z)
	var v := Vector2(c.x - a.x, c.z - a.z)
	var area := u.cross(v)
	if area <= 0.00005:
		return
	var low := Vector2i(floori(minf(a.x, minf(b.x, c.x)) / spacing),
		floori(minf(a.z, minf(b.z, c.z)) / spacing))
	var high := Vector2i(ceili(maxf(a.x, maxf(b.x, c.x)) / spacing),
		ceili(maxf(a.z, maxf(b.z, c.z)) / spacing))
	for x: int in range(low.x, high.x):
		for z: int in range(low.y, high.y):
			var cell := Vector2i(x, z)
			var offset := Vector2(0.25 + float(posmod(hash(cell), 313)) / 626.0,
				0.25 + float(posmod(hash(Vector2i(z, x)), 317)) / 634.0)
			var horizontal := (Vector2(cell) + offset) * spacing
			var relative := horizontal - Vector2(a.x, a.z)
			var along_u := relative.cross(v) / area
			var along_v := u.cross(relative) / area
			if along_u < 0.0 or along_v < 0.0 or along_u + along_v > 1.0:
				continue
			var y := a.y + along_u * (b.y - a.y) + along_v * (c.y - a.y)
			if not cells.has(cell) or y > cells[cell].y:
				cells[cell] = Vector3(horizontal.x, y, horizontal.y)
