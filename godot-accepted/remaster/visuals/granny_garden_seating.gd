extends RefCounted
## One paired bench and tea table. Local +Z looks from the cottage into the garden.
## Feet extend below the surveyed lawn so the furniture meets its slight grade.

const MeshKit = preload("res://remaster/visuals/scenery_mesh.gd")
const BENCH := Vector3(.10, 0, 0)
const TABLE := Vector3(-.355, 0, .038)
const SEAT_HEIGHT := .122
const HALF_SPACING := .145
const LEG_X := .270
const BACK_FOOT := -.091
const FRONT_FOOT := .099
const TABLE_SCALE := .56
const TABLE_HEIGHT := .34 * TABLE_SCALE
const SAGE := Color("#557969")
const PAINT_EDGE := Color("#85a88a")
const WOOD := Color("#b27c4b")
const END_GRAIN := Color("#855a36")
const CHINA := Color("#e6ddc9")
const GLAZE := Color("#638b98")
const FOOT_Y := -.039

static func seat_anchor(slot: int) -> Vector3:
	return BENCH + Vector3(-HALF_SPACING if slot == 0 else HALF_SPACING, SEAT_HEIGHT, -.015)

static func stand_anchor(slot: int) -> Vector3:
	return seat_anchor(slot) + Vector3(0, -SEAT_HEIGHT, .345)

static func build(kit: MeshKit) -> void:
	# The full arm span is .60 units. The native models' hips are .14 (Bugs)
	# and .04 (Taz) above their feet. Two low places let both sit on the boards.
	for side: float in [-1.0, 1.0]:
		var x := side * LEG_X
		_post(kit, Vector3(x, FOOT_Y, FRONT_FOOT), Vector3(x, .198, .086), .026, .026, SAGE)
		_post(kit, Vector3(x, FOOT_Y, BACK_FOOT), Vector3(x, .268, -.122), .027, .028, SAGE)
		# The end section of each curved arm broadens into a handrest.
		var arm: Array[Vector3] = [
			Vector3(x,.204,-.111),Vector3(x,.203,-.046),Vector3(x,.192,.020),
			Vector3(x,.188,.071),Vector3(x,.196,.105),Vector3(x,.194,.115)]
		var arm_widths := [.029,.031,.034,.039,.038,.027]
		for i in arm.size()-1:
			_arm(kit,arm[i],arm[i+1],arm_widths[i],arm_widths[i+1])
		kit.box(BENCH + Vector3(x,.086,0), Vector3(.022,.029,.199), SAGE)
	kit.box(BENCH + Vector3(0,.085,.083), Vector3(.54,.029,.019), SAGE)
	kit.box(BENCH + Vector3(0,.092,-.079), Vector3(.54,.027,.019), SAGE)
	for i in 5:
		_board(kit,BENCH+Vector3(0,SEAT_HEIGHT,-.066+.033*i),.536,.029,.012,WOOD.darkened(.035*(i%2)),0)
	# Spaced slats give the back its silhouette even against the dark cottage.
	# They sit between a shallow bottom rail and an arched crest.
	for i in 9:
		var x := (i-4)*.053
		_post(kit, Vector3(x,.149,-.083),Vector3(x,.238+.014*(1.0-pow(x/.22,2)),-.108),.024,.011,
			PAINT_EDGE.darkened(.12 + .035*(i%2)))
	_board(kit,BENCH+Vector3(0,.150,-.087),.544,.027,.018,SAGE,deg_to_rad(75))
	for i in 8:
		var x1 := -.284+.071*i
		var x2 := x1+.071
		_crest(kit,x1,x2)
	_table(kit)

static func _post(kit: MeshKit, start: Vector3, end: Vector3, width: float, depth: float, color: Color) -> void:
	var corners := [Vector3(-width,0,-depth),Vector3(width,0,-depth),Vector3(width,0,depth),Vector3(-width,0,depth)]
	for i in 4:
		var a: Vector3 = corners[i] * .5
		var b: Vector3 = corners[(i+1)%4] * .5
		kit.quad(BENCH+start+a,BENCH+start+b,BENCH+end+b,BENCH+end+a,color)
	kit.quad(BENCH+end+corners[0]*.5,BENCH+end+corners[1]*.5,BENCH+end+corners[2]*.5,BENCH+end+corners[3]*.5,color.lightened(.08))

static func _arm(kit: MeshKit, p: Vector3, q: Vector3, from_width: float, to_width: float) -> void:
	var a := BENCH+p-Vector3.RIGHT*from_width*.5
	var b := BENCH+p+Vector3.RIGHT*from_width*.5
	var c := BENCH+q+Vector3.RIGHT*to_width*.5
	var d := BENCH+q-Vector3.RIGHT*to_width*.5
	var down := Vector3.DOWN*.014
	kit.quad(a,b,c,d,PAINT_EDGE)
	kit.quad(a+down,d+down,c+down,b+down,SAGE.darkened(.12))
	kit.quad(a,d,d+down,a+down,SAGE)
	kit.quad(c,b,b+down,c+down,SAGE)
	kit.quad(d,c,c+down,d+down,SAGE)

static func _crest(kit: MeshKit,x1: float,x2: float) -> void:
	var a := BENCH+Vector3(x1,.267+.018*(1.0-pow(x1/.284,2)),-.121)
	var b := BENCH+Vector3(x2,.267+.018*(1.0-pow(x2/.284,2)),-.121)
	var bottom := Vector3(0,-.031,.005)
	var back := Vector3(0,0,-.019)
	kit.quad(a+bottom,a,b,b+bottom,PAINT_EDGE.darkened(.04))
	kit.quad(b+bottom+back,b+back,a+back,a+bottom+back,SAGE)
	kit.quad(a+back,b+back,b,a,PAINT_EDGE.lightened(.08))
	kit.quad(a+bottom,b+bottom,b+bottom+back,a+bottom+back,SAGE)
	if x1 < -.28:
		kit.quad(a+bottom+back,a+back,a,a+bottom,SAGE)
	if x2 > .28:
		kit.quad(b+bottom,b,b+back,b+bottom+back,SAGE)

static func _board(kit: MeshKit, mid: Vector3, width: float, depth: float, thickness: float, color: Color, angle: float) -> void:
	# Rounded plank ends keep the silhouettes readable in side profile.
	var x := width*.5
	var z := depth*.5
	var nip := minf(.018, z*.48)
	var corners := [Vector2(-x+nip,-z),Vector2(x-nip,-z),Vector2(x,-z+nip),Vector2(x,z-nip),
		Vector2(x-nip,z),Vector2(-x+nip,z),Vector2(-x,z-nip),Vector2(-x,-z+nip)]
	var top := PackedVector3Array()
	var low := PackedVector3Array()
	for corner: Vector2 in corners:
		top.append(mid+Vector3(corner.x,0,corner.y).rotated(Vector3.RIGHT,angle))
		low.append(mid+Vector3(corner.x,-thickness,corner.y).rotated(Vector3.RIGHT,angle))
	for i in corners.size():
		var j := (i+1)%corners.size()
		kit.quad(low[i],low[j],top[j],top[i],color.darkened(.12))
	for i in range(1,corners.size()-1):
		kit.triangle(top[0],top[i],top[i+1],color)
		kit.triangle(low[0],low[i+1],low[i],color.darkened(.18))

static func _table(kit: MeshKit) -> void:
	for leg in 3:
		var theta := TAU*leg/3.0+PI*.5
		var dir := Vector3(cos(theta),0,sin(theta))
		kit.beam(TABLE+dir*.092+Vector3.UP*FOOT_Y,TABLE+dir*.065+Vector3.UP*(TABLE_HEIGHT-.012),.012,SAGE)
		kit.beam(TABLE+dir*.080+Vector3.UP*.056,TABLE+Vector3.UP*.060,.008,PAINT_EDGE)
	kit.rings(TABLE,[Vector2(TABLE_HEIGHT-.019,.102),Vector2(TABLE_HEIGHT-.014,.114),
		Vector2(TABLE_HEIGHT-.004,.114),Vector2(TABLE_HEIGHT,.110)],16,[END_GRAIN,WOOD,WOOD.lightened(.10)])
	var tea := TABLE+Vector3(.025,TABLE_HEIGHT,.001)
	kit.rings(tea,[Vector2(.001,.028),Vector2(.004,.034),Vector2(.007,.029)],12,[CHINA,GLAZE])
	kit.rings(tea,[Vector2(.005,.013),Vector2(.010,.015),Vector2(.036,.024),Vector2(.039,.023),
		Vector2(.038,.020)],12,[CHINA,CHINA,GLAZE,CHINA,Color("#643d2a")])
	for segment in 6:
		var a := -PI/2+PI*segment/6.0
		var b := -PI/2+PI*(segment+1)/6.0
		kit.beam(tea+Vector3(.019+.013*cos(a),.025+.010*sin(a),0),
			tea+Vector3(.019+.013*cos(b),.025+.010*sin(b),0),.003,CHINA)
