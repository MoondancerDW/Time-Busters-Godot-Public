extends RefCounted
## Pairs behind authored window openings. One draw per native wall batch,
## including the raised lid shells. The building keeps its original collision.

const EyeShader := preload("res://remaster/visuals/window_eyes.gdshader")
var flights := preload("res://remaster/visuals/window_flights.gd").new()
const ROWS := 8
const COLUMNS := 14
var pairs: Array[Dictionary] = []
var _walls: Array[MeshInstance3D] = []
var _positions := {}
var _enabled := true
var _review_time := -1.0
var _time := 0.0
var _material := ShaderMaterial.new()

func _init() -> void:
	_material.shader = EyeShader

func clear() -> void:
	flights.new_visit()
	pairs.clear()
	_walls.clear()
	_positions.clear()
	_review_time = -1.0
	set_presentation_time(0.0)

func set_enabled(enabled: bool) -> void:
	_enabled = enabled
	if not enabled: flights.stop_flight()
	for eyes in _walls:
		eyes.visible = enabled

func set_review_time(seconds: float) -> void:
	_review_time = seconds
	set_presentation_time(_time)

func set_presentation_time(seconds: float) -> void:
	_time = seconds
	flights.interpolate(seconds)
	if not pairs.is_empty():
		_material.set_shader_parameter("clock_seconds",_review_time if _review_time >= 0.0 else seconds)

func mount(wall: MeshInstance3D, anchors: Array, level: String, zone: int) -> void:
	var data := {"vertices":PackedVector3Array(),"normals":PackedVector3Array(),"tangents":PackedFloat32Array(),
		"uvs":PackedVector2Array(),"timing":PackedVector2Array(),"colors":PackedColorArray(),"indices":PackedInt32Array()}
	for placement: Dictionary in anchors:
		var pos: Vector3 = placement.center
		var outward: Vector3 = placement.outward
		var identity := "%s/%s" % [Vector3i((pos*1000).round()), Vector3i((outward*32).round())]
		if _positions.has(identity): continue
		_positions[identity] = true
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(level+identity)
		var row := placement.duplicate()
		row.zone = zone
		row.period = rng.randf_range(3.25,6.35)
		row.phase = rng.randf_range(0.5,row.period - 0.4)
		row.eye_width = row.radii.x*2.0
		row.wall = wall
		pairs.append(row)
		for side in [-1.0,1.0]:
			var center: Vector3 = pos + (placement.separation as Vector3)*side*.5
			_shell(data,row,center,side,false)
			_shell(data,row,center,side,true)
	if data.vertices.is_empty(): return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = data.vertices
	arrays[Mesh.ARRAY_NORMAL] = data.normals
	arrays[Mesh.ARRAY_TANGENT] = data.tangents
	arrays[Mesh.ARRAY_TEX_UV] = data.uvs
	arrays[Mesh.ARRAY_TEX_UV2] = data.timing
	arrays[Mesh.ARRAY_COLOR] = data.colors
	arrays[Mesh.ARRAY_INDEX] = data.indices
	var surface := ArrayMesh.new()
	surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var pair_mesh := MeshInstance3D.new()
	pair_mesh.name = "WindowEyes"
	pair_mesh.mesh = surface
	pair_mesh.material_override = _material
	pair_mesh.layers = wall.layers
	pair_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pair_mesh.visible = _enabled
	wall.add_child(pair_mesh)
	_walls.append(pair_mesh)
	set_presentation_time(_time)

func sync_wall_layers() -> void:
	for eyes in _walls:
		eyes.layers = (eyes.get_parent() as MeshInstance3D).layers

func _shell(data: Dictionary,row: Dictionary,center: Vector3,side: float,lid: bool) -> void:
	var start: int = data.vertices.size()
	var right: Vector3 = row.right
	var up: Vector3 = row.up
	var out: Vector3 = row.outward
	var size: Vector3 = row.radii
	var lifted := 1.065 if lid else 1.0
	# The normal and tangent store a stable window basis for each camera's gaze.
	var handedness := signf(out.cross(right).dot(up))
	var timing := Vector2(row.period,row.phase)
	var attributes := Color(float(lid), float(side>0.0), float(row.style=="gate"),1.0)
	for lat in range(ROWS+1):
		var latitude := PI*(float(lat)/ROWS-.5)
		for lon in range(COLUMNS+1):
			var longitude := PI*(float(lon)/COLUMNS-.5)
			var q := Vector3(cos(latitude)*sin(longitude),sin(latitude),cos(latitude)*cos(longitude))
			var offset := right*size.x*q.x + up*size.y*q.y + out*size.z*q.z
			data.vertices.append(center + offset*lifted)
			data.normals.append(out)
			data.tangents.append_array(PackedFloat32Array([right.x,right.y,right.z,handedness]))
			data.uvs.append(Vector2(q.x,q.y)*.5+Vector2(.5,.5))
			data.timing.append(timing)
			data.colors.append(attributes)
	for y in ROWS:
		for x in COLUMNS:
			var at := start + y*(COLUMNS+1) + x
			var below := at+COLUMNS+1
			data.indices.append_array(PackedInt32Array([at,below,at+1,at+1,below,below+1]))

