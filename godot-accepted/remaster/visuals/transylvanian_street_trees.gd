extends RefCounted
## Leafless street trees growing in small openings along the exterior town walls.

const MeshKit = preload("res://remaster/visuals/scenery_mesh.gd")
const Dressing = preload("res://remaster/visuals/route_dressing.gd")

# Position / clear side of the wall / mature height. Each site sits on the original
# street cobbles, 0.91 m in front of a wall. TRCA02 is the enclosed tower interior.
const SITES := [
	["Quayside", Vector3(-13.09,.699,7.25), Vector2.RIGHT,1.42],
	["LowerGate", Vector3(-8.50,.909,11.91), Vector2.DOWN,1.32],
	["WestCourt", Vector3(-5.788,1.0,2.91), Vector2.DOWN,1.55],
	["NorthwestBend", Vector3(-6.666,2.480,-7.921), Vector2(.406,.912),1.65],
	["UpperCourt", Vector3(-.50,2.0,-4.91), Vector2.UP,1.36],
	["EastPassage", Vector3(15.745,3.0,1.008), Vector2(.874,-.486),1.43],
	["LowerEast", Vector3(7.665,1.70,8.212), Vector2(.185,-.983),1.46],
	["SouthRise", Vector3(4.336,1.810,5.567), Vector2(.033,-.999),1.32],
]

static func plantable(world: Array, occupied: PackedVector3Array) -> Array[Dictionary]:
	var floor_index := Dressing.new()
	for mesh: Dictionary in world:
		if int(mesh.texture) != 3 or int(mesh.blend) != 0:
			continue
		var vertices: PackedVector3Array = mesh.vertices
		var indices: PackedInt32Array = mesh.indices
		for i in range(0, indices.size() - 2, 3):
			floor_index._collect_triangle(vertices[indices[i]], vertices[indices[i+1]], vertices[indices[i+2]], .12, int(mesh.zone))
	var sites: Array[Dictionary] = []
	for row: Array in SITES:
		var foot: Vector3 = row[1]
		var outward := Vector3(row[2].x, 0, row[2].y).normalized()
		var support := floor_index._floor_near(foot)
		if not is_finite(support.x) or not floor_index._clear_of(foot,occupied,1.20):
			continue
		foot.y = support.x
		if not floor_index._clear_floor(foot, outward):
			continue
		sites.append({"label":row[0], "position":foot, "outward":outward,
			"zone":int(support.y), "height":float(row[3])})
	return sites

static func _limb(kit:MeshKit, path:Array[Vector3], radii:Array[float], color:Color, sides:int) -> void:
	var rings:Array[PackedVector3Array] = []
	for i in range(path.size()):
		var axis := (path[mini(i+1,path.size()-1)] - path[maxi(0,i-1)]).normalized()
		var across := axis.cross(Vector3.FORWARD).normalized()
		var along := across.cross(axis).normalized()
		var ring := PackedVector3Array()
		for j in sides:
			var angle := TAU*j/float(sides)
			ring.append(path[i]+(across*cos(angle)+along*sin(angle))*radii[i])
		rings.append(ring)
	for i in range(1,rings.size()):
		for j in sides:
			var next := (j+1)%sides
			var tone := color.lightened(.025) if j%3==0 else color
			kit.quad(rings[i-1][j],rings[i-1][next],rings[i][next],rings[i][j],tone)

static func model(height:float, outward:Vector3, seed_value:int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var side := outward.cross(Vector3.UP)
	var bend := side*rng.randf_range(-.19,.19)+outward*rng.randf_range(-.07,.11)
	var kit := MeshKit.new()
	kit.begin()
	var bark := Color("#332a31").lerp(Color("#51414a"),rng.randf())
	var twigs := bark.lightened(.040)
	# Low edging and earth surround the root flare where it breaks the cobbles.
	kit.rings(Vector3.DOWN*.032,[Vector2(0,.17),Vector2(.049,.158),Vector2(.052,.14)],9,
		[Color("#50464b"),Color("#484047"),Color("#302b32")],rng.randf()*TAU,1.14)
	var base := Vector3.DOWN*.015
	var knee := (Vector3.UP*.30+bend*.3)*height
	var crotch := (Vector3.UP*.51+bend+outward*.045)*height
	var elbow := crotch+(Vector3.UP*.21-bend*.8+outward*.02)*height
	var peak := elbow+(Vector3.UP*.24+side*rng.randf_range(-.12,.11))*height
	_limb(kit,[base,knee,crotch,elbow,peak],[.070*height,.041*height,.038*height,.022*height,.002],bark,7)
	# Old pollards form either a low double leader or a more upright wind-bent crown.
	# The branches fork in three dimensions. Their order and long/short sides
	# differ from tree to tree while the lower part of the pavement stays clear.
	var turn := rng.randf_range(-.8,.8)
	var strong_side := 1.0 if rng.randf()>.5 else -1.0
	var branches := rng.randi_range(5,7)
	for j in branches:
		var theta := turn+2.39996*j+rng.randf_range(-.4,.4)
		var span := rng.randf_range(.21,.43)*(1.18 if signf(cos(theta))==strong_side else .85)
		var direction := (side*cos(theta)+outward*sin(theta)*.66)*span
		var start := knee.lerp(elbow, .15+.80*j/float(branches)+rng.randf_range(-.09,.08))
		var tangle := side*rng.randf_range(-.095,.095)+outward*rng.randf_range(-.065,.065)
		var fork := start+(direction*.46+Vector3.UP*rng.randf_range(.04,.16))*height
		var knuckle := fork+(direction*.50+tangle+Vector3.UP*rng.randf_range(-.006,.14))*height
		var tip := knuckle+(direction*.22-tangle*.33+Vector3.UP*rng.randf_range(.08,.25))*height
		var end := tip+(-direction*rng.randf_range(.03,.28)+Vector3.UP*rng.randf_range(.025,.12))*height
		_limb(kit,[start,fork,knuckle,tip,end],[.032*height,.024*height,.014*height,.006*height,.0007],bark,6)
		var upper := fork+(tangle*-1.2+outward*rng.randf_range(-.14,.15)-direction*.06+Vector3.UP*.10)*height
		var upper_tip := upper+(direction*rng.randf_range(.10,.56)+Vector3.UP*rng.randf_range(.05,.22))*height
		var hook := upper_tip+(tangle*.55+Vector3.UP*rng.randf_range(.02,.10))*height
		_limb(kit,[fork,upper,upper_tip,hook],[.018*height,.011*height,.005*height,.0008],twigs,5)
		var twig := knuckle+(outward*rng.randf_range(-.14,.12)+direction*.41+Vector3.UP*.026)*height
		_limb(kit,[knuckle,twig,twig+(Vector3.UP*.091-direction*.04+tangle*.25)*height],[.011*height,.005*height,.0009],twigs,4)
		if j%2==0:
			var shoot := upper+(side*rng.randf_range(-.12,.12)+Vector3.UP*.09)*height
			_limb(kit,[upper,shoot,shoot+(direction*.24+Vector3.UP*.06)*height],[.008*height,.004*height,.0008],twigs,4)
	for root in 4:
		var angle := rng.randf_range(-.4,.4)+TAU*root/4.0
		var root_end := (side*cos(angle)+outward*sin(angle))*.13
		_limb(kit,[base+Vector3.UP*.19*height,root_end*.59+Vector3.UP*.065,root_end],
			[.030*height,.025*height,.004],bark,5)
	return kit.finish()
