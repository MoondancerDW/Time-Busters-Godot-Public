extends RefCounted
## A repeating painted surface for generated wood and glazed clay. Original
## native textures use their own texture pipeline. Cache once per material.
const BarkShader = preload("res://remaster/visuals/tree_bark.gdshader")

static var _textures: Dictionary = {}

static func bark(tint: Color, ambient_floor: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = BarkShader
	material.set_shader_parameter("bark_tint", tint)
	material.set_shader_parameter("ambient_floor", ambient_floor)
	return material

static func apply(material: StandardMaterial3D, family: String, level: String) -> void:
	material.albedo_texture = texture(family)
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	# Match the baked native fill for the same street. Nighttime surfaces stay
	# cool even where the lamp glass supplies a warm local accent.
	if level.begins_with("TR"):
		material.albedo_color = Color("#71829e")
	elif level.begins_with("VI"):
		material.albedo_color = Color("#c0b49a")
	else:
		material.albedo_color = Color("#d0beb0")
	material.emission_enabled = false

static func texture(kind: String) -> Texture2D:
	if _textures.has(kind):
		return _textures[kind]
	var path := "res://remaster/visuals/surface_library/prop_%s.webp" % kind
	var image := Image.new()
	if image.load_webp_from_buffer(FileAccess.get_file_as_bytes(path)) != OK:
		push_error("Cannot load painted scenery material " + path)
		return null
	image.generate_mipmaps()
	var result := ImageTexture.create_from_image(image)
	_textures[kind] = result
	return result
