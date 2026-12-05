extends SceneTree

const GameScene := preload("res://reference/main.tscn")
const FountainVisual := preload("res://remaster/visuals/fountain_visual.gd")
const TRIANGLES := [0, 1, 2, 0, 2, 3]
var _failures := PackedStringArray()

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)

func _surface(y: float) -> PackedVector3Array:
	return PackedVector3Array([
		Vector3(-5.8, y, -3.0), Vector3(-5.8, y, -0.2),
		Vector3(0.0, y, -0.2), Vector3(0.0, y, -3.0),
	])

func _run() -> void:
	var game := GameScene.instantiate()
	game.auto_start = false
	game.automatic_simulation = false
	game.native_audio_enabled = false
	root.add_child(game)
	if not game.start_level("AZBOSS01", "RU"):
		push_error(game.last_error)
		quit(1)
		return

	var effect := FountainVisual.new()
	root.add_child(effect)
	effect.configure(game.scene_info)
	effect.present(game.last_frame)
	_check(effect.get_child_count() == 0, "Distant native foyer does not draw water")

	# Exercise the presentation contract with generated rectangles, and leave the native room intact.
	var water := {"texture_anim": 2, "blend": 3, "vertices": _surface(-4.5), "indices": PackedInt32Array(TRIANGLES)}
	var stone := {"texture_anim": 1, "blend": 0, "vertices": _surface(-4.0), "indices": PackedInt32Array(TRIANGLES)}
	var actor := {"source_id": 230, "source_chunk": 136186, "meshes_worldspace": true,
		"visible": true, "meshes": [water, stone]}
	var frame := {"actors": [actor]}
	effect.set_phase(1.75)
	effect.present(frame)
	_check(effect.get_child_count() == 1, "Only the intended additive water batch gets a shader")
	if effect.get_child_count() != 1:
		_finish()
		return
	var instance := effect.get_child(0) as MeshInstance3D
	var first_mesh := instance.mesh
	_check(instance.visible and is_equal_approx(instance.get_aabb().position.y, -4.5), "Tracks lower surface")
	_check(is_equal_approx(instance.material_override.get_shader_parameter("phase_seconds"), 1.75), "Tracks presentation time")
	effect.present(frame)
	_check(instance.mesh == first_mesh, "Stable pose reuses render geometry")
	water.vertices = _surface(-3.6)
	effect.present(frame)
	_check(instance.visible and is_equal_approx(instance.get_aabb().position.y, -3.6), "Tracks higher surface")
	actor.meshes = [stone]
	effect.present(frame)
	_check(not instance.visible, "A native hidden animation part hides the shader")
	actor.meshes = [water]
	actor.source_chunk += 1
	effect.present(frame)
	_check(not instance.visible, "Another entity with the same texture is ignored")
	actor.source_chunk -= 1
	actor.visible = false
	effect.present(frame)
	_check(not instance.visible, "A native culled actor hides the shader")
	actor.visible = true
	effect.present(frame)
	_check(instance.visible, "A returning native batch reuses its surface")
	effect.configure({"level": "GRANNY"})
	effect.present(frame)
	_check(not instance.visible, "Fountain is scoped to the authored room")
	if "--fountain-render" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
		await _check_render(effect, game.scene_info, frame)
	_finish()

func _check_render(effect: Node3D, scene_info: Dictionary, frame: Dictionary) -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(320, 180)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	effect.reparent(viewport)
	effect.configure(scene_info)
	effect.present(frame)
	var camera := Camera3D.new()
	viewport.add_child(camera)
	camera.position = Vector3(-2.9, -1.4, 1.6)
	camera.look_at(Vector3(-2.9, -3.6, -1.6))
	camera.make_current()
	effect.set_phase(0.0)
	await RenderingServer.frame_post_draw
	var first := viewport.get_texture().get_image()
	effect.set_phase(0.9)
	await RenderingServer.frame_post_draw
	var following := viewport.get_texture().get_image()
	effect.configure({"level": "GRANNY"})
	await RenderingServer.frame_post_draw
	var dry := viewport.get_texture().get_image()
	var lit_pixels := 0
	var moving_pixels := 0
	for y: int in range(first.get_height()):
		for x: int in range(first.get_width()):
			if absf(first.get_pixel(x, y).g - dry.get_pixel(x, y).g) > 0.023:
				lit_pixels += 1
			if absf(first.get_pixel(x, y).g - following.get_pixel(x, y).g) > 0.023:
				moving_pixels += 1
	_check(lit_pixels > 1200 and moving_pixels > 600, "GL rendered visible time-varying ripples")
	print("GL fixture covered %d pixels and changed %d" % [lit_pixels, moving_pixels])

func _finish() -> void:
	for message: String in _failures:
		print("FAIL ", message)
	if _failures.is_empty():
		print("PASS no foyer water, native batch filter, low and high presentation poses, culling and level scope")
	quit(0 if _failures.is_empty() else 1)



