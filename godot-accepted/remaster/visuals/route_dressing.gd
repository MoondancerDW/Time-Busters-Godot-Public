extends RefCounted
## Furnish the edges of occupied places using their existing floor and wall
## geometry. Course layouts and camera coordinates do not drive placement.

const Districts = preload("res://remaster/visuals/district_sites.gd")
const PROFILES := {
	"GRANNY": ["garden", 1.44, 9],
	"CCINTRO": ["garden", 1.44, 1],
	"CCERACUT": ["garden", 1.44, 1],
	"CCEND": ["garden", 1.44, 1],
	"AZCA01": ["plaza", 0.65, 12],
	"AZQ01": ["bank", 0.06, 9],
	"AZQ02": ["bank", -0.06, 8],
	"AZBOSS01": ["plaza", -11.0, 6],
	"AZBOSS02": ["plaza", -0.03, 7, "stone"],
	"AZCASG01": ["plaza", -0.08, 4, "stone"],
	"AZCASG02": ["plaza", -0.08, 5, "stone"],
	"AZCASG03": ["plaza", -0.08, 5, "wood"],
	"AZCASG04": ["plaza", -0.08, 5, "stone"],
	"AZCASG05": ["bank", 0.05, 6, "stone"],
	"VICA01": ["wharf", -1.23, 8],
	"VICASG01": ["wharf", 0.14, 4, "wood"],
	"VICASG02": ["wharf", -0.02, 4, "wood"],
	"VICASG04": ["wharf", 2.85, 5, "ice"],
	"VICASG05": ["bank", -1.15, 6, "stone"],
	"VIQ01": ["wharf", -1.18, 9],
	"VIQ02": ["deck", 0.10, 5],
	"VIBOSS01": ["wharf", 1.55, 5, "ice"],
	"VIBOSS02": ["wharf", -0.05, 4, "ice"],
	"ARCA01": ["court", 0.30, 13],
	"ARCA02": ["court", -7.30, 7],
	"ARCA03": ["court", -8.10, 7],
	"ARCA04": ["bath", -5.13, 7],
	"ARCA05": ["court", -0.17, 7],
	"ARCASG01": ["court", -0.14, 4, "stone"],
	"ARCASG02": ["court", -0.14, 5, "stone"],
	"ARCASG03": ["court", -0.14, 4, "wood"],
	"ARCASG04": ["court", -0.14, 4, "stone"],
	"ARQ01": ["garden", -0.25, 9],
	"ARQ02": ["bath", -0.06, 9],
	"ARBOSS01": ["court", -2.04, 6, "stone"],
	"ARBOSS02": ["court", 0.31, 5, "stone"],
	"TRCA01": ["alley", 0.15, 13],
	"TRCA02": ["alley", 0.15, 9],
	"TRCASG01": ["alley", -0.01, 5, "wood"],
	"TRQ01": ["zoo_day", -0.10, 6, "stone"],
	"TRQ02": ["zoo_night", -0.10, 6, "stone"],
	"TRBOSS01": ["alley", -11.0, 6],
	"TRBOSS02": ["alley", -11.0, 5],
}
const TILE_WIDTH := 1.6
const WALL_GAP := 0.43
const FOOT_RADIUS := 0.24
const OPEN_SPACE := 0.79
const CLUSTER_DISTANCE := 2.45

var _tiles: Dictionary = {}
var _floors: Array[PackedVector3Array] = []
var _floor_zones := PackedInt32Array()
var _edges: Array[Vector3] = []
var _zones := PackedInt32Array()


func find_clusters(meshes: Array, guards: PackedVector3Array, scene: String) -> Array[Dictionary]:
	var profile: Array = PROFILES[scene]
	var stations: Array = Districts.STATIONS.get(scene, [])
	# Unassigned residential scenery never produces a pot on every available
	# wall. The original art and material-specific vegetation furnish these areas.
	if stations.is_empty() and profile.size() < 4:
		return []
	for batch: Dictionary in meshes:
		if int(batch.get("blend", 0)) != 0:
			continue
		var vertices: PackedVector3Array = batch["vertices"]
		var indices: PackedInt32Array = batch["indices"]
		var zone := int(batch.get("zone", -1))
		for index in range(0, indices.size() - 2, 3):
			_collect_triangle(vertices[indices[index]], vertices[indices[index + 1]], vertices[indices[index + 2]], profile[1], zone)
	var found: Array[Dictionary] = []
	if not stations.is_empty():
		for station: Array in stations:
			var foot: Vector3 = station[1]
			var outward := Vector3(station[2].x, 0, station[2].y).normalized()
			var ground := _floor_near(foot)
			foot.y = ground.x
			if not foot.is_finite() or not _clear_of(foot, guards, 0.90):
				continue
			var freestanding: bool = station.size() > 3 and station[3] == "freestanding"
			var zone := int(ground.y) if freestanding else _backing_wall(foot, outward)
			if zone < 0 or not _supported_station(foot,outward):
				continue
			found.append({"position": foot + Vector3.UP*.012, "yaw": atan2(outward.x,outward.z),
				"zone": zone, "station": station[0]})
		return found
	# Passive arena details belong on long retaining walls. Use their midpoint
	# and orientation, independent of traversal order or a random seed.
	var edge_ids := range(_zones.size())
	edge_ids.sort_custom(func(a: int, b: int) -> bool:
		return _edges[a*3].distance_squared_to(_edges[a*3+1]) > _edges[b*3].distance_squared_to(_edges[b*3+1]))
	var spacing := PackedVector3Array()
	for edge: int in edge_ids:
		var start := edge*3
		var normal := _edges[start+2]
		var foot := _edges[start].lerp(_edges[start+1],0.5) + normal*WALL_GAP
		foot.y = _height_near(foot)
		if not foot.is_finite() or not _clear_of(foot,guards,OPEN_SPACE) or not _clear_of(foot,spacing,CLUSTER_DISTANCE):
			continue
		if not _clear_floor(foot,normal):
			continue
		spacing.append(foot)
		found.append({"position":foot+Vector3.UP*.012,"yaw":atan2(normal.x,normal.z),"zone":_zones[edge]})
		if found.size() >= int(profile[2]):
			break
	return found

func _backing_wall(foot: Vector3, outward: Vector3) -> int:
	var wall_point := foot - outward*.49
	for edge in range(_zones.size()):
		var start := edge * 3
		if _edges[start+2].dot(outward) < .85:
			continue
		var nearest := Geometry3D.get_closest_point_to_segment(wall_point,_edges[start],_edges[start+1])
		if wall_point.distance_squared_to(nearest) < .18*.18:
			return _zones[edge]
	return -1

func _supported_station(foot: Vector3, outward: Vector3) -> bool:
	var across := outward.cross(Vector3.UP)
	for x: float in [-.48,.48]:
		for z: float in [-.20,.20,.82]:
			if not is_finite(_height_near(foot + across*x + outward*z)):
				return false
	return true

func _tile(point: Vector3) -> Vector2i:
	return Vector2i(floori(point.x / TILE_WIDTH), floori(point.z / TILE_WIDTH))


func _collect_triangle(a: Vector3, b: Vector3, c: Vector3, minimum: float, zone: int) -> void:
	var normal := (c - a).cross(b - a)
	if normal.y > maxf(0.001, normal.length() * 0.87) and maxf(a.y, maxf(b.y, c.y)) > minimum:
		var low := _tile(a.min(b).min(c))
		var high := _tile(a.max(b).max(c))
		var triangle_index := _floors.size()
		_floors.append(PackedVector3Array([a,b,c]))
		_floor_zones.append(zone)
		for x in range(low.x, high.x + 1):
			for z in range(low.y, high.y + 1):
				var cell := Vector2i(x, z)
				if not _tiles.has(cell):
					_tiles[cell] = []
				_tiles[cell].append(triangle_index)
	elif absf(normal.y) <= normal.length() * 0.20:
		var ordered: Array[Vector3] = [a, b, c]
		ordered.sort_custom(func(first: Vector3, second: Vector3) -> bool: return first.y < second.y)
		var has_floor_edge := ordered[1].y - ordered[0].y < 0.16 and ordered[0].distance_to(ordered[1]) >= 0.64
		if ordered[2].y - ordered[0].y > 0.36 and has_floor_edge:
			_edges.append_array([ordered[0], ordered[1], Vector3(normal.x, 0.0, normal.z).normalized()])
			_zones.append(zone)


func _height_near(point: Vector3) -> float:
	return _floor_near(point).x


func _floor_near(point: Vector3) -> Vector2:
	var best_delta := 0.17
	var floor_hit := Vector2(-INF,-1)
	for triangle_index: int in _tiles.get(_tile(point), []):
		var triangle := _floors[triangle_index]
		var a := triangle[0]
		var b := triangle[1] - a
		var c := triangle[2] - a
		var offset := Vector2(point.x - a.x, point.z - a.z)
		var first := Vector2(b.x, b.z)
		var second := Vector2(c.x, c.z)
		var det := first.cross(second)
		var u := offset.cross(second) / det
		var v := first.cross(offset) / det
		if minf(u, v) < -0.001 or u + v > 1.001:
			continue
		var y := a.y + b.y * u + c.y * v
		if absf(y - point.y) < best_delta:
			best_delta = absf(y - point.y)
			floor_hit = Vector2(y,_floor_zones[triangle_index])
	return floor_hit


func _clear_floor(foot: Vector3, wall_normal: Vector3) -> bool:
	var tangent := wall_normal.cross(Vector3.UP) * FOOT_RADIUS
	var outward := wall_normal * FOOT_RADIUS
	for point: Vector3 in [foot + tangent, foot - tangent, foot + outward, foot - outward,
			foot + wall_normal * 0.60]:
		if not is_finite(_height_near(point)):
			return false
	return true


func _clear_of(foot: Vector3, guards: PackedVector3Array, distance: float) -> bool:
	for origin: Vector3 in guards:
		if foot.distance_squared_to(origin) < distance * distance:
			return false
	return true
