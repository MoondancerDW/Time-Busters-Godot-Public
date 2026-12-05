extends RefCounted
## Convert the native PC palette to the RGBA blend used by the renderer.

static func make_texture(spec: Dictionary, mode: int) -> ImageTexture:
	if mode < 0 or mode > 3:
		return null
	var width := int(spec.get("width", 0))
	var height := int(spec.get("height", 0))
	var source: Variant = spec.get("rgba")
	if width < 1 or height < 1 or not source is PackedByteArray:
		return null
	var rgba: PackedByteArray = source.duplicate()
	if rgba.size() != width * height * 4:
		return null
	convert_pixels(rgba, mode)
	return ImageTexture.create_from_image(Image.create_from_data(width, height, false, Image.FORMAT_RGBA8, rgba))

static func convert_pixels(rgba: PackedByteArray, mode: int) -> void:
	for offset in range(0, rgba.size(), 4):
		var coverage := int(rgba[offset + 3])
		if coverage == 0:
			continue
		var opacity: int
		if mode == 2:
			# The subtractive palette carries raw red in alpha and clears RGB.
			opacity = rgba[offset]
			rgba[offset] = 0
			rgba[offset + 1] = 0
			rgba[offset + 2] = 0
		else:
			var maximum := maxi(rgba[offset], maxi(rgba[offset + 1], rgba[offset + 2]))
			match mode:
				0:
					opacity = maximum >> 1
				1:
					opacity = maximum - (maximum >> 2)
				3:
					opacity = maximum >> 2
			var lift := 255 - maximum
			rgba[offset] += lift
			rgba[offset + 1] += lift
			rgba[offset + 2] += lift
		# Native TIM coverage is binary. Restored cutouts also have edge coverage.
		rgba[offset + 3] = roundi(opacity * coverage / 255.0)
