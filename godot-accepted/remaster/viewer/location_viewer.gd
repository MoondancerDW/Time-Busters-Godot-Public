extends Node

const GAME := preload("res://reference/main.tscn")
const GameScript := preload("res://reference/main.gd")
const CATALOG := "res://remaster/viewer/locations.json"
# Optional close-up entry points. Each belongs to its own native world coordinate system.
const NAMED_VIEWS := {
	"GRANNY": {
		"bench": [Vector3(19.82, 2.91, -10.24), Vector3(19.11, 2.41, -8.44)],
		"rift": [Vector3(22.18, 2.66, -8.52), Vector3(25.28, 2.42, -8.99)],
		"rift-viking": [Vector3(20.98, 3.4304, 1.70), Vector3(21.45, 3.1904, 4.80)],
		"rift-arabian": [Vector3(10.701, 2.787, -12.563), Vector3(7.631, 2.547, -13.204)],
		"rift-transylvania": [Vector3(10.19, 3.146, -1.683), Vector3(8.035, 2.906, -3.961)]
	},
	"AZQ01": {
		"village-bank": [Vector3(9.5,1.,1.),Vector3(10.3,.73,5.7)],
		"village-landing": [Vector3(8.4,1.15,-10.4),Vector3(8.9,.75,-15.)]
	},
	"AZQ02": {
		"pyramid-palms": [Vector3(2.05,1.60,-6.86),Vector3(-2.7,.92,-10.70)]
	},
	"TRCA01": {
		"eyes": [Vector3(-13.269, 3.266, 0.21), Vector3(-12.482, 3.048, -1.0)],
		"windows": [Vector3(-4.58, 4.49, -3.15), Vector3(-3.99, 4.2, -4.3)],
		"masonry": [Vector3(-9.6266, 3.5232, 3.83), Vector3(-10.4302, 3.4367, 2.7138)]
	},
	"TRCA02": {
		"windows": [Vector3(-1.04, 2.0159, 0.3923), Vector3(-2.0, 1.8623, 1.0835)]
	},
	"TRBOSS02": {
		"windows": [Vector3(1.16, 2.37, 1.06), Vector3(2.92, 2.36, 0.0)]
	}
}
const LANDMARK_TITLES := {
	"village-bank":"Дома и пальмы у реки", "village-landing":"Поселение у переправы", "pyramid-palms":"Подход к пирамиде",
	"eyes":"Моргающие глаза", "windows":"Оконные ниши", "masonry":"Каменная оконная рама",
	"bench":"Скамейка у дома Бабули", "rift":"Ацтекские ступени",
	"rift-viking":"Тропа викингов", "rift-arabian":"Арабская мостовая",
	"rift-transylvania":"Тропа в Трансильванию"
}
const SPEED_MIN := 1.0
const SPEED_MAX := 36.0
const LOOK_SCALE := 0.0025
const PREVIEW_TICKS := {"GRANNY": 100, "TRCA01": 100, "TRCA02": 155, "VICASG05": 185, "TRR01": 860, "CCARBO02": 550}
const REMASTER_VIEWS := {
	"GRANNY": [Vector3(17.65, 3.0, -5.0), Vector3(21.9, 1.42, -7.7)],
	"VICA01": [Vector3(-0.49, -0.56, 4.08), Vector3(1.18, -0.88, 5.77)],
	"VIQ01": [Vector3(14.72, 0.72, 0.93), Vector3(19.35, 0.65, 5.7)],
	"AZQ01": [Vector3(9.03, 1.17, -5.52), Vector3(10.33, 0.42, -1.58)],
	"TRCA01": [Vector3(-12.3, 1.71, 3.15), Vector3(-10.0, 1.60, 3.08)],
	"TRQ02": [Vector3(-4.65, 1.27, -13.33), Vector3(-4.40, 0.68, -8.33)],
}
const GROUP_NAMES := ["Гранвич", "Ацтеки", "Викинги", "Арабия", "Трансильвания", "Заставки и титры"]

var locations: Array[Dictionary] = []
var current_location := ""
var loading_location := false
var _game: GameScript
var _interface: CanvasLayer
var _sidebar: PanelContainer
var _panel_toggle: Button
var _catalog_list: ItemList
var _query: LineEdit
var _title: Label
var _detail: Label
var _speed_text: Label
var _remaster: CheckButton
var _all_zones: CheckButton
var _previous: Button
var _next: Button
var _landmarks: MenuButton
var _reset: Button
var _overview: Button
var _shown: Array[int] = []
var _camera_pose := Transform3D.IDENTITY
var _bounds := AABB()
var _scene_far := 1000.0
var _bounds_valid := false
var _yaw := 0.0
var _pitch := 0.0
var _speed := 7.0
var _looking := false
var _presentation_time := 0.0
var _viewer_room := -1
var _review_actors: Dictionary = {}


func _ready() -> void:
	get_window().title = "Time Busters · Просмотр локаций"
	get_window().min_size = Vector2i(800, 520)
	get_window().focus_exited.connect(_stop_look)
	_game = GAME.instantiate() as GameScript
	_game.auto_start = false
	_game.automatic_simulation = false
	_game.native_audio_enabled = false
	_game.remaster_preferences.preferences_path = "user://location-viewer-settings.cfg"
	add_child(_game)
	_game.set_process_input(false)
	_game.set_physics_process(false)
	_game.set_process(false)
	# Layout updates may reveal the game footer again when a level is loaded.
	_game._hud.self_modulate.a = 0.0
	_game._status.self_modulate.a = 0.0
	_game.remaster_preferences.set_preferences({"show_performance": false})
	_build_interface()
	_read_locations()
	_filter_locations("")
	var initial := "GRANNY"
	var initial_view := ""
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--level="):
			initial = argument.trim_prefix("--level=").to_upper()
		elif argument.begins_with("--view="):
			initial_view = argument.trim_prefix("--view=")
	if OS.get_cmdline_user_args().has("--viewer-idle"):
		return
	_request_location(initial, initial_view)


func _read_locations() -> void:
	var available: Dictionary = {}
	var directory := DirAccess.open(_game.game_root.path_join("BZE"))
	if directory != null:
		for file: String in directory.get_files():
			if file.get_extension().to_lower() == "bzr":
				available[file.get_basename().to_upper()] = true
	var metadata: Variant = JSON.parse_string(FileAccess.get_file_as_string(CATALOG))
	if metadata is Array:
		for item: Dictionary in metadata:
			var key: String = item["id"]
			if available.erase(key):
				locations.append(item)
	var additional: Array = available.keys()
	additional.sort()
	for key: String in additional:
		locations.append({"id": key, "name": key, "group": -1})


func _panel(left: float, top: float, right: float, bottom: float, preset: int) -> PanelContainer:
	var panel := PanelContainer.new()
	_interface.add_child(panel)
	panel.set_anchors_and_offsets_preset(preset)
	panel.offset_left = left
	panel.offset_top = top
	panel.offset_right = right
	panel.offset_bottom = bottom
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.06, 0.10, 0.13, 0.96)
	fill.border_color = Color("#314e56")
	fill.set_border_width_all(1)
	fill.set_corner_radius_all(10)
	fill.content_margin_left = 12
	fill.content_margin_right = 12
	fill.content_margin_top = 8
	fill.content_margin_bottom = 8
	panel.add_theme_stylebox_override("panel", fill)
	return panel


func _button(parent: Container, title: String, hint: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.tooltip_text = hint
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size.y = 35.0
	button.pressed.connect(callback)
	parent.add_child(button)
	return button


func _build_interface() -> void:
	_interface = CanvasLayer.new()
	_interface.layer = 40
	add_child(_interface)

	var header := _panel(12, 12, -12, 54, Control.PRESET_TOP_WIDE)
	var toolbar := HBoxContainer.new()
	toolbar.add_theme_constant_override("separation", 8)
	header.add_child(toolbar)
	_panel_toggle = _button(toolbar, "Скрыть список", "Tab — список локаций", _toggle_sidebar)
	_previous = _button(toolbar, "‹", "Page Up — предыдущая локация", func(): _switch_location(-1))
	_next = _button(toolbar, "›", "Page Down — следующая локация", func(): _switch_location(1))
	_title = Label.new()
	_title.text = "Просмотр локаций"
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_title.add_theme_font_size_override("font_size", 18)
	_title.add_theme_color_override("font_color", Color("#edf6f4"))
	toolbar.add_child(_title)
	_remaster = CheckButton.new()
	_remaster.text = "Ремастер"
	_remaster.focus_mode = Control.FOCUS_NONE
	_remaster.button_pressed = bool(_game.remaster_preferences.get_value("remaster_enabled"))
	_remaster.tooltip_text = "Переключить обработку материалов, освещение, воду и декорации"
	_remaster.toggled.connect(_toggle_remaster)
	toolbar.add_child(_remaster)
	_landmarks = MenuButton.new()
	_landmarks.text = "Места"
	_landmarks.tooltip_text = "Перейти к достопримечательности на этой локации"
	_landmarks.focus_mode = Control.FOCUS_NONE
	_landmarks.hide()
	toolbar.add_child(_landmarks)
	var places := _landmarks.get_popup()
	places.index_pressed.connect(func(index: int): show_landmark(str(places.get_item_metadata(index))))
	_reset = _button(toolbar, "Ракурс", "R — вернуться к исходному ракурсу", reset_camera)
	_overview = _button(toolbar, "Общий вид", "F — отдалиться и увидеть всю геометрию уровня", frame_location)

	_sidebar = _panel(12, 72, 368, -71, Control.PRESET_LEFT_WIDE)
	var list_layout := VBoxContainer.new()
	list_layout.add_theme_constant_override("separation", 9)
	_sidebar.add_child(list_layout)
	_query = LineEdit.new()
	_query.placeholder_text = "Название, эпоха или код"
	_query.custom_minimum_size.y = 36
	_query.clear_button_enabled = true
	_query.text_changed.connect(_filter_locations)
	_query.text_submitted.connect(func(_value: String):
		if not loading_location and not _shown.is_empty():
			_request_location(locations[_shown[0]]["id"]))
	list_layout.add_child(_query)
	_catalog_list = ItemList.new()
	_catalog_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_catalog_list.add_theme_constant_override("v_separation", 11)
	_catalog_list.item_selected.connect(func(row: int):
		if not loading_location and row >= 0 and row < _shown.size():
			_request_location(locations[_shown[row]]["id"]))
	list_layout.add_child(_catalog_list)
	_detail = Label.new()
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.add_theme_color_override("font_color", Color("#b4ccd0"))
	list_layout.add_child(_detail)
	_all_zones = CheckButton.new()
	_all_zones.text = "Показать скрытые комнаты"
	_all_zones.tooltip_text = "Технический обзор всех зон, включая отдельно хранящиеся интерьеры"
	_all_zones.focus_mode = Control.FOCUS_NONE
	_all_zones.hide()
	_all_zones.toggled.connect(func(_enabled: bool): _update_world_zones())
	list_layout.add_child(_all_zones)

	var footer := _panel(12, -58, -12, -12, Control.PRESET_BOTTOM_WIDE)
	var footer_line := HBoxContainer.new()
	footer_line.add_theme_constant_override("separation", 12)
	footer.add_child(footer_line)
	var help := Label.new()
	help.text = "ПКМ — обзор  ·  WASD — движение  ·  Q / E — высота  ·  Shift — ускорение"
	help.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	help.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	footer_line.add_child(help)
	_speed_text = Label.new()
	_speed_text.add_theme_color_override("font_color", Color("#9ee0d6"))
	footer_line.add_child(_speed_text)
	_set_speed(_speed)


func _filter_locations(value: String) -> void:
	_shown.clear()
	_catalog_list.clear()
	var needle := value.strip_edges().to_lower()
	for index: int in range(locations.size()):
		var location: Dictionary = locations[index]
		var group_index: int = location["group"]
		var group: String = GROUP_NAMES[group_index] if group_index >= 0 and group_index < GROUP_NAMES.size() else ""
		var searchable := "%s %s %s" % [location["id"], location["name"], group]
		if not needle.is_empty() and not searchable.to_lower().replace("ё", "е").contains(needle.replace("ё", "е")):
			continue
		_shown.append(index)
		var row := _catalog_list.add_item("%s  ·  %s" % [location["id"], location["name"]])
		_catalog_list.set_item_tooltip(row, str(location["name"]))
		if location["id"] == current_location:
			_catalog_list.select(row)
			_catalog_list.ensure_current_is_visible.call_deferred()
	_detail.text = "%d / %d локаций" % [_shown.size(), locations.size()]
	if locations.is_empty():
		_detail.text = "Файлы уровней в локальной папке BZE отсутствуют."


func _switch_location(direction: int) -> void:
	if loading_location or locations.is_empty():
		return
	var found := -1
	for index in range(locations.size()):
		if locations[index]["id"] == current_location:
			found = index
			break
	_request_location(locations[posmod(found + direction, locations.size())]["id"])


func _request_location(level: String, view_name: String = "") -> void:
	if loading_location:
		return
	if level == current_location:
		show_landmark(view_name)
		return
	loading_location = true
	_stop_look()
	_remaster.disabled = true
	_previous.disabled = true
	_next.disabled = true
	_landmarks.hide()
	_reset.disabled = true
	_overview.disabled = true
	_title.text = "Загрузка %s…" % level
	get_viewport().gui_release_focus()
	await get_tree().process_frame
	var opened := load_location(level)
	loading_location = false
	_remaster.disabled = false
	_previous.disabled = locations.is_empty()
	_next.disabled = locations.is_empty()
	_reset.disabled = not opened
	_overview.disabled = not opened or not _bounds_valid
	_filter_locations(_query.text)
	if not opened:
		_title.text = "Не удалось открыть %s" % level
		_title.tooltip_text = _game.last_error
		_detail.text = _game.last_error
		return
	show_landmark(view_name)
	for data: Dictionary in locations:
		if data["id"] == level:
			_title.text = "%s  ·  %s" % [level, data["name"]]
			_title.tooltip_text = _title.text
			break


func _refresh_landmarks() -> void:
	var popup := _landmarks.get_popup()
	popup.clear()
	for key: String in NAMED_VIEWS.get(current_location, {}):
		popup.add_item(LANDMARK_TITLES.get(key, key))
		popup.set_item_metadata(popup.item_count - 1, key)
	_landmarks.visible = popup.item_count > 0


func show_landmark(view_name: String) -> bool:
	var views: Dictionary = NAMED_VIEWS.get(current_location, {})
	if not views.has(view_name):
		return false
	if view_name == "bench" or view_name.begins_with("rift"):
		_remaster.button_pressed = true
	var points: Array = views[view_name]
	_game._camera.global_position = points[0]
	_game._camera.look_at(points[1])
	_sync_angles()
	_set_native_overlay(false)
	_update_camera_view()
	return true


func load_location(level: String) -> bool:
	if not _game.start_level(level, "RU"):
		current_location = ""
		return false
	# Warm up the published objects and the authored camera in a temporary session.
	# Calling the bridge avoids the campaign wrappers that process save requests.
	var frame: Dictionary = _game.last_frame
	# Cutscene controllers can request a replacement in their first few ticks.
	# Keep the current BZR installed until its own geometry and actors are captured.
	_game.bridge.call("set_session_enabled", false)
	# Early ticks may still represent the intro, before its controller installs
	# the room's platform. Finish that authored transition using normal input.
	var warmup := int(PREVIEW_TICKS.get(level, 44))
	var wait_for_play := level == "AZCASG05"
	for tick in range(maxi(warmup, 190 if wait_for_play else warmup)):
		var dialogue := level == "TRCA02" or level == "GRANNY"
		if dialogue and tick % 18 == 0:
			_game.request_speech_skip()
		var candidate: Dictionary = _game.bridge.call("step", 0x40 if (dialogue and tick % 18 == 7) or (wait_for_play and tick % 20 == 12) else 0, 0)
		if not candidate.get("ok", false) or str(candidate.get("level", "")).to_upper() != level:
			break
		frame = candidate
		if frame.get("restart", false) or (wait_for_play and tick >= warmup and frame.game_data[0x9f] == 0):
			break
	if _game.bridge.has_method("get_review_frame"):
		var review: Dictionary = _game.bridge.call("get_review_frame")
		if review.get("ok", false) and str(review.get("level", "")).to_upper() == level and review.get("tick") == frame.get("tick"):
			frame = review
	_game.bridge.call("set_session_enabled", true)
	_game.last_frame = frame
	_game._present(frame)
	_all_zones.visible = _game._world_zone_meshes.size() >= 2 or _game.cinematic_sets.enabled
	_all_zones.set_pressed_no_signal(false)
	_review_actors.clear()
	for actor: Dictionary in frame.get("actors", []):
		if actor.visible and not actor.meshes.is_empty():
			var zone := int(actor.get("review_zone", -1))
			# Simulation zones may subdivide an authored display room. Match those
			# actors by their original anchor before applying the portal draw list.
			if zone > 0 and not _game._world_zone_meshes.has(zone):
				zone = _game.room_visibility.room_at(actor.position, zone)
			_review_actors[int(actor.uid)] = zone
	var authored: PackedInt32Array = frame.get("world_draw_zones", PackedInt32Array())
	_viewer_room = -1 if authored.is_empty() else authored[0]
	current_location = level
	_refresh_landmarks()
	_presentation_time = float(frame.get("tick", 0)) / 30.0
	_camera_pose = _game._camera.global_transform
	_scene_far = _game._camera.far
	_find_bounds()
	_game._panel_toggle.hide()
	_game.set_host_panel_visible(false)
	_game._status.hide()
	_game._hud.hide()
	_game._fade.hide()
	reset_camera()
	return true


func _find_bounds(visible_only: bool = false) -> void:
	_bounds_valid = false
	for node: Node in _game._world.get_children():
		var mesh := node as MeshInstance3D
		if mesh == null or mesh.mesh == null or (visible_only and not mesh.visible):
			continue
		var box: AABB = mesh.global_transform * mesh.get_aabb()
		if not box.position.is_finite() or not box.size.is_finite() or not box.has_surface():
			continue
		_bounds = _bounds.merge(box) if _bounds_valid else box
		_bounds_valid = true


func _update_camera_view() -> void:
	var camera := _game._camera
	camera.near = 0.03
	camera.far = _scene_far
	_apply_room_visibility()
	if _bounds_valid and _all_zones.button_pressed:
		camera.far = maxf(_scene_far, minf(1600.0, 32.0 + _bounds.size.length() * 6.0))
	_game._sky.global_position = camera.global_position
	_game._backdrop.follow()


func reset_camera() -> void:
	if not _game.loaded:
		return
	var camera := _game._camera
	camera.global_transform = _camera_pose
	if REMASTER_VIEWS.has(current_location):
		var view: Array = REMASTER_VIEWS[current_location]
		camera.global_position = view[0]
		camera.look_at(view[1])
	_sync_angles()
	_set_native_overlay(current_location in ["CREDITS", "RETRY"])
	_update_world_zones()


func frame_location() -> void:
	if not _game.loaded or not _bounds_valid:
		reset_camera()
		return
	_find_bounds(not _all_zones.button_pressed)
	var camera := _game._camera
	var target := _bounds.get_center()
	var distance := maxf(4.0, _bounds.size.length() * 0.78 / tan(deg_to_rad(camera.fov * 0.5)))
	camera.global_position = target + Vector3(0.82, 0.82, 1.0).normalized() * distance
	camera.look_at(target)
	_sync_angles()
	_set_native_overlay(false)
	_update_world_zones()


func _sync_angles() -> void:
	var direction := -_game._camera.global_basis.z.normalized()
	_yaw = atan2(-direction.x, -direction.z)
	_pitch = asin(clampf(direction.y, -1.0, 1.0))


func _set_native_overlay(enabled: bool) -> void:
	_game._native_overlay.visible = enabled
	_game._native_hud_sprites.visible = enabled
	_game._top_bar.visible = false
	_game._bottom_bar.visible = false


func _toggle_remaster(enabled: bool) -> void:
	_game.remaster_preferences.set_preferences({"remaster_enabled": enabled})
	if _game.loaded:
		_scene_far = _game._camera.far
		_update_world_zones()


func _update_world_zones() -> void:
	if not _game.loaded:
		return
	_update_camera_view()

func _apply_room_visibility() -> void:
	if not _all_zones.visible:
		return
	var zones := PackedInt32Array()
	if not _all_zones.button_pressed:
		# Cinematics arrange disjoint sets for successive shots. Walking the
		# frozen camera outside its set must not begin the next filmed scene.
		if not current_location.begins_with("CC"):
			_viewer_room = _game.room_visibility.room_at(_game._camera.global_position, _viewer_room)
		zones = _game.room_visibility.visible_rooms(_viewer_room, _game._camera)
	_game._present_world_zones(zones)
	_game.present_cinematic_set(_camera_pose.origin, _all_zones.button_pressed)
	for uid: int in _review_actors:
		var zone: int = _review_actors[uid]
		var stock := _game._actor_nodes.get(uid) as Node3D
		if stock != null:
			_game.remaster_prop_models.show_review_actor(uid, stock, (zone <= 0 or zones.is_empty() or zones.has(zone)) and _game.cinematic_sets.includes_actor(stock))


func _toggle_sidebar() -> void:
	_stop_look()
	_sidebar.visible = not _sidebar.visible
	_panel_toggle.text = "Скрыть список" if _sidebar.visible else "Локации"
	if not _sidebar.visible:
		get_viewport().gui_release_focus()


func _set_speed(value: float) -> void:
	_speed = clampf(value, SPEED_MIN, SPEED_MAX)
	_speed_text.text = "%.1f м/с  ·  Колесо" % _speed


func _stop_look() -> void:
	if not _looking:
		return
	_looking = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _input(event: InputEvent) -> void:
	if not _looking:
		return
	if event is InputEventMouseMotion:
		_yaw = wrapf(_yaw - event.relative.x * LOOK_SCALE, -PI, PI)
		_pitch = clampf(_pitch - event.relative.y * LOOK_SCALE, -1.55, 1.55)
		_game._camera.global_basis = Basis.from_euler(Vector3(_pitch, _yaw, 0.0))
		_update_camera_view()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and not event.pressed:
		_stop_look()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_stop_look()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and _game.loaded and not loading_location:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			get_viewport().gui_release_focus()
			_looking = true
			_sync_angles()
			_set_native_overlay(false)
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_set_speed(_speed * 1.2)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_set_speed(_speed / 1.2)
		else:
			return
		get_viewport().set_input_as_handled()
	if event is InputEventKey and event.pressed and not event.is_echo():
		var key: Key = event.physical_keycode if event.physical_keycode != 0 else event.keycode
		match key:
			KEY_TAB: _toggle_sidebar()
			KEY_R: reset_camera()
			KEY_F: frame_location()
			KEY_PAGEUP: _switch_location(-1)
			KEY_PAGEDOWN: _switch_location(1)
			KEY_F11:
				var window := get_window()
				window.mode = Window.MODE_WINDOWED if window.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
			_: return
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not is_instance_valid(_game) or not _game.loaded or loading_location:
		return
	_presentation_time += delta
	_game.remaster_atmosphere.set_presentation_time(_presentation_time)
	_game.remaster_window_eyes.flights.present(_game, _game.remaster_window_eyes.pairs, _game.last_frame, _presentation_time, true)
	_game.remaster_window_eyes.set_presentation_time(_presentation_time)
	_game.remaster_moon_lights.set_presentation_time(_presentation_time)
	if get_viewport().gui_get_focus_owner() != null and not _looking:
		return
	var right := float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
	var height := float(Input.is_physical_key_pressed(KEY_E)) - float(Input.is_physical_key_pressed(KEY_Q))
	var forward := float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S))
	var camera := _game._camera
	var move := camera.global_basis.x * right + Vector3.UP * height - camera.global_basis.z * forward
	if move.is_zero_approx():
		return
	var boost := 3.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 1.0
	camera.global_position += move.normalized() * _speed * boost * minf(delta, 0.05)
	_set_native_overlay(false)
	_update_camera_view()

