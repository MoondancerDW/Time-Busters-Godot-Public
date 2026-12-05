extends RefCounted
## Native drops retain their pickup position and behavior. Give their posed mesh
## enough space to stay visible when the small native collider rests at a wall.

const HEALING_CARROT_TEMPLATE := 63
const NATIVE_MOVER := 14
const RESTING_PICKUP_STATE := 348
const CLEARANCE := 0.006
const MAX_OFFSET := 0.16
const DIAGONAL := 0.70710678
const DIRECTIONS := [
	Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK,
	Vector3(DIAGONAL, 0.0, DIAGONAL), Vector3(-DIAGONAL, 0.0, DIAGONAL),
	Vector3(DIAGONAL, 0.0, -DIAGONAL), Vector3(-DIAGONAL, 0.0, -DIAGONAL),
]

static func wall_offset(actor: Dictionary, meshes: Array, world_contact: Callable) -> Vector3:
	if int(actor.get("source_id", -1)) != HEALING_CARROT_TEMPLATE or int(actor.get("native_behaviour", -1)) != NATIVE_MOVER:
		return Vector3.ZERO
	if not bool(actor.get("visible", false)) or int(actor.get("state", -1)) != RESTING_PICKUP_STATE:
		return Vector3.ZERO
	var origin: Vector3 = actor.get("position", Vector3.INF)
	if not origin.is_finite():
		return Vector3.ZERO

	var footprint := PackedVector3Array()
	var low := INF
	var high := -INF
	var radius_squared := 0.0
	for mesh: Dictionary in meshes:
		for vertex: Vector3 in mesh.get("vertices", PackedVector3Array()):
			var planar := Vector3(vertex.x - origin.x, 0.0, vertex.z - origin.z)
			footprint.append(planar)
			radius_squared = maxf(radius_squared, planar.length_squared())
			low = minf(low, vertex.y)
			high = maxf(high, vertex.y)
	if footprint.is_empty():
		return Vector3.ZERO

	var center := Vector3(origin.x, (low + high) * 0.5, origin.z)
	var reach := minf(sqrt(radius_squared) + CLEARANCE, MAX_OFFSET)
	var offset := Vector3.ZERO
	# A second pass can clear the other face of a corner after the first step.
	for _pass: int in range(2):
		var sample := center + offset
		var deepest := 0.0
		var push := Vector3.ZERO
		for direction: Vector3 in DIRECTIONS:
			var hit: Dictionary = world_contact.call(sample, sample + direction * reach)
			var normal: Vector3 = hit.get("normal", Vector3.ZERO)
			if normal.is_zero_approx() or absf(normal.y) > 0.35:
				continue
			normal = Vector3(normal.x, 0.0, normal.z).normalized()
			if normal.dot(direction) > 0.0:
				normal = -normal
			var support := 0.0
			for point: Vector3 in footprint:
				support = maxf(support, -point.dot(normal))
			var gap := (sample - Vector3(hit.position)).dot(normal)
			var overlap := support + CLEARANCE - gap
			if overlap > deepest:
				deepest = overlap
				push = normal * overlap
		if push.is_zero_approx():
			break
		offset = (offset + push).limit_length(MAX_OFFSET)
	return offset
