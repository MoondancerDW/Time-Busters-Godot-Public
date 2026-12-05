extends RefCounted
## An unlit continuation of the ground under a native draw zone's scenery.

const CELL_SIZE := 5.0
const MIN_CLEARANCE := 0.18
const WIDTH := 90.0

static func build(world: Array, zone: int, sand: Color, haze: Color) -> ArrayMesh:
	var bounds := AABB()
	var found := false
	for batch: Dictionary in world:
		if int(batch.get("zone", -1)) != zone:
			continue
		for vertex: Vector3 in batch.vertices:
			if not found:
				bounds = AABB(vertex, Vector3.ZERO)
				found = true
			else:
				bounds = bounds.expand(vertex)
	if not found:
		return null

	# Stay below the entire authored zone, including its lowest approaches.
	var center := Vector2(bounds.get_center().x, bounds.get_center().z)
	var extent := Vector2(bounds.size.x, bounds.size.z) * 0.5
	var footprint := extent + Vector2.ONE * WIDTH
	var columns := ceili(footprint.x * 2.0 / CELL_SIZE)
	var rows := ceili(footprint.y * 2.0 / CELL_SIZE)
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for row in range(rows + 1):
		for column in range(columns + 1):
			var offset := (Vector2(float(column) / columns, float(row) / rows) * 2.0 - Vector2.ONE) * footprint
			var point := center + offset
			var outside := (offset.abs() - extent).max(Vector2.ZERO).length()
			var roll := sin(point.x * 0.16 + sin(point.y * 0.085)) * sin(point.y * 0.13 - point.x * 0.06)
			var carve := (0.50 + roll * 0.50) * (0.18 + smoothstep(0.0, 27.0, outside) * 1.15)
			vertices.append(Vector3(point.x, bounds.position.y - MIN_CLEARANCE - carve, point.y))
			var windward := sand.darkened(0.13).lerp(sand.lightened(0.10), roll * 0.5 + 0.5)
			colors.append(windward.lerp(haze, smoothstep(8.0, WIDTH, outside) * 0.76))
			if row < rows and column < columns:
				var first := row * (columns + 1) + column
				var below := first + columns + 1
				indices.append_array(PackedInt32Array([first, first + 1, below + 1, first, below + 1, below]))
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = vertices
	data[Mesh.ARRAY_COLOR] = colors
	data[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	return mesh
