extends RefCounted
## Grounded, concentric landscape ranges around authored scene geometry.
## The city and settlement are built closer in, independently of the terrain.

const SECTORS := 72
const TERRAIN := {
	"aztec_city": [[8.0, 20.0, 36.0], [0.0, 20.0, 45.0]],
	"high_canyon": [[5.5, 12.0, 21.0], [0.0, 17.0, 39.0]],
	"canopy": [[9.0, 16.0, 29.0], [0.0, 17.0, 34.0]],
	"fjord_exit": [[3.5, 6.8, 10.5], [0.0, 17.0, 36.0]],
	"ice_range": [[7.0, 14.0, 23.0], [0.0, 16.0, 39.0]],
	"nordic_forest": [[4.0, 9.0, 16.0], [0.0, 13.0, 32.0]],
	"pine_woodland": [[9.0, 16.0, 22.0], [0.0, 14.0, 35.0]],
}

static func build(kit: RefCounted, style: String, radius: float, rock: Color, canopy: Color, haze: Color, rng: RandomNumberGenerator, sightline := Vector4.ZERO, valley_floor := -INF) -> float:
	var climate: Array = TERRAIN[style]
	var heights: Array = climate[0]
	var distances: Array = climate[1]
	var alpine := style == "ice_range"
	var tropical := style in ["aztec_city", "canopy"]
	var woodland := style == "pine_woodland"
	var scale := sqrt(radius / 42.0)
	for layer in range(heights.size()):
		var crest_radius := radius + float(distances[layer]) * scale
		var height := float(heights[layer]) * scale
		_range(kit, crest_radius, height, layer, rock, canopy, haze, alpine, tropical, woodland, rng, sightline, valley_floor)
	return radius + (float(distances.back()) + 28.0) * scale

static func _range(
	kit: RefCounted, crest_radius: float, height: float, layer: int,
	rock: Color, canopy: Color, haze: Color, alpine: bool, tropical: bool, woodland: bool, rng: RandomNumberGenerator, sightline: Vector4, valley_floor: float
) -> void:
	var toe := PackedVector3Array()
	var shoulder := PackedVector3Array()
	var crest := PackedVector3Array()
	var back := PackedVector3Array()
	var haze_amount := 0.12 + 0.23 * layer
	for sector in range(SECTORS):
		var theta := TAU * sector / SECTORS
		var direction := Vector3(sin(theta), 0.0, -cos(theta))
		var phase := float(layer) * 1.63
		var ridges := 0.50 * sin(theta * 5.0 + phase) + 0.28 * cos(theta * 9.0 - phase)
		var spurs := 0.30 * sin(theta * 13.0 + phase) + 0.13 * cos(theta * 21.0)
		var saddle := (1.0 - smoothstep(0.0, 0.52, absf(wrapf(theta, -PI, PI)))) * (0.31 if tropical else 0.11)
		var summit := height * (0.74 + 0.42 * ridges + 0.24 * spurs - saddle)
		var radius := crest_radius + 3.1 * sin(theta * 8.0 + phase) + 2.0 * spurs
		if sightline.y > 0.0:
			var offset := absf(wrapf(theta - sightline.x, -PI, PI))
			var opening := 1.0 - smoothstep(sightline.y, sightline.y + sightline.z, offset)
			var foothill := radius * sightline.w + 0.53 * ridges + 0.24 * spurs
			summit = lerpf(summit, minf(summit, foothill), opening)
		var run := 8.5 + 1.8 * layer
		var base_height := minf(-13.0 - 2.2 * layer, valley_floor) if is_finite(valley_floor) else -13.0 - 2.2 * layer
		toe.append(direction * (radius - run - 6.0) + Vector3.UP * base_height)
		shoulder.append(direction * (radius - run) + Vector3.UP * (summit * (0.38 + 0.11 * spurs) - 1.4))
		crest.append(direction * radius + Vector3.UP * summit)
		back.append(direction * (radius + 18.0 + 2.0 * ridges) + Vector3.UP * base_height)
	var lower := canopy.lerp(haze, haze_amount - 0.04)
	var upper := rock.lerp(haze, haze_amount)
	for sector in range(SECTORS):
		var next := (sector + 1) % SECTORS
		var contrast := 0.10 * sin(sector * 1.43 + layer)
		var shade := upper.lerp(lower, 0.28 + contrast)
		var top := shade
		if alpine:
			var snow := Color("#a0b8c9").lerp(haze, haze_amount)
			var snowline := smoothstep(0.42, 0.83, crest[sector].y / height + 0.12 * sin(sector * 1.9))
			top = shade.lerp(snow, 0.35 + 0.55 * snowline)
		kit.gradient_quad(shoulder[sector], shoulder[next], toe[next], toe[sector],
			lower.lerp(shade, 0.29), lower.darkened(0.27))
		kit.gradient_quad(crest[sector], crest[next], shoulder[next], shoulder[sector], top, lower)
		kit.gradient_quad(crest[next], crest[sector], back[sector], back[next], top, shade.darkened(0.18))
		if layer == 0 and is_finite(valley_floor):
			# One continuous valley below the entire authored track. The toe
			# and floor share their edge even from the high finish bridges.
			kit.triangle(toe[sector], toe[next], Vector3(0.0, toe[sector].y, 0.0), lower.darkened(.27))
	if not is_finite(valley_floor) and (layer < 2 or woodland):
		_tree_belt(kit, shoulder, crest, layer, canopy, haze, tropical, woodland, rng)

static func _tree_belt(
	kit: RefCounted, shoulder: PackedVector3Array, crest: PackedVector3Array, layer: int,
	canopy: Color, haze: Color, tropical: bool, woodland: bool, rng: RandomNumberGenerator
) -> void:
	var tint := canopy.lerp(haze, 0.18 + 0.25 * layer)
	var palette: Array[Color] = [tint.darkened(0.25), tint.lightened(0.12), tint]
	for sector in range(SECTORS):
		if rng.randf() < (0.12 if tropical or woodland else 0.27):
			continue
		var next := (sector + 1) % SECTORS
		# These bases are on the actual triangulated slope.
		var foot := shoulder[sector].lerp(shoulder[next], rng.randf_range(0.10, 0.90))
		var height := rng.randf_range(1.9, 4.4) if woodland else rng.randf_range(1.0, 2.9)
		kit.crooked_tree(foot - Vector3.UP * 0.14, height, palette, rng.randf() * TAU, not tropical)
		if layer == 0 and (tropical or woodland):
			var upper := crest[sector].lerp(shoulder[sector], rng.randf_range(0.39, 0.82))
			kit.crooked_tree(upper - Vector3.UP * 0.2, height * 0.88, palette, rng.randf() * TAU, woodland)

static func longhouse(kit: RefCounted, at: Vector3, size: float, yaw: float, timber: Color, turf: Color) -> void:
	var half_width := 0.65 * size
	var half_length := 1.63 * size
	var eaves := 0.49 * size
	var peak := 1.08 * size
	kit.box(at, Vector3(half_width * 1.88, eaves, half_length * 1.87), timber, yaw)
	var a := _point(at, Vector3(-half_width, eaves, -half_length), yaw)
	var b := _point(at, Vector3(half_width, eaves, -half_length), yaw)
	var c := _point(at, Vector3(half_width, eaves, half_length), yaw)
	var d := _point(at, Vector3(-half_width, eaves, half_length), yaw)
	var ridge_a := _point(at, Vector3(0.0, peak, -half_length * 0.86), yaw)
	var ridge_b := _point(at, Vector3(0.0, peak, half_length * 0.86), yaw)
	kit.gradient_quad(ridge_a, ridge_b, d, a, turf.lightened(0.09), turf.darkened(0.13))
	kit.gradient_quad(ridge_b, ridge_a, b, c, turf, turf.darkened(0.21))
	kit.triangle(a, b, ridge_a, timber.darkened(0.11))
	kit.triangle(c, d, ridge_b, timber.lightened(0.08))
	kit.box(_point(at, Vector3(0.0, 0.0, half_length * 0.94), yaw),
		Vector3(0.25, 0.40, 0.038) * size, timber.darkened(0.47), yaw)
	for band in range(4):
		var z := (0.56 * band - 0.84) * size
		for side in [-1.0, 1.0]:
			kit.box(_point(at, Vector3(side * half_width * 0.93, 0.0, z), yaw),
				Vector3(0.070, 0.53, 0.085) * size, timber.darkened(0.16), yaw)

static func _point(origin: Vector3, local: Vector3, yaw: float) -> Vector3:
	return origin + local.rotated(Vector3.UP, yaw)
