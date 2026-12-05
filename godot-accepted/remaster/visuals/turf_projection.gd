extends RefCounted
## Pure turf uses one repeating world-space pattern across mirrored native UV islands.
## Each static section keeps its native mesh for low-resolution graphics and custom art.
const TURF_KEY := "64x64-61bff5f532d1122f02d2d7c0"
const MIN_UP_COMPONENT := 0.70
const WorldLighting = preload("res://remaster/visuals/world_lighting.gd")

var _sections: Array[Dictionary] = []

func clear() -> void:
	_sections.clear()

func register(instance: MeshInstance3D, data: Dictionary, texture_key: String) -> void:
	if texture_key != TURF_KEY or int(data.get("texture_anim", -1)) >= 0 or int(data.get("blend", 0)) != 0:
		return
	var projected := _projected_mesh(data)
	if projected != null:
		_sections.append({"instance":instance, "native":instance.mesh, "projected":projected})

func apply(high_resolution: bool) -> void:
	for section: Dictionary in _sections:
		var instance: MeshInstance3D = section.instance
		var material := instance.material_override as StandardMaterial3D
		var texture: Texture2D = material.albedo_texture if material != null else null
		var use_projected: bool = high_resolution and texture != null and texture.get_meta("remaster_texture_source", "") == "bank"
		var selected: Mesh = section.projected if use_projected else section.native
		if instance.mesh != selected:
			instance.mesh = selected

static func _projected_mesh(data: Dictionary) -> ArrayMesh:
	var vertices: PackedVector3Array = data.vertices
	var indices: PackedInt32Array = data.indices
	var texcoords: PackedVector2Array = data.uvs
	if vertices.size() != texcoords.size():
		return null
	var projected_indices := PackedInt32Array()
	projected_indices.resize(indices.size())
	var positions := vertices.duplicate()
	# Regenerate from the original topology. Re-encoding packed GPU normals would
	# alter the light slightly, and splitting the topology first would crease it.
	var normals := WorldLighting.generate_normals(vertices, indices)
	var colors: PackedColorArray = data.get("colors", PackedColorArray()).duplicate()
	var uvs := texcoords.duplicate()
	var first_use := PackedByteArray()
	first_use.resize(vertices.size())
	var split_vertices := {}
	var changed := false
	for face in range(0, indices.size(), 3):
		var origin := vertices[indices[face]]
		var normal := (vertices[indices[face + 2]] - origin).cross(vertices[indices[face + 1]] - origin)
		var project := normal.y > 0.0 and normal.y * normal.y >= MIN_UP_COMPONENT * MIN_UP_COMPONENT * normal.length_squared()
		var mode := 2 if project else 1
		changed = changed or project
		for corner in range(face, face + 3):
			var source := indices[corner]
			var target := source
			# Only a vertex used by both native and projected faces needs a twin.
			if first_use[source] == 0:
				first_use[source] = mode
			elif first_use[source] != mode:
				if not split_vertices.has(source):
					split_vertices[source] = positions.size()
					positions.append(positions[source])
					normals.append(normals[source])
					if not colors.is_empty():
						colors.append(colors[source])
					uvs.append(texcoords[source])
				target = split_vertices[source]
			if project:
				var point := vertices[source]
				uvs[target] = Vector2(point.x, point.z) # One tile per native world metre.
			projected_indices[corner] = target
	if not changed:
		return null
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = positions
	arrays[Mesh.ARRAY_NORMAL] = normals
	if not colors.is_empty():
		arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = projected_indices
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result
