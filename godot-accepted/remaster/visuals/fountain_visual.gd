extends Node3D
## Adds ripples only to the water batches that the Golden Temple animation actually draws.

const WaterContacts := preload("res://remaster/visuals/water_contacts.gd")
const RippleShader := preload("res://remaster/visuals/fountain_ripples.gdshader")
const SOURCE_ACTOR := 230
const SOURCE_CHUNK := 136186
const ADDITIVE_BLEND := 3

var _contacts: WaterContacts
var _contact_pieces: Array = []
var _is_temple := false
var _ripple_material: ShaderMaterial
var _surfaces: Array[MeshInstance3D] = []
var _last_vertices: Array[PackedVector3Array] = []
var _last_indices: Array[PackedInt32Array] = []

func configure(scene_info: Dictionary) -> void:
	_is_temple = scene_info.get("level", "") == "AZBOSS01"
	for surface: MeshInstance3D in _surfaces:
		surface.hide()

func set_phase(seconds: float) -> void:
	if is_instance_valid(_contacts):
		_contacts.set_phase(seconds)
	if _ripple_material == null:
		_ripple_material = ShaderMaterial.new()
		_ripple_material.shader = RippleShader
		_ripple_material.render_priority = 2
	_ripple_material.set_shader_parameter("phase_seconds", seconds)

func present(frame: Dictionary) -> void:
	var count := 0
	if _is_temple:
		for actor: Dictionary in frame.get("actors", []):
			if actor.get("source_id") != SOURCE_ACTOR or actor.get("source_chunk") != SOURCE_CHUNK:
				continue
			if actor.get("visible", false) and actor.get("meshes_worldspace", false):
				for batch: Dictionary in actor.get("meshes", []):
					# The asset uses one animated additive texture exclusively for the basin.
					if batch.get("texture_anim", -1) >= 0 and batch.get("blend") == ADDITIVE_BLEND:
						var vertices: PackedVector3Array = batch.get("vertices", PackedVector3Array())
						var indices: PackedInt32Array = batch.get("indices", PackedInt32Array())
						if not vertices.is_empty() and not indices.is_empty():
							_show_surface(count, vertices, indices)
							count += 1
			break
	for index in range(count, _surfaces.size()):
		_surfaces[index].hide()

func present_contacts(frame: Dictionary, sound: bool) -> void:
	if _contacts == null:
		if _surfaces.is_empty():
			return
		_contacts = WaterContacts.new()
		add_child(_contacts)
	var pieces := []
	for i in _surfaces.size():
		if _surfaces[i].visible:
			pieces.append([_last_vertices[i],_last_indices[i]])
	if _contact_pieces != pieces:
		_contacts.surfaces.clear()
		for piece: Array in pieces:
			_contacts.surfaces.add_mesh(piece[0],piece[1])
		_contact_pieces = pieces
	_contacts.present(frame,null,sound)

func _show_surface(index: int, vertices: PackedVector3Array, indices: PackedInt32Array) -> void:
	if index >= _surfaces.size():
		if _ripple_material == null:
			set_phase(0.0)
		var surface := MeshInstance3D.new()
		surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		surface.material_override = _ripple_material
		add_child(surface)
		_surfaces.append(surface)
		_last_vertices.append(PackedVector3Array())
		_last_indices.append(PackedInt32Array())
	if _last_vertices[index] != vertices or _last_indices[index] != indices:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_INDEX] = indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		_surfaces[index].mesh = mesh
		_last_vertices[index] = vertices
		_last_indices[index] = indices
	_surfaces[index].show()

