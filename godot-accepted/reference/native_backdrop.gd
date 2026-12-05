extends CanvasLayer
## Render the authored backdrop with a private depth buffer, before the world.

const SKY_LAYER := 20
const SKY_MASK := 1 << (SKY_LAYER - 1)
const BACKGROUND_LAYER := -10
# The keep places its lower puzzle rooms separately from the exterior playfield.
const SKY_CEILING_BY_LEVEL := {"VIBOSS01": -6.0}
# This Moon Valley sky batch contains the dome and eight separate distant peaks.
const MOON_FJORD_SKY_BATCH := "sky87360/tex364"
const MOON_SKY_TRIANGLES := 356
const MOON_PEAK_TRIANGLES := 114
const MOON_PEAK_MIN_RADIUS_SQUARED := 26.9 * 26.9
const MOON_PEAK_MAX_RADIUS_SQUARED := 27.4 * 27.4
const SunsetSky := preload("res://remaster/visuals/sunset_sky.gdshader")
const ScenicSky := preload("res://remaster/visuals/scenic_sky.gdshader")

var _target: SubViewport
var _camera: Camera3D
var _image: TextureRect
var _black: Environment
var _composite: Environment
var _world_camera: Camera3D
var _world_environment: WorldEnvironment
var _scenic_sky: MeshInstance3D
var _sky_ceiling := -INF


func configure(world_camera: Camera3D) -> void:
	_world_camera = world_camera
	layer = BACKGROUND_LAYER
	_black = Environment.new()
	_black.background_mode = Environment.BG_COLOR
	_black.background_color = Color.BLACK
	_composite = Environment.new()
	_composite.background_mode = Environment.BG_CANVAS
	_composite.background_canvas_max_layer = BACKGROUND_LAYER
	_world_environment = WorldEnvironment.new()
	_world_environment.name = "NativeWorldEnvironment"
	add_child(_world_environment)

	_target = SubViewport.new()
	_target.name = "BackdropViewport"
	_target.world_3d = _world_camera.get_viewport().find_world_3d()
	add_child(_target)
	_camera = Camera3D.new()
	_camera.name = "BackdropCamera"
	_camera.environment = _black
	_camera.current = true
	_camera.cull_mask = SKY_MASK
	_target.add_child(_camera)
	_world_camera.set_cull_mask_value(SKY_LAYER, false)

	_image = TextureRect.new()
	_image.name = "BackdropImage"
	_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_image.texture = _target.get_texture()
	add_child(_image)
	_image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_world_camera.get_viewport().size_changed.connect(_resize)
	_resize()
	set_active(false, _world_camera.far)


func _resize() -> void:
	var size := Vector2i(_world_camera.get_viewport().get_visible_rect().size)
	_target.size = size.max(Vector2i(2, 2))


func prepare_mesh(instance: MeshInstance3D, level := "", source_name := "") -> void:
	instance.layers = SKY_MASK
	if level == "VIQ01" and source_name == MOON_FJORD_SKY_BATCH:
		var fjord_sky := _moon_fjord_sky(instance.mesh)
		if fjord_sky != null:
			instance.set_meta("stock_sky_mesh", instance.mesh)
			instance.set_meta("fjord_sky_mesh", fjord_sky)


static func _moon_fjord_sky(mesh: Mesh) -> ArrayMesh:
	if mesh == null or mesh.get_surface_count() != 1:
		return null
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if indices.size() != MOON_SKY_TRIANGLES * 3:
		return null
	var dome_indices := PackedInt32Array()
	for i in range(0, indices.size(), 3):
		if _is_moon_peak_vertex(vertices[indices[i]]) and _is_moon_peak_vertex(vertices[indices[i + 1]]) and _is_moon_peak_vertex(vertices[indices[i + 2]]):
			continue
		dome_indices.append(indices[i])
		dome_indices.append(indices[i + 1])
		dome_indices.append(indices[i + 2])
	if dome_indices.size() != (MOON_SKY_TRIANGLES - MOON_PEAK_TRIANGLES) * 3:
		return null
	arrays[Mesh.ARRAY_INDEX] = dome_indices
	var dome := ArrayMesh.new()
	dome.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return dome


static func _is_moon_peak_vertex(vertex: Vector3) -> bool:
	var radius_squared := Vector2(vertex.x, vertex.z).length_squared()
	return vertex.y >= -2.5 and vertex.y <= 4.0 and radius_squared >= MOON_PEAK_MIN_RADIUS_SQUARED and radius_squared <= MOON_PEAK_MAX_RADIUS_SQUARED


func set_scenic_sky(sky: Node3D, direction: Vector3, palette: PackedColorArray, remaster_enabled: bool) -> void:
	var use_gradient := palette.size() == 2
	var active := use_gradient or not direction.is_zero_approx()
	if is_instance_valid(_scenic_sky) and _scenic_sky.get_parent() != sky:
		_scenic_sky = null
	if active and not is_instance_valid(_scenic_sky):
		var dome := SphereMesh.new()
		dome.radius = 24.0
		dome.height = 48.0
		dome.radial_segments = 48
		dome.rings = 24
		_scenic_sky = MeshInstance3D.new()
		_scenic_sky.name = "ScenicSky"
		_scenic_sky.mesh = dome
		_scenic_sky.material_override = ShaderMaterial.new()
		_scenic_sky.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		prepare_mesh(_scenic_sky)
		sky.add_child(_scenic_sky)
	for mesh: MeshInstance3D in sky.get_children():
		mesh.visible = active if mesh == _scenic_sky else not active
		if mesh.has_meta("fjord_sky_mesh"):
			mesh.mesh = mesh.get_meta("fjord_sky_mesh" if remaster_enabled else "stock_sky_mesh")
	if not active:
		return
	var material := _scenic_sky.material_override as ShaderMaterial
	material.shader = ScenicSky if use_gradient else SunsetSky
	_scenic_sky.extra_cull_margin = 512.0 if use_gradient else 0.0
	if use_gradient:
		material.set_shader_parameter("zenith_color", palette[0])
		material.set_shader_parameter("horizon_color", palette[1])
	else:
		material.set_shader_parameter("sun_direction", direction)


func set_active(active: bool, far_clip: float) -> void:
	_image.visible = active
	_target.render_target_update_mode = SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED
	_world_environment.environment = _composite if active else _black
	_camera.far = far_clip


func configure_sky_visibility(level: String, remaster_enabled: bool) -> void:
	_sky_ceiling = float(SKY_CEILING_BY_LEVEL.get(level, -INF)) if remaster_enabled else -INF
	_camera.cull_mask = sky_mask_at(_world_camera.global_position)


func sky_mask_at(eye: Vector3) -> int:
	return 0 if eye.y < _sky_ceiling else SKY_MASK


func follow() -> void:
	_camera.near = _world_camera.near
	_camera.fov = _world_camera.fov
	_camera.keep_aspect = _world_camera.keep_aspect
	_camera.global_transform = _world_camera.global_transform
	_camera.cull_mask = sky_mask_at(_world_camera.global_position)
