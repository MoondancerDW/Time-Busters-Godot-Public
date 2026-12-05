extends SceneTree

const Debris := preload("res://remaster/destruction/debris.gd")
var tested := 0
var errors: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")


func _assert(label: String, passed: bool) -> void:
	tested += 1
	if not passed:
		errors.append(label)


func _physics_frames(number: int) -> void:
	for i in range(number):
		await physics_frame
	await process_frame


func _bodies(module: Node3D) -> Array[RigidBody3D]:
	var shards: Array[RigidBody3D] = []
	for child in module.get_children():
		if child is RigidBody3D:
			shards.append(child)
	return shards


func _run() -> void:
	var debris := Debris.new()
	root.add_child(debris)
	_assert("lifetime defaults to 60 seconds", is_equal_approx(debris.lifetime_seconds, 60.0))
	var floor_vertices := PackedVector3Array([
		Vector3(-10, 0, -10), Vector3(10, 0, -10), Vector3(10, 0, 10),
		Vector3(-10, 0, -10), Vector3(10, 0, 10), Vector3(-10, 0, 10),
		Vector3(2, 0, -10), Vector3(2, 4, 10), Vector3(2, 4, -10),
		Vector3(2, 0, -10), Vector3(2, 0, 10), Vector3(2, 4, 10)
	])
	debris.set_surfaces(floor_vertices)
	var wall := debris.world_contact(Vector3(0.0, 0.7, 0.0), Vector3(4.0, 0.7, 0.0))
	_assert("canonical raycast finds wall on first use", not wall.is_empty() and is_equal_approx(wall.get("position", Vector3.ZERO).x, 2.0))
	var floor_hit := debris.world_contact(Vector3(0.0, 1.0, 0.0), Vector3(0.0, -1.0, 0.0))
	_assert("canonical raycast finds ground", not floor_hit.is_empty() and is_zero_approx(floor_hit.get("position", Vector3.ONE).y))
	debris.spawn(Vector3(-1.0, 0.4, 0.0), Vector3.ONE, "wood", Vector3.RIGHT * 6.0, Basis.IDENTITY, 12)
	debris.spawn(Vector3(-1.0, 0.3, 4.0), Vector3.ONE * 0.54, "ceramic", Vector3.ZERO, Basis.IDENTITY, 45)
	debris.spawn(Vector3(-3.0, 0.4, -4.0), Vector3.ONE * 0.72, "stone", Vector3.FORWARD, Basis.IDENTITY, 59)
	var parts := _bodies(debris)
	_assert("wood, ceramic and stone create 22 rigid fragments", parts.size() == 22)
	_assert("pieces have visible geometry and collisions", parts.all(func(b): return b.get_child(0) is MeshInstance3D and b.get_child(1) is CollisionShape3D))
	var start: Array[Vector3] = []
	for body in parts:
		start.append(body.global_position)
	await _physics_frames(25)
	var traveled := 0
	for i in range(parts.size()):
		if parts[i].global_position.distance_squared_to(start[i]) > 0.030:
			traveled += 1
	_assert("the debris scatters independently", traveled >= parts.size() - 1)
	await _physics_frames(160)
	_assert("settled pieces remain on ground", parts.all(func(b): return b.global_position.y >= -0.018 and b.global_position.y <= 0.17))
	_assert("solid wall stops wood pieces", parts.slice(0, 7).all(func(b): return b.global_position.x < 2.05))
	var touched := parts[0]
	var foot := Vector3(touched.global_position.x - 0.21, 0.0, touched.global_position.z)
	var before := touched.global_position
	debris.push_from_actor(foot, Vector3.RIGHT * 2.8)
	await _physics_frames(4)
	_assert("walking into rested piece pushes it", touched.global_position.x > before.x + 0.019)
	await _physics_frames(20)
	var hit_at := Vector3(touched.global_position.x - 0.70, 0.0, touched.global_position.z)
	var wrong_speed := touched.linear_velocity.length()
	debris.push_from_actor(hit_at, Vector3.ZERO, true, Vector3.LEFT)
	await _physics_frames(1)
	_assert("strike facing away leaves the piece at rest", touched.linear_velocity.length() < wrong_speed + 0.070)
	var stop_speed := touched.linear_velocity.length()
	debris.push_from_actor(hit_at, Vector3.ZERO, true, Vector3.RIGHT)
	# Godot first wakes a sleeping body, then publishes the simulated impulse.
	await _physics_frames(3)
	_assert("facing strike wakes piece at attack range", touched.linear_velocity.length() > stop_speed + 1.0)

	# Advance the actual physics simulation through the configured one minute.
	await _physics_frames(30 * 60 - 5 - 214)
	_assert("all fragments survive nearly a minute", _bodies(debris).size() == parts.size())
	await _physics_frames(10)
	_assert("all fragments expire after one minute", _bodies(debris).is_empty())

	debris.spawn(Vector3(-1.0, 0.4, 0), Vector3.ONE, "wood", Vector3.ZERO, Basis.IDENTITY, 12)
	debris.set_surfaces(PackedVector3Array())
	_assert("level reset detaches fragments and old ground", debris.get_child_count() == 0 and debris.world_contact(Vector3.UP, Vector3.DOWN).is_empty())

	var terrain := Node3D.new()
	root.add_child(terrain)
	var platform := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(9, 0.50, 8)
	platform.mesh = box
	platform.position.y = 1.25
	terrain.add_child(platform)
	debris.set_world(terrain)
	var fallback_hit := debris.world_contact(Vector3(0, 3, 0), Vector3.ZERO)
	_assert("fallback supports opaque transformed mesh", not fallback_hit.is_empty() and is_equal_approx(fallback_hit.get("position", Vector3.ZERO).y, 1.5))
	print(JSON.stringify({"tested": tested, "errors": errors, "passed": errors.is_empty()}))
	quit(0 if errors.is_empty() else 1)

