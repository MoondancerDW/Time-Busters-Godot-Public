extends RefCounted
## Surveyed garden terraces, fishing shelters and palms on the route to the pyramid.
const MeshKit := preload("res://remaster/visuals/scenery_mesh.gd")
## Rows specify district, model, base X/Y/Z, yaw and scale. Shelters also specify
## optionally give the pile depth below the deck on sloped terrain.
const Sites := preload("res://remaster/visuals/baboon_sites.json")
const Fronds := preload("res://remaster/visuals/palm_fronds.gdshader")
const Timber := preload("res://remaster/visuals/village_timber.gdshader")
const PalmTimber := preload("res://remaster/visuals/palm_timber.gdshader")
const BARK := Color("#644833")
const REED := Color("#87673e")
const ROOF := Color("#826635")
const LEAF := Color("#326b37")
const LEAF_TIP := Color("#679244")

static func mount(owner: Node3D, level: String, stations: Array[MeshInstance3D]) -> Dictionary:
	var recipe: Array = Sites.data.get(level, [])
	if recipe.is_empty(): return {}
	var palm_wood := MeshKit.new()
	var crowns := MeshKit.new()
	palm_wood.begin()
	crowns.begin()
	var palms := 0
	var huts := 0
	var groups := {}
	for site: Array in recipe:
		var at := Vector3(site[2],site[3],site[4])
		var direction := float(site[5])
		var size := float(site[6])
		groups[site[0]] = true
		if site[1] == "hut":
			var shelter := MeshKit.new()
			shelter.begin()
			var pile_depth := float(site[7]) if site.size() > 7 else 0.0
			_shelter(shelter, at, direction, size, site[0] in ["upper_garden", "pyramid_approach"], pile_depth)
			var node: MeshInstance3D = owner._mount(shelter.finish(), "VillageTimber%d" % huts, true)
			node.set_meta("dressing_zone", 1)
			var material := ShaderMaterial.new()
			material.shader = Timber
			material.set_shader_parameter("shelter_base", at)
			material.set_shader_parameter("shelter_scale", size)
			node.material_override = material
			stations.append(node)
			huts += 1
		else:
			_palm(palm_wood,crowns,at,direction,size)
			palms += 1
	for part in [[palm_wood,"PalmTimber"],[crowns,"PalmCrowns"]]:
		var node: MeshInstance3D = owner._mount(part[0].finish(),part[1],true)
		node.set_meta("dressing_zone",1)
		var material := ShaderMaterial.new()
		material.shader = Timber
		if part[0] == crowns:
			material.shader = Fronds
		elif part[0] == palm_wood:
			material.shader = PalmTimber
		node.material_override = material
		stations.append(node)
	return {"palms":palms,"huts":huts,"terraces":groups.keys()}

static func _palm(wood: MeshKit, leaves: MeshKit, foot: Vector3, yaw: float, height: float) -> void:
	var lean := Vector3(cos(yaw),0,sin(yaw))*height*.14
	var crown := foot+Vector3.UP*height+lean
	var stem_radius := height*.041
	var last := foot-Vector3.UP*.045
	for band in 9:
		var t := float(band+1)/9.
		var next := foot+Vector3.UP*height*t+lean*t*t
		var radius := stem_radius*lerpf(1.28,.57,t)
		wood.beam(last,next,radius,BARK.lightened(.028*(band%3)),8)
		wood.beam(next-Vector3.UP*.021,next+Vector3.UP*.004,radius*1.065,BARK.darkened(.22),8)
		last = next
	for frond in 11:
		var theta := yaw+TAU*frond/11.+.075*sin(frond*3.4)
		var radial := Vector3(cos(theta),0,sin(theta))
		var side := radial.cross(Vector3.UP)
		var upper := frond%3==0
		var length := height*(.56 if upper else .74)*(1.+.085*cos(frond*2.5))
		var previous := crown
		for section in 9:
			var t := float(section+1)/9.
			var bend := sin(t*PI)*(.25 if upper else .15) + t*(.13 if upper else -.19)
			var mid := crown+radial*length*t+Vector3.UP*height*bend
			leaves.beam(previous,mid,height*.0065*(1.03-.74*t),LEAF_TIP.darkened(.15),3)
			var span := (.034+.092*sin(PI*pow(t,.78)))*height
			for sign_side: float in [-1.,1.]:
				var edge := side*span*sign_side
				var end := mid+edge+radial*length*.115-Vector3.UP*span*.37
				var fold := previous.lerp(end,.53)+Vector3.UP*height*.018
				var base := mid.lerp(previous,.20)
				var shade := LEAF.lerp(LEAF_TIP,.19+float((section+frond)%4)*.065)
				leaves.triangle(previous,fold,end,shade.lightened(.08))
				leaves.triangle(previous,base,fold,shade)
				leaves.triangle(base,end,fold,shade.darkened(.07))
			previous = mid
	for nut in 3:
		var dir := Vector3(cos(yaw+nut*2.1),0,sin(yaw+nut*2.1))
		var size := height*.045
		wood.rings(crown+dir*size-Vector3.UP*size*1.4,[Vector2(-size,.012),Vector2(0,size),Vector2(size,.012)],6,[Color("#735832")],yaw)

static func _shelter(kit: MeshKit, base: Vector3, yaw: float, scale_factor: float, open: bool, pile_depth: float) -> void:
	var s := scale_factor
	var posts := 14
	var wall := .40*s
	var radius := .34*s
	var floor := base - Vector3.UP*.09
	if pile_depth > 0.0:
		for pile in 6:
			var angle := yaw + TAU * pile / 6.0
			var top := base + Vector3(cos(angle), 0, sin(angle)) * .26 * s
			kit.beam(top - Vector3.UP * pile_depth, top, .025 * s, BARK, 6)
	kit.rings(floor,[Vector2(0,radius*1.09),Vector2(.118,radius*1.09)],14,[Color("#876642")],yaw)
	for i in posts:
		var a := yaw+TAU*(i-.5)/posts
		var b := yaw+TAU*(i+.5)/posts
		var p := base+Vector3(cos(a),0,sin(a))*radius
		var q := base+Vector3(cos(b),0,sin(b))*radius
		if i in [0,1,posts-1] or (open and i%3!=0): continue
		kit.quad(q,p,p+Vector3.UP*wall,q+Vector3.UP*wall,REED.darkened(.25 if i%2==0 else .19))
		for rib in 4:
			var root := p.lerp(q,(rib+.35)/4.)
			kit.beam(root,root+Vector3.UP*wall,.012*s,REED.lightened(float((rib+i)%4)*.04),4)
		for y_ratio: float in [.18,.73]:
			kit.beam(p+Vector3.UP*wall*y_ratio,q+Vector3.UP*wall*y_ratio,.010*s,BARK,4)
	if not open:
		# Lined rear wall catches little light under the deep overhang.
		var inward := Vector3(cos(yaw),0,sin(yaw))
		var side := inward.cross(Vector3.UP)
		var inside := base-inward*radius*.77
		var left := inside-side*radius*.57
		var right := inside+side*radius*.57
		kit.quad(left,right,right+Vector3.UP*wall,left+Vector3.UP*wall,Color("#3a2b1f"))
	var ridge := base+Vector3.UP*wall
	# Stepped reed courses with visible overhang and a central bound finial.
	var roof_radius := radius*1.29
	for course in 4:
		var t := course*.23
		var next := minf(t+.30,1.)
		var outer := roof_radius*(1.-t)
		var inner := roof_radius*(1.-next)*.98
		var start := ridge+Vector3.UP*(t*.35-.045)*s
		kit.rings(start,[Vector2(0,outer),Vector2((next-t)*.35*s,inner)],18,[ROOF.lightened(.047*(course%3))],yaw)
		for straw in 36:
			var angle := yaw+TAU*(straw+.37*course)/36.
			var dir := Vector3(cos(angle),0,sin(angle))
			kit.beam(start+dir*outer-Vector3.UP*.012*s,start+dir*inner+Vector3.UP*((next-t)*.35*s),.004*s,ROOF.darkened(.11+.06*(straw%3)),3)
	kit.beam(ridge+Vector3.UP*.26*s,ridge+Vector3.UP*.35*s,.023*s,BARK,6)
	for side: float in [-1.,1.]:
		var angle := yaw+side*TAU*1.5/posts
		var door_post := base+Vector3(cos(angle),0,sin(angle))*radius
		kit.beam(door_post,door_post+Vector3.UP*wall,.023*s,BARK,6)
