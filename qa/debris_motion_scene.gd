extends SceneTree
const Game = preload("res://reference/main.tscn")
var game
var tracked := {}
var samples := []
var leaps := []
var watches := {}

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	game = Game.instantiate()
	game.auto_start = false
	game.automatic_simulation = false
	game.native_audio_enabled = false
	root.add_child(game)
	if not game.start_level("VICA01", "RU"):
		quit(2)
		return
	for tick in range(450):
		game.advance_frame(0x40 if tick % 33 == 19 else 0, 0)
		if tick % 100 == 0:
			await process_frame
	game.remaster_destruction._rng.seed = 0
	var bodies: Node = game.remaster_destruction.debris
	for sample in range(135):
		await physics_frame
		var pad := 0x80 if sample < 25 and sample % 23 < 13 else 0
		var frame: Dictionary = game.advance_frame(pad, 0)
		var physics := Engine.get_physics_frames()
		var bodies_now := []
		for node: Node in bodies.get_children():
			if not node is RigidBody3D:
				continue
			var body := node as RigidBody3D
			var id := body.get_instance_id()
			var pos := body.global_position
			var vector := body.linear_velocity
			var previous: Dictionary = tracked.get(id, {})
			if previous.is_empty():
				watches[id] = {"id":id, "born":frame.tick,"spawn":pos, "max_mps":0.0,"max_displacement":0.0,"max_per_step":0.0}
			else:
				var speed := vector.length()
				var origin: Vector3 = watches[id].spawn
				var per_step: float = pos.distance_to(previous.pos) / maxi(1, physics - int(previous.physics))
				watches[id].max_per_step = maxf(watches[id].max_per_step, per_step)
				watches[id].max_mps = maxf(watches[id].max_mps, speed)
				watches[id].max_displacement = maxf(watches[id].max_displacement, pos.distance_to(origin))
				if per_step > 0.14:
					leaps.append({"id":id, "tick":frame.tick,"per_step":per_step,"mps":speed})
			tracked[id] = {"physics":physics,"pos":pos}
			bodies_now.append({"id":id, "position":pos,"linear":vector,"angular":body.angular_velocity.length(),"sleep":body.sleeping})
		samples.append({"tick":frame.tick, "physics":physics,"attack":frame.actors[0].get("attack_active"),"bodies":bodies_now})
	var path := OS.get_environment("TB_SHARD_MOTION")
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		quit(2)
		return
	var resting := 0
	for body: Dictionary in samples[-1].bodies:
		var position: Vector3 = body.position
		if body.sleep and position.y > -1.16 and position.y < -1.08:
			resting += 1
	var passed := watches.size() == 14 and resting == watches.size() and leaps.is_empty()
	file.store_string(JSON.stringify({
		"passed": passed, "resting_on_shore": resting, "watches": watches.values(),
		"leaps": leaps, "samples": samples,
	}, "\t"))
	file.close()
	print("Debris motion ", watches.size(), " bodies; ", resting, " resting on shore; ", leaps.size(), " abrupt steps > 14 cm")
	game.free()
	await process_frame
	quit(0 if passed else 1)

