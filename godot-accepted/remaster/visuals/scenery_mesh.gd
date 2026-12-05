extends RefCounted
## Geometry for new scenic ornaments. Colors and facets are generated locally.

var _surface: SurfaceTool

func begin() -> void:
	_surface = SurfaceTool.new()
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)

func finish() -> ArrayMesh:
	return _surface.commit()

func triangle(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	_triangle_colors(a, b, c, [color, color, color])

func _triangle_colors(a: Vector3, b: Vector3, c: Vector3, colors: Array[Color]) -> void:
	var direction := (c - a).cross(b - a)
	if direction.length_squared() < 1e-10:
		return
	var normal := direction.normalized()
	var shade := 0.85 + 0.15 * clampf(normal.dot(Vector3(0.45, 0.85, 0.26)), -1.0, 1.0)
	var points := [a, b, c]
	var tangent := Vector3(normal.z, 0, -normal.x)
	tangent = tangent.normalized() if tangent.length_squared() > 0.005 else Vector3.RIGHT
	var bitangent := normal.cross(tangent).normalized()
	for i in range(points.size()):
		var tint := colors[i] * shade
		tint.a = 1.0
		_surface.set_uv(Vector2(tangent.dot(points[i]), bitangent.dot(points[i])) * 3.5)
		_surface.set_color(tint)
		_surface.set_normal(normal)
		_surface.add_vertex(points[i])

func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	triangle(a, b, c, color)
	triangle(a, c, d, color)

func gradient_quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, top: Color, bottom: Color) -> void:
	_triangle_colors(a, b, c, [top, top, bottom])
	_triangle_colors(a, c, d, [top, bottom, bottom])

func box(base: Vector3, size: Vector3, color: Color, yaw: float = 0.0) -> void:
	var points: Array[Vector3] = []
	for level: float in [0.0, size.y]:
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var offset := Vector3(corner.x * size.x / 2.0, level, corner.y * size.z / 2.0)
			points.append(base + offset.rotated(Vector3.UP, yaw))
	for i in range(4):
		var j := (i + 1) % 4
		quad(points[i], points[j], points[j + 4], points[i + 4], color)
	quad(points[4], points[5], points[6], points[7], color.lightened(0.08))
	quad(points[3], points[2], points[1], points[0], color.darkened(0.1))

func rings(base: Vector3, profiles: Array[Vector2], sides: int, colors: Array[Color], yaw: float = 0.0, scale_x: float = 1.0) -> void:
	var rows: Array[PackedVector3Array] = []
	for row: Vector2 in profiles:
		var points := PackedVector3Array()
		for side in range(sides):
			var theta := TAU * side / float(sides) + yaw
			points.append(base + Vector3(cos(theta) * row.y * scale_x, row.x, sin(theta) * row.y))
		rows.append(points)
	for ring in range(rows.size() - 1):
		for side in range(sides):
			var next := (side + 1) % sides
			var tone := colors[ring % colors.size()]
			if side % 3 == 0:
				tone = tone.darkened(0.07)
			quad(rows[ring][side], rows[ring][next], rows[ring + 1][next], rows[ring + 1][side], tone)
	var last := rows.back() as PackedVector3Array
	for side in range(1, sides - 1):
		triangle(last[0], last[side], last[side + 1], colors.back())

func beam(start: Vector3, end: Vector3, radius: float, tint: Color, sides: int = 6) -> void:
	var axis := (end - start).normalized()
	var reference := Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT
	var u := axis.cross(reference).normalized() * radius
	var v := axis.cross(u)
	for i in range(sides):
		var first := TAU * i / float(sides)
		var second := TAU * (i + 1) / float(sides)
		var a := u * cos(first) + v * sin(first)
		var b := u * cos(second) + v * sin(second)
		quad(start + a, start + b, end + b, end + a, tint)
		triangle(end, end + a, end + b, tint.lightened(0.06))
		triangle(start, start + b, start + a, tint.darkened(0.08))

func boarded_crate(base: Vector3, size: Vector3, color: Color, yaw: float) -> void:
	# Gaps reveal the dark interior between cut boards. The two diagonal
	# braces and four pegs on each end remain legible at player height.
	var dark := color.darkened(0.36)
	box(base + Vector3.UP * size.y * 0.02, size * 0.93, dark, yaw)
	for row in range(4):
		var strip := size.y / 4.0
		var shade := color.lightened(0.025 * ((row + 1) % 3))
		for sign_z: float in [-1.0, 1.0]:
			var face := Vector3(0, strip * row, size.z * sign_z * 0.489)
			box(base + face.rotated(Vector3.UP, yaw), Vector3(size.x, strip*0.94,size.z*.028), shade, yaw)
		for sign_x: float in [-1.0, 1.0]:
			var face := Vector3(size.x*sign_x*.489, strip*row, 0)
			box(base + face.rotated(Vector3.UP, yaw), Vector3(size.x*.028,strip*.94,size.z), shade.darkened(.07), yaw)
		var top := Vector3((row-1.5)*size.x*.25, size.y*.98, 0)
		box(base + top.rotated(Vector3.UP, yaw),Vector3(size.x*.241,size.y*.024,size.z),shade,yaw)
	for sign_z: float in [-1.0, 1.0]:
		var edge_z:float = size.z*sign_z*.516
		var corners: Array[Vector3] = []
		for p in [Vector2(-.46,.075),Vector2(.46,.75),Vector2(.46,.91),Vector2(-.46,.24)]:
			corners.append(base+Vector3(size.x*p.x,size.y*p.y,edge_z).rotated(Vector3.UP,yaw))
		quad(corners[0],corners[1],corners[2],corners[3],color.lightened(.15))
		for sign_x: float in [-1.0,1.0]:
			var post := base+Vector3(sign_x*size.x*.41,0,edge_z).rotated(Vector3.UP,yaw)
			box(post,Vector3(size.x*.105,size.y,size.z*.041),color.lightened(.09),yaw)
			for y:float in [.10,.86]:
				var peg:=post+Vector3(0,size.y*y,sign_z*size.z*.025).rotated(Vector3.UP,yaw)
				box(peg,Vector3(size.x*.035,size.y*.03,size.z*.012),dark,yaw)

func timber_cask(at: Vector3, height: float, tint: Color, ring: Color, yaw: float) -> void:
	var shape: Array[Vector2] = [
		Vector2(0.0, 0.31), Vector2(0.12, 0.37), Vector2(0.19, 0.38),
		Vector2(0.25, 0.395), Vector2(0.58, 0.42), Vector2(0.73, 0.40),
		Vector2(0.80, 0.381), Vector2(0.93, 0.355), Vector2(1.0, 0.30),
	]
	for i in range(shape.size()):
		shape[i] *= height
	rings(at, shape, 12, [tint, ring, tint, tint, tint, ring, tint, ring, tint], yaw)

func clay_pot(at: Vector3, height: float, body: Color, stripe: Color, yaw: float) -> void:
	var shape: Array[Vector2] = [
		Vector2(0.0, 0.18), Vector2(0.15, 0.35), Vector2(0.33, 0.44),
		Vector2(0.44, 0.455), Vector2(0.68, 0.40), Vector2(0.78, 0.30),
		Vector2(0.86, 0.23), Vector2(0.94, 0.27), Vector2(1.0, 0.26),
		Vector2(1.0, 0.17), Vector2(0.79, 0.12),
	]
	for i in range(shape.size()):
		shape[i] *= height
	rings(at, shape, 12, [body, body, stripe, body, stripe, body, body, stripe, body, body.darkened(0.7), body.darkened(0.85)], yaw)

func crooked_tree(at: Vector3, height: float, palette: Array[Color], yaw: float, conifer: bool) -> void:
	var trunk := height * 0.047
	rings(at, [Vector2(0.0, trunk * 1.35), Vector2(height * 0.54, trunk)], 7, [palette[0]], yaw)
	if conifer:
		for i in range(3):
			var y := height * (0.27 + 0.19 * i)
			var width := height * (0.25 - 0.048 * i)
			rings(at + Vector3.UP * y, [Vector2(0.0, width), Vector2(height * 0.34, 0.0)], 6, [palette[1 + i % 2]], yaw + i * 0.3)
	else:
		for i in range(3):
			var theta := yaw + TAU * i / 3.0
			var crown := at + Vector3(cos(theta), 1.75 + i * 0.21, sin(theta)) * (height * 0.32)
			var width := height * (0.31 - i * 0.025)
			rings(crown, [Vector2(-height * 0.19, width * 0.55), Vector2(0.0, width), Vector2(height * 0.22, width * 0.14)], 7, [palette[1], palette[2]], theta, 1.03)

func tuft(at: Vector3, height: float, palette: Array[Color], rng: RandomNumberGenerator, blossom: bool = false) -> void:
	for i in range(9):
		var theta := rng.randf_range(0.0, TAU)
		var front := Vector3(cos(theta), 0.0, sin(theta))
		var tangent := Vector3(front.z, 0.0, -front.x)
		var foot := at + front * rng.randf_range(0.025, 0.13) * height
		var end := foot + (front * rng.randf_range(0.30, 0.63) + Vector3.UP * rng.randf_range(0.54, 1.0)) * height
		var width := height * rng.randf_range(0.055, 0.105)
		var fold := foot.lerp(end, 0.60) + Vector3.UP * width
		triangle(foot - tangent * width, fold, end, palette[i % 2])
		triangle(foot + tangent * width, end, fold, palette[(i + 1) % 2])
		if blossom and i % 2 == 0:
			var petal := height * 0.115
			quad(end - tangent * petal, end + Vector3.UP * petal, end + tangent * petal, end - Vector3.UP * petal, palette[2])

func stone(at: Vector3, height: float, color: Color, yaw: float) -> void:
	rings(at, [Vector2(0.0, height * 0.62), Vector2(height * 0.18, height * 0.76), Vector2(height * 0.76, height * 0.52), Vector2(height, height * 0.13)], 7, [color.darkened(0.12), color, color.lightened(0.07)], yaw, 1.4)

func coiled_rope(at: Vector3, radius: float, color: Color, yaw: float) -> void:
	var last_in := Vector3.ZERO
	var last_out := Vector3.ZERO
	for i in range(55):
		var phase := i / 54.0
		var theta := phase * TAU * 3.25 + yaw
		var profile := lerpf(radius * 0.40, radius, phase)
		var direction := Vector3(cos(theta), 0.0, sin(theta))
		var center := at + direction * profile + Vector3.UP * (0.01 + 0.016 * (1.0 - phase))
		var inner := center - direction * 0.013
		var outer := center + direction * 0.013
		if i > 0:
			quad(inner, outer, last_out, last_in, color.darkened(0.14 * float(i % 3) / 2.0))
		last_in = inner
		last_out = outer

func lamp_stand(at: Vector3, height: float, stone_color: Color, warm: Color, yaw: float) -> void:
	var base := height * 0.43
	box(at, Vector3(base, height * 0.12, base), stone_color.darkened(0.21), yaw)
	rings(at, [Vector2(height * 0.10, base * 0.35), Vector2(height * 0.52, base * 0.19), Vector2(height * 0.66, base * 0.47)], 7, [stone_color.darkened(0.08), stone_color], yaw)
	var fire := at + Vector3.UP * height * 0.64
	rings(fire, [Vector2(0.0, base * 0.35), Vector2(height * 0.14, base * 0.43), Vector2(height * 0.24, base * 0.33)], 7, [warm, warm.lightened(0.2)], yaw)
	rings(fire, [Vector2(height * 0.23, base * 0.52), Vector2(height * 0.36, base * 0.29), Vector2(height * 0.42, 0.008)], 7, [stone_color, stone_color.darkened(0.14)], yaw)

# The back, sides and gable close this mesh. The front wall has two real
# openings, so the side reveals naturally hide part of the pane at oblique angles.
func _gabled_walls(at: Vector3, width: float, depth: float, height: float, wall: Color, glass: Color) -> void:
	var left := at + Vector3(-width * .5, 0, depth * .5)
	var right := left + Vector3.RIGHT * width
	var back := Vector3.FORWARD * depth
	var up := Vector3.UP * height
	quad(left + back, right + back, right + back + up, left + back + up, wall)
	quad(left, left + back, left + back + up, left + up, wall)
	quad(right + back, right, right + up, right + back + up, wall)
	quad(left + back + up, right + back + up, right + up, left + up, wall.lightened(.08))
	quad(left, right, right + back, left + back, wall.darkened(.1))
	var sill := height * .47
	var lintel := height * .71
	var sill_up := Vector3.UP * sill
	var head_up := Vector3.UP * lintel
	quad(left, left + sill_up, right + sill_up, right, wall)
	quad(left + head_up, left + up, right + up, right + head_up, wall)
	var starts := [.17, .37, .63, .83]
	var edges: Array[Vector3] = [left]
	for fraction: float in starts:
		edges.append(left.lerp(right, fraction))
	edges.append(right)
	for i in range(0, 5, 2):
		quad(edges[i] + sill_up, edges[i] + head_up, edges[i+1] + head_up, edges[i+1] + sill_up, wall)
	var inset := Vector3.FORWARD * minf(width * .087, depth * .15)
	for i in [1, 3]:
		var a := edges[i] + sill_up
		var b := edges[i] + head_up
		var c := edges[i+1] + head_up
		var e := edges[i+1] + sill_up
		quad(a, b, b + inset, a + inset, wall.darkened(.28))
		quad(c, e, e + inset, c + inset, wall.darkened(.36))
		quad(b, c, c + inset, b + inset, wall.darkened(.45))
		quad(e, a, a + inset, e + inset, wall.lightened(.12))
		quad(a + inset, b + inset, c + inset, e + inset, glass)

func roof_house(at: Vector3, w: float, d: float, h: float, wall: Color, roof: Color, warm: Color) -> void:
	_gabled_walls(at, w, d, h, wall, warm)
	var a := at + Vector3(-w * 0.62, h, -d * 0.61)
	var b := at + Vector3(w * 0.62, h, -d * 0.61)
	var c := at + Vector3(w * 0.62, h, d * 0.61)
	var e := at + Vector3(-w * 0.62, h, d * 0.61)
	var ridge_start := at + Vector3(0.0, h + w * 0.47, -d * 0.61)
	var ridge_end := at + Vector3(0.0, h + w * 0.47, d * 0.61)
	quad(a, ridge_start, ridge_end, e, roof)
	quad(ridge_start, b, c, ridge_end, roof.darkened(0.12))
	triangle(a, b, ridge_start, wall.darkened(0.12))
	triangle(e, ridge_end, c, wall)
	box(at + Vector3(w * 0.29, h + w * 0.21, -d * 0.06), Vector3(w * 0.16, w * 0.30, w * 0.19), wall.darkened(0.29))


func stepped_pavilion(at: Vector3, size: float, tall: float, tones: Array[Color], arabic: bool) -> void:
	box(at, Vector3(size, tall, size * 0.74), tones[0])
	if arabic:
		var half := size * 0.38
		rings(at, [Vector2(tall, half), Vector2(tall + half * 0.35, half * 0.98), Vector2(tall + half * 0.81, half * 0.73), Vector2(tall + half * 1.19, half * 0.29), Vector2(tall + half * 1.31, 0.012)], 10, [tones[1]], 0.0)
	else:
		for i in range(3):
			var shrink := 1.05 - i * 0.20
			box(at + Vector3.UP * (tall + i * size * 0.15), Vector3(size * shrink, size * 0.17, size * 0.74 * shrink), tones[1].darkened(0.065 * i))
	for x: float in [-size * 0.24, size * 0.24]:
		var window := at + Vector3(x, tall * 0.44, size * 0.373)
		box(window, Vector3(size * 0.13, tall * 0.27, 0.012), tones[2])

