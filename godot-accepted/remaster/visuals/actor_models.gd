extends Node3D
## User GLB visuals driven by authored TOD part slots. Game actors and contacts stay native.

const MOD_ROOT := "user://remaster/actors"
const MAX_FILE_BYTES := 32 * 1024 * 1024
const MAX_METADATA_BYTES := 16 * 1024
const MAX_GLTF_JSON_BYTES := 2 * 1024 * 1024
const MAX_GLTF_NODES := 1024
const MAX_MESHES := 256
const MAX_TRIANGLES := 250000
const MAX_TOD_PART := 255
const HEROES := {2: "bugs", 3: "taz"}

var _scene_key := ""
var _scene_folders: Array[String] = []
var _hero_folders: Array[String] = []
var _wants_pose := false
var _templates: Dictionary = {}
var _instances: Dictionary = {}


func set_scene(level: String, language: String, enabled: bool) -> void:
	var key := "%s/%s" % [language, level] if enabled else ""
	if _scene_key == key:
		return
	for uid: int in _instances.keys():
		_remove_instance(uid, true)
	_templates.clear()
	_scene_folders.clear()
	_hero_folders.clear()
	_wants_pose = false
	_scene_key = key
	if not enabled or language not in ["RU", "EN"] or not level.is_valid_identifier():
		return
	for profile: String in [language, "shared"]:
		var scene := MOD_ROOT.path_join(profile).path_join(level)
		var shared_heroes := MOD_ROOT.path_join(profile).path_join("global")
		if _has_glb(scene):
			_scene_folders.append(scene)
		if _has_glb(shared_heroes):
			_hero_folders.append(shared_heroes)
	_wants_pose = not _scene_folders.is_empty() or not _hero_folders.is_empty()


func wants_native_pose() -> bool:
	return _wants_pose


func has_replacement(uid: int) -> bool:
	var instance: Dictionary = _instances.get(uid, {})
	return not instance.is_empty() and bool(instance.node.visible)


func present(actors: Array, native_nodes: Dictionary) -> void:
	if not _wants_pose:
		return
	var seen := {}
	for entry: Variant in actors:
		if not entry is Dictionary:
			continue
		var actor: Dictionary = entry
		var actor_uid: Variant = actor.get("uid")
		if not actor_uid is int or actor_uid < 0:
			continue
		var uid: int = actor_uid
		var stock := native_nodes.get(uid) as Node3D
		if not is_instance_valid(stock) or stock.is_queued_for_deletion():
			continue
		var loaded: Dictionary = _instances.get(uid, {})
		if not stock.visible:
			if not loaded.is_empty():
				loaded.node.hide()
				seen[uid] = true
			continue
		var choice := _choose(actor, actor.get("actor_model_pose"))
		if choice.is_empty():
			continue
		seen[uid] = true
		if not loaded.is_empty() and loaded.path != choice.path:
			_remove_instance(uid)
			loaded = {}
		if loaded.is_empty():
			loaded = _mount(uid, choice)
			if loaded.is_empty():
				continue
			_instances[uid] = loaded
		var root: Transform3D = choice.root
		var stock_mesh := _first_stock_mesh(stock)
		var layer := 1
		if stock_mesh != null:
			root.origin += stock_mesh.position
			layer = stock_mesh.layers
		loaded.origin = root
		loaded.stock = stock
		var node: Node3D = loaded.node
		node.transform = root
		_apply_pose(loaded, choice.parts)
		for mesh: MeshInstance3D in loaded.meshes:
			mesh.layers = layer
		node.show()
		stock.hide()
	for uid: int in _instances.keys():
		if not seen.has(uid):
			_remove_instance(uid)


func show_review_actor(uid: int, stock: Node3D, shown: bool) -> void:
	var loaded: Dictionary = _instances.get(uid, {})
	if loaded.is_empty():
		return
	loaded.node.visible = shown
	stock.hide()


func apply_offset(uid: int, offset: Vector3) -> void:
	var loaded: Dictionary = _instances.get(uid, {})
	if loaded.is_empty() or not loaded.node.visible:
		return
	var base: Transform3D = loaded.origin
	base.origin += offset
	loaded.node.transform = base


static func _has_glb(path: String) -> bool:
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(path)):
		return false
	for file: String in DirAccess.get_files_at(path):
		if file.get_extension().to_lower() == "glb":
			return true
	return false


func _candidates(actor: Dictionary, suffix: String) -> Array[String]:
	var paths: Array[String] = []
	var source: Variant = actor.get("source_id")
	var chunk: Variant = actor.get("source_chunk")
	if source is int and chunk is int and source >= 0 and chunk >= 0:
		var exact := "%d-%d%s.glb" % [source, chunk, suffix]
		for folder: String in _scene_folders:
			paths.append(folder.path_join(exact))
	if actor.get("player") == true and source is int and HEROES.has(source):
		var global_name := str(HEROES[source]) + suffix + ".glb"
		for folder: String in _hero_folders:
			paths.append(folder.path_join(global_name))
	return paths


func _choose(actor: Dictionary, raw_pose: Variant) -> Dictionary:
	if not raw_pose is Dictionary:
		return {}
	var pose: Dictionary = raw_pose
	var root: Variant = pose.get("root")
	var parts: Variant = pose.get("parts")
	if not _is_invertible_pose(root) or not parts is Array or parts.size() > MAX_TOD_PART:
		return {}
	var variant: Variant = actor.get("actor_mod_variant", "")
	if not variant is String or (not variant.is_empty() and not variant.is_valid_identifier()):
		return {}
	var suffix: String = "" if variant.is_empty() else "-" + variant
	var available: Variant
	for path: String in _candidates(actor, suffix):
		if not _templates.has(path):
			_templates[path] = _load_template(path, not variant.is_empty())
		var template: Dictionary = _templates[path]
		if template.is_empty():
			continue
		if available == null:
			available = _valid_parts(parts)
			if available.size() != parts.size():
				return {}
		if _compatible(template, pose, available):
			return {"path": path, "template": template, "parts": available, "root": root}
	return {}


static func _is_invertible_pose(pose: Variant) -> bool:
	if not pose is Transform3D or not pose.is_finite():
		return false
	var determinant: float = pose.basis.determinant()
	return is_finite(determinant) and absf(determinant) >= 1e-12


static func _valid_parts(parts: Array) -> Dictionary:
	var available := {}
	for part: Variant in parts:
		if not part is Dictionary:
			return {}
		var part_id: Variant = part.get("id")
		var transform: Variant = part.get("transform")
		var object: Variant = part.get("object", -1)
		if not part_id is int or part_id < 1 or part_id > MAX_TOD_PART or available.has(part_id):
			return {}
		if not transform is Transform3D or not transform.is_finite() or not part.get("visible") is bool:
			return {}
		if not object is int or object < -1:
			return {}
		available[part_id] = part
	return available


static func _compatible(template: Dictionary, pose: Dictionary, parts: Dictionary) -> bool:
	var options: Dictionary = template.options
	for field: String in ["model_asset", "skeleton_asset", "model_objects"]:
		if options.has(field):
			var actual: Variant = pose.get(field)
			if not actual is int or int(options[field]) != actual:
				return false
	if parts.size() < int(options.get("min_parts", 0)):
		return false
	if template.kind == "root":
		return true
	var visible := 0
	for part_id: int in template.part_ids:
		if not parts.has(part_id):
			return false
		var part: Dictionary = parts[part_id]
		if part.visible:
			if template.kind == "skin" and not _is_invertible_pose(part.transform):
				return false
			visible += 1
		elif template.kind == "skin" and int(part.get("object", -1)) >= 0:
			# A single skinned mesh cannot separately hide a switched-off TOD object.
			return false
	return visible >= maxi(1, int(options.get("min_visible_parts", 1)))


func _mount(uid: int, choice: Dictionary) -> Dictionary:
	var template: Dictionary = choice.template
	var node := Node3D.new()
	node.name = "ActorMod_%d" % uid
	var meshes: Array[MeshInstance3D] = []
	var pivots := {}
	var skeleton: Skeleton3D = null
	if template.kind == "parts":
		for spec: Dictionary in template.mesh_specs:
			var id: int = spec.part_id
			if not pivots.has(id):
				var pivot := Node3D.new()
				pivot.name = "part_%d" % id
				node.add_child(pivot)
				pivots[id] = pivot
			var mesh := MeshInstance3D.new()
			mesh.mesh = spec.mesh
			mesh.transform = spec.transform
			mesh.material_override = spec.material
			for surface: int in spec.overrides.size():
				mesh.set_surface_override_material(surface, spec.overrides[surface])
			pivots[id].add_child(mesh)
			meshes.append(mesh)
	else:
		var model: Node = template.packed.instantiate()
		if model == null:
			node.free()
			return {}
		node.add_child(model)
		if template.kind == "skin":
			skeleton = model.get_node_or_null(template.skeleton_path) as Skeleton3D
			if skeleton == null:
				node.free()
				return {}
		for path: NodePath in template.mesh_paths:
			var mesh := model.get_node_or_null(path) as MeshInstance3D
			if mesh != null:
				meshes.append(mesh)
	if meshes.is_empty():
		node.free()
		return {}
	add_child(node)
	return {"node": node, "meshes": meshes, "pivots": pivots, "skeleton": skeleton, "path": choice.path,
		"template": template, "stock": null, "origin": Transform3D.IDENTITY}


static func _apply_pose(loaded: Dictionary, available: Dictionary) -> void:
	if loaded.template.kind == "parts":
		for id: int in loaded.pivots:
			var pivot: Node3D = loaded.pivots[id]
			var part: Dictionary = available[id]
			pivot.transform = part.transform
			pivot.visible = bool(part.get("visible", false))
	elif loaded.template.kind == "skin":
		var skeleton: Skeleton3D = loaded.skeleton
		var node: Node3D = loaded.node
		var into_skeleton := skeleton.global_transform.affine_inverse() * node.global_transform
		for binding: Dictionary in loaded.template.bones:
			var native: Transform3D = available[binding.part_id].transform
			if _is_invertible_pose(native):
				skeleton.set_bone_global_pose(binding.bone, into_skeleton * native)


static func _first_stock_mesh(stock: Node3D) -> MeshInstance3D:
	for child: Node in stock.get_children():
		if child is MeshInstance3D:
			return child
	return null


func _remove_instance(uid: int, restore_stock := false) -> void:
	var loaded: Dictionary = _instances[uid]
	_instances.erase(uid)
	var stock: Node3D = loaded.stock
	var node: Node3D = loaded.node
	if restore_stock and node.visible and is_instance_valid(stock):
		stock.show()
	remove_child(node)
	node.queue_free()


static func _load_template(path: String, explicit_variant: bool) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var length := file.get_length()
	if length < 20 or length > MAX_FILE_BYTES:
		return {}
	var data := file.get_buffer(length)
	if not _safe_glb(data):
		return {}
	var options := _options(path.get_basename() + ".json")
	if options.has("invalid"):
		return {}
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if document.append_from_buffer(data, "", state) != OK:
		return {}
	var imported := document.generate_scene(state)
	if imported == null:
		return {}
	var template := _parse_scene(imported, options, explicit_variant)
	imported.free()
	return template


static func _safe_glb(data: PackedByteArray) -> bool:
	if data.size() < 20 or data.decode_u32(0) != 0x46546c67 or data.decode_u32(4) != 2 or data.decode_u32(8) != data.size():
		return false
	var json_length := int(data.decode_u32(12))
	if json_length < 2 or json_length > MAX_GLTF_JSON_BYTES or 20 + json_length > data.size() or data.decode_u32(16) != 0x4e4f534a:
		return false
	var model: Variant = JSON.parse_string(data.slice(20, 20 + json_length).get_string_from_utf8())
	if not model is Dictionary:
		return false
	for field: String in ["nodes", "buffers", "images"]:
		var values: Variant = model.get(field, [])
		if not values is Array or values.size() > MAX_GLTF_NODES:
			return false
		for item: Variant in values:
			if not item is Dictionary or item.has("uri"):
				return false
	return true


static func _options(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > MAX_METADATA_BYTES:
		return {"invalid": true}
	var values: Variant = JSON.parse_string(file.get_as_text())
	if not values is Dictionary:
		return {"invalid": true}
	for key: String in ["model_asset", "skeleton_asset", "model_objects", "min_parts", "min_visible_parts"]:
		if values.has(key) and not _nonnegative_integer(values[key]):
			return {"invalid": true}
	if values.has("mode") and values.mode not in ["native", "root"]:
		return {"invalid": true}
	for field: String in ["parts", "bones"]:
		if not values.has(field):
			continue
		if not values[field] is Dictionary or values[field].size() > MAX_TOD_PART:
			return {"invalid": true}
		for alias: String in values[field]:
			var id: Variant = values[field][alias]
			if alias.is_empty() or not _nonnegative_integer(id) or id < 1 or id > MAX_TOD_PART:
				return {"invalid": true}
	return values


static func _nonnegative_integer(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) >= 0.0 \
		and float(value) <= 65535.0 and float(value) == floorf(float(value))


static func _parse_scene(imported: Node, options: Dictionary, explicit_variant: bool) -> Dictionary:
	var meshes: Array[MeshInstance3D] = []
	var skeletons: Array[Skeleton3D] = []
	_collect_nodes(imported, meshes, skeletons)
	if meshes.is_empty() or meshes.size() > MAX_MESHES:
		return {}
	var indices := 0
	for mesh: MeshInstance3D in meshes:
		var geometry := mesh.mesh as ArrayMesh
		if geometry == null:
			return {}
		var bounds := geometry.get_aabb()
		if not bounds.is_finite() or bounds.get_longest_axis_size() > 100.0:
			return {}
		for surface: int in geometry.get_surface_count():
			var count := geometry.surface_get_array_index_len(surface)
			indices += count if count > 0 else geometry.surface_get_array_len(surface)
			if indices > MAX_TRIANGLES * 3:
				return {}
	# Root mode mounts the authored scene as-is and follows only the actor transform.
	if str(options.get("mode", "native")) == "root" or explicit_variant:
		return _pack_scene(imported, options, meshes)
	if skeletons.is_empty():
		var segments: Array = []
		var aliases: Dictionary = options.get("parts", {})
		var matches := {}
		_collect_segments(imported, Transform3D.IDENTITY, -1, aliases, matches, segments)
		for alias: String in aliases:
			if int(matches.get(alias, 0)) != 1:
				return {}
		var ids := {}
		for spec: Dictionary in segments:
			if spec.part_id < 1:
				return {}
			ids[spec.part_id] = true
		if not ids.is_empty():
			return {"kind": "parts", "mesh_specs": segments, "part_ids": ids.keys(), "options": options}
	elif skeletons.size() == 1:
		var skeleton := skeletons[0]
		var has_skin := false
		for mesh: MeshInstance3D in meshes:
			if mesh.skin == null:
				continue
			if mesh.get_node_or_null(mesh.skeleton) != skeleton:
				return {}
			has_skin = true
		if has_skin:
			return _pack_skin(imported, options, meshes, skeleton)
	return {}


static func _collect_nodes(node: Node, meshes: Array[MeshInstance3D], skeletons: Array[Skeleton3D]) -> void:
	if node is MeshInstance3D and node.mesh != null:
		meshes.append(node)
	if node is Skeleton3D:
		skeletons.append(node)
	for child: Node in node.get_children():
		if child is AnimationPlayer or child is AnimationTree or child is Camera3D or child is Light3D:
			child.free()
		else:
			_collect_nodes(child, meshes, skeletons)


static func _pack_scene(imported: Node, options: Dictionary, meshes: Array[MeshInstance3D]) -> Dictionary:
	var to_visit: Array[Node] = [imported]
	while not to_visit.is_empty():
		var node := to_visit.pop_back() as Node
		for child: Node in node.get_children():
			child.owner = imported
			to_visit.append(child)
	var packed := PackedScene.new()
	if packed.pack(imported) != OK:
		return {}
	var mesh_paths: Array[NodePath] = []
	for mesh: MeshInstance3D in meshes:
		mesh_paths.append(imported.get_path_to(mesh))
	return {"kind": "root", "packed": packed, "mesh_paths": mesh_paths, "options": options}


static func _pack_skin(imported: Node, options: Dictionary, meshes: Array[MeshInstance3D], skeleton: Skeleton3D) -> Dictionary:
	var ids := {}
	var bones: Array[Dictionary] = []
	var names: Dictionary = options.get("bones", {})
	var count := skeleton.get_bone_count()
	if count > MAX_TOD_PART:
		return {}
	var matched := 0
	for bone: int in count:
		var name := String(skeleton.get_bone_name(bone))
		var id := _part_id(name)
		if names.has(name):
			id = int(names[name])
			matched += 1
		if id < 1:
			continue
		ids[id] = true
		var depth := 0
		var parent := skeleton.get_bone_parent(bone)
		while parent >= 0:
			depth += 1
			parent = skeleton.get_bone_parent(parent)
		bones.append({"bone": bone, "part_id": id, "depth": depth})
	if ids.is_empty() or matched != names.size():
		return {}
	bones.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.depth) < int(b.depth))
	var template := _pack_scene(imported, options, meshes)
	if not template.is_empty():
		template.kind = "skin"
		template.bones = bones
		template.part_ids = ids.keys()
		template.skeleton_path = imported.get_path_to(skeleton)
	return template


static func _part_id(name: String) -> int:
	if not name.begins_with("part_"):
		return -1
	var numeric := name.trim_prefix("part_")
	if not numeric.is_valid_int():
		return -1
	var id := numeric.to_int()
	return id if id >= 1 and id <= MAX_TOD_PART else -1


static func _collect_segments(node: Node, inherited: Transform3D, parent_id: int,
		aliases: Dictionary, matches: Dictionary, segments: Array) -> void:
	var offset := inherited
	var part_id := parent_id
	if node is Node3D:
		offset *= node.transform
		var name := String(node.name)
		var own_id := _part_id(name)
		if aliases.has(name):
			own_id = int(aliases[name])
			matches[name] = int(matches.get(name, 0)) + 1
		if own_id > 0:
			part_id = own_id
			offset = Transform3D.IDENTITY
	if node is MeshInstance3D and node.mesh != null:
		var overrides: Array[Material] = []
		for surface: int in node.get_surface_override_material_count():
			overrides.append(node.get_surface_override_material(surface))
		segments.append({"part_id": part_id, "transform": offset, "mesh": node.mesh,
			"material": node.material_override, "overrides": overrides})
	for child: Node in node.get_children():
		_collect_segments(child, offset, part_id, aliases, matches, segments)
