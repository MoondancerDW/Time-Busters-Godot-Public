extends RefCounted
## Authored room boxes distinguish disconnected interiors from the outdoor scenery.
## Portal neighbours may span several zone slots in a single corridor.

# Render layers 18/19 are exclusive to each split camera. Physics masks
# with the same numeric bits belong to a separate engine namespace.
const LEFT_MASK := 1 << 17
const RIGHT_MASK := 1 << 18
const LIT_WORLD := 1 | LEFT_MASK | RIGHT_MASK

# The bellows cutaway enters the overlap of the two AZQ02 room bounds.
const PYRAMID_BELLOWS_VIEW := AABB(Vector3(2.85, 0.95, -5.15), Vector3(0.65, 0.6, 0.75))

var _rooms: Dictionary = {}
var _apertures: Dictionary = {}

static func assign_split_camera_layers(left: Camera3D, right: Camera3D) -> void:
	if is_instance_valid(left):
		left.cull_mask = (left.cull_mask | LEFT_MASK) & ~RIGHT_MASK
	if is_instance_valid(right):
		right.cull_mask = (right.cull_mask | RIGHT_MASK) & ~LEFT_MASK


func split_masks(left: Camera3D, right: Camera3D, first: PackedInt32Array, second: PackedInt32Array) -> Dictionary:
	assign_split_camera_layers(left, right)
	var masks := {}
	if first == second:
		return masks
	for zone: int in _rooms:
		var in_first := first.is_empty() or first.has(zone)
		var in_second := second.is_empty() or second.has(zone)
		masks[zone] = 1 if in_first and in_second else (LEFT_MASK if in_first else (RIGHT_MASK if in_second else 0))
	return masks

func configure(layout: Array) -> void:
	_rooms.clear()
	_apertures.clear()
	for room: Dictionary in layout:
		_rooms[int(room.id)] = room
	for room: Dictionary in layout:
		var openings: Array[Dictionary] = []
		for portal: Dictionary in room.portals:
			if not _rooms.has(int(portal.to)):
				continue
			var points := _portal_opening(portal.points, room.bounds)
			if not points.is_empty():
				openings.append({"to":int(portal.to), "points":points})
		if not openings.is_empty():
			_apertures[int(room.id)] = openings

func room_at(position: Vector3, fallback: int) -> int:
	# Keep the current room while the eye crosses an overlap or flies past its outer wall.
	if _rooms.has(fallback) and (_rooms[fallback].bounds as AABB).has_point(position):
		return fallback
	for id: int in _rooms:
		if (_rooms[id].bounds as AABB).has_point(position):
			return id
	return fallback

func visible_rooms(start: int, camera: Camera3D) -> PackedInt32Array:
	var selected := PackedInt32Array()
	if not _rooms.has(start):
		return selected
	selected.append(start)
	var planes: Array[Plane] = camera.get_frustum()
	var index := 0
	while index < selected.size():
		var room: Dictionary = _rooms[selected[index]]
		index += 1
		for portal: Dictionary in room.portals:
			var next := int(portal.to)
			if not _rooms.has(next) or selected.has(next):
				continue
			if _in_view(portal.points, planes):
				selected.append(next)
	return selected


func resolve_cutaway(level: String, authored: PackedInt32Array, eye: Vector3) -> PackedInt32Array:
	# The native room list still follows the players on the first frame of this camera cut.
	if level == "AZQ02" and not authored.is_empty() and authored[0] == 2 and _rooms.has(1) and PYRAMID_BELLOWS_VIEW.has_point(eye):
		return PackedInt32Array([1])
	return authored


func add_camera_neighbours(authored: PackedInt32Array, camera: Camera3D) -> PackedInt32Array:
	if authored.is_empty() or not _apertures.has(authored[0]):
		return authored
	var selected := authored.duplicate()
	var planes := camera.get_frustum()
	# Restore real doors at the edge of a wider viewport. Native rooms stay
	# authoritative for deeper visibility and for authored camera sequences.
	for portal: Dictionary in _apertures[authored[0]]:
		var next := int(portal.to)
		if not selected.has(next) and _in_view(portal.points, planes):
			selected.append(next)
	return selected


func _portal_opening(points: PackedVector3Array, room_bounds: AABB) -> PackedVector3Array:
	if points.size() < 4:
		return PackedVector3Array()
	# The last native point is a probe inside the neighbouring room.
	var corners := points.slice(0, 4)
	if _valid_opening(corners, room_bounds):
		return corners
	# Some native records pack alternate XYZ corners in a different order.
	for index: int in [1, 3]:
		var point: Vector3 = corners[index]
		corners[index] = Vector3(-point.y, point.z, -point.x)
	return corners if _valid_opening(corners, room_bounds) else PackedVector3Array()


func _valid_opening(corners: PackedVector3Array, room_bounds: AABB) -> bool:
	var aperture := AABB(corners[0], Vector3.ZERO)
	for point: Vector3 in corners:
		if not point.is_finite():
			return false
		aperture = aperture.expand(point)
	var area := (corners[1] - corners[0]).cross(corners[3] - corners[0]).length_squared()
	var diagonal_error := (corners[0] + corners[2] - corners[1] - corners[3]).length_squared()
	return area > 0.000001 and diagonal_error < 0.0001 and aperture.grow(0.12).intersects(room_bounds)


func _in_view(points: PackedVector3Array, planes: Array[Plane]) -> bool:
	for plane: Plane in planes:
		var inside := false
		for point: Vector3 in points:
			if not plane.is_point_over(point):
				inside = true
				break
		if not inside:
			return false
	return true
