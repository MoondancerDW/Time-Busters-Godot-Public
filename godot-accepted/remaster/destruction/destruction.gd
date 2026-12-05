extends Node3D
## Native rules decide original breakage. Added scenery uses the same presentation
## and the host owns the reward roll, intact props, and collectible state.

const Debris = preload("res://remaster/destruction/debris.gd")
const Rules = preload("res://remaster/destruction/prop_rules.gd")
const DROP_CHANCE := 0.30
const PICKUP_RADIUS := 0.62
const RECENT_EVENTS := 48
const REPLAY_TICKS := 75
const MAX_PROPS := 4096
const MIN_ATTACK_FLAGS := 0x80000

var debris = Debris.new()
var enabled := true
var _level := ""
var _native: Dictionary = {}
var _decor: Dictionary = {}
var _broken: Dictionary = {}
var _drops: Dictionary = {}
var _drop_nodes: Dictionary = {}
var _player_samples: Dictionary = {}
var _events: Array[Dictionary] = []
var _serial := 0
var _last_remote_serial := 0
var _last_tick := -1
var _rng := RandomNumberGenerator.new()
var _pickup_mesh: Node3D

func _ready() -> void:
	debris.name = "RigidDebris"
	add_child(debris)
	_rng.randomize()

func set_world(level: String, terrain: Node3D, surfaces: PackedVector3Array) -> void:
	_level = level
	debris.set_world(terrain)
	if not surfaces.is_empty():
		debris.set_surfaces(surfaces)

func clear() -> void:
	debris.clear()
	_level = ""
	_native.clear()
	_decor.clear()
	_broken.clear()
	_drops.clear()
	_player_samples.clear()
	_events.clear()
	_serial = 0
	_last_remote_serial = 0
	_last_tick = -1
	_sync_drop_visuals()

func set_props(props: Array[Dictionary], active: bool) -> void:
	if enabled != active:
		_native.clear()
		_player_samples.clear()
	enabled = active
	visible = active
	_decor.clear()
	for prop: Dictionary in props:
		var id := int(prop.id)
		_decor[id] = prop
		prop.node.visible = not _broken.has(id)

func step(frame: Dictionary, bridge: RefCounted, gameplay: bool) -> void:
	var tick := int(frame.get("tick", 0))
	if not enabled or _level.is_empty() or tick <= _last_tick:
		return
	var elapsed := clampi(tick - _last_tick, 1, 4)
	_last_tick = tick
	var actors: Array = frame.get("actors", [])
	var players := _update_players(actors, elapsed)
	# Apply contact before creating fragments from this frame's breaks.
	if gameplay:
		for player: Dictionary in players:
			_push_from_player(player)
	_observe_native(actors, players, tick, frame.get("game_data", PackedByteArray()))
	if gameplay:
		for player: Dictionary in players:
			if player.get("striking", false):
				_attack_props(player, tick)
		_collect_drops(players, tick, bridge, frame)
	_sync_drop_visuals()

func _update_players(actors: Array, elapsed: int) -> Array[Dictionary]:
	var players: Array[Dictionary] = []
	var current_samples: Dictionary = {}
	for role in mini(actors.size(), 2):
		var actor: Dictionary = actors[role]
		var feet: Vector3 = actor.get("position", Vector3.INF)
		var debug: Dictionary = actor.get("research_debug", {})
		if not feet.is_finite() or int(debug.get("hp", 1)) <= 0:
			continue
		var uid := int(actor.get("uid", -1))
		var previous: Dictionary = _player_samples.get(uid, {})
		var previous_feet: Vector3 = previous.get("feet", feet)
		var movement := feet - previous_feet
		var velocity := movement * (30.0 / elapsed) if movement.length_squared() < 2.25 else Vector3.ZERO
		var yaw := float(debug.get("yaw", 0)) * TAU / 4096.0
		var facing := Vector3(sin(yaw), 0.0, -cos(yaw))
		var flags := int(debug.get("state_flags_a", 0))
		var striking := bool(actor.get("attack_active", (flags & MIN_ATTACK_FLAGS) != 0))
		var current := {"feet": feet, "striking": striking, "state": int(actor.get("state", -1)),
			"anim": int(actor.get("anim", -1)), "anim_frame": int(actor.get("anim_frame", -1)),
			"state_ticks": int(debug.get("state_ticks", -1))}
		current_samples[uid] = current
		players.append({"role": role, "feet": feet, "velocity": velocity, "facing": facing,
			"striking": striking, "debris_strike": striking and _starts_strike(current, previous, elapsed),
			"contact_attack": bool(actor.get("attack_contact", (flags & 0x1000000) != 0)),
			"point": actor.get("attack_point", feet + Vector3.UP * 0.27 + facing * 0.45)})
	_player_samples = current_samples
	return players

func _starts_strike(current: Dictionary, previous: Dictionary, elapsed: int) -> bool:
	if not previous.get("striking", false):
		return true
	if current.state != previous.state and current.anim >= 0 and current.anim != previous.anim:
		return true
	# Remote samples can miss the release between two uses of the same strike.
	# Require a native state clock reset as well as an animation rewind.
	return current.state == previous.state and current.anim == previous.anim and current.anim >= 0 \
		and current.anim_frame >= 0 and current.anim_frame < previous.anim_frame \
		and current.state_ticks >= 0 and current.state_ticks <= elapsed and current.state_ticks < previous.state_ticks

func _push_from_player(player: Dictionary) -> void:
	debris.push_from_actor(player.feet, player.velocity, player.debris_strike, player.facing)

func _observe_native(actors: Array, players: Array[Dictionary], tick: int,
		game_data: PackedByteArray) -> void:
	var seen: Dictionary = {}
	for actor: Dictionary in actors:
		var profile := Rules.native_profile(_level, actor)
		if profile.is_empty():
			continue
		var id := int(actor.uid)
		seen[id] = true
		var state := int(actor.get("state", -1))
		var previous: Dictionary = _native.get(id, {})
		var terminal: bool = state in profile.fracture \
			or (int(actor.get("research_debug", {}).get("f20", 0)) & 0x2000) != 0
		if terminal:
			if not previous.is_empty() and not previous.broken:
				if not Rules.native_progress_removed(profile, game_data):
					_emit_native(previous, players, tick)
				previous.broken = true
			continue
		if state not in profile.intact:
			continue
		var position: Vector3 = actor.get("position", Vector3.INF)
		if not position.is_finite():
			continue
		if previous.is_empty() or previous.broken:
			if bool(actor.get("visible", false)) and not actor.get("meshes", []).is_empty():
				var box := _native_bounds(actor.meshes, position)
				_native[id] = {"offset": box.get_center() - position, "size": box.size, "kind": profile.kind,
					"position": position, "broken": false, "profile": profile}
		else:
			previous.position = position
		var tracked: Dictionary = _native.get(id, {})
		if not tracked.is_empty():
			tracked.yaw = float(actor.get("research_debug", {}).get("yaw", 0)) * TAU / 4096.0
	for id: int in _native.keys():
		if seen.has(id):
			continue
		var vanished: Dictionary = _native[id]
		if not vanished.broken and vanished.profile.get("shatter_on_removal", false) \
				and not Rules.native_progress_removed(vanished.profile, game_data):
			_emit_native(vanished, players, tick)
		_native.erase(id)

func _native_bounds(meshes: Array, position: Vector3) -> AABB:
	var bounds := AABB(position + Vector3(-0.15, 0.0, -0.15), Vector3(0.3, 0.3, 0.3))
	var first := true
	for info: Dictionary in meshes:
		for point: Vector3 in info.get("vertices", PackedVector3Array()):
			if not point.is_finite():
				continue
			if first:
				bounds = AABB(point, Vector3.ZERO)
				first = false
			else:
				bounds = bounds.expand(point)
	return AABB(bounds.position, bounds.size.clamp(Vector3.ONE * 0.1, Vector3.ONE * 3.0))

func _emit_native(prop: Dictionary, players: Array[Dictionary], tick: int) -> void:
	var center: Vector3 = prop.position + prop.offset
	var motion := Vector3.ZERO
	var best := 4.0
	for player: Dictionary in players:
		var distance := center.distance_squared_to(player.feet)
		if distance < best:
			best = distance
			motion = (center - player.feet).normalized() * 2.0 + player.velocity * 0.28
	_emit(center, prop.size, prop.kind, motion, float(prop.get("yaw", 0.0)), Color.TRANSPARENT, tick)

func _attack_props(player: Dictionary, tick: int) -> void:
	var point: Vector3 = player.point
	var origin: Vector3 = player.feet + Vector3.UP * 0.24
	var facing: Vector3 = player.facing
	for id: int in _decor:
		if _broken.has(id):
			continue
		var prop: Dictionary = _decor[id]
		var target: Vector3 = prop.position
		var offset := target - origin
		var radius: float = 0.5 * maxf(prop.size.x, prop.size.z)
		if absf(offset.y) > 0.6 or offset.length_squared() > pow(1.1 + radius, 2.0):
			continue
		var has_probe := point.distance_squared_to(player.feet) > 0.01
		var at_probe := has_probe and point.distance_to(target) <= 0.23 + 0.5 * Vector3(prop.size).length()
		var radial: bool = player.contact_attack and offset.length() <= 0.52 + radius
		var forward_hit := facing.dot(offset.normalized()) > 0.5 and offset.length() <= 0.72 + radius
		if not (at_probe or radial or forward_hit):
			continue
		if not debris.world_contact(origin, target).is_empty():
			continue
		var impulse := offset.normalized() * 2.8 + Vector3(player.velocity) * 0.30
		_break_decor(id, prop, impulse, tick)

func _break_decor(id: int, prop: Dictionary, impulse: Vector3, tick: int) -> void:
	_broken[id] = true
	prop.node.hide()
	_emit(prop.position, prop.size, prop.kind, impulse, prop.yaw, prop.tint, tick)
	if _rng.randf() < DROP_CHANCE:
		var center: Vector3 = prop.position
		var hit: Dictionary = debris.world_contact(center + Vector3.UP * 0.08, center + Vector3.DOWN * 3.0)
		var ground: Vector3 = hit.get("position", center - Vector3.UP * float(prop.size.y) * 0.5)
		_drops[id] = {"position": ground + Vector3.UP * 0.20, "tick": tick}

func _collect_drops(players: Array[Dictionary], tick: int, bridge: RefCounted, frame: Dictionary) -> void:
	if bridge == null or not bridge.has_method("collect_bonus_carrot"):
		return
	for id: int in _drops.keys():
		var drop: Dictionary = _drops[id]
		if tick < int(drop.tick) + 10:
			continue
		for player: Dictionary in players:
			if Vector3(player.feet).distance_squared_to(drop.position) > PICKUP_RADIUS * PICKUP_RADIUS:
				continue
			var outcome: Dictionary = bridge.call("collect_bonus_carrot", id, drop.position, player.role)
			if bool(outcome.get("ok", false)):
				frame["game_data"] = outcome.game_data
				frame["hud"] = outcome.hud
				_drops.erase(id)
				break

func _emit(center: Vector3, size: Vector3, kind: String, impact: Vector3, yaw: float, tint: Color, tick: int) -> void:
	_serial += 1
	var event := {"id": _serial, "tick": tick, "position": center, "size": size,
		"impact": impact.limit_length(16.0), "kind": kind, "yaw": yaw, "tint": tint}
	_events.append(event)
	if _events.size() > RECENT_EVENTS:
		_events.pop_front()
	_spawn(event)

func _spawn(event: Dictionary) -> void:
	debris.spawn(event.position, event.size, event.kind, event.impact,
		Basis(Vector3.UP, float(event.yaw)), int(event.id), event.tint)

func snapshot() -> Dictionary:
	if _broken.is_empty() and _events.is_empty() and _drops.is_empty():
		return {}
	var drops := {}
	for id: int in _drops:
		drops[id] = _drops[id].position
	var events: Array[Dictionary] = []
	for event: Dictionary in _events:
		if int(event.tick) >= _last_tick - REPLAY_TICKS:
			events.append(event)
	return {"broken": PackedInt32Array(_broken.keys()), "drops": drops, "events": events}

func apply_remote(state: Dictionary, tick: int, actors: Array) -> void:
	if state.is_empty() or not enabled:
		return
	var broken: Variant = state.get("broken")
	var drops: Variant = state.get("drops")
	var events: Variant = state.get("events")
	if not broken is PackedInt32Array or broken.size() > MAX_PROPS or not drops is Dictionary or drops.size() > MAX_PROPS or not events is Array or events.size() > RECENT_EVENTS:
		return
	for id: int in broken:
		if _decor.has(id):
			_broken[id] = true
			_decor[id].node.hide()
	_drops.clear()
	for id: Variant in drops:
		if id is int and _broken.has(id) and drops[id] is Vector3 and Vector3(drops[id]).is_finite():
			_drops[id] = {"position": drops[id], "tick": tick}
	if tick > _last_tick:
		var elapsed := clampi(tick - _last_tick, 1, 4)
		_last_tick = tick
		for player: Dictionary in _update_players(actors, elapsed):
			_push_from_player(player)
	for event: Variant in events:
		if not event is Dictionary or not _valid_event(event, tick):
			continue
		_last_remote_serial = int(event.id)
		_spawn(event)
	_sync_drop_visuals()

func _valid_event(event: Dictionary, tick: int) -> bool:
	return event.get("id") is int and event.id > _last_remote_serial \
		and event.get("tick") is int and event.tick >= tick - REPLAY_TICKS and event.tick <= tick \
		and event.get("position") is Vector3 and Vector3(event.position).is_finite() \
		and event.get("size") is Vector3 and Vector3(event.size).is_finite() \
		and event.get("impact") is Vector3 and Vector3(event.impact).is_finite() \
		and event.get("kind") in ["wood", "ceramic", "stone"] \
		and event.get("yaw") is float and is_finite(event.yaw) and event.get("tint") is Color

func _sync_drop_visuals() -> void:
	for id: int in _drop_nodes.keys():
		if not _drops.has(id):
			var collected: Node3D = _drop_nodes[id]
			remove_child(collected)
			collected.queue_free()
			_drop_nodes.erase(id)
	for id: int in _drops:
		if _drop_nodes.has(id):
			continue
		if _pickup_mesh == null:
			_pickup_mesh = _make_carrot()
		var pickup: Node3D = _pickup_mesh.duplicate()
		pickup.name = "BonusCarrot_%d" % id
		add_child(pickup)
		pickup.position = _drops[id].position
		_drop_nodes[id] = pickup

func _exit_tree() -> void:
	if is_instance_valid(_pickup_mesh):
		_pickup_mesh.free()

func _process(_delta: float) -> void:
	if not enabled or _drop_nodes.is_empty():
		return
	var time := float(Time.get_ticks_msec()) * 0.001
	for id: int in _drop_nodes:
		var node: Node3D = _drop_nodes[id]
		var base: Vector3 = _drops[id].position
		node.position.y = base.y + 0.032 * sin(time * 4.0 + id)
		node.rotation.y = time * 1.7 + id

func _make_carrot() -> Node3D:
	var model := Node3D.new()
	var root := Node3D.new()
	root.rotation.z = -0.26
	model.add_child(root)
	_carrot_part(root, 0.065, 0.012, 0.22, Vector3.ZERO, Color("#f08c32"), 0.0)
	for index in range(3):
		var angle := -0.48 + float(index) * 0.48
		_carrot_part(root, 0.010, 0.019, 0.11, Vector3(angle * 0.046, 0.139, 0.0),
			Color("#69ad36").darkened(index * 0.075), angle)
	return model

func _carrot_part(parent: Node3D, top: float, bottom: float, height: float, at: Vector3, tint: Color, lean: float) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 7
	mesh.rings = 1
	var shader := StandardMaterial3D.new()
	shader.albedo_color = tint
	shader.roughness = 0.9
	shader.emission_enabled = true
	shader.emission = tint
	shader.emission_energy_multiplier = 0.25
	mesh.material = shader
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = at
	instance.rotation.z = lean
	parent.add_child(instance)

