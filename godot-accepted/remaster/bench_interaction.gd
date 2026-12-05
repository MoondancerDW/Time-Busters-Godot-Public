extends RefCounted
## Host-owned contextual rest point. Occupants are native entity UIDs, input edges belong to controllers.
const Bench := preload("res://remaster/visuals/granny_garden_seating.gd")
const Pose := preload("res://remaster/visuals/bench_seated_pose.gd")
const USE := 0x20 # The remappable contextual action (Circle).
const PAUSE := 0x800
const REACH := .65

var station: MeshInstance3D
var occupants: Dictionary = {} # uid -> seat slot
var _down := [false, false]
var _consumed := [false, false]
var _feet := {}

func clear() -> void:
	station = null
	occupants.clear()
	_feet.clear()
	_down = [false, false]
	_consumed = [false, false]

func configure(next_station: MeshInstance3D) -> void:
	if is_instance_valid(station) and station == next_station:
		return
	if not is_instance_valid(station) and next_station == null and occupants.is_empty():
		return
	clear()
	station = next_station

func release_controller(frame: Dictionary, controller: int) -> void:
	for role in mini(2, frame.get("actors", []).size()):
		var actor: Dictionary = frame.actors[role]
		if int(actor.get("control_pad", role)) == controller:
			occupants.erase(int(actor.uid))
	_down[controller] = false
	_consumed[controller] = false

func _roles(frame: Dictionary) -> Array:
	if frame.get("coop", false):
		return [0,1]
	return [int(frame.get("focus", 0))]

func _slot_for(actor: Dictionary) -> int:
	if not _eligible(actor):
		return -1
	var point := station.to_local(actor.position)
	# Only the garden and ends of the bench are reachable. A player on the other side of the house cannot sit.
	if point.z < -.12 or absf(point.y) > .22:
		return -1
	var closest := REACH * REACH
	var result := -1
	for slot in 2:
		if slot in occupants.values():
			continue
		var anchor := Bench.seat_anchor(slot)
		var delta := Vector2(point.x - anchor.x, point.z - anchor.z)
		if delta.length_squared() < closest:
			result = slot
			closest = delta.length_squared()
	return result

func _eligible(actor: Dictionary) -> bool:
	var body: Dictionary = actor.get("research_debug", {})
	return actor.get("player", false) and actor.get("visible", false) and body.get("hp", 0) > 0 and body.get("parent", -1) < 0 and body.get("ground_poly", -1) >= 0 and (int(body.get("f20",0)) & 2) != 0 and int(body.get("damage_in", 0)) == 0

func _foot(slot: int) -> Vector3:
	var point := Bench.seat_anchor(slot)
	point.y = Bench.stand_anchor(slot).y
	return station.to_global(point)

func _can_interact(frame: Dictionary) -> bool:
	var state: PackedByteArray = frame.get("script_state", PackedByteArray())
	var session: Dictionary = frame.get("session", {})
	return (state.size() <= 9 or state[9] == 0) and absf(float(frame.get("bars",0))) < .5 and not session.get("transition_pending", false) and not frame.get("restart", false)

func prepare(frame: Dictionary, p1: int, p2: int, input_allowed: bool) -> Dictionary:
	var pads := [p1,p2]
	_feet.clear()
	if not is_instance_valid(station) or frame.get("actors", []).size() < 2:
		return {}
	var roles := _roles(frame)
	var interactive := input_allowed and _can_interact(frame)
	for role: int in roles:
		var actor: Dictionary = frame.actors[role]
		var uid := int(actor.uid)
		var pad := clampi(int(actor.get("control_pad",role)),0,1) if roles.size() == 2 else 0
		var pressed := (int(pads[pad]) & USE) != 0
		var edge: bool = pressed and not _down[pad]
		_down[pad] = pressed
		if not pressed:
			_consumed[pad] = false
		if interactive and edge:
			if occupants.has(uid):
				var slot := int(occupants[uid])
				occupants.erase(uid)
				_feet[uid] = station.to_global(Bench.stand_anchor(slot))
				_consumed[pad] = true
			else:
				var slot := _slot_for(actor)
				if slot >= 0:
					occupants[uid] = slot
					_consumed[pad] = true
		if occupants.has(uid):
			_feet[uid] = _foot(occupants[uid])
			pads[pad] = int(pads[pad]) & PAUSE if interactive else pads[pad]
		elif _consumed[pad]:
			pads[pad] = int(pads[pad]) & ~USE
	return {"first":pads[0],"second":pads[1],"feet":_feet} if not _feet.is_empty() or p1 != pads[0] or p2 != pads[1] else {}

func finish(frame: Dictionary) -> void:
	if not is_instance_valid(station) or frame.get("actors", []).size() < 2:
		return
	frame["bench_site"] = {"placement":station.transform,"zone":station.get_meta("dressing_zone", -1)}
	var actions := {}
	var roles := _roles(frame)
	var active := {}
	for role: int in roles:
		var actor: Dictionary = frame.actors[role]
		var uid := int(actor.uid)
		if occupants.has(uid):
			var slot := int(occupants[uid])
			var current: Vector3 = actor.position
			var body: Dictionary = actor.get("research_debug", {})
			# Scripted exits, deaths, changes of actor, and a forced displacement always win over a seat.
			if current.distance_squared_to(_foot(slot)) > .0225 or body.get("hp", 0) <= 0 or body.get("parent", -1) >= 0 or int(body.get("damage_in",0)) != 0 or frame.get("session",{}).get("transition_pending",false):
				occupants.erase(uid)
			else:
				var anchor := station.to_global(Bench.seat_anchor(slot))
				frame.actors[role] = Pose.apply(actor, anchor, station.global_basis.z.normalized(),role)
				active[uid] = slot
		if _can_interact(frame):
			if occupants.has(uid):
				actions[role] = "stand"
			elif _slot_for(actor) >= 0:
				actions[role] = "sit"
	occupants = active
	if not active.is_empty():
		frame["bench_seats"] = active.duplicate()
	if not actions.is_empty():
		frame["bench_actions"] = actions
