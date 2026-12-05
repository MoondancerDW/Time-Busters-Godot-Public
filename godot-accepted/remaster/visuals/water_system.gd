extends Node3D
## Water presentation observes the original simulation's poses and leaves its physical volumes intact.
## A separate low-resolution render pass mirrors eligible geometry in selected single-camera views.

const WaterSurface := preload("res://remaster/visuals/water_shader.gdshader")
const AboveWater := preload("res://remaster/visuals/water_reflector.gdshader")
const WaterContacts := preload("res://remaster/visuals/water_contacts.gd")
const Waterfalls := preload("res://remaster/visuals/waterfall_surfaces.gd")
const WaterRun := preload("res://remaster/visuals/water_run.gd")
const PATCH_OFFSET := 0.018
const REFLECTION_HZ := 18.0
const REFLECTION_LAYER_LIMIT := 250
const REFLECTION_LEVELS := ["GRANNY", "VICA01", "VIQ01", "TRQ01", "TRQ02", "AZQ01", "ARCA04"]
const SURFACE_STYLES := {
	"pond": {
		"amplitude": 0.025, "wave_contrast": 0.28, "crest_width": 0.18, "surface_opacity": 0.92,
		"reflection_factor": 0.96, "depth_refraction": 0.42, "shore_glow": 0.26, "glint_strength": 0.58,
		"shore_color": Color("#42796e"),
	},
	"river": {
		"amplitude": 0.037, "wave_contrast": 0.52, "crest_width": 0.24, "surface_opacity": 0.92,
		"reflection_factor": 0.83, "depth_refraction": 0.47, "shore_glow": 0.33, "glint_strength": 0.60,
		"shore_color": Color("#549487"), "light_color": Color("#d4fff3"),
	},
	"sea": {
		"amplitude": 0.078, "wave_contrast": 0.61, "crest_width": 0.28, "surface_opacity": 0.98,
		"reflection_factor": 0.99, "depth_refraction": 0.09, "shore_glow": 0.43, "glint_strength": 0.63,
		"shore_color": Color("#328197"), "light_color": Color("#e1f5ff"),
	},
	"moon": {
		"amplitude": 0.060, "wave_contrast": 0.56, "crest_width": 0.34, "surface_opacity": 0.99,
		"reflection_factor": 0.93, "depth_refraction": 0.12, "shore_glow": 0.32, "glint_strength": 0.68,
		"shore_color": Color("#3d6a8b"), "light_color": Color("#b9d6ff"),
	},
	"palace": {
		"amplitude": 0.020, "wave_contrast": 0.38, "crest_width": 0.19, "surface_opacity": 0.92,
		"reflection_factor": 0.86, "depth_refraction": 0.59, "shore_glow": 0.24, "glint_strength": 0.65,
		"shore_color": Color("#4aafad"), "light_color": Color("#ffd7a2"), "light_vector": Vector3(-0.32, 0.65, 0.48),
	},
	"nocturnal_pond": {
		"amplitude": 0.020, "wave_contrast": 0.33, "crest_width": 0.26, "surface_opacity": 0.94,
		"reflection_factor": 0.99, "depth_refraction": 0.30, "shore_glow": 0.23, "glint_strength": 0.70,
		"shore_color": Color("#426a82"), "light_color": Color("#b4d2ff"),
	},
	"puddle": {
		"amplitude": 0.003, "wave_contrast": 0.19, "crest_width": 0.18, "surface_opacity": 0.57,
		"reflection_factor": 0.81, "depth_refraction": 0.11, "shore_glow": 0.16, "glint_strength": 0.46,
		"shore_color": Color("#685b57"), "light_color": Color("#ffd79d"),
	},
}
const STYLE_FOR_LEVEL := {
	"GRANNY": "pond", "AZQ01": "river", "VICA01": "sea", "VIQ01": "moon",
	"VIQ02": "moon", "ARCA04": "palace", "TRQ01": "pond", "TRQ02": "nocturnal_pond",
	"TRR01": "river",
}

var contacts: WaterContacts
var _falls := Waterfalls.new()
var _level_key := ""
var _water_meshes: Array[MeshInstance3D] = []
var _water_runs: Array[WaterRun] = []
var _source: Node3D
var _cameras: Array[Camera3D] = []
var _mirror: SubViewport
var _mirror_camera: Camera3D
var _mirror_root: Node3D
var _reflectors: Dictionary = {}
var _clip_materials: Dictionary = {}
var _plane_heights: Array[float] = []
var _reflecting := false
var _phase := 0.0
var _nearby_reflection := false
var _mirror_elapsed := 0.0
var _last_mirror_level := INF

func _ready() -> void:
	process_priority = 120
	set_process(false)

func configure(level: String, config: Dictionary) -> void:
	_clear()
	var level_key := level.to_upper()
	_level_key = level_key
	_falls = Waterfalls.new()
	_falls.configure(level_key)
	contacts = WaterContacts.new()
	contacts.name = "WaterContacts"
	add_child(contacts)
	_reflecting = bool(config.get("reflection_enabled", REFLECTION_LEVELS.has(level_key)))
	var style_name: String = str(config.get("water_style", STYLE_FOR_LEVEL.get(level_key, "pond")))
	var materials: Dictionary = SURFACE_STYLES.get(style_name, SURFACE_STYLES.pond)
	var all_patches: Array = Array(config.get("patches", [])).duplicate()
	all_patches.append_array(Array(config.get("decorative_patches", [])))
	for patch: Variant in all_patches:
		if patch is Array and patch.size() in [3, 4] and patch[0] is Vector3 and patch[1] is Vector3 and patch[2] is Vector3:
			_add_surface(patch, config, materials)
	for patch: Array in config.get("contact_patches", []):
		var corner: Vector3 = patch[3] if patch.size() == 4 else patch[1] + patch[2] - patch[0]
		contacts.surfaces.add_patch(patch[0], patch[1], patch[2], corner, null, _ripple_lift(config, materials))
	for layer: Dictionary in config.get("surface_layers", []):
		var surface_profile := config.duplicate()
		surface_profile.merge(layer, true)
		var layer_style: Dictionary = SURFACE_STYLES.get(surface_profile.get("water_style", style_name), materials)
		for patch: Array in layer.get("patches", []):
			_add_surface(patch, surface_profile, layer_style)
	for batch: Dictionary in config.get("authored_surfaces", []):
		_add_authored_surface(batch, config, materials)
	for impact: Dictionary in config.get("surface_impacts", []):
		_falls.add_surface_impact(self, impact.position, impact.size, impact.get("foam", materials.light_color))
	for run: Dictionary in config.get("water_runs", []):
		var run_profile := config.duplicate()
		run_profile.merge(run, true)
		var water_run := WaterRun.new()
		if water_run.configure(run.get("rows", []), materials, run_profile):
			water_run.name = "WaterRun%d" % _water_runs.size()
			_water_runs.append(water_run)
			add_child(water_run)
			var rows: Array = run.rows
			for i in range(1,rows.size()):
				contacts.surfaces.add_patch(rows[i-1][0],rows[i-1][1],rows[i][0],rows[i][1])
		else:
			water_run.free()
	var bank_strips: Variant = config.get("bank_strips", [])
	if bank_strips is Array:
		for strip: Variant in bank_strips:
			if strip is Array:
				var mesh := _build_bank_strip(strip)
				if mesh != null:
					_mount_surface(mesh, config, materials, strip[0][0].y)
					for i in range(1,strip.size()):
						contacts.surfaces.add_patch(strip[i-1][0], strip[i-1][1], strip[i][0], strip[i][1], null, _ripple_lift(config, materials))
	_refresh_processing()

func present_contacts(frame: Dictionary, actors: Dictionary, sound: bool) -> void:
	_falls.present(self,_level_key,frame.get("actors",[]),actors)
	contacts.present(frame,_falls.geometry,sound)

func _exit_tree() -> void:
	_falls.restore()

func surface_mesh(index: int) -> MeshInstance3D:
	return _water_meshes[index] if index >= 0 and index < _water_meshes.size() else null

func set_phase(seconds: float) -> void:
	if not is_finite(seconds):
		return
	_phase = seconds
	_falls.set_phase(seconds)
	if is_instance_valid(contacts):
		contacts.set_phase(seconds)
	for piece: MeshInstance3D in _water_meshes:
		var material := piece.material_override as ShaderMaterial
		material.set_shader_parameter("phase_seconds", _phase)
	for run: WaterRun in _water_runs:
		run.set_phase(seconds)

func set_reflection_context(game: Node3D, cameras: Array) -> void:
	if _source == game and _cameras == cameras:
		return
	_source = game
	_cameras.clear()
	for camera: Variant in cameras:
		if camera is Camera3D and is_instance_valid(camera):
			_cameras.append(camera)
	_disable_mirror()
	_refresh_processing()

func _clear() -> void:
	_falls.restore()
	_disable_mirror()
	_clip_materials.clear()
	_reflectors.clear()
	_plane_heights.clear()
	_water_meshes.clear()
	_water_runs.clear()
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	_mirror = null
	_mirror_camera = null
	_mirror_root = null

# Match the mesh offset and displaced crest. A shallow runoff has neither.
func _ripple_lift(config: Dictionary, style: Dictionary) -> float:
	return PATCH_OFFSET + float(config.get("amplitude", style.amplitude)) + 0.004

func _add_surface(patch: Array, config: Dictionary, style: Dictionary) -> void:
	var origin: Vector3 = patch[0]
	var axis_u: Vector3 = patch[1] - origin
	var axis_v: Vector3 = patch[2] - origin
	var far_right: Vector3 = patch[3] if patch.size() == 4 and patch[3] is Vector3 else origin + axis_u + axis_v
	if axis_u.length_squared() < 0.04 or axis_v.length_squared() < 0.04:
		return
	if absf(axis_u.y) > 0.05 or absf(axis_v.y) > 0.05 or absf(far_right.y - origin.y) > 0.05:
		return
	if not config.has("contact_patches"):
		var mask: Texture2D = config.get("shoreline_mask")
		contacts.surfaces.add_patch(origin, origin + axis_u, origin + axis_v, far_right, mask.get_image() if mask != null else null, _ripple_lift(config, style))
	_mount_surface(_build_grid(origin, axis_u, axis_v, far_right), config, style, origin.y)


func _add_authored_surface(batch: Dictionary, config: Dictionary, style: Dictionary) -> void:
	var positions: PackedVector3Array = batch.vertices.duplicate()
	if positions.is_empty():
		return
	contacts.surfaces.add_mesh(positions, batch.indices, false, 0.016 + float(config.get("amplitude", style.amplitude)))
	var coordinates := PackedVector2Array()
	for index in range(positions.size()):
		positions[index] += Vector3.UP * 0.012
		coordinates.append(Vector2(positions[index].x, positions[index].z))
	var surface_profile := config.duplicate()
	surface_profile["force_coverage"] = true
	var mesh := _mesh_from_grid(positions, coordinates, batch.indices)
	_mount_surface(mesh, surface_profile, style, mesh.get_aabb().get_center().y)


func _mount_surface(mesh: ArrayMesh, config: Dictionary, style: Dictionary, height: float) -> void:
	var material := ShaderMaterial.new()
	material.shader = WaterSurface
	material.render_priority = clampi(int(config.get("render_priority",8)),-128,127)
	for property: String in style:
		material.set_shader_parameter(property, style[property])
	for property: String in ["amplitude", "wave_contrast", "surface_opacity", "depth_refraction", "crest_width",
			"edge_width", "light_vector", "rain_amount", "light_transition", "light_transition_x_bounds",
			"reflection_factor", "reflection_blur", "glint_strength", "shore_glow", "authored_surface_reserve",
			"force_coverage", "edge_height_drop", "haze_distances", "haze_color"]:
		if config.has(property):
			material.set_shader_parameter(property, config[property])
	var shoreline: Variant = config.get("shoreline_mask")
	if shoreline is Texture2D:
		material.set_shader_parameter("shoreline_mask", shoreline)
		material.set_shader_parameter("uses_shoreline_mask", true)
	var direction: Vector2 = config.get("direction", Vector2(0.58, 0.82))
	material.set_shader_parameter("current", direction.normalized() if direction.length_squared() > 0.01 else Vector2.RIGHT)
	material.set_shader_parameter("deep_color", config.get("tone", Color("#225165")))
	material.set_shader_parameter("sky_color", config.get("sky", Color("#729cb1")))
	material.set_shader_parameter("wavelength", config.get("frequency", 2.0))
	material.set_shader_parameter("travel", config.get("speed", 1.1) * 1.82)
	material.set_shader_parameter("mean_height", height)
	material.set_shader_parameter("phase_seconds", _phase)
	var mesh_part := MeshInstance3D.new()
	mesh_part.name = "WaterSurface%d" % _water_meshes.size()
	mesh_part.mesh = mesh
	mesh_part.material_override = material
	mesh_part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh_part.extra_cull_margin = 0.2
	add_child(mesh_part)
	_plane_heights.append(height)
	_water_meshes.append(mesh_part)

func _build_grid(origin: Vector3, axis_u: Vector3, axis_v: Vector3, far_right: Vector3) -> ArrayMesh:
	var far_left := origin + axis_v
	var columns := clampi(ceili(maxf(axis_u.length(), (far_right - far_left).length()) * 2.2), 4, 100)
	var rows := clampi(ceili(axis_v.length() * 2.2), 4, 100)
	var verts: PackedVector3Array = []
	var uv: PackedVector2Array = []
	var indices: PackedInt32Array = []
	for row in range(rows + 1):
		for col in range(columns + 1):
			var coords := Vector2(float(col) / columns, float(row) / rows)
			var near_point := origin + axis_u * coords.x
			var far_point := far_left.lerp(far_right, coords.x)
			verts.append(near_point.lerp(far_point, coords.y) + Vector3.UP * PATCH_OFFSET)
			uv.append(coords)
			if col < columns and row < rows:
				var i := row * (columns + 1) + col
				var next := i + columns + 1
				indices.append_array([i, i + 1, next + 1, i, next + 1, next])
	return _mesh_from_grid(verts, uv, indices)

func _build_bank_strip(banks: Array) -> ArrayMesh:
	# Ordered [left, right] rows describe a non-overlapping channel at one level.
	# UV.y measures distance from the first row so the shore fade stays continuous.
	if banks.size() < 2 or banks.size() > 128:
		return null
	var left: PackedVector3Array = []
	var right: PackedVector3Array = []
	var distances: PackedFloat32Array = []
	var widest := 0.0
	var total := 0.0
	var height := 0.0
	var winding := 0.0
	for row: Variant in banks:
		if not row is Array or row.size() != 2 or not row[0] is Vector3 or not row[1] is Vector3:
			return null
		var a: Vector3 = row[0]
		var b: Vector3 = row[1]
		if not a.is_finite() or not b.is_finite():
			return null
		if left.is_empty():
			height = a.y
		if absf(a.y - height) > 0.05 or absf(b.y - height) > 0.05 or a.distance_squared_to(b) < 0.04:
			return null
		if not left.is_empty():
			var prev_a := left[-1]
			var prev_b := right[-1]
			var distance := (prev_a + prev_b).distance_to(a + b) * 0.5
			if distance < 0.02:
				return null
			var left_run := a - prev_a
			var right_run := b - prev_b
			var near_across := prev_b - prev_a
			var far_across := b - a
			if winding == 0.0:
				winding = signf(near_across.cross(left_run).y)
			# The four corners must advance with the same winding, avoiding folds.
			for across: Vector3 in [near_across, far_across]:
				if winding * across.cross(left_run).y <= 0.000001 or winding * across.cross(right_run).y <= 0.000001:
					return null
			total += distance
		left.append(a)
		right.append(b)
		distances.append(total)
		widest = maxf(widest, a.distance_to(b))

	var columns := clampi(ceili(widest * 2.2), 4, 48)
	var positions: PackedVector3Array = []
	var uv: PackedVector2Array = []
	var indices: PackedInt32Array = []
	for segment in range(left.size() - 1):
		var run := distances[segment + 1] - distances[segment]
		var subdivisions := clampi(ceili(run * 2.2), 1, 24)
		for step in range(subdivisions + 1):
			if segment > 0 and step == 0:
				continue
			var progress := float(step) / subdivisions
			var side_a := left[segment].lerp(left[segment + 1], progress)
			var side_b := right[segment].lerp(right[segment + 1], progress)
			var current_row := positions.size()
			var along := (distances[segment] + progress * run) / total
			for col in range(columns + 1):
				var across := float(col) / columns
				positions.append(side_a.lerp(side_b, across) + Vector3.UP * PATCH_OFFSET)
				uv.append(Vector2(across, along))
				if current_row > 0 and col > 0:
					var index := current_row + col - 1
					var above := index - columns - 1
					indices.append_array([above, above + 1, index + 1, above, index + 1, index])
	return _mesh_from_grid(positions, uv, indices)

func _mesh_from_grid(verts: PackedVector3Array, uv: PackedVector2Array, indices: PackedInt32Array) -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = indices
	var generated := ArrayMesh.new()
	generated.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return generated

func _refresh_processing() -> void:
	var ready_for_mirror := (
		_reflecting and not _water_meshes.is_empty() and DisplayServer.get_name() != "headless"
		and is_instance_valid(_source) and _cameras.size() == 1
	)
	_mirror_elapsed = 1.0
	set_process(ready_for_mirror)

func _disable_mirror() -> void:
	if is_instance_valid(_mirror):
		_mirror.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_nearby_reflection = false
	_last_mirror_level = INF
	for piece: MeshInstance3D in _water_meshes:
		var material := piece.material_override as ShaderMaterial
		material.set_shader_parameter("mirror_ready", false)

func _allocate_mirror() -> void:
	_mirror = SubViewport.new()
	_mirror.name = "CoastalReflection"
	_mirror.size = Vector2i(400, 225)
	_mirror.world_3d = World3D.new()
	_mirror.transparent_bg = true
	_mirror.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_mirror.gui_disable_input = true
	add_child(_mirror)
	_mirror_root = Node3D.new()
	_mirror.add_child(_mirror_root)
	_mirror_camera = Camera3D.new()
	var background := Environment.new()
	background.background_mode = Environment.BG_COLOR
	background.background_color = Color.TRANSPARENT
	_mirror_camera.environment = background
	_mirror_root.add_child(_mirror_camera)
	_mirror_camera.make_current()
	for piece: MeshInstance3D in _water_meshes:
		var material := piece.material_override as ShaderMaterial
		material.set_shader_parameter("mirror", _mirror.get_texture())

func _process(delta: float) -> void:
	if _cameras.size() != 1 or not is_instance_valid(_cameras[0]):
		_disable_mirror()
		set_process(false)
		return
	var camera := _cameras[0]
	var eye := camera.global_position
	if not eye.is_finite() or camera.get_viewport() == null:
		return
	var index := _nearest_body(eye)
	if index < 0 or eye.y - _plane_heights[index] < 0.045:
		if _nearby_reflection:
			_disable_mirror()
		return
	if not is_instance_valid(_mirror):
		_allocate_mirror()
	var plane := _plane_heights[index]
	_mirror_elapsed += delta
	if _mirror_elapsed >= 1.0 / REFLECTION_HZ or plane != _last_mirror_level:
		_mirror_elapsed = 0.0
		_sync_reflectors(plane, eye)
		_set_mirror_camera(camera, eye, plane)
		_mirror.render_target_update_mode = SubViewport.UPDATE_ONCE
		_nearby_reflection = true
		_last_mirror_level = plane
		var projection := _mirror_camera.get_camera_projection() * Projection(_mirror_camera.get_camera_transform().affine_inverse())
		for piece: MeshInstance3D in _water_meshes:
			var material := piece.material_override as ShaderMaterial
			material.set_shader_parameter("mirror_projection", projection)
			material.set_shader_parameter("camera_owner", eye)
			material.set_shader_parameter("mirror_height", plane)
			material.set_shader_parameter("mirror_ready", _reflectors.size() > 0)
	# SubViewport affects the same camera on the following rendered frame.

func _nearest_body(eye: Vector3) -> int:
	var best_index := -1
	var best_distance := 16.0 * 16.0
	for i in range(_water_meshes.size()):
		var box := _water_meshes[i].get_aabb()
		var closest := Vector3(clampf(eye.x, box.position.x, box.end.x), _plane_heights[i], clampf(eye.z, box.position.z, box.end.z))
		var rating := eye.distance_squared_to(closest)
		if rating < best_distance:
			best_distance = rating
			best_index = i
	return best_index

func _set_mirror_camera(camera: Camera3D, eye: Vector3, plane: float) -> void:
	var view_size := camera.get_viewport().get_visible_rect().size
	var scale := minf(0.34, 560.0 / maxf(1.0, view_size.x))
	_mirror.size = Vector2i(view_size * scale).max(Vector2i(128, 72))
	var direction := -camera.global_basis.z
	var mirrored_direction := Vector3(direction.x, -direction.y, direction.z)
	var up := camera.global_basis.y
	var mirrored_up := Vector3(-up.x, up.y, -up.z)
	_mirror_camera.position = Vector3(eye.x, 2.0 * plane - eye.y, eye.z)
	_mirror_camera.look_at(_mirror_camera.position + mirrored_direction, mirrored_up)
	_mirror_camera.keep_aspect = camera.keep_aspect
	_mirror_camera.projection = camera.projection
	_mirror_camera.size = camera.size
	_mirror_camera.fov = camera.fov
	_mirror_camera.near = maxf(0.04, camera.near)
	_mirror_camera.far = minf(camera.far, 190.0)

func _sync_reflectors(plane: float, eye: Vector3) -> void:
	if not is_instance_valid(_source):
		return
	if plane != _last_mirror_level:
		_clip_materials.clear()
	var seen := {}
	for child: Node in _source.find_children("*", "MeshInstance3D", true, false):
		var mesh := child as MeshInstance3D
		if not _eligible(mesh, plane, eye) or seen.size() >= REFLECTION_LAYER_LIMIT:
			continue
		var identifier := mesh.get_instance_id()
		var copy: MeshInstance3D = _reflectors.get(identifier)
		if not is_instance_valid(copy):
			copy = MeshInstance3D.new()
			copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_mirror_root.add_child(copy)
			_reflectors[identifier] = copy
		seen[identifier] = true
		copy.mesh = mesh.mesh
		copy.global_transform = mesh.global_transform
		copy.material_override = _reflection_material(mesh.material_override, plane)
		if mesh.material_override == null:
			for i in range(mesh.mesh.get_surface_count()):
				var surface_material := mesh.get_surface_override_material(i)
				if surface_material == null:
					surface_material = mesh.mesh.surface_get_material(i)
				copy.set_surface_override_material(i, _reflection_material(surface_material, plane))
	for identifier: int in _reflectors.keys():
		if not seen.has(identifier):
			_reflectors[identifier].queue_free()
			_reflectors.erase(identifier)

func _eligible(mesh: MeshInstance3D, plane: float, eye: Vector3) -> bool:
	if mesh.material_override is ShaderMaterial and mesh.material_override.shader == Waterfalls.Curtain:
		return false
	if mesh.mesh == null or not mesh.is_visible_in_tree() or is_ancestor_of(mesh) or (mesh.layers & (1 << 19)) != 0:
		return false
	if mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
		return false
	var bounds := mesh.global_transform * mesh.get_aabb()
	if bounds.end.y < plane + 0.015 or bounds.get_center().distance_squared_to(eye) > 190.0 * 190.0:
		return false
	var surface := mesh.material_override as BaseMaterial3D
	if surface != null and surface.transparency in [BaseMaterial3D.TRANSPARENCY_ALPHA, BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS]:
		return false
	return true

func _reflection_material(original: Material, plane: float) -> Material:
	if original is ShaderMaterial:
		return original
	var key := original.get_instance_id() if original != null else -1
	var pigment: Texture2D = original.albedo_texture if original is BaseMaterial3D else null
	if _clip_materials.has(key):
		var binding: Dictionary = _clip_materials[key]
		if binding.pigment != pigment:
			binding.material.set_shader_parameter("pigmentation", pigment)
			binding.pigment = pigment
		return binding.material
	var clip := ShaderMaterial.new()
	clip.shader = AboveWater
	clip.set_shader_parameter("plane_height", plane)
	if original is BaseMaterial3D:
		clip.set_shader_parameter("pigmentation", pigment)
		clip.set_shader_parameter("pigment_tint", original.albedo_color)
		clip.set_shader_parameter("vertex_colors", original.vertex_color_use_as_albedo)
		if original.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
			clip.set_shader_parameter("alpha_cutoff", original.alpha_scissor_threshold)
	_clip_materials[key] = {"material":clip,"pigment":pigment}
	return clip

