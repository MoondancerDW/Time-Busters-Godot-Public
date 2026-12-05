extends RefCounted
## The warm room and the edge bounce are both in the native ogee window's UVs.
## All repeated arches in a bank share this one mipmapped emission mask.
const TEXTURE_KEY := "64x64-26dfeccd819cd545650fdb70"
const MASK := "res://remaster/visuals/surface_library/palace_window_emission.webp"
static var _emission: Texture2D

static func apply(material: StandardMaterial3D, key: String, enabled: bool) -> void:
	if key != TEXTURE_KEY:
		return
	if enabled and _emission == null:
		var image := Image.new()
		if image.load_webp_from_buffer(FileAccess.get_file_as_bytes(MASK)) != OK:
			push_error("Cannot load the palace window light mask")
			return
		image.generate_mipmaps()
		_emission = ImageTexture.create_from_image(image)
	material.emission_enabled = enabled
	material.emission = Color.BLACK
	material.emission_texture = _emission if enabled else null
	material.emission_energy_multiplier = 1.13
