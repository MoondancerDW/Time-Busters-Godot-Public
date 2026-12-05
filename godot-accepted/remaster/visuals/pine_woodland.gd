extends Node3D
## Grove cards and trunks share exact detached, grounded transforms.

const Finish = preload("res://remaster/visuals/prop_finish.gd")
const Districts = preload("res://remaster/visuals/district_sites.gd")
const Thresholds = preload("res://remaster/visuals/temporal_thresholds.gd")
const CrownShader = preload("res://remaster/visuals/pine_crown.gdshader")
const GROVES := [
	[Vector2(12.9, -9.2), Vector2(2.6, 3.2), 7],
	[Vector2(21.3, -1.9), Vector2(2.6, 2.9), 7],
	[Vector2(24.2, -16.1), Vector2(3.5, 2.6), 8],
	[Vector2(11.2, 0.1), Vector2(2.3, 3.1), 6],
	[Vector2(24.1, 0.7), Vector2(2.4, 2.7), 5],
	[Vector2(10.4, -12.4), Vector2(2.4, 2.8), 4],
	[Vector2(19.3, -16.6), Vector2(1.8, 2.7), 5],
	[Vector2(7.8, -3.6), Vector2(2.2, 2.3), 4],
]
const CLEARINGS := [
	[Vector2(18.2, -7.0), 2.55], # house and front door
	[Vector2(16.1, -7.05), 1.35], # arrival
	[Vector2(16.1, -14.75), 2.22], # burrow, step puzzle and gear
	[Vector2(15.0, -17.7), 1.52], # climb beyond the bridge
	[Vector2(14.1, 2.45), 1.30], # hammer exercise
	[Vector2(17.7, 2.75), 1.60], # climb pole
	[Vector2(11.0, 0.05), 1.11], # throwing target
	[Vector2(11.65, -6.2), 1.25], # crate exercise
	[Vector2(22.4, -5.2), 1.54], # pond approach
]
const ROUTES := [
	[Vector2(16.11, -7.05), Vector2(16.3, -13.6), 0.86],
	[Vector2(16.11, -7.05), Vector2(12.5, -0.15), 0.84],
	[Vector2(16.11, -7.05), Vector2(20.4, -3.2), 0.95],
	[Vector2(14.9, -10.2), Vector2(8.1, -13.9), 1.10],
]

# CCINTRO pans across the far bank from ticks 44 to 91, then looks back toward
# the garden at tick 124. These are XZ sightlines in the native stage, in metres.
# Leave the foreground of those shots open, up to the action on the bank.
const INTRO_SIGHTLINES := [
	[Vector2(13.644,-7.254), Vector2(11.41,-10.52)],
	[Vector2(13.711,-7.406), Vector2(12.26,-11.10)],
	[Vector2(14.066,-10.553), Vector2(15.78,-11.81)],
]

# Approach to the mallet and the throw marker, with room for the trailing camera.
const HAMMER_APPROACH := [Vector2(12.25, 1.13), Vector2(14.30, 2.50)]
const HAMMER_CAMERA_CLEARANCE := 0.68

var _zones: Dictionary = {}
var _crown_material: ShaderMaterial
var _bark_material: ShaderMaterial

var _floor_minimum := 1.29
var _ground_normal_y := .935
var _root_radius := .29
var _root_relief := .11

func build(scene: Dictionary, grass_slots: Array, occupied := PackedVector3Array()) -> int:
	var level := String(scene.get("level",""))
	var northern := Districts.NORTH_GROVES.has(level)
	var groves: Array = Districts.NORTH_GROVES.get(level,GROVES)
	if northern:
		_floor_minimum = -.98 if level in ["VICA01", "CCVIIN01", "VICASG05"] else (-1.0 if level=="VIQ01" else .11)
	if level == "VICASG04":
		# Small conifers root on sloping, fixed banks between the rock wall and the floes.
		_ground_normal_y = .80
		_root_radius = .18
		_root_relief = .14
	var rng := RandomNumberGenerator.new()
	rng.seed = 780071
	var ground := _ground_triangles(scene.get("static_meshes", []), grass_slots)
	var groups := {}
	var placed := PackedVector2Array()
	for grove: Array in groves:
		var achieved := 0
		for candidate in range(110):
			if achieved >= int(grove[2]):
				break
			var bearing := rng.randf() * TAU
			var patch := Vector2(cos(bearing), sin(bearing)) * sqrt(rng.randf()) * Vector2(grove[1])
			var point: Vector2 = grove[0] + patch
			if not _clear(point, placed, northern):
				continue
			var contact := _support(ground, point)
			if contact.is_empty():
				continue
			var ground_position := Vector3(point.x, float(contact.height), point.y)
			if northern and not _away_from_actors(ground_position, occupied):
				continue
			var height := rng.randf_range(1.45, 2.60) if northern else rng.randf_range(2.15, 4.35)
			if level == "VICASG04":
				height *= .78 # Exposed banks support shorter trees than the sheltered valley.
			var section := int(contact.zone)
			if not groups.has(section):
				groups[section] = []
			groups[section].append([Vector3(point.x, float(contact.height) - 0.018, point.y), height, rng.randf() * TAU])
			placed.append(point)
			achieved += 1
	if placed.is_empty():
		return 0
	var bark_tint := Color("#80624b")
	_crown_material = ShaderMaterial.new()
	_crown_material.shader = CrownShader
	if northern:
		var night := level in ["VIQ01", "VIQ02"]
		bark_tint = Color("#514b54") if night else Color("#715a47")
		_crown_material.set_shader_parameter("low_needles", Vector3(.009,.027,.037) if night else Vector3(.026,.069,.050))
		_crown_material.set_shader_parameter("high_needles", Vector3(.046,.098,.096) if night else Vector3(.158,.220,.146))
	if level == "VICASG04":
		_crown_material.set_shader_parameter("low_needles",Vector3(.045,.096,.107))
		_crown_material.set_shader_parameter("high_needles",Vector3(.36,.51,.53))
	_bark_material = Finish.bark(bark_tint, .18)
	if level == "GRANNY":
		_crown_material.set_shader_parameter("fade_near_camera", true)
		_bark_material.set_shader_parameter("fade_near_camera", true)
	var visible_trees := 0
	for zone: int in groups:
		visible_trees += _mount(zone, groups[zone], rng, level)
	return visible_trees

func show_zones(visible_zones: PackedInt32Array, masks: Dictionary = {}) -> void:
	for zone: int in _zones:
		_zones[zone].visible = visible_zones.is_empty() or visible_zones.has(zone)
		for mesh: MultiMeshInstance3D in _zones[zone].get_children():
			mesh.layers = int(masks.get(zone, 1))

func apply_lighting(enabled: bool) -> void:
	if _crown_material != null:
		_crown_material.set_shader_parameter("ambient_floor", 0.21 if enabled else 1.0)
		_bark_material.set_shader_parameter("ambient_floor", 0.18 if enabled else 0.75)
	for section: Node3D in _zones.values():
		for batch: MultiMeshInstance3D in section.get_children():
			batch.cast_shadow = (
				GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED if enabled
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			)

func _away_from_actors(foot: Vector3, occupied: PackedVector3Array) -> bool:
	for actor in occupied:
		if absf(actor.y - foot.y) <= 1.5 and Vector2(foot.x-actor.x,foot.z-actor.z).length_squared() < 1.35*1.35:
			return false
	return true

func _clear(point: Vector2, placed: PackedVector2Array, northern: bool) -> bool:
	for clearing: Array in ([] if northern else CLEARINGS):
		if point.distance_to(clearing[0]) < float(clearing[1]):
			return false
	for route: Array in ([] if northern else ROUTES):
		if point.distance_to(Geometry2D.get_closest_point_to_segment(point, route[0], route[1])) < float(route[2]):
			return false
	for before: Vector2 in placed:
		if point.distance_squared_to(before) < 1.08:
			return false
	return true

func _ground_triangles(world: Array, grass_slots: Array) -> Array:
	var ground := []
	for data: Dictionary in world:
		if int(data.get("blend", -1)) != 0 or not grass_slots.has(int(data.get("texture", -1))):
			continue
		var zone := int(data.get("zone", -1))
		var points: PackedVector3Array = data.vertices
		var faces: PackedInt32Array = data.indices
		for i in range(0, faces.size() - 2, 3):
			var a := points[faces[i]]
			var b := points[faces[i + 1]]
			var c := points[faces[i + 2]]
			var n := (b - a).cross(c - a)
			if absf(n.y) >= maxf(0.04, n.length() * _ground_normal_y):
				ground.append([a, b, c, zone])
	return ground

func _support(ground: Array, point: Vector2) -> Dictionary:
	var contact := _floor_at(ground, point)
	if contact.is_empty():
		return {}
	for direction: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		var neighbor := _floor_at(ground, point + direction * _root_radius)
		if neighbor.is_empty() or absf(float(neighbor.height) - float(contact.height)) > _root_relief:
			return {}
	return contact

func _floor_at(ground: Array, point: Vector2) -> Dictionary:
	var best := {}
	var height := _floor_minimum
	for triangle: Array in ground:
		var a: Vector3 = triangle[0]
		var b: Vector3 = triangle[1] - a
		var c: Vector3 = triangle[2] - a
		var ab := Vector2(b.x, b.z)
		var ac := Vector2(c.x, c.z)
		var offset := point - Vector2(a.x, a.z)
		var determinant := ab.cross(ac)
		var u := offset.cross(ac) / determinant
		var v := ab.cross(offset) / determinant
		if minf(u, v) < 0.0 or u + v > 1.0:
			continue
		var floor_height := a.y + u * b.y + v * c.y
		if floor_height > height:
			height = floor_height
			best = {"zone": triangle[3], "height": floor_height}
	return best

func _in_intro_shot(foot: Vector3, height: float) -> bool:
	var point := Vector2(foot.x,foot.z)
	# Needle cards span .62 heights, so their widest tips reach .31 heights.
	var clearance := .25 + .31 * height
	for line: Array in INTRO_SIGHTLINES:
		if point.distance_squared_to(Geometry2D.get_closest_point_to_segment(point,line[0],line[1])) < clearance*clearance:
			return true
	return false


func _mount(zone: int, trees: Array, rng: RandomNumberGenerator, level: String) -> int:
	var section := Node3D.new()
	section.name = "PinesZone_%d" % zone
	add_child(section)
	_zones[zone] = section
	var trunk := CylinderMesh.new()
	trunk.radial_segments = 7
	trunk.rings = 1
	trunk.bottom_radius = 0.036
	trunk.top_radius = 0.009
	trunk.height = 1.0
	var trunks := _batch(section, "Trunks", trunk, trees.size(), _bark_material, false)
	var cards := _batch(section, "NeedleCards", _card(), trees.size() * 3, _crown_material, true)
	var visible_count := 0
	for tree: Array in trees:
		var foot: Vector3 = tree[0]
		var height: float = tree[1]
		var yaw: float = tree[2]
		var in_frame := level == "CCINTRO" and _in_intro_shot(foot, height)
		if level == "GRANNY":
			var point := Vector2(foot.x, foot.z)
			var approach := Geometry2D.get_closest_point_to_segment(point, HAMMER_APPROACH[0], HAMMER_APPROACH[1])
			in_frame = point.distance_to(approach) < HAMMER_CAMERA_CLEARANCE or Thresholds.crowds_crossing(foot, height)
		if not in_frame:
			var trunk_basis := Basis(Vector3.UP, yaw).scaled(Vector3(1.0, 0.74, 1.0) * height)
			trunks.set_instance_transform(visible_count, Transform3D(trunk_basis, foot + Vector3.UP * 0.36 * height))
		for plane in range(3):
			# Consume the same wind samples for every original tree so keeping
			# one camera corridor clear never reseeds the neighbouring groves.
			var wind := Color(rng.randf(), rng.randf(), 0.0, 0.0)
			if in_frame: continue
			var basis := Basis(Vector3.UP, yaw + PI * plane / 3.0).scaled_local(Vector3(0.62, 0.73, 1.0) * height)
			var at := foot + Vector3.UP * 0.28 * height
			cards.set_instance_transform(visible_count * 3 + plane, Transform3D(basis, at))
			cards.set_instance_custom_data(visible_count * 3 + plane, wind)
		if not in_frame: visible_count += 1
	trunks.visible_instance_count = visible_count
	cards.visible_instance_count = visible_count * 3
	return visible_count

func _batch(parent: Node3D, label: String, mesh: Mesh, count: int, material: Material, custom: bool) -> MultiMesh:
	var mesh_data := MultiMesh.new()
	mesh_data.transform_format = MultiMesh.TRANSFORM_3D
	mesh_data.use_custom_data = custom
	mesh_data.mesh = mesh
	mesh_data.instance_count = count
	var node := MultiMeshInstance3D.new()
	node.name = label
	node.multimesh = mesh_data
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return mesh_data

func _card() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for uv: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.ZERO, Vector2.ONE, Vector2.DOWN]:
		surface.set_uv(uv)
		surface.set_normal(Vector3(0.0, 0.65, 0.76))
		surface.add_vertex(Vector3(uv.x - 0.5, uv.y, 0.0))
	return surface.commit()
