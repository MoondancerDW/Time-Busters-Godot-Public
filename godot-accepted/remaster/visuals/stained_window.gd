extends RefCounted
## The native actor owns the painted glass and its destruction. Frame the intact
## outer silhouette; the picture and coloured tracery remain on the native pane.
static func build(data: Dictionary, kind: String) -> Dictionary:
	var vertices: PackedVector3Array = data.vertices
	var indices: PackedInt32Array = data.indices
	if indices.size() < 18: return {}
	var inward := (vertices[indices[1]]-vertices[indices[0]]).cross(vertices[indices[2]]-vertices[indices[0]]).normalized()
	if absf(inward.y) > .18: return {}
	var lowest := INF
	for vertex in vertices:
		if absf((vertex-vertices[0]).dot(inward)) > .012: return {}
		lowest = minf(lowest,vertex.y)
	var boundary := {}
	for i in range(0,indices.size(),3):
		for j in 3:
			var a := indices[i+j]
			var b := indices[i+(j+1)%3]
			var ka := Vector3i((vertices[a]*1000).round())
			var kb := Vector3i((vertices[b]*1000).round())
			var pair := [ka,kb] if ka<kb else [kb,ka]
			if boundary.has(pair): boundary.erase(pair)
			else: boundary[pair]=Vector3i(a,b,indices[i+(j+2)%3])
	var edges := []
	var joins := {}
	for edge: Vector3i in boundary.values():
		var a := vertices[edge.x]
		var b := vertices[edge.y]
		# Both native textures meet along these horizontal lines.
		if absf(a.y-b.y)<.002 and (kind=="portrait" or absf(a.y-lowest)>.002): continue
		var tangent := (b-a).normalized()
		var inside := (vertices[edge.z]-a).slide(tangent).normalized()
		for vertex: Vector3 in [a,b]:
			var key := Vector3i((vertex*1000.0).round())
			joins[key] = Vector3(joins.get(key,Vector3.ZERO))+inside
		edges.append(edge)
	if edges.is_empty(): return {}
	var out := {"vertices":vertices.duplicate(),"indices":indices.duplicate(),
			"colors":data.colors.duplicate(),"uvs":data.uvs.duplicate()}
	# Sample original neutral lead rather than painting over the coloured glass.
	var sample_uv := Vector2(.3021,.9468) if kind=="border" else Vector2(.4948,.3906)
	var profile := [Vector3(-.064,.005,.66),Vector3(-.047,-.074,.96),Vector3(-.016,-.092,1.12),
			Vector3(.012,-.071,.83),Vector3(.027,-.018,.39),Vector3(.032,0,.52)]
	for edge: Vector3i in edges:
		for row in profile.size()-1:
			for corner in [Vector2i(edge.x,row),Vector2i(edge.y,row),Vector2i(edge.y,row+1),
					Vector2i(edge.x,row),Vector2i(edge.y,row+1),Vector2i(edge.x,row+1)]:
				var p: Vector3 = profile[corner.y]
				var vertex := vertices[corner.x]
				var into: Vector3 = joins[Vector3i((vertex*1000.0).round())].normalized()
				var tint: Color = data.colors[corner.x]*p.z
				tint.a = data.colors[corner.x].a
				out.indices.append(out.vertices.size())
				out.vertices.append(vertex+into*p.x+inward*p.y)
				out.uvs.append(sample_uv)
				out.colors.append(tint)
	return out
