extends SceneTree
## Run with --headless --script res://remaster/checks/settings_smoke.gd.

const Store = preload("res://remaster/settings_store.gd")
const SettingsPanel = preload("res://remaster/settings_panel.gd")
const InputRouter = preload("res://remaster/input_router.gd")


var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var store := Store.new()
	store.preferences_path = "user://settings-smoke-%d.cfg" % OS.get_process_id()
	_check(store.load_preferences() == OK, "missing preferences use defaults")
	_check(store.get_value("resolution") == Vector2i(1920, 1080), "default 1080p")
	_check(store.get_value("show_performance") == false, "performance overlay defaults to off")
	for cap: int in [60, 120, 144, 165]:
		for vsync: bool in [false, true]:
			store.set_preferences({"fps_limit": cap, "vsync": vsync})
			store.apply_visual_settings(root)
			_check(Engine.max_fps == cap and store.get_value("vsync") == vsync,
				"configured cap %d with VSync %s" % [cap, str(vsync)])
	store.set_preferences({"fps_limit": 120, "master_volume": 0.0, "pad_deadzone": 50.0,
		"mouse_sensitivity": 0.0, "water_enabled": false, "coop_mode": "split_stacked",
		"show_performance": true})
	_check(is_equal_approx(float(store.get_value("mouse_sensitivity")), 0.15), "minimum sensitivity")
	_check(is_equal_approx(float(store.get_value("pad_deadzone")), 0.8), "maximum deadzone")
	store.apply_visual_settings(root)
	_check(Engine.max_fps == 120 and AudioServer.is_bus_mute(0), "apply audio and frame rate")
	_check(Store.fit_window_size(Vector2i(1920, 1080), Vector2i(1920, 1040)) == Vector2i(1749, 984), "fit window to monitor")
	var router := InputRouter.new()
	router.preferences = store
	var panel := SettingsPanel.new()
	root.add_child(panel)
	panel.configure(store, router)
	panel.open_for("RU")
	_check(panel.visible and panel._heading.text == "Настройки", "open dialog in Russian")
	panel._set_tab(1)
	panel._begin_capture("square", 1)
	var key := InputEventKey.new()
	key.physical_keycode = KEY_SPACE
	key.pressed = true
	panel._input(key)
	_check(not panel._conflict.is_empty(), "binding collision requires confirmation")
	panel._replace_conflict()
	_check(router.get_bindings(0, "keyboard_mouse", "cross")[0] != null, "staged edits leave router alone")
	panel._apply()
	_check(not panel.visible, "apply closes dialog")
	_check(router.get_bindings(0, "keyboard_mouse", "cross")[0] == null, "cleared original binding")
	_check(router.get_bindings(0, "keyboard_mouse", "square")[0].physical_keycode == KEY_F, "alternates keep their slot")
	_check(router.get_bindings(0, "keyboard_mouse", "square")[1].physical_keycode == KEY_SPACE, "rebinding reaches router")
	var reloaded := Store.new()
	reloaded.preferences_path = store.preferences_path
	_check(reloaded.load_preferences() == OK, "load saved preferences")
	_check(reloaded.get_value("coop_mode") == "split_stacked" and reloaded.get_value("water_enabled") == false,
		"display preferences round trip")
	_check(reloaded.get_value("show_performance") == true, "performance overlay visibility round trip")
	var another := InputRouter.new()
	another.preferences = reloaded
	reloaded.apply_binding_overrides(another)
	_check(another.get_bindings(0, "keyboard_mouse", "cross")[0] == null, "explicit empty binding round trips")
	_check(another.get_bindings(0, "keyboard_mouse", "square")[1].physical_keycode == KEY_SPACE, "key assignment round trips")
	panel.open_for("EN")
	_check(panel._heading.text == "Settings", "open dialog in English")
	panel._set_tab(1)
	panel._reset_bindings()
	panel.dismiss()
	_check(router.get_bindings(0, "keyboard_mouse", "cross")[0] == null, "cancel discards reset")
	panel.open_for("EN")
	panel._set_tab(1)
	panel._reset_bindings()
	panel._apply()
	_check(router.get_bindings(0, "keyboard_mouse", "cross")[0] != null, "reset restores default")
	_check(reloaded.load_preferences() == OK, "save atomically replaces existing preferences")
	reloaded.apply_binding_overrides(another)
	_check(reloaded._overrides.is_empty(), "reset removes stored overrides")
	panel.open_for("RU")
	panel._set_tab(1)
	panel._mouse_preset()
	panel._player = 1
	panel._compact_preset()
	panel._set_tab(2)
	_check(panel._pad_choice != null and panel._pad_choice.disabled, "gamepad selector reflects no connected hardware in headless test")
	panel._begin_capture("call", 0)
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_MISC1
	pad.pressed = true
	panel._input(pad)
	panel._apply()
	_check(router.get_bindings(0, "keyboard_mouse", "square")[0].button_index == MOUSE_BUTTON_LEFT, "mouse action preset")
	_check(router.get_bindings(0, "keyboard_mouse", "square")[1].physical_keycode == KEY_F, "mouse preset keeps keyboard alternative")
	_check(router.get_bindings(1, "keyboard_mouse", "cross")[0].physical_keycode == KEY_I, "second player compact preset")
	_check(router.get_bindings(1, "gamepad", "call")[0].button_index == JOY_BUTTON_MISC1, "gamepad binding reaches player two")
	_check(router.get_bindings(0, "gamepad", "call")[0].button_index == JOY_BUTTON_LEFT_SHOULDER, "player one gamepad remains independent")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(store.preferences_path))
	if _failures == 0:
		print("Settings smoke passed: RU/EN dialog, staged conflicts, cancellation, reset, persistence, keyboard/mouse presets, gamepad rebind, audio and FPS")
	quit(1 if _failures else 0)


func _check(ok: bool, label: String) -> void:
	if not ok:
		_failures += 1
		push_error("Settings smoke: " + label)
