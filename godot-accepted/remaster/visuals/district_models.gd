extends RefCounted
## Local-space market, craft, quay and street furniture. Prefabs face +Z.
## The caller mounts accessories on the same transform as their work station.

const MeshKit = preload("res://remaster/visuals/scenery_mesh.gd")
const CottageSeating = preload("res://remaster/visuals/granny_garden_seating.gd")
const TIMBER := Color("#674432")
const EDGE := Color("#ae7b4f")
const IRON := Color("#384047")
const BRASS := Color("#b38a49")
const SAND := Color("#d4af76")
const INDIGO := Color("#36586b")
const MADDER := Color("#9d4139")
const SAGE := Color("#56817a")
const LAMP := Color("#ffbe70")

static func build(kit: MeshKit, trade: String) -> Array:
	match trade:
		"cottage_seating":
			CottageSeating.build(kit)
		"offering":
			kit.box(Vector3.ZERO,Vector3(.7,.105,.36),Color("#917245"))
			kit.box(Vector3.UP*.105,Vector3(.60,.09,.30),Color("#b9a269"))
			kit.rings(Vector3(0,.19,0),[Vector2(0,.081),Vector2(.055,.10),Vector2(.078,.15),Vector2(.085,.133),Vector2(.048,.09)],12,[SAGE,BRASS,SAND,TIMBER])
			return [["ceramic", Vector3(.34,0,.13), .22, Color("#9a6b43"),SAGE]]
		"bath_linen", "bath_pitcher":
			_bench(kit, Vector3(-.07,0,-.02),.64,.25)
			if trade == "bath_linen":
				for i in range(3):
					var towel:=Vector3(-.14+i*.007,.25+.031*i,-.02+i*.006)
					kit.box(towel,Vector3(.25,.031,.17),[INDIGO,SAND,SAGE][i],.036*i)
					kit.box(towel+Vector3(.068,.031,.005),Vector3(.021,.003,.166),SAND,.036*i)
			return [["ceramic",Vector3(.26,0,.10),.32,SAGE,BRASS]]
		"planter", "garden_tools":
			kit.box(Vector3(-.04,0,-.06),Vector3(.62,.19,.29),Color("#897354"))
			kit.box(Vector3(-.04,.16,-.06),Vector3(.66,.047,.32),Color("#a3926a"))
			kit.box(Vector3(-.04,.207,-.06),Vector3(.58,.009,.24),Color("#4d4532"))
			var plants: Array[Color]=[Color("#4b7041"),Color("#72934b"),Color("#cba084")]
			var seeded := RandomNumberGenerator.new()
			seeded.seed=809
			for i in range(7):
				kit.tuft(Vector3(-.29+.079*i,.214,-.05+.055*(i%2)),.12+.06*seeded.randf(),plants,seeded,i%3==0)
			if trade=="garden_tools":
				kit.beam(Vector3(-.27,0,.19),Vector3(-.24,.42,-.02),.012,EDGE)
				kit.box(Vector3(-.27,.008,.18),Vector3(.067,.018,.099),IRON)
				return [["ceramic",Vector3(.34,0,.12),.23,Color("#a37352"),SAND]]
		"fish_trap":
			for i in range(2):
				var base:=Vector3(-.18+.34*i,0,-.014)
				for j in range(10):
					var theta:=TAU*j/10.0
					var radial:=Vector3(cos(theta),0,sin(theta))
					kit.beam(base+radial*.14,base+radial*.084+Vector3.UP*.22,.009,SAND,4)
				for j in range(5):
					var y:=.035+j*.042
					var radius:=.14-y*.25
					kit.rings(base,[Vector2(y,radius),Vector2(y+.008,radius*.99)],12,[EDGE])
			kit.coiled_rope(Vector3(.26,0,.13),.10,SAND,.6)
		"loom", "rugs", "dyer":
			_rug_trade(kit, trade)
			if trade == "dyer":
				return [["ceramic", Vector3(0.29, 0, 0.12), 0.27, SAGE, BRASS]]
		"spice_stall", "spice_sacks":
			_spices(kit, trade == "spice_stall")
			if trade == "spice_sacks":
				return [["ceramic", Vector3(0.31, 0, 0.15), 0.31, MADDER, SAND]]
		"water_carrier":
			_bench(kit, Vector3(-0.12, 0, -0.01), 0.47, 0.27)
			kit.coiled_rope(Vector3(-0.13, 0.27, 0), 0.079, SAND, 0.4)
			return [["ceramic", Vector3(0.25, 0, 0.10), 0.40, SAGE, BRASS],
				["ceramic", Vector3(-0.18, 0.27, -0.025), 0.22, MADDER, SAND]]
		"rain_catch":
			# A hopper feeds a wall bracket and bent downspout over a removable cask.
			kit.rings(Vector3(-0.20,0,-0.27), [Vector2(.65,.035), Vector2(.89,.04),Vector2(.98,.12)], 8, [IRON,IRON.lightened(.1)])
			kit.beam(Vector3(-.20,.67,-.27),Vector3(-.07,.47,-.04),.035,IRON)
			kit.box(Vector3(-.2,.75,-.38),Vector3(.18,.032,.26),IRON)
			kit.beam(Vector3(-.20,.94,-.52),Vector3(-.20,.91,-.27),.043,IRON)
			return [["wood", Vector3(-.06,0,-.02), .43, TIMBER, IRON]]
		"lantern_repair", "lamp_post":
			if trade == "lantern_repair":
				_bench(kit, Vector3.ZERO, .68, .27)
				kit.lamp_stand(Vector3(.16,.27,0),.24,IRON,BRASS,0)
				kit.coiled_rope(Vector3(-.17,.27,.03),.074,SAND,0.4)
			kit.box(Vector3(-.29,0,-.13),Vector3(.065,.86,.065),TIMBER)
			kit.beam(Vector3(-.29,.60,-.13),Vector3(-.08,.84,-.13),.023,IRON)
			kit.box(Vector3(-.12,.84,-.13),Vector3(.42,.038,.042),IRON)
			kit.beam(Vector3(.035,.85,-.13),Vector3(.035,.72,-.13),.011,IRON)
			var lamp := Vector3(.035,.53,-.13)
			kit.rings(lamp,[Vector2(0,.016),Vector2(.028,.07),Vector2(.044,.062),Vector2(.15,.050),Vector2(.18,.070),Vector2(.205,.013)],8,[IRON,BRASS,LAMP,IRON,IRON])
			for theta: float in [0, PI*.5, PI, PI*1.5]:
				var radial:= Vector3(cos(theta),0,sin(theta))
				kit.beam(lamp+radial*.064+Vector3.UP*.036,lamp+radial*.051+Vector3.UP*.158,.006,IRON,4)
			if trade == "lantern_repair":
				return [["crate", Vector3(.33,0,.13), .22, TIMBER, IRON]]
		"woodpile", "log_delivery":
			_logs(kit,trade == "log_delivery")
		"net_rack", "fish_rack":
			_harbor(kit,trade == "fish_rack")
	return []

static func _bench(kit: MeshKit, center: Vector3, width: float, height: float) -> void:
	for x: float in [-.39,.39]:
		for z: float in [-.095,.095]:
			kit.box(center+Vector3(width*x,0,z),Vector3(.045,height,.046),TIMBER)
	for i in range(3):
		kit.box(center+Vector3(0,height-.027,(i-1)*.087),Vector3(width,.027,.083),EDGE.darkened(i*.064))

static func _frame(kit: MeshKit, width: float, height: float) -> void:
	for x: float in [-.5,.5]:
		kit.box(Vector3(width*x,0,-.14),Vector3(.047,height,.047),TIMBER)
	kit.beam(Vector3(-width*.57,height-.027,-.14),Vector3(width*.57,height-.027,-.14),.025,EDGE)

static func _rug(kit: MeshKit, x: float, y: float, z: float, w: float, h: float, color: Color) -> void:
	# Hang the cloth from the rod in folds. Painted bands and warp threads
	# sit in front of this surface, so diagonal views still show the weave.
	for panel in range(12):
		var x0: float = x + w * (float(panel)/12.0-.5)
		var x1: float = x + w * (float(panel+1)/12.0-.5)
		var fold0: float = .008 + .010*cos(panel*PI*.5)
		var fold1: float = .008 + .010*cos((panel+1)*PI*.5)
		var top0:=Vector3(x0,y+h,z-.030+fold0*.3)
		var top1:=Vector3(x1,y+h,z-.030+fold1*.3)
		var bottom0:=Vector3(x0,y,z-.033+fold0)
		var bottom1:=Vector3(x1,y,z-.033+fold1)
		var shade := color.darkened(.04+.10*(.5+.5*cos(panel*PI*.5)))
		kit.gradient_quad(top0,top1,bottom1,bottom0,shade.lightened(.05),shade.darkened(.09))
	for row in [0.10,0.17,0.83,0.9]:
		var bottom := y+h*float(row)
		kit.quad(Vector3(x-w/2,bottom,z+.006),Vector3(x+w/2,bottom,z+.006),Vector3(x+w/2,bottom+h*.027,z+.006),Vector3(x-w/2,bottom+h*.027,z+.006),SAND)
	for i in range(3):
		var mid:=Vector3(x+w*.24*(i-1), y+h*.52,z+.009)
		kit.quad(mid+Vector3.DOWN*h*.17,mid+Vector3.RIGHT*w*.10,mid+Vector3.UP*h*.17,mid+Vector3.LEFT*w*.10,BRASS)
		kit.quad(mid+Vector3.DOWN*h*.09+Vector3.BACK*.002,mid+Vector3.RIGHT*w*.05+Vector3.BACK*.002,mid+Vector3.UP*h*.09+Vector3.BACK*.002,mid+Vector3.LEFT*w*.05+Vector3.BACK*.002,INDIGO)
	for i in range(9):
		var fringe := Vector3(x+w*(i/8.0-.5),y-.025,z+.002)
		kit.box(fringe,Vector3(.007,.03,.006),SAND)

static func _rug_trade(kit: MeshKit, trade: String) -> void:
	var width := .58 if trade == "dyer" else .76
	_frame(kit,width,.85)
	_rug(kit,-.06 if trade=="dyer" else 0.0,.25,-.10,width*.76,.53,INDIGO if trade=="loom" else MADDER)
	if trade=="loom":
		for i in range(13):
			var x:float=-.27+i*.045
			kit.beam(Vector3(x,.11,.06),Vector3(x,.27,-.106),.003,SAND)
		kit.beam(Vector3(-.32,.13,.06),Vector3(.32,.13,.06),.018,TIMBER)
	elif trade=="rugs":
		for i in range(3):
			var y:=.055+.070*int(i==2)
			var z:=.06+.093*(i%2)
			kit.beam(Vector3(-.31,y,z),Vector3(.25-.04*i,y,z),.050,[INDIGO,MADDER,SAGE][i],10)
			kit.beam(Vector3(-.15,y,z),Vector3(-.12,y,z),.052,SAND,10)

static func _spices(kit: MeshKit, canopy: bool) -> void:
	var height := .31 if canopy else 0.0
	if canopy:
		_bench(kit, Vector3.ZERO,.82,height)
		_frame(kit,.77,.85)
		for i in range(7):
			var a:float=-.46+.92*i/7.0
			var b:float=a+.92/7.0
			var tone:= MADDER if i%2==0 else SAND
			kit.quad(Vector3(a,.86,-.23),Vector3(b,.86,-.23),Vector3(b,.73,.19),Vector3(a,.73,.19),tone)
			kit.triangle(Vector3(a,.73,.19),Vector3(b,.73,.19),Vector3((a+b)*.5,.665,.20),tone.darkened(.08))
		for x: float in [-.38,.38]:
			kit.beam(Vector3(x,.60,-.14),Vector3(x,.73,.18),.014,TIMBER)
	for i in range(3):
		var pt:=Vector3(-.25+i*(.24 if canopy else .17),height, .015 if i!=1 else .057)
		var radius:=.088 if canopy else .11
		kit.rings(pt,[Vector2(0,.70*radius),Vector2(.025,radius*.94),Vector2(.057,radius),Vector2(.066,radius*1.08),Vector2(.077,radius*.93)],14,[SAND.darkened(.38),SAND.darkened(.21),EDGE,SAND])
		kit.rings(pt,[Vector2(.075,radius*.93),Vector2(.095,radius*.61),Vector2(.13,.008)],10,[[Color("#c88b38"),Color("#a24234"),Color("#b2965a")][i]])

static func _logs(kit: MeshKit, loadout: bool) -> void:
	for z: float in [-.14,.14]:
		kit.box(Vector3(0,.025,z),Vector3(.75,.052,.055),TIMBER)
	for i in range(6):
		var row:=0 if i<3 else (1 if i<5 else 2)
		var column:=i if row==0 else (i-3 if row==1 else 0)
		var x:float=(column-(2-row)*.5)*.16
		var length := .30+.025*(i%3)
		var c := Vector3(x,.12+.119*row,0)
		kit.beam(c+Vector3.FORWARD*length*.5,c+Vector3.BACK*length*.5,.085,TIMBER.darkened(.05*(i%2)),9)
		kit.beam(c+Vector3.BACK*length*.5,c+Vector3.BACK*(length*.5+.007),.071,EDGE,9)
		kit.beam(c+Vector3.BACK*(length*.5+.007),c+Vector3.BACK*(length*.5+.010),.030,Color("#8f6746"),9)
	if loadout:
		for x: float in [-.34,.34]:
			kit.box(Vector3(x,.02,0),Vector3(.043,.43,.059),IRON)
		kit.beam(Vector3(-.34,.28,0),Vector3(.34,.28,0),.010,SAND)

static func _harbor(kit: MeshKit, fish: bool) -> void:
	_frame(kit,.76,.77)
	if fish:
		for i in range(5):
			var x:float=(i-2)*.128
			kit.beam(Vector3(x,.74,-.14),Vector3(x,.63,-.13),.005,SAND)
			var body:=Vector3(x,.48+(i%2)*.019,-.13)
			kit.rings(body,[Vector2(-.11,.008),Vector2(-.022,.031),Vector2(.05,.034),Vector2(.085,.025),Vector2(.11,.008)],9,[Color("#566f6b"),Color("#859285"),Color("#758578"),Color("#7c8171")])
			kit.box(body+Vector3(.008,.065,.027),Vector3(.009,.009,.005),IRON)
			kit.triangle(body+Vector3(0,-.09,0),body+Vector3(-.043,-.16,0),body+Vector3(.026,-.147,0),Color("#66837e"))
	else:
		for i in range(8):
			var x:float=-.32+i*.091
			var sag:=.045*cos(x*6.0)
			kit.beam(Vector3(x,.72,-.13),Vector3(x,.23-sag,-.06),.006,SAND,4)
		for j in range(6):
			var y:float=.24+j*.084
			for i in range(7):
				var x:float=-.32+i*.091
				kit.beam(Vector3(x,y-.045*cos(x*6.0),-.08),Vector3(x+.091,y-.045*cos((x+.091)*6.0),-.08),.005,SAND,4)
		kit.coiled_rope(Vector3(.24,0,.15),.12,SAND,.3)



static func add_lantern_light(station: MeshInstance3D) -> void:
	var glass := CylinderMesh.new()
	glass.radial_segments = 8
	glass.rings = 1
	glass.bottom_radius = .063
	glass.top_radius = .051
	glass.height = .104
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#b88a55")
	material.emission_enabled = true
	material.emission = Color("#ffb267")
	material.emission_energy_multiplier = .65
	var lamp := MeshInstance3D.new()
	lamp.name = "LanternGlass"
	lamp.mesh = glass
	lamp.position = Vector3(.035,.627,-.13)
	lamp.material_override = material
	lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	station.add_child(lamp)
	var light := OmniLight3D.new()
	light.name = "LanternLight"
	light.position = lamp.position
	light.light_color = Color("#ffb978")
	light.light_energy = .37
	light.omni_range = 1.45
	light.distance_fade_enabled = true
	light.distance_fade_begin = 5.0
	light.distance_fade_length = 2.0
	station.add_child(light)
