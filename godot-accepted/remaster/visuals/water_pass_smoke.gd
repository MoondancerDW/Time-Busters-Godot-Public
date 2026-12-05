extends SceneTree

const Water := preload("res://remaster/visuals/water_system.gd")
const Profiles := preload("res://remaster/visuals/water_profiles.gd")
var failures: PackedStringArray = []

func _initialize() -> void:
	call_deferred("_run")

func _assert(test: bool, label: String) -> void:
	if not test:
		failures.append(label)

func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var water := Water.new()
	world.add_child(water)
	water.configure("VICA01", {
		"tone": Color("#237087"), "sky": Color("#a8c0d0"), "direction": Vector2(0.53, 0.84),
		"patches": [[Vector3(-2.0, 0.0, 0.0), Vector3(2.0, 0.0, 0.0), Vector3(-4.0, 0.0, -8.0), Vector3(4.0, 0.0, -8.0)]],
	})
	var mesh := water.surface_mesh(0)
	_assert(mesh != null and water.surface_mesh(1) == null, "one authored patch")
	if mesh != null:
		var bounds: AABB = mesh.get_aabb()
		_assert(is_equal_approx(bounds.size.x, 8.0) and is_equal_approx(bounds.size.z, 8.0), "tapered patch bounds")
		var arrays := mesh.mesh.surface_get_arrays(0)
		_assert(arrays[Mesh.ARRAY_VERTEX].size() > 100 and arrays[Mesh.ARRAY_INDEX].size() > 500, "vertex wave grid")
		water.set_phase(2.5)
		var material := mesh.material_override as ShaderMaterial
		_assert(material.get_shader_parameter("phase_seconds") == 2.5, "phase responds to presentation time")
		_assert(material.get_shader_parameter("wave_contrast") > 0.5, "coastal swell profile")
	if DisplayServer.get_name() != "headless":
		await _visual_test(world, water)
	water.set_reflection_context(world, [])
	for level: String in ["ARQ02", "ARBOSS01", "VIQ02"]:
		water.configure(level, Profiles.for_level(level, {}))
		var first := water.surface_mesh(0)
		_assert(first != null, level + " supplied profile")
		if level in ["ARBOSS01", "VIQ02"]:
			var second := water.surface_mesh(1)
			_assert(second != null, level + " two surfaces")
			if first != null and second != null:
				_assert(absf(first.get_aabb().position.y - second.get_aabb().position.y) > 0.012, level + " independent water heights")
	for error: String in failures:
		print("FAIL ", error)
	if failures.is_empty():
		print("PASS water patch, wave motion, coverage and render stage")
	quit(0 if failures.is_empty() else 1)

func _visual_test(world: Node3D, water: Node3D) -> void:
	root.size = Vector2i(384, 256)
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.position = Vector3(0.35, 1.55, 3.32)
	camera.look_at(Vector3(-0.1, 0.03, -2.6))
	camera.make_current()
	_add_block(world, Vector3(0, -0.28, -3.8), Vector3(10.3, 0.14, 9.7), Color("#355a61"))
	_add_block(world, Vector3(-0.48, 0.65, -3.1), Vector3(0.7, 1.5, 0.8), Color("#db7543"))
	_add_block(world, Vector3(1.3, 0.34, -2.2), Vector3(0.17, 0.8, 0.3), Color("#806301"))
	water.set_reflection_context(world, [camera])
	await create_timer(0.38).timeout
	await RenderingServer.frame_post_draw
	var frame_previous := root.get_texture().get_image()
	water.set_phase(3.8)
	await create_timer(0.20).timeout
	await RenderingServer.frame_post_draw
	var frame_current := root.get_texture().get_image()
	_assert(not frame_previous.is_empty() and not frame_current.is_empty(), "display capture")
	if not frame_previous.is_empty() and not frame_current.is_empty():
		var changed := 0
		for y in range(0, frame_current.get_height(), 4):
			for x in range(0, frame_current.get_width(), 4):
				if absf(frame_current.get_pixel(x, y).b - frame_previous.get_pixel(x, y).b) > 0.025:
					changed += 1
		_assert(changed > 100, "wave phase changes visible pixels")
	var material: ShaderMaterial = water.surface_mesh(0).material_override
	_assert(material.get_shader_parameter("mirror_ready") == true, "single-camera planar reflection source")
	var before_split := frame_current
	water.set_reflection_context(world, [camera, camera])
	_assert(material.get_shader_parameter("mirror_ready") == false, "shared mirror disabled in split view")
	await process_frame
	await RenderingServer.frame_post_draw
	var after_split := root.get_texture().get_image()
	if not before_split.is_empty() and not after_split.is_empty():
		var reflection_difference := 0
		for y in range(0, after_split.get_height(), 4):
			for x in range(0, after_split.get_width(), 4):
				if absf(after_split.get_pixel(x, y).r - before_split.get_pixel(x, y).r) > 0.07:
					reflection_difference += 1
		_assert(reflection_difference > 15, "reflected object changes visible red pixels when disabled")

func _add_block(world: Node3D, where: Vector3, size: Vector3, dye: Color) -> void:
	var body := MeshInstance3D.new()
	var cube := BoxMesh.new()
	cube.size = size
	var pigment := StandardMaterial3D.new()
	pigment.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pigment.albedo_color = dye
	body.mesh = cube
	body.material_override = pigment
	world.add_child(body)
	body.position = where

