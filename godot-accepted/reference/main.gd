class_name TbReferenceGame
extends Node3D
## Own presentation. Simulation and poses come from the external research backend.

var auto_start: bool = true
var automatic_simulation: bool = true
var game_root: String = OS.get_environment("TIMEBUSTERS_DATA")
var loaded: bool = false
var last_error: String = ""
var last_frame: Dictionary = {}
var scene_info: Dictionary = {}
var bridge: RefCounted
var manual_steps: int = 0
var physics_callbacks: int = 0
var cooperative: bool = false
var simulation_paused: bool = false
var _save_button: Button
var _checkpoint_hint: Label
var _resume_warning: String = ""
var _active_slot := "slot1"
var _checkpoint_reader: Thread
var _checkpoint_read_slot := ""
var _checkpoint_writer: Thread
var _checkpoint_writer_authored := false
var has_input_focus: bool = true
const CAMPAIGN_START_LEVEL := "CCINTRO"
const NativeOverlayScript = preload("res://reference/native_overlay.gd")
const NativeHudSpritesScript = preload("res://reference/native_hud_sprites.gd")
const NativeAudioScript = preload("res://reference/native_audio.gd")
const NativeBackdropScript = preload("res://reference/native_backdrop.gd")
const PcTranslucency = preload("res://reference/pc_translucency.gd")
const NativeEffectsScript = preload("res://reference/native_effects.gd")
const GroundMarkers = preload("res://remaster/visuals/ground_markers.gd")
const DroppedLoot = preload("res://remaster/visuals/dropped_loot.gd")
const DebugEntry := preload("res://reference/debug_entry.gd")
const CameraObstruction = preload("res://reference/camera_obstruction.gd")
const WORLD_NEAR_CLIP := 0.03
const LEGACY_FAR_CLIP := 1000.0
const AssetLayoutScript = preload("res://reference/asset_layout.gd")
const CheckpointStoreScript = preload("res://reference/checkpoint_store.gd")
const Preferences = preload("res://remaster/settings_store.gd")
const PreferencesPanel = preload("res://remaster/settings_panel.gd")
const InputRouter = preload("res://remaster/input_router.gd")
const CoopViews = preload("res://remaster/coop_views.gd")
const Atmosphere = preload("res://remaster/atmosphere.gd")
const LinkSession = preload("res://remaster/link_session.gd")
const LinkMenu = preload("res://remaster/link_menu.gd")
const GuestAudio = preload("res://remaster/guest_audio.gd")
const PropModels = preload("res://remaster/visuals/prop_models.gd")
const ActorModels = preload("res://remaster/visuals/actor_models.gd")
const TextureEnhancement = preload("res://remaster/visuals/texture_enhancement.gd")
const WorldLighting = preload("res://remaster/visuals/world_lighting.gd")
const ArenaBackdrop = preload("res://remaster/visuals/arena_backdrop.gd")
const Scenery = preload("res://remaster/visuals/scenery.gd")
const Destruction = preload("res://remaster/destruction/destruction.gd")
var checkpoint_store = CheckpointStoreScript.new()
var remaster_preferences = Preferences.new()
var remaster_input = InputRouter.new()
var remaster_views = CoopViews.new()
var remaster_atmosphere = Atmosphere.new()
var remaster_link = LinkSession.new()
var remaster_guest_audio = GuestAudio.new()
var remaster_prop_models = PropModels.new()
var remaster_actor_models := ActorModels.new()
var _actor_mod_pose_export := false
var remaster_lighting = WorldLighting.new()
var remaster_scenery = Scenery.new()
var remaster_destruction = Destruction.new()
var remaster_bench := preload("res://remaster/bench_interaction.gd").new()
var _texture_enhancement = TextureEnhancement.new()
const PalaceWindowLight := preload("res://remaster/visuals/palace_window_light.gd")
const LightShafts := preload("res://remaster/visuals/canopy_light_shafts.gd")
var _facade_builder = preload("res://remaster/visuals/recessed_facades.gd").new()
var _facade_instances: Array[MeshInstance3D] = []
var _turf_projection := preload("res://remaster/visuals/turf_projection.gd").new()
var remaster_moon_lights := preload("res://remaster/visuals/moon_stone_lights.gd").new()
var temple_lift_view := preload("res://remaster/visuals/temple_lift_view.gd").new()
var remaster_window_eyes := preload("res://remaster/visuals/window_eyes.gd").new()
var _preferences_panel
var _link_menu
var _settings_open := false
var _settings_paused_world := false
var _camera_offsets: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _playing_from_host := false
var _remote_world_generation := -1
var _camera_mouse_capture := false
var _performance_label: Label
var _performance_elapsed := 0.0
var _performance_frames := 0
var _frame_shown_at := 0
var _pose_origins: Dictionary = {}
var _pose_offsets: Dictionary = {}
var _camera_from := Transform3D.IDENTITY
var _camera_to := Transform3D.IDENTITY
var _interpolate_camera := false
var checkpoint_directory: String:
	get:
		return checkpoint_store.save_directory
	set(value):
		checkpoint_store.save_directory = value
var session_notice: String = ""
var _session_generation: int = -1
var _extension: GDExtension
var _world: Node3D
var authored_prop_finish = preload("res://remaster/visuals/authored_prop_finish.gd").new()
var room_visibility = preload("res://remaster/visuals/room_visibility.gd").new()
var cinematic_sets := preload("res://remaster/visuals/cinematic_sets.gd").new()
var _world_zone_meshes: Dictionary = {}
var _drawn_world_zones: PackedInt32Array
var _split_room_masks: Dictionary = {}
var _drawn_room_masks: Dictionary = {}
var _texture_link_indices: PackedInt32Array
var _linked_world_materials: Array[Dictionary] = []
var _actors: Node3D
var _native_effects
var _stage_wings := Node3D.new()
var _sky: Node3D
var _scenery_guards := PackedVector3Array()
var _backdrop
var _camera: Camera3D
var _textures: Array[Texture2D] = []
var _materials: Dictionary = {}
var _pc_texture_variants: Dictionary = {}
var _actor_nodes: Dictionary = {}
var _geometry_cache: Dictionary = {}
var _native_audio
var native_audio_enabled: bool = OS.get_environment("TIMEBUSTERS_NATIVE_AUDIO") != "0"
var _speech_player: AudioStreamPlayer
var _speech_key: String = ""
var _status: Label
var _root_edit: LineEdit
var _levels: OptionButton
var _languages: OptionButton
var _pause_button: Button
var _coop_button: CheckButton
var _host_panel: PanelContainer
var _panel_toggle: Button
var _bench_hint = preload("res://remaster/bench_hint.gd").new()
var _hud: Label
var _fade_multiply: CanvasItemMaterial
var _actions: Array[String] = []
var _native_overlay
var _native_hud_sprites
var _fade: ColorRect
var _top_bar: ColorRect
var _bottom_bar: ColorRect

const BUTTONS := {"up":0x1000, "right":0x2000, "down":0x4000, "left":0x8000,
	"cross":0x40, "square":0x80, "circle":0x20, "triangle":0x10,
	"switch":0x08, "call":0x04, "l2":0x01, "r2":0x02, "pause":0x800}

func _ready() -> void:
	var bundled := AssetLayoutScript.is_bundled()
	if bundled or game_root.is_empty():
		game_root = AssetLayoutScript.default_data_root()
	Engine.max_fps = 60
	_world = Node3D.new()
	_world.name = "OriginalWorld"
	add_child(_world)
	_stage_wings.name = "ArenaBackdrop"
	add_child(_stage_wings)
	_sky = Node3D.new()
	_sky.name = "OriginalSky"
	add_child(_sky)
	_actors = Node3D.new()
	_actors.name = "OriginalActors"
	add_child(_actors)
	_native_effects = NativeEffectsScript.new()
	_native_effects.name = "OriginalEffects"
	add_child(_native_effects)
	_native_effects.configure(
		func(data: Dictionary, background: bool): return _make_instance(data, background, true),
		func(data: Dictionary): return _make_mesh(data, false),
		func(data: Dictionary, background: bool): return _material(data, background, true),
		_same_geometry)
	_camera = Camera3D.new()
	_camera.name = "GameCamera"
	_camera.current = true
	_camera.near = WORLD_NEAR_CLIP
	_camera.far = LEGACY_FAR_CLIP
	_camera.fov = 60.0
	add_child(_camera)
	_backdrop = NativeBackdropScript.new()
	_backdrop.name = "NativeBackdrop"
	add_child(_backdrop)
	_backdrop.configure(_camera)
	_native_audio = NativeAudioScript.new()
	add_child(_native_audio)
	_speech_player = AudioStreamPlayer.new()
	_speech_player.volume_linear = 1.0
	add_child(_speech_player)
	_native_audio.bind_speech(_speech_player)
	_create_ui()
	_setup_input()
	_setup_remaster()
	var initial_level: String = CAMPAIGN_START_LEVEL
	var initial_language: String = "RU"
	var continue_saved: bool = false
	var continue_slot := ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--data-root=") and not bundled:
			game_root = arg.trim_prefix("--data-root=")
		elif arg.begins_with("--level="):
			initial_level = arg.trim_prefix("--level=").to_upper()
		elif arg.begins_with("--language="):
			initial_language = arg.trim_prefix("--language=").to_upper()
		elif arg == "--continue":
			continue_saved = true
		elif arg.begins_with("--slot="):
			continue_slot = arg.trim_prefix("--slot=")
	_root_edit.text = game_root
	_root_edit.editable = not bundled
	_refresh_levels()
	if auto_start:
		if continue_saved:
			if continue_slot.is_empty():
				continue_slot = checkpoint_store.newest_numbered_slot()
			load_checkpoint(continue_slot)
		else:
			start_level(initial_level, initial_language, initial_level != CAMPAIGN_START_LEVEL)

func _create_ui() -> void:
	var overlay := CanvasLayer.new()
	add_child(overlay)
	var gui := Control.new()
	gui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	gui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(gui)
	gui.add_child(_bench_hint)
	_fade = ColorRect.new()
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.color = Color(0,0,0,0)
	_fade_multiply = CanvasItemMaterial.new()
	_fade_multiply.blend_mode = CanvasItemMaterial.BLEND_MODE_MUL
	gui.add_child(_fade)
	_top_bar = ColorRect.new()
	_top_bar.color = Color.BLACK
	_top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gui.add_child(_top_bar)
	_bottom_bar = ColorRect.new()
	_bottom_bar.color = Color.BLACK
	_bottom_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gui.add_child(_bottom_bar)
	_native_hud_sprites = NativeHudSpritesScript.new()
	_native_hud_sprites.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	gui.add_child(_native_hud_sprites)
	# Native text sits above the HUD-sheet artwork, including the credits backdrop.
	_native_overlay = NativeOverlayScript.new()
	_native_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	gui.add_child(_native_overlay)
	# Native order: bars/boxes/text first, then multiply fade; host controls above.
	gui.move_child(_fade, gui.get_child_count() - 1)
	var panel := PanelContainer.new()
	_host_panel = panel
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	panel.offset_bottom = 110
	gui.add_child(panel)
	_panel_toggle = Button.new()
	_panel_toggle.focus_mode = Control.FOCUS_NONE
	_panel_toggle.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_panel_toggle.offset_left = -150
	_panel_toggle.offset_right = -8
	_panel_toggle.offset_top = 3
	_panel_toggle.offset_bottom = 29
	_panel_toggle.text = "Скрыть · F10"
	_panel_toggle.tooltip_text = "Панель: F10. Игровая пауза: P. Сохранение: F5."
	_panel_toggle.pressed.connect(_on_host_panel_toggle)
	gui.add_child(_panel_toggle)
	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 8)
	panel.add_child(margin)
	var column := VBoxContainer.new()
	margin.add_child(column)
	var title := Label.new()
	title.text = "Time Busters · Меню: Enter/Space — выбор, Esc/R — назад"
	column.add_child(title)
	var row := HBoxContainer.new()
	column.add_child(row)
	_levels = OptionButton.new()
	_levels.custom_minimum_size.x = 160
	_levels.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_levels)
	_languages = OptionButton.new()
	_languages.add_item("RU")
	_languages.add_item("EN")
	row.add_child(_languages)
	var new_game_button := Button.new()
	new_game_button.text = "Новая игра"
	new_game_button.pressed.connect(_on_new_campaign_pressed)
	row.add_child(new_game_button)
	var load_button := Button.new()
	load_button.text = "Открыть ресурс"
	load_button.tooltip_text = "Отладочный запуск выбранного ресурса с новым прогрессом."
	load_button.pressed.connect(_on_load_pressed)
	row.add_child(load_button)
	var restart_button := Button.new()
	restart_button.text = "Сбросить уровень"
	restart_button.tooltip_text = "Заново открыть текущий уровень без накопленного прогресса."
	restart_button.pressed.connect(_on_restart_pressed)
	row.add_child(restart_button)
	_coop_button = CheckButton.new()
	_coop_button.text = "Два игрока"
	_coop_button.toggled.connect(set_coop)
	row.add_child(_coop_button)
	_pause_button = Button.new()
	_pause_button.text = "Пауза"
	_pause_button.toggle_mode = true
	_pause_button.toggled.connect(_on_pause_toggled)
	row.add_child(_pause_button)
	var session_row := HBoxContainer.new()
	column.add_child(session_row)
	var options := Button.new()
	options.text = "Настройки / Settings · F1"
	options.pressed.connect(_open_preferences)
	session_row.add_child(options)
	var link := Button.new()
	link.text = "Сетевая игра / Network"
	link.pressed.connect(func(): _link_menu.popup_centered(Vector2i(350, 260)))
	session_row.add_child(link)
	for spec: Array in [["Повторить уровень", _on_reload_pressed], ["Сохранить · F5", _on_save_pressed], ["Продолжить · F9", _on_restore_pressed]]:
		var button := Button.new()
		button.text = spec[0]
		if str(spec[0]).begins_with("Сохранить"):
			_save_button = button
		button.pressed.connect(spec[1])
		session_row.add_child(button)
	_checkpoint_hint = Label.new()
	_checkpoint_hint.text = "Игровая пауза: P → F5. Возврат к входу на уровень."
	_checkpoint_hint.add_theme_font_size_override("font_size", 13)
	session_row.add_child(_checkpoint_hint)
	var path_row := HBoxContainer.new()
	column.add_child(path_row)
	var path_label := Label.new()
	path_label.text = "Данные:"
	path_row.add_child(path_label)
	_root_edit = LineEdit.new()
	_root_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	path_row.add_child(_root_edit)
	_status = Label.new()
	_hud = Label.new()
	for label: Label in [_status, _hud]:
		label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		label.offset_left = 8.0
		label.offset_right = -8.0
		label.offset_top = -8.0
		label.offset_bottom = -8.0
		label.grow_vertical = Control.GROW_DIRECTION_BEGIN
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		gui.add_child(label)
		label.minimum_size_changed.connect(_layout_host_footer)
	_status.text = "WASD/стрелки: движение · Space: прыжок · F/E/R: действия · Tab: смена · Q: позвать · Z/C: камера/вид от лица · Esc: пропуск речи"
	_hud.add_theme_color_override("font_shadow_color", Color.BLACK)
	_hud.add_theme_constant_override("shadow_offset_x", 1)
	_hud.add_theme_constant_override("shadow_offset_y", 1)
	gui.resized.connect(_layout_host_footer)
	_layout_host_footer()
	for button: Node in gui.find_children("*", "BaseButton", true, false):
		(button as Control).focus_mode = Control.FOCUS_NONE

func _layout_host_footer() -> void:
	var hud_bottom := _status.offset_bottom - _status.get_combined_minimum_size().y - 4.0
	_hud.offset_bottom = hud_bottom
	_hud.offset_top = hud_bottom
	if not loaded:
		return
	var footer_height := maxf(70.0, -hud_bottom + _hud.get_combined_minimum_size().y)
	var bottom_text: bool = _native_overlay.covers_bottom(footer_height)
	var session: Dictionary = last_frame.get("session", {})
	_hud.visible = not bottom_text and not _native_hud_sprites.covers_bottom(footer_height)
	_status.visible = _checkpoint_busy() or not bottom_text or not str(session.get("transition_error", "")).is_empty() or session.get("quit_requested", false)

func set_host_panel_visible(value: bool) -> void:
	if not is_instance_valid(_host_panel):
		return
	if not value:
		var focus: Control = get_viewport().gui_get_focus_owner()
		if focus != null and _host_panel.is_ancestor_of(focus):
			focus.release_focus()
	_host_panel.visible = value
	_panel_toggle.text = "Скрыть · F10" if value else "Панель · F10"

func _on_host_panel_toggle() -> void:
	set_host_panel_visible(not _host_panel.visible)

func _input(event: InputEvent) -> void:
	if not _settings_open:
		remaster_input.consume_event(event)
	if event is InputEventKey and event.pressed and not event.echo:
		var code: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
		if code == KEY_F1:
			_open_preferences()
			get_viewport().set_input_as_handled()
		elif code == KEY_F2:
			_camera_mouse_capture = not _camera_mouse_capture
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if _camera_mouse_capture else Input.MOUSE_MODE_VISIBLE
			get_viewport().set_input_as_handled()
	if has_input_focus and event is InputEventKey and event.pressed and not event.echo and (event.keycode == KEY_F10 or event.physical_keycode == KEY_F10):
		_on_host_panel_toggle()
		get_viewport().set_input_as_handled()

func _ensure_bridge() -> bool:
	if bridge != null:
		_sync_key_prompt_names()
		return true
	_extension = load("res://native/tb_reference.gdextension") as GDExtension
	if _extension == null or not _extension.is_library_open() or not ClassDB.class_exists("TbReferenceBridge"):
		_show_error("Игровой модуль не загружен. Проверьте локальную сборку расширения.")
		return false
	bridge = ClassDB.instantiate("TbReferenceBridge") as RefCounted
	if bridge == null:
		_show_error("Не удалось создать игровой мир.")
		return false
	if not bridge.has_method("set_audio_output_enabled"):
		_show_error("Нужна текущая версия игрового модуля с выводом звука.")
		return false
	_sync_key_prompt_names()
	if bridge.has_method("set_high_detail_actors"):
		bridge.call("set_high_detail_actors", bool(remaster_preferences.get_value("remaster_enabled")))
	var output: Dictionary = bridge.call("set_audio_output_enabled", native_audio_enabled)
	_native_audio.consume_packets(output.get("audio_output", []))
	return true

func _sync_actor_mod_poses() -> void:
	if bridge == null or not bridge.has_method("set_actor_mod_pose_enabled"):
		return
	var needed := not _playing_from_host and (remaster_actor_models.wants_native_pose() or remaster_link.peer_wants_actor_pose())
	if needed != _actor_mod_pose_export:
		bridge.call("set_actor_mod_pose_enabled", needed)
		_actor_mod_pose_export = needed


func _refresh_levels() -> void:
	_levels.clear()
	var names: Array[String] = []
	var directory := DirAccess.open(game_root.path_join("BZE"))
	if directory != null:
		for file: String in directory.get_files():
			if file.get_extension().to_lower() in ["bze", "bzr"]:
				var level := file.get_basename().to_upper()
				if level not in names:
					names.append(level)
	names.sort()
	if names.is_empty():
		names.assign(["GRANNY", "ARCA01"])
	for name_value: String in names:
		_levels.add_item(name_value)

func start_new_campaign(language: String = "RU") -> bool:
	if _checkpoint_busy():
		return false
	clear_input_focus()
	restore_input_focus()
	_set_local_pause(false)
	return start_level(CAMPAIGN_START_LEVEL, language)

func start_level(level: String, language: String, debug_entry := false) -> bool:
	if _checkpoint_busy():
		return false
	_resume_warning = ""
	_active_slot = "slot1"
	_clear_world()
	manual_steps = 0
	physics_callbacks = 0
	last_error = ""
	session_notice = ""
	if not _ensure_bridge():
		return false
	var result: Dictionary = bridge.call("load_level", game_root, level, language)
	_native_audio.consume_packets(result.get("audio_output", []))
	if not result.get("ok", false):
		_show_error(str(result.get("error", result)))
		return false
	if not bridge.has_method("set_session_enabled"):
		_show_error("Нужна текущая локальная сборка игрового модуля с поддержкой сохранений.")
		return false
	bridge.call("set_session_enabled", true)
	return _install_loaded_world(true, debug_entry)

func _install_loaded_world(apply_preferred_coop: bool = false, debug_entry := false) -> bool:
	scene_info = bridge.call("get_scene")
	if not scene_info.get("ok", false) or scene_info.get("placeholder", true):
		_show_error("Ресурсы исходного уровня не подтверждены.")
		return false
	room_visibility.configure(scene_info.get("room_layout", []))
	remaster_lighting.set_level(str(scene_info.get("level", "")))
	_texture_enhancement.configure(scene_info.get("textures", []))
	for spec: Dictionary in scene_info.get("textures", []):
		var width: int = int(spec.get("width", 0))
		var height: int = int(spec.get("height", 0))
		var rgba: PackedByteArray = spec.get("rgba", PackedByteArray())
		if width < 1 or height < 1 or rgba.size() != width * height * 4:
			_show_error("Повреждены размеры текстуры исходного уровня.")
			_clear_world()
			return false
		var image := Image.create_from_data(width, height, false, Image.FORMAT_RGBA8, rgba)
		_textures.append(ImageTexture.create_from_image(image))
	_native_overlay.configure_scene(scene_info, _textures, _ui_texture)
	_native_hud_sprites.configure_scene(scene_info, _textures, _ui_texture)
	for mesh_data: Dictionary in scene_info.get("static_meshes", []):
		var painted := ArenaBackdrop.is_painted_scenery(str(scene_info.get("level", "")), int(mesh_data.get("texture", -1)))
		var instance := _make_instance(mesh_data, false, painted)
		if instance == null:
			_show_error("Недопустимая геометрия уровня.")
			_clear_world()
			return false
		_world.add_child(instance)
		var texture_key: String = _texture_enhancement.key_for(int(mesh_data.get("texture", -1)))
		_turf_projection.register(instance, mesh_data, texture_key)
		var recessed: Dictionary = _facade_builder.build(mesh_data, texture_key)
		if not recessed.is_empty():
			instance.set_meta("flat_facade", instance.mesh)
			instance.set_meta("recessed_facade", _make_mesh(recessed))
			_facade_instances.append(instance)
			if recessed.has("eye_anchors"):
				remaster_window_eyes.mount(instance, recessed.eye_anchors, str(scene_info.level), int(mesh_data.get("zone", -1)))
		_track_texture_link(instance, mesh_data, false)
		var zone: int = int(mesh_data.get("zone", -1))
		if zone > 0:
			if not _world_zone_meshes.has(zone):
				_world_zone_meshes[zone] = []
			_world_zone_meshes[zone].append(instance)
	if scene_info.get("level", "") in ArenaBackdrop.SCENES:
		for section_index in scene_info.static_meshes.size():
			var native_section: Dictionary = scene_info.static_meshes[section_index]
			var original: MeshInstance3D = _world.get_child(section_index)
			var wider := native_section.duplicate()
			wider.vertices = ArenaBackdrop.widen(native_section.vertices)
			original.set_meta("native_stage", original.mesh)
			original.set_meta("wide_stage", _make_mesh(wider))
			var wing := ArenaBackdrop.extend(native_section)
			if not wing.is_empty():
				_stage_wings.add_child(_make_instance(wing, false, ArenaBackdrop.is_painted_scenery(str(scene_info.level), int(wing.texture))))
	var authored_far: float = float(scene_info.get("world_far_clip", 0.0))
	_camera.far = authored_far if authored_far > _camera.near else LEGACY_FAR_CLIP
	var backdrop_far: float = _camera.far
	for mesh_data: Dictionary in scene_info.get("sky_meshes", []):
		var instance := _make_instance(mesh_data, true)
		if instance == null:
			continue
		_backdrop.prepare_mesh(instance, str(scene_info.get("level", "")), str(mesh_data.get("name", "")))
		_sky.add_child(instance)
		_track_texture_link(instance, mesh_data, true)
		backdrop_far = maxf(backdrop_far, float(mesh_data.get("far_clip", 0.0)))
	_backdrop.set_active(_sky.get_child_count() > 0, backdrop_far)
	remaster_views.set_backdrop_active(_sky.get_child_count() > 0, backdrop_far)
	cinematic_sets.configure(str(scene_info.get("level","")), _world)
	remaster_views.prepare_collision(_world)
	var surfaces := PackedVector3Array()
	if bridge.has_method("get_debris_surfaces"):
		surfaces = bridge.call("get_debris_surfaces")
	if debug_entry and not DebugEntry.settle(bridge, surfaces, _native_audio.consume_packets):
		_clear_world()
		_show_error("Не удалось определить точку входа при отладочной загрузке уровня.")
		return false
	remaster_destruction.set_world(str(scene_info.get("level", "")), _world, surfaces)
	remaster_views.set_ui_language(str(scene_info.get("language", "RU")) == "EN")
	remaster_atmosphere.set_level(str(scene_info.get("level", "")), scene_info)
	for actor: Dictionary in bridge.call("get_frame").get("actors", []):
		var position: Vector3 = actor.get("position", Vector3.INF)
		if position.is_finite() and not position.is_zero_approx():
			_scenery_guards.append(position)
	_configure_scenery()
	loaded = true
	for index: int in range(_levels.item_count):
		if _levels.get_item_text(index) == str(scene_info.get("level", "")).to_upper():
			_levels.select(index)
	_languages.select(1 if str(scene_info.get("language", "RU")) == "EN" else 0)
	if apply_preferred_coop and cooperative:
		bridge.call("set_coop", true)
	last_frame = bridge.call("get_frame")
	cooperative = bool(last_frame.get("coop", false))
	_coop_button.set_pressed_no_signal(cooperative)
	_apply_coop_view()
	_session_generation = int(last_frame.get("session", {}).get("generation", -1))
	if not _playing_from_host:
		remaster_destruction.step(last_frame, bridge, false)
	_present(last_frame)
	get_viewport().gui_release_focus()
	_update_status()
	return true

func _clear_world() -> void:
	temple_lift_view.clear()
	cinematic_sets.clear(remaster_scenery)
	remaster_bench.clear()
	_bench_hint.clear_hint(remaster_views)
	remaster_destruction.clear()
	remaster_views.clear_collision()
	remaster_atmosphere.set_level("")
	remaster_lighting.set_level("")
	remaster_scenery.configure({}, false)
	remaster_actor_models.set_scene("", "", false)
	_sync_actor_mod_poses()
	remaster_prop_models.set_scene("", "", false)
	_pose_origins.clear()
	_pose_offsets.clear()
	_scenery_guards.clear()
	_interpolate_camera = false
	_frame_shown_at = 0
	loaded = false
	if is_instance_valid(_native_audio):
		_native_audio.clear_sfx()
	last_frame = {}
	scene_info = {}
	_speech_key = ""
	if is_instance_valid(_speech_player):
		_speech_player.stop()
	for parent: Node3D in [_world, _actors, _sky, _stage_wings]:
		if not is_instance_valid(parent):
			continue
		for child: Node in parent.get_children():
			parent.remove_child(child)
			child.queue_free()
	if is_instance_valid(_native_overlay):
		_native_overlay.clear_overlay()
	if is_instance_valid(_native_hud_sprites):
		_native_hud_sprites.clear_overlay()
	_native_effects.clear_effects()
	_world_zone_meshes.clear()
	_texture_link_indices = PackedInt32Array()
	_linked_world_materials.clear()
	_drawn_world_zones = PackedInt32Array()
	_split_room_masks = {}
	_drawn_room_masks = {}
	_actor_nodes.clear()
	_geometry_cache.clear()
	_materials.clear()
	_pc_texture_variants.clear()
	_facade_instances.clear()
	_turf_projection.clear()
	remaster_window_eyes.clear()
	remaster_moon_lights.clear()
	_texture_enhancement.clear()
	_textures.clear()
	_backdrop.set_active(false, LEGACY_FAR_CLIP)
	if is_instance_valid(_fade):
		_fade.material = null
		_fade.color.a = 0.0
		_fade.visible = true
	if is_instance_valid(_hud):
		_hud.text = ""
		_hud.visible = true
	if is_instance_valid(_status):
		_status.visible = true

func _make_instance(data: Dictionary, background: bool, effect: bool = false) -> MeshInstance3D:
	var mesh := _make_mesh(data, not background and not effect)
	if mesh == null:
		return null
	var instance := MeshInstance3D.new()
	var mesh_name: String = str(data.get("name", "Mesh")).validate_node_name()
	instance.name = "Mesh" if mesh_name.is_empty() else mesh_name
	instance.mesh = mesh
	instance.material_override = _material(data, background, effect)
	_update_mesh_lighting(instance)
	return instance

func _make_mesh(data: Dictionary, with_normals: bool = true) -> ArrayMesh:
	var vertices: PackedVector3Array = data.get("vertices", PackedVector3Array())
	var indices: PackedInt32Array = data.get("indices", PackedInt32Array())
	if vertices.is_empty() or indices.is_empty() or indices.size() % 3 != 0:
		return null
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	if with_normals:
		arrays[Mesh.ARRAY_NORMAL] = WorldLighting.generate_normals(vertices, indices)
	var uvs: PackedVector2Array = data.get("uvs", PackedVector2Array())
	var colors: PackedColorArray = data.get("colors", PackedColorArray())
	if uvs.size() == vertices.size():
		arrays[Mesh.ARRAY_TEX_UV] = uvs
	if colors.size() == vertices.size():
		arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func _material(data: Dictionary, background: bool, effect: bool = false) -> StandardMaterial3D:
	var texture_index: int = int(data.get("texture", -1))
	var link: int = int(data.get("texture_anim", -1))
	if link >= 0 and link < _texture_link_indices.size() and _texture_link_indices[link] >= 0:
		texture_index = _texture_link_indices[link]
	var blend: int = int(data.get("blend", 0))
	var two_sided: bool = bool(data.get("two_sided", false))
	var pc_variant: int = int(data.get("pc_texture_variant", -1))
	var can_light := not background and not effect and blend <= 1
	var shaft_profile := LightShafts.Profile.NONE
	if not background and not effect:
		shaft_profile = LightShafts.profile_for(str(scene_info.get("level", "")), str(data.get("name", "")), blend, pc_variant)
	var key: String = "%d:%d:%d:%s:%s:%d" % [texture_index, blend, pc_variant, two_sided, can_light, shaft_profile]
	if _materials.has(key):
		return _materials[key]
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = false
	material.cull_mode = BaseMaterial3D.CULL_DISABLED if two_sided else BaseMaterial3D.CULL_BACK
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	var texture_has_alpha: bool = false
	if texture_index >= 0 and texture_index < _textures.size():
		material.albedo_texture = _textures[texture_index]
		texture_has_alpha = bool(scene_info["textures"][texture_index].get("has_alpha", false))
	if blend == 1 or (blend == 0 and texture_has_alpha):
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		material.alpha_scissor_threshold = 0.1
	elif blend >= 2:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		if pc_variant < 0 or material.albedo_texture == null:
			if blend == 3:
				material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			elif blend == 4:
				material.blend_mode = BaseMaterial3D.BLEND_MODE_SUB
	material.set_meta("native_texture_slot", texture_index)
	material.set_meta("pc_texture_variant", pc_variant)
	material.set_meta("composite_mode", pc_variant if blend >= 2 else -1)
	material.set_meta("can_light", can_light)
	if shaft_profile != LightShafts.Profile.NONE:
		material.set_meta("light_shaft_profile", shaft_profile)
	_materials[key] = material
	_apply_material_detail(material)
	remaster_lighting.apply_material(material, can_light)
	return material

func _update_mesh_lighting(instance: MeshInstance3D) -> void:
	var material := instance.material_override
	remaster_lighting.apply_instance(instance, bool(material.get_meta("can_light", false)) if material != null else false)

func _apply_material_detail(material: StandardMaterial3D) -> void:
	var index := int(material.get_meta("native_texture_slot", -1))
	if index < 0 or index >= _textures.size():
		return
	var enabled := bool(remaster_preferences.get_value("remaster_enabled"))
	var mode := int(material.get_meta("composite_mode", -1))
	var enhanced := enabled and bool(remaster_preferences.get_value("high_resolution_textures"))
	var source: Texture2D = _pc_variant_texture(index, mode) if mode >= 0 and not enhanced else _textures[index]
	if enabled:
		source = _texture_enhancement.material_texture(source, str(scene_info.level), str(scene_info.language), index, enhanced, mode)
		if material.has_meta("light_shaft_profile"):
			source = LightShafts.soften(source, material.get_meta("light_shaft_profile"))
	material.albedo_texture = source
	PalaceWindowLight.apply(material, _texture_enhancement.key_for(index), enabled)
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC if enabled else BaseMaterial3D.TEXTURE_FILTER_LINEAR

func _ui_texture(slot: int, enhanced: bool) -> Texture2D:
	return _texture_enhancement.ui_texture(_textures[slot], str(scene_info.level), str(scene_info.language),
		slot, enhanced, float(scene_info.get("pc_tex_gamma", 1.0)))

func _pc_variant_texture(slot: int, mode: int) -> Texture2D:
	var key := Vector2i(slot, mode)
	if not _pc_texture_variants.has(key):
		var spec: Dictionary = scene_info["textures"][slot]
		var input := spec.duplicate()
		if spec.has("pc_raw_rgba"):
			input["rgba"] = spec["pc_raw_rgba"]
		var variant: ImageTexture = PcTranslucency.make_texture(input, mode)
		_pc_texture_variants[key] = variant if variant != null else _textures[slot]
	return _pc_texture_variants[key]


func _track_texture_link(instance: MeshInstance3D, data: Dictionary, background: bool) -> void:
	if int(data.get("texture_anim", -1)) >= 0:
		_linked_world_materials.append({"instance":instance, "data":data, "background":background})


func _present_texture_links(indices: PackedInt32Array) -> bool:
	if _texture_link_indices == indices:
		return false
	_texture_link_indices = indices
	for entry: Dictionary in _linked_world_materials:
		var instance: MeshInstance3D = entry.instance
		instance.material_override = _material(entry.data, entry.background)
		_update_mesh_lighting(instance)
	return true


func present_cinematic_set(eye: Vector3, show_all: bool = false) -> void:
	if cinematic_sets.enabled:
		cinematic_sets.present(eye, show_all, remaster_scenery, remaster_atmosphere.get_node_or_null("ChimneySmoke"))

func _present_world_zones(draw_zones: PackedInt32Array) -> void:
	if _world_zone_meshes.size() < 2:
		return
	# The native first draw zone is the camera's authored territory.
	# During an unclassified frame the scene uses its conservative full view.
	var selected := draw_zones
	if not selected.is_empty() and not _world_zone_meshes.has(selected[0]):
		selected = PackedInt32Array()
	remaster_scenery.present_world_zones(selected, _split_room_masks)
	remaster_atmosphere.present_world_zones(selected, _split_room_masks)
	if selected == _drawn_world_zones and _split_room_masks == _drawn_room_masks:
		return
	_drawn_world_zones = selected
	_drawn_room_masks = _split_room_masks
	for zone: int in _world_zone_meshes:
		var shown: bool = selected.is_empty() or selected.has(zone)
		for instance: MeshInstance3D in _world_zone_meshes[zone]:
			instance.visible = shown
			instance.layers = int(_split_room_masks.get(zone, 1))
	remaster_window_eyes.sync_wall_layers()


func _personal_world_zones(frame: Dictionary, authored_room: int) -> PackedInt32Array:
	var selected := PackedInt32Array()
	var cameras: Array[Camera3D] = []
	if remaster_views.is_personal_view():
		for viewport: SubViewport in remaster_views.viewports():
			cameras.append(viewport.get_camera_3d())
	else:
		cameras.append(_camera)
	var selections: Array[PackedInt32Array] = []
	for index in cameras.size():
		var viewpoint := cameras[index]
		if viewpoint == null:
			continue
		var player := 1 if _playing_from_host else index
		var actor: Dictionary = frame.actors[player]
		var room: int = room_visibility.room_at(actor.position, authored_room)
		var selection: PackedInt32Array = room_visibility.visible_rooms(room, viewpoint)
		selections.append(selection)
		for visible: int in selection:
			if not selected.has(visible):
				selected.append(visible)
	if selections.size() == 2:
		_split_room_masks = room_visibility.split_masks(cameras[0], cameras[1], selections[0], selections[1])
	return selected

func _present(frame: Dictionary) -> void:
	_native_overlay.set_native_frame(frame.get("overlay", {}))
	_native_hud_sprites.set_native_frame(frame.get("overlay", {}))
	if not frame.get("ok", false):
		return
	var previous_camera := _camera_to
	var camera: Dictionary = frame.get("camera", {})
	var eye: Vector3 = camera.get("eye", Vector3.ZERO)
	var look: Vector3 = camera.get("look", Vector3.FORWARD)
	var camera_relief: Dictionary = {}
	if eye.is_finite() and look.is_finite() and eye.distance_squared_to(look) > 0.00001:
		if bool(remaster_preferences.get_value("remaster_enabled")):
			camera_relief = CameraObstruction.tracking_view(frame, eye, look, remaster_views._avoid_camera_wall,
				remaster_views.camera_wall_hit, previous_camera.origin if _frame_shown_at > 0 else Vector3.INF)
			eye = camera_relief.get("eye", eye)
			look = camera_relief.get("look", look)
		_camera.position = eye
		var up := Vector3.UP
		var view := (look - eye).normalized()
		if view.cross(up) == Vector3.ZERO:
			var right: Vector3 = _camera.global_transform.basis.x
			right -= view * right.dot(view)
			if not right.is_finite() or right.length_squared() <= 0.000000000001:
				right = Vector3.RIGHT
			up = right.cross(view).normalized()
		_camera.look_at(look, up)
		_camera.near = CameraObstruction.near_plane(_camera, frame, WORLD_NEAR_CLIP)
		_sky.position = eye
		_backdrop.follow()
	var shared := _needs_authored_camera(frame)
	remaster_views.present(frame, shared)
	_bench_hint.present(self, frame)
	var personal_camera := not shared and (remaster_views.is_personal_view() or _playing_from_host or _camera_offsets[0].length_squared() > 0.00001)
	if not shared and (_playing_from_host or (not remaster_views.is_personal_view() and _camera_offsets[0].length_squared() > 0.00001)):
		var player := 1 if _playing_from_host else 0
		var view_offset: Vector2 = _camera_offsets[0]
		_camera.global_transform = remaster_views.personal_transform(player, frame, view_offset.x, view_offset.y)
		_sky.position = _camera.position
		_backdrop.follow()
	_split_room_masks = {}
	var zones: PackedInt32Array = frame.get("world_draw_zones", PackedInt32Array())
	var native_portal_view := not personal_camera and _uses_gameplay_room_view(frame)
	if _world_zone_meshes.size() > 1 and not zones.is_empty():
		if personal_camera:
			zones = _personal_world_zones(frame, zones[0])
		elif native_portal_view:
			zones = room_visibility.add_camera_neighbours(zones, _camera)
		elif _uses_cinematic_framing(frame):
			zones = room_visibility.resolve_cutaway(str(scene_info.get("level", "")), zones, _camera.global_position)
	_present_world_zones(zones)
	remaster_scenery.present_horizon(_camera, remaster_views)
	present_cinematic_set(_camera.global_position)
	_camera_to = _camera.global_transform
	_camera_from = previous_camera
	_interpolate_camera = automatic_simulation and not shared and not remaster_views.is_personal_view() and _frame_shown_at > 0 and previous_camera.origin.distance_to(_camera_to.origin) <= 2.0
	_frame_shown_at = Time.get_ticks_usec()
	_pose_offsets.clear()
	remaster_atmosphere.present(frame)
	remaster_window_eyes.flights.present(self, remaster_window_eyes.pairs, frame, float(frame.get("tick", 0))/30.0)
	remaster_window_eyes.set_presentation_time(float(frame.get("tick", 0))/30.0)
	var links_changed := _present_texture_links(frame.get("texture_links", PackedInt32Array()))
	var level: String = scene_info.get("level", "")
	var seen: Dictionary = {}
	var wall_contact := Callable(remaster_destruction.debris, "world_contact")
	for actor: Dictionary in frame.get("actors", []):
		var uid: int = int(actor.get("uid", -1))
		seen[uid] = true
		var node: Node3D = _actor_nodes.get(uid)
		if node == null:
			node = Node3D.new()
			node.name = "Actor_%d" % uid
			_actors.add_child(node)
			_actor_nodes[uid] = node
		node.position = Vector3.ZERO
		var source_position: Vector3 = actor.get("position", Vector3.INF)
		if source_position.is_finite():
			var old: Vector3 = _pose_origins.get(uid, source_position)
			var displacement := old - source_position
			if automatic_simulation and not shared and displacement.length_squared() < 1.0:
				_pose_offsets[uid] = displacement
			_pose_origins[uid] = source_position
		var meshes: Array = actor.get("meshes", [])
		var through_door := native_portal_view and zones.has(int(actor.get("portal_pose_room", -1)))
		node.visible = (bool(actor.get("visible", false)) or through_door) and not meshes.is_empty()
		var visual_offset := DroppedLoot.wall_offset(actor, meshes, wall_contact)
		if uid == int(camera_relief.get("uid", -1)):
			visual_offset += Vector3(camera_relief.get("pose_offset", Vector3.ZERO))
		var actor_layers := 1
		if not _split_room_masks.is_empty():
			var actor_room: int = room_visibility.room_at(source_position, -1)
			actor_layers = int(_split_room_masks.get(actor_room, 1))
		for index: int in range(meshes.size()):
			var data: Dictionary = meshes[index]
			var cache_key: String = "%d:%d" % [uid, index]
			var instance: MeshInstance3D
			var new_part := index >= node.get_child_count()
			if new_part:
				instance = _make_instance(data, false)
				if instance == null:
					continue
				node.add_child(instance)
			else:
				instance = node.get_child(index) as MeshInstance3D
			var previous: Dictionary = _geometry_cache.get(cache_key, {})
			if new_part or previous.is_empty() or not _same_geometry(previous, data):
				_set_actor_surface(instance,data,new_part)
				instance.material_override = _material(data, false)
				_geometry_cache[cache_key] = data
			elif links_changed and int(data.get("texture_anim", -1)) >= 0:
				instance.material_override = _material(data, false)
			instance.position = visual_offset + Vector3.UP * GroundMarkers.height(level, actor, data)
			instance.layers = actor_layers
			_update_mesh_lighting(instance)
		for index: int in range(node.get_child_count() - 1, meshes.size() - 1, -1):
			var excess := node.get_child(index)
			node.remove_child(excess)
			excess.queue_free()
	for uid: Variant in _actor_nodes.keys():
		if not seen.has(uid):
			var vanished: Node = _actor_nodes[uid]
			_actors.remove_child(vanished)
			vanished.queue_free()
			_actor_nodes.erase(uid)
			_pose_origins.erase(uid)
	temple_lift_view.present(self,frame)
	remaster_atmosphere.present_water_contacts(frame, _actor_nodes, native_audio_enabled)
	_apply_authored_finishes(frame)
	remaster_actor_models.present(frame.get("actors", []), _actor_nodes)
	remaster_prop_models.present(frame.get("actors", []), _actor_nodes)
	if cinematic_sets.enabled:
		for actor: Dictionary in frame.get("actors",[]):
			var stock := _actor_nodes.get(int(actor.uid)) as Node3D
			if stock != null and not cinematic_sets.includes_actor(stock):
				remaster_actor_models.show_review_actor(int(actor.uid), stock, false)
				remaster_prop_models.show_review_actor(int(actor.uid),stock,false)
	_native_effects.present(frame.get("effects_meshes", []))
	var dark: float = clampf(float(frame.get("fade_dark", 0)) / 4096.0, 0.0, 1.0)
	var source_fade: Dictionary = frame.get("visual", {}).get("fade", {})
	var overlay: PackedByteArray = source_fade.get("overlay_rgba8", PackedByteArray())
	if overlay.size() == 4:
		# Native overlay RGB is a per-channel multiplier; A only switches the effect on.
		_fade.material = _fade_multiply
		_fade.color = Color8(overlay[0], overlay[1], overlay[2], 255)
		_fade.visible = overlay[3] != 0
	else:
		_fade.material = null
		_fade.color = Color(0, 0, 0, dark)
		_fade.visible = true
	var bars: float = absf(float(frame.get("bars", 0)))
	var size := get_viewport().get_visible_rect().size
	var bar_height: float = size.y * bars / 120.0
	_top_bar.size = Vector2(size.x, bar_height)
	_bottom_bar.position = Vector2(0, size.y - bar_height)
	_bottom_bar.size = Vector2(size.x, bar_height)

func _apply_authored_finishes(frame: Dictionary) -> void:
	var level := str(scene_info.get("level", ""))
	remaster_moon_lights.present(scene_info, bool(remaster_preferences.get_value("remaster_enabled")), frame, _actor_nodes, _material)
	if not authored_prop_finish.PROFILE.has(level):
		return
	var enabled := bool(remaster_preferences.get_value("remaster_enabled"))
	for actor: Dictionary in frame.get("actors", []):
		var source := int(actor.source_id)
		if not authored_prop_finish.PROFILE[level].has(source):
			continue
		var stock := _actor_nodes.get(int(actor.uid)) as Node3D
		if not is_instance_valid(stock):
			continue
		var meshes: Array = actor.meshes
		for index in mini(stock.get_child_count(), meshes.size()):
			var instance := stock.get_child(index) as MeshInstance3D
			var part: Dictionary = meshes[index]
			var native := _material(part, false)
			var finish: Material
			var slot := int(part.texture)
			if enabled and slot >= 0 and slot < _textures.size():
				finish = authored_prop_finish.for_part(level, source, part, scene_info.textures[slot],
					actor.position, native.albedo_texture)
			instance.material_override = finish if finish != null else native
			_update_mesh_lighting(instance)

# Some towers and breakable stained glass belong to native actors. Keep the
# remaster mesh on that same actor so native visibility and lifecycle still apply.
func _set_actor_surface(instance: MeshInstance3D,data: Dictionary,new_part: bool) -> void:
	var original: Mesh = instance.mesh if new_part else _make_mesh(data)
	instance.mesh = original
	for variant: String in ["flat_facade","recessed_facade"]:
		if instance.has_meta(variant): instance.remove_meta(variant)
	var key: String = _texture_enhancement.key_for(int(data.get("texture",-1)))
	if not _facade_builder.handles_actor(key): return
	var facade: Dictionary = _facade_builder.build(data,key)
	if facade.is_empty(): return
	var relief := _make_mesh(facade)
	instance.set_meta("flat_facade",original)
	instance.set_meta("recessed_facade",relief)
	if bool(remaster_preferences.get_value("remaster_enabled")): instance.mesh=relief

func _same_geometry(before: Dictionary, after: Dictionary) -> bool:
	for key: String in ["vertices", "indices", "uvs", "colors", "texture", "texture_anim", "blend", "pc_texture_variant", "two_sided"]:
		if before.get(key) != after.get(key):
			return false
	return true

func _sync_speech(speech: Dictionary) -> void:
	var pcm: PackedByteArray = speech.get("pcm_s16le", PackedByteArray())
	if not native_audio_enabled or not speech.get("playing", false) or pcm.is_empty():
		_speech_player.stop()
		_speech_key = ""
		return
	var key: String = "%s:%s" % [speech.get("source_path", ""), speech.get("clip", -1)]
	if key != _speech_key:
		_speech_player.stop()
		var wave := AudioStreamWAV.new()
		wave.format = AudioStreamWAV.FORMAT_16_BITS
		wave.mix_rate = int(speech.get("sample_rate", 44100))
		wave.stereo = int(speech.get("channels", 1)) == 2
		wave.data = pcm
		_speech_player.stream = wave
		_speech_player.play()
		_speech_key = key
	_speech_player.stream_paused = simulation_paused

func advance_frame(p1_buttons: int = 0, p2_buttons: int = 0) -> Dictionary:
	manual_steps += 1
	return _advance_native(p1_buttons, p2_buttons)

func _advance_native(p1_buttons: int, p2_buttons: int, async_checkpoint: bool = false) -> Dictionary:
	if not loaded or bridge == null:
		return {"ok":false, "error":"No loaded world"}
	if _checkpoint_reader != null or (_checkpoint_writer != null and _native_save_request(last_frame) != 0):
		return last_frame
	_sync_actor_mod_poses()
	var rest := remaster_bench.prepare(last_frame, p1_buttons, p2_buttons, _gameplay_input_allowed())
	var frame: Dictionary
	if rest.is_empty():
		frame = bridge.call("step", p1_buttons, p2_buttons)
	else:
		frame = bridge.call("step_with_resting_players", rest.first, rest.second, rest.feet)
	_native_audio.consume_packets(frame.get("audio_output", []))
	if not frame.get("ok", false):
		if frame.get("loaded", false) and (frame.get("blocked", false) or frame.get("quit_requested", false)):
			# A recoverable host request must not discard the retained native world.
			last_frame = bridge.call("get_frame")
			session_notice = str(frame.get("error", "Сессия ожидает выбора действия."))
			_set_local_pause(true)
			_update_status()
			return frame
		_clear_world()
		_show_error(str(frame.get("error", "Simulation failed")))
		return frame
	var generation: int = int(frame.get("session", {}).get("generation", _session_generation))
	if generation != _session_generation:
		_clear_world()
		if not _install_loaded_world():
			return {"ok":false, "error":last_error}
		session_notice = "Уровень загружен. Для сохранения: игровая пауза P, затем F5."
	var session: Dictionary = frame.get("session", {})
	var state: PackedByteArray = frame.get("script_state", PackedByteArray())
	var interactive := _gameplay_input_allowed() and (state.size() <= 9 or state[9] == 0)
	interactive = interactive and not bool(session.get("transition_pending", false))
	if not _playing_from_host:
		remaster_destruction.step(frame, bridge, interactive)
		var destruction_state: Dictionary = remaster_destruction.snapshot()
		if not destruction_state.is_empty():
			frame["destruction"] = destruction_state
	remaster_bench.finish(frame)
	last_frame = frame
	_present(frame)
	if not str(session.get("transition_error", "")).is_empty():
		session_notice = "Переход остановлен: " + str(session.transition_error)
		_set_local_pause(true)
	elif session.get("quit_requested", false):
		session_notice = "Игра вернулась в меню. Продолжите сохранение или начните заново."
		_set_local_pause(true)
	elif _native_save_request(frame) != 0:
		if _native_save_request(frame) != CheckpointStoreScript.AUTHORED_SAVE_REQUEST:
			_acknowledge_native_save(false)
		elif _checkpoint_writer == null:
			if async_checkpoint:
				_start_checkpoint_write(frame, true)
			else:
				var result: Dictionary = checkpoint_store.save_progress(game_root, scene_info, frame, _active_slot, true)
				_acknowledge_native_save(result.ok)
				_present_checkpoint_result(result)
	_update_status()
	remaster_link.publish(str(scene_info.get("level", "")).to_upper(), str(scene_info.get("language", "RU")), frame, str(scene_info.get("source_sha256", "")))
	return frame

func _physics_process(_delta: float) -> void:
	physics_callbacks += 1
	# Manual writes use a frozen payload and can run while the player continues.
	# An authored write must acknowledge the native request before that VM resumes.
	if _checkpoint_reader != null or (_checkpoint_writer != null and _native_save_request(last_frame) != 0):
		return
	if _playing_from_host:
		var visitor_mask := remaster_input.mask(0, false, BUTTONS) if _gameplay_input_allowed() else 0
		_update_view_input(_delta)
		remaster_link.set_actor_pose_request(remaster_actor_models.wants_native_pose())
		remaster_link.send_input(visitor_mask, _camera_offsets[0])
		return
	if automatic_simulation and has_input_focus:
		if Input.is_action_just_pressed("tb_save_checkpoint") and _gameplay_input_allowed():
			_start_player_checkpoint()
			return
		if Input.is_action_just_pressed("tb_load_checkpoint"):
			_on_restore_pressed()
			return
	if not automatic_simulation or not loaded or simulation_paused:
		return
	if Input.is_action_just_pressed("tb_skip_speech") and _gameplay_input_allowed() and not is_native_menu_active():
		request_speech_skip()
	_update_view_input(_delta)
	var p1 := get_input_mask(0)
	var p2 := get_input_mask(1)
	if remaster_link.role == "host" and remaster_link.verified:
		p2 = remaster_link.remote_mask()
		if not _needs_authored_camera(last_frame):
			var angles: Vector2 = remaster_link.remote_look
			var view: Transform3D = remaster_views.personal_transform(1, last_frame, angles.x, angles.y)
			p2 = InputRouter.rebase_directions(p2, _basis_yaw(view.basis), _native_view_yaw(last_frame))
	_advance_native(p1, p2, true)

func _setup_remaster() -> void:
	var args := OS.get_cmdline_user_args()
	remaster_preferences.load_preferences()
	if not DisplayServer.get_name() == "headless" and not args.has("--review"):
		remaster_preferences.apply_visual_settings(get_window())
	remaster_input.preferences = remaster_preferences
	remaster_preferences.apply_binding_overrides(remaster_input)
	for action: String in BUTTONS:
		InputMap.action_erase_events("tb_p1_" + action)
		if InputMap.has_action("tb_p2_" + action):
			InputMap.action_erase_events("tb_p2_" + action)
	remaster_input.configure_devices(Input.get_connected_joypads())
	Input.joy_connection_changed.connect(func(_id: int, _connected: bool): remaster_input.configure_devices(Input.get_connected_joypads()))
	add_child(remaster_destruction)
	add_child(remaster_views)
	remaster_views.configure(_camera, _sky, Callable(_backdrop, "sky_mask_at"))
	remaster_views.set_interpolation_enabled(automatic_simulation)
	remaster_views.mode_changed.connect(func(_mode: String): _set_water_camera_context())
	remaster_views.game_focus_changed.connect(func(focused: bool):
		if focused:
			restore_input_focus()
		else:
			clear_input_focus())
	remaster_views.secondary_input.connect(func(event: InputEvent):
		if not _settings_open:
			remaster_input.consume_event(event))
	add_child(remaster_atmosphere)
	add_child(remaster_lighting)
	add_child(remaster_scenery)
	add_child(remaster_prop_models)
	add_child(remaster_actor_models)
	for environment: Environment in [_backdrop._black, _backdrop._composite, remaster_views._flat_environment, remaster_views._sky_environment]:
		remaster_lighting.apply_environment(environment)
	add_child(remaster_link)
	add_child(remaster_guest_audio)
	remaster_guest_audio.attach(remaster_link, native_audio_enabled)
	remaster_link.status_changed.connect(func(message: String):
		session_notice = message
		_update_status())
	remaster_link.remote_frame.connect(_render_remote_frame)
	remaster_link.remote_lost.connect(func():
		if remaster_link.role == "host":
			remaster_bench.release_controller(last_frame, 1)
			session_notice = "Напарник отключился. Ожидание повторного подключения."
		_update_status())
	_link_menu = LinkMenu.new()
	add_child(_link_menu)
	_link_menu.start_host.connect(_host_online)
	_link_menu.join_host.connect(_join_online)
	_link_menu.end_session.connect(_leave_online)
	var layer := CanvasLayer.new()
	layer.layer = 30
	add_child(layer)
	_performance_label = Label.new()
	_performance_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_performance_label)
	_performance_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_performance_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_performance_label.offset_left = -285.0
	_performance_label.offset_right = -12.0
	_performance_label.offset_top = -79.0
	_performance_label.offset_bottom = -50.0
	_performance_label.add_theme_font_size_override("font_size", 17)
	_performance_label.add_theme_color_override("font_outline_color", Color(0.025, 0.04, 0.055))
	_performance_label.add_theme_constant_override("outline_size", 6)
	_performance_label.hide()
	_preferences_panel = PreferencesPanel.new()
	layer.add_child(_preferences_panel)
	_preferences_panel.configure(remaster_preferences, remaster_input)
	_preferences_panel.opened.connect(func():
		_settings_open = true
		_settings_paused_world = loaded and not simulation_paused and not _playing_from_host
		if _settings_paused_world:
			_set_local_pause(true)
		remaster_input.clear()
		_camera_mouse_capture = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE)
	_preferences_panel.closed.connect(func():
		_settings_open = false
		if _settings_paused_world:
			_set_local_pause(false)
		_settings_paused_world = false
		remaster_input.clear())
	remaster_preferences.changed.connect(_settings_changed)
	_settings_changed()

func _open_preferences() -> void:
	if is_instance_valid(_preferences_panel):
		_preferences_panel.open_for(str(scene_info.get("language", "RU")))

func _settings_changed() -> void:
	_performance_label.visible = bool(remaster_preferences.get_value("show_performance"))
	_performance_elapsed = 0.0
	_performance_frames = 0
	remaster_atmosphere.configure(
		bool(remaster_preferences.get_value("remaster_enabled")),
		bool(remaster_preferences.get_value("weather_enabled")),
		bool(remaster_preferences.get_value("lighting_enabled")),
		bool(remaster_preferences.get_value("water_enabled")))
	if not last_frame.is_empty():
		remaster_atmosphere.present(last_frame)
		remaster_atmosphere.present_water_contacts(last_frame, _actor_nodes, native_audio_enabled)
	remaster_lighting.set_enabled(bool(remaster_preferences.get_value("remaster_enabled")) and bool(remaster_preferences.get_value("lighting_enabled")))
	for material: StandardMaterial3D in _materials.values():
		_apply_material_detail(material)
		remaster_lighting.apply_material(material, bool(material.get_meta("can_light", false)))
	_native_effects.refresh_materials()
	for node: MeshInstance3D in _world.get_children():
		_update_mesh_lighting(node)
	for actor: Node3D in _actors.get_children():
		for node: MeshInstance3D in actor.get_children():
			_update_mesh_lighting(node)
	_configure_scenery()
	_apply_authored_finishes(last_frame)
	temple_lift_view.present(self,last_frame)
	_apply_coop_view()
	remaster_scenery.present_terrain_aprons(_drawn_world_zones, _drawn_room_masks)
	remaster_scenery.present_horizon(_camera, remaster_views)
	if bridge != null:
		_sync_key_prompt_names()

func _configure_scenery() -> void:
	var enabled := bool(remaster_preferences.get_value("remaster_enabled"))
	if bridge != null and bridge.has_method("set_high_detail_actors"):
		bridge.call("set_high_detail_actors", enabled)
	remaster_window_eyes.set_enabled(enabled)
	_stage_wings.visible = enabled
	for section: MeshInstance3D in _stage_wings.get_children():
		_update_mesh_lighting(section)
	if _stage_wings.get_child_count() > 0:
		for section: MeshInstance3D in _world.get_children():
			section.mesh = section.get_meta("wide_stage" if enabled else "native_stage")
	for facade in _facade_instances:
		facade.mesh = facade.get_meta("recessed_facade" if enabled else "flat_facade")
	for actor: Node3D in _actors.get_children():
		for part: MeshInstance3D in actor.get_children():
			if part.has_meta("recessed_facade"):
				part.mesh=part.get_meta("recessed_facade" if enabled else "flat_facade")
	var high_res := enabled and bool(remaster_preferences.get_value("high_resolution_textures"))
	_turf_projection.apply(high_res)
	_native_hud_sprites.set_high_resolution(high_res)
	_native_overlay.set_high_resolution(high_res)
	remaster_prop_models.set_scene(str(scene_info.get("level", "")), str(scene_info.get("language", "")), enabled)
	remaster_actor_models.set_scene(str(scene_info.get("level", "")), str(scene_info.get("language", "")), enabled)
	_sync_actor_mod_poses()
	remaster_scenery.configure(scene_info, enabled, remaster_lighting.is_active(), _scenery_guards)
	remaster_views.set_camera_props(remaster_scenery.camera_occluders())
	var sun_direction: Vector3 = remaster_lighting.sunset_direction() if enabled else Vector3.ZERO
	_backdrop.set_scenic_sky(_sky, sun_direction, remaster_scenery.sky_palette(), enabled)
	_backdrop.configure_sky_visibility(str(scene_info.get("level", "")), enabled)
	remaster_views.refresh_backdrop_visibility()
	var bench: MeshInstance3D
	if enabled and scene_info.get("level", "") == "GRANNY":
		bench = remaster_scenery.station_for_trade("cottage_seating")
	remaster_bench.configure(bench)
	var level := str(scene_info.get("level", ""))
	if enabled and remaster_scenery.CinematicColumns.BINDINGS.has(level):
		var binding: Array = remaster_scenery.CinematicColumns.BINDINGS[level]
		var slot := int(binding[1])
		if _texture_enhancement.key_for(slot) == remaster_scenery.CinematicColumns.TEXTURE_KEY:
			remaster_scenery.install_cinematic_columns(scene_info.static_meshes, int(binding[0]), _material({"texture":slot}, false))
			remaster_scenery.present_world_zones(_drawn_world_zones, _split_room_masks)
			remaster_atmosphere.present_world_zones(_drawn_world_zones, _split_room_masks)
	remaster_destruction.set_props(remaster_scenery.breakable_props(), enabled)
	var authored_far := float(scene_info.get("world_far_clip", LEGACY_FAR_CLIP))
	var scene_far := authored_far if authored_far > _camera.near else LEGACY_FAR_CLIP
	_camera.far = maxf(scene_far, maxf(remaster_atmosphere.required_far(), remaster_scenery.required_far()))
	present_cinematic_set(_camera.global_position)

func _set_water_camera_context() -> void:
	var cameras: Array = [_camera]
	if remaster_views.mode != "single":
		cameras = [remaster_views.camera_for(0), remaster_views.camera_for(1)]
	remaster_atmosphere.set_water_views(self, cameras)

func _apply_coop_view() -> void:
	if not is_instance_valid(remaster_views) or not remaster_views.is_inside_tree():
		return
	var mode := str(remaster_preferences.get_value("coop_mode"))
	remaster_views.set_mode(mode if cooperative and remaster_link.role == "" else "single")
	remaster_views.set_vsync_enabled(bool(remaster_preferences.get_value("vsync")))
	_set_water_camera_context()

func _uses_cinematic_framing(frame: Dictionary) -> bool:
	var level := str(scene_info.get("level", "")).to_upper()
	return level.begins_with("CC") or level.ends_with("R01") or level.contains("CASG") or absf(float(frame.get("bars", 0))) > 0.5

func _uses_gameplay_room_view(frame: Dictionary) -> bool:
	var progress: PackedByteArray = frame.get("game_data", PackedByteArray())
	return not _uses_cinematic_framing(frame) and progress.size() > 0x9f and progress[0x9f] == 0 and not bool(frame.get("session", {}).get("transition_pending", false))

func _needs_authored_camera(frame: Dictionary) -> bool:
	var script: PackedByteArray = frame.get("script_state", PackedByteArray())
	return _uses_cinematic_framing(frame) or (script.size() > 9 and script[9] != 0)

func _update_view_input(delta: float) -> void:
	if not _gameplay_input_allowed() or _needs_authored_camera(last_frame):
		return
	for player in range(2 if remaster_views.is_personal_view() else 1):
		var change: Vector2 = remaster_input.look(player, cooperative and not _playing_from_host, delta)
		_camera_offsets[player].x = wrapf(_camera_offsets[player].x - change.x, -PI, PI)
		_camera_offsets[player].y = clampf(_camera_offsets[player].y - change.y, -0.65, 0.65)
		remaster_views.set_look(player, _camera_offsets[player].x, _camera_offsets[player].y)

func _basis_yaw(basis: Basis) -> float:
	return atan2(basis.z.x, basis.z.z)

func _native_view_yaw(frame: Dictionary) -> float:
	var spec: Dictionary = frame.get("camera", {})
	var back: Vector3 = spec.get("eye", Vector3.ZERO) - spec.get("look", Vector3.FORWARD)
	return atan2(back.x, back.z)

func _host_online(address: String, port: int, key: String) -> void:
	_playing_from_host = false
	var result: Error = remaster_link.host(address, port, key)
	if result == OK:
		set_coop(true)
	else:
		session_notice = "Не удалось открыть сеанс · %s" % error_string(result)
	_update_status()

func _join_online(address: String, port: int, key: String) -> void:
	if _checkpoint_busy():
		return
	var result: Error = remaster_link.join(address, port, key)
	if result == OK:
		_playing_from_host = true
		_remote_world_generation = -1
		_native_audio.stop_all()
		_speech_player.stop()
		_set_local_pause(false)
		_apply_coop_view()
	else:
		session_notice = "Не удалось подключиться · %s" % error_string(result)
	_update_status()

func _leave_online() -> void:
	remaster_link.close()
	if _playing_from_host:
		_playing_from_host = false
		start_level(CAMPAIGN_START_LEVEL, str(scene_info.get("language", "RU")))
	_apply_coop_view()

func _render_remote_frame(level: String, language: String, frame: Dictionary) -> void:
	if not _playing_from_host:
		return
	if _remote_world_generation != remaster_link.generation or str(scene_info.get("level", "")).to_upper() != level or str(scene_info.get("language", "")) != language:
		if not start_level(level, language):
			return
		_remote_world_generation = remaster_link.generation
	if frame.has("resource_sha256") and str(scene_info.get("source_sha256", "")) != str(frame.resource_sha256):
		session_notice = "У хоста другая редакция ресурсов этой локации."
		remaster_link.close()
		_update_status()
		return
	if level == "GRANNY":
		remaster_scenery.match_guest_bench(frame.get("bench_site", {}))
		remaster_views.set_camera_props(remaster_scenery.camera_occluders())
	remaster_destruction.apply_remote(frame.get("destruction", {}), int(frame.get("tick", 0)), frame.get("actors", []))
	last_frame = frame
	_present(frame)
	_update_status()

func request_speech_skip() -> Dictionary:
	if bridge == null or not loaded:
		return {"ok":false, "error":"No loaded world"}
	return bridge.call("skip_speech")

func set_coop(enabled: bool) -> void:
	if cooperative != enabled:
		remaster_bench.occupants.clear()
	cooperative = enabled
	_apply_coop_view()
	if bridge != null and loaded:
		bridge.call("set_coop", enabled)
		last_frame = bridge.call("get_frame")
		_present(last_frame)

func _bind_action(action: String, keys: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	_actions.append(action)
	for code: int in keys:
		var event := InputEventKey.new()
		event.physical_keycode = code
		if not InputMap.action_has_event(action, event):
			InputMap.action_add_event(action, event)

func _sync_key_prompt_names() -> void:
	if not bridge.has_method("set_key_prompt_names"):
		return
	# Native HUD order is Square, Circle, Triangle, Cross, L1, L2, R1, R2,
	# Select, Start, Left, Right, Up, Down, F4. Unwired controls keep their defaults.
	# Native prompts use fixed note slots, so a full SPACE label can overlap its neighbor.
	var actions := ["square", "circle", "triangle", "cross", "call", "l2",
		"switch", "r2", "", "pause", "left", "right", "up", "down", ""]
	var player_names: Array[PackedStringArray] = []
	for prefix: String in ["tb_p1_", "tb_p2_"]:
		var names := PackedStringArray()
		for action: String in actions:
			var label := ""
			if not action.is_empty():
				for event in remaster_input.get_bindings(0 if prefix == "tb_p1_" else 1, "keyboard_mouse", action):
					if event is InputEventKey and event.physical_keycode != 0:
						label = "spc" if event.physical_keycode == KEY_SPACE else OS.get_keycode_string(event.physical_keycode).to_lower()
						break
			names.append(label)
		player_names.append(names)
	bridge.call("set_key_prompt_names", player_names[0], player_names[1])


func _setup_input() -> void:
	var p1 := {"up":[KEY_W], "down":[KEY_S], "left":[KEY_A], "right":[KEY_D],
		"cross":[KEY_SPACE, KEY_ENTER], "square":[KEY_F], "circle":[KEY_E], "triangle":[KEY_R],
		"switch":[KEY_TAB], "call":[KEY_Q], "l2":[KEY_Z], "r2":[KEY_C], "pause":[KEY_P]}
	var p2 := {"up":[KEY_UP], "down":[KEY_DOWN], "left":[KEY_LEFT], "right":[KEY_RIGHT],
		"cross":[KEY_KP_0], "square":[KEY_KP_1], "circle":[KEY_KP_2], "triangle":[KEY_KP_3], "l2":[KEY_KP_4], "r2":[KEY_KP_6]}
	var solo := {"up":[KEY_UP], "down":[KEY_DOWN], "left":[KEY_LEFT], "right":[KEY_RIGHT]}
	for key: String in p1:
		_bind_action("tb_p1_" + key, p1[key])
	for key: String in p2:
		_bind_action("tb_p2_" + key, p2[key])
	for key: String in solo:
		_bind_action("tb_solo_" + key, solo[key])
	_bind_action("tb_skip_speech", [KEY_ESCAPE])
	_bind_action("tb_native_menu_back", [KEY_F4])
	_bind_action("tb_save_checkpoint", [KEY_F5])
	_bind_action("tb_load_checkpoint", [KEY_F9])

func is_native_menu_active() -> bool:
	var source_state: PackedByteArray = last_frame.get("script_state", PackedByteArray())
	# Native S[9]: 1 is paused/menu; 2 requests the native resume handshake.
	return source_state.size() > 9 and source_state[9] != 0

func _gameplay_input_allowed() -> bool:
	return has_input_focus and loaded and not simulation_paused and not _settings_open and not (is_instance_valid(_link_menu) and _link_menu.visible) and not (get_viewport().gui_get_focus_owner() is LineEdit) and not _levels.get_popup().visible and not _languages.get_popup().visible

func get_input_mask(player: int) -> int:
	if not _gameplay_input_allowed():
		return 0
	if player == 1 and not cooperative:
		return 0
	var mask: int = remaster_input.mask(player, cooperative, BUTTONS)
	var prefix: String = "tb_p1_" if player == 0 else "tb_p2_"
	for key: String in BUTTONS:
		var action: String = prefix + key
		if InputMap.has_action(action) and Input.is_action_pressed(action):
			mask |= int(BUTTONS[key])
		if player == 0 and not cooperative and key in ["up", "down", "left", "right"]:
			if Input.is_action_pressed("tb_solo_" + key):
				mask |= int(BUTTONS[key])
	if player == 0 and is_native_menu_active():
		if Input.is_action_pressed("tb_native_menu_back") or Input.is_action_pressed("tb_skip_speech"):
			mask |= int(BUTTONS.triangle)
	if not _needs_authored_camera(last_frame):
		if remaster_views.is_personal_view():
			return InputRouter.rebase_directions(mask, remaster_views.camera_yaw(player), _native_view_yaw(last_frame))
		if player == 0 and _camera_offsets[0].length_squared() > 0.00001:
			return InputRouter.rebase_directions(mask, _basis_yaw(_camera.global_basis), _native_view_yaw(last_frame))
	return mask

func clear_input_focus() -> void:
	has_input_focus = false
	remaster_input.clear()
	_camera_mouse_capture = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for action: String in _actions:
		Input.action_release(action)

func restore_input_focus() -> void:
	has_input_focus = true

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		clear_input_focus()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		restore_input_focus()

func _on_new_campaign_pressed() -> void:
	if _checkpoint_busy():
		return
	game_root = _root_edit.text.strip_edges()
	_refresh_levels()
	start_new_campaign(_languages.get_item_text(_languages.selected))

func _on_load_pressed() -> void:
	if _checkpoint_busy():
		return
	game_root = _root_edit.text.strip_edges()
	var level: String = _levels.get_item_text(_levels.selected)
	var language: String = _languages.get_item_text(_languages.selected)
	_refresh_levels()
	start_level(level, language, true)

func _on_restart_pressed() -> void:
	if loaded:
		start_level(str(scene_info.get("level", "GRANNY")), str(scene_info.get("language", "RU")), true)

func _on_reload_pressed() -> void:
	restart_level_with_progress()

func restart_level_with_progress() -> Dictionary:
	if _checkpoint_busy():
		return {"ok": false, "error": "Идёт проверка сохранения."}
	if bridge == null or not loaded:
		return {"ok":false, "error":"Нет загруженного уровня."}
	var result: Dictionary = bridge.call("request_reload")
	session_notice = "Повтор уровня с сохранением прогресса." if result.get("ok", false) else str(result.get("error", "Ошибка повтора уровня."))
	_set_local_pause(false)
	get_viewport().gui_release_focus()
	return result

func _on_save_pressed() -> void:
	_start_player_checkpoint()

func _start_player_checkpoint() -> void:
	if _checkpoint_busy():
		return
	if _playing_from_host or not loaded or bridge == null:
		save_checkpoint("")
		return
	_start_checkpoint_write(bridge.call("get_frame"), false)

func _native_save_request(frame: Dictionary) -> int:
	var session: Dictionary = frame.get("session", {})
	return 0 if session.get("transition_pending", false) else int(session.get("save_requested", 0))

func _acknowledge_native_save(saved: bool) -> void:
	bridge.call("ack_save_request", saved)
	last_frame = bridge.call("get_frame")

func _start_checkpoint_write(frame: Dictionary, authored: bool) -> void:
	var eligibility: Dictionary = checkpoint_store.save_eligibility(frame, authored)
	if not eligibility.ok:
		if authored:
			_acknowledge_native_save(false)
		_present_checkpoint_result(eligibility)
		return
	var writer := CheckpointStoreScript.new()
	writer.save_directory = checkpoint_store.save_directory
	var root_path := game_root
	var level_info := scene_info.duplicate()
	var slot := _active_slot
	var worker := Thread.new()
	# Verification and atomic writing use the detached, eligible native frame.
	var error := worker.start(func() -> Dictionary:
		return writer.save_progress(root_path, level_info, frame, slot, authored, true))
	if error != OK:
		if authored:
			_acknowledge_native_save(false)
		_present_checkpoint_result({"ok": false, "error": "Не удалось запустить запись сохранения."})
		return
	_checkpoint_writer = worker
	_checkpoint_writer_authored = authored
	session_notice = "Проверка ресурсов и сохранение прогресса…"
	_update_status()

func _finish_player_checkpoint() -> void:
	if _checkpoint_writer == null or _checkpoint_writer.is_alive():
		return
	var result: Dictionary = _checkpoint_writer.wait_to_finish()
	_checkpoint_writer = null
	var authored := _checkpoint_writer_authored
	_checkpoint_writer_authored = false
	if authored:
		_acknowledge_native_save(bool(result.get("ok", false)))
	_present_checkpoint_result(result)
	if not authored and _native_save_request(last_frame) == CheckpointStoreScript.AUTHORED_SAVE_REQUEST:
		_start_checkpoint_write(last_frame, true)

func _checkpoint_busy() -> bool:
	return _checkpoint_reader != null or _checkpoint_writer != null

func _exit_tree() -> void:
	if _checkpoint_reader != null:
		_checkpoint_reader.wait_to_finish()
		_checkpoint_reader = null
	if _checkpoint_writer != null:
		_checkpoint_writer.wait_to_finish()
		_checkpoint_writer = null

func _on_restore_pressed() -> void:
	if _checkpoint_busy() or _playing_from_host:
		return
	var reader := CheckpointStoreScript.new()
	reader.save_directory = checkpoint_store.save_directory
	var slot: String = reader.newest_numbered_slot()
	var snapshot := reader.snapshot_progress(slot)
	if not snapshot.ok:
		_restore_verified_checkpoint(slot, snapshot)
		return
	var worker := Thread.new()
	var root_path := game_root
	if worker.start(func() -> Dictionary: return reader.verify_snapshot(root_path, snapshot, {})) != OK:
		_restore_verified_checkpoint(slot, {"ok": false, "error": "Не удалось запустить проверку сохранения."})
		return
	_checkpoint_read_slot = slot
	_checkpoint_reader = worker
	_speech_player.stream_paused = true
	_native_audio.set_host_hold(true)
	session_notice = "Загрузка %s · проверка ресурсов…" % slot
	_status.text = session_notice
	_status.show()
	_update_status()

func _finish_player_restore() -> void:
	if _checkpoint_reader == null or _checkpoint_reader.is_alive():
		return
	var result: Dictionary = _checkpoint_reader.wait_to_finish()
	_checkpoint_reader = null
	_speech_player.stream_paused = simulation_paused
	_native_audio.set_host_hold(simulation_paused)
	_restore_verified_checkpoint(_checkpoint_read_slot, result)
	_checkpoint_read_slot = ""

func save_checkpoint(slot: String = "slot1") -> Dictionary:
	if _checkpoint_busy():
		return {"ok": false, "error": "Идёт проверка сохранения."}
	if _playing_from_host:
		return {"ok": false, "error": "Прогресс сохраняется у хоста."}
	if not loaded or bridge == null:
		return {"ok":false, "error":"Нет активной игры для сохранения."}
	# A blank slot is the frontend shortcut for saving the current session.
	var active_write := slot.is_empty()
	var target := _active_slot if active_write else slot
	var result: Dictionary = checkpoint_store.save_progress(game_root, scene_info, bridge.call("get_frame"), target, false, active_write)
	_present_checkpoint_result(result)
	return result

func _present_checkpoint_result(result: Dictionary) -> void:
	session_notice = "Прогресс сохранён. Продолжение начнётся у входа на уровень." if result.get("ok", false) else "Сохранение: " + str(result.get("error", "Ошибка записи."))
	if result.get("ok", false):
		_resume_warning = ""
		var slot := str(result.get("slot", ""))
		if checkpoint_store.numbered_slot_index(slot) > 0:
			_active_slot = slot
	get_viewport().gui_release_focus()
	_update_status()

func validate_native_entry(payload: PackedByteArray, frame: Dictionary) -> Dictionary:
	# Read-only assertions: the prepared entry data goes unchanged to the native constructor.
	var entry: Variant = frame.get("native_entry")
	if payload.size() != 0x300 or not entry is Dictionary:
		return {"ok":false, "error":"Не подтверждён штатный этап загрузки сохранения."}
	if entry.get("policy") != "original-4395d0-level-entry-v1" or entry.get("stage") != "constructor_complete_before_first_vm_tick" or entry.get("source_kind") != "sealed_persistent_game_data" or entry.get("external_payload_modified") != false:
		return {"ok":false, "error":"Неизвестный этап инициализации сохранения."}
	var expected := payload.duplicate()
	expected[0x9f] = 0 # Expected copy only; the native load performs original 0x43960f.
	var changes := PackedInt32Array()
	if payload[0x9f] != 0:
		changes.append(0x9f)
	# Original 0x436938 may select the surviving player during the native entry.
	if payload[0xa2] & 1:
		expected[0xa4] |= 4
	elif payload[0xa2] & 2:
		expected[0xa4] &= ~4
	if expected[0xa4] != payload[0xa4]:
		changes.append(0xa4)
	if entry.get("payload_game_data") != payload or entry.get("constructor_game_data") != expected or frame.get("game_data") != expected or entry.get("changed_gd_offsets") != changes or entry.get("camera_script_flags") != 0x40 or frame.get("camera", {}).get("native_flags") != 0x40:
		return {"ok":false, "error":"Состояние загрузки отличается от подтверждённой инициализации."}
	if entry.get("payload_sha256") != checkpoint_store._digest(payload) or entry.get("constructor_sha256") != checkpoint_store._digest(expected):
		return {"ok":false, "error":"Не совпадает контрольная сумма этапа загрузки."}
	return {"ok":true, "policy":entry.policy}

func load_checkpoint(slot: String = "slot1") -> Dictionary:
	if _checkpoint_busy():
		return {"ok": false, "error": "Идёт проверка сохранения."}
	if _playing_from_host:
		return {"ok": false, "error": "Прогресс загружает хост."}
	return _restore_verified_checkpoint(slot, checkpoint_store.load_progress(game_root, slot))

func _restore_verified_checkpoint(slot: String, saved: Dictionary) -> Dictionary:
	if not saved.get("ok", false):
		session_notice = "Продолжение: " + str(saved.get("error", "Ошибка чтения."))
		if is_instance_valid(_status):
			_status.text = session_notice
		return saved
	if not _ensure_bridge() or not bridge.has_method("load_saved_level"):
		return {"ok":false, "error":"Нет текущего игрового модуля."}
	var entry_data: PackedByteArray = checkpoint_store.level_entry_game_data(saved.level, saved.game_data)
	var result: Dictionary = bridge.call("load_saved_level", game_root, saved.level, saved.profile, entry_data, saved.expected_source_sha256)
	_native_audio.consume_packets(result.get("audio_output", []))
	if not result.get("ok", false):
		_clear_world()
		_show_error(str(result.get("error", "Не удалось продолжить игру.")))
		return result
	var entry_check := validate_native_entry(entry_data, bridge.call("get_frame"))
	if not entry_check.get("ok", false):
		_clear_world()
		_show_error(str(entry_check.error))
		return entry_check
	_clear_world()
	bridge.call("set_session_enabled", true)
	manual_steps = 0
	physics_callbacks = 0
	last_error = ""
	_set_local_pause(false)
	if not _install_loaded_world():
		return {"ok":false, "error":last_error}
	if checkpoint_store.numbered_slot_index(slot) > 0:
		_active_slot = slot
	_resume_warning = str(saved.get("resume_safety", {}).get("warning", ""))
	session_notice = "Продолжен сохранённый прогресс. Вы у входа на уровень."
	if not _resume_warning.is_empty():
		session_notice = _resume_warning
	_update_status()
	return {"ok":true, "path":saved.path, "payload":saved.payload, "session":get_session_metrics()}

func get_session_metrics() -> Dictionary:
	if bridge == null or not bridge.has_method("get_session_status"):
		return {"ok":false, "error":"Нет активной сессии."}
	return bridge.call("get_session_status")

func _set_local_pause(paused: bool) -> void:
	_pause_button.set_pressed_no_signal(paused)
	_on_pause_toggled(paused)

func _on_pause_toggled(paused: bool) -> void:
	simulation_paused = paused
	remaster_window_eyes.flights.set_hold(paused)
	_speech_player.stream_paused = paused
	_native_audio.set_host_hold(paused)
	get_viewport().gui_release_focus()
	_update_status()

func _update_status() -> void:
	if not loaded:
		return
	var notice: String = "%s · %s | WASD/стрелки: движение · Space: прыжок · F/E/R: действия · Tab: смена · Z/C: камера, вместе: вид от лица · Esc: речь" % [scene_info.get("level", ""), scene_info.get("language", "")]
	if simulation_paused:
		notice = "Пауза · " + notice
	if int(last_frame.get("next_level", -1)) >= 0:
		notice = "Переход на следующий уровень…"
	var session: Dictionary = last_frame.get("session", {})
	if _checkpoint_reader != null:
		notice = "Загрузка %s · проверка ресурсов…" % _checkpoint_read_slot
	elif not str(session.get("transition_error", "")).is_empty():
		notice = "Переход остановлен: " + str(session.transition_error)
	elif session.get("quit_requested", false):
		notice = "Игра вернулась в меню. Продолжите сохранение или начните заново."
	elif session.get("transition_pending", false):
		notice = "Загрузка: " + str(session.get("target_level", ""))
	elif not session_notice.is_empty():
		notice = session_notice
	if is_instance_valid(_save_button) and is_instance_valid(_checkpoint_hint):
		var eligibility: Dictionary = checkpoint_store.save_eligibility(last_frame)
		_save_button.disabled = _checkpoint_busy() or not eligibility.get("ok", false)
		_save_button.tooltip_text = "Сохранить прогресс и продолжить со входа на уровень." if eligibility.get("ok", false) else str(eligibility.get("error", ""))
		_checkpoint_hint.text = "Можно сохранить: F5. Возврат к входу на уровень." if eligibility.get("ok", false) else "Игровая пауза: P → F5. Возврат к входу на уровень."
		if not _resume_warning.is_empty():
			_checkpoint_hint.text = "Старое сохранение: продолжение не проверено. Запись: P → F5."
		if simulation_paused and _resume_warning.is_empty():
			_checkpoint_hint.text = "Кнопка сохранения доступна; для F5 снимите паузу окна." if eligibility.get("ok", false) else "Снимите паузу окна; затем P → F5."
		if eligibility.get("code", "") == "camera_guard_unavailable":
			_checkpoint_hint.text = str(eligibility.error)
		_checkpoint_hint.tooltip_text = _resume_warning
	_status.text = notice
	var hud: Dictionary = last_frame.get("hud", {})
	if not hud.is_empty():
		var health: Variant = hud.get("health", PackedInt32Array([0, 0]))
		_hud.text = "Багз: %d/6   Таз: %d/6   Жизни: %d   Морковки: %d   Всего предметов: %d   Предметы уровня: %d   Прогресс: %d%%" % [int(health[0]), int(health[1]), int(hud.get("lives", 0)), int(hud.get("carrots", 0)), int(hud.get("coins", 0)), int(hud.get("level_collectibles", 0)), int(hud.get("completion_percent", 0))]
	_layout_host_footer()

func _show_error(message: String) -> void:
	loaded = false
	last_error = message
	if is_instance_valid(_status):
		_status.text = "Ошибка: " + message
	push_warning(message)

func presentation_metrics() -> Dictionary:
	var player_meshes: Dictionary = {"0":0, "1":0}
	var actor_meshes: int = 0
	for actor: Dictionary in last_frame.get("actors", []):
		var count: int = 0
		var node: Node3D = _actor_nodes.get(int(actor.get("uid", -1)))
		if node != null and node.visible:
			count = node.get_child_count()
		actor_meshes += count
		if int(actor.get("source_id", -1)) == 2:
			player_meshes["0"] = count
		elif int(actor.get("source_id", -1)) == 3:
			player_meshes["1"] = count
	return {"loaded":loaded, "world_meshes":_world.get_child_count(), "sky_meshes":_sky.get_child_count(),
		"textures":_textures.size(), "actor_meshes":actor_meshes, "player_meshes":player_meshes,
		"native_tick":int(last_frame.get("tick",0)), "manual_steps":manual_steps, "physics_callbacks":physics_callbacks,
		"camera_eye":_camera.position, "camera_look":last_frame.get("camera",{}).get("look",Vector3.ZERO),
		"last_error":last_error, "speech_audio_playing":_speech_player.playing,
		"source_sha256":scene_info.get("source_sha256",""), "backend":"external_local_research"}

func capture_viewport(path: String) -> int:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	if image == null or image.is_empty():
		return ERR_UNAVAILABLE
	return image.save_png(path)

func _process(_delta: float) -> void:
	_finish_player_checkpoint()
	_update_performance(_delta)
	if _checkpoint_reader != null:
		_finish_player_restore()
		return
	if loaded and remaster_link.needs_initial_frame():
		remaster_link.publish(str(scene_info.get("level", "")).to_upper(), str(scene_info.get("language", "RU")), last_frame, str(scene_info.get("source_sha256", "")))
	if automatic_simulation and loaded and not simulation_paused and _frame_shown_at > 0:
		var alpha := clampf(float(Time.get_ticks_usec() - _frame_shown_at) * 0.00003, 0.0, 1.0)
		if not remaster_moon_lights.lamps.is_empty():
			remaster_moon_lights.set_presentation_time((float(last_frame.get("tick", 0)) + alpha) / 30.0)
		if not remaster_window_eyes.pairs.is_empty():
			remaster_window_eyes.set_presentation_time((float(last_frame.get("tick", 0)) + alpha) / 30.0)
		for uid: int in _pose_offsets:
			var node: Node3D = _actor_nodes.get(uid)
			if is_instance_valid(node):
				var offset: Vector3 = _pose_offsets[uid]
				node.position = offset * (1.0 - alpha)
				remaster_actor_models.apply_offset(uid, node.position)
				remaster_prop_models.apply_offset(uid, node.position)
		if _interpolate_camera:
			_camera.global_transform = _camera_from.interpolate_with(_camera_to, alpha)
			_sky.position = _camera.position
			_backdrop.follow()
	if _playing_from_host:
		return
	if bridge == null or not is_instance_valid(_native_audio):
		return
	if loaded:
		_sync_speech(last_frame.get("speech", {}))
		_native_audio.render_latest(bridge, int(last_frame.get("music_track", 0)))
	else:
		_native_audio.stop_all()

func _update_performance(delta: float) -> void:
	if not is_instance_valid(_performance_label) or not _performance_label.visible:
		return
	_performance_elapsed += delta
	_performance_frames += 1
	if _performance_elapsed < 0.25:
		return
	var latency: int = remaster_link.latency_ms()
	var english := str(scene_info.get("language", "RU")) == "EN"
	var ping := str(latency) + (" ms" if english else " мс") if latency >= 0 else "—"
	var measured := roundi(_performance_frames / _performance_elapsed)
	_performance_elapsed = 0.0
	_performance_frames = 0
	_performance_label.text = "%d FPS   ·   %s %s" % [measured, "Ping" if english else "Пинг", ping]

func native_audio_metrics() -> Dictionary:
	if not is_instance_valid(_native_audio):
		return {}
	return {"consumer":_native_audio.metrics(),"transport":bridge.call("get_audio_output_status") if bridge != null else {}}
