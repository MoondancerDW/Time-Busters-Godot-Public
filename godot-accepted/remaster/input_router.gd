extends RefCounted

const KEYS_ONE := {"up":[KEY_W], "down":[KEY_S], "left":[KEY_A], "right":[KEY_D], "cross":[KEY_SPACE, KEY_ENTER], "square":[KEY_F], "circle":[KEY_E], "triangle":[KEY_R], "switch":[KEY_TAB], "call":[KEY_Q], "l2":[KEY_Z], "r2":[KEY_C], "pause":[KEY_P], "first_person":[KEY_V]}
const KEYS_TWO := {"up":[KEY_UP], "down":[KEY_DOWN], "left":[KEY_LEFT], "right":[KEY_RIGHT], "cross":[KEY_KP_0], "square":[KEY_KP_1], "circle":[KEY_KP_2], "triangle":[KEY_KP_3], "l2":[KEY_KP_4], "r2":[KEY_KP_6], "first_person":[KEY_KP_5]}
const PAD := {"up":JOY_BUTTON_DPAD_UP, "down":JOY_BUTTON_DPAD_DOWN, "left":JOY_BUTTON_DPAD_LEFT, "right":JOY_BUTTON_DPAD_RIGHT, "cross":JOY_BUTTON_A, "square":JOY_BUTTON_X, "circle":JOY_BUTTON_B, "triangle":JOY_BUTTON_Y, "switch":JOY_BUTTON_RIGHT_SHOULDER, "call":JOY_BUTTON_LEFT_SHOULDER, "l2":JOY_BUTTON_LEFT_STICK, "r2":JOY_BUTTON_RIGHT_STICK, "pause":JOY_BUTTON_START, "first_person":JOY_BUTTON_BACK}

var assignment: Array[int] = [-1, -1]
var keyboard_for: Array[bool] = [true, true]
var preferences: RefCounted
var _overrides: Dictionary = {}
var _mouse_pressed: Dictionary = {}
var _pending_look := Vector2.ZERO
var _masked_directions: Array[bool] = [false, false]

func get_default_bindings(player: int, device: String, action: String) -> Array[InputEvent]:
	var entries: Array[InputEvent] = []
	if device == "gamepad" and PAD.has(action):
		var event := InputEventJoypadButton.new()
		event.button_index = PAD[action]
		entries.append(event)
	if device == "keyboard_mouse":
		var known := KEYS_ONE if player == 0 else KEYS_TWO
		for code: int in known.get(action, []):
			var event := InputEventKey.new()
			event.physical_keycode = code
			entries.append(event)
	return entries

func get_bindings(player: int, device: String, action: String) -> Array[InputEvent]:
	var k := [player, device, action]
	if _overrides.has(k):
		return _overrides[k].duplicate()
	return get_default_bindings(player, device, action)

func set_binding(player: int, device: String, action: String, slot: int, event: InputEvent) -> void:
	if not [0, 1].has(slot):
		return
	var entries := get_bindings(player, device, action)
	if entries.size() < 2:
		entries.resize(2)
	entries[slot] = event
	_overrides[[player, device, action]] = entries

func reset_device(player: int, device: String) -> void:
	for key: Array in _overrides.keys():
		if key[0] == player and key[1] == device:
			_overrides.erase(key)

func configure_devices(devices: Array[int]) -> void:
	for player in range(2):
		if not devices.has(assignment[player]):
			assignment[player] = -1
	var free: Array[int] = []
	for pad: int in devices:
		if not assignment.has(pad):
			free.append(pad)
	if assignment == [-1, -1] and free.size() == 1:
		assignment[1] = free[0]
		return
	for player in range(2):
		if assignment[player] < 0 and not free.is_empty():
			assignment[player] = free.pop_front()

func assign_gamepad(player: int, device: int) -> void:
	if player not in [0, 1] or device < 0:
		return
	var other := 1 - player
	if assignment[other] == device:
		assignment[other] = assignment[player]
	assignment[player] = device

func consume_event(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		_mouse_pressed[event.button_index] = event.pressed
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_pending_look += event.relative

func clear() -> void:
	_mouse_pressed.clear()
	_pending_look = Vector2.ZERO
	for player in range(2):
		_masked_directions[player] = false

func _key_active(event: InputEventKey) -> bool:
	var down := Input.is_physical_key_pressed(event.physical_keycode) if event.physical_keycode != 0 else Input.is_key_pressed(event.keycode)
	return down and _modifiers_active(event)

func _modifiers_active(event: InputEventWithModifiers) -> bool:
	return (not event.ctrl_pressed or Input.is_key_pressed(KEY_CTRL)) and (not event.shift_pressed or Input.is_key_pressed(KEY_SHIFT)) and (not event.alt_pressed or Input.is_key_pressed(KEY_ALT)) and (not event.meta_pressed or Input.is_key_pressed(KEY_META))

func _held(player: int, device: String, action: String, pad: int) -> bool:
	for event in get_bindings(player, device, action):
		if event is InputEventKey and _key_active(event):
			return true
		if event is InputEventMouseButton and bool(_mouse_pressed.get(event.button_index, false)) and _modifiers_active(event):
			return true
		if event is InputEventJoypadButton and pad >= 0 and Input.is_joy_button_pressed(pad, event.button_index):
			return true
		if event is InputEventJoypadMotion and pad >= 0 and Input.get_joy_axis(pad, event.axis) * signf(event.axis_value) > _deadzone():
			return true
	return false

func _deadzone() -> float:
	return float(preferences.get_value("pad_deadzone")) if preferences else 0.22

func _pad_for(player: int, coop: bool) -> int:
	if not coop and player == 0 and assignment[0] < 0:
		return assignment[1]
	return assignment[player]

func action_pressed(player: int, action: String, coop: bool) -> bool:
	if keyboard_for[player] and _held(player, "keyboard_mouse", action, -1):
		return true
	var pad := _pad_for(player, coop)
	return pad >= 0 and _held(player, "gamepad", action, pad)

func mask(player: int, coop: bool, buttons: Dictionary) -> int:
	var result := 0
	for action: String in buttons:
		if action_pressed(player, action, coop):
			result |= int(buttons[action])
	var pad := _pad_for(player, coop)
	if pad >= 0:
		var movement := Vector2(Input.get_joy_axis(pad, JOY_AXIS_LEFT_X), Input.get_joy_axis(pad, JOY_AXIS_LEFT_Y))
		var threshold := maxf(0.34, _deadzone() + (-0.05 if _masked_directions[player] else 0.05))
		_masked_directions[player] = movement.length() > threshold
		if _masked_directions[player]:
			var angle := roundi(movement.angle() / (PI / 4.0))
			var compass := [0x2000, 0x6000, 0x4000, 0xc000, 0x8000, 0x9000, 0x1000, 0x3000]
			result |= compass[posmod(angle, compass.size())]
	if action_pressed(player, "first_person", coop):
		result |= int(buttons.l2) | int(buttons.r2)
	return result

func look(player: int, coop: bool, delta: float) -> Vector2:
	var value := Vector2.ZERO
	var pad := _pad_for(player, coop)
	if pad >= 0:
		var stick := Vector2(Input.get_joy_axis(pad, JOY_AXIS_RIGHT_X), Input.get_joy_axis(pad, JOY_AXIS_RIGHT_Y))
		if stick.length() > _deadzone():
			value = stick * delta * 2.5 * float(preferences.get_value("pad_sensitivity"))
			value.x *= -1.0 if preferences.get_value("pad_invert_x") else 1.0
			value.y *= -1.0 if preferences.get_value("pad_invert_y") else 1.0
	if player == 0:
		var mouse := _pending_look * 0.004 * float(preferences.get_value("mouse_sensitivity"))
		_pending_look = Vector2.ZERO
		mouse.x *= -1.0 if preferences.get_value("mouse_invert_x") else 1.0
		mouse.y *= -1.0 if preferences.get_value("mouse_invert_y") else 1.0
		value += mouse
	return value

static func rebase_directions(mask_value: int, view_yaw: float, original_yaw: float) -> int:
	var x := int((mask_value & 0x2000) != 0) - int((mask_value & 0x8000) != 0)
	var y := int((mask_value & 0x4000) != 0) - int((mask_value & 0x1000) != 0)
	if x == 0 and y == 0:
		return mask_value
	var angle := Vector2(x, y).angle() + original_yaw - view_yaw
	var compass := [0x2000, 0x6000, 0x4000, 0xc000, 0x8000, 0x9000, 0x1000, 0x3000]
	return (mask_value & 0xfff) | compass[posmod(roundi(angle / (PI / 4.0)), compass.size())]
