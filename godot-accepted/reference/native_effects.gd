extends Node3D
## Pool the rendered meshes supplied by the native effect and shadow queues.

const WATER_DECAL_PRIORITY := 10

var _instances: Array[MeshInstance3D] = []
var _previous: Array[Dictionary] = []
var _water_materials: Dictionary = {}
var _create_instance: Callable
var _build_mesh: Callable
var _get_material: Callable
var _same_geometry: Callable


func configure(create_instance: Callable, build_mesh: Callable, get_material: Callable,
		same_geometry: Callable) -> void:
	_create_instance = create_instance
	_build_mesh = build_mesh
	_get_material = get_material
	_same_geometry = same_geometry


func present(meshes: Array) -> void:
	var drawn := 0
	for data: Dictionary in meshes:
		if drawn == _instances.size():
			var instance: MeshInstance3D = _create_instance.call(data, false)
			if instance == null:
				continue
			instance.material_override = _ordered_material(data, instance.material_override)
			add_child(instance)
			_instances.append(instance)
			_previous.append(data)
		else:
			var instance := _instances[drawn]
			var previous := _previous[drawn]
			if not bool(_same_geometry.call(previous, data)) or previous.get("effect_kind") != data.get("effect_kind"):
				instance.mesh = _build_mesh.call(data)
				instance.material_override = _ordered_material(data, _get_material.call(data, false))
				_previous[drawn] = data
			instance.visible = instance.mesh != null
		drawn += 1
	for index: int in range(drawn, _instances.size()):
		_instances[index].hide()


func _ordered_material(data: Dictionary, original: Material) -> Material:
	# The native ground queue contains effects emitted on the water surface.
	# Composite these after water while keeping ordinary geometry depth tests.
	if original == null or data.get("effect_kind") != "ground":
		return original
	if not _water_materials.has(original):
		var ordered := original.duplicate() as Material
		ordered.render_priority = WATER_DECAL_PRIORITY
		_water_materials[original] = ordered
	return _water_materials[original]


func refresh_materials() -> void:
	_water_materials.clear()
	for i in _previous.size():
		var data := _previous[i]
		_instances[i].material_override = _ordered_material(data, _get_material.call(data, false))

func clear_effects() -> void:
	for instance: MeshInstance3D in _instances:
		remove_child(instance)
		instance.queue_free()
	_instances.clear()
	_previous.clear()
	_water_materials.clear()
