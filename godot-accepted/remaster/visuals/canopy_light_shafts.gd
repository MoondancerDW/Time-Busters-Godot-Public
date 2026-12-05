extends RefCounted
## Keep the original brightness ramp and soften the edges of the light meshes.

enum Profile { NONE, CANOPY, TEMPLE_BEAM, TEMPLE_CAP }

const TEXTURE_WIDTH := 64
# The canopy UVs use texel centers of the four-pixel-wide source.
const LEFT_EDGE := 0.125
const RIGHT_EDGE := 0.875
const FEATHER_WIDTH := 0.23

static func profile_for(level: String, batch: String, blend: int, pc_variant: int) -> Profile:
	if level == "AZQ02" and batch == "world1/tex287/2s" and blend == 3 and pc_variant == 3:
		return Profile.CANOPY
	if level == "AZBOSS01" and batch.begins_with("world"):
		# Static texture slot 9 contains the same shaft ramp and flat caps throughout the temple.
		if batch.ends_with("/tex9/2s") and blend == 3 and pc_variant == 3:
			return Profile.TEMPLE_BEAM
		if batch.ends_with("/tex9") and blend == 1 and pc_variant == -1:
			return Profile.TEMPLE_CAP
	return Profile.NONE


static func soften(source: Texture2D, profile: Profile) -> Texture2D:
	if profile == Profile.NONE:
		return source
	if profile == Profile.TEMPLE_CAP:
		var transparent := Image.create_empty(1, 1, false, Image.FORMAT_RGBA8)
		transparent.fill(Color.TRANSPARENT)
		return ImageTexture.create_from_image(transparent)
	var source_image := source.get_image()
	if source_image == null or source_image.is_empty():
		return source
	var image := source_image.duplicate() as Image
	image.clear_mipmaps()
	image.convert(Image.FORMAT_RGBA8)
	if profile == Profile.CANOPY:
		image.resize(maxi(TEXTURE_WIDTH, image.get_width()), image.get_height(), Image.INTERPOLATE_BILINEAR)
	for y in image.get_height():
		var v := (float(y) + 0.5) / image.get_height()
		var fade_top := 1.0 - smoothstep(0.82, 0.99, v)
		for x in image.get_width():
			var fade := fade_top
			if profile == Profile.CANOPY:
				var u := (float(x) + 0.5) / image.get_width()
				var fade_left := smoothstep(LEFT_EDGE, LEFT_EDGE + FEATHER_WIDTH, u)
				var fade_right := 1.0 - smoothstep(RIGHT_EDGE - FEATHER_WIDTH, RIGHT_EDGE, u)
				fade = fade_left * fade_right
			var pixel := image.get_pixel(x, y)
			pixel.a *= fade
			image.set_pixel(x, y, pixel)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
