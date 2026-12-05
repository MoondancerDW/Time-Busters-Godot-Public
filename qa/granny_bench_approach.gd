extends RefCounted
## Walk the original garden route from the cottage to the front of the bench.
const Route := [Vector2(16.00,-7.93),Vector2(16.32,-8.57),Vector2(16.98,-9.07),
	Vector2(17.40,-9.78),Vector2(18.03,-9.84)]
const GARDEN_START := 145

static func skip_dialogue_at(i: int) -> bool:
	return i < 253 and i % 24 == 1

static func toward(frame: Dictionary, role: int, goal: Vector2) -> int:
	var p: Vector3 = frame.actors[role].position
	var delta := goal - Vector2(p.x,p.z)
	var heading: Vector3 = frame.camera.look - frame.camera.eye
	var forward := Vector2(heading.x,heading.z)
	var along := delta.dot(forward)
	var side := -delta.cross(forward)
	var pad := 0
	if absf(along) > .414*absf(side): pad |= 0x1000 if along > 0 else 0x4000
	if absf(side) > .414*absf(along): pad |= 0x2000 if side > 0 else 0x8000
	return pad

static func walk(game: Node, together: bool, demo: bool = false) -> Dictionary:
	var frame: Dictionary = game.last_frame
	var held := [0,0]
	var next := [0,0]
	var tape: Array = []
	var goals: Array = []
	for role in 2:
		var route := Route.duplicate()
		route.append(Vector2(18.78 if role == 0 else 19.12, -8.89))
		goals.append(route)
	for i in 940:
		for role in (2 if together else 1):
			var path: Array = goals[role]
			held[role] = toward(frame,role,path[next[role]]) if i >= GARDEN_START and next[role] < path.size() else 0
		if skip_dialogue_at(i):
			game.request_speech_skip()
			held[0] |= 0x40
		if tape.is_empty() or tape[-1][1] != held[0] or tape[-1][2] != held[1]:
			tape.append([1, held[0], held[1]])
		else:
			tape[-1][0] += 1
		frame = game.advance_frame(held[0],held[1]) if demo else game.bridge.call("step",held[0],held[1])
		if not frame.get("ok") or frame.level != "GRANNY":
			break
		if i < GARDEN_START: continue
		for role in (2 if together else 1):
			if next[role] == goals[role].size(): continue
			var point: Vector3 = frame.actors[role].position
			if Vector2(point.x,point.z).distance_to(goals[role][next[role]]) < .15:
				next[role] += 1
		if next[0] == goals[0].size() and (not together or next[1] == goals[1].size()):
			break
	if not demo:
		game.last_frame = frame
		game._present(frame)
	return {"tape":tape, "arrived":next, "tick":frame.tick,"positions":[str(frame.actors[0].position),str(frame.actors[1].position)]}
