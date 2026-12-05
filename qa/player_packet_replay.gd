extends SceneTree
## Launch with --script <this file> and TB_PLAYER_REPLAY pointing to JSON packets.
## Each packet has inputs (or recording, a path relative to the plan), and
## optional expect.level, expect.hud and expect.flags [{offset, mask, value}].
## A packet can request a screenshot when using an active renderer.

const KEYS := {"up": KEY_W, "left": KEY_A, "down": KEY_S, "right": KEY_D,
	"jump": KEY_SPACE, "hit": KEY_F, "use": KEY_E, "back": KEY_R,
	"swap": KEY_TAB, "call": KEY_Q, "turn_left": KEY_Z, "turn_right": KEY_C,
	"pause": KEY_P, "skip": KEY_ESCAPE, "save": KEY_F5, "load": KEY_F9}
const PAD := {0x1000:"up", 0x2000:"right", 0x4000:"down", 0x8000:"left",
	0x40:"jump", 0x80:"hit", 0x20:"use", 0x10:"back", 8:"swap", 4:"call",
	1:"turn_left", 2:"turn_right", 0x800:"pause"}

var game
var plan: Dictionary
var packet := -1
var inputs: Array
var block := 0
var remaining := 0
var wait_code := ""
var wait_left := 0
var routed_ticks := 0
var held: Array = []
var recording_view := false
var finished := false
var deadline: int
var samples: Array = []

func _initialize() -> void:
	start.call_deferred()

func start() -> void:
	var path := OS.get_environment("TB_PLAYER_REPLAY")
	if OS.get_environment("TIMEBUSTERS_SAVE_DIRECTORY").is_empty():
		finish("Select an isolated TIMEBUSTERS_SAVE_DIRECTORY before replaying inputs")
		return
	var config = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not config is Dictionary or not config.get("packets") is Array or config.packets.is_empty():
		finish("Invalid packet plan")
		return
	plan = config
	for item: Dictionary in plan.packets:
		if item.has("recording"):
			var src: String = item.recording
			if not src.is_absolute_path(): src = path.get_base_dir().path_join(src)
			var recording = JSON.parse_string(FileAccess.get_file_as_string(src))
			if not recording is Dictionary or not recording.get("inputs") is Array:
				finish("Invalid recording " + src)
				return
			item.inputs = recording.inputs
		if not item.get("inputs") is Array or item.inputs.is_empty():
			finish("Empty input packet")
			return
		for action: Dictionary in item.inputs:
			if int(action.get("ticks", 0)) <= 0 or int(action.get("p2", 0)) != 0:
				finish("Expected positive ticks and a single-player input recording")
				return
			if action.has("keys"):
				for key in action.keys:
					if key not in KEYS:
						finish("Unknown key " + str(key))
						return
			elif not action.has("p1") or (int(action.p1) & ~0xf8ff) != 0:
				finish("Unsupported controller mask")
				return
	deadline = Time.get_ticks_msec() + int(plan.get("timeout_seconds", 180)) * 1000
	game = preload("res://reference/main.gd").new()
	game.auto_start = false
	root.add_child(game)
	game.restore_input_focus()
	physics_frame.connect(next_tick)
	process_frame.connect(check_timeout)

func check_timeout() -> void:
	if not finished and Time.get_ticks_msec() > deadline:
		finish("Playback deadline expired")

func key_event(key: String, pressed: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = KEYS[key]
	e.keycode = KEYS[key]
	e.pressed = pressed
	Input.parse_input_event(e)

func keyboard(next: Array) -> void:
	for key in held:
		if key not in next: key_event(key, false)
	for key in next:
		if key not in held: key_event(key, true)
	held = next
	Input.flush_buffered_events()

func next_tick() -> void:
	if finished or recording_view:
		return
	if game._checkpoint_reader != null or game._checkpoint_writer != null:
		game.set_physics_process(false)
		return
	if remaining <= 0 and block >= inputs.size():
		if packet >= 0:
			var item: Dictionary = plan.packets[packet]
			game.set_physics_process(false)
			var error := verify_packet(item)
			if not error.is_empty():
				finish(error)
				return
			if item.has("screenshot"):
				recording_view = true
				await RenderingServer.frame_post_draw
				if finished: return
				var img: Image = root.get_texture().get_image()
				if img == null or img.is_empty() or img.save_png(item.screenshot) != OK:
					finish("Screenshot failed")
					return
				recording_view = false
				begin_packet()
				# Resume on the next physics callback, before the next game tick.
				return
		begin_packet()
		if finished: return
	game.set_physics_process(true)
	if not wait_code.is_empty():
		var eligibility: Dictionary = game.checkpoint_store.save_eligibility(game.last_frame)
		if eligibility.code != wait_code:
			keyboard([])
			wait_left -= 1
			if wait_left <= 0:
				finish("Timed out waiting for save eligibility %s, got %s: %s" % [wait_code, eligibility.code, game.session_notice])
			return
		wait_code = ""
	if remaining == 0:
		var action: Dictionary = inputs[block]
		block += 1
		var keys: Array = []
		if action.has("keys"):
			keys = action.keys
		else:
			for bit in PAD:
				if int(action.p1) & bit: keys.append(PAD[bit])
		keyboard(keys)
		remaining = int(action.ticks)
	remaining -= 1
	routed_ticks += 1

func begin_packet() -> void:
	packet += 1
	if packet == plan.packets.size():
		finish("")
		return
	inputs = plan.packets[packet].inputs
	wait_code = plan.packets[packet].get("wait_save_code", "")
	wait_left = int(plan.packets[packet].get("wait_ticks", 600))
	block = 0

func verify_packet(item: Dictionary) -> String:
	var frame: Dictionary = game.last_frame
	var level: String = frame.get("level", "")
	var hud: Dictionary = frame.get("hud", {})
	var data: PackedByteArray = frame.get("game_data", PackedByteArray())
	var expected: Dictionary = item.get("expect", {})
	var sample := {"name":item.get("name", str(packet)), "level":level, "hud":hud,
		"native_tick":frame.get("tick",-1), "issued_ticks":routed_ticks, "flags":{},
		"notice":game.session_notice, "save_code":game.checkpoint_store.save_eligibility(frame).get("code","")}
	for flag: Dictionary in expected.get("flags", []):
		var idx := int(flag.offset)
		if idx < 0 or idx >= data.size(): return "Invalid flag offset"
		sample.flags[str(idx)] = data[idx]
	samples.append(sample)
	print("TB_PACKET ", JSON.stringify(sample))
	if expected.has("notice") and str(expected.notice) not in game.session_notice: return "Unexpected save notice"
	if expected.has("level") and level != expected.level: return "Unexpected level"
	if expected.has("native_tick") and sample.native_tick != expected.native_tick: return "Unexpected native tick"
	for k in expected.get("hud", {}):
		var actual: Variant = hud.get(k)
		var expected_value: Variant = expected.hud[k]
		if actual is PackedInt32Array and expected_value is Array:
			expected_value = PackedInt32Array(expected_value)
		if actual != expected_value: return "Unexpected HUD value for " + str(k)
	for flag: Dictionary in expected.get("flags", []):
		if (data[int(flag.offset)] & int(flag.mask)) != int(flag.value): return "Unexpected progression flag"
	return ""

func finish(error: String) -> void:
	if finished: return
	finished = true
	keyboard([])
	if is_instance_valid(game): game.set_physics_process(false)
	var result := {"ok":error.is_empty(),"error":error,"packets":samples}
	print("TB_PACKET_RESULT ", JSON.stringify(result))
	quit(0 if error.is_empty() else 1)
