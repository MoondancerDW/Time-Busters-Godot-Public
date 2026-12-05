extends RefCounted
## The three VIQ01 dolmens rotate their authored aperture and light cone as a
## single mechanism. Read the live pose so jumps, saves and cutscenes agree.

const BEAM := preload("res://remaster/visuals/moon_stone_beam.gdshader")
const RUNE := preload("res://remaster/visuals/moon_stone_rune.gdshader")
const RECEIVER := preload("res://remaster/visuals/moon_stone_receiver.gdshader")

var lamps: Dictionary = {}
var _receiver_meshes: Dictionary = {}
var _time := 0.0

func clear() -> void:
	lamps.clear()
	_receiver_meshes.clear()
	_time = 0.0

func set_presentation_time(seconds: float) -> void:
	_time = seconds
	for lamp: Dictionary in lamps.values():
		if not lamp.enabled:
			continue
		for material: ShaderMaterial in lamp.materials:
			material.set_shader_parameter("phase_seconds", seconds)

func present(scene: Dictionary, enabled: bool, frame: Dictionary, nodes: Dictionary, native_material: Callable) -> void:
	if scene.get("level", "") != "VIQ01":
		return
	_time = float(frame.get("tick", 0)) / 30.0
	for actor: Dictionary in frame.get("actors", []):
		var source := int(actor.get("source_id", -1))
		if source not in [247, 248, 249]:
			continue
		var stock := nodes.get(int(actor.uid)) as Node3D
		if not is_instance_valid(stock):
			continue
		var parts: Array = actor.meshes
		var aperture_index := -1
		var beam_index := -1
		for index in mini(parts.size(), stock.get_child_count()):
			if int(parts[index].texture) == 19:
				aperture_index = index
			elif int(parts[index].texture) == 296 and int(parts[index].blend) == 3:
				beam_index = index
		if aperture_index < 0:
			continue
		var stone := stock.get_child(aperture_index) as MeshInstance3D
		var lamp: Dictionary = lamps.get(source, {})
		# The lower dolmen's original turn omits its cone while horizontal.
		# Extinguish both the carving and its projected light for those frames.
		if beam_index < 0:
			stone.material_overlay = null
			if not lamp.is_empty():
				if is_instance_valid(lamp.receiver):
					lamp.receiver.hide()
				lamp.enabled = false
			continue
		var cone := stock.get_child(beam_index) as MeshInstance3D
		if not enabled:
			if lamp.get("enabled", false):
				stone.material_overlay = null
				cone.material_override = native_material.call(parts[beam_index], false)
				if is_instance_valid(lamp.receiver):
					lamp.receiver.hide()
				lamp.enabled = false
			continue
		if lamp.is_empty() or not is_instance_valid(lamp.cone) or lamp.cone != cone:
			var normal_material: StandardMaterial3D = native_material.call(parts[aperture_index], false)
			lamp = _mount(cone, scene, actor, normal_material, source)
			lamps[source] = lamp
		var stone_material: StandardMaterial3D = lamp.stone_material
		if lamp.carving != stone_material.albedo_texture:
			lamp.carving = stone_material.albedo_texture
			lamp.materials[1].set_shader_parameter("carving", lamp.carving)
		var shape: Dictionary = parts[beam_index]
		var vertices: PackedVector3Array = shape.vertices
		var geometry_key := hash(vertices)
		if lamp.get("shape_key", -1) != geometry_key:
			var basis := _measure_aperture(vertices, shape.uvs)
			if basis.is_empty():
				continue
			for material: ShaderMaterial in lamp.materials:
				for key: String in basis:
					material.set_shader_parameter(key, basis[key])
			lamp.basis = basis
			lamp.shape_key = geometry_key
		lamp.enabled = true
		for material: ShaderMaterial in lamp.materials:
			material.set_shader_parameter("phase_seconds", _time)
		cone.material_override = lamp.materials[0]
		stone.material_overlay = lamp.materials[1]
		if is_instance_valid(lamp.receiver):
			lamp.receiver.layers = cone.layers
			lamp.receiver.show()

func _mount(cone: MeshInstance3D, scene: Dictionary, actor: Dictionary, stone_material: StandardMaterial3D, source: int) -> Dictionary:
	var materials: Array[ShaderMaterial] = []
	for shader: Shader in [BEAM, RUNE, RECEIVER]:
		var material := ShaderMaterial.new()
		material.shader = shader
		material.set_shader_parameter("phase_offset", (source - 247) * 1.73)
		materials.append(material)
	materials[1].set_shader_parameter("carving", stone_material.albedo_texture)
	# Native frustum culling can discard and reacquire an actor. Reuse the
	# receiver geometry across those mounts for the lifetime of this level.
	if not _receiver_meshes.has(source):
		_receiver_meshes[source] = _terrain_patch(scene.static_meshes, actor.position)
	var receiver: MeshInstance3D
	if _receiver_meshes[source] != null:
		receiver = MeshInstance3D.new()
		receiver.name = "MoonlightOnNativeStone"
		receiver.mesh = _receiver_meshes[source]
		receiver.material_override = materials[2]
		receiver.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cone.add_child(receiver)
	return {"cone":cone, "materials":materials, "receiver":receiver, "enabled":false,
		"stone_material":stone_material, "carving":stone_material.albedo_texture}

func _measure_aperture(vertices: PackedVector3Array, uvs: PackedVector2Array) -> Dictionary:
	if vertices.is_empty() or uvs.size() != vertices.size():
		return {}
	var inner := PackedVector3Array()
	var outer := PackedVector3Array()
	# Native V runs from the far rim (~0.008) to the aperture (~0.992).
	for index in vertices.size():
		if uvs[index].y > 0.96:
			inner.append(vertices[index])
		elif uvs[index].y < 0.04:
			outer.append(vertices[index])
	if inner.is_empty() or outer.is_empty():
		return {}
	var start := _ring_center(inner)
	var end := _ring_center(outer)
	var axis := start.direction_to(end)
	if axis.is_zero_approx():
		return {}
	var right := (inner[0] - start).slide(axis).normalized()
	return {"aperture":start, "beam_axis":axis, "beam_right":right, "beam_length":start.distance_to(end),
		"radii":Vector2(_radius(inner, start), _radius(outer, end))}

func _ring_center(points: PackedVector3Array) -> Vector3:
	var bounds := AABB(points[0], Vector3.ZERO)
	for point in points:
		bounds = bounds.expand(point)
	return bounds.get_center()

func _radius(points: PackedVector3Array, center: Vector3) -> float:
	var squared := 0.0
	for point in points:
		squared = maxf(squared, point.distance_squared_to(center))
	return sqrt(squared)

func _terrain_patch(sections: Array, pivot: Vector3) -> ArrayMesh:
	# Keep real receiver triangles within the complete rotating cone's sweep.
	# The shader clips and attenuates the projection in the current beam pose.
	var reach := Vector3.ONE * 2.55
	var region := AABB(pivot - reach, reach * 2.0)
	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	for section: Dictionary in sections:
		if int(section.get("blend", 0)) != 0:
			continue
		var points: PackedVector3Array = section.vertices
		var indices: PackedInt32Array = section.indices
		for index in range(0, indices.size(), 3):
			var a := points[indices[index]]
			var b := points[indices[index + 1]]
			var c := points[indices[index + 2]]
			var bounds := AABB(a, Vector3.ZERO).expand(b).expand(c)
			if not region.intersects(bounds):
				continue
			var normal := (c - a).cross(b - a).normalized()
			if normal.is_zero_approx():
				continue
			positions.append_array(PackedVector3Array([a, b, c]))
			normals.append_array(PackedVector3Array([normal, normal, normal]))
	if positions.is_empty():
		return null
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = positions
	arrays[Mesh.ARRAY_NORMAL] = normals
	var surface := ArrayMesh.new()
	surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return surface
