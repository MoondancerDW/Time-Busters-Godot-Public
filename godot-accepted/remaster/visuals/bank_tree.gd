extends Node3D
## New decoration. Original entity and collision state remain in the host world.

const Finish = preload("res://remaster/visuals/prop_finish.gd")
const LeafShader = preload("res://remaster/visuals/bank_leaf.gdshader")
const LOCAL_LIGHT_MASK := 1 << 11
const BARK := Color("#6c5740")
var _leaf_material: ShaderMaterial
var _rng := RandomNumberGenerator.new()


func build(lighting_enabled: bool) -> void:
	_rng.seed = 61
	var bark := Finish.bark(BARK, 0.47 if lighting_enabled else 0.75)
	_branch(Vector3.ZERO, Vector3(0.09, 0.81, -0.04), 0.073, 0.046, bark)
	var cards: Array[Transform3D] = []
	for branch_index: int in range(9):
		var turn := TAU * branch_index / 9.0 + _rng.randf_range(-0.23, 0.23)
		var outward := Vector3(cos(turn), 0.0, sin(turn))
		var fork := Vector3(0.09, _rng.randf_range(0.7, 0.83), -0.04)
		var elbow := fork + outward * 0.23 + Vector3.UP * 0.21
		var end := fork + outward * _rng.randf_range(0.38, 0.53) + Vector3.UP * _rng.randf_range(0.22, 0.45)
		_branch(fork, elbow, 0.032, 0.021, bark)
		_branch(elbow, end, 0.023, 0.009, bark)
		for i: int in range(10):
			var at := elbow.lerp(end, _rng.randf_range(0.25, 1.20)) + Vector3(
				_rng.randf_range(-0.12, 0.12), _rng.randf_range(-0.06, 0.16), _rng.randf_range(-0.12, 0.12))
			var rotation_basis := Basis(Vector3.UP, turn + TAU * i / 10.0) * Basis(Vector3.BACK, _rng.randf_range(-0.4, 0.4))
			var scale_basis := Vector3(_rng.randf_range(0.125, 0.23), _rng.randf_range(0.24, 0.40), 1.0)
			cards.append(Transform3D(rotation_basis.scaled_local(scale_basis), at))
	_build_leaves(cards)
	if lighting_enabled:
		var key := DirectionalLight3D.new()
		key.name = "CanopyLight"
		key.light_cull_mask = LOCAL_LIGHT_MASK
		key.light_color = Color("#f0dfaa")
		key.light_energy = 0.65
		key.shadow_enabled = true
		key.directional_shadow_max_distance = 10.0
		key.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		key.rotation_degrees = Vector3(-53, -24, 0)
		add_child(key)


func set_phase(time: float) -> void:
	_leaf_material.set_shader_parameter("phase_seconds", time)


func _branch(start: Vector3, end: Vector3, radius: float, end_radius: float, material: Material) -> void:
	var shape := CylinderMesh.new()
	shape.bottom_radius = radius
	shape.top_radius = end_radius
	shape.height = start.distance_to(end)
	shape.radial_segments = 8
	shape.rings = 1
	var piece := MeshInstance3D.new()
	piece.mesh = shape
	piece.layers = LOCAL_LIGHT_MASK
	piece.material_override = material
	piece.position = (start + end) / 2.0
	piece.quaternion = Quaternion(Vector3.UP, (end - start).normalized())
	add_child(piece)


func _build_leaves(cards: Array[Transform3D]) -> void:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for uv: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.ZERO, Vector2.ONE, Vector2.DOWN]:
		mesh.set_uv(uv)
		mesh.set_normal(Vector3.BACK)
		mesh.add_vertex(Vector3(uv.x - 0.5, -uv.y, 0.0))
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = true
	batch.mesh = mesh.commit()
	batch.instance_count = cards.size()
	batch.custom_aabb = AABB(Vector3(-1, 0.25, -1), Vector3(2, 1.40, 2))
	for i: int in range(cards.size()):
		batch.set_instance_transform(i, cards[i])
		batch.set_instance_custom_data(i, Color(_rng.randf(), 0.0, 0.0))
	var foliage := MultiMeshInstance3D.new()
	foliage.name = "CutoutCanopy"
	foliage.layers = LOCAL_LIGHT_MASK
	foliage.multimesh = batch
	_leaf_material = ShaderMaterial.new()
	_leaf_material.shader = LeafShader
	foliage.material_override = _leaf_material
	add_child(foliage)

