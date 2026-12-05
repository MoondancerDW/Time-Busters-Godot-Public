extends Node3D
## Optional visual layers on authored scene coordinates. These nodes have no colliders.
##
## The simulation only supplies time and the installed level name. Per-camera color
## and weather orientation are evaluated in the shader, including split views.

const WaterSystem = preload("res://remaster/visuals/water_system.gd")
const WaterProfiles = preload("res://remaster/visuals/water_profiles.gd")
const WeatherShader = preload("res://remaster/visuals/weather.gdshader")
const WeatherCoverage = preload("res://remaster/visuals/weather_coverage.gd")
const ReedsShader = preload("res://remaster/visuals/reeds.gdshader")
const GlowShader = preload("res://remaster/visuals/pavement_glow.gdshader")
const ChimneySmoke := preload("res://remaster/visuals/chimney_smoke.gd")
const TemporalThresholds = preload("res://remaster/visuals/temporal_thresholds.gd")
const BankTree = preload("res://remaster/visuals/bank_tree.gd")
const Fjord = preload("res://remaster/visuals/fjord.gd")
const FountainVisual = preload("res://remaster/visuals/fountain_visual.gd")

# Each water patch records the first corner and two adjacent corners of an
# independently observed surface. A profile also controls palette and current.
const WATER := {
	"GRANNY": {
		"tone": Color("#33706d"), "sky": Color("#92b9a3"),
		"direction": Vector2(0.83, 0.55), "frequency": 2.3, "speed": 0.68, "roughness": 0.12, "strength": 0.42,
		"reflection_blur": 2.25,
		"patches": [[Vector3(19.028, 1.14, -3.455), Vector3(25.028, 1.14, -3.455), Vector3(19.028, 1.14, -11.955)]],
	},
	"AZQ01": {
		"tone": Color("#2d7562"), "sky": Color("#add5a1"),
		"direction": Vector2(0.23, 0.97), "frequency": 2.55, "speed": 2.05, "roughness": 0.27, "strength": 0.46,
		"patches": [
			[Vector3(18.825, -0.176, -11.906), Vector3(25.325, -0.176, -11.906), Vector3(18.825, -0.176, -18.106)],
			[Vector3(5.658, -0.201, 2.136), Vector3(14.158, -0.201, 2.136), Vector3(5.658, -0.201, -7.864)],
		],
	},
	"VICA01": {
		"tone": Color("#185b78"), "sky": Color("#88adb8"),
		"direction": Vector2(0.33, 0.94), "frequency": 1.37, "speed": 1.22, "roughness": 0.38, "strength": 0.48,
		"patches": [[Vector3(-11.4, -1.405, 1.04), Vector3(11.4, -1.405, 1.04), Vector3(-100.0, -1.405, 120.0), Vector3(100.0, -1.405, 120.0)]],
	},
	"VIQ01": {
		"tone": Color("#132c47"), "sky": Color("#576f92"),
		"direction": Vector2(0.89, 0.44), "frequency": 1.51, "speed": 1.22, "roughness": 0.31, "strength": 0.88,
		"patches": [[Vector3(-24.0, -1.35, -10.144), Vector3(126.0, -1.35, -10.144), Vector3(-24.0, -1.35, 113.0)]],
	},
	"ARCA04": {
		"tone": Color("#2a8d9b"), "sky": Color("#e8c398"),
		"direction": Vector2(0.18, 0.98), "frequency": 3.5, "speed": 0.92, "roughness": 0.15, "strength": 0.34,
		"patches": [[Vector3(7.468, -5.25, 22.177), Vector3(12.468, -5.25, 22.177), Vector3(7.468, -5.25, 7.177)]],
	},
	"TRQ01": {
		"tone": Color("#326b64"), "sky": Color("#abbeb0"),
		"direction": Vector2(0.68, 0.74), "frequency": 3.2, "speed": 0.89, "roughness": 0.12, "strength": 0.29,
		"patches": [[Vector3(-5.974, -0.197, -8.463), Vector3(-2.974, -0.197, -8.463), Vector3(-5.974, -0.197, -12.464)]],
	},
	"TRQ02": {
		"tone": Color("#253951"), "sky": Color("#8799ae"),
		"direction": Vector2(0.68, 0.74), "frequency": 3.2, "speed": 0.69, "roughness": 0.14, "strength": 0.43,
		"patches": [[Vector3(-5.974, -0.2, -8.463), Vector3(-2.974, -0.2, -8.463), Vector3(-5.974, -0.2, -12.464)]],
	},
}

# Weather lives in world-space volumes, so it is consistent across both views
# and can be kept outside interiors without a camera-following snow cloud.
const WEATHER := {
	"VICA01": [AABB(Vector3(-2.0, -1.32, 0.9), Vector3(9.0, 3.1, 8.2)), true, 146, Color("#d4e3ed")],
	"VIQ01": [AABB(Vector3(8.6, -1.2, -9.9), Vector3(21.8, 5.6, 11.7)), true, 230, Color("#b8cbe5")],
}
const RAIN := {"TRCA01": [0.54, 4.5, Color("#bdc9df")]}

const REEDS := {
	"GRANNY": [
		[Vector3(19.13, 1.20, -3.91), 0.21, 24, Color("#49692d"), Color("#8d9e40")],
		[Vector3(19.24, 1.20, -4.26), 0.24, 27, Color("#486633"), Color("#869642")],
	],
	"AZQ01": [
		[Vector3(5.74, -0.11, -5.2), 0.31, 26, Color("#3a6534"), Color("#87b556")],
		[Vector3(5.77, -0.11, -5.73), 0.27, 19, Color("#35592b"), Color("#78a851")],
	],
}

const PAVEMENT_GLOW := {
	"TRCA01": [
		[Vector3(-10.27, 1.157, 3.70), Vector2(1.1, 0.64), Color("#d99655")],
		[Vector3(-11.70, 1.157, 3.47), Vector2(1.38, 0.84), Color("#dfa565")],
	],
}

var _level: String = ""
var _enabled: bool = false
var _weather_enabled: bool = true
var _water_enabled: bool = true
var _lighting_enabled: bool = true
var _time: float = 0.0
var _rain_origins := PackedVector3Array()
var _thresholds: TemporalThresholds
var _bank_tree: Node3D
var _current_layers: Array[Node3D] = []
var _animated_materials: Array[ShaderMaterial] = []
var _rng := RandomNumberGenerator.new()
var _fjord: Node3D
var _water: Node3D
var _water_sources: Dictionary = {}
var _water_context: Node3D
var _water_views: Array = []
var _fountain: Node3D
var _fountain_scene: Dictionary = {}

var _smoke: ChimneySmoke
var _smoke_zones := PackedInt32Array()
var _smoke_masks := {}

func present_world_zones(visible: PackedInt32Array, masks: Dictionary = {}) -> void:
	_smoke_zones = visible
	_smoke_masks = masks
	if is_instance_valid(_smoke):
		_smoke.show_zones(visible, masks)

func required_far() -> float:
	return 235.0 if is_instance_valid(_fjord) else 0.0

func set_water_views(scene: Node3D, cameras: Array) -> void:
	_water_context = scene
	_water_views = cameras
	if is_instance_valid(_water):
		_water.set_reflection_context(scene, cameras)


func configure(enabled: bool, weather: bool, lighting: bool, water: bool = true) -> void:
	if enabled == _enabled and weather == _weather_enabled and lighting == _lighting_enabled and water == _water_enabled:
		return
	_enabled = enabled
	_weather_enabled = weather
	_lighting_enabled = lighting
	_water_enabled = water
	_build_layers()


func set_level(level: String, scene: Dictionary = {}) -> void:
	var normalized := level.strip_edges().to_upper()
	_water_sources = WaterProfiles.select_sources(normalized, scene)
	_fountain_scene = scene if normalized == "AZBOSS01" else {}
	if _level == normalized:
		if is_instance_valid(_fountain):
			_fountain.configure(_fountain_scene)
		return
	_level = normalized
	_time = 0.0
	_rain_origins.clear()
	if RAIN.has(_level):
		_rain_origins = WeatherCoverage.rain_origins(scene.get("static_meshes", []), RAIN[_level][0])
	_build_layers()


func present(frame: Dictionary) -> void:
	var tick: int = int(frame.get("tick", -1))
	if tick >= 0:
		set_presentation_time(tick / 30.0)
	if is_instance_valid(_fountain):
		_fountain.present(frame)


func present_water_contacts(frame: Dictionary, actors: Dictionary, sound: bool) -> void:
	if is_instance_valid(_water):
		_water.present_contacts(frame,actors,sound)
	if is_instance_valid(_fountain):
		_fountain.present_contacts(frame,sound)


func set_presentation_time(seconds: float) -> void:
	if is_equal_approx(seconds, _time):
		return
	_time = seconds
	for material: ShaderMaterial in _animated_materials:
		material.set_shader_parameter("phase_seconds", _time)
	if is_instance_valid(_water):
		_water.set_phase(_time)
	if is_instance_valid(_fountain):
		_fountain.set_phase(_time)
	if is_instance_valid(_bank_tree):
		_bank_tree.set_phase(_time)
	if is_instance_valid(_thresholds):
		_thresholds.set_phase(_time)
	if is_instance_valid(_smoke):
		_smoke.set_phase(_time)


func _build_layers() -> void:
	for layer: Node3D in _current_layers:
		remove_child(layer)
		layer.queue_free()
	_current_layers.clear()
	_animated_materials.clear()
	_smoke = null
	_thresholds = null
	_bank_tree = null
	_fjord = null
	_water = null
	_fountain = null
	if not _enabled:
		return
	_rng.seed = _level.hash()
	if _level in ["VICA01", "VIQ01"]:
		var moon := _level == "VIQ01"
		var datum := Vector3(14.72, -1.35, 0.93) if moon else Vector3(-0.49, -1.405, 4.08)
		var heading := Vector3(4.63, 0, 4.77) if moon else Vector3(1.67, 0, 1.69)
		_fjord = Fjord.new().build(self, datum, heading, moon)
		_current_layers.append(_fjord)
	var authored_water_level := "GRANNY" if _level in ["CCERACUT", "CCINTRO", "CCEND"] else _level
	var water_profile := WaterProfiles.for_level(_level, WATER.get(authored_water_level, {}), _water_sources)
	if _water_enabled and not water_profile.is_empty():
		if _weather_enabled and _level in ["TRCA01", "TRQ02"]:
			water_profile = water_profile.duplicate()
			water_profile["rain_amount"] = 1.0 if _level == "TRCA01" else 0.46
		_add_water(water_profile)
	if _water_enabled and not _fountain_scene.is_empty():
		_fountain = FountainVisual.new()
		_fountain.name = "TempleFountain"
		_register(_fountain)
		_fountain.configure(_fountain_scene)
		_fountain.set_phase(_time)
	if _weather_enabled and WEATHER.has(_level):
		_add_weather(WEATHER[_level])
	if _weather_enabled and not _rain_origins.is_empty():
		_add_rain(RAIN[_level])
	if REEDS.has(_level):
		for config: Array in REEDS[_level]:
			_add_reeds(config)
	if _level == "GRANNY":
		_thresholds = TemporalThresholds.new()
		_thresholds.name = "EraThresholds"
		_register(_thresholds)
		_thresholds.build()
		_thresholds.set_phase(_time)
		_bank_tree = BankTree.new()
		_bank_tree.name = "PondWillow"
		_bank_tree.position = Vector3(20.0, 1.50, -4.55)
		_register(_bank_tree)
		_bank_tree.build(_lighting_enabled)
		_bank_tree.set_phase(_time)
	if ChimneySmoke.MOUTHS.has(_level):
		_smoke=ChimneySmoke.new()
		_smoke.name="ChimneySmoke"
		_register(_smoke)
		_smoke.build(_level)
		_smoke.set_phase(_time)
		_smoke.show_zones(_smoke_zones,_smoke_masks)
	if _lighting_enabled and PAVEMENT_GLOW.has(_level):
		for config: Array in PAVEMENT_GLOW[_level]:
			_add_pavement_glow(config)


func _animated(shader: Shader) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("phase_seconds", _time)
	_animated_materials.append(material)
	return material


func _register(layer: Node3D) -> void:
	add_child(layer)
	_current_layers.append(layer)


func _static_effect(mesh: Mesh, material: ShaderMaterial, label: String) -> MeshInstance3D:
	var effect := MeshInstance3D.new()
	effect.name = label
	effect.mesh = mesh
	effect.material_override = material
	effect.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_register(effect)
	return effect


func _add_water(config: Dictionary) -> void:
	_water = WaterSystem.new()
	_water.name = "RegionalRipples"
	_register(_water)
	_water.configure(_level, config)
	_water.set_phase(_time)
	if is_instance_valid(_water_context):
		_water.set_reflection_context(_water_context, _water_views)


func _add_weather(config: Array) -> void:
	var area: AABB = config[0]
	var material := _animated(WeatherShader)
	material.set_shader_parameter("fall_distance", area.size.y)
	material.set_shader_parameter("snowfall", config[1])
	material.set_shader_parameter("tint", config[3])
	var sprite := QuadMesh.new()
	sprite.size = Vector2(2.0, 2.0)
	var pool := _instanced_effect(sprite, material, config[2], area.grow(0.4), "LocalWeather")
	for i: int in range(pool.instance_count):
		var centre := Vector3(_rng.randf_range(area.position.x, area.end.x), area.position.y,
			_rng.randf_range(area.position.z, area.end.z))
		pool.set_instance_transform(i, Transform3D(Basis.IDENTITY, centre))
		pool.set_instance_custom_data(i, Color(_rng.randf(), _rng.randf(), _rng.randf()))


func _add_rain(config: Array) -> void:
	var volume := AABB(_rain_origins[0], Vector3.ZERO)
	for point: Vector3 in _rain_origins:
		volume = volume.expand(point)
	var height: float = config[1]
	volume.size.y += height
	var material := _animated(WeatherShader)
	material.set_shader_parameter("fall_distance", height)
	material.set_shader_parameter("snowfall", false)
	material.set_shader_parameter("tint", config[2])
	var sprite := QuadMesh.new()
	sprite.size = Vector2(2.0, 2.0)
	var pool := _instanced_effect(sprite, material, _rain_origins.size(), volume.grow(0.4), "LocalWeather")
	for index: int in range(_rain_origins.size()):
		pool.set_instance_transform(index, Transform3D(Basis.IDENTITY, _rain_origins[index]))
		pool.set_instance_custom_data(index, Color(_rng.randf(), _rng.randf(), _rng.randf()))


func _add_reeds(config: Array) -> void:
	var origin: Vector3 = config[0]
	var spread: float = config[1]
	var material := _animated(ReedsShader)
	material.set_shader_parameter("shady", config[3])
	material.set_shader_parameter("bright", config[4])
	var blade := SurfaceTool.new()
	blade.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p: Vector2 in [Vector2(-0.018, 0.0), Vector2(0.021, 0.0), Vector2(0.018, 0.18),
			Vector2(-0.018, 0.0), Vector2(0.018, 0.18), Vector2(-0.012, 0.18),
			Vector2(-0.012, 0.18), Vector2(0.018, 0.18), Vector2(0.064, 0.41)]:
		blade.set_uv(Vector2(remap(p.x, -0.018, 0.064, 0.0, 1.0), p.y / 0.41))
		blade.add_vertex(Vector3(p.x, p.y, p.y * p.y * 0.28))
	var extents := Vector3(spread + 0.45, 0.75, spread + 0.45)
	var pool := _instanced_effect(blade.commit(), material, config[2],
		AABB(origin - Vector3(extents.x, 0.1, extents.z), extents * Vector3(2.0, 1.0, 2.0)), "WindblownReeds")
	for i: int in range(pool.instance_count):
		var angle := _rng.randf_range(0.0, TAU)
		var radius := spread * sqrt(_rng.randf())
		var root_position := origin + Vector3(cos(angle) * radius, _rng.randf_range(-0.012, 0.012), sin(angle) * radius)
		var basis := Basis(Vector3.UP, _rng.randf_range(0.0, TAU)).scaled(Vector3(
			_rng.randf_range(0.61, 1.15), _rng.randf_range(0.46, 1.14), 1.0))
		pool.set_instance_transform(i, Transform3D(basis, root_position))
		pool.set_instance_custom_data(i, Color(_rng.randf(), 0.0, 0.0))


func _instanced_effect(mesh: Mesh, material: ShaderMaterial, count: int, bounds: AABB, label: String) -> MultiMesh:
	var pool := MultiMesh.new()
	pool.transform_format = MultiMesh.TRANSFORM_3D
	pool.use_custom_data = true
	pool.mesh = mesh
	pool.instance_count = count
	pool.custom_aabb = bounds
	var instance := MultiMeshInstance3D.new()
	instance.name = label
	instance.multimesh = pool
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_register(instance)
	return pool


func _add_pavement_glow(config: Array) -> void:
	var patch := PlaneMesh.new()
	patch.size = config[1]
	var material := _animated(GlowShader)
	material.set_shader_parameter("tint", config[2])
	var light := _static_effect(patch, material, "LanternLight")
	light.position = config[0]

