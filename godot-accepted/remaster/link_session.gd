extends Node
## One peer supplies commands for player two; the host advances the game.

signal status_changed(message: String)
signal remote_frame(level: String, language: String, frame: Dictionary)
signal remote_audio(generation: int, serial: int, rate: int, pcm: PackedByteArray)
signal remote_lost

const PROTOCOL := 3
const INPUT_TIMEOUT := 250
const MAX_FRAME := 1024 * 1024
const MAX_RAW := 7 * 1024 * 1024
const CHUNK_BYTES := 1100
const MAX_CHUNKS := 512
const LEVEL := "^[A-Z0-9]{2,9}$"

var wire := ENetMultiplayerPeer.new()
var role := ""
var peer_id := 0
var verified := false
var generation := -1
var serial := 0
var remote_look := Vector2.ZERO
var _remote_serial := -1
var _input_mask := 0
var _input_time := -INPUT_TIMEOUT
var _fresh := false
var _remote_actor_pose_requested := false
var _sent_actor_pose_generation := -1
var _sent_actor_pose_request := false
var _key := ""
var _frame_index := 0
var _partial_index := -1
var _partial := {}
var _level_re := RegEx.create_from_string(LEVEL)

func _ready() -> void:
	wire.peer_connected.connect(_peer_connected)
	wire.peer_disconnected.connect(_peer_disconnected)

func host(address: String, port: int, key: String) -> Error:
	close()
	if address.is_empty() or key.length() < 4 or key.length() > 64 or port < 1024 or port > 65535:
		return ERR_INVALID_PARAMETER
	wire.set_bind_ip(address)
	var error := wire.create_server(port, 1, 4)
	if error == OK:
		role = "host"
		_key = key
		status_changed.emit("Хост · %s:%d" % [address, port])
	return error

func join(address: String, port: int, key: String) -> Error:
	close()
	if address.is_empty() or key.length() < 4 or key.length() > 64 or port < 1024 or port > 65535:
		return ERR_INVALID_PARAMETER
	var error := wire.create_client(address, port, 4)
	if error == OK:
		role = "guest"
		_key = key
		status_changed.emit("Подключение · %s:%d" % [address, port])
	return error

func close() -> void:
	if not role.is_empty() and wire.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED:
		wire.close()
	role = ""
	peer_id = 0
	verified = false
	generation = -1
	serial = 0
	_remote_serial = -1
	_input_mask = 0
	remote_look = Vector2.ZERO
	_input_time = -INPUT_TIMEOUT
	_fresh = false
	_remote_actor_pose_requested = false
	_sent_actor_pose_generation = -1
	_sent_actor_pose_request = false
	_partial_index = -1
	_partial.clear()

func _peer_connected(id: int) -> void:
	peer_id = id
	if role == "guest":
		_send(["hello", PROTOCOL, _key], 0, true)

func _peer_disconnected(id: int) -> void:
	if role != "host" or id != peer_id:
		return
	peer_id = 0
	verified = false
	_input_mask = 0
	_remote_serial = -1
	_fresh = false
	_remote_actor_pose_requested = false
	status_changed.emit("Связь с напарником потеряна")
	remote_lost.emit()

func _process(_delta: float) -> void:
	if role.is_empty():
		return
	if wire.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED:
		wire.poll()
	if wire.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
		close()
		status_changed.emit("Связь с напарником потеряна")
		remote_lost.emit()
		return
	while not role.is_empty() and wire.get_available_packet_count() > 0:
		var source := wire.get_packet_peer()
		var bytes := wire.get_packet()
		if source == peer_id and not bytes.is_empty() and bytes.size() <= MAX_FRAME:
			_receive(bytes)

func _send(message: Array, channel: int, reliable: bool) -> bool:
	if peer_id == 0 or wire.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return false
	var bytes := var_to_bytes(message)
	if bytes.size() > MAX_FRAME:
		return false
	wire.set_target_peer(peer_id)
	wire.set_transfer_channel(channel)
	wire.set_transfer_mode(MultiplayerPeer.TRANSFER_MODE_RELIABLE if reliable else MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED)
	return wire.put_packet(bytes) == OK

func _receive(bytes: PackedByteArray) -> void:
	var value: Variant = bytes_to_var(bytes)
	if not value is Array or value.is_empty():
		return
	var message: Array = value
	if role == "host":
		if message.size() == 3 and message[0] == "hello" and not verified:
			if message[1] != PROTOCOL or message[2] != _key:
				wire.disconnect_peer(peer_id)
				return
			verified = true
			_fresh = true
			_send(["welcome", PROTOCOL], 0, true)
			status_changed.emit("Напарник подключён")
		elif verified and message.size() == 3 and message[0] == "actor_pose":
			if message[1] == generation and message[2] is bool:
				_remote_actor_pose_requested = message[2]
		elif verified and message.size() == 5 and message[0] == "input":
			if message[1] != generation or not message[2] is int or not message[3] is int or not message[4] is Vector2:
				return
			if message[2] > _remote_serial:
				_remote_serial = message[2]
				_input_mask = message[3] & 0xffff
				var look: Vector2 = message[4]
				if look.is_finite():
					remote_look = Vector2(wrapf(look.x, -PI, PI), clampf(look.y, -0.65, 0.65))
				_input_time = Time.get_ticks_msec()
		return
	if message == ["welcome", PROTOCOL]:
		verified = true
		status_changed.emit("Связь установлена")
	elif verified and message.size() == 6 and message[0] == "frame":
		_read_frame(message)
	elif verified and message.size() == 8 and message[0] == "slice":
		_read_slice(message)
	elif verified and message.size() == 5 and message[0] == "audio":
		if message[1] == generation and message[2] is int and message[3] is int and message[4] is PackedByteArray:
			if message[2] > 0 and message[3] >= 8000 and message[3] <= 24000 and message[4].size() == 800:
				remote_audio.emit(generation, message[2], message[3], message[4])

func _read_slice(message: Array) -> void:
	var index: Variant = message[2]
	var part: Variant = message[5]
	var count: Variant = message[6]
	var chunk: Variant = message[7]
	if not index is int or not part is int or not count is int or not chunk is PackedByteArray:
		return
	if count < 1 or count > MAX_CHUNKS or part < 0 or part >= count or chunk.is_empty() or chunk.size() > CHUNK_BYTES:
		return
	if index < _partial_index or index <= _remote_serial:
		return
	if index != _partial_index:
		_partial_index = index
		_partial.clear()
	_partial[part] = chunk
	if _partial.size() != count:
		return
	var joined := PackedByteArray()
	for i in range(count):
		if not _partial.has(i):
			return
		joined.append_array(_partial[i])
	_read_frame(["frame", message[1], index, message[3], message[4], joined])
	_partial.clear()

func _read_frame(message: Array) -> void:
	if not message[1] is int or not message[2] is int or not message[3] is String or not message[5] is PackedByteArray:
		return
	if message[1] < generation or (message[1] == generation and message[2] <= _remote_serial):
		return
	if not _level_re.search(message[3]) or message[4] not in ["RU", "EN"]:
		return
	var compact: PackedByteArray = message[5]
	var raw := compact.decompress_dynamic(MAX_RAW, FileAccess.COMPRESSION_DEFLATE)
	if raw.is_empty():
		return
	var frame: Variant = bytes_to_var(raw)
	if not frame is Dictionary or not frame.get("actors") is Array or frame.actors.size() > 400:
		return
	for actor: Variant in frame.actors:
		if not actor is Dictionary or not actor.get("meshes") is Array or actor.meshes.size() > 250:
			return
	generation = message[1]
	_remote_serial = message[2]
	remote_frame.emit(message[3], message[4], frame)

func remote_mask() -> int:
	return _input_mask if verified and Time.get_ticks_msec() - _input_time <= INPUT_TIMEOUT else 0

func needs_initial_frame() -> bool:
	return role == "host" and verified and _fresh

func latency_ms() -> int:
	if not verified or peer_id == 0:
		return -1
	var connected := wire.get_peer(peer_id)
	if connected == null or connected.get_state() != ENetPacketPeer.STATE_CONNECTED:
		return -1
	return roundi(connected.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME))

func peer_wants_actor_pose() -> bool:
	return role == "host" and verified and _remote_actor_pose_requested


func set_actor_pose_request(enabled: bool) -> void:
	if role != "guest" or not verified or generation < 0:
		return
	if _sent_actor_pose_generation == generation and _sent_actor_pose_request == enabled:
		return
	if _send(["actor_pose", generation, enabled], 0, true):
		_sent_actor_pose_generation = generation
		_sent_actor_pose_request = enabled


func send_input(mask: int, look := Vector2.ZERO) -> void:
	if role == "guest" and verified and generation >= 0:
		serial += 1
		_send(["input", generation, serial, mask & 0xffff, look], 1, false)

func send_audio(index: int, rate: int, pcm: PackedByteArray) -> void:
	if role == "host" and verified and generation >= 0:
		_send(["audio", generation, index, rate, pcm], 3, false)

func publish(level: String, language: String, frame: Dictionary, source_hash: String = "") -> void:
	if role != "host" or not verified or not frame.get("ok", false):
		return
	_frame_index += 1
	var next_generation := int(frame.get("session", {}).get("generation", 0))
	if generation != next_generation:
		generation = next_generation
		_input_mask = 0
		_fresh = true
	if not _fresh and _frame_index % 2 != 0:
		return
	var view := {}
	for key: String in ["ok", "tick", "actors", "camera", "focus", "coop", "world_draw_zones", "texture_links", "overlay", "effects_meshes", "fade_dark", "visual", "bars", "destruction", "bench_seats", "bench_actions", "bench_site", "window_flight"]:
		if frame.has(key):
			view[key] = frame[key]
	if not peer_wants_actor_pose() and view.has("actors"):
		var actors: Array = view.actors
		if actors.any(func(actor: Dictionary) -> bool: return actor.has("actor_model_pose")):
			view.actors = []
			for actor: Dictionary in actors:
				var copy := actor.duplicate()
				copy.erase("actor_model_pose")
				view.actors.append(copy)
	if not source_hash.is_empty():
		view["resource_sha256"] = source_hash
	var script_state: PackedByteArray = frame.get("script_state", PackedByteArray())
	if script_state.size() > 9:
		view["script_state"] = script_state.slice(0, 10)
	var payload := var_to_bytes(view)
	if payload.size() > MAX_RAW:
		return
	var compressed := payload.compress(FileAccess.COMPRESSION_DEFLATE)
	if _fresh:
		_send(["frame", generation, _frame_index, level, language, compressed], 0, true)
	else:
		var count := ceili(float(compressed.size()) / CHUNK_BYTES)
		if count > MAX_CHUNKS:
			return
		for part in range(count):
			var start := part * CHUNK_BYTES
			_send(["slice", generation, _frame_index, level, language, part, count, compressed.slice(start, start + CHUNK_BYTES)], 2, false)
	_fresh = false

