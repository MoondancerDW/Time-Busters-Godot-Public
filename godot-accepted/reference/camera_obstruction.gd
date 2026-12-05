extends RefCounted
## Keep the player visible around opaque actors and level geometry.

const MAX_DEPTH := 0.36
const NEAR_PADDING := 0.015
const MAX_ACTOR_DISTANCE_SQUARED := 1.5 * 1.5
const SCREEN_SAMPLES := [
	Vector2(0.0, 0.0),
	Vector2(-0.55, -0.55),
	Vector2(0.55, -0.55),
	Vector2(-0.55, 0.55),
	Vector2(0.55, 0.55),
]


static func tracking_view(frame: Dictionary, eye: Vector3, look: Vector3,
		clear_wall: Callable, wall_hit := Callable(), previous_eye := Vector3.INF) -> Dictionary:
	if not _player_camera_active(frame):
		return {}
	var actors: Array = frame.get("actors", [])
	var focus := int(frame.get("focus", -1))
	if focus < 0 or focus >= actors.size():
		return {}
	var hero: Dictionary = actors[focus]
	if not bool(hero.get("player", false)):
		return {}
	var targets := tracking_targets(hero)
	if targets.is_empty():
		return {}
	var torso := targets[0]
	var upper := targets[1]
	if torso.distance_squared_to(look) > 0.49 or torso.distance_squared_to(eye) > 6.25:
		return {}
	# A raised floor edge can hide the torso while the head still clears it.
	var torso_behind_wall := _wall_between(torso, eye, clear_wall)
	if not torso_behind_wall and (not _solid_actor_between(actors, eye, torso) \
			or not _view_blocked(actors, eye, upper, clear_wall)):
		return {}

	if torso_behind_wall:
		var low_wall := _low_wall_view(actors, hero, eye, look, torso, upper, clear_wall, wall_hit)
		if not low_wall.is_empty():
			return low_wall
	var recovered_eye := _lifted_eye(actors, eye, look, torso, upper, clear_wall)
	if recovered_eye != eye:
		# Above 45 degrees the camera can lose the route ahead at a nearby prop.
		var steep_lift := absf(recovered_eye.direction_to(look).y) > 0.707107
		if torso_behind_wall and steep_lift and wall_hit.is_valid():
			var hit: Dictionary = wall_hit.call(torso, eye)
			if bool(hit.get("scenery_prop", false)):
				var prop_side_view := _wall_side_view(actors, eye, look, torso, upper, clear_wall)
				if not prop_side_view.is_empty():
					return prop_side_view
		return {"eye": recovered_eye}
	if torso_behind_wall:
		var edge := _eye_at_wall_edge(actors, eye, look, torso, upper, clear_wall, wall_hit)
		if not edge.is_empty():
			return edge
		var side_view := _wall_side_view(actors, eye, look, torso, upper, clear_wall)
		if not side_view.is_empty():
			return side_view
		if wall_hit.is_valid() and _wall_between(upper, eye, clear_wall):
			var forward := ((look - eye) * Vector3(1.0, 0.0, 1.0)).normalized()
			var wall_offset := _shallow_wall_pose_offset(torso, upper, forward, wall_hit)
			if not wall_offset.is_zero_approx():
				side_view = _wall_side_view(actors, eye, look, torso + wall_offset, upper + wall_offset, clear_wall)
				if not side_view.is_empty():
					side_view["pose_offset"] = wall_offset
					side_view["uid"] = int(hero.uid)
					return side_view
	var offset := _overlapping_pose_clearance(actors, eye, torso, upper, clear_wall)
	if offset.is_zero_approx():
		# A solid moving prop can block the same two sightlines as a static wall.
		if torso_behind_wall:
			return {}
		return _wall_side_view(actors, eye, look, torso, upper, clear_wall, previous_eye)
	torso += offset
	upper += offset
	var pose_relief := {"eye": eye, "pose_offset": offset, "uid": int(hero.uid)}
	if _view_blocked(actors, eye, torso, clear_wall) or _view_blocked(actors, eye, upper, clear_wall):
		recovered_eye = _lifted_eye(actors, eye, look, torso, upper, clear_wall)
		if recovered_eye == eye or absf(recovered_eye.direction_to(look).y) > 0.707107:
			var side := _wall_side_view(actors, eye, look, torso, upper, clear_wall, previous_eye)
			if not side.is_empty():
				pose_relief.merge(side, true)
				return pose_relief
		if recovered_eye == eye:
			return {}
		pose_relief.eye = recovered_eye
	return pose_relief


static func _view_blocked(actors: Array, eye: Vector3, target: Vector3, clear_wall: Callable) -> bool:
	return _wall_between(target, eye, clear_wall) or _solid_actor_between(actors, eye, target)


static func _wall_between(start: Vector3, end: Vector3, clear_wall: Callable) -> bool:
	var reachable: Vector3 = clear_wall.call(start, end)
	return reachable.distance_squared_to(end) > 0.0001

static func _lifted_eye(actors: Array, eye: Vector3, look: Vector3, torso: Vector3,
		upper: Vector3, clear_wall: Callable) -> Vector3:
	var horizontal := (look - eye) * Vector3(1.0, 0.0, 1.0)
	var approach := minf(0.95, maxf(0.0, horizontal.length() - 0.28))
	var forward := horizontal.normalized()
	var offsets := [Vector2(0.0, 0.28), Vector2(0.0, 0.56), Vector2(0.0, 0.84),
		Vector2(approach * 0.65, 0.56), Vector2(approach, 0.56), Vector2(approach, 0.84)]
	for offset: Vector2 in offsets:
		var candidate := eye + Vector3.UP * offset.y + forward * offset.x
		if _wall_between(eye, candidate, clear_wall):
			continue
		if not _view_blocked(actors, candidate, torso, clear_wall) \
				and not _view_blocked(actors, candidate, upper, clear_wall):
			return candidate
	return eye


static func _wall_side_view(actors: Array, eye: Vector3, look: Vector3, torso: Vector3,
		upper: Vector3, clear_wall: Callable, previous_eye := Vector3.INF) -> Dictionary:
	# Leave room for the lower pose and keep part of the route ahead in view.
	var horizontal := (look - eye) * Vector3(1.0, 0.0, 1.0)
	var approach := horizontal.length() - 0.67
	if approach <= 0.0:
		return {}
	var forward := horizontal.normalized()
	var right := forward.cross(Vector3.UP)
	# Keep the current side of a moving obstruction while it still offers a clear view.
	var side_order := 1.0
	if previous_eye.distance_squared_to(eye) < 4.0 and (previous_eye - eye).dot(right) < -0.2:
		side_order = -1.0
	var lower := torso.lerp(upper, -1.3)
	for side: float in [0.65, -0.65, 0.90, -0.90]:
		for lift: float in [0.28, 0.0]:
			var candidate := eye + forward * approach + right * side * side_order + Vector3.UP * lift
			if _wall_between(eye, candidate, clear_wall) or _wall_between(lower, candidate, clear_wall):
				continue
			if not _view_blocked(actors, candidate, torso, clear_wall) and not _view_blocked(actors, candidate, upper, clear_wall):
				return {"eye": candidate, "look": look + forward * 0.35}
	# Close to a straight wall, a wider turn may reach the clear side of its edge.
	for angle: float in [65.0, -65.0, 70.0, -70.0, 80.0, -80.0]:
		for profile: Vector2 in [Vector2(0.90, 0.0), Vector2(0.75, 0.18)]:
			var side := forward.rotated(Vector3.UP, deg_to_rad(angle * side_order))
			var candidate := look - side * profile.x
			candidate.y = eye.y + profile.y
			if _wall_between(eye, candidate, clear_wall) or _wall_between(lower, candidate, clear_wall):
				continue
			if not _view_blocked(actors, candidate, torso, clear_wall) and not _view_blocked(actors, candidate, upper, clear_wall):
				return {"eye": candidate, "look": look + forward * (profile.x * 0.5)}
	return {}


static func _low_wall_view(actors: Array, hero: Dictionary, eye: Vector3, look: Vector3,
		torso: Vector3, upper: Vector3, clear_wall: Callable, wall_hit: Callable) -> Dictionary:
	# A low edge can overlap the drawn torso while the upper pose clears its top.
	# Anchor the wall probe to the feet so an idle or running animation cannot flip sides.
	if not wall_hit.is_valid():
		return {}
	var probe := Vector3(hero.position.x, torso.y, hero.position.z)
	var forward := ((look - eye) * Vector3(1, 0, 1)).normalized()
	var right := forward.cross(Vector3.UP)
	for side: Vector3 in [right, -right, forward, -forward]:
		var outside := probe + side * 0.10
		var inside := probe - side * 0.075
		var face: Dictionary = wall_hit.call(outside, inside, false)
		if face.is_empty() or bool(face.get("scenery_prop", false)):
			continue
		var normal: Vector3 = face.normal
		if absf(normal.y) > 0.35 or normal.dot(side) < 0.5:
			continue
		if not (wall_hit.call(inside, outside, false) as Dictionary).is_empty():
			continue
		var above := Vector3.UP * (upper.y - torso.y)
		if not (wall_hit.call(outside + above, inside + above, false) as Dictionary).is_empty():
			continue
		normal.y = 0.0
		normal = normal.normalized()
		var lower := torso.lerp(upper, -1.3)
		var penetration := maxf(normal.dot(face.position - torso), normal.dot(face.position - lower))
		if penetration > 0.085:
			continue
		# Measure every vertex of the drawn pose against the sloping face. Clearing
		# the central ray alone can still leave the head or shoulders inside a hedge.
		var face_normal: Vector3 = face.normal
		var deepest := INF
		for mesh: Dictionary in hero.get("meshes", []):
			for vertex: Vector3 in mesh.get("vertices", PackedVector3Array()):
				deepest = minf(deepest, face_normal.dot(vertex))
		var depth := (face_normal.dot(face.position) - deepest) / face_normal.dot(normal)
		var clearance := maxf(0.0, depth + 0.012)
		if clearance > 0.20:
			continue
		var offset := normal * clearance
		# Pick the tangent closest to the authored view and keep the eye on the open side.
		var tangent := normal.cross(Vector3.UP)
		if tangent.dot(eye - probe) < 0.0:
			tangent = -tangent
		var target := Vector3(probe.x, look.y, probe.z) + normal * 0.06
		var toward_eye := (normal + tangent * 0.84).normalized()
		var candidate := target + toward_eye * 1.12 + Vector3.UP * 0.60
		var direct: Dictionary = wall_hit.call(eye, candidate)
		if not direct.is_empty() and eye.distance_squared_to(direct.position) > 0.25 * 0.25:
			continue
		if (_view_blocked(actors, candidate, lower + offset, clear_wall)
				or _view_blocked(actors, candidate, torso + offset, clear_wall)
				or _view_blocked(actors, candidate, upper + offset, clear_wall)):
			continue
		if _wall_eye_has_room(candidate, normal, wall_hit):
			return {"eye": candidate, "look": look + normal * 0.06, "pose_offset": offset, "uid": int(hero.uid)}
	return {}


static func _eye_at_wall_edge(actors: Array, eye: Vector3, look: Vector3, torso: Vector3,
		upper: Vector3, clear_wall: Callable, wall_hit: Callable) -> Dictionary:
	if not wall_hit.is_valid():
		return {}
	var obstruction: Dictionary = wall_hit.call(eye, torso)
	if (obstruction.is_empty() or bool(obstruction.get("scenery_prop", false))
			or eye.distance_squared_to(obstruction.position) > 0.20 * 0.20):
		return {}
	# Retract toward the player when the authored eye catches the back of a wall.
	var toward_player := eye.direction_to(look)
	var lower := torso.lerp(upper, -1.3)
	for amount: float in [0.28, 0.40, 0.55]:
		var moved := eye + toward_player * amount
		if moved.distance_squared_to(torso) < 0.55 * 0.55:
			break
		if (not _view_blocked(actors, moved, lower, clear_wall)
				and not _view_blocked(actors, moved, torso, clear_wall)
				and not _view_blocked(actors, moved, upper, clear_wall)
				and _wall_eye_has_room(moved, (look - eye) * Vector3(1, 0, 1), wall_hit)):
			return {"eye": moved}
	return {}


static func _wall_eye_has_room(eye: Vector3, direction: Vector3, wall_hit: Callable) -> bool:
	var forward := direction.normalized()
	var right := forward.cross(Vector3.UP)
	for axis: Vector3 in [forward, -forward, right, -right, Vector3.UP, Vector3.DOWN]:
		if not (wall_hit.call(eye, eye + axis * 0.08) as Dictionary).is_empty():
			return false
	return true


static func _shallow_wall_pose_offset(torso: Vector3, upper: Vector3, forward: Vector3,
		wall_hit: Callable) -> Vector3:
	const MAX_POSE_OVERLAP := 0.07
	if forward.is_zero_approx():
		return Vector3.ZERO
	var exit_depth := 0.0
	var exit_normal := Vector3.ZERO
	for sample: Vector3 in [torso, upper]:
		var outside := sample + forward * MAX_POSE_OVERLAP
		var reverse: Dictionary = wall_hit.call(outside, sample, false)
		if reverse.is_empty() or not (wall_hit.call(sample, outside, false) as Dictionary).is_empty():
			return Vector3.ZERO
		var normal: Vector3 = reverse["normal"]
		if absf(normal.y) > 0.35 or normal.dot(forward) < 0.4:
			return Vector3.ZERO
		if not exit_normal.is_zero_approx() and exit_normal.dot(normal) < 0.95:
			return Vector3.ZERO
		exit_normal = normal
		exit_depth = maxf(exit_depth, sample.distance_to(reverse["position"]))
	return forward * (exit_depth + 0.05)


static func _overlapping_pose_clearance(actors: Array, eye: Vector3, torso: Vector3,
		upper: Vector3, clear_wall: Callable) -> Vector3:
	# The drawn pose can extend a short way past the native contact point.
	# A back face on both outward rays confirms both samples are inside a solid side.
	for actor: Dictionary in actors:
		if bool(actor.get("player", false)) or not bool(actor.get("visible", false)):
			continue
		var center: Vector3 = actor.get("position", Vector3.INF)
		if torso.distance_squared_to(center) > MAX_ACTOR_DISTANCE_SQUARED:
			continue
		if not _solid_actor_between([actor], eye, torso) or not _solid_actor_between([actor], eye, upper):
			continue
		var direction := ((torso - center) * Vector3(1.0, 0.0, 1.0)).normalized()
		if direction.is_zero_approx():
			continue
		var torso_exit := _shallow_side_exit(actor, torso, direction)
		var upper_exit := _shallow_side_exit(actor, upper, direction)
		if torso_exit < 0.0 or upper_exit < 0.0:
			continue
		var offset := direction * (maxf(torso_exit, upper_exit) + 0.07)
		var shifted := torso + offset
		var reachable: Vector3 = clear_wall.call(torso, shifted)
		if reachable.distance_squared_to(shifted) <= 0.0001:
			return offset
	return Vector3.ZERO


static func _shallow_side_exit(actor: Dictionary, sample: Vector3, direction: Vector3) -> float:
	const MAX_DEPTH_OF_OVERLAP := 0.07
	var end := sample + direction * MAX_DEPTH_OF_OVERLAP
	var nearest := INF
	var exit_face := false
	for mesh: Dictionary in actor.get("meshes", []):
		if int(mesh.get("blend", 0)) != 0:
			continue
		var vertices: PackedVector3Array = mesh.get("vertices", PackedVector3Array())
		var indices: PackedInt32Array = mesh.get("indices", PackedInt32Array())
		for index in range(0, indices.size() - 2, 3):
			var ia := indices[index]
			var ib := indices[index + 1]
			var ic := indices[index + 2]
			if mini(ia, mini(ib, ic)) < 0 or maxi(ia, maxi(ib, ic)) >= vertices.size():
				continue
			var a := vertices[ia]
			var b := vertices[ib]
			var c := vertices[ic]
			var hit: Variant = Geometry3D.segment_intersects_triangle(sample, end, a, b, c)
			if not hit is Vector3:
				continue
			var point: Vector3 = hit
			var distance := sample.distance_to(point)
			if distance >= nearest:
				continue
			var normal := (c - a).cross(b - a).normalized()
			nearest = distance
			exit_face = absf(normal.y) <= 0.35 and normal.dot(direction) > 0.0
	return nearest if exit_face else -1.0

static func tracking_targets(hero: Dictionary) -> PackedVector3Array:
	# Drawn character poses can be much shorter than the native collision capsule.
	var low := Vector3.INF
	var high := -Vector3.INF
	for mesh: Dictionary in hero.get("meshes", []):
		for point: Vector3 in mesh.get("vertices", PackedVector3Array()):
			low = low.min(point)
			high = high.max(point)
	if not low.is_finite() or not high.is_finite() or is_equal_approx(low.y, high.y):
		return PackedVector3Array()
	var size := high - low
	return PackedVector3Array([
		low + size * Vector3(0.5, 0.45, 0.5),
		low + size * Vector3(0.5, 0.72, 0.5),
	])


static func _solid_actor_between(actors: Array, eye: Vector3, target: Vector3) -> bool:
	var center := (eye + target) * 0.5
	var radius := eye.distance_to(target) * 0.5 + sqrt(MAX_ACTOR_DISTANCE_SQUARED)
	for actor: Dictionary in actors:
		if bool(actor.get("player", false)) or not bool(actor.get("visible", false)):
			continue
		var position: Vector3 = actor.get("position", Vector3.INF)
		if center.distance_squared_to(position) > radius * radius:
			continue
		for mesh: Dictionary in actor.get("meshes", []):
			if int(mesh.get("blend", 0)) != 0:
				continue
			var vertices: PackedVector3Array = mesh.get("vertices", PackedVector3Array())
			var indices: PackedInt32Array = mesh.get("indices", PackedInt32Array())
			var two_sided := bool(mesh.get("two_sided", false))
			for index in range(0, indices.size() - 2, 3):
				var ia := indices[index]
				var ib := indices[index + 1]
				var ic := indices[index + 2]
				if mini(ia, mini(ib, ic)) < 0 or maxi(ia, maxi(ib, ic)) >= vertices.size():
					continue
				var a := vertices[ia]
				var b := vertices[ib]
				var c := vertices[ic]
				if not two_sided and (b - a).cross(c - a).dot(a - eye) <= 0.0:
					continue
				if Geometry3D.segment_intersects_triangle(eye, target, a, b, c) is Vector3:
					return true
	return false


static func near_plane(camera: Camera3D, frame: Dictionary, default_near: float) -> float:
	if not camera.is_inside_tree() or camera.projection != Camera3D.PROJECTION_PERSPECTIVE:
		return default_near
	if not _player_camera_active(frame):
		return default_near

	var probe_depth := minf(MAX_DEPTH, camera.far - 2.0 * NEAR_PADDING)
	var rect := camera.get_viewport().get_visible_rect()
	if default_near >= probe_depth or not rect.has_area():
		return default_near

	var transform := camera.get_camera_transform()
	var eye := transform.origin
	var forward := -transform.basis.z.normalized()
	var starts := PackedVector3Array()
	var ends := PackedVector3Array()
	for sample: Vector2 in SCREEN_SAMPLES:
		var pixel := rect.get_center() + sample * rect.size * 0.5
		var ray := camera.project_ray_normal(pixel)
		var forward_fraction := ray.dot(forward)
		if forward_fraction <= 0.0:
			return default_near
		starts.append(eye + ray * (default_near / forward_fraction))
		ends.append(eye + ray * (probe_depth / forward_fraction))

	var near_depth := default_near
	for actor: Dictionary in frame.get("actors", []):
		if bool(actor.get("player", false)) or not bool(actor.get("visible", false)):
			continue
		var center: Vector3 = actor.get("position", Vector3.INF)
		if eye.distance_squared_to(center) > MAX_ACTOR_DISTANCE_SQUARED:
			continue
		var blocked_depth := _covered_depth(actor, eye, forward, starts, ends, default_near, probe_depth)
		if blocked_depth > 0.0:
			near_depth = maxf(near_depth, minf(blocked_depth, probe_depth) + NEAR_PADDING)
	return near_depth


static func _player_camera_active(frame: Dictionary) -> bool:
	var state: PackedByteArray = frame.get("script_state", PackedByteArray())
	var progress: PackedByteArray = frame.get("game_data", PackedByteArray())
	# The pause menu is drawn over the same player camera and still needs this clipping.
	return not state.is_empty() and progress.size() > 0x9f \
		and state[0] == 0 and progress[0x8a] == 0 and progress[0x9f] == 0 \
		and absf(float(frame.get("bars", 0.0))) < 0.05


static func _covered_depth(actor: Dictionary, eye: Vector3, forward: Vector3,
		starts: PackedVector3Array, ends: PackedVector3Array, min_depth: float,
		max_depth: float) -> float:
	var hits := PackedFloat32Array()
	hits.resize(starts.size())
	for mesh: Dictionary in actor.get("meshes", []):
		# Cutouts and translucent surfaces need a texel test before they can count as solid.
		if int(mesh.get("blend", 0)) != 0:
			continue
		var vertices: PackedVector3Array = mesh.get("vertices", PackedVector3Array())
		var indices: PackedInt32Array = mesh.get("indices", PackedInt32Array())
		var two_sided := bool(mesh.get("two_sided", false))
		for index in range(0, indices.size() - 2, 3):
			var ia := indices[index]
			var ib := indices[index + 1]
			var ic := indices[index + 2]
			if mini(ia, mini(ib, ic)) < 0 or maxi(ia, maxi(ib, ic)) >= vertices.size():
				continue
			var a := vertices[ia]
			var b := vertices[ib]
			var c := vertices[ic]
			var da := (a - eye).dot(forward)
			var db := (b - eye).dot(forward)
			var dc := (c - eye).dot(forward)
			if minf(da, minf(db, dc)) > max_depth or maxf(da, maxf(db, dc)) < min_depth:
				continue
			# The bridge indexes front faces clockwise, as Godot expects.
			if not two_sided and (b - a).cross(c - a).dot(a - eye) <= 0.0:
				continue
			for ray_index in starts.size():
				var hit: Variant = Geometry3D.segment_intersects_triangle(
					starts[ray_index], ends[ray_index], a, b, c)
				if hit is Vector3:
					var point: Vector3 = hit
					hits[ray_index] = maxf(hits[ray_index], (point - eye).dot(forward))

	var farthest := 0.0
	for depth: float in hits:
		if depth <= 0.0:
			return 0.0
		farthest = maxf(farthest, depth)
	return farthest

