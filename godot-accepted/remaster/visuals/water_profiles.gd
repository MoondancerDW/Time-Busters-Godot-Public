extends RefCounted
## Additional level surfaces correlated with the native water volumes and
## their animated mesh batches in water_scene_survey.gd.
## Positions are in Godot world units and apply to both RU and EN data.

const RiverCoverage := preload("res://remaster/visuals/water_river_coverage.gd")
const WaterGeometry := preload("res://remaster/visuals/water_geometry.gd")

# Compact entrance and eastern channel fallback if the coverage cannot load.
# Rows record (world Z, west edge X, east edge X) at Y = 5.
const RIVER_EAST_BANK_ROWS := [
	[-30.6000, 10.550, 13.600], [-23.5000, 10.524, 13.620],
	[-23.2250, 10.524, 13.621], [-23.1250, 10.024, 14.121],
	[-22.2210, 10.094, 14.170], [-21.7970, 10.128, 14.289],
	[-21.0730, 10.397, 14.478], [-19.9580, 10.801, 15.138],
	[-19.4300, 11.039, 15.518], [-18.9250, 11.267, 15.786],
	[-17.9640, 11.819, 16.405], [-17.3070, 12.250, 17.160],
	[-16.9550, 12.481, 17.720], [-16.0120, 13.249, 19.139],
	[-15.5310, 13.834, 19.926], [-14.3300, 15.114, 21.603],
	[-13.9370, 15.543, 22.221], [-13.8190, 15.754, 22.407],
	[-13.5000, 16.326, 22.755], [-12.8540, 17.358, 23.455],
	[-12.3500, 18.076, 23.991], [-12.0690, 19.123, 24.285],
	[-11.8230, 19.324, 24.542], [-11.2460, 19.788, 25.004],
	[-10.9860, 19.993, 24.684], [-10.7940, 20.146, 24.829],
	[-10.1120, 20.877, 25.387], [ -9.5500, 21.721, 25.806],
	[ -9.3500, 21.912, 25.923], [ -9.2601, 22.760, 25.976],
	[ -9.1500, 22.490, 26.040], [ -8.9671, 22.723, 26.148],
	[ -8.8841, 23.473, 26.196], [ -7.7920, 23.238, 26.583],
	[ -7.0250, 23.558, 26.707], [ -6.7030, 23.694, 26.690],
	[ -6.5500, 24.454, 26.683], [ -6.4500, 23.465, 26.678],
	[ -6.3231, 23.626, 26.671], [ -6.1859, 23.602, 26.654],
	[ -6.1000, 22.679, 26.642], [ -5.5210, 22.568, 26.558],
	[ -5.3540, 22.537, 27.435], [ -4.4780, 22.369, 27.304],
	[ -4.3850, 22.865, 27.290], [ -3.8500, 23.575, 27.211],
	[ -3.7400, 22.741, 27.195], [ -3.6361, 23.143, 27.180],
	[ -3.5000, 22.509, 26.727], [ -3.4161, 22.074, 26.202],
	[ -3.2819, 22.051, 26.825], [ -3.2000, 22.037, 26.268],
	[ -2.5960, 21.934, 26.502], [ -2.5140, 21.920, 27.095],
	[ -1.5220, 21.748, 26.913], [ -1.4110, 22.344, 26.893],
	[ -0.8739, 23.047, 26.798], [ -0.7840, 22.219, 26.782],
	[ -0.6811, 22.199, 26.763], [ -0.5959, 22.549, 26.748],
	[ -0.5000, 21.934, 26.118], [ -0.4000, 21.549, 25.979],
	[ -0.3189, 21.535, 26.213], [ -0.2301, 21.519, 25.618],
	[  0.3400, 21.419, 25.987], [  0.4880, 21.392, 26.557],
	[  1.3810, 21.227, 26.400], [  1.4930, 21.803, 26.380],
	[  2.0561, 21.712, 26.286], [  2.1690, 21.694, 26.267],
	[  2.2739, 21.677, 25.912], [  2.3759, 21.906, 25.300],
	[  2.4869, 21.285, 25.340], [  2.6041, 21.019, 25.705],
	[  2.7000, 21.002, 25.372], [  3.3330, 20.889, 25.453],
	[  3.4410, 20.870, 26.036], [  4.2040, 20.733, 25.904],
	[  4.4100, 21.691, 25.868], [  4.9540, 21.571, 25.774],
	[  5.1571, 21.265, 25.543], [  5.2500, 21.125, 24.522],
]

const EXTRA := {
	"TRCA01": {
		"water_style": "puddle", "tone": Color("#302c3a"), "sky": Color("#776966"),
		"direction": Vector2(0.59, 0.81), "frequency": 5.2, "speed": 0.54,
		"reflection_enabled": true, "edge_width": 0.19,
		"patches": [
			[Vector3(-10.76, 1.155, 3.32), Vector3(-9.82, 1.155, 3.28), Vector3(-10.65, 1.155, 3.97)],
			[Vector3(-12.22, 1.155, 3.13), Vector3(-11.11, 1.155, 3.08), Vector3(-12.10, 1.155, 3.69)],
		],
	},
	"ARQ02": {
		"water_style": "palace", "tone": Color("#216166"), "sky": Color("#d0a779"),
		"direction": Vector2(0.19, -0.98), "frequency": 2.3, "speed": 0.81,
		"reflection_enabled": true, "depth_refraction": 0.54,
		"patches": [[Vector3(-2.309, -8.246, 3.716), Vector3(-2.309, -8.246, 8.316), Vector3(2.291, -8.246, 3.716)]],
	},
	"ARBOSS01": {
		"water_style": "palace", "tone": Color("#265047"), "sky": Color("#b28c65"),
		"direction": Vector2(0.83, 0.56), "frequency": 3.5, "speed": 0.49,
		"reflection_enabled": true, "depth_refraction": 0.39, "wave_contrast": 0.39,
		"patches": [
			[Vector3(-10.306, -1.423, 15.727), Vector3(-5.279, -1.423, 15.727), Vector3(-10.306, -1.423, 14.249)],
			[Vector3(0.993, -1.510, 10.991), Vector3(4.989, -1.510, 10.991), Vector3(0.993, -1.510, 6.998)],
		],
	},
	"TRR01": {
		"water_style": "river", "tone": Color("#142e3b"), "sky": Color("#526679"),
		"direction": Vector2(0.32, 0.95), "frequency": 2.3, "speed": 1.28,
		"reflection_enabled": true, "depth_refraction": 0.25, "wave_contrast": 0.55, "edge_width": 0.039,
		# Keep the animated whirlpool and its rock basin as a continuous surface.
		"authored_surface_reserve": Vector4(-12.090, 15.670, 4.0, 0.95),
		"light_transition": Vector3(-24.5, -20.0, 0.40),
		"light_transition_x_bounds": Vector2(9.4, 15.5),
		"reflection_factor": 0.73, "reflection_blur": 1.5, "glint_strength": 0.35, "shore_glow": 0.22,
	},
	"VIQ02": {
		"water_style": "moon", "tone": Color("#142d56"), "sky": Color("#6c85a4"),
		"direction": Vector2(0.83, 0.56), "frequency": 1.45, "speed": 1.06,
		"reflection_enabled": true, "wave_contrast": 0.52, "reflection_blur": 1.5,
		"patches": [
			[Vector3(-20.055, 0.388, 3.132), Vector3(-1.381, 0.388, 3.073), Vector3(-20.118, 0.388, -16.521)],
			[Vector3(9.997, 0.350, 3.889), Vector3(29.073, 0.350, 3.829), Vector3(9.931, 0.350, -16.752)],
		],
	},
}
const MOON_INLAND := [Vector3(5.857, 1.673, -17.163), Vector3(11.857, 1.673, -17.163), Vector3(5.857, 1.673, -21.163)]

# Native AZQ01 water-zone outlines above the lower pools, as X/Z points.
# Cover intersecting zones with a single surface so they share a shoreline.
const UPLAND_BOUNDS := Rect2(-7.90, -5.0, 14.6, 13.0)
const UPLAND_REGIONS := [
	[Vector2(-5.813, 6.761), Vector2(-1.188, 4.862), Vector2(-7.713, 2.136)],
	[Vector2(4.183, -3.823), Vector2(-1.053, -0.495), Vector2(6.33, -0.444)],
	[Vector2(3.921, 4.516), Vector2(2.626, 1.81), Vector2(-2.845, 7.754)],
	[Vector2(5.15, 1.348), Vector2(2.716, -0.405), Vector2(2.227, 5.405)],
	[Vector2(-2.122, -1.28), Vector2(-4.556, -3.033), Vector2(-5.045, 2.777)],
	[Vector2(2.466, -0.574), Vector2(2.983, -3.529), Vector2(-4.923, -1.866)],
]

# The native ripple mesh traces the banks and the fenced eastern outlet.
const MOAT_BOUNDS := Rect2(-4.15, 8.85, 10.85, 6.7)
const MOAT_OUTLINE := [
	Vector2(-2, 9), Vector2(-1, 9.2), Vector2(-1, 11.1), Vector2(0, 11.2), Vector2(1, 11.2),
	Vector2(2, 11.1), Vector2(2, 9.2), Vector2(3, 9.3), Vector2(4, 9), Vector2(4.8, 9.2),
	Vector2(5, 10), Vector2(5.2, 10.55), Vector2(5.2, 11), Vector2(6.56, 11.189),
	Vector2(6.56, 12.611), Vector2(5.2, 12.8), Vector2(5.2, 13.2), Vector2(5.0, 14.0),
	Vector2(4.55, 14.8), Vector2(3.5, 14.55), Vector2(2.0, 14.7), Vector2(1.1, 15.3), Vector2(-0.35, 15.4),
	Vector2(-2, 14), Vector2(-3, 14), Vector2(-3.8, 13.8), Vector2(-4, 13), Vector2(-3.7, 12.1),
	Vector2(-4, 11), Vector2(-3.2, 10),
]

# The inlet leaves the native ripple outline open. The contour closes at the
# surveyed mouth where the authored stream joins the lower pool.
const MONKEY_POOL_BOUNDS := Rect2(12.23, -9.14, 7.90, 8.28)
const MONKEY_POOL_OUTLINE := [
	Vector2(12.396, -1.029), Vector2(12.615, -1.999), Vector2(12.406, -2.869), Vector2(13.181, -2.869),
	Vector2(14.061, -3.148), Vector2(15.091, -3.899), Vector2(16.071, -4.879), Vector2(16.595, -5.429),
	Vector2(16.622, -5.638), Vector2(16.938, -5.864), Vector2(17.101, -5.909), Vector2(17.935, -6.939),
	Vector2(18.131, -8.019), Vector2(18.111, -8.999), Vector2(19.981, -8.999), Vector2(19.697, -8.019),
	Vector2(19.697, -6.989), Vector2(19.011, -6.009), Vector2(18.471, -5.029), Vector2(17.981, -4.049),
	Vector2(17.589, -3.019), Vector2(17.001, -2.039), Vector2(15.971, -1.524), Vector2(14.991, -1.288),
	Vector2(14.011, -1.102), Vector2(13.031, -1.009),
]
const ICE_POOL_BOUNDS := Rect2(7.11, -0.40, 6.98, 8.49)

# Cross-sections just above the surveyed stone beds.
const GRANWICH_RUNS := [
	{"rows": [
		[Vector3(10.58, 1.37, -9.51), Vector3(10.72, 1.37, -7.39)],
		[Vector3(11.22, 1.40, -9.05), Vector3(11.25, 1.40, -7.97)],
		[Vector3(12.14, 1.40, -9.00), Vector3(12.09, 1.40, -8.16)],
		[Vector3(12.34, 1.39, -10.01), Vector3(12.86, 1.39, -9.99)],
		[Vector3(12.06, 1.38, -11.04), Vector3(12.53, 1.38, -11.01)],
	]},
	{"rows": [
		[Vector3(20.03, 1.385, -12.81), Vector3(20.57, 1.411, -12.53)],
		[Vector3(19.99, 1.390, -12.21), Vector3(20.62, 1.406, -12.21)],
		[Vector3(20.38, 1.411, -11.36), Vector3(20.68, 1.400, -11.78)],
		[Vector3(21.02, 1.426, -11.20), Vector3(21.08, 1.397, -11.67)],
		[Vector3(21.31, 1.430, -11.03), Vector3(21.57, 1.403, -11.34)],
		[Vector3(21.82, 1.416, -10.39), Vector3(22.02, 1.417, -11.28)],
		[Vector3(22.13, 1.371, -10.34), Vector3(22.22, 1.303, -11.19)],
		[Vector3(22.36, 1.168, -10.29), Vector3(22.40, 1.168, -11.13)],
	]},
]

static var _upland_shoreline: ImageTexture
static var _moat_shoreline: ImageTexture
static var _monkey_pool_shoreline: ImageTexture
static var _ice_pool_shoreline: ImageTexture


static func select_sources(level: String, scene: Dictionary) -> Dictionary:
	return WaterGeometry.select_sources(level, scene.get("static_meshes", []))


static func for_level(level: String, base: Dictionary, sources: Dictionary = {}) -> Dictionary:
	var key := level.to_upper()
	if key == "AZQ01":
		var result := base.duplicate()
		if _upland_shoreline == null:
			_upland_shoreline = _surface_mask(UPLAND_BOUNDS, UPLAND_REGIONS)
		var layer := _surface_layer(UPLAND_BOUNDS, 3.738, _upland_shoreline)
		layer["amplitude"] = 0.018
		result["surface_layers"] = [layer]
		return result
	if key in ["GRANNY", "CCERACUT", "CCINTRO", "CCEND"] and not base.is_empty():
		var result := base.duplicate()
		result["water_runs"] = GRANWICH_RUNS
		# The intro and ending reuse both beds but use a different pond mesh.
		if key in ["CCINTRO", "CCEND"]:
			result.erase("patches")
		return result
	if key == "AZCASG05" and not sources.is_empty():
		var result := {
			"water_style": "river", "tone": Color("#4c657f"), "sky": Color("#879ca7"),
			"direction": Vector2(0.37, 0.93), "speed": 1.07, "frequency": 2.7, "amplitude": 0.007,
			"wave_contrast": 0.37, "surface_opacity": 0.76,
			"reflection_enabled": false, "authored_surfaces": sources.get("sheets", []),
		}
		if not result.authored_surfaces.is_empty():
			# The original spout lands in the raised basin at world1/link270.
			result["surface_impacts"] = [{
				"position": Vector3(12.58, 0.225, -15.56), "size": Vector2(0.35, 0.42),
				"foam": Color("#a7c7da"),
			}]
		if not sources.get("rim", []).is_empty():
			if _monkey_pool_shoreline == null:
				_monkey_pool_shoreline = _surface_mask(MONKEY_POOL_BOUNDS, [MONKEY_POOL_OUTLINE])
			result["surface_layers"] = [_surface_layer(MONKEY_POOL_BOUNDS, -0.267, _monkey_pool_shoreline)]
		return result
	if key == "VICASG04" and not sources.get("rim", []).is_empty():
		if _ice_pool_shoreline == null:
			var outline := WaterGeometry.outer_ripple_outline(sources["rim"])
			if outline.size() < 3:
				return base
			_ice_pool_shoreline = _surface_mask(ICE_POOL_BOUNDS, [Array(outline)])
		var layer := _surface_layer(ICE_POOL_BOUNDS, 2.62, _ice_pool_shoreline)
		layer.merge({
			"water_style": "moon", "tone": Color("#274b68"), "sky": Color("#82a2bc"),
			"direction": Vector2(0.34, 0.94), "speed": 0.81, "frequency": 2.45,
			"amplitude": 0.016, "surface_opacity": 0.87, "reflection_enabled": false,
		})
		return layer
	if key == "TRCA01":
		var result: Dictionary = EXTRA[key].duplicate()
		if _moat_shoreline == null:
			_moat_shoreline = _surface_mask(MOAT_BOUNDS, [MOAT_OUTLINE])
		var layer := _surface_layer(MOAT_BOUNDS, -0.026, _moat_shoreline)
		layer.merge({
			"water_style": "nocturnal_pond", "tone": Color("#27475d"), "sky": Color("#667f9b"),
			"speed": 0.88, "frequency": 2.04, "amplitude": 0.017,
		}, true)
		result["surface_layers"] = [layer]
		return result
	if key == "TRR01":
		var result: Dictionary = EXTRA[key].duplicate()
		var shoreline := RiverCoverage.texture()
		if shoreline != null:
			var bounds: Rect2 = RiverCoverage.BOUNDS
			result["shoreline_mask"] = shoreline
			result["patches"] = [[
				Vector3(bounds.position.x, 5.0, bounds.position.y),
				Vector3(bounds.end.x, 5.0, bounds.position.y),
				Vector3(bounds.position.x, 5.0, bounds.end.y),
			]]
			return result
		var bank_strip: Array = []
		for row: Array in RIVER_EAST_BANK_ROWS:
			bank_strip.append([Vector3(row[1], 5.0, row[0]), Vector3(row[2], 5.0, row[0])])
		result["bank_strips"] = [bank_strip]
		return result
	if key == "VIQ02":
		var result: Dictionary = EXTRA[key].duplicate()
		# The two dock rooms are offset copies. Their local water sits at
		# different heights. The arrival island in room 2 starts at Y=0,
		# another 16 m beyond its near water. A single lower sea closes the
		# view to both shores while their original contacts stay independent.
		result["contact_patches"] = result["patches"]
		result["edge_width"] = .19
		result["edge_height_drop"] = .39
		result["surface_layers"] = [{
			"patches": [[Vector3(-156,-.043,-150), Vector3(156,-.043,-150), Vector3(-156,-.043,150)]],
			"force_coverage": true, "render_priority": 5, "amplitude": .018,
			"edge_height_drop":0.0, "haze_distances": Vector2(5.0,47.0), "haze_color": Color("#394762"),
		}]
		return result
	if EXTRA.has(key):
		return EXTRA[key]
	if key == "VICA01" and not base.is_empty():
		var result := base.duplicate()
		# The scenic ocean stretches to the horizon. Only the original harbour volume
		# reaches the player's feet.
		result["contact_patches"] = [[Vector3(-1.975,-1.405,1.155), Vector3(-1.804,-1.405,11.319),
			Vector3(8.188,-1.405,0.984), Vector3(8.359,-1.405,11.148)]]
		return result
	if key == "VIQ01" and not base.is_empty():
		var result := base.duplicate(true)
		var patches: Array = result.get("patches", [])
		patches.append(MOON_INLAND)
		result["contact_patches"] = [MOON_INLAND, [Vector3(8.196,-1.35,1.856),
			Vector3(32.196,-1.35,1.856), Vector3(8.196,-1.35,-10.144)]]
		result["patches"] = patches
		return result
	return base


static func _surface_layer(bounds: Rect2, elevation: float, mask: ImageTexture) -> Dictionary:
	return {"shoreline_mask": mask, "patches": [[
		Vector3(bounds.position.x, elevation, bounds.position.y),
		Vector3(bounds.end.x, elevation, bounds.position.y),
		Vector3(bounds.position.x, elevation, bounds.end.y),
	]]}


static func _surface_mask(bounds: Rect2, regions: Array) -> ImageTexture:
	var dimensions := Vector2i((bounds.size * 24.0).ceil())
	var step := bounds.size / Vector2(dimensions)
	var pixels := PackedByteArray()
	pixels.resize(dimensions.x * dimensions.y)
	for region: Array in regions:
		var outline := PackedVector2Array(region)
		# Three corners can also describe an authored parallelogram.
		if outline.size() == 3:
			outline.insert(2, outline[1] + outline[2] - outline[0])
		var portion := Rect2(outline[0], Vector2.ZERO)
		for vertex: Vector2 in outline:
			portion = portion.expand(vertex)
		portion = portion.intersection(bounds)
		var begin := ((portion.position - bounds.position) / step).floor()
		var end := ((portion.end - bounds.position) / step).ceil()
		for row in range(int(begin.y), int(end.y)):
			for column in range(int(begin.x), int(end.x)):
				var position := bounds.position + (Vector2(column, row) + Vector2(0.5, 0.5)) * step
				if Geometry2D.is_point_in_polygon(position, outline):
					pixels[row * dimensions.x + column] = 255
	return ImageTexture.create_from_image(
		Image.create_from_data(dimensions.x, dimensions.y, false, Image.FORMAT_R8, pixels))

