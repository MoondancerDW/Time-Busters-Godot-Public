extends Node3D
## Additional rendering-only artwork on surveyed terrain. The profiles are
## separate from gameplay and hold the review cameras, styles and tolerances.

const Profiles = preload("res://remaster/visuals/scenery_profiles.gd")
const MeshKit = preload("res://remaster/visuals/scenery_mesh.gd")
const Wilderness = preload("res://remaster/visuals/wilderness_horizon.gd")
const TerrainApron := preload("res://remaster/visuals/terrain_apron.gd")
const HorizonCover := preload("res://remaster/visuals/horizon_cover.gd")
const RoomVisibility := preload("res://remaster/visuals/room_visibility.gd")
const GroundCover = preload("res://remaster/visuals/ground_cover.gd")
const RouteDressing = preload("res://remaster/visuals/route_dressing.gd")
const Woodland = preload("res://remaster/visuals/pine_woodland.gd")
const DistrictSites = preload("res://remaster/visuals/district_sites.gd")
const DistrictModels = preload("res://remaster/visuals/district_models.gd")
const StreetTrees = preload("res://remaster/visuals/transylvanian_street_trees.gd")
const CinematicColumns = preload("res://remaster/visuals/cinematic_columns.gd")
const RecessLiner = preload("res://remaster/visuals/recess_liner.gd")
const BaboonVillage := preload("res://remaster/visuals/baboon_village.gd")
const PropFinish = preload("res://remaster/visuals/prop_finish.gd")
const MAX_CATALOG_DISTANCE := 410.0
const LEVEL_NONE := ""

var _surveyed_floor: Array[PackedVector3Array] = []
var _placed: Array[Vector3] = []
var _breakables: Array[Dictionary] = []
var _foreground: MeshInstance3D
var _stations: Array[MeshInstance3D] = []
var _column_caps: Array[MeshInstance3D] = []
var _perimeter_meshes: Array[MeshInstance3D] = []
var _horizon: MeshInstance3D
var _terrain_aprons: Dictionary = {}
var _horizon_cover := HorizonCover.new()
var _ground_cover: GroundCover
var _woodland: Woodland
var _draw_zones := PackedInt32Array()
var _clip := 0.0
var _level := LEVEL_NONE
var _signature := ""
var _statistics: Dictionary = {}
var _rng := RandomNumberGenerator.new()

func configure(scene_info: Dictionary, enabled: bool, lighting: bool = true, occupied_positions := PackedVector3Array()) -> void:
	var level := str(scene_info.get("level", "")).strip_edges().to_upper() if enabled else LEVEL_NONE
	var signature := "%s/%s" % [level, str(scene_info.get("source_sha256", ""))]
	if signature == _signature:
		apply_lighting(lighting)
		return
	_clear()
	_signature = signature
	_level = level
	var sites: Array = Profiles.SITES.get(level, [])
	var wall_vessels: Array = Profiles.WALL_VESSELS.get(level, [])
	if RecessLiner.PROFILES.has(level):
		var lining: Array = RecessLiner.PROFILES[level]
		var geometry := RecessLiner.build(lining, scene_info.get("static_meshes", []))
		if geometry != null:
			var recess := _mount(geometry, "ShaftReveal", false)
			recess.set_meta("dressing_zone", int(lining[0]))
			_stations.append(recess)
	if sites.is_empty() and wall_vessels.is_empty() and not Profiles.GROUND_COVER.has(level) and not RouteDressing.PROFILES.has(level) and not Profiles.TERRAIN_APRONS.has(level):
		return
	var world: Array = scene_info.get("static_meshes", [])
	_horizon_cover.configure(world, Profiles.HORIZON_ROOF_MATERIALS.get(level, []))
	if Profiles.TERRAIN_APRONS.has(level):
		var apron: Array = Profiles.TERRAIN_APRONS[level]
		for zone: int in apron[0]:
			var mesh := TerrainApron.build(world, zone, Color(apron[1]), Color(apron[2]))
			if mesh != null:
				var instance := _mount(mesh, "TerrainApron%d" % zone, false)
				# The camera climbs from below the upper district's grade.
				instance.material_override.cull_mode = BaseMaterial3D.CULL_BACK
				instance.visible = false
				_terrain_aprons[zone] = instance
	if level == "TRCA01":
		var saplings := StreetTrees.plantable(world, occupied_positions)
		for tree: Dictionary in saplings:
			var geometry := StreetTrees.model(tree.height, tree.outward, hash(tree.label))
			var instance := _mount(geometry, "StreetTree" + tree.label, true)
			instance.position = tree.position
			instance.set_meta("dressing_zone", tree.zone)
			_stations.append(instance)
		_statistics["leafless_trees"] = saplings.size()
	var foliage := MeshKit.new()
	foliage.begin()
	_rng.seed = hash(level) ^ 124172753
	if not sites.is_empty() and sites[0][4] in ["garden", "bank", "zoo_day", "zoo_night"]:
		_collect_floors(world, sites)
		for site: Array in sites:
			_make_plants(foliage, site)
	if level == "VICA01":
		_collect_floors(world, sites)
		_add_port_cargo(foliage)
	for vessel: Array in wall_vessels:
		_placed.append(vessel[0])
		_add_vessel(vessel[0], vessel[1], vessel[2], vessel[3], vessel[4])
	if BaboonVillage.Sites.data.has(level):
		_statistics["baboon_village"] = BaboonVillage.mount(self, level, _stations)
	if RouteDressing.PROFILES.has(level):
		_add_route_dressing(world, occupied_positions)
	if not _placed.is_empty():
		var foreground: ArrayMesh = foliage.finish()
		if foreground != null and foreground.get_surface_count() > 0:
			_foreground = _mount(foreground, "ScenicForeground", true)
	_statistics["groups"] = _placed.size()
	_statistics["stock_floor_triangles"] = _surveyed_floor.size()
	_surveyed_floor.clear()
	_placed.clear()
	if not sites.is_empty() and Profiles.BACKDROPS.has(level):
		_make_vista(world, sites[0], Profiles.BACKDROPS[level])
	elif level in ["CCINTRO", "CCERACUT"]:
		_make_vista(world, Profiles.SITES["GRANNY"][0], Profiles.BACKDROPS["GRANNY"])
	if Profiles.GROUND_COVER.has(level):
		_add_ground_cover(scene_info, Profiles.GROUND_COVER[level])
	if level in ["GRANNY", "CCINTRO", "CCERACUT"] or DistrictSites.NORTH_GROVES.has(level):
		var surface_slots: Array = DistrictSites.FOREST_ONLY_GROUND.get(level, Profiles.GROUND_COVER.get(level,[[]])[0])
		_add_woodland(scene_info, surface_slots, occupied_positions)
	apply_lighting(lighting)

func sky_palette() -> PackedColorArray:
	var style := str(_statistics.get("background_profile", ""))
	return PackedColorArray(Profiles.SKY_PALETTES.get(style, []))

func required_far() -> float:
	return _clip

func statistics() -> Dictionary:
	return _statistics.duplicate()

func camera_occluders() -> Array[MeshInstance3D]:
	# These placements stay fixed. Their current visibility is checked by the camera.
	var props: Array[MeshInstance3D] = _stations.duplicate()
	for item: Dictionary in _breakables:
		var instance := item.get("node") as MeshInstance3D
		if is_instance_valid(instance):
			props.append(instance)
	return props


func breakable_props() -> Array[Dictionary]:
	return _breakables.duplicate()

# Online gameplay furniture follows the host even with different local graphics preferences.
func match_guest_bench(site: Dictionary) -> void:
	var bench := station_for_trade("cottage_seating")
	var mirrored := is_instance_valid(bench) and bench.has_meta("guest_bench")
	if site.is_empty():
		if mirrored:
			_stations.erase(bench)
			remove_child(bench)
			bench.queue_free()
		elif is_instance_valid(bench):
			bench.set_meta("host_hides_bench", true)
			bench.hide()
		return
	if is_instance_valid(bench):
		if bench.has_meta("host_hides_bench"):
			bench.remove_meta("host_hides_bench")
			bench.visible = _draw_zones.is_empty() or _draw_zones.has(int(bench.get_meta("dressing_zone", -1)))
		return
	var at: Variant = site.get("placement")
	if not at is Transform3D or not at.is_finite():
		return
	var kit := MeshKit.new()
	kit.begin()
	DistrictModels.build(kit, "cottage_seating")
	bench = _mount(kit.finish(), "GuestBench", true)
	bench.transform = at
	bench.set_meta("dressing_zone", int(site.get("zone", -1)))
	bench.set_meta("trade","cottage_seating")
	bench.set_meta("guest_bench",true)
	_stations.append(bench)

func station_for_trade(trade: String) -> MeshInstance3D:
	for instance: MeshInstance3D in _stations:
		if instance.get_meta("trade", "") == trade:
			return instance
	return null

func apply_lighting(enabled: bool) -> void:
	for station: MeshInstance3D in _stations + _perimeter_meshes:
		_light_mesh(station, enabled)
		var lamp := station.get_node_or_null("LanternLight") as OmniLight3D
		if lamp != null:
			lamp.visible = enabled
	if is_instance_valid(_foreground):
		_light_mesh(_foreground, enabled)
	for prop: Dictionary in _breakables:
		_light_mesh(prop.node, enabled)
	if is_instance_valid(_ground_cover):
		_ground_cover.apply_lighting(enabled)
	if is_instance_valid(_woodland):
		_woodland.apply_lighting(enabled)

func present_world_zones(visible: PackedInt32Array, masks: Dictionary = {}) -> void:
	_draw_zones = visible
	present_terrain_aprons(visible, masks)
	for station: MeshInstance3D in _stations + _perimeter_meshes + _column_caps:
		var zone := int(station.get_meta("dressing_zone", -1))
		station.visible = not station.has_meta("host_hides_bench") and (zone <= 0 or visible.is_empty() or visible.has(zone))
		station.layers = int(masks.get(zone, 1)) if station.visible else 0
	if is_instance_valid(_ground_cover):
		_ground_cover.show_zones(visible, masks)
	for prop: Dictionary in _breakables:
		var zone := int(prop.get("dressing_zone", -1))
		if zone > 0:
			prop.node.layers = int(masks.get(zone, 1)) if visible.is_empty() or visible.has(zone) else 0
	if is_instance_valid(_woodland):
		_woodland.show_zones(visible, masks)

func present_terrain_aprons(visible: PackedInt32Array, masks: Dictionary) -> void:
	for zone: int in _terrain_aprons:
		var instance: MeshInstance3D = _terrain_aprons[zone]
		# A higher backdrop must not cover the lower district in a shared view.
		instance.visible = visible.has(zone) if not masks.is_empty() else not visible.is_empty() and visible[0] == zone
		instance.layers = int(masks.get(zone, 1))


func present_horizon(shared_camera: Camera3D, views: Node) -> void:
	if not is_instance_valid(_horizon) or not _horizon_cover.is_configured():
		return
	_horizon.layers = 1
	if not views.is_personal_view():
		_horizon.visible = not _horizon_cover.covers(shared_camera.global_position)
		return
	var left: Camera3D = views.camera_for(0)
	var right: Camera3D = views.camera_for(1)
	var left_open := is_instance_valid(left) and not _horizon_cover.covers(left.global_position)
	var right_open := is_instance_valid(right) and not _horizon_cover.covers(right.global_position)
	_horizon.visible = left_open or right_open
	if left_open == right_open:
		return
	# Match the render layers used when the two cameras see different native rooms.
	RoomVisibility.assign_split_camera_layers(left, right)
	_horizon.layers = RoomVisibility.LEFT_MASK if left_open else RoomVisibility.RIGHT_MASK


func install_cinematic_columns(world: Array, zone: int, material: Material) -> void:
	if _column_caps.is_empty():
		for origin: Vector3 in CinematicColumns.matching_origins(world, zone):
			var part := MeshInstance3D.new()
			part.name = "CinematicColumnCap%d" % (_column_caps.size()+1)
			part.mesh = CinematicColumns.SURFACE
			part.set_meta("dressing_zone",zone)
			part.position = origin
			add_child(part)
			_column_caps.append(part)
	for part: MeshInstance3D in _column_caps:
		part.material_override = material

func _add_ground_cover(scene: Dictionary, profile: Array) -> void:
	var cover := GroundCover.new()
	var min_y := float(Profiles.WATER_LEVELS.get(_level, -INF)) + 0.070
	var count := cover.build(scene, profile[0], [profile[1], profile[2]], min_y, profile[3], profile[4])
	if count == 0:
		cover.free()
		return
	cover.name = "GroundCover"
	add_child(cover)
	_ground_cover = cover
	cover.show_zones(_draw_zones)
	_statistics["ground_cover"] = count

func _add_woodland(scene_info: Dictionary, grass_slots: Array, occupied_positions: PackedVector3Array) -> void:
	var woodland := Woodland.new()
	var count := woodland.build(scene_info, grass_slots, occupied_positions)
	if count == 0:
		woodland.free()
		return
	woodland.name = "PineWoodland"
	add_child(woodland)
	_woodland = woodland
	woodland.show_zones(_draw_zones)
	_statistics["pines"] = count

func _light_mesh(instance: MeshInstance3D, enabled: bool) -> void:
	var mat := instance.material_override as StandardMaterial3D
	if mat != null:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL if enabled else BaseMaterial3D.SHADING_MODE_UNSHADED
	elif instance.material_override is ShaderMaterial and instance.material_override.shader in [BaboonVillage.Fronds, BaboonVillage.Timber, BaboonVillage.PalmTimber]:
		instance.material_override.set_shader_parameter("use_lighting", enabled)
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if enabled else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _clear() -> void:
	for station: MeshInstance3D in _stations + _perimeter_meshes:
		remove_child(station)
		station.queue_free()
	for part: MeshInstance3D in _column_caps:
		remove_child(part)
		part.queue_free()
	_column_caps.clear()
	_stations.clear()
	_perimeter_meshes.clear()
	for prop: Dictionary in _breakables:
		var node: MeshInstance3D = prop.node
		remove_child(node)
		node.queue_free()
	_breakables.clear()
	for instance: MeshInstance3D in [_foreground, _horizon]:
		if is_instance_valid(instance):
			remove_child(instance)
			instance.queue_free()
	_foreground = null
	_horizon = null
	for instance: MeshInstance3D in _terrain_aprons.values():
		remove_child(instance)
		instance.queue_free()
	_terrain_aprons.clear()
	_horizon_cover.configure([], [])
	if is_instance_valid(_ground_cover):
		remove_child(_ground_cover)
		_ground_cover.queue_free()
	_ground_cover = null
	if is_instance_valid(_woodland):
		remove_child(_woodland)
		_woodland.queue_free()
	_woodland = null
	_draw_zones = PackedInt32Array()
	_surveyed_floor.clear()
	_placed.clear()
	_statistics.clear()
	_clip = 0.0

func _mount(mesh: ArrayMesh, label: String, foreground: bool) -> MeshInstance3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = false
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.92
	if foreground:
		# A touch of neutral fill keeps props legible as the day's sky light falls.
		mat.emission_enabled = true
		mat.emission = Color(0.12, 0.085, 0.045)
		mat.emission_energy_multiplier = 0.24
	var instance := MeshInstance3D.new()
	instance.name = label
	instance.mesh = mesh
	instance.material_override = mat
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return instance

func _add_vessel(base: Vector3, height: float, clay: Color, trim: Color, yaw: float) -> void:
	var kit := MeshKit.new()
	kit.begin()
	kit.clay_pot(base, height, clay, trim, yaw)
	_mount_breakable(kit.finish(), "ceramic", clay, yaw)

func _add_cask(base: Vector3, height: float, wood: Color, hoop: Color, yaw: float) -> void:
	var kit := MeshKit.new()
	kit.begin()
	kit.timber_cask(base, height, wood, hoop, yaw)
	_mount_breakable(kit.finish(), "wood", wood, yaw)

func _add_crate(base: Vector3, dimensions: Vector3, wood: Color, yaw: float) -> void:
	var kit := MeshKit.new()
	kit.begin()
	kit.boarded_crate(base, dimensions, wood, yaw)
	_mount_breakable(kit.finish(), "wood", wood, yaw)

func _mount_breakable(mesh: ArrayMesh, kind: String, tint: Color, yaw: float) -> void:
	# Geometry and logic share the exact placement. Order is deterministic in each scene.
	var id := _breakables.size() + 1
	var bounds := mesh.get_aabb()
	var instance := _mount(mesh, "Breakable_%d" % id, true)
	var surface := instance.material_override as StandardMaterial3D
	PropFinish.apply(surface,kind,_level)
	_breakables.append({
		"id": id, "node": instance, "position": bounds.get_center(),
		"size": bounds.size, "kind": kind, "tint": tint, "yaw": yaw
	})

func _color_palette(style: String) -> Array[Color]:
	var palette: Array[Color] = []
	for hex: String in Profiles.PALETTES[style]:
		palette.append(Color(hex))
	return palette


func _add_port_cargo(kit: RefCounted) -> void:
	var colors := _color_palette("wharf")
	for item: Vector4 in DistrictSites.PORT_CARGO:
		var foot := Vector3(item.x, -1.15, item.y)
		var support_y := _ground_height(foot, -1.15, 0.22)
		if not is_finite(support_y):
			continue
		foot.y = support_y + 0.013
		_placed.append(foot)
		_add_cask(foot, item.z, colors[0], colors[1], item.w)
	# Spare rope belongs at the bollards, stored once per load-out area.
	kit.coiled_rope(Vector3(1.42, -1.13, 4.49), 0.13, colors[2], 0.4)
	kit.coiled_rope(Vector3(1.43, -1.15, 8.57), 0.15, colors[2], 1.1)

func _add_route_dressing(world: Array, occupied_positions: PackedVector3Array) -> void:
	var occupied := PackedVector3Array(_placed)
	occupied.append_array(occupied_positions)
	var profile: Array = RouteDressing.PROFILES[_level]
	var layout := RouteDressing.new()
	var placements := layout.find_clusters(world, occupied, _level)
	var palette := _color_palette(profile[0])
	var zone_details := {}
	for placement: Dictionary in placements:
		var foot: Vector3 = placement.position
		var yaw: float = placement.yaw
		_placed.append(foot)
		if placement.has("station"):
			var kit := MeshKit.new()
			kit.begin()
			var accessories := DistrictModels.build(kit, placement.station)
			var station := _mount(kit.finish(), "Station_%s_%s" % [placement.station, _stations.size()], true)
			PropFinish.apply(station.material_override, "workshop", _level)
			station.position = foot
			station.rotation.y = yaw
			station.set_meta("dressing_zone", placement.zone)
			station.set_meta("trade", placement.station)
			if placement.station in ["lantern_repair","lamp_post"]:
				DistrictModels.add_lantern_light(station)
			_stations.append(station)
			for accessory: Array in accessories:
				var at := foot + Vector3(accessory[1]).rotated(Vector3.UP, yaw)
				if accessory[0] == "ceramic":
					_add_vessel(at, accessory[2], accessory[3], accessory[4], yaw)
				elif accessory[0] == "crate":
					_add_crate(at,Vector3(1.10,1.0,.81)*float(accessory[2]),accessory[3],yaw)
				else:
					_add_cask(at, accessory[2], accessory[3], accessory[4], yaw)
				_breakables[-1]["dressing_zone"] = placement.zone
		else:
			var zone: int = placement.zone
			if not zone_details.has(zone):
				zone_details[zone] = MeshKit.new()
				zone_details[zone].begin()
			_add_wall_detail(zone_details[zone], foot, yaw, profile[3], palette)
	for zone: int in zone_details:
		var instance := _mount(zone_details[zone].finish(), "PerimeterZone_%d" % zone, true)
		instance.set_meta("dressing_zone", zone)
		_perimeter_meshes.append(instance)
	_statistics["route_dressing"] = placements.size()
	_statistics["stations"] = _stations.size()

func _add_wall_detail(details: RefCounted, foot: Vector3, yaw: float, kind: String, palette: Array[Color]) -> void:
	var side := Vector3(0.13, 0.0, 0.0).rotated(Vector3.UP, yaw)
	if kind == "wood":
		details.box(foot, Vector3(0.28, 0.065, 0.12), palette[0], yaw)
		details.box(foot + Vector3.UP * 0.065, Vector3(0.26, 0.055, 0.11), palette[3], yaw + 0.15)
		return
	var tone := palette[3] if kind == "stone" else Color("#6c94a9")
	details.stone(foot - side, 0.07, tone.darkened(0.10), yaw - 0.4)
	details.stone(foot + side, 0.125, tone, yaw + 0.2)

func _collect_floors(meshes: Array, sites: Array) -> void:
	var water_y := float(Profiles.WATER_LEVELS.get(_level, -INF))
	for data: Dictionary in meshes:
		# The native bridge groups translucent surfaces separately. They
		# cannot support a placeable dry object.
		if int(data.get("blend", 0)) > 0:
			continue
		var points: PackedVector3Array = data.get("vertices", PackedVector3Array())
		var faces: PackedInt32Array = data.get("indices", PackedInt32Array())
		for f in range(0, faces.size() - 2, 3):
			var a := points[faces[f]]
			var b := points[faces[f + 1]]
			var c := points[faces[f + 2]]
			var n := (b - a).cross(c - a)
			if absf(n.y) < maxf(0.001, 0.78 * n.length()):
				continue
			var center := (a + b + c) / 3.0
			if center.y <= water_y + 0.036:
				continue
			for site: Array in sites:
				var camera: Vector3 = site[0]
				var close_enough := _horizontal(center - camera).length() < 11.0 + maxf(a.distance_to(center), maxf(b.distance_to(center), c.distance_to(center)))
				if close_enough and absf(center.y - float(site[2])) <= float(site[3]) + maxf(absf(a.y - center.y), maxf(absf(b.y - center.y), absf(c.y - center.y))):
					_surveyed_floor.append(PackedVector3Array([a, b, c]))
					break

func _horizontal(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)

func _ground_height(at: Vector3, y_hint: float, tolerance: float) -> float:
	var result := -INF
	var delta := tolerance
	var point := Vector2(at.x, at.z)
	for tri: PackedVector3Array in _surveyed_floor:
		var first := Vector2(tri[0].x, tri[0].z)
		var second := Vector2(tri[1].x, tri[1].z) - first
		var third := Vector2(tri[2].x, tri[2].z) - first
		var determinant := second.cross(third)
		var local := point - first
		var u := local.cross(third) / determinant
		var v := second.cross(local) / determinant
		if minf(u, v) >= -1e-3 and u + v <= 1.001:
			var ground := tri[0].y + u * (tri[1].y - tri[0].y) + v * (tri[2].y - tri[0].y)
			if absf(ground - y_hint) < delta:
				delta = absf(ground - y_hint)
				result = ground
	return result

func _supported(anchor: Vector3, height_approx: float, tolerance: float, radius: float) -> Vector3:
	var floor_y := _ground_height(anchor, height_approx, tolerance)
	if not is_finite(floor_y):
		return Vector3.INF
	for axis: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		if not is_finite(_ground_height(anchor + radius * axis, floor_y, 0.145)):
			return Vector3.INF
	return Vector3(anchor.x, floor_y + 0.013, anchor.z)

func _spread_out(at: Vector3, spacing: float) -> bool:
	for placed: Vector3 in _placed:
		if at.distance_squared_to(placed) < spacing * spacing:
			return false
	return true

func _make_plants(kit: RefCounted, site: Array) -> void:
	var eye: Vector3 = site[0]
	var look: Vector3 = site[1]
	var style: String = site[4]
	var colors := _color_palette(style)
	var forward := _horizontal(look - eye).normalized()
	var across := forward.cross(Vector3.UP)
	var initial := _placed.size()
	for i in range(44):
		var depth := 1.4 + i * 0.12
		var flank := (1.0 if i % 2 == 0 else -1.0) * (1.25 + depth * 0.30)
		var foot := _supported(eye + forward * depth + across * flank, site[2], site[3], 0.19)
		if not foot.is_finite() or not _spread_out(foot, 0.47):
			continue
		_placed.append(foot)
		kit.tuft(foot, _rng.randf_range(0.12, 0.23), colors, _rng, i % 3 == 0)
		if _placed.size() - initial == 8:
			return

func _outer_edge(world: Array, origin: Vector3, facing: Vector3) -> float:
	var reach := 0.0
	var lateral := facing.cross(Vector3.UP)
	for batch: Dictionary in world:
		var vertices: PackedVector3Array = batch.get("vertices", PackedVector3Array())
		for vertex: Vector3 in vertices:
			var relative := vertex - origin
			var depth := relative.dot(facing)
			if depth > reach and absf(relative.dot(lateral)) < 1.8 * depth and absf(relative.y) < maxf(12.0, depth * 0.55):
				reach = depth
	return reach

func _surrounding_edge(world: Array, origin: Vector3) -> float:
	var reach_squared := 0.0
	for batch: Dictionary in world:
		var vertices: PackedVector3Array = batch.get("vertices", PackedVector3Array())
		for vertex: Vector3 in vertices:
			var horizontal := _horizontal(vertex - origin)
			reach_squared = maxf(reach_squared, horizontal.length_squared())
	return sqrt(reach_squared)

func _make_vista(world: Array, site: Array, profile: Array) -> void:
	var eye: Vector3 = site[0]
	var look: Vector3 = site[1]
	var forward := _horizontal(look - eye).normalized()
	var side := forward.cross(Vector3.UP)
	var edge := _outer_edge(world, eye, forward)
	var minimum_depth := float(profile[5]) if profile.size() > 5 else 15.0
	var depth := maxf(edge + 5.8, minimum_depth)
	if depth > MAX_CATALOG_DISTANCE / 2.4:
		_statistics["background_waiting"] = "stock scenery extends beyond current scenic profile"
		return
	var style := str(profile[0])
	var color_a := Color(profile[1])
	var color_b := Color(profile[2])
	var color_c := Color(profile[3])
	var haze := Color(profile[4])
	var kit := MeshKit.new()
	var distance_scale := maxf(depth / 44.0, 0.8)
	kit.begin()
	if Wilderness.TERRAIN.has(style):
		var surrounding_edge := _surrounding_edge(world, eye)
		var beyond_city := 53.0 if style == "aztec_city" else 18.0
		var range_radius := maxf(depth + beyond_city, surrounding_edge + 30.0)
		var sightline := Vector4.ZERO
		if Profiles.LANDMARK_SIGHTLINES.has(_level):
			var entry: Array = Profiles.LANDMARK_SIGHTLINES[_level]
			var bearing := Vector3(entry[0].x,0,entry[0].y).normalized()
			sightline = Vector4(atan2(bearing.dot(side),bearing.dot(forward)),
				deg_to_rad(entry[1]),deg_to_rad(entry[2]),tan(deg_to_rad(entry[3])))
		var vista_y := float(site[2])
		var valley_floor := -INF
		if Profiles.GROUNDED_VISTAS.has(_level):
			# Continue the landscape beneath the lowest part of a steep course.
			var low := vista_y
			for batch: Dictionary in world:
				for vertex: Vector3 in batch.vertices:
					low = minf(low, vertex.y)
			vista_y = lerpf(vista_y, low, Profiles.GROUNDED_VISTAS[_level])
			valley_floor = low - vista_y - maxf(12.0, range_radius * .28)
		var extent := Wilderness.build(kit, style, range_radius, color_b, color_c, haze, _rng, sightline, valley_floor)
		if style == "aztec_city":
			_aztec_city(kit, depth, distance_scale, color_a, color_b, haze)
		_finish_vista(kit, side, forward, eye, vista_y, style, edge, depth, extent + surrounding_edge + 12.0)
		_statistics["range_layers"] = 3
		return
	# Work in view-relative coordinates. Two soft, irregular ridges frame
	# the architecture without changing the stock sky or its draw layer.
	var height := 0.0
	for row in range(2):
		var ridge_depth := (depth + 6.0 + 8.5 * row) * (1.0 + row * 0.20)
		height = -2.8 * distance_scale + row * 2.35 * distance_scale
		for index in range(16):
			var x0 := (index - 8.0) * 10.0 * distance_scale
			var x1 := x0 + 10.0 * distance_scale
			var y0 := _ridge_y(index, row, height, distance_scale, style)
			var y1 := _ridge_y(index + 1, row, height, distance_scale, style)
			var a := Vector3(x0, y0, -ridge_depth)
			var b := Vector3(x1, y1, -ridge_depth)
			var slope_color := color_b.lerp(haze, 0.11 + 0.27 * row)
			if style == "winter_ridges":
				var foot := Vector3(0, -8.3, 7.0) * distance_scale
				kit.gradient_quad(a, b, b + foot, a + foot, slope_color, slope_color.darkened(0.77))
			else:
				kit.quad(a, b, b - Vector3.UP * 9.0 * distance_scale, a - Vector3.UP * 9.0 * distance_scale, slope_color)
			kit.quad(a, a + Vector3(0, 0.30 * distance_scale, -2.8 * distance_scale), b + Vector3(0, 0.30 * distance_scale, -2.8 * distance_scale), b, color_b.lerp(haze, 0.22 + 0.21 * row))
	var palette: Array[Color] = [color_a, color_c, color_a.lightened(0.18)]
	for i in range(28):
		var nominal := i - 13.5
		var x := (nominal * 3.9 + _rng.randf_range(-0.5, 0.5)) * distance_scale
		var offset := _rng.randf_range(7.5, 11.4) * distance_scale
		var height_index := x / (10.0 * distance_scale) + 8.0
		var grass := _ridge_y(height_index, 0, -2.8 * distance_scale, distance_scale, style) - 0.2 * distance_scale
		var at := Vector3(x, grass, -depth - offset)
		var size := distance_scale * _rng.randf_range(1.25, 3.5)
		if style == "norse_hamlet":
			if i in [5, 8, 12, 16, 20]:
				var timber := Color("#534b4c").lerp(haze, 0.29)
				var turf := Color("#465b57").lerp(haze, 0.32)
				Wilderness.longhouse(kit, at, size * 0.85, _rng.randf_range(-0.52, 0.52), timber, turf)
			elif i % 2 == 0:
				kit.crooked_tree(at, size * 1.46, [color_b, color_c, haze.darkened(0.26)], _rng.randf(), true)
		elif style in ["hamlet", "gables", "sport_gables"]:
			if i % 4 != 0:
				var window := color_a.lightened(0.11) if style == "hamlet" else Color("#74585a")
				kit.roof_house(at, size, size * 1.20, size * 0.93, color_a, color_c, window)
			else:
				kit.crooked_tree(at, size * 1.9, [color_b, color_c, haze.darkened(0.26)], _rng.randf(), style != "hamlet")
		elif style in ["terraced", "domes", "field_dunes"]:
			if style == "domes" or (style == "terraced" and i % 7 != 3) or (style == "field_dunes" and i % 3 == 1):
				kit.stepped_pavilion(at, size * (1.20 if i % 5 == 2 else 1.0), size * _rng.randf_range(0.8, 2.1), palette, style != "terraced")
		elif style == "winter_ridges":
			if i % 3 == 0 and absf(nominal) > 2.5:
				kit.crooked_tree(at, size * 0.95, [color_b, color_c, color_a], _rng.randf(), true)
		else:
			kit.crooked_tree(at, size * _rng.randf_range(2.2, 3.25), [color_b, color_c, color_b.lerp(haze, 0.31)], _rng.randf(), i % 5 == 2)
	if style == "terraced":
		_viaduct(kit, Vector3(-16, -2, -depth - 4) * Vector3(distance_scale, distance_scale, 1), distance_scale, color_a.lerp(haze, 0.3))
	elif style == "gables":
		_viaduct(kit, Vector3(-12, -3, -depth - 5) * Vector3(distance_scale, distance_scale, 1), distance_scale, color_b.lerp(color_a, 0.37))
		_castle(kit, Vector3(9, -1, -depth - 18) * Vector3(distance_scale, distance_scale, 1), distance_scale, color_a, color_c)
	elif style == "hamlet":
		_mill(kit, Vector3(11, -1, -depth - 7) * Vector3(distance_scale, distance_scale, 1), distance_scale, color_a, color_c)
	_finish_vista(kit, side, forward, eye, float(site[2]), style, edge, depth, depth * 2.1 + 42.0)

func _finish_vista(
	kit: RefCounted, side: Vector3, forward: Vector3, eye: Vector3, base: float,
	style: String, edge: float, depth: float, far: float
) -> void:
	_horizon = _mount(kit.finish(), "RegionBackdrop", false)
	_horizon.transform = Transform3D(Basis(side, Vector3.UP, -forward), Vector3(eye.x, base, eye.z))
	_clip = minf(MAX_CATALOG_DISTANCE, maxf(100.0, far))
	_statistics["background_profile"] = style
	_statistics["stock_edge"] = snappedf(edge, 0.01)
	_statistics["first_backdrop"] = snappedf(depth, 0.01)

func _aztec_city(kit: RefCounted, depth: float, scale_factor: float, gold: Color, canopy: Color, haze: Color) -> void:
	var earth := canopy.darkened(0.30)
	var sandstone := gold.lerp(haze, 0.22)
	var limestone := sandstone.lightened(0.16)
	var unit := Vector3(scale_factor, scale_factor, 1.0)
	var terrace_y := -3.0 * scale_factor
	var near_edge := -depth - 3.8
	var far_edge := -depth - 43.0
	var span := 76.0 * scale_factor
	var fore_left := Vector3(-span, terrace_y, near_edge)
	var fore_right := Vector3(span, terrace_y, near_edge)
	kit.quad(fore_left, fore_right, Vector3(span, terrace_y, far_edge), Vector3(-span, terrace_y, far_edge), earth)
	kit.gradient_quad(fore_left, fore_right,
		Vector3(span, terrace_y - 11.0, near_edge + 2.0),
		Vector3(-span, terrace_y - 11.0, near_edge + 2.0), earth, earth.darkened(0.39))
	var foliage := canopy.lerp(haze, 0.17)
	var jungle_palette: Array[Color] = [foliage.darkened(0.43), foliage, foliage.lightened(0.08)]
	for i in range(65):
		var x := _rng.randf_range(-67.0, 67.0) * scale_factor
		var in_clearing := absf(x) < 36.0 * scale_factor
		var trunk_depth := -depth - _rng.randf_range(34.0, 41.0) if in_clearing else -depth - _rng.randf_range(10.0, 38.0)
		var foot := Vector3(x, terrace_y - 0.08, trunk_depth)
		kit.crooked_tree(foot, _rng.randf_range(1.7, 4.0), jungle_palette, _rng.randf() * TAU, false)
	for i in range(5):
		var center := Vector3((i - 2) * 17.5, -4.2, -depth - 20.0) * unit
		kit.box(center, Vector3(17.8, 2.6, 13.0) * scale_factor, earth)
		kit.box(center + Vector3(0.0, 1.8, -2.0) * scale_factor,
			Vector3(15.8, 1.15, 8.8) * scale_factor, sandstone.darkened(0.28))
	var palette: Array[Color] = [sandstone.darkened(0.12), limestone, sandstone.darkened(0.38)]
	for i in range(13):
		var x := (i - 6.0) * 5.4 + _rng.randf_range(-0.75, 0.75)
		var position := Vector3(x, -1.9, -depth - _rng.randf_range(16.0, 23.0)) * unit
		var width := _rng.randf_range(2.1, 4.2) * scale_factor
		kit.stepped_pavilion(position, width, width * _rng.randf_range(0.45, 0.81), palette, false)
	for temple in [Vector2(-13.0, -29.0), Vector2(11.0, -27.0)]:
		var base := Vector3(temple.x, -3.3, temple.y - depth) * unit
		for terrace in range(5):
			var width := (10.0 - 1.45 * terrace) * scale_factor
			var riser := 1.0 * scale_factor
			kit.box(base + Vector3.UP * riser * terrace, Vector3(width, riser, width * 0.76),
				sandstone.lerp(limestone, 0.11 * terrace))
		kit.stepped_pavilion(base + Vector3.UP * 5.0 * scale_factor, 2.5 * scale_factor,
			1.7 * scale_factor, palette, false)
	_viaduct(kit, Vector3(-18.0 * scale_factor, terrace_y - 0.2, -depth - 7.0),
		scale_factor, sandstone.darkened(0.10), true)

func _viaduct(kit: RefCounted, origin: Vector3, size: float, stone: Color, footings: bool = false) -> void:
	const SPAN := 4.4
	var batter := 0.8 * size
	for i in range(8):
		var pier := origin + Vector3(i * SPAN * size, 0, 0)
		kit.box(pier, Vector3(batter, 3.4 * size, 1.5 * size), stone)
		if footings:
			kit.box(pier, Vector3(batter * 1.72, 0.62 * size, 2.46 * size), stone.darkened(0.19))
	for bay in range(7):
		var center := origin + Vector3((bay + 0.5) * SPAN * size, 2.8 * size, 0)
		var radius := 2.05 * size
		for segment in range(10):
			var a := PI * segment / 10.0
			var b := PI * (segment + 1) / 10.0
			var radial_a := Vector3(cos(a), sin(a), 0)
			var radial_b := Vector3(cos(b), sin(b), 0)
			var ia := center + radial_a * radius
			var ib := center + radial_b * radius
			var oa := center + radial_a * (radius + batter)
			var ob := center + radial_b * (radius + batter)
			var thickness := Vector3.BACK * 1.15 * size
			var shade := stone.lerp(stone.darkened(0.2), float(segment % 3) / 4.0)
			kit.quad(ia, ib, ob, oa, shade)
			kit.quad(ib, ia, ia - thickness, ib - thickness, shade.darkened(0.12))
			kit.quad(oa, ob, ob - thickness, oa - thickness, shade.lightened(0.08))
	kit.box(origin + Vector3(SPAN * 3.5 * size, 5.1 * size, -0.5 * size),
		Vector3(SPAN * 7.2 * size, 0.64 * size, 1.4 * size), stone.lightened(0.12))

func _castle(kit: RefCounted, origin: Vector3, size: float, stone: Color, roof: Color) -> void:
	kit.box(origin, Vector3(10, 6.8, 6) * size, stone)
	kit.box(origin + Vector3(-0.2, 5.5, -2.4) * size, Vector3(6.2, 4.3, 5.0) * size, stone.lightened(0.08))
	for i in range(3):
		var base := origin + Vector3((i - 1) * 4.6, 0, -2.2 - float(i % 2) * 2.0) * size
		kit.roof_house(base, 2.7 * size, 2.6 * size, (7.7 + float(i % 2) * 3.1) * size, stone, roof, Color("#74585a"))

func _mill(kit: RefCounted, origin: Vector3, size: float, plaster: Color, roof: Color) -> void:
	kit.roof_house(origin, 2.5 * size, 2.3 * size, 4.2 * size, plaster, roof, plaster.darkened(0.28))
	var hub := origin + Vector3(0, 3.0, 1.4) * size
	for blade in range(4):
		var angle := 0.82 + PI * blade / 2.0
		var spoke := Vector3(sin(angle), cos(angle), 0)
		var across := Vector3(spoke.y, -spoke.x, 0)
		var inner := hub + spoke * 0.17 * size
		var outer := hub + spoke * 2.35 * size
		kit.quad(inner - across * 0.10 * size, inner + across * 0.10 * size,
			outer + across * 0.34 * size, outer - across * 0.20 * size, roof.lightened(0.26))

func _ridge_y(index: float, row: int, height: float, scale_factor: float, style: String) -> float:
	var waves := 0.85 * sin(0.7 * index + row) + 0.53 * cos(1.14 * index - row)
	if style == "winter_ridges":
		var foothill := smoothstep(0.4, 3.3, absf(index - 8.0))
		return height + scale_factor * (2.1 + foothill * (4.8 + 2.0 * waves))
	if style == "norse_hamlet":
		waves += 1.9 + 1.45 * absf(sin(1.2 * index + row))
	if style == "field_dunes":
		waves += 1.3 * sin(0.48 * index + row)
	return height + waves * scale_factor


