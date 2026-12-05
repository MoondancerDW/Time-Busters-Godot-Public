extends RefCounted
## Open cinematic traps retain their authored lid and animation. A reveal below
## the original boundary gives the sidewalls thickness in the remastered set.
const KIT := preload("res://remaster/visuals/scenery_mesh.gd")
const TRAP := [Vector2(-1.383,-.019), Vector2(-1.185,-.358), Vector2(-.992,-.358),
	Vector2(-.789,-.358), Vector2(-.591,-.019), Vector2(-.789,.325),
	Vector2(-.992,.325), Vector2(-1.185,.325)]
const SOCKET := [Vector2(-.322,-.207), Vector2(.322,-.207), Vector2(.322,.207), Vector2(-.322,.207)]
# Eight original lip vertices around the square socket of AZCASG05's retracting stone.
const TEMPLE_LIFT := [Vector2(7.608,-17.177), Vector2(8.076,-17.354), Vector2(8.543,-17.530),
	Vector2(8.720,-17.063), Vector2(8.897,-16.595), Vector2(8.429,-16.418),
	Vector2(7.961,-16.241), Vector2(7.785,-16.709)]
const PROFILES := {
	"AZCASG05": [1, 0.410, TEMPLE_LIFT, 0.46, Color("#bd9a58")],
	"CCARBO02": [1, 0.38, TRAP, 0.46, Color("#547264")],
	"CCINTRO": [3, -9.62, TRAP, 0.46, Color("#547264")],
	"CCEND": [3, -9.8, SOCKET, 0.14, Color("#57827d")]
}

static func build(profile: Array, world: Array) -> ArrayMesh:
	var zone := int(profile[0])
	var height := float(profile[1])
	var rim: Array = profile[2]
	# Require every measured lip vertex within 2 mm of the original surface.
	# Moved or replaced world meshes do not receive an orphaned insert.
	var found := {}
	for batch: Dictionary in world:
		if int(batch.get("zone", -1)) != zone:
			continue
		for point: Vector3 in batch.vertices:
			if absf(point.y-height) > .002:
				continue
			for lip: Vector2 in rim:
				if Vector2(point.x,point.z).distance_squared_to(lip) <= .000004:
					found[lip] = true
	if found.size() != rim.size(): return null
	var center := Vector3(0,height-.006,0)
	for lip: Vector2 in rim: center += Vector3(lip.x,0,lip.y)/float(rim.size())
	var kit := KIT.new()
	kit.begin()
	var depth := float(profile[3])
	var tint: Color = profile[4]
	for index in rim.size():
		var p: Vector2 = rim[index]
		var q: Vector2 = rim[(index+1)%rim.size()]
		var a := Vector3(p.x,height-.006,p.y)
		var b := Vector3(q.x,height-.006,q.y)
		var lip_a := center.lerp(a,.95)-Vector3.UP*.025
		var lip_b := center.lerp(b,.95)-Vector3.UP*.025
		var bottom_a := center.lerp(a,.90)-Vector3.UP*depth
		var bottom_b := center.lerp(b,.90)-Vector3.UP*depth
		kit.gradient_quad(a,b,lip_b,lip_a,tint.darkened(.15),tint)
		kit.gradient_quad(lip_a,lip_b,bottom_b,bottom_a,tint.darkened(.28),tint.darkened(.82))
		kit.triangle(bottom_a,bottom_b,center-Vector3.UP*depth,tint.darkened(.86))
	return kit.finish()
