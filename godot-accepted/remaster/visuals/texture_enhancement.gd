extends RefCounted
## Resolve each authored RGBA cell once before PC blending or 2-D atlas slicing.
const Library := "res://remaster/visuals/surface_library/v5/painted_surfaces"
const PcTranslucency := preload("res://reference/pc_translucency.gd")
const OVERRIDE_LIMIT := 2048

var _index: Dictionary = {}
var _pack: FileAccess
var _keys := PackedStringArray()
var _specs: Array = []
var _enhanced := {}
var _shared := {}
var _mipmaps := {}
var _ui_gamma := {}

func configure(textures: Array) -> void:
	clear()
	if _pack == null and FileAccess.file_exists(Library + ".tbpack"):
		_pack = FileAccess.open(Library + ".tbpack", FileAccess.READ)
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(Library + ".json"))
		if parsed is Dictionary:
			_index = parsed
	_specs = textures
	_keys.resize(textures.size())
	for i: int in textures.size():
		var spec: Dictionary = textures[i]
		var hash_context := HashingContext.new()
		hash_context.start(HashingContext.HASH_SHA256)
		hash_context.update(spec.rgba)
		_keys[i] = "%dx%d-%s" % [spec.width, spec.height, hash_context.finish().hex_encode().left(24)]

func key_for(slot: int) -> String:
	return _keys[slot] if slot >= 0 and slot < _keys.size() else ""

func clear() -> void:
	_keys.clear()
	_specs = []
	_enhanced.clear()
	_shared.clear()
	_mipmaps.clear()
	_ui_gamma.clear()

func material_texture(source: Texture2D, level: String, language: String, slot: int, enhanced: bool, mode := -1) -> Texture2D:
	if mode > 3:
		mode = -1
	var cache_key := "%s/%s/%d/%d" % [level, language, slot, mode]
	var cache := _enhanced if enhanced else _mipmaps
	if cache.has(cache_key):
		return cache[cache_key]
	var image: Image
	var origin := "native"
	var content_key := key_for(slot)
	if enhanced:
		image = _read_override(source, level, language, slot)
		if image != null:
			origin = "override"
		else:
			if mode < 0 and _shared.has(content_key):
				cache[cache_key] = _shared[content_key]
				return cache[cache_key]
			image = _painted(content_key)
			origin = "bank"
	if image == null:
		if slot >= 0 and slot < _specs.size() and (enhanced or mode < 0):
			var spec: Dictionary = _specs[slot]
			image = Image.create_from_data(spec.width, spec.height, false, Image.FORMAT_RGBA8, spec.rgba)
		else:
			image = source.get_image()
			if image != null and not enhanced:
				image = image.duplicate() as Image
		if image != null and enhanced:
			image = reconstruct_unlisted(image)
			origin = "fallback"
	var result := source
	if image != null and not image.is_empty():
		image.clear_mipmaps()
		if enhanced and mode >= 0:
			image.convert(Image.FORMAT_RGBA8)
			var rgba := image.get_data()
			if origin != "override" and slot >= 0 and slot < _specs.size() and _specs[slot].has("pc_raw_rgba"):
				_restore_raw_palette(rgba, image.get_size(), _specs[slot])
			PcTranslucency.convert_pixels(rgba, mode)
			image.set_data(image.get_width(), image.get_height(), false, Image.FORMAT_RGBA8, rgba)
		if image.detect_alpha() != Image.ALPHA_NONE:
			image.fix_alpha_edges()
		image.generate_mipmaps()
		result = ImageTexture.create_from_image(image)
		result.set_meta("remaster_texture_source", origin)
		if origin == "bank" and mode < 0:
			_shared[content_key] = result
	cache[cache_key] = result
	return result

# Blending uses the PC's pre-brightness palette. Reapply the original small
# per-texel correction to the restored painting before deriving RGB/opacity.
static func _restore_raw_palette(rgba: PackedByteArray, size: Vector2i, spec: Dictionary) -> void:
	var visible: PackedByteArray = spec.rgba
	var raw: PackedByteArray = spec.pc_raw_rgba
	var delta := PackedByteArray()
	delta.resize(visible.size())
	for offset in range(0, visible.size(), 4):
		for channel in 3:
			delta[offset + channel] = clampi(128 + raw[offset + channel] - visible[offset + channel], 0, 255)
		delta[offset + 3] = 255
	var field := Image.create_from_data(spec.width, spec.height, false, Image.FORMAT_RGBA8, delta)
	field.resize(size.x, size.y, Image.INTERPOLATE_BILINEAR)
	delta = field.get_data()
	for offset in range(0, rgba.size(), 4):
		for channel in 3:
			rgba[offset + channel] = clampi(rgba[offset + channel] + delta[offset + channel] - 128, 0, 255)

# This curve belongs to the native canvas renderer. Apply it after resolving
# the painting so both enhanced and original HUD cells keep their native tint.
func ui_texture(source: Texture2D, level: String, language: String, slot: int, enhanced: bool, gamma_value: float) -> Texture2D:
	var texture := material_texture(source, level, language, slot, true) if enhanced else source
	if not is_finite(gamma_value) or gamma_value <= 0.0 or is_equal_approx(gamma_value, 1.0):
		return texture
	var corrected_textures: Dictionary = _ui_gamma.get_or_add(gamma_value, {})
	if corrected_textures.has(texture):
		return corrected_textures[texture]
	# Some rendering backends return a shared CPU image on readback.
	var source_image := texture.get_image()
	if source_image == null:
		return texture
	var image := source_image.duplicate() as Image
	image.clear_mipmaps()
	image.convert(Image.FORMAT_RGBA8)
	var curve := PackedByteArray()
	curve.resize(256)
	for value in 256:
		curve[value] = clampi(int(floor(256.0 * pow(value / 256.0, gamma_value))), 0, 255)
	var rgba := image.get_data()
	for pixel in range(0, rgba.size(), 4):
		for channel in 3:
			rgba[pixel + channel] = curve[rgba[pixel + channel]]
	image.set_data(image.get_width(), image.get_height(), false, Image.FORMAT_RGBA8, rgba)
	if enhanced:
		image.generate_mipmaps()
	var corrected := ImageTexture.create_from_image(image)
	corrected_textures[texture] = corrected
	return corrected

# Unlisted local content still receives a filtered enlargement. Every shipped
# bank key resolves through the archive; this path is also used without a pack.
static func reconstruct_unlisted(source: Image) -> Image:
	var result := source.duplicate() as Image
	result.clear_mipmaps()
	result.convert(Image.FORMAT_RGBA8)
	if result.detect_alpha() != Image.ALPHA_NONE:
		result.fix_alpha_edges()
	var factor := 4 if maxi(result.get_width(), result.get_height()) <= 256 else 2
	result.resize(result.get_width() * factor, result.get_height() * factor, Image.INTERPOLATE_LANCZOS)
	return result

func _painted(key: String) -> Image:
	if _pack == null or not _index.has(key):
		return null
	var record: Array = _index[key]
	_pack.seek(int(record[0]))
	var image := Image.new()
	if image.load_webp_from_buffer(_pack.get_buffer(int(record[1]))) != OK:
		push_error("Unable to decode remaster texture " + key)
		return null
	return image

func _read_override(source: Texture2D, level: String, language: String, slot: int) -> Image:
	if not level.is_valid_identifier() or language not in ["RU", "EN"]:
		return null
	var source_size := Vector2i(source.get_size())
	for group: String in [language, "shared"]:
		var path := "user://remaster/textures/%s/%s/%d.png" % [group, level, slot]
		if not FileAccess.file_exists(path):
			continue
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null or file.get_length() > 16 * 1024 * 1024:
			continue
		var image := Image.new()
		if image.load_png_from_buffer(file.get_buffer(file.get_length())) != OK:
			continue
		if image.detect_alpha() != Image.ALPHA_NONE:
			var original_alpha := bool(_specs[slot].get("has_alpha", false)) if slot >= 0 and slot < _specs.size() else source.get_image().detect_alpha() != Image.ALPHA_NONE
			if not original_alpha:
				continue
		var size := image.get_size()
		if maxi(size.x, size.y) <= OVERRIDE_LIMIT and size.x * source_size.y == size.y * source_size.x:
			return image
	return null
