extends RefCounted
## Extract only batches whose original surfaces or shoreline ripples are known water.

const RIPPLE_BATCHES := {"AZCASG05": "world1/link272/2s", "VICASG04": "world1/link10/2s"}
const SHEET_BATCHES := {"AZCASG05": ["world1/link270", "world1/link273"]}


static func select_sources(level: String, meshes: Array) -> Dictionary:
	var ripple: String = RIPPLE_BATCHES.get(level, "")
	var sheet_names: Array = SHEET_BATCHES.get(level, [])
	if ripple.is_empty() and sheet_names.is_empty():
		return {}
	var rim: Array = []
	var sheets: Array = []
	for batch: Dictionary in meshes:
		var name: String = batch.get("name", "")
		if name == ripple and int(batch.get("blend", 0)) == 3:
			rim.append(batch)
		elif name in sheet_names and int(batch.get("texture_anim", -1)) >= 0:
			sheets.append(batch)
	return {"rim": rim, "sheets": sheets}


static func outer_ripple_outline(rim: Array) -> PackedVector2Array:
	var edges := {}
	for batch: Dictionary in rim:
		var vertices: PackedVector3Array = batch.vertices
		var indices: PackedInt32Array = batch.indices
		for index in range(0, indices.size(), 3):
			var a := _project(vertices[indices[index]])
			var b := _project(vertices[indices[index + 1]])
			var c := _project(vertices[indices[index + 2]])
			if a == b or b == c or c == a:
				continue
			for edge: Vector4i in [_edge(a, b), _edge(b, c), _edge(c, a)]:
				edges[edge] = int(edges.get(edge, 0)) + 1
	var neighbors := {}
	for edge: Vector4i in edges:
		if edges[edge] != 1:
			continue
		var a := Vector2i(edge.x, edge.y)
		var b := Vector2i(edge.z, edge.w)
		if not neighbors.has(a):
			neighbors[a] = []
		if not neighbors.has(b):
			neighbors[b] = []
		neighbors[a].append(b)
		neighbors[b].append(a)
	var seen := {}
	var largest := PackedVector2Array()
	var largest_area := 0.0
	for start: Vector2i in neighbors:
		if seen.has(start) or neighbors[start].size() != 2:
			continue
		var loop := PackedVector2Array()
		var current := start
		var last := start
		while not seen.has(current) and neighbors[current].size() == 2:
			seen[current] = true
			loop.append(Vector2(current) * 0.001)
			var next: Vector2i = neighbors[current][0] if neighbors[current][0] != last else neighbors[current][1]
			last = current
			current = next
		if current != start or loop.size() < 3:
			continue
		var area := 0.0
		for index in range(loop.size()):
			area += loop[index].cross(loop[(index + 1) % loop.size()])
		if absf(area) > largest_area:
			largest_area = absf(area)
			largest = loop
	return largest


static func _project(point: Vector3) -> Vector2i:
	# Weld the separately submitted ripple meshes at their native millimetre grid.
	return Vector2i(roundi(point.x * 1000.0), roundi(point.z * 1000.0))


static func _edge(a: Vector2i, b: Vector2i) -> Vector4i:
	if a.x < b.x or (a.x == b.x and a.y < b.y):
		return Vector4i(a.x, a.y, b.x, b.y)
	return Vector4i(b.x, b.y, a.x, a.y)
