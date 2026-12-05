extends RefCounted
## Contact follows the same triangles and shore mask as the visible water.
## Anchors near a falling sheet can also meet the sheet at torso height.

var _surfaces: Array[Dictionary] = []

func add_patch(a: Vector3, b: Vector3, c: Vector3, d: Vector3, mask: Image = null, lift: float = 0.009) -> void:
	_add(PackedVector3Array([a,b,c,d]), PackedInt32Array([0,1,3,0,3,2]), false, mask, lift)

func add_mesh(points: PackedVector3Array, indices: PackedInt32Array, curtain: bool = false, lift: float = 0.012) -> void:
	_add(points, indices, curtain, null, lift)

func clear() -> void:
	_surfaces.clear()

func _add(points: PackedVector3Array, indices: PackedInt32Array, curtain: bool, mask: Image, lift: float) -> void:
	if points.is_empty() or indices.is_empty():
		return
	var bounds := AABB(points[0], Vector3.ZERO)
	for p in points:
		bounds = bounds.expand(p)
	_surfaces.append({"bounds":bounds.grow(0.54), "points":points, "indices":indices, "curtain":curtain, "mask":mask, "lift":lift})

func intersect(foot: Vector3) -> Dictionary:
	for s: Dictionary in _surfaces:
		if not (s.bounds as AABB).has_point(foot):
			continue
		var hit := _on_surface(s, foot + Vector3.UP * 0.18 if s.curtain else foot)
		if not hit.is_empty():
			return hit
	return {}

func _on_surface(surface: Dictionary, sample: Vector3) -> Dictionary:
	var points: PackedVector3Array = surface.points
	var indices: PackedInt32Array = surface.indices
	var curtain: bool = surface.curtain
	for i in range(0, indices.size(), 3):
		var a := points[indices[i]]
		var b := points[indices[i + 1]]
		var c := points[indices[i + 2]]
		var n := (b - a).cross(c - a)
		if n.length_squared() < 0.0000001:
			continue
		n = n.normalized()
		if n.y < 0.0:
			n = -n
		var dist := (sample - a).dot(n)
		if (curtain and absf(dist) > 0.16) or (not curtain and (dist < -0.40 or dist > 0.07)):
			continue
		var center: Vector3
		if curtain:
			center = sample - n * dist
		else:
			if n.y < 0.16:
				continue
			center = sample - Vector3.UP * (dist / n.y)
		var bc := Geometry3D.get_triangle_barycentric_coords(center, a, b, c)
		if minf(bc.x, minf(bc.y, bc.z)) < -0.001:
			continue
		var mask: Image = surface.mask
		if mask != null:
			var uv := Vector2(bc.y + bc.z, bc.z) if i == 0 else Vector2(bc.y, bc.y + bc.z)
			var pixel := (Vector2(mask.get_size()) * uv).floor().clamp(Vector2.ZERO, Vector2(mask.get_size() - Vector2i.ONE))
			if mask.get_pixelv(Vector2i(pixel)).r < 0.55:
				continue
		return {"point":center, "normal":n, "curtain":curtain, "lift":surface.lift}
	return {}

