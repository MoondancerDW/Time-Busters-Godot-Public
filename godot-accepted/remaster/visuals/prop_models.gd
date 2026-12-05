extends Node3D
## Optional visual-only GLB skins for authored rigid props.
const MAX_FILE_BYTES := 24 * 1024 * 1024
const MAX_PARTS := 48
const MAX_TRIANGLES := 50000
const TURNS_TO_RADIANS := TAU / 4096.0

var _scene_key := ""
var _folders: Array[String] = []
var _templates: Dictionary[String, Array] = {}
var _instances: Dictionary[int, Node3D] = {}


func set_scene(level: String, language: String, enabled: bool) -> void:
	var key := "%s/%s" % [language, level] if enabled else ""
	if _scene_key == key:
		return
	for instance: Node3D in _instances.values():
		var stock: Node3D = instance.get_meta("stock", null)
		if is_instance_valid(stock) and instance.visible:
			stock.show()
		remove_child(instance)
		instance.queue_free()
	_instances.clear()
	_templates.clear()
	_folders.clear()
	_scene_key = key
	if not enabled or language not in ["RU", "EN"] or not level.is_valid_identifier():
		return
	for group: String in [language, "shared"]:
		var candidate := "user://remaster/models/%s/%s" % [group, level]
		if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(candidate)):
			_folders.append(candidate)


func present(actors: Array, native_nodes: Dictionary) -> void:
	if _folders.is_empty():
		return
	var seen := {}
	for actor: Dictionary in actors:
		var uid := int(actor.get("uid", -1))
		var stock: Node3D = native_nodes.get(uid)
		if stock == null:
			continue
		var replacement: Node3D = _instances.get(uid)
		var position: Vector3 = actor.get("position", Vector3.INF)
		if not stock.visible or not position.is_finite():
			if replacement != null:
				replacement.hide()
				seen[uid] = true
			continue
		var source := int(actor.get("source_id", -1))
		var chunk := int(actor.get("source_chunk", -1))
		if source < 0 or chunk < 0 or bool(actor.get("player", false)):
			continue
		var key := "%d-%d" % [source, chunk]
		if replacement != null and replacement.get_meta("source") != key:
			_remove_instance(uid)
			replacement = null
		if replacement == null:
			if not _templates.has(key):
				_templates[key] = _load_parts(key)
			if _templates[key].is_empty():
				continue
			replacement = _mount(_templates[key], key)
			_instances[uid] = replacement
		replacement.position = position
		var angles: Dictionary = actor.get("research_debug", {})
		replacement.rotation = Vector3(-float(angles.get("pitch", 0)), float(angles.get("yaw", 0)),
			-float(angles.get("roll", 0))) * TURNS_TO_RADIANS
		replacement.set_meta("origin", position)
		replacement.set_meta("stock", stock)
		if stock.get_child_count():
			var part := stock.get_child(0) as MeshInstance3D
			if part != null:
				for mesh: MeshInstance3D in replacement.get_children():
					mesh.layers = part.layers
		replacement.show()
		stock.hide()
		seen[uid] = true
	for uid: int in _instances.keys():
		if not seen.has(uid):
			_remove_instance(uid)


func show_review_actor(uid: int, stock: Node3D, shown: bool) -> void:
	var replacement: Node3D = _instances.get(uid)
	if replacement != null:
		replacement.visible = shown
	stock.visible = shown and replacement == null

func apply_offset(uid: int, offset: Vector3) -> void:
	var instance: Node3D = _instances.get(uid)
	if instance != null:
		instance.position = instance.get_meta("origin", Vector3.ZERO) + offset


func _remove_instance(uid: int) -> void:
	var instance: Node3D = _instances[uid]
	_instances.erase(uid)
	remove_child(instance)
	instance.queue_free()


func _load_parts(key: String) -> Array:
	for folder: String in _folders:
		var path := folder.path_join(key + ".glb")
		if not FileAccess.file_exists(path):
			continue
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null or file.get_length() > MAX_FILE_BYTES:
			continue
		var document := GLTFDocument.new()
		var state := GLTFState.new()
		if document.append_from_buffer(file.get_buffer(file.get_length()), "", state) != OK:
			continue
		var imported: Node = document.generate_scene(state)
		if imported == null:
			continue
		var parts: Array = []
		_collect_meshes(imported, Transform3D.IDENTITY, parts)
		imported.free()
		if not parts.is_empty() and parts.size() <= MAX_PARTS:
			return parts
	return []


func _collect_meshes(node: Node, inherited: Transform3D, parts: Array) -> void:
	var pose: Transform3D = inherited
	if node is Node3D:
		pose *= node.transform
	if node is MeshInstance3D and node.mesh != null:
		var bounds: AABB = node.mesh.get_aabb()
		if not bounds.is_finite() or bounds.get_longest_axis_size() > 100.0 or node.mesh.get_faces().size() / 3 > MAX_TRIANGLES:
			return
		parts.append({"mesh": node.mesh, "transform": pose})
	for child: Node in node.get_children():
		if parts.size() > MAX_PARTS:
			return
		_collect_meshes(child, pose, parts)


func _mount(parts: Array, key: String) -> Node3D:
	var instance := Node3D.new()
	instance.set_meta("source", key)
	for part: Dictionary in parts:
		var mesh := MeshInstance3D.new()
		mesh.mesh = part.mesh
		mesh.transform = part.transform
		instance.add_child(mesh)
	add_child(instance)
	return instance
