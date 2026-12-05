extends RefCounted
## Shared folded-wing fruit bat. Wings are rigged procedurally in the shader.
const Wings := preload("res://remaster/visuals/window_bat.gdshader")

static func mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fur := Color("#342b43")
	var nose := Vector3(0,.014,.067)
	var tail := Vector3(0,-.014,-.080)
	var sides := [Vector3(-.027,0,0),Vector3(0,.031,.018),Vector3(.027,0,0),Vector3(0,-.022,.006)]
	for i in 4:
		_triangle(st,nose,sides[i],sides[(i+1)%4],fur,0.0)
		_triangle(st,tail,sides[(i+1)%4],sides[i],fur.darkened(.16),0.0)
	for sign_x: float in [-1.0,1.0]:
		var ear := Vector3(.021*sign_x,.062,.040)
		_triangle(st,ear,Vector3(.004*sign_x,.020,.061),Vector3(.028*sign_x,.015,.030),Color("#66516f"),0.0)
		var palm := Vector3(.101*sign_x,.017,.028)
		# A thumb, a long leading edge and three scallops break up each wing silhouette.
		var scallops := [
			Vector3(.019,0,.035),Vector3(.105,.017,.046),Vector3(.183,.001,.018),
			Vector3(.229,-.014,-.020),Vector3(.177,-.004,-.025),Vector3(.157,-.020,-.056),
			Vector3(.123,-.001,-.046),Vector3(.094,-.015,-.082),Vector3(.065,-.002,-.059),
			Vector3(.029,-.010,-.069),Vector3(.017,0,-.046)]
		for i in scallops.size()-1:
			var a:Vector3=scallops[i]
			var b:Vector3=scallops[i+1]
			a.x*=sign_x
			b.x*=sign_x
			_triangle(st,palm,a,b,Color("#695371").darkened(.08+float(i%3)*.065),1.0)
	st.generate_normals()
	return st.commit()

static func _triangle(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,color:Color,wing:float) -> void:
	for vert:Vector3 in [a,b,c]:
		st.set_color(color)
		st.set_uv(Vector2(wing,0.0))
		st.add_vertex(vert)