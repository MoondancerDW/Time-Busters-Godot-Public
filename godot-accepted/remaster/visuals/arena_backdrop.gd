extends RefCounted
## The skating arena is a camera-facing stage. Its painted sky, snow banks and
## reflected landscape are static world triangles with a common open end.
## Fit the reverse half to the surveyed cut in the original art. Positions are
## in BZR world metres; no collision, actors or playable surfaces are created.

const SCENES := ["VICASG03"]
const SKY_SLOT := 272
# Each side starts at the centre of the ice and ends on the top of its cliff.
# The reflected valley uses the same cross section below the ice.
const ICE := [Vector3(0,0,2.094),Vector3(.54,0,2.044),Vector3(1.536,0,1.889),
	Vector3(2.533,0,1.734),Vector3(2.852,0,1.598),Vector3(3.109,.135,1.287),Vector3(3.543,.135,.876)]
const RIGHT := [Vector3(3.686,.068,.434),Vector3(4.507,.068,-.084),Vector3(4.592,.304,-.15),
	Vector3(5.328,.304,-.833),Vector3(5.277,.540,-1.05),Vector3(5.233,.708,-1.377),
	Vector3(5.202,1.149,-1.652),Vector3(4.602,1.349,-1.852)]
const LEFT := [Vector3(3.686,.068,.234),Vector3(4.939,.068,.026),Vector3(5.042,.215,-.1),
	Vector3(5.37,1.102,-1.856),Vector3(5.384,1.453,-2.146)]
# [Y, left XZ, right XZ] of the open edge of the vertex-painted native sky.
const SKY := [
	[-6.7,Vector2(-2.486,2.644),Vector2(2.718,2.496)],[-5.7,Vector2(-5.646,.31),Vector2(5.837,.107)],
	[-3.7,Vector2(-7.776,-1.516),Vector2(7.935,-1.756)],[-1.5,Vector2(-8.401,-1.815),Vector2(8.555,-2.066)],
	[0.,Vector2(-8.48,-1.851),Vector2(8.633,-2.103)],[1.5,Vector2(-8.401,-1.815),Vector2(8.555,-2.066)],
	[3.9,Vector2(-7.772,-1.508),Vector2(7.931,-1.748)]]

# A 4:3 stage presents only the centre arc head-on. Give the banks a broader
# turn outside the playing area so a widescreen camera sees their painted faces.
# Apply the same world transform above and below the ice plane.
static func is_painted_scenery(level: String, slot: int) -> bool:
	# Shading is authored into the skyline and into both sides of its reflected
	# bank. Relighting independent palette batches casts rectangular patches on it.
	return level in SCENES and (slot == SKY_SLOT or slot == 245 or (slot >= 248 and slot <= 258))

static func widen(vertices: PackedVector3Array) -> PackedVector3Array:
	var result := vertices.duplicate()
	for i in result.size():
		var point := result[i]
		var radius := Vector2(point.x,point.z).length()
		var bearing := atan2(point.x,-point.z)
		var shoulder := smoothstep(.25,.88,absf(bearing)) * smoothstep(1.75,3.15,radius)
		var angle := bearing + .66 * sin(bearing) * shoulder
		point.x = radius*sin(angle)
		point.z = -radius*cos(angle)
		result[i] = point
	return result

static func extend(source: Dictionary) -> Dictionary:
	var slot := int(source.texture)
	# The stand and the trees belong to the original half only.
	if slot != SKY_SLOT and (slot < 246 or slot > 258):
		return {}
	var vertices: PackedVector3Array = source.vertices.duplicate()
	var right := ICE + RIGHT
	var left := ICE + LEFT
	for i in vertices.size():
		var point := vertices[i]
		var radius := Vector2(point.x,point.z).length()
		var rim_left := _rim_angle(radius, point.y, left, slot == SKY_SLOT, false)
		var rim_right := _rim_angle(radius, point.y, right, slot == SKY_SLOT, true)
		var bearing := atan2(point.x,-point.z)
		var progress := clampf((rim_right - bearing)/(rim_left + rim_right), 0., 1.)
		var far_bearing := rim_right + progress * maxf(0.0,TAU - rim_left - rim_right)
		if slot != SKY_SLOT:
			point.y *= 1.0 - .50*sin(progress*PI)
		point.x = radius*sin(far_bearing)
		point.z = -radius*cos(far_bearing)
		vertices[i] = point
	var triangles: PackedInt32Array = source.indices.duplicate()
	for i in range(0, triangles.size(), 3):
		var index := triangles[i]
		triangles[i] = triangles[i + 2]
		triangles[i + 2] = index
	var wing := source.duplicate()
	wing.vertices = widen(vertices)
	wing.indices = triangles
	return wing

static func _rim_angle(radius: float, height: float, profile: Array, sky: bool, right: bool) -> float:
	if sky:
		for i in range(1,SKY.size()):
			var a: Array = SKY[i-1]
			var b: Array = SKY[i]
			if height > float(b[0]) + .0001:
				continue
			var t := clampf(inverse_lerp(a[0],b[0],height),0.,1.)
			var side := 2 if right else 1
			var end: Vector2 = a[side].lerp(b[side],t)
			return atan2(absf(end.x),-end.y)
	var closest := INF
	var bearing := PI
	var query := Vector2(radius, absf(height))
	for i in range(1,profile.size()):
		var a: Vector3 = profile[i-1]
		var b: Vector3 = profile[i]
		var start_xz := Vector2(a.x,a.z)
		var end_xz := Vector2(b.x,b.z)
		var origin := Vector2(start_xz.length(),a.y)
		var edge := Vector2(end_xz.length(),b.y)-origin
		var t := clampf((query-origin).dot(edge)/edge.length_squared(), 0., 1.)
		var distance := query.distance_squared_to(origin + t*edge)
		if distance < closest:
			closest = distance
			var point := start_xz.lerp(end_xz,t)
			bearing = atan2(point.x,-point.y)
	return bearing
