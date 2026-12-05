extends RefCounted
## Produces an actual audio-bus signal without changing gameplay or source assets.

const MIX_RATE := 22050
const DURATION_SECONDS := 2
const TONE_HZ := 440.0


static func play_on_host(parent: Node) -> bool:
	if AudioServer.get_bus_index("TimeBusters SFX") < 0:
		return false
	var frames := MIX_RATE * DURATION_SECONDS
	var samples := PackedByteArray()
	samples.resize(frames * 2)
	for index: int in range(frames):
		var envelope := minf(1.0, float(mini(index, frames - 1 - index)) / 512.0)
		var tone := sin(TAU * float(index) * TONE_HZ / MIX_RATE) * envelope
		samples.encode_s16(index * 2, roundi(tone * 12000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = MIX_RATE
	stream.data = samples
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = "TimeBusters SFX"
	parent.add_child(player)
	player.finished.connect(player.queue_free, CONNECT_ONE_SHOT)
	player.play()
	return player.playing
