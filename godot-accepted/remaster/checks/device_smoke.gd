extends SceneTree
## Simulated physical events for local co-op. No joystick hardware is required.

const InputRouter = preload("res://remaster/input_router.gd")
const SettingsStore = preload("res://remaster/settings_store.gd")
const BUTTONS := {"up": 0x1000, "right": 0x2000, "down": 0x4000, "left": 0x8000,
	"cross": 0x40, "square": 0x80, "circle": 0x20, "triangle": 0x10, "switch": 0x08,
	"call": 0x04, "l2": 0x01, "r2": 0x02, "pause": 0x800}

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var router := InputRouter.new()
	router.preferences = SettingsStore.new()
	router.configure_devices([7])
	_key(KEY_W, true)
	_key(KEY_SPACE, true)
	_joy_button(7, JOY_BUTTON_X, true)
	_joy_axis(7, JOY_AXIS_LEFT_Y, 1.0)
	_verify_mask(router, 0, BUTTONS.up | BUTTONS.cross, "keyboard owns player one")
	_verify_mask(router, 1, BUTTONS.down | BUTTONS.square, "separate pad owns player two")
	_key(KEY_W, false)
	_key(KEY_SPACE, false)
	_joy_button(7, JOY_BUTTON_X, false)
	_joy_axis(7, JOY_AXIS_LEFT_Y, 0.0)

	router.configure_devices([])
	router.configure_devices([7, 9])
	_joy_button(7, JOY_BUTTON_B, true)
	_joy_axis(7, JOY_AXIS_LEFT_X, 1.0)
	_joy_axis(7, JOY_AXIS_RIGHT_X, 1.0)
	_joy_button(9, JOY_BUTTON_A, true)
	_joy_button(9, JOY_BUTTON_DPAD_LEFT, true)
	_joy_axis(9, JOY_AXIS_RIGHT_Y, -1.0)
	_verify_mask(router, 0, BUTTONS.right | BUTTONS.circle, "first pad has its own movement and action")
	_verify_mask(router, 1, BUTTONS.left | BUTTONS.cross, "second pad has its own movement and action")
	_verify(router.look(0, true, 1.0 / 30.0).is_equal_approx(Vector2(1.0 / 12.0, 0.0)), "only player one's right stick reaches their camera")
	_verify(router.look(1, true, 1.0 / 30.0).is_equal_approx(Vector2(0.0, -1.0 / 12.0)), "only player two's right stick reaches their camera")

	# Reassign the other player's pad and verify the devices swap rather than collide.
	router.assign_gamepad(0, 9)
	router.keyboard_for = [false, false]
	_key(KEY_SPACE, true)
	_verify_mask(router, 0, BUTTONS.left | BUTTONS.cross, "explicit first-player pad assignment")
	_verify_mask(router, 1, BUTTONS.right | BUTTONS.circle, "explicit second-player pad assignment")
	_key(KEY_SPACE, false)

	# Leave the virtual buttons held to exercise the router's disconnected-device path.
	router.configure_devices([9])
	_verify_mask(router, 0, BUTTONS.left | BUTTONS.cross, "remaining pad keeps its owner after one disconnect")
	_verify_mask(router, 1, 0, "only the disconnected player becomes neutral")
	router.configure_devices([])
	_verify_mask(router, 0, 0, "player one becomes neutral after removing pads")
	_verify_mask(router, 1, 0, "player two becomes neutral after removing pads")
	_joy_button(7, JOY_BUTTON_B, false)
	_joy_axis(7, JOY_AXIS_LEFT_X, 0.0)
	_joy_axis(7, JOY_AXIS_RIGHT_X, 0.0)
	_joy_button(9, JOY_BUTTON_A, false)
	_joy_button(9, JOY_BUTTON_DPAD_LEFT, false)
	_joy_axis(9, JOY_AXIS_RIGHT_Y, 0.0)
	if _failures == 0:
		print("Device smoke passed: keyboard + pad, two pads, separate cameras, exclusive mapping and neutral disconnect")
	quit(1 if _failures else 0)


func _verify_mask(router: RefCounted, player: int, expected: int, label: String) -> void:
	var actual: int = router.mask(player, true, BUTTONS)
	_verify(actual == expected, "%s (got 0x%x, expected 0x%x)" % [label, actual, expected])


func _verify(ok: bool, label: String) -> void:
	if not ok:
		_failures += 1
		push_error("Device smoke: " + label)


func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	_send(event)


func _joy_button(device: int, button: JoyButton, pressed: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.device = device
	event.button_index = button
	event.pressed = pressed
	_send(event)


func _joy_axis(device: int, axis: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = device
	event.axis = axis
	event.axis_value = value
	_send(event)


func _send(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()
