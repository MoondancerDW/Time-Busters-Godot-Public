extends Node3D
## Lighting for presentation geometry. The light nodes have no gameplay collision.
## Profiles preserve the imported vertex tint and use one shadow map light per view.

const PROFILES := {
	"garden": [Color("#ffe8bf"), Vector3(-51.0, -31.0, 0.0), 0.64, 1.08, 23.0],
	"sunstone": [Color("#ffce8e"), Vector3(-20.0, -104.0, 0.0), 0.90, 1.42, 26.0],
	"jungle": [Color("#e7edba"), Vector3(-47.0, -22.0, 0.0), 0.68, 0.94, 20.0],
	"temple": [Color("#f5c994"), Vector3(-65.0, 25.0, 0.0), 0.66, 0.77, 17.0],
	"ember": [Color("#f6b477"), Vector3(-64.0, -26.0, 0.0), 0.75, 0.68, 14.0],
	"coast": [Color("#e8edff"), Vector3(-39.0, -26.0, 0.0), 0.66, 1.15, 25.0],
	"glacier": [Color("#c5ddff"), Vector3(-45.0, 32.0, 0.0), 0.72, 0.99, 22.0],
	"fjord_night": [Color("#b4cfff"), Vector3(-43.0, 34.0, 0.0), 0.74, 0.84, 24.0],
	"keep": [Color("#cad7ff"), Vector3(-64.0, 19.0, 0.0), 0.72, 0.73, 15.0],
	"winter_arena": [Color("#bdcfff"), Vector3(-44.0, 26.0, 0.0), 0.83, 1.12, 21.0],
	"sand": [Color("#ffd6a4"), Vector3(-38.0, 34.0, 0.0), 0.64, 1.17, 26.0],
	"court": [Color("#ebd1aa"), Vector3(-63.0, -26.0, 0.0), 0.70, 0.82, 18.0],
	"bath": [Color("#bce7ed"), Vector3(-61.0, 43.0, 0.0), 0.72, 0.77, 16.0],
	"street_night": [Color("#a8c8fa"), Vector3(-48.0, -40.0, 0.0), 0.75, 0.75, 22.0],
	"vault": [Color("#dac7df"), Vector3(-65.0, -20.0, 0.0), 0.74, 0.68, 15.0],
}

const SCENES := {
	"GRANNY": "garden",
	"AZCA01": "sunstone", "AZCASG01": "temple", "AZCASG02": "temple",
	"AZCASG03": "temple", "AZCASG04": "temple", "AZCASG05": "jungle",
	"AZQ01": "jungle", "AZQ02": "jungle", "AZR01": "ember",
	"AZBOSS01": "temple", "AZBOSS02": "ember",
	"VICA01": "coast", "VICASG01": "glacier", "VICASG02": "keep",
	"VICASG03": "fjord_night", "VICASG04": "glacier", "VICASG05": "keep",
	"VIQ01": "fjord_night", "VIQ02": "fjord_night", "VIR01": "glacier",
	"VIBOSS01": "keep", "VIBOSS02": "winter_arena",
	"ARCA01": "sand", "ARCA02": "ember", "ARCA03": "court", "ARCA04": "bath",
	"ARCA05": "court", "ARCASG01": "sand", "ARCASG02": "court",
	"ARCASG03": "court", "ARCASG04": "court", "ARQ01": "sand", "ARQ02": "bath",
	"ARR01": "sand", "ARBOSS01": "ember", "ARBOSS02": "court",
	"TRCA01": "street_night", "TRCA02": "vault", "TRCASG01": "street_night",
	"TRQ01": "garden", "TRQ02": "street_night", "TRR01": "street_night",
	"TRBOSS01": "vault", "TRBOSS02": "keep",
}

# Add nearby color from fixtures whose positions are inspected in the running game.
# The directional key provides the scene-wide dynamic shadows. Accent lights are
# deliberately bounded and do not allocate additional shadow maps.
const PRACTICALS := {
	"TRCA01": [
		[Vector3(-10.27, 2.41, 3.70), Color("#ffb06b"), 4.2, 1.72],
		[Vector3(-11.70, 2.24, 3.47), Color("#ef9760"), 3.2, 1.08],
	],
	"ARCA04": [[Vector3(10.15, -3.06, 14.88), Color("#73bfd4"), 5.1, 0.94]],
	"TRQ02": [[Vector3(-4.48, 1.87, -10.25), Color("#a1bbff"), 4.2, 0.69]],
}

var _key: DirectionalLight3D
var _accents := Node3D.new()
var _level := ""
var _enabled := false
var _shadow_coverage := INF
var _environments: Dictionary = {}


func _ready() -> void:
	_key = DirectionalLight3D.new()
	_key.name = "RemasterKey"
	_key.light_cull_mask = preload("res://remaster/visuals/room_visibility.gd").LIT_WORLD
	_key.shadow_caster_mask = 1
	_key.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	_key.light_specular = 0.24
	_key.shadow_enabled = true
	_key.shadow_bias = 0.18
	# Offset grazing stone surfaces in the shadow map while keeping caster contact.
	_key.shadow_normal_bias = 3.0
	_key.shadow_blur = 1.12
	_key.shadow_opacity = 0.84
	_key.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_key.directional_shadow_split_1 = 0.37
	_key.directional_shadow_fade_start = 0.78
	add_child(_key)
	_accents.name = "RemasterAccents"
	add_child(_accents)
	_refresh_key()


func set_level(level: String, bounds := AABB()) -> void:
	var normalized := level.strip_edges().to_upper()
	var coverage := maxf(bounds.size.x, bounds.size.z)
	var next_coverage := maxf(8.0, coverage * 1.25) if coverage > 0.0 else INF
	if _level == normalized and _shadow_coverage == next_coverage:
		return
	_level = normalized
	_shadow_coverage = next_coverage
	_refresh_key()
	_refresh_accents()
	_refresh_environments()


func set_enabled(enabled: bool) -> void:
	if _enabled == enabled:
		return
	_enabled = enabled
	_refresh_key()
	_refresh_environments()


func is_active() -> bool:
	return _enabled and SCENES.has(_level)


func key_direction() -> Vector3:
	return _key.global_basis.z.normalized() if is_instance_valid(_key) else Vector3.UP


func key_color() -> Color:
	return _key.light_color if is_instance_valid(_key) else Color.WHITE


func sunset_direction() -> Vector3:
	var style := String(SCENES.get(_level, ""))
	if style != "sunstone":
		return Vector3.ZERO
	var degrees: Vector3 = PROFILES[style][1]
	return Basis.from_euler(degrees * (PI / 180.0)).z


func _refresh_key() -> void:
	if not is_instance_valid(_key):
		return
	var active := is_active()
	_key.visible = active
	_accents.visible = active
	if active:
		var profile: Array = PROFILES[SCENES[_level]]
		_key.light_color = profile[0]
		_key.rotation_degrees = profile[1]
		_key.light_energy = profile[3]
		_key.directional_shadow_max_distance = minf(profile[4], _shadow_coverage)


func _refresh_accents() -> void:
	for child: Node in _accents.get_children():
		_accents.remove_child(child)
		child.queue_free()
	for params: Array in PRACTICALS.get(_level, []):
		var lamp := OmniLight3D.new()
		lamp.position = params[0]
		lamp.light_color = params[1]
		lamp.omni_range = params[2]
		lamp.light_energy = params[3]
		lamp.omni_attenuation = 1.36
		lamp.light_cull_mask = preload("res://remaster/visuals/room_visibility.gd").LIT_WORLD
		lamp.light_specular = 0.16
		_accents.add_child(lamp)


func apply_environment(environment: Environment) -> void:
	if environment == null:
		return
	if not _environments.has(environment):
		_environments[environment] = [
			environment.ambient_light_source, environment.ambient_light_color,
			environment.ambient_light_energy, environment.ambient_light_sky_contribution,
		]
	if is_active():
		var profile: Array = PROFILES[SCENES[_level]]
		environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		environment.ambient_light_color = Color.WHITE
		environment.ambient_light_energy = profile[2]
		environment.ambient_light_sky_contribution = 0.0
	else:
		var base: Array = _environments[environment]
		environment.ambient_light_source = base[0]
		environment.ambient_light_color = base[1]
		environment.ambient_light_energy = base[2]
		environment.ambient_light_sky_contribution = base[3]


func _refresh_environments() -> void:
	for environment: Environment in _environments:
		apply_environment(environment)


func apply_material(material: StandardMaterial3D, eligible: bool) -> void:
	if material == null or not eligible:
		return
	material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL if is_active() else BaseMaterial3D.SHADING_MODE_UNSHADED
	material.roughness = 0.93
	material.metallic_specular = 0.12
	material.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT


func apply_instance(instance: MeshInstance3D, eligible: bool) -> void:
	if instance == null:
		return
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if eligible and is_active() else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func generate_normals(vertices: PackedVector3Array, indices: PackedInt32Array) -> PackedVector3Array:
	var normals := PackedVector3Array()
	normals.resize(vertices.size())
	for j in range(0, indices.size() - 2, 3):
		var a := indices[j]
		var b := indices[j + 1]
		var c := indices[j + 2]
		if mini(a, mini(b, c)) < 0 or maxi(a, maxi(b, c)) >= vertices.size():
			continue
		# Godot's front faces have clockwise winding.
		var face := (vertices[c] - vertices[a]).cross(vertices[b] - vertices[a])
		normals[a] += face
		normals[b] += face
		normals[c] += face
	for i in range(normals.size()):
		var sum := normals[i]
		normals[i] = sum.normalized() if sum.length_squared() > 1e-16 else Vector3.UP
	return normals
