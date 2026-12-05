extends Control
## Settings dialog for the Godot presentation. Edits are staged until Apply.

signal opened
signal closed

const Store = preload("res://remaster/settings_store.gd")
const CAPTURE_MOUSE := [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE,
	MOUSE_BUTTON_XBUTTON1, MOUSE_BUTTON_XBUTTON2]
const ACTION_TEXT := {
	"up": ["Движение вверх / вперёд", "Move up / forward"],
	"down": ["Движение вниз / назад", "Move down / back"],
	"left": ["Движение влево", "Move left"], "right": ["Движение вправо", "Move right"],
	"cross": ["Прыжок / подтверждение", "Jump / confirm"],
	"square": ["Основное действие", "Primary action"], "circle": ["Второе действие", "Secondary action"],
	"triangle": ["Третье действие / возврат", "Third action / back"],
	"switch": ["Сменить героя", "Switch character"], "call": ["Позвать напарника", "Call partner"],
	"l2": ["Камера влево", "Camera left"], "r2": ["Камера вправо", "Camera right"],
	"pause": ["Пауза", "Pause"], "first_person": ["Вид от первого лица", "First-person view"],
}
const PAD_TEXT := {
	JOY_BUTTON_A: "A / ×", JOY_BUTTON_B: "B / ○", JOY_BUTTON_X: "X / □", JOY_BUTTON_Y: "Y / △",
	JOY_BUTTON_LEFT_SHOULDER: "LB / L1", JOY_BUTTON_RIGHT_SHOULDER: "RB / R1",
	JOY_BUTTON_LEFT_STICK: "LS / L3", JOY_BUTTON_RIGHT_STICK: "RS / R3",
	JOY_BUTTON_BACK: "View / Share", JOY_BUTTON_START: "Menu / Options",
	JOY_BUTTON_DPAD_UP: "↑", JOY_BUTTON_DPAD_DOWN: "↓", JOY_BUTTON_DPAD_LEFT: "←", JOY_BUTTON_DPAD_RIGHT: "→",
}

var store
var router: Object
var _draft := {}
var _binding_edits := {}
var _draft_pad_assignment: Array[int] = [-1, -1]
var _pad_assignment_changed := false
var _ru := true
var _tab := 0
var _player := 0
var _capture := {}
var _conflict := {}
var _card: PanelContainer
var _tabs: HBoxContainer
var _page: VBoxContainer
var _scroll: ScrollContainer
var _binding_rows: VBoxContainer
var _pad_choice: OptionButton
var _heading: Label
var _message: Label
var _conflict_row: HBoxContainer
var _apply_button: Button
var _cancel_button: Button
var _replace_button: Button
var _stay_button: Button


func configure(preferences, input_router: Object) -> void:
	store = preferences
	router = input_router


func open_for(language: String) -> void:
	if store == null or visible:
		return
	_ru = language.to_upper() != "EN"
	_draft = store.get_preferences()
	_binding_edits.clear()
	_pad_assignment_changed = false
	if router != null and router.has_method("assign_gamepad"):
		_draft_pad_assignment = router.assignment.duplicate()
	_capture.clear()
	_conflict.clear()
	_player = 0
	_heading.text = _t("Настройки", "Settings")
	_apply_button.text = _t("Применить", "Apply")
	_cancel_button.text = _t("Отмена", "Cancel")
	_replace_button.text = _t("Заменить привязку", "Replace binding")
	_stay_button.text = _t("Оставить прежнюю", "Keep existing")
	_set_tab(0)
	show()
	_resize()
	opened.emit()
	_focus_visible.call_deferred(_tabs.get_child(0))


func dismiss() -> void:
	if visible:
		_capture.clear()
		_conflict.clear()
		hide()
		closed.emit()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var scrim := ColorRect.new()
	scrim.color = Color("111a26bb")
	add_child(scrim)
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card = PanelContainer.new()
	_card.theme = _make_theme()
	_card.add_theme_stylebox_override("panel", _box(Color("162332"), Color("507181"), 12, 20))
	center.add_child(_card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	_card.add_child(column)
	_heading = Label.new()
	_heading.add_theme_font_size_override("font_size", 29)
	column.add_child(_heading)
	_tabs = HBoxContainer.new()
	column.add_child(_tabs)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_scroll.follow_focus = true
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_scroll)
	_page = VBoxContainer.new()
	_page.add_theme_constant_override("separation", 10)
	_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_page)
	_message = Label.new()
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.add_theme_color_override("font_color", Color("b9ddd7"))
	column.add_child(_message)
	_conflict_row = HBoxContainer.new()
	column.add_child(_conflict_row)
	_replace_button = _button(_conflict_row, "", _replace_conflict)
	_stay_button = _button(_conflict_row, "", _cancel_conflict)
	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	column.add_child(footer)
	_cancel_button = _button(footer, "", dismiss)
	_apply_button = _button(footer, "", _apply)
	_apply_button.add_theme_stylebox_override("normal", _box(Color("265c59"), Color("75aaa0"), 7, 10))
	get_viewport().size_changed.connect(_resize)
	Input.joy_connection_changed.connect(_update_gamepads)
	hide()


func _resize() -> void:
	if _card == null:
		return
	var area := get_viewport_rect().size
	_card.custom_minimum_size = Vector2(clampf(area.x - 28.0, 400.0, 830.0),
		clampf(area.y - 26.0, 330.0, 648.0))


func _set_tab(value: int) -> void:
	_tab = value
	_capture.clear()
	_cancel_conflict()
	_clear_children(_tabs)
	var tabs := [_t("Экран и звук", "Display & audio"), _t("Клавиатура и мышь", "Keyboard & mouse"),
		_t("Геймпад", "Gamepad")]
	for index: int in tabs.size():
		var tab := _button(_tabs, tabs[index], _set_tab.bind(index))
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.toggle_mode = true
		tab.set_pressed_no_signal(index == _tab)
		if index == _tab and visible:
			_focus_visible.call_deferred(tab)
	_clear_children(_page)
	_scroll.scroll_vertical = 0
	if _tab == 0:
		_graphics_options()
		return
	_binding_options()


func _graphics_options() -> void:
	var resolution_labels := []
	for size: Vector2i in Store.RESOLUTIONS:
		resolution_labels.append("%d × %d" % [size.x, size.y])
	_choice(_t("Размер игрового окна", "Game window resolution"), "resolution", resolution_labels, Store.RESOLUTIONS)
	_choice(_t("Режим экрана", "Display mode"), "display_mode",
		[_t("В окне", "Windowed"), _t("Полный экран", "Fullscreen")], [0, 1])
	_choice(_t("Пропорции кадра", "Frame aspect"), "frame_ratio",
		[_t("По размеру окна", "Fit window"), _t("Классические 4:3", "Classic 4:3")], ["wide", "classic"])
	_slider(_t("Масштаб интерфейса", "Interface scale"), "ui_scale", 0.75, 1.5, 0.05, true)
	_check(_t("Вертикальная синхронизация", "Vertical sync"), "vsync")
	_choice(_t("Ограничение кадров/с", "Frame rate cap"), "fps_limit",
		["30", "60", "90", "120", "144", "165", _t("Без ограничения", "Unlimited")], Store.FPS_LIMITS)
	_check(_t("Показывать FPS и пинг", "Show FPS and ping"), "show_performance")
	_slider(_t("Общая громкость", "Master volume"), "master_volume", 0.0, 1.0, 0.05, true)
	_check(_t("Графика ремастера", "Remaster visuals"), "remaster_enabled")
	_check(_t("Текстуры высокого разрешения", "High-resolution textures"), "high_resolution_textures")
	_check(_t("Динамическое освещение", "Dynamic lighting"), "lighting_enabled")
	_check(_t("Обновлённая вода", "Enhanced water"), "water_enabled")
	_check(_t("Погода", "Weather"), "weather_enabled")
	_choice(_t("Совместная игра на одном ПК", "Co-op on this PC"), "coop_mode",
		[_t("Один экран", "One view"), _t("Слева и справа", "Side-by-side split"),
		_t("Разделение сверху/снизу", "Top/bottom split"), _t("Два окна", "Two windows")], Store.COOP_MODES)


func _binding_options() -> void:
	var is_pad := _tab == 2
	var prefix := "pad" if is_pad else "mouse"
	_slider(_t("Чувствительность обзора", "Look sensitivity"), prefix + "_sensitivity", 0.15, 4.0, 0.05, false)
	_check(_t("Инверсия горизонтали", "Invert horizontal look"), prefix + "_invert_x")
	_check(_t("Инверсия вертикали", "Invert vertical look"), prefix + "_invert_y")
	if is_pad:
		_slider(_t("Мёртвая зона стиков", "Stick deadzone"), "pad_deadzone", 0.05, 0.8, 0.01, true)
	if router == null or not router.has_method("get_bindings"):
		_message.text = _t("Назначения действий недоступны.", "Action bindings are unavailable.")
		return
	var row := _line(_t("Игрок", "Player"))
	var picker := OptionButton.new()
	picker.add_item(_t("Первый", "Player one"))
	picker.add_item(_t("Второй", "Player two"))
	picker.select(_player)
	picker.item_selected.connect(func(index: int) -> void:
		_player = index
		_capture.clear()
		_cancel_conflict()
		if is_pad:
			_refresh_gamepad_picker()
		_refresh_binding_rows())
	row.add_child(picker)
	_button(row, _t("Сбросить назначения", "Reset bindings"), _reset_bindings)
	if is_pad and router.has_method("assign_gamepad"):
		_pad_choice = OptionButton.new()
		_pad_choice.item_selected.connect(_choose_gamepad)
		_line(_t("Подключённый контроллер", "Connected controller")).add_child(_pad_choice)
		_refresh_gamepad_picker()
	if not is_pad:
		var presets := _line(_t("Готовые схемы", "Presets"))
		_button(presets, _t("Действия на мыши", "Mouse actions"), _mouse_preset)
		_button(presets, _t("Без цифрового блока", "No number pad"), _compact_preset)
	_binding_rows = VBoxContainer.new()
	_binding_rows.add_theme_constant_override("separation", 5)
	_page.add_child(_binding_rows)
	_refresh_binding_rows()


func _update_gamepads(_device_id: int, _connected: bool) -> void:
	if not visible or router == null or not router.has_method("assign_gamepad"):
		return
	if not _pad_assignment_changed:
		_draft_pad_assignment = router.assignment.duplicate()
	if _tab == 2:
		_refresh_gamepad_picker()


func _refresh_gamepad_picker() -> void:
	if not is_instance_valid(_pad_choice):
		return
	var connected := Input.get_connected_joypads()
	_pad_choice.clear()
	_pad_choice.disabled = connected.is_empty()
	if connected.is_empty():
		_pad_choice.add_item(_t("Нет геймпадов", "No gamepads connected"))
		return
	if not connected.has(_draft_pad_assignment[_player]):
		_pad_choice.add_item(_t("Не назначен", "Unassigned"))
		_pad_choice.set_item_disabled(0, true)
		_pad_choice.select(0)
	for device: int in connected:
		var index := _pad_choice.item_count
		var device_name := Input.get_joy_name(device)
		if device_name.is_empty():
			device_name = _t("Геймпад", "Gamepad")
		_pad_choice.add_item("%s [%d]" % [device_name.left(35), device + 1])
		_pad_choice.set_item_metadata(index, device)
		if device == _draft_pad_assignment[_player]:
			_pad_choice.select(index)


func _choose_gamepad(index: int) -> void:
	var device: Variant = _pad_choice.get_item_metadata(index)
	if not device is int:
		return
	var other := 1 - _player
	if _draft_pad_assignment[other] == device:
		_draft_pad_assignment[other] = _draft_pad_assignment[_player]
	_draft_pad_assignment[_player] = device
	_pad_assignment_changed = true


func _refresh_binding_rows(focus: Dictionary = {}) -> void:
	_clear_children(_binding_rows)
	var device := _device()
	for action: String in Store.ACTIONS:
		var row := _line(_action_text(action), _binding_rows)
		for slot: int in 2:
			var bind_button := _button(row, _event_text(_event_at(_player, device, action, slot)),
				_begin_capture.bind(action, slot))
			bind_button.custom_minimum_size.x = 86.0
			bind_button.clip_text = true
			bind_button.tooltip_text = _t("Основная привязка", "Primary binding") if slot == 0 else _t("Дополнительная привязка", "Alternate binding")
			if not focus.is_empty() and focus == _binding_info(_player, device, action, slot):
				_focus_visible.call_deferred(bind_button)
			var clear := _button(row, "×", _clear_binding.bind(action, slot))
			clear.tooltip_text = _t("Очистить привязку", "Clear binding")


func _line(label: String, parent: Control = null) -> HBoxContainer:
	var row := HBoxContainer.new()
	var caption := Label.new()
	caption.text = label
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(caption)
	if parent == null:
		parent = _page
	parent.add_child(row)
	return row


func _choice(label: String, key: String, labels: Array, values: Array) -> void:
	var row := _line(label)
	var picker := OptionButton.new()
	for value: String in labels:
		picker.add_item(value)
	picker.select(maxi(0, values.find(_draft[key])))
	picker.item_selected.connect(func(index: int) -> void: _draft[key] = values[index])
	row.add_child(picker)


func _check(label: String, key: String) -> void:
	var checkbox := CheckButton.new()
	checkbox.button_pressed = _draft[key]
	checkbox.toggled.connect(func(active: bool) -> void: _draft[key] = active)
	_line(label).add_child(checkbox)


func _slider(label: String, key: String, minimum: float, maximum: float, step: float, percent: bool) -> void:
	var row := _line(label)
	var slider := HSlider.new()
	slider.custom_minimum_size.x = 128.0
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = step
	slider.value = _draft[key]
	var reading := Label.new()
	reading.custom_minimum_size.x = 58.0
	reading.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	reading.text = _format_slider(slider.value, percent)
	slider.value_changed.connect(func(value: float) -> void:
		_draft[key] = value
		reading.text = _format_slider(value, percent))
	row.add_child(slider)
	row.add_child(reading)


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and (event.physical_keycode == KEY_ESCAPE or event.keycode == KEY_ESCAPE) and event.pressed and not event.echo:
		get_viewport().set_input_as_handled()
		if not _capture.is_empty() or not _conflict.is_empty():
			_capture.clear()
			_cancel_conflict()
		else:
			dismiss()
		return
	if _capture.is_empty():
		return
	var device: String = _capture.device
	var keyboard: bool = event is InputEventKey and not event.echo
	var mouse: bool = event is InputEventMouseButton and event.button_index in CAPTURE_MOUSE
	if mouse and event.button_index == MOUSE_BUTTON_LEFT and _cancel_button.get_global_rect().has_point(get_global_mouse_position()):
		return
	if event.is_pressed() and ((device == "keyboard_mouse" and (keyboard or mouse)) or
		(device == "gamepad" and event is InputEventJoypadButton)):
		get_viewport().set_input_as_handled()
		var assigned := Store.decode_binding(Store.encode_binding(event))
		if assigned != null:
			_request_binding(assigned)


func _begin_capture(action: String, slot: int) -> void:
	_cancel_conflict()
	_capture = _binding_info(_player, _device(), action, slot)
	_message.text = _t("Нажмите кнопку для действия «%s». Esc отменяет назначение.",
		"Press a control for %s. Esc cancels binding.") % _action_text(action)


func _request_binding(event: InputEvent) -> void:
	var destination: Dictionary = _capture.duplicate()
	_capture.clear()
	var device: String = destination.device
	var next := Store.encode_binding(event)
	for player: int in 2:
		if device == "gamepad" and player != int(destination.player):
			continue # Identical button names on two physical gamepads do not conflict.
		for action: String in Store.ACTIONS:
			for slot: int in 2:
				var current := _binding_info(player, device, action, slot)
				if current == destination or Store.encode_binding(_event_at(player, device, action, slot)) != next:
					continue
				_conflict = {"old": current, "new": destination, "event": event}
				_message.text = _t("Эта кнопка уже назначена игроку %d для действия «%s».",
					"Player %d already uses this binding for %s.") % [player + 1, _action_text(action)]
				_conflict_row.show()
				_replace_button.grab_focus()
				return
	_stage(destination, event)
	_message.text = ""
	_refresh_binding_rows(destination)


func _replace_conflict() -> void:
	if _conflict.is_empty():
		return
	var destination: Dictionary = _conflict.new
	_stage(_conflict.old, null)
	_stage(destination, _conflict.event)
	_cancel_conflict()
	_refresh_binding_rows(destination)


func _cancel_conflict() -> void:
	_conflict.clear()
	_message.text = ""
	_conflict_row.hide()


func _clear_binding(action: String, slot: int) -> void:
	_capture.clear()
	_cancel_conflict()
	var destination := _binding_info(_player, _device(), action, slot)
	_stage(destination, null)
	_refresh_binding_rows(destination)


func _reset_bindings() -> void:
	if not router.has_method("get_default_bindings"):
		_message.text = _t("Исходные назначения недоступны.", "Default bindings are unavailable.")
		return
	_capture.clear()
	_cancel_conflict()
	var device := _device()
	for action: String in Store.ACTIONS:
		var defaults: Array = router.get_default_bindings(_player, device, action)
		for slot: int in 2:
			_stage(_binding_info(_player, device, action, slot), _slot(defaults, slot), true)
	_refresh_binding_rows()


func _mouse_preset() -> void:
	var mappings := {}
	const MOUSE := {"square": MOUSE_BUTTON_LEFT, "circle": MOUSE_BUTTON_RIGHT, "triangle": MOUSE_BUTTON_MIDDLE}
	for action: String in MOUSE:
		var mouse := InputEventMouseButton.new()
		mouse.button_index = MOUSE[action]
		mappings[action] = mouse
	_keyboard_preset(mappings, true)


func _compact_preset() -> void:
	var mappings := {}
	const KEYS := {"cross": KEY_I, "square": KEY_J, "circle": KEY_K, "triangle": KEY_L,
		"l2": KEY_U, "r2": KEY_O, "first_person": KEY_H}
	for action: String in KEYS:
		var key := InputEventKey.new()
		key.physical_keycode = KEYS[action]
		mappings[action] = key
	_keyboard_preset(mappings)


func _keyboard_preset(mappings: Dictionary, keep_alternate := false) -> void:
	if not router.has_method("get_default_bindings"):
		return
	_capture.clear()
	_cancel_conflict()
	var used := []
	for player: int in 2:
		for action: String in Store.ACTIONS:
			if player == _player and mappings.has(action):
				continue
			for slot: int in 2:
				var event := _event_at(player, "keyboard_mouse", action, slot)
				if event != null:
					used.append(Store.encode_binding(event))
	var edits := []
	for action: String in mappings:
		var device := "keyboard_mouse"
		var defaults: Array = router.get_default_bindings(_player, device, action)
		var next := [mappings[action], _slot(defaults, 0) if keep_alternate else null]
		for slot: int in 2:
			var event: InputEvent = next[slot]
			if event != null:
				var encoded := Store.encode_binding(event)
				if encoded in used:
					_message.text = _t("Кнопка %s уже назначена другому действию.",
						"%s is already bound to another action.") % _event_text(event)
					return
				used.append(encoded)
			edits.append([_binding_info(_player, device, action, slot), event])
	for edit: Array in edits:
		_stage(edit[0], edit[1])
	_refresh_binding_rows()


func _apply() -> void:
	if not _capture.is_empty() or not _conflict.is_empty():
		return
	if _pad_assignment_changed:
		var connected := Input.get_connected_joypads()
		for player: int in 2:
			var device := _draft_pad_assignment[player]
			if connected.has(device):
				router.assign_gamepad(player, device)
		_pad_assignment_changed = false
	for entry: Dictionary in _binding_edits.values():
		var player: int = entry.player
		var device: String = entry.device
		var action: String = entry.action
		var slot: int = entry.slot
		var event: InputEvent = entry.event
		router.set_binding(player, device, action, slot, event)
		if entry.restore:
			store.forget_binding(player, device, action, slot)
		else:
			store.remember_binding(player, device, action, slot, event)
	_binding_edits.clear()
	store.set_preferences(_draft)
	store.apply_visual_settings(get_window())
	var error: Error = store.save_preferences()
	if error != OK:
		_message.text = _t("Настройки применились. Запись на диск завершилась ошибкой (%s).",
			"Settings applied. Writing preferences failed (%s).") % error_string(error)
		return
	dismiss()


func _stage(info: Dictionary, event: InputEvent, restore := false) -> void:
	var entry := info.duplicate()
	entry.event = event
	entry.restore = restore
	_binding_edits[_binding_key(info)] = entry


func _event_at(player: int, device: String, action: String, slot: int) -> InputEvent:
	var key := _binding_key(_binding_info(player, device, action, slot))
	if _binding_edits.has(key):
		return _binding_edits[key].event
	return _slot(router.get_bindings(player, device, action), slot)


func _event_text(event: InputEvent) -> String:
	return describe_binding(event, not _ru)

static func describe_binding(event: InputEvent, english: bool) -> String:
	if event == null:
		return "—"
	if event is InputEventJoypadButton:
		return PAD_TEXT.get(event.button_index, ("Button %d" if english else "Кнопка %d") % event.button_index)
	if event is InputEventMouseButton:
		return _modifiers(event) + ("Mouse %d" if english else "Мышь %d") % event.button_index
	if event is InputEventKey:
		var key: Key = event.physical_keycode
		var mapped: Key = key
		if DisplayServer.get_name() != "headless":
			mapped = DisplayServer.keyboard_get_keycode_from_physical(key)
		return _modifiers(event) + OS.get_keycode_string(mapped if mapped != 0 else key)
	return event.as_text()


func _device() -> String:
	return "gamepad" if _tab == 2 else "keyboard_mouse"


func _action_text(action: String) -> String:
	var pair: Array = ACTION_TEXT[action]
	return _t(pair[0], pair[1])


func _t(russian: String, english: String) -> String:
	return russian if _ru else english


static func _slot(events: Array, slot: int) -> InputEvent:
	return events[slot] if slot < events.size() else null


static func _binding_info(player: int, device: String, action: String, slot: int) -> Dictionary:
	return {"player": player, "device": device, "action": action, "slot": slot}


static func _binding_key(info: Dictionary) -> String:
	return "%d/%s/%s/%d" % [info.player, info.device, info.action, info.slot]


static func _clear_children(container: Node) -> void:
	for item: Node in container.get_children():
		container.remove_child(item)
		item.queue_free()


static func _focus_visible(control: Control) -> void:
	if is_instance_valid(control) and control.is_inside_tree() and control.is_visible_in_tree():
		control.grab_focus()


static func _format_slider(value: float, percent: bool) -> String:
	return "%d%%" % roundi(value * 100.0) if percent else "%.2f×" % value


static func _modifiers(event: InputEventWithModifiers) -> String:
	var result := ""
	if event.ctrl_pressed:
		result += "Ctrl+"
	if event.alt_pressed:
		result += "Alt+"
	if event.shift_pressed:
		result += "Shift+"
	if event.meta_pressed:
		result += "Win+"
	return result


static func _button(parent: Control, text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.pressed.connect(callback)
	parent.add_child(button)
	return button


static func _box(fill: Color, edge: Color, radius: int, pad: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = edge
	box.set_border_width_all(1)
	box.set_corner_radius_all(radius)
	for side: Side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		box.set_content_margin(side, pad)
	return box


static func _make_theme() -> Theme:
	var result := Theme.new()
	result.default_font_size = 17
	for type: String in ["Button", "OptionButton", "PopupMenu", "CheckButton"]:
		result.set_color("font_color", type, Color("e8f0f1"))
		result.set_color("font_hover_color", type, Color.WHITE)
		result.set_color("font_pressed_color", type, Color.WHITE)
		result.set_stylebox("normal", type, _box(Color("223749"), Color("476477"), 7, 8))
		result.set_stylebox("hover", type, _box(Color("2d4759"), Color("80b6ba"), 7, 8))
		result.set_stylebox("pressed", type, _box(Color("356c68"), Color("93c8b6"), 7, 8))
		var focus := _box(Color.TRANSPARENT, Color("a6e9d0"), 7, 8)
		focus.set_border_width_all(2)
		result.set_stylebox("focus", type, focus)
	result.set_stylebox("panel", "PopupMenu", _box(Color("243747"), Color("507181"), 7, 6))
	result.set_color("font_color", "Label", Color("e8f0f1"))
	return result
