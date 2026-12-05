extends RefCounted
## Material for the vertex-painted golden idol. Its original neutral 4x4 carrier
## has no authored relief, so the grain follows the casting in object space.
const CAST_METAL := preload("res://remaster/visuals/cast_metal.gdshader")
const PROFILE := {"AZQ01": {239: 378}}
var _material: ShaderMaterial
var _bound_paint: Texture2D
var _casting_origin := Vector3.INF

func for_part(level: String, source_id: int, data: Dictionary, spec: Dictionary, position: Vector3, albedo: Texture2D) -> Material:
	if int(PROFILE.get(level, {}).get(source_id, -1)) != int(data.get("texture", -2)):
		return null
	if int(spec.get("width", 0)) != 4 or int(spec.get("height", 0)) != 4:
		return null
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = CAST_METAL
		_material.set_meta("can_light", true)
	if _casting_origin != position:
		_casting_origin = position
		_material.set_shader_parameter("origin", position)
	if _bound_paint != albedo:
		_bound_paint = albedo
		_material.set_shader_parameter("base_paint", albedo)
	return _material
