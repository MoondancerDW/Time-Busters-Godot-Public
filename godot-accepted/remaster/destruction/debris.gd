extends Node3D
## Local physics for the fragments of props already broken by the game. The
## native actors remain authoritative and transfer impulses into this world.

const MeshKit := preload("res://remaster/visuals/scenery_mesh.gd")
const SURFACE_LAYER := 1 << 17
const SHARD_LAYER := 1 << 18
const CONTACT_INTERVAL := 0.14
const WALK_RADIUS := 0.49
const STRIKE_RADIUS := 1.08
const WOOD_OUTLINE := [
	Vector2(-0.49, -0.45), Vector2(0.35, -0.51), Vector2(0.51, -0.18),
	Vector2(0.43, 0.31), Vector2(0.20, 0.44), Vector2(-0.43, 0.50),
]
const CERAMIC_OUTLINES := [
	[Vector2(-0.53, -0.40), Vector2(0.47, -0.27), Vector2(-0.12, 0.56)],
	[Vector2(-0.54, -0.27), Vector2(0.17, -0.51), Vector2(0.48, 0.19), Vector2(-0.19, 0.49)],
	[Vector2(-0.49, -0.48), Vector2(0.50, -0.30), Vector2(0.32, 0.21), Vector2(-0.25, 0.54), Vector2(-0.49, 0.26)],
]
const STONE_OUTLINE := [
	Vector2(-0.46, -0.34), Vector2(-0.11, -0.55), Vector2(0.45, -0.37),
	Vector2(0.53, 0.14), Vector2(0.08, 0.53), Vector2(-0.50, 0.28),
]

class PhysicalShard extends RigidBody3D:
	const SURFACE_CLEARANCE := 0.002
	const FLOOR_PROBE_HEIGHT := 0.10
	const REST_LINEAR_SPEED := 0.11
	const REST_ANGULAR_SPEED := 0.85
	const REST_TICKS := 8
	const FLOOR_FRICTION := 2.3

	var hull := PackedVector3Array()
	var previous_center := Vector3.INF
	var solid_mask := 0
	var rest_ticks := 0

	func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
		var pose := state.transform
		var center := pose.origin
		if previous_center.is_finite() and center.distance_squared_to(previous_center) > 1e-5:
			var ray := PhysicsRayQueryParameters3D.create(previous_center, center, solid_mask)
			var hit := state.get_space_state().intersect_ray(ray)
			if not hit.is_empty():
				var normal: Vector3 = hit["normal"]
				if normal.dot(center - previous_center) > 0.0:
					normal = -normal
				var contact: Vector3 = hit["position"]
				pose.origin = contact + normal * (_support(pose.basis, normal) + SURFACE_CLEARANCE)
				state.transform = pose
				var normal_speed := state.linear_velocity.dot(normal)
				if normal_speed < 0.0:
					var normal_velocity := normal * normal_speed
					state.linear_velocity = (state.linear_velocity - normal_velocity) * 0.81 - normal_velocity * 0.17
					state.angular_velocity *= 0.68
		_support_floor(state)
		previous_center = state.transform.origin

	func _support(orientation: Basis, normal: Vector3) -> float:
		var extent := 0.0
		for point in hull:
			extent = maxf(extent, -(orientation * point).dot(normal))
		return extent

	func _support_floor(state: PhysicsDirectBodyState3D) -> void:
		if state.linear_velocity.y > 0.45:
			rest_ticks = 0
			return
		# A thin, spinning hull can cross the floor at 30 Hz even when
		# its center never registers a sweep hit. Check the bottom of the hull.
		var pose := state.transform
		var depth := _support(pose.basis, Vector3.UP) + 0.035
		var probe := PhysicsRayQueryParameters3D.create(
			pose.origin + Vector3.UP * FLOOR_PROBE_HEIGHT,
			pose.origin - Vector3.UP * depth,
			solid_mask
		)
		var floor_hit := state.get_space_state().intersect_ray(probe)
		var normal: Vector3 = floor_hit.get("normal", Vector3.ZERO)
		if normal.y < 0.62:
			rest_ticks = 0
			return
		var contact: Vector3 = floor_hit["position"]
		var gap := (pose.origin - contact).dot(normal) - _support(pose.basis, normal)
		if gap < -FLOOR_PROBE_HEIGHT or gap > 0.009:
			rest_ticks = 0
			return
		var normal_speed := state.linear_velocity.dot(normal)
		if gap < SURFACE_CLEARANCE:
			pose.origin += normal * (SURFACE_CLEARANCE - gap)
			state.transform = pose
		# When the probe supplies the supporting contact, the solver has no
		# friction at that point. Supply sliding friction while it is loaded.
		if normal_speed <= 0.0:
			var rebound := -normal_speed * 0.11 if normal_speed < -0.65 and gap < SURFACE_CLEARANCE else 0.0
			var tangent := state.linear_velocity.slide(normal).move_toward(Vector3.ZERO, FLOOR_FRICTION * state.step)
			state.linear_velocity = tangent + normal * rebound
		state.angular_velocity *= 0.78
		var face := pose.basis.y
		if face.dot(normal) < 0.0:
			face = -face
		# Drag alone can leave a shard balanced on its tip. Let the broad
		# face of the generated hull roll down before it goes to sleep.
		state.angular_velocity += face.cross(normal) * (27.0 * state.step)
		if face.dot(normal) < 0.94:
			rest_ticks = 0
			return
		if state.linear_velocity.length_squared() > REST_LINEAR_SPEED ** 2 or state.angular_velocity.length_squared() > REST_ANGULAR_SPEED ** 2:
			rest_ticks = 0
			return
		rest_ticks += 1
		if rest_ticks >= REST_TICKS:
			state.linear_velocity = Vector3.ZERO
			state.angular_velocity = Vector3.ZERO
			state.sleeping = true
			rest_ticks = 0


class Shard:
	var body: RigidBody3D
	var expires_at: float
	var last_push := -INF

@export_range(0.1, 120.0, 0.1) var lifetime_seconds := 60.0

var _shards: Array[Shard] = []
var _terrain: Node3D
var _triangles := PackedVector3Array()
var _surface_body: StaticBody3D
var _surface_created_tick := -1
var _time := 0.0
var _materials: Dictionary = {}
var _physics_materials: Dictionary = {}


func _ready() -> void:
	set_physics_process(not _shards.is_empty())


func set_surfaces(triangles: PackedVector3Array) -> void:
	clear()
	_triangles = triangles


func set_world(terrain: Node3D) -> void:
	clear()
	_terrain = terrain


func clear() -> void:
	for shard in _shards:
		_discard(shard.body)
	_shards.clear()
	if is_instance_valid(_surface_body):
		_discard(_surface_body)
	_surface_body = null
	_surface_created_tick = -1
	_terrain = null
	_triangles = PackedVector3Array()
	_time = 0.0
	set_physics_process(false)


func _discard(body: Node3D) -> void:
	remove_child(body)
	body.queue_free()


func _make_surfaces() -> void:
	if is_instance_valid(_surface_body) or (_triangles.is_empty() and not is_instance_valid(_terrain)):
		return
	_surface_body = StaticBody3D.new()
	_surface_body.name = "DebrisSurfaces"
	_surface_body.collision_layer = SURFACE_LAYER
	_surface_body.collision_mask = 0
	add_child(_surface_body)
	_surface_created_tick = Engine.get_physics_frames()
	if not _triangles.is_empty():
		var native_shape := ConcavePolygonShape3D.new()
		native_shape.set_faces(_triangles)
		_attach_surface(native_shape, Transform3D.IDENTITY)
		return
	# The fallback borrows only the static world, not sky, props or foliage.
	var to_local_space := _surface_body.global_transform.affine_inverse()
	for node in _terrain.get_children():
		var mesh_node := node as MeshInstance3D
		if mesh_node == null or mesh_node.mesh == null:
			continue
		var material := mesh_node.material_override as BaseMaterial3D
		if material != null and material.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			continue
		var shape := mesh_node.mesh.create_trimesh_shape()
		if shape != null:
			_attach_surface(shape, to_local_space * mesh_node.global_transform)


func _attach_surface(shape: ConcavePolygonShape3D, pose: Transform3D) -> void:
	shape.backface_collision = true
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.transform = pose
	_surface_body.add_child(collider)


func world_contact(from: Vector3, to: Vector3) -> Dictionary:
	if not is_inside_tree() or not from.is_finite() or not to.is_finite() or from.is_equal_approx(to):
		return {}
	_make_surfaces()
	if not is_instance_valid(_surface_body):
		return {}
	var query := PhysicsRayQueryParameters3D.create(from, to, SURFACE_LAYER)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.get("collider") == _surface_body:
		return hit
	if Engine.get_physics_frames() <= _surface_created_tick + 1:
		# A new collider enters the broadphase on the next physics frame.
		# Use the same triangles for a strike on the first frame of a level.
		return _ray_before_broadphase(from, to)
	return {}


func _ray_before_broadphase(from: Vector3, to: Vector3) -> Dictionary:
	var nearest := from.distance_squared_to(to)
	var hit := {}
	for shape_node: CollisionShape3D in _surface_body.get_children():
		var geometry := shape_node.shape as ConcavePolygonShape3D
		var pose := shape_node.global_transform
		var inverse := pose.affine_inverse()
		var local_from := inverse * from
		var local_to := inverse * to
		var faces := geometry.get_faces()
		for i in range(0, faces.size() - 2, 3):
			var intersection = Geometry3D.segment_intersects_triangle(local_from, local_to, faces[i], faces[i + 1], faces[i + 2])
			if intersection == null:
				continue
			var point: Vector3 = pose * intersection
			var distance := from.distance_squared_to(point)
			if distance >= nearest:
				continue
			nearest = distance
			var normal := (pose.basis * (faces[i + 1] - faces[i])).cross(pose.basis * (faces[i + 2] - faces[i])).normalized()
			if normal.dot(to - from) > 0.0:
				normal = -normal
			hit = {"position": point, "normal": normal, "collider": _surface_body}
	return hit


func spawn(
	center: Vector3,
	bounds: Vector3,
	material_kind: String,
	impact: Vector3,
	basis := Basis.IDENTITY,
	seed := 0,
	tint := Color.TRANSPARENT
) -> void:
	if not is_inside_tree() or not center.is_finite() or not bounds.is_finite() or not impact.is_finite():
		return
	_make_surfaces()
	var kind := material_kind if material_kind in ["wood", "stone", "ceramic"] else "ceramic"
	var color := tint if tint.a > 0.0 else _default_tint(kind)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed if seed != 0 else hash(center) ^ hash(kind)
	var upright := basis.orthonormalized()
	var span := bounds.abs().clamp(Vector3.ONE * 0.16, Vector3.ONE * 3.0)
	var scale_hint := maxf(span.x, maxf(span.y, span.z))
	var count := 8 if kind == "ceramic" else 7
	var phase := rng.randf_range(0.0, TAU)
	for i in range(count):
		var angle := phase + TAU * float(i) / float(count) + rng.randf_range(-0.17, 0.17)
		var distance_factor := rng.randf_range(0.30, 0.41)
		var offset := Vector3(cos(angle) * span.x, rng.randf_range(-0.12, 0.24) * span.y, sin(angle) * span.z)
		var direction := upright * Vector3(cos(angle), 0.0, sin(angle))
		var rotation := upright * Basis.from_euler(Vector3(
			rng.randf_range(-0.27, 0.27), -angle - PI * 0.5, rng.randf_range(-0.24, 0.24)
		))
		var dimensions := _dimensions(kind, scale_hint, rng)
		var shade := color.lerp(color.darkened(0.36), rng.randf_range(0.0, 0.6))
		var shard := _make_shard(kind, shade, dimensions, i)
		shard.transform = global_transform.affine_inverse() * Transform3D(rotation, center + upright * offset * distance_factor)
		add_child(shard)
		shard.previous_center = shard.global_position
		var size_factor := clampf(sqrt(scale_hint), 0.38, 1.10)
		var spread := direction * rng.randf_range(0.95, 1.85) + Vector3.UP * rng.randf_range(0.90, 1.85)
		var horizontal_impact := Vector3(impact.x, 0.0, impact.z).limit_length(4.0)
		shard.linear_velocity = spread * size_factor + horizontal_impact * (0.12 * size_factor)
		shard.angular_velocity = Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)) * 7.0
		var entry := Shard.new()
		entry.body = shard
		entry.expires_at = _time + lifetime_seconds
		_shards.append(entry)
	set_physics_process(true)


func _default_tint(kind: String) -> Color:
	match kind:
		"wood":
			return Color("#a37546")
		"stone":
			return Color("#8e8679")
		_:
			return Color("#b46e51")


func _dimensions(kind: String, size: float, rng: RandomNumberGenerator) -> Vector3:
	match kind:
		"wood":
			return size * Vector3(rng.randf_range(0.33, 0.64), 0.054, rng.randf_range(0.10, 0.21))
		"stone":
			return size * Vector3(rng.randf_range(0.24, 0.37), rng.randf_range(0.09, 0.18), rng.randf_range(0.14, 0.24))
		_:
			return size * Vector3(rng.randf_range(0.22, 0.45), 0.032, rng.randf_range(0.13, 0.28))


func _make_shard(kind: String, tint: Color, dimensions: Vector3, index: int) -> PhysicalShard:
	var outline: Array
	match kind:
		"wood":
			outline = WOOD_OUTLINE
		"stone":
			outline = STONE_OUTLINE
		_:
			outline = CERAMIC_OUTLINES[index % CERAMIC_OUTLINES.size()]
	var top := PackedVector3Array()
	var bottom := PackedVector3Array()
	for point: Vector2 in outline:
		var curve := dimensions.z * 0.19 * (1.0 - absf(point.y * 2.0)) if kind == "ceramic" else 0.0
		var cut := 0.88 if kind == "stone" else 1.0
		top.append(Vector3(point.x * dimensions.x * cut, dimensions.y * 0.5 + curve, point.y * dimensions.z * cut))
		bottom.append(Vector3(point.x * dimensions.x, -dimensions.y * 0.5 + curve, point.y * dimensions.z))
	var geometry := MeshKit.new()
	geometry.begin()
	var raw_color := tint.lightened(0.17)
	for i in range(1, top.size() - 1):
		var face_tint := tint.lightened(0.08 * float(i % 2))
		geometry.triangle(top[0], top[i], top[i + 1], face_tint)
		geometry.triangle(bottom[0], bottom[i + 1], bottom[i], tint.darkened(0.20))
	for i in range(top.size()):
		var next := (i + 1) % top.size()
		geometry.quad(bottom[i], bottom[next], top[next], top[i], raw_color)
	var mesh := MeshInstance3D.new()
	mesh.mesh = geometry.finish()
	mesh.material_override = _material(kind)
	mesh.cast_shadow = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON if dimensions.x >= 0.17
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)

	var shape := ConvexPolygonShape3D.new()
	shape.margin = 0.003
	var hull := bottom + top
	var extra_thickness := maxf(0.0, 0.02 - dimensions.y) * 0.5
	for i in range(top.size()):
		hull[i] -= Vector3.UP * extra_thickness
		hull[i + top.size()] += Vector3.UP * extra_thickness
	shape.points = hull
	var collider := CollisionShape3D.new()
	collider.shape = shape

	var body := PhysicalShard.new()
	body.add_to_group("water_contact_debris")
	body.hull = shape.points
	body.solid_mask = SURFACE_LAYER
	body.name = "Shard"
	body.collision_layer = SHARD_LAYER
	# Fragment hulls can touch at the fracture seam. Each body still collides
	# with the original floor and walls. Excluding sibling hulls prevents
	# the solver from injecting separation impulses into the burst.
	body.collision_mask = SURFACE_LAYER
	body.physics_material_override = _physics_material(kind)
	body.mass = clampf(dimensions.x * dimensions.y * dimensions.z * 520.0, 0.035, 2.0)
	body.linear_damp = 0.85
	body.angular_damp = 2.65
	body.continuous_cd = true
	body.add_child(mesh)
	body.add_child(collider)
	return body


func _material(kind: String) -> StandardMaterial3D:
	if not _materials.has(kind):
		var material := StandardMaterial3D.new()
		material.vertex_color_use_as_albedo = true
		material.roughness = 0.66 if kind == "ceramic" else 0.91
		_materials[kind] = material
	return _materials[kind]


func _physics_material(kind: String) -> PhysicsMaterial:
	if not _physics_materials.has(kind):
		var material := PhysicsMaterial.new()
		material.bounce = 0.14 if kind == "ceramic" else 0.08
		material.friction = 0.84
		_physics_materials[kind] = material
	return _physics_materials[kind]


func push_from_actor(
	position: Vector3,
	velocity: Vector3,
	strike := false,
	facing := Vector3.ZERO
) -> void:
	if not position.is_finite() or not velocity.is_finite() or not facing.is_finite():
		return
	var travel := Vector3(velocity.x, 0.0, velocity.z)
	var speed := travel.length()
	if not strike and speed < 0.24:
		return
	var radius := STRIKE_RADIUS if strike else WALK_RADIUS
	var forward := Vector3(facing.x, 0.0, facing.z).normalized() if strike else travel.normalized()
	for shard in _shards:
		if _time - shard.last_push < CONTACT_INTERVAL:
			continue
		var body := shard.body
		var offset := body.global_position - position
		if offset.y < -0.16 or offset.y > (0.92 if strike else 0.27):
			continue
		var planar := Vector3(offset.x, 0.0, offset.z)
		if planar.length_squared() > radius * radius:
			continue
		var outward := planar.normalized()
		if outward.is_zero_approx():
			outward = forward if not forward.is_zero_approx() else Vector3.FORWARD
		if not forward.is_zero_approx() and forward.dot(outward) < (-0.18 if strike else 0.15):
			continue
		var lift := 0.75 if strike else 0.15
		var intensity := 2.05 if strike else clampf(speed * 0.37, 0.25, 1.35)
		body.sleeping = false
		body.apply_central_impulse((outward * intensity + Vector3.UP * lift) * body.mass)
		shard.last_push = _time


func _physics_process(delta: float) -> void:
	_time += delta
	for i in range(_shards.size() - 1, -1, -1):
		var shard := _shards[i]
		if shard.expires_at <= _time:
			_discard(shard.body)
			_shards.remove_at(i)
	if _shards.is_empty():
		set_physics_process(false)

