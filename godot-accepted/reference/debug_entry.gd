extends RefCounted
## A raw debug launch lacks the portal context of a campaign transition.

static func settle(bridge: Object, faces: PackedVector3Array, consume_audio: Callable) -> bool:
	if faces.is_empty():
		return true
	var bounds := Rect2(Vector2(faces[0].x, faces[0].z), Vector2.ZERO)
	for point in faces:
		bounds = bounds.expand(Vector2(point.x, point.z))
	bounds = bounds.grow(0.02)
	var frame: Dictionary = bridge.call("get_frame")
	if _players_inside(frame, bounds) != 0:
		return true

	# The original script can recover a party placed outside the room on a raw load.
	# Let it supply the entry before presenting the first playable frame.
	var level: String = frame.level
	for tick in 120:
		frame = bridge.call("step", 0, 0)
		consume_audio.call(frame.get("audio_output", []))
		if not frame.get("ok", false) or frame.get("level", "") != level:
			return false
		if _players_inside(frame, bounds) == 2:
			return true
	return false

static func _players_inside(frame: Dictionary, bounds: Rect2) -> int:
	var players := 0
	var inside := 0
	for actor: Dictionary in frame.get("actors", []):
		if not actor.get("player", false):
			continue
		var point: Vector3 = actor.position
		players += 1
		if bounds.has_point(Vector2(point.x, point.z)):
			inside += 1
	return inside if players == 2 else -1
