extends Node
## Presents two views of a single simulation using a shared 3D world.

signal mode_changed(mode: String)
signal game_focus_changed(focused: bool)
signal secondary_input(event: InputEvent)

const SINGLE := "single"
const SIDE_BY_SIDE := "split_side_by_side"
const STACKED := "split_stacked"
const TWO_WINDOWS := "two_windows"
const MODES: PackedStringArray = ["single", "split_side_by_side", "split_stacked", "two_windows"]
const SKY_MASK := 1 << 19
const SKY_LAYER := -10
const MIN_VIEW := Vector2i(2, 2)
const FOCUS_DELAY_SECONDS := 0.12
const CAMERA_CUT_DISTANCE_SQUARED := 12.25

var mode := SINGLE
var _split_preference := SIDE_BY_SIDE
var _root: Window
var _native_camera: Camera3D
var _sky: Node3D
var _surfaces: Array[TextureRect] = []
var _targets: Array[SubViewport] = []
var _cameras: Array[Camera3D] = []
var _hints: Array[Label] = []
var _sky_targets: Array[SubViewport] = []
var _sky_cameras: Array[Camera3D] = []
var _sky_surfaces: Array[TextureRect] = []
var _flat_environment: Environment
var _sky_environment: Environment
var _screen_controls: Control
var _secondary: Window
var _secondary_fade: ColorRect
var _secondary_bars: Array[ColorRect] = []
var _fade_multiply: CanvasItemMaterial
var _swap := false
var _english := false
var _backdrop_active := false
var _backdrop_mask_at: Callable
var _backdrop_far := 1_000.0
var _secondary_screen := -1
var _monitor_count := 0
var _root_rect := Rect2i()
var _root_window_mode := Window.MODE_WINDOWED
var _root_placed := false
var _focus := true
var _focus_loss := 0.0
var _look := [Vector2.ZERO, Vector2.ZERO]
var _frame := {}
var _shared := true
var _custom_hints: PackedStringArray = ["", ""]
var _terrain: Node3D
var _camera_space := RID()
var _camera_body := RID()
var _camera_shapes: Array[ConcavePolygonShape3D] = []
var _camera_props: Array[MeshInstance3D] = []
var _camera_prop_bodies: Dictionary[RID, MeshInstance3D] = {}
var _camera_prop_shapes: Array[ConcavePolygonShape3D] = []
var _interpolate := false
var _camera_targets_valid := false
var _camera_targets: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY]
var _camera_starts: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY]
var _camera_blend: Array[float] = [1.0, 1.0]
var _last_level := ""
var _last_generation := -1
var _last_tick := -1


func configure(native_camera: Camera3D, sky: Node3D = null, backdrop_mask_at: Callable = Callable()) -> void:
	if _native_camera != null:
		return
	_native_camera = native_camera
	_sky = sky
	_backdrop_mask_at = backdrop_mask_at
	_root = native_camera.get_window()
	_flat_environment = Environment.new()
	_flat_environment.background_mode = Environment.BG_COLOR
	_flat_environment.background_color = Color.BLACK
	_sky_environment = Environment.new()
	_sky_environment.background_mode = Environment.BG_CANVAS
	_sky_environment.background_canvas_max_layer = SKY_LAYER
	_fade_multiply = CanvasItemMaterial.new()
	_fade_multiply.blend_mode = CanvasItemMaterial.BLEND_MODE_MUL
	var display := CanvasLayer.new()
	display.layer = 0
	add_child(display)
	_screen_controls = Control.new()
	_screen_controls.mouse_filter = Control.MOUSE_FILTER_IGNORE
	display.add_child(_screen_controls)
	_screen_controls.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for player in range(2):
		_setup_view(player, native_camera.get_viewport().find_world_3d())
	_screen_controls.hide()
	_root.size_changed.connect(_resize)
	_resize()


func _setup_view(player: int, world: World3D) -> void:
	var target := SubViewport.new()
	target.name = "PlayerView%d" % (player + 1)
	target.world_3d = world
	target.render_target_update_mode = SubViewport.UPDATE_DISABLED
	target.gui_disable_input = true
	add_child(target)
	var camera := Camera3D.new()
	target.add_child(camera)
	camera.make_current()
	_targets.append(target)
	_cameras.append(camera)

	if _sky != null:
		var backdrop := CanvasLayer.new()
		backdrop.layer = SKY_LAYER
		target.add_child(backdrop)
		var sky_target := SubViewport.new()
		sky_target.name = "PlayerBackdrop%d" % (player + 1)
		sky_target.world_3d = world
		sky_target.render_target_update_mode = SubViewport.UPDATE_DISABLED
		target.add_child(sky_target)
		var sky_camera := Camera3D.new()
		sky_camera.environment = _flat_environment
		sky_camera.cull_mask = SKY_MASK
		sky_target.add_child(sky_camera)
		sky_camera.make_current()
		var sky_surface := _texture_surface(sky_target)
		backdrop.add_child(sky_surface)
		sky_surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		sky_surface.hide()
		_sky_targets.append(sky_target)
		_sky_cameras.append(sky_camera)
		_sky_surfaces.append(sky_surface)

	var surface := _texture_surface(target)
	_screen_controls.add_child(surface)
	_surfaces.append(surface)
	var hint := Label.new()
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	hint.position = Vector2(12.0, 10.0)
	hint.add_theme_constant_override("outline_size", 6)
	hint.add_theme_color_override("font_outline_color", Color(0.06, 0.08, 0.08, 0.9))
	surface.add_child(hint)
	_hints.append(hint)


func _texture_surface(target: SubViewport) -> TextureRect:
	var surface := TextureRect.new()
	surface.texture = target.get_texture()
	surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	surface.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	surface.stretch_mode = TextureRect.STRETCH_SCALE
	return surface


func set_mode(requested: String) -> void:
	if _root == null or not MODES.has(requested) or requested == mode:
		return
	if requested == TWO_WINDOWS and DisplayServer.get_name() == "headless":
		return
	if requested == SIDE_BY_SIDE or requested == STACKED:
		_split_preference = requested
	if mode == TWO_WINDOWS:
		_close_secondary()
	mode = requested
	_camera_targets_valid = false
	_screen_controls.visible = mode != SINGLE
	_root.disable_3d = mode != SINGLE
	if mode == TWO_WINDOWS:
		_open_secondary()
	_update_backdrops()
	_resize()
	if not _frame.is_empty():
		present(_frame, _shared)
	mode_changed.emit(mode)


func _open_secondary() -> void:
	var window := Window.new()
	window.name = "CoopPlayerWindow"
	window.visible = false
	window.force_native = true
	window.min_size = Vector2i(320, 220)
	window.disable_3d = true
	window.keep_title_visible = true
	window.title = _window_title()
	add_child(window)
	_secondary = window
	var composition := CanvasLayer.new()
	composition.layer = 1
	window.add_child(composition)
	for i in range(2):
		var bar := ColorRect.new()
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.color = Color.BLACK
		composition.add_child(bar)
		_secondary_bars.append(bar)
	_secondary_fade = ColorRect.new()
	_secondary_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	composition.add_child(_secondary_fade)
	_monitor_count = DisplayServer.get_screen_count()
	_root_window_mode = _root.mode
	_root_rect = Rect2i(_root.position, _root.size)
	_place_windows()
	_route_surfaces()
	window.close_requested.connect(_return_to_split)
	window.size_changed.connect(_resize)
	window.window_input.connect(_forward_secondary_input)
	window.show()
	set_vsync_enabled(DisplayServer.window_get_vsync_mode(_root.get_window_id()) != DisplayServer.VSYNC_DISABLED)

func set_vsync_enabled(enabled: bool) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(_secondary) or not _secondary.visible:
		return
	var synchronization := DisplayServer.VSYNC_ENABLED if enabled else DisplayServer.VSYNC_DISABLED
	DisplayServer.window_set_vsync_mode(synchronization, _secondary.get_window_id())


func _close_secondary() -> void:
	if _secondary == null:
		return
	for surface in _surfaces:
		if surface.get_parent() != _screen_controls:
			surface.reparent(_screen_controls, false)
	var window := _secondary
	_secondary = null
	_secondary_fade = null
	_secondary_bars.clear()
	window.hide()
	window.queue_free()
	if _root_placed:
		_root.mode = Window.MODE_WINDOWED
		_root.size = _root_rect.size
		_root.position = _root_rect.position
		_root.mode = _root_window_mode
		_root_placed = false


func _return_to_split() -> void:
	set_mode(_split_preference)


func _forward_secondary_input(event: InputEvent) -> void:
	secondary_input.emit(event)


func set_secondary_screen(screen: int) -> void:
	_secondary_screen = screen
	if _secondary != null:
		_place_windows()
		_resize()


func _place_windows() -> void:
	_monitor_count = DisplayServer.get_screen_count()
	var main_screen: int = _root.current_screen
	var peer_screen := _secondary_screen
	if peer_screen < 0 or peer_screen >= _monitor_count:
		peer_screen = (main_screen + 1) % maxi(1, _monitor_count)
	var usable := DisplayServer.screen_get_usable_rect(peer_screen)
	if peer_screen != main_screen:
		if _root_placed:
			_root.mode = Window.MODE_WINDOWED
			_root.size = _root_rect.size
			_root.position = _root_rect.position
			_root.mode = _root_window_mode
			_root_placed = false
		_secondary.current_screen = peer_screen
		_secondary.size = _root.size.min(usable.size - Vector2i(40, 70))
		_secondary.position = usable.position + (usable.size - _secondary.size) / 2
		return
	var half_width := maxi(320, (usable.size.x - 56) / 2)
	var available_height := maxi(220, usable.size.y - 100)
	var target_height := clampi(_root_rect.size.y, 220, available_height)
	_root.mode = Window.MODE_WINDOWED
	_root.size = Vector2i(half_width, target_height)
	_root.position = usable.position + Vector2i(12, 48)
	_root_placed = true
	_secondary.current_screen = peer_screen
	_secondary.size = Vector2i(half_width, target_height)
	_secondary.position = usable.position + Vector2i(half_width + 40, 48)


func _process(delta: float) -> void:
	if _root == null:
		return
	_advance_camera_blends(delta)
	var now_focused := DisplayServer.get_name() == "headless" or _root.has_focus()
	if _secondary != null:
		if DisplayServer.get_screen_count() < _monitor_count:
			_return_to_split()
		else:
			now_focused = now_focused or _secondary.has_focus()
	if now_focused:
		_focus_loss = 0.0
	elif _focus:
		_focus_loss += delta
		if _focus_loss < FOCUS_DELAY_SECONDS:
			return
	if now_focused != _focus:
		_focus = now_focused
		game_focus_changed.emit(_focus)


func game_has_focus() -> bool:
	return _focus


func swap_views() -> void:
	_swap = not _swap
	_route_surfaces()
	_resize()


func _route_surfaces() -> void:
	for player in range(_surfaces.size()):
		var first: bool = (player == 0) != _swap
		var parent: Node = _secondary if mode == TWO_WINDOWS and not first else _screen_controls
		if _surfaces[player].get_parent() != parent:
			_surfaces[player].reparent(parent, false)


func _resize() -> void:
	if _root == null:
		return
	var full_size := Vector2i(_root.get_visible_rect().size).max(MIN_VIEW)
	for player in range(_surfaces.size()):
		var first: bool = (player == 0) != _swap
		var rect := Rect2i(Vector2i.ZERO, full_size)
		if mode == SIDE_BY_SIDE:
			var middle := full_size.x / 2
			rect.position.x = 0 if first else middle + 1
			rect.size.x = middle - 1 if first else full_size.x - middle - 1
		elif mode == STACKED:
			var middle := full_size.y / 2
			rect.position.y = 0 if first else middle + 1
			rect.size.y = middle - 1 if first else full_size.y - middle - 1
		elif mode == TWO_WINDOWS and not first and _secondary != null:
			rect.size = Vector2i(_secondary.get_visible_rect().size)
		rect.size = rect.size.max(MIN_VIEW)
		_surfaces[player].set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		_surfaces[player].position = Vector2(rect.position)
		_surfaces[player].size = Vector2(rect.size)
		_targets[player].size = rect.size
		_targets[player].render_target_update_mode = SubViewport.UPDATE_DISABLED if mode == SINGLE else SubViewport.UPDATE_ALWAYS
		if player < _sky_targets.size():
			_sky_targets[player].size = rect.size
		_hints[player].add_theme_font_size_override("font_size", clampi(rect.size.y / 37, 14, 26))
	_sync_secondary_effects()


func _sync_secondary_effects() -> void:
	if _secondary == null:
		return
	var size := _secondary.get_visible_rect().size
	var height := size.y * clampf(absf(float(_frame.get("bars", 0.0))) / 120.0, 0.0, 0.5)
	_secondary_bars[0].size = Vector2(size.x, height)
	_secondary_bars[1].position = Vector2(0, size.y - height)
	_secondary_bars[1].size = Vector2(size.x, height)
	_secondary_fade.size = size
	var fade: Dictionary = _frame.get("visual", {}).get("fade", {})
	var rgba: PackedByteArray = fade.get("overlay_rgba8", PackedByteArray())
	if rgba.size() == 4:
		_secondary_fade.material = _fade_multiply
		_secondary_fade.color = Color8(rgba[0], rgba[1], rgba[2], 255)
		_secondary_fade.visible = rgba[3] != 0
	else:
		var alpha := clampf(float(_frame.get("fade_dark", 0.0)) / 4096.0, 0.0, 1.0)
		_secondary_fade.material = null
		_secondary_fade.color = Color(0, 0, 0, alpha)
		_secondary_fade.visible = alpha > 0.0


func set_ui_language(english: bool) -> void:
	_english = english
	if _secondary != null:
		_secondary.title = _window_title()
	_update_hints()


func _window_title() -> String:
	return "Co-op view" if _english else "Совместная игра"


func set_player_hint(player: int, hint: String) -> void:
	if player < 0 or player >= 2:
		return
	_custom_hints[player] = hint
	_update_hints()


func _update_hints() -> void:
	for i in range(_hints.size()):
		var fallback := ("Player %d" if _english else "Игрок %d") % (i + 1)
		_hints[i].text = _custom_hints[i] if not _custom_hints[i].is_empty() else fallback
		_hints[i].visible = not _shared


func set_backdrop_active(active: bool, far_clip: float) -> void:
	_backdrop_active = active
	_backdrop_far = far_clip
	_update_backdrops()


func prepare_collision(terrain: Node3D) -> void:
	clear_collision()
	_terrain = terrain


func clear_collision() -> void:
	_clear_camera_prop_bodies()
	_camera_props.clear()
	if _camera_body.is_valid():
		PhysicsServer3D.free_rid(_camera_body)
		_camera_body = RID()
	if _camera_space.is_valid():
		PhysicsServer3D.free_rid(_camera_space)
		_camera_space = RID()
	_camera_shapes.clear()
	_terrain = null


func _build_camera_space() -> void:
	if not is_instance_valid(_terrain):
		return
	_camera_space = PhysicsServer3D.space_create()
	_camera_body = PhysicsServer3D.body_create()
	PhysicsServer3D.body_set_mode(_camera_body, PhysicsServer3D.BODY_MODE_STATIC)
	for child: Node in _terrain.get_children():
		if not child is MeshInstance3D:
			continue
		var instance := child as MeshInstance3D
		if instance.mesh == null:
			continue
		var material := instance.material_override as BaseMaterial3D
		if material != null and material.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			continue
		var collision_mesh: Mesh = instance.get_meta("flat_facade", instance.get_meta("native_stage", instance.mesh))
		var shape := collision_mesh.create_trimesh_shape()
		if shape == null:
			continue
		shape.backface_collision = true
		_camera_shapes.append(shape)
		PhysicsServer3D.body_add_shape(_camera_body, shape.get_rid(), instance.global_transform)
	PhysicsServer3D.body_set_space(_camera_body, _camera_space)
	_build_camera_prop_bodies()
	PhysicsServer3D.space_set_active(_camera_space, true)


func set_camera_props(props: Array[MeshInstance3D]) -> void:
	if _camera_props == props:
		return
	_clear_camera_prop_bodies()
	_camera_props.assign(props)
	if _camera_space.is_valid():
		_build_camera_prop_bodies()


func _build_camera_prop_bodies() -> void:
	for instance: MeshInstance3D in _camera_props:
		if not is_instance_valid(instance) or instance.mesh == null:
			continue
		var material := instance.material_override as BaseMaterial3D
		if material != null and material.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			continue
		var shape := instance.mesh.create_trimesh_shape()
		if shape == null:
			continue
		shape.backface_collision = true
		var body := PhysicsServer3D.body_create()
		PhysicsServer3D.body_set_mode(body, PhysicsServer3D.BODY_MODE_STATIC)
		PhysicsServer3D.body_add_shape(body, shape.get_rid(), instance.global_transform)
		PhysicsServer3D.body_set_space(body, _camera_space)
		_camera_prop_bodies[body] = instance
		_camera_prop_shapes.append(shape)


func _clear_camera_prop_bodies() -> void:
	for body: RID in _camera_prop_bodies:
		PhysicsServer3D.free_rid(body)
	_camera_prop_bodies.clear()
	_camera_prop_shapes.clear()


func camera_wall_hit(start: Vector3, end: Vector3, back_faces := true) -> Dictionary:
	if not _camera_space.is_valid():
		_build_camera_space()
	if _camera_shapes.is_empty() and _camera_prop_shapes.is_empty():
		return {}
	var space := PhysicsServer3D.space_get_direct_state(_camera_space)
	if space == null:
		return {}
	var query := PhysicsRayQueryParameters3D.create(start, end)
	query.hit_back_faces = back_faces
	var hidden_props: Array[RID] = []
	for body: RID in _camera_prop_bodies:
		var prop: MeshInstance3D = _camera_prop_bodies[body]
		if not is_instance_valid(prop) or not prop.is_visible_in_tree():
			hidden_props.append(body)
	query.exclude = hidden_props
	var hit := space.intersect_ray(query)
	if not hit.is_empty():
		hit["scenery_prop"] = _camera_prop_bodies.has(hit["rid"])
	return hit


func _avoid_camera_wall(target: Vector3, proposed_eye: Vector3) -> Vector3:
	var hit := camera_wall_hit(target, proposed_eye)
	if hit.is_empty():
		return proposed_eye
	var point: Vector3 = hit["position"]
	var shortened := maxf(0.10, target.distance_to(point) - 0.12)
	return target + target.direction_to(proposed_eye) * shortened


func _update_backdrops() -> void:
	for i in range(_sky_targets.size()):
		var active := _backdrop_active and mode != SINGLE
		_sky_targets[i].render_target_update_mode = SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED
		_sky_surfaces[i].visible = active


func set_look(player: int, relative_yaw_rad: float, pitch_rad: float) -> void:
	if player < 0 or player >= 2 or not is_finite(relative_yaw_rad) or not is_finite(pitch_rad):
		return
	_look[player] = Vector2(wrapf(relative_yaw_rad, -PI, PI), clampf(pitch_rad, -0.5, 0.62))


func camera_for(player: int) -> Camera3D:
	if player < 0 or player >= _cameras.size():
		return null
	return _cameras[player]


func camera_yaw(player: int) -> float:
	var camera := _native_camera if mode == SINGLE else camera_for(player)
	if camera == null:
		return 0.0
	var orientation := camera.global_basis
	if mode != SINGLE and _camera_targets_valid:
		orientation = _camera_targets[player].basis
	var forward := -orientation.z
	return atan2(-forward.x, -forward.z) if forward.length_squared() > 0.001 else 0.0


func set_interpolation_enabled(enabled: bool) -> void:
	if _interpolate == enabled:
		return
	_interpolate = enabled
	if not _camera_targets_valid:
		return
	for i in range(_cameras.size()):
		_camera_blend[i] = 1.0
		_cameras[i].global_transform = _camera_targets[i]
		_sync_sky_camera(i)


func _advance_camera_blends(delta: float) -> void:
	if not _interpolate or _shared or mode == SINGLE or not _camera_targets_valid:
		return
	var elapsed_ticks := delta * Engine.physics_ticks_per_second
	for i in range(_cameras.size()):
		if _camera_blend[i] >= 1.0:
			continue
		_camera_blend[i] = minf(_camera_blend[i] + elapsed_ticks, 1.0)
		_cameras[i].global_transform = _camera_starts[i].interpolate_with(_camera_targets[i], _camera_blend[i])
		_sync_sky_camera(i)


func _queue_camera_pose(i: int, pose: Transform3D, snap: bool) -> void:
	var target := _camera_targets[i]
	var cut := target.origin.distance_squared_to(pose.origin) > CAMERA_CUT_DISTANCE_SQUARED \
		or target.basis.z.dot(pose.basis.z) < 0.0
	if not _interpolate or snap or cut:
		_camera_targets[i] = pose
		_camera_starts[i] = pose
		_camera_blend[i] = 1.0
		_cameras[i].global_transform = pose
	elif not target.is_equal_approx(pose):
		_camera_starts[i] = _cameras[i].global_transform
		_camera_targets[i] = pose
		_camera_blend[i] = 0.0


func viewports() -> Array[SubViewport]:
	return _targets.duplicate()


func is_personal_view() -> bool:
	return mode != SINGLE and not _shared


func present(frame: Dictionary, shared_camera: bool = false) -> void:
	_frame = frame
	var level := str(frame.get("level", ""))
	var generation := int(frame.get("session", {}).get("generation", -1))
	var tick := int(frame.get("tick", -1))
	var snap := not _camera_targets_valid or shared_camera or shared_camera != _shared \
		or level != _last_level or generation != _last_generation or tick < _last_tick
	_shared = shared_camera
	_last_level = level
	_last_generation = generation
	_last_tick = tick
	if mode == SINGLE or _native_camera == null:
		return
	for i in range(2):
		var camera := _cameras[i]
		_copy_camera_properties(camera, _native_camera)
		camera.environment = _sky_environment if _backdrop_active and not _sky_cameras.is_empty() else _native_camera.environment
		var pose := _native_camera.global_transform
		if not _shared:
			var orbit: Vector2 = _look[i]
			pose = personal_transform(i, frame, orbit.x, orbit.y)
		_queue_camera_pose(i, pose, snap)
		_sync_sky_camera(i)
	_camera_targets_valid = true
	_update_hints()
	_sync_secondary_effects()


func refresh_backdrop_visibility() -> void:
	for i in range(_sky_cameras.size()):
		_sync_sky_camera(i)


func _sync_sky_camera(i: int) -> void:
	if not _backdrop_active or i >= _sky_cameras.size():
		return
	var camera := _cameras[i]
	var sky_camera := _sky_cameras[i]
	sky_camera.near = camera.near
	sky_camera.far = maxf(_backdrop_far, camera.far)
	sky_camera.fov = camera.fov
	sky_camera.keep_aspect = camera.keep_aspect
	if _backdrop_mask_at.is_valid():
		sky_camera.cull_mask = _backdrop_mask_at.call(camera.global_position)
	sky_camera.global_transform = Transform3D(camera.global_basis, _sky.global_position)


func _copy_camera_properties(target: Camera3D, source: Camera3D) -> void:
	target.projection = source.projection
	target.size = source.size
	target.fov = source.fov
	target.keep_aspect = source.keep_aspect
	target.cull_mask = source.cull_mask
	target.near = source.near
	target.far = source.far


func personal_transform(player: int, frame: Dictionary, yaw: float = 0.0, pitch: float = 0.0) -> Transform3D:
	if not is_instance_valid(_native_camera):
		return Transform3D.IDENTITY
	var authored := _native_camera.global_transform
	var players: Array = frame.get("actors", [])
	if player < 0 or player >= mini(2, players.size()) or not players[player] is Dictionary:
		return authored
	var hero: Vector3 = players[player].get("position", Vector3.INF)
	var source: Dictionary = frame.get("camera", {})
	var source_eye: Vector3 = source.get("eye", authored.origin)
	var source_look: Vector3 = source.get("look", source_eye - authored.basis.z)
	if not hero.is_finite() or not source_eye.is_finite() or not source_look.is_finite():
		return authored
	var source_offset := source_eye - source_look
	var distance := clampf(source_offset.length(), 1.3, 6.5)
	var back := source_offset.normalized()
	if back.length_squared() < 0.5:
		back = authored.basis.z
	var turn := back.rotated(Vector3.UP, wrapf(yaw, -PI, PI) if is_finite(yaw) else 0.0)
	var right := Vector3.UP.cross(turn)
	if right.length_squared() < 0.001:
		right = authored.basis.x
	var adjusted := turn.rotated(right.normalized(), clampf(pitch, -0.5, 0.62) if is_finite(pitch) else 0.0)
	# Keep the orientation defined when a scripted source camera momentarily looks straight up or down.
	if absf(adjusted.y) > 0.94:
		adjusted = Vector3(adjusted.x, signf(adjusted.y) * 0.75, adjusted.z)
		if Vector2(adjusted.x, adjusted.z).length_squared() < 0.001:
			adjusted.z = 0.4
		adjusted = adjusted.normalized()
	var target := hero + Vector3.UP * 0.56
	var eye := _avoid_camera_wall(target, target + adjusted * distance)
	return Transform3D(Basis.IDENTITY, eye).looking_at(target)


func _exit_tree() -> void:
	clear_collision()
	if is_instance_valid(_root) and mode != SINGLE:
		_root.disable_3d = false
