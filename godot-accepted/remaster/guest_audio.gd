extends Node
## Carries the host's in-game mix. The guest applies its own master volume.
const BUS_NAME := "TimeBusters Session Mix"
const SOURCES := ["TimeBusters SFX", "TimeBusters Music", "TimeBusters Speech"]
const BLOCK_FRAMES := 200
const MAX_QUEUE := 24
const START_BLOCKS := 8
const RECEIVE_TIMEOUT_MS := 650

var _link: Node
var _enabled := false
var _capture: AudioEffectCapture
var _bus := -1
var _original_sends: Dictionary[String, String] = {}
var _factor := 2
var _rate := 24000
var _serial := 0
var _generation := -1
var _last_serial := -1
var _received_at := 0
var _player: AudioStreamPlayer
var _playback: AudioStreamGeneratorPlayback
var _queue: Array[PackedByteArray] = []
var blocks_sent := 0
var blocks_played := 0
var peak_played := 0.0


func attach(link: Node, enabled: bool) -> void:
	_link = link
	_enabled = enabled
	_link.remote_audio.connect(_receive)
	_player = AudioStreamPlayer.new()
	add_child(_player)


func _process(_delta: float) -> void:
	if not _enabled or _link == null:
		return
	if _link.role == "host" and _link.verified and _link.generation >= 0:
		_stop_playback()
		if _capture == null:
			_begin_capture()
		_send_mix()
	elif _link.role == "guest" and _link.verified:
		_stop_capture()
		if _generation != _link.generation or Time.get_ticks_msec() - _received_at > RECEIVE_TIMEOUT_MS:
			_stop_playback()
		_service_playback()
	else:
		_stop_capture()
		_stop_playback()


func _exit_tree() -> void:
	_stop_capture()
	if is_instance_valid(_player):
		_stop_playback()


func _begin_capture() -> void:
	_bus = AudioServer.get_bus_index(BUS_NAME)
	if _bus < 0:
		# Godot audio buses send only toward earlier buses.
		AudioServer.add_bus(1)
		_bus = 1
		AudioServer.set_bus_name(_bus, BUS_NAME)
		AudioServer.set_bus_send(_bus, "Master")
	_capture = AudioEffectCapture.new()
	_capture.buffer_length = 0.25
	AudioServer.add_bus_effect(_bus, _capture)
	for name: String in SOURCES:
		var source := AudioServer.get_bus_index(name)
		if source >= 0:
			_original_sends[name] = AudioServer.get_bus_send(source)
			AudioServer.set_bus_send(source, BUS_NAME)
	var mix_rate := AudioServer.get_mix_rate()
	_factor = maxi(2, ceili(mix_rate / 24000.0))
	_rate = roundi(mix_rate / _factor)
	_serial = 0


func _stop_capture() -> void:
	if _capture == null:
		return
	for name: String in _original_sends:
		var index := AudioServer.get_bus_index(name)
		if index >= 0 and AudioServer.get_bus_send(index) == BUS_NAME:
			AudioServer.set_bus_send(index, _original_sends[name])
	_original_sends.clear()
	if _bus >= 0 and _bus < AudioServer.bus_count:
		for index in range(AudioServer.get_bus_effect_count(_bus)):
			if AudioServer.get_bus_effect(_bus, index) == _capture:
				AudioServer.remove_bus_effect(_bus, index)
				break
	_capture = null


func _send_mix() -> void:
	var count := BLOCK_FRAMES * _factor
	var ready := _capture.get_frames_available()
	if ready > count * 15:
		_capture.get_buffer(ready - count * 8)
		ready = count * 8
	for _block in range(mini(6, ready / count)):
		var samples := _capture.get_buffer(count)
		if samples.size() != count:
			break
		var pcm := PackedByteArray()
		pcm.resize(BLOCK_FRAMES * 4)
		for index in range(BLOCK_FRAMES):
			var mixed := Vector2.ZERO
			for sub in range(_factor):
				mixed += samples[index * _factor + sub]
			mixed *= 32767.0 / float(_factor)
			pcm.encode_s16(index * 4, clampi(roundi(mixed.x), -32768, 32767))
			pcm.encode_s16(index * 4 + 2, clampi(roundi(mixed.y), -32768, 32767))
		_serial += 1
		_link.send_audio(_serial, _rate, pcm)
		blocks_sent += 1


func _receive(generation: int, serial: int, rate: int, pcm: PackedByteArray) -> void:
	if not _enabled:
		return
	if generation != _generation or rate != _rate:
		_stop_playback()
		_generation = generation
		_rate = rate
	if serial <= _last_serial:
		return
	_last_serial = serial
	_received_at = Time.get_ticks_msec()
	if _queue.size() >= MAX_QUEUE:
		_queue.pop_front()
	_queue.append(pcm)


func _service_playback() -> void:
	if _playback == null:
		if _queue.size() < START_BLOCKS:
			return
		var stream := AudioStreamGenerator.new()
		stream.mix_rate_mode = AudioStreamGenerator.MIX_RATE_CUSTOM
		stream.mix_rate = _rate
		stream.buffer_length = 0.2
		_player.stream = stream
		_player.play()
		_playback = _player.get_stream_playback() as AudioStreamGeneratorPlayback
		if _playback == null:
			return
		_playback.set_meta(&"_tb_session_audio_stream", stream)
	for _block in range(mini(10, _queue.size())):
		if _playback.get_frames_available() < BLOCK_FRAMES:
			break
		var pcm: PackedByteArray = _queue.pop_front()
		var samples := PackedVector2Array()
		samples.resize(BLOCK_FRAMES)
		for index in range(BLOCK_FRAMES):
			samples[index] = Vector2(pcm.decode_s16(index * 4), pcm.decode_s16(index * 4 + 2)) / 32768.0
		if _playback.push_buffer(samples):
			blocks_played += 1
			for sample: Vector2 in samples:
				peak_played = maxf(peak_played, maxf(absf(sample.x), absf(sample.y)))


func _stop_playback() -> void:
	if _playback != null:
		_player.stop()
		_player.stream = null
		_playback = null
	_queue.clear()
	_generation = -1
	_last_serial = -1
