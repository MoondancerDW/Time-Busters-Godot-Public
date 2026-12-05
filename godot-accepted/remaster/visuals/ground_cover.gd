extends Node3D
## A bounded grass layer built from surveyed opaque ground textures.
## Keep each batch in its authored zone so portal and free views agree.

const CoverShader = preload("res://remaster/visuals/ground_cover.gdshader")
const CLEARANCE := 0.065
const SAMPLE_CELL := 0.34

var _zone_meshes: Dictionary = {}
var _material: ShaderMaterial

func build(scene: Dictionary, slots: Array, palette: Array, min_y: float, density: float, budget: int) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(scene.get("level"))) ^ 0x89eca
	var candidates := []
	var covered := {}
	for batch: Dictionary in scene.get("static_meshes", []):
		if int(batch.get("blend", -1)) != 0 or not slots.has(int(batch.get("texture", -1))):
			continue
		var vertices: PackedVector3Array = batch.get("vertices", PackedVector3Array())
		var faces: PackedInt32Array = batch.get("indices", PackedInt32Array())
		var zone := int(batch.get("zone", -1))
		for offset in range(0, faces.size() - 2, 3):
			var a := vertices[faces[offset]]
			var b := vertices[faces[offset + 1]]
			var c := vertices[faces[offset + 2]]
			var normal := (b - a).cross(c - a)
			if absf(normal.y) < maxf(0.025, normal.length() * 0.965):
				continue
			var attempts := mini(160, floori(absf(normal.y) * 0.5 * density + rng.randf()))
			for attempt in range(attempts):
				var radial := sqrt(rng.randf())
				var tangent := rng.randf()
				var u := 1.0 - radial
				var v := radial * (1.0 - tangent)
				var w := radial * tangent
				var foot := a * u + b * v + c * w
				if foot.y < min_y or minf(u * normal.length() / b.distance_to(c),
					minf(v * normal.length() / a.distance_to(c), w * normal.length() / a.distance_to(b))) < CLEARANCE:
					continue
				var cell := Vector3i(floori(foot.x / SAMPLE_CELL), floori(foot.y / 0.25), floori(foot.z / SAMPLE_CELL))
				if covered.has(cell):
					continue
				covered[cell] = true
				candidates.append([zone, foot])
	var grouped := {}
	var count := mini(candidates.size(), budget)
	for i in range(count):
		# Choose from all triangles with a deterministic partial shuffle.
		var index := rng.randi_range(i, candidates.size() - 1)
		var candidate: Array = candidates[index]
		candidates[index] = candidates[i]
		var zone: int = candidate[0]
		if not grouped.has(zone):
			grouped[zone] = PackedVector3Array()
		grouped[zone].append(candidate[1])
	if count == 0:
		return 0
	var mesh := _tuft_mesh()
	_material = ShaderMaterial.new()
	_material.shader = CoverShader
	_material.set_shader_parameter("roots", Color(palette[0]))
	_material.set_shader_parameter("leaves", Color(palette[1]))
	for zone: int in grouped:
		_add_zone(zone, grouped[zone], mesh, rng)
	return count

func show_zones(visible_zones: PackedInt32Array, masks: Dictionary = {}) -> void:
	for zone: int in _zone_meshes:
		_zone_meshes[zone].visible = visible_zones.is_empty() or visible_zones.has(zone)
		_zone_meshes[zone].layers = int(masks.get(zone, 1))

func apply_lighting(enabled: bool) -> void:
	if _material != null:
		_material.set_shader_parameter("ambient_floor", 0.14 if enabled else 1.0)

func _add_zone(zone: int, points: PackedVector3Array, mesh: ArrayMesh, rng: RandomNumberGenerator) -> void:
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.use_custom_data = true
	instances.mesh = mesh
	instances.instance_count = points.size()
	for i in range(points.size()):
		var scale := rng.randf_range(0.61, 1.12)
		var rotation := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * scale)
		instances.set_instance_transform(i, Transform3D(rotation, points[i] - Vector3.UP * 0.006))
		instances.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), 0.0, 0.0))
	var node := MultiMeshInstance3D.new()
	node.name = "GroundCoverZone_%d" % zone
	node.multimesh = instances
	node.material_override = _material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	_zone_meshes[zone] = node

func _tuft_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for blade in range(6):
		var angle := blade * TAU / 6.0
		var forward := Vector3(cos(angle), 0.0, sin(angle))
		var side := forward.cross(Vector3.UP)
		var foot := forward * (0.015 + 0.004 * (blade % 3))
		var width := 0.008 + 0.002 * (blade % 3)
		var mid := foot + forward * 0.022 + Vector3.UP * (0.060 + 0.010 * (blade % 3))
		var tip := foot + forward * 0.058 + Vector3.UP * (0.102 + 0.014 * (blade % 3))
		_vertex(surface, foot - side * width, 0.0, 0.0)
		_vertex(surface, foot + side * width, 1.0, 0.0)
		_vertex(surface, mid + side * width * 0.60, 0.95, 0.52)
		_vertex(surface, foot - side * width, 0.0, 0.0)
		_vertex(surface, mid + side * width * 0.60, 0.95, 0.52)
		_vertex(surface, mid - side * width * 0.60, 0.05, 0.52)
		_vertex(surface, mid - side * width * 0.60, 0.05, 0.52)
		_vertex(surface, mid + side * width * 0.60, 0.95, 0.52)
		_vertex(surface, tip, 0.5, 1.0)
	return surface.commit()

func _vertex(surface: SurfaceTool, point: Vector3, width: float, height: float) -> void:
	surface.set_normal(Vector3.UP)
	surface.set_uv(Vector2(width, height))
	surface.add_vertex(point)
