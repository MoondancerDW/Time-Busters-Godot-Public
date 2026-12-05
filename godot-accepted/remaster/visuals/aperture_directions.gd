extends RefCounted
## Smooth the extrusion only across a shared edge of the same painted panel.
## A slightly twisted quad must still have one matching inset edge on both sides.
const SMOOTH_DOT := 0.94

static func build(data: Dictionary, vertical: bool) -> PackedVector3Array:
	var indices: PackedInt32Array = data.indices
	var points: PackedVector3Array = data.vertices
	var parent := PackedInt32Array()
	parent.resize(indices.size())
	var weights := PackedVector3Array()
	weights.resize(indices.size())
	var edges := {}
	var identities := {}
	# Keep UV islands independent even if a separate pane touches this wall.
	var ids := PackedInt32Array()
	for i in points.size():
		var vertex_key := [points[i], data.uvs[i]]
		ids.append(identities.get_or_add(vertex_key, identities.size()))
	for face in range(0, indices.size(), 3):
		var a := points[indices[face]]
		var weight := (points[indices[face+1]]-a).cross(points[indices[face+2]]-a)
		for j in 3:
			var corner := face+j
			var next := face+(j+1)%3
			parent[corner] = corner
			weights[corner] = weight
			var u := ids[indices[corner]]
			var v := ids[indices[next]]
			var key := Vector2i(mini(u,v), maxi(u,v))
			edges.get_or_add(key, []).append(Vector3i(corner,next,u))
	for uses: Array in edges.values():
		if uses.size() != 2:
			continue
		var first: Vector3i = uses[0]
		var second: Vector3i = uses[1]
		if first.z == second.z or weights[first.x].normalized().dot(weights[second.x].normalized()) < SMOOTH_DOT:
			continue
		# Opposite winding matches start to end. Separate skins, sharp corners
		# and non-manifold junctions retain their own extrusion direction.
		parent[_root(parent, first.x)] = _root(parent, second.y)
		parent[_root(parent, first.y)] = _root(parent, second.x)
	var sums := PackedVector3Array()
	sums.resize(indices.size())
	for i in indices.size():
		parent[i] = _root(parent, i)
		sums[parent[i]] += weights[i]
	var directions := PackedVector3Array()
	for i in indices.size():
		var axis := sums[parent[i]].normalized()
		if vertical:
			var horizontal := Vector3(axis.x, 0.0, axis.z)
			if horizontal.length_squared() > 0.4:
				axis = horizontal.normalized()
		directions.append(axis)
	return directions

static func _root(parent: PackedInt32Array, i: int) -> int:
	while parent[i] != i:
		parent[i] = parent[parent[i]]
		i = parent[i]
	return i
