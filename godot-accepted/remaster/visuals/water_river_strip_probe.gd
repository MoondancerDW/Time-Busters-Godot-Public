extends SceneTree
## Verifies the complete active river and the optional strip authoring contract.
const GameScene := preload("res://reference/main.tscn")
const Coverage := preload("res://remaster/visuals/water_river_coverage.gd")
const Water := preload("res://remaster/visuals/water_system.gd")
const WET_POINTS := [
	Vector2(12.2, -26.0), Vector2(22.977, -8.371), Vector2(24.3, 15.0),
	Vector2(-2.0, 26.5), Vector2(-23.5, 17.5), Vector2(-13.8, -8.5),
	Vector2(-6.5, -26.0), Vector2(-12.9, 16.0),
]
const DRY_POINTS := [Vector2(19.3, 20.3), Vector2(0.0, -10.0), Vector2(-26.5, 20.0)]

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	if not validate_authoring():
		push_error("Water profiles accepted malformed or folded bank rows")
		quit(1)
		return
	var game := GameScene.instantiate()
	game.auto_start = false
	game.automatic_simulation = false
	game.native_audio_enabled = false
	root.add_child(game)
	for language: String in ["RU", "EN"]:
		if not game.start_level("TRR01", language):
			push_error(game.last_error)
			quit(1)
			return
		var river: Node3D = game.find_child("RegionalRipples", true, false)
		if not _verify_surface(river, language):
			quit(1)
			return
	quit()

func _verify_surface(river: Node3D, language: String) -> bool:
	if river == null:
		return false
	var surface: MeshInstance3D = river.call("surface_mesh", 0)
	if surface == null or river.call("surface_mesh", 1) != null:
		push_error("Expected one continuous mesh for the river")
		return false
	var material := surface.material_override as ShaderMaterial
	if material == null or material.shader.resource_path != "res://remaster/visuals/water_shader.gdshader":
		return false
	var mask := material.get_shader_parameter("shoreline_mask") as Texture2D
	if mask == null or material.get_shader_parameter("uses_shoreline_mask") != true:
		push_error("TRR01 did not load its complete shoreline coverage")
		return false
	var image := mask.get_image()
	var box := surface.get_aabb()
	var bounds: Rect2 = Coverage.BOUNDS
	var valid := Vector2(box.position.x, box.position.z).is_equal_approx(bounds.position)
	valid = valid and Vector2(box.size.x, box.size.z).is_equal_approx(bounds.size)
	valid = valid and is_equal_approx(box.position.y, 5.018)
	var samples := {}
	for point: Vector2 in WET_POINTS + DRY_POINTS:
		var uv: Vector2 = (point - bounds.position) / bounds.size
		var cell := Vector2i(uv * Vector2(image.get_size()))
		var alpha := image.get_pixelv(cell).r
		valid = valid and (alpha > 0.78 if WET_POINTS.has(point) else is_zero_approx(alpha))
		samples[str(point)] = alpha
	river.call("set_phase", 1.25)
	valid = valid and is_equal_approx(float(material.get_shader_parameter("phase_seconds")), 1.25)
	print("TRR01_COVERAGE ", JSON.stringify({
		"language": language, "bounds": str(box), "texture": str(mask.get_size()), "samples": samples, "valid": valid,
	}))
	return valid

func validate_authoring() -> bool:
	var water := Water.new()
	root.add_child(water)
	var head := [Vector3.ZERO, Vector3(2.0, 0.0, 0.0)]
	var tail := [Vector3(1.0, 0.0, 2.0), Vector3(3.0, 0.0, 2.0)]
	var reversed := [tail[1], tail[0]]
	var concave := [Vector3(1.0, 0.0, 2.0), Vector3(2.2, 0.0, -1.0)]
	var high := [Vector3(0.0, 0.1, 1.0), Vector3(2.0, 0.1, 1.0)]
	water.configure("FIXTURE", {"bank_strips": 42})
	var valid := water.surface_mesh(0) == null
	water.configure("FIXTURE", {"bank_strips": [[head, reversed], [head, concave], [head, high], [head, tail]]})
	valid = valid and water.surface_mesh(0) != null and water.surface_mesh(1) == null
	water.queue_free()
	return valid
