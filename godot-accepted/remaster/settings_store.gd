extends RefCounted
## Persistent presentation and input preferences, separate from campaign slots.

signal changed

const FILE_VERSION := 1
const DEFAULTS := {
	"resolution": Vector2i(1920, 1080),
	"display_mode": 0,
	"frame_ratio": "wide",
	"ui_scale": 1.0,
	"vsync": true,
	"fps_limit": 60,
	"show_performance": false,
	"master_volume": 1.0,
	"remaster_enabled": true,
	"high_resolution_textures": true,
	"weather_enabled": true,
	"lighting_enabled": true,
	"water_enabled": true,
	"mouse_sensitivity": 1.0,
	"mouse_invert_x": false,
	"mouse_invert_y": false,
	"pad_sensitivity": 1.0,
	"pad_deadzone": 0.22,
	"pad_invert_x": false,
	"pad_invert_y": false,
	"coop_mode": "single",
}
const RESOLUTIONS := [
	Vector2i(960, 720), Vector2i(1280, 720), Vector2i(1600, 900),
	Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3840, 2160),
]
const FPS_LIMITS := [30, 60, 90, 120, 144, 165, 0]
const COOP_MODES := ["single", "split_side_by_side", "split_stacked", "two_windows"]
const DEVICES := ["keyboard_mouse", "gamepad"]
const ACTIONS := [
	"up", "down", "left", "right", "cross", "square", "circle", "triangle",
	"switch", "call", "l2", "r2", "pause", "first_person",
]

var preferences_path := "user://remaster-settings.cfg"
var _values := DEFAULTS.duplicate()
var _overrides := {}


func get_value(key: String) -> Variant:
	return _values.get(key)


func get_preferences() -> Dictionary:
	return _values.duplicate()


func set_preferences(values: Dictionary) -> void:
	for key: String in DEFAULTS:
		if values.has(key):
			_values[key] = _valid_value(key, values[key])
	changed.emit()


func load_preferences() -> Error:
	_values = DEFAULTS.duplicate()
	_overrides.clear()
	if not FileAccess.file_exists(preferences_path):
		return OK
	var config := ConfigFile.new()
	var error := config.load(preferences_path)
	if error != OK:
		return error
	if config.get_value("format", "version", 0) != FILE_VERSION:
		return ERR_FILE_UNRECOGNIZED
	for key: String in DEFAULTS:
		var value: Variant = config.get_value("preferences", key, DEFAULTS[key])
		_values[key] = _valid_value(key, value)
	if config.has_section("bindings"):
		for key: String in config.get_section_keys("bindings"):
			var entry: Variant = config.get_value("bindings", key)
			if entry is Dictionary and _valid_binding_key(key):
				if entry.is_empty() or decode_binding(entry) != null:
					_overrides[key] = entry
	return OK


func save_preferences() -> Error:
	var config := ConfigFile.new()
	config.set_value("format", "version", FILE_VERSION)
	for key: String in DEFAULTS:
		config.set_value("preferences", key, _values[key])
	for key: String in _overrides:
		config.set_value("bindings", key, _overrides[key])
	var temporary := preferences_path + ".tmp"
	var error := config.save(temporary)
	if error != OK:
		return error
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(temporary),
		ProjectSettings.globalize_path(preferences_path))


func remember_binding(player: int, device: String, action: String, slot: int, event: InputEvent) -> void:
	var key := _binding_key(player, device, action, slot)
	if not _valid_binding_key(key):
		return
	var binding := encode_binding(event)
	if event == null or not binding.is_empty():
		_overrides[key] = binding


func forget_binding(player: int, device: String, action: String, slot: int) -> void:
	_overrides.erase(_binding_key(player, device, action, slot))


func apply_binding_overrides(router: Object) -> void:
	if router == null or not router.has_method("set_binding"):
		return
	for key: String in _overrides:
		var parts := key.split("/")
		router.set_binding(int(parts[0]), parts[1], parts[2], int(parts[3]), decode_binding(_overrides[key]))


func apply_visual_settings(window: Window) -> void:
	Engine.max_fps = int(_values.fps_limit)
	var master := AudioServer.get_bus_index("Master")
	if master >= 0:
		AudioServer.set_bus_mute(master, float(_values.master_volume) <= 0.0)
		AudioServer.set_bus_volume_db(master, linear_to_db(maxf(0.0001, float(_values.master_volume))))
	if window == null or DisplayServer.get_name() == "headless":
		return
	# Canvas items stay sharp at the real display size in fullscreen and windowed modes.
	var original := String(_values.frame_ratio) == "classic"
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	window.content_scale_size = Vector2i(960, 720) if original else Vector2i(1280, 720)
	window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP if original else Window.CONTENT_SCALE_ASPECT_EXPAND
	window.content_scale_factor = float(_values.ui_scale)
	var mode := Window.MODE_FULLSCREEN if int(_values.display_mode) == 1 else Window.MODE_WINDOWED
	var size: Vector2i = _values.resolution
	if window.mode != mode:
		window.mode = mode
	if mode == Window.MODE_WINDOWED:
		var usable := DisplayServer.screen_get_usable_rect(window.current_screen)
		var fitted := fit_window_size(size, usable.size)
		if fitted != window.size:
			window.size = fitted
			if usable.size.x > 0 and usable.size.y > 0:
				window.position = usable.position + (usable.size - fitted) / 2
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if _values.vsync else DisplayServer.VSYNC_DISABLED,
		window.get_window_id())


static func fit_window_size(wanted: Vector2i, usable: Vector2i) -> Vector2i:
	if usable.x <= 0 or usable.y <= 0:
		return wanted
	var fits := Vector2i(maxi(1, usable.x - 20), maxi(1, usable.y - 56))
	var factor := minf(1.0, minf(float(fits.x) / wanted.x, float(fits.y) / wanted.y))
	return Vector2i(Vector2(wanted) * factor)


static func encode_binding(event: InputEvent) -> Dictionary:
	if event is InputEventKey:
		var code: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
		if code > 0:
			return {"type": "key", "code": code, "shift": event.shift_pressed,
				"ctrl": event.ctrl_pressed, "alt": event.alt_pressed, "meta": event.meta_pressed}
	if event is InputEventMouseButton and event.button_index > 0:
		return {"type": "mouse", "code": event.button_index, "shift": event.shift_pressed,
			"ctrl": event.ctrl_pressed, "alt": event.alt_pressed, "meta": event.meta_pressed}
	if event is InputEventJoypadButton and event.button_index >= 0:
		return {"type": "pad", "code": event.button_index}
	return {}


static func decode_binding(data: Dictionary) -> InputEvent:
	var code: Variant = data.get("code")
	if not code is int or code < 0:
		return null
	if data.get("type") == "pad" and code < JOY_BUTTON_MAX:
		var pad := InputEventJoypadButton.new()
		pad.button_index = code
		return pad
	var event: InputEventWithModifiers
	if data.get("type") == "key" and code > 0 and code < (1 << 23):
		var key := InputEventKey.new()
		key.physical_keycode = code
		event = key
	elif data.get("type") == "mouse" and code in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT,
		MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_XBUTTON1, MOUSE_BUTTON_XBUTTON2]:
		var mouse := InputEventMouseButton.new()
		mouse.button_index = code
		event = mouse
	else:
		return null
	event.shift_pressed = data.get("shift", false) == true
	event.ctrl_pressed = data.get("ctrl", false) == true
	event.alt_pressed = data.get("alt", false) == true
	event.meta_pressed = data.get("meta", false) == true
	return event


static func _binding_key(player: int, device: String, action: String, slot: int) -> String:
	return "%d/%s/%s/%d" % [player, device, action, slot]


static func _valid_binding_key(key: String) -> bool:
	var parts := key.split("/")
	return parts.size() == 4 and parts[0] in ["0", "1"] and parts[1] in DEVICES \
		and parts[2] in ACTIONS and parts[3] in ["0", "1"]


static func _valid_value(key: String, value: Variant) -> Variant:
	match key:
		"resolution":
			if value in RESOLUTIONS:
				return value
		"display_mode":
			if value is int and value in [0, 1]:
				return value
		"frame_ratio":
			if value in ["wide", "classic"]:
				return value
		"fps_limit":
			if value is int and value in FPS_LIMITS:
				return value
		"coop_mode":
			if value in COOP_MODES:
				return value
		"ui_scale", "master_volume", "mouse_sensitivity", "pad_sensitivity", "pad_deadzone":
			if (value is float or value is int) and is_finite(float(value)):
				match key:
					"ui_scale": return clampf(value, 0.75, 1.5)
					"master_volume": return clampf(value, 0.0, 1.0)
					"pad_deadzone": return clampf(value, 0.05, 0.8)
					_: return clampf(value, 0.15, 4.0)
		_:
			if value is bool:
				return value
	return DEFAULTS[key]
