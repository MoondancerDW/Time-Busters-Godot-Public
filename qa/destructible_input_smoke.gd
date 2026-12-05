extends SceneTree
const Game = preload("res://reference/main.tscn")
const Props = preload("res://remaster/destruction/destruction.gd")

var game
var evidence := {}
var failure := ""

func _initialize() -> void:
	run.call_deferred()

func _check(condition: bool, message: String) -> bool:
	if not condition and failure.is_empty():
		failure = message
	return condition

func _warmup() -> void:
	for tick in range(450):
		game.advance_frame(0x40 if tick % 33 == 19 else 0, 0)
		if tick % 120 == 0:
			await process_frame

func _steer(delta: Vector3, frame: Dictionary) -> int:
	var raw_eye: PackedInt32Array = frame.camera.raw_eye
	var raw_look: PackedInt32Array = frame.camera.raw_look
	var view := Vector2(raw_look[0]-raw_eye[0], raw_look[2]-raw_eye[2])
	var direction := Vector2(delta.x, -delta.z)
	var along := direction.dot(view)
	var cross := direction.cross(view)
	var buttons := 0
	if absf(cross) > absf(along) * 0.414:
		buttons |= 0x2000 if cross > 0 else 0x8000
	if absf(along) > absf(cross) * 0.414:
		buttons |= 0x1000 if along > 0 else 0x4000
	return buttons

func _seed_for_drop() -> int:
	var rng := RandomNumberGenerator.new()
	for seed_value in range(1000):
		rng.seed = seed_value
		if rng.randf() >= Props.DROP_CHANCE:
			continue
		var later_rejected := true
		for _roll in range(7):
			later_rejected = (rng.randf() >= Props.DROP_CHANCE) and later_rejected
		if later_rejected:
			return seed_value
	return -1

func _rigid_count() -> int:
	var count := 0
	for child: Node in game.remaster_destruction.debris.get_children():
		if child is RigidBody3D:
			count += 1
	return count

func _play() -> void:
	if not _check(game.start_level("VICA01", "RU"), "VICA01 loading failed"):
		return
	if not _check(game.bridge.has_method("collect_bonus_carrot"), "wrong native module"):
		return
	await _warmup()
	var props: Array[Dictionary] = game.remaster_scenery.breakable_props()
	if not _check(props.size() == 9, "expected actual scenic barrels"):
		return
	var start: Dictionary = game.last_frame
	var start_gd: PackedByteArray = start.game_data
	var start_wallet := start_gd.decode_u16(0x58)
	var passed_tick := -1
	var seen_attack := []
	var player_positions := []
	var prop: Dictionary = props[6]
	var target: Vector3 = prop.position
	var radius_guess := 0.55
	game.remaster_destruction._rng.seed = _seed_for_drop()
	for tick in range(450):
		var frame: Dictionary = game.last_frame
		var actor: Dictionary = frame.actors[int(frame.focus)]
		var relative := target - Vector3(actor.position)
		var attack_now := relative.length() < radius_guess or tick < 24
		var pad := 0
		if attack_now:
			pad = 0x80 if tick % 23 < 13 else 0
		elif relative.length() > 0.39:
			pad = _steer(relative, frame)
		var next: Dictionary = game.advance_frame(pad, 0)
		if not next.get("ok", false):
			failure = "native move failed"
			return
		if next.actors[0].get("attack_active", false) and seen_attack.size() < 14:
			seen_attack.append([next.tick, next.actors[0].state, next.actors[0].attack_point, next.actors[0].attack_contact])
		if tick % 20 == 0:
			player_positions.append([next.tick, next.actors[0].position, next.actors[0].state, int(next.actors[0].research_debug.yaw)])
			await process_frame
		var snapshot: Dictionary = game.remaster_destruction.snapshot()
		if not snapshot.get("broken", PackedInt32Array()).is_empty():
			evidence.break_tick = next.tick
			evidence.break_state = snapshot
			evidence.rigid_count = _rigid_count()
			evidence.attack_transitions = seen_attack
			evidence.progress = player_positions
			passed_tick = next.tick
			break
	evidence.attack_transitions = seen_attack
	evidence.progress = player_positions
	if not _check(passed_tick > 0 and int(evidence.get("rigid_count", 0)) > 0, "normal input did not create barrel fragments"):
		return
	var state: Dictionary = evidence.break_state
	var drop: Dictionary = state.drops
	if not _check(drop.size() == 1, "the seeded 30-percent branch did not drop a carrot"):
		return
	var bonus_id: int = drop.keys()[0]
	evidence.id = bonus_id
	var pickup: Vector3 = drop[bonus_id]
	var collected := false
	for tick in range(240):
		var frame: Dictionary = game.last_frame
		var role := int(frame.focus)
		var actor: Dictionary = frame.actors[role]
		var relative := pickup - Vector3(actor.position)
		var pad := _steer(relative, frame) if relative.length() > 0.48 else 0
		var next: Dictionary = game.advance_frame(pad, 0)
		var gd: PackedByteArray = next.game_data
		if gd.decode_u16(0x58) == start_wallet + 1:
			evidence.collect_tick = next.tick
			evidence.wallet = [start_wallet,gd.decode_u16(0x58)]
			evidence.drop_removed = not game.remaster_destruction.snapshot().drops.has(bonus_id)
			collected = true
			break
		if tick % 30 == 0:
			await process_frame
	if not _check(collected and evidence.get("drop_removed", false), "native wallet did not reflect picking up the carrot"):
		return
	var duplicate: Dictionary = game.bridge.call("collect_bonus_carrot", bonus_id, pickup, game.last_frame.focus)
	if not _check(not duplicate.get("ok", false), "one carrot ID can be awarded twice in the same world"):
		return
	var wallet_trace := []
	var wallet_now := start_wallet + 1
	for _tick in range(30):
		var next: Dictionary = game.advance_frame(0,0)
		var progress: PackedByteArray = next.game_data
		if progress.decode_u16(0x58) != wallet_now:
			wallet_now = progress.decode_u16(0x58)
			wallet_trace.append([next.tick, wallet_now, game.remaster_destruction.snapshot()])
	evidence.followup_wallet_updates = wallet_trace
	var data: PackedByteArray = game.last_frame.game_data
	var wallet_before_reload := data.decode_u16(0x58)
	if not _check(not game.remaster_destruction.snapshot().drops.has(bonus_id), "bonus respawned before reload"):
		return
	var request: Dictionary = game.bridge.call("request_reload")
	if not _check(request.get("ok", false), "normal reload command was refused"):
		return
	var generation := int(game.last_frame.get("session",{}).get("generation",-1))
	for tick in range(320):
		var frame: Dictionary = game.advance_frame(0,0)
		if int(frame.get("session", {}).get("generation", -1)) > generation:
			break
		if tick % 50 == 0:
			await process_frame
	var recreated: Array[Dictionary] = game.remaster_scenery.breakable_props()
	data = game.last_frame.game_data
	evidence.reload = {"level": game.last_frame.level, "generation": game.last_frame.session.generation,
		"props": recreated.size(), "bodies": _rigid_count(), "visible": recreated[bonus_id-1].node.visible, "wallet": data.decode_u16(0x58)}
	_check(int(evidence.reload.generation) > generation and evidence.reload.visible and evidence.reload.bodies == 0 and
		evidence.reload.wallet == wallet_before_reload, "reload did not restore the barrel and retain wallet")

func run() -> void:
	var destination := OS.get_environment("TB_BREAKABLE_RECEIPT")
	game = Game.instantiate()
	game.auto_start = false
	game.automatic_simulation = false
	game.native_audio_enabled = false
	root.add_child(game)
	await _play()
	evidence["passed"] = failure.is_empty()
	evidence["error"] = failure
	evidence["feature"] = "one authored input route, 30-percent bonus, and native reload"
	var report := FileAccess.open(destination, FileAccess.WRITE)
	if report != null:
		report.store_string(JSON.stringify(evidence, "\t"))
		report.close()
	print(JSON.stringify(evidence))
	game.free()
	await process_frame
	quit(0 if failure.is_empty() else 1)

