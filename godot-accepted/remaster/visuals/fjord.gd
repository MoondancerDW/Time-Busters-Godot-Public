extends RefCounted
# The datum and orientation are fixed to VICA01's working pier in R12 world space.
const DATUM=Vector3(-.49,-1.405,4.08)
const HEADING=Vector3(1.67,0,1.69)
const WATER=-1.405
var root:Node3D
var surface:SurfaceTool
var material:ShaderMaterial
var total:=0
var rng:=RandomNumberGenerator.new()
const D=[19.,25.,31.,37.,44.,51.,59.,68.,78.,89.,101.,114.,127.]
const L=[-29.,-24.,-20.5,-18.,-11.,-12.5,-9.,-5.8,-7.,-2.5,1.,7.,12.]
const R=[30.,25.,24.,21.,22.,20.,24.,22.,23.5,26.,26.,30.,32.]
const LH=[17.,17.,13.,11.,18.,20.,19.,10.,14.,21.,24.,16.,10.]
const RH=[18.,13.,19.,25.,24.,21.,15.,19.,22.,28.,20.,14.,12.]
# Near-vertical lower rocks and the wide glacial benches are modelled in section.
const WIDTH=[0.,.02,.065,.24,.27,.42,.59,.78,1.,1.21,1.75]
const LIFT=[-.12,.035,.24,.26,.47,.49,.67,.83,1.,.86,.54]
func q(x:float,y:float,d:float)->Vector3:return Vector3(x,y,-d)
func begin():
	surface=SurfaceTool.new();surface.begin(Mesh.PRIMITIVE_TRIANGLES)
func triangle(a:Vector3,b:Vector3,c:Vector3,kind:float,variation:float,shade:float=1.):
	var normal=(b-a).cross(c-a).normalized()
	if normal.y<0.:normal=-normal
	var lum=float(clamp(.80+.28*normal.dot(Vector3(-.63,.68,.37).normalized()),.60,1.11))*shade
	for p:Vector3 in [a,b,c]:
		surface.set_color(Color(clampf(lum,0.,1.),clampf(normal.y,.0,1.),variation,1.))
		surface.set_uv(Vector2(kind,.0));surface.add_vertex(p)
	total+=1
func quad(a:Vector3,b:Vector3,c:Vector3,d:Vector3,kind:float,variation:float):
	triangle(a,b,c,kind,variation);triangle(a,c,d,kind,variation*.91+.03)
func finish(title:String):
	var mesh=MeshInstance3D.new();mesh.name=title;mesh.mesh=surface.commit()
	mesh.material_override=material;mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mesh);mesh.add_to_group("fjord_mesh")
func bank_point(side:int,station:float,col:int)->Vector3:
	var i=mini(floori(station),D.size()-2);var t=station-i
	var d=lerpf(D[i],D[i+1],t)
	var heights:Array=LH if side<0 else RH
	var edge:Array=L if side<0 else R
	var inner=lerpf(edge[i],edge[i+1],t)
	var h=lerpf(heights[i],heights[i+1],t)
	var span=15.0+3.0*sin(d*.146+side*.9)+3.1*sin(d*.054)
	var w:float=WIDTH[col];var lift:float=LIFT[col]
	var bend=(.46*sin(d*.49+col*.89)+.38*sin(d*.26+col*.48))*(.33+.78*w)
	var x=inner+side*(span*w+bend)+.27*sin(d*.6+col*.81)
	var depth=d+(.64*sin(col*.78+d*.21)+sin(d*.10+side)*2.3)*w
	var hnoise=sin(d*.35+col*.55)*(.22+.34*w)+cos(d*.21-col*.39)*(.14+.25*w)
	var y=h*lift+hnoise if col>0 else -2.8
	return q(x,y,depth)

func bank_foot(top: Vector3, side: int, station: float, col: int) -> Vector3:
	var run := clampf(top.y * 0.28, 0.0, 5.0)
	var outward_x := float(side) * run if col == WIDTH.size() - 1 else 0.0
	var outward_z := run if is_zero_approx(station) else 0.0
	if is_equal_approx(station, float(D.size() - 1)):
		outward_z = -run
	return Vector3(top.x + outward_x, -2.8, top.z + outward_z)

# The water-facing bank is already continuous down to its toe. Extend the
# other edges beneath the water so a side view cannot see underneath a ridge.
func close_bank(side: int) -> void:
	var last_station := float(D.size() - 1)
	var outer_col := WIDTH.size() - 1
	for station: float in [0.0, last_station]:
		for col in range(outer_col):
			var a := bank_point(side, station, col)
			var b := bank_point(side, station, col + 1)
			quad(a, b, bank_foot(b, side, station, col + 1), bank_foot(a, side, station, col),
				0.05, 0.36 + 0.19 * sin(col * 1.57))
	for row in (D.size() - 1) * 2:
		var station_a := row * 0.5
		var station_b := (row + 1) * 0.5
		var a := bank_point(side, station_a, outer_col)
		var b := bank_point(side, station_b, outer_col)
		quad(a, b, bank_foot(b, side, station_b, outer_col), bank_foot(a, side, station_a, outer_col),
			0.05, 0.39 + 0.17 * sin(row * 1.31))
# Bedrock spurs break the inner rock wall between successive glacier benches.
func toe_spur(side:int,station:float,seed_num:int):
	var gen=RandomNumberGenerator.new();gen.seed=seed_num
	var base=bank_point(side,station,0)
	var height=lerpf(3.7,9.3,gen.randf());var width=gen.randf_range(1.1,3.6)
	var reach=gen.randf_range(1.1,2.9);var half=gen.randf_range(2.8,5.9)
	var rings=[]
	for j in 4:
		var r:float=[1.,1.06,.79,.25][j];var elev:float=[-1.2,.1,height*.50,height][j]
		var shift:float=[-reach,-reach,-reach*.12,1.8][j]
		var circle=[]
		for k in 9:
			var a=TAU*k/9.+.21
			var sx=side*(shift+width*r*cos(a))*gen.randf_range(.94,1.06)
			var dep=half*r*sin(a)*gen.randf_range(.88,1.10)
			var y=elev+sin(a*1.9+seed_num)*.28+gen.randf_range(-.16,.16)
			circle.append(Vector3(base.x+sx,y,base.z+dep+.45*float(j)))
		rings.append(circle)
	for j in 3:
		for k in 9:
			var z=(k+1)%9
			quad(rings[j][k],rings[j][z],rings[j+1][z],rings[j+1][k],.07,gen.randf_range(.18,.88))
	for k in range(1,8):triangle(rings[3][0],rings[3][k],rings[3][k+1],.24,.65)
func bench(side:int):
	begin()
	for row in (D.size()-1)*2:
		for col in WIDTH.size()-1:
			var at=bank_point(side,row/2.,col);var bt=bank_point(side,(row+1)/2.,col)
			var ct=bank_point(side,(row+1)/2.,col+1);var dt=bank_point(side,row/2.,col+1)
			var kind=0.24 if col in [2,4] else .05
			quad(at,bt,ct,dt,kind,rng.randf_range(.15,.84))
	close_bank(side)
	for v:float in [.63,1.88,2.45,3.65,4.85,5.40,6.83,8.23,9.64]:
		toe_spur(side,clampf(v+.24*sin(v*3.65+side),.0,12.),roundi(v*332)+side)
	finish("WestGlacialWall" if side<0 else "EastGlacialWall")
# The offset, non-circular summit rings follow the accepted Moon Valley fjord.
func crag(x:float,d:float,rx:float,rz:float,h:float,seednum:int):
	var gen=RandomNumberGenerator.new();gen.seed=seednum
	var rings=[];var cuts=[];var slices=16
	for k in slices:cuts.append(gen.randf_range(.78,1.13))
	var angle=gen.randf_range(0.,TAU)
	for j in 6:
		var row=[];var width:float=[1.,.89,.68,.46,.24,.055][j]
		var alt:float=[-.16,.22,.43,.72,.88,1.0][j]
		for k in slices:
			var a=TAU*k/slices+angle
			row.append(q(x+rx*(cos(a)*width*cuts[k]+.24*alt),h*(alt+gen.randf_range(-.037,.037)),d+rz*(sin(a)*width*cuts[k]+.11*alt)))
		rings.append(row)
	for j in 5:
		for k in slices:
			var n=(k+1)%slices
			quad(rings[j][k],rings[j][n],rings[j+1][n],rings[j+1][k],.58,gen.randf_range(.20,.81))
	for k in range(1,slices-1):triangle(rings[5][0],rings[5][k],rings[5][k+1],.58,.59)
func peaks():
	begin()
	for v in [[-122.,103.,40.,13.,32.,77],[-82.,103.,28.,14.,28.,176],[-55.,113.,33.,17.,37.,619],[-29.,108.,29.,17.,27.,731],[-11.,110.,14.,13.,23.,214],[3.,116.,18.,10.,19.,415],[13.,127.,14.,9.,11.,617],[30.,142.,19.,12.,6.3,305],[47.,131.,21.,14.,15.,311],[64.,113.,23.,15.,33.,321],[85.,106.,27.,19.,36.,432],[116.,110.,26.,18.,32.,816]]:
		crag(v[0],v[1],v[2],v[3],v[4],v[5])
	finish("DistantSnowShoulders")
func fir(at:Vector3,h:float):
	for j in 3:
		var radius=h*[.31,.24,.16][j]
		var y:float=[.11,.35,.58][j]*h
		var cap=at+Vector3.UP*(y+[.49,.42,.35][j]*h)
		for k in 5:
			var a=TAU*k/5.+.3*j;var b=TAU*(k+1)/5.+.3*j
			triangle(at+Vector3(cos(a)*radius,y,sin(a)*radius),at+Vector3(cos(b)*radius,y,sin(b)*radius),cap,.96,.30+.13*j)
func tree_belts():
	begin()
	for side:int in [-1,1]:
		for center:float in [1.4,3.2,4.9,6.6,8.4,10.2]:
			var count=rng.randi_range(26,48)
			for index in count:
				var row=clampf(center+rng.randfn(0.,.44),.1,11.8)
				var belt=2 if index%5!=0 else 4
				var point=bank_point(side,row,belt).lerp(bank_point(side,row,belt+1),rng.randf_range(.13,.96))
				point.y-=.11
				fir(point,rng.randf_range(.38,1.73)*(1.04+.22*sin(row*3.25+side)))
	finish("WindBentSpruceBelts")
func build(game:Node, datum:Vector3, heading:Vector3, moonlit:bool):
	root=Node3D.new();root.name="DaylightFjord";game.add_child(root)
	var forward=heading.normalized();var right=forward.cross(Vector3.UP)
	root.global_transform=Transform3D(Basis(right,Vector3.UP,-forward),datum)
	material=ShaderMaterial.new();material.shader=preload("res://remaster/visuals/fjord_surface.gdshader")
	material.set_shader_parameter("moonlight", 0.7 if moonlit else 0.0)
	rng.seed=47127
	peaks();bench(-1);bench(1);tree_belts()
	return root
