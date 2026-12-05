extends SceneTree

const Atmosphere = preload("res://remaster/atmosphere.gd")
var failures := PackedStringArray()


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, description: String) -> void:
	if not condition:
		failures.append(description)


func _run() -> void:
	var layer := Atmosphere.new()
	root.add_child(layer)
	layer.set_level("VICA01")
	_check(layer.get_child_count() == 0, "Default is disabled")
	layer.configure(true, true, true)
	_check(layer.get_child_count() == 3 and layer.required_far() == 235.0, "Viking harbour has water, snow and the fjord")
	var surface: Node = layer.get_node_or_null("RegionalRipples")
	var water: MeshInstance3D = surface.surface_mesh(0) if surface != null else null
	var snow := layer.get_node_or_null("LocalWeather") as MultiMeshInstance3D
	_check(water != null and water.mesh.get_faces().size() >= 96, "Water surface is subdivided for displacement")
	_check(snow != null and snow.multimesh.instance_count == 146, "Snow uses the expected shared particle pool")
	layer.present({"tick": 75})
	if water != null:
		var material := water.material_override as ShaderMaterial
		_check(is_equal_approx(material.get_shader_parameter("phase_seconds"), 2.5), "Shader follows simulation time")
	layer.configure(true, false, true)
	_check(layer.get_child_count() == 2 and layer.has_node("RegionalRipples") and layer.has_node("DaylightFjord"), "Weather switch is isolated")
	layer.configure(true, true, true, false)
	_check(layer.get_child_count() == 2 and layer.has_node("LocalWeather") and not layer.has_node("RegionalRipples"), "Water switch is isolated")
	layer.configure(true, true, true)
	var cover_fixture := { "static_meshes": [{
		"vertices": PackedVector3Array([
			Vector3(-2, 0, -2), Vector3(2, 0, -2), Vector3(2, 0, 2), Vector3(-2, 0, 2),
			Vector3(-1, 1.7, -1), Vector3(1, 1.7, -1), Vector3(1, 1.7, 1), Vector3(-1, 1.7, 1),
		]),
		"indices": PackedInt32Array([0, 1, 2, 0, 2, 3, 4, 5, 6, 4, 6, 7]),
	}] }
	layer.set_level("TRCA01", cover_fixture)
	_check(layer.get_child_count() == 4 and layer.has_node("LanternLight") and layer.has_node("RegionalRipples"), "Night street has rain, two lamp highlights and puddles")
	var exposed := 0
	var covered := 0
	for point: Vector3 in layer._rain_origins:
		if absf(point.x) < 1.0 and absf(point.z) < 1.0 and point.y > 1.7:
			covered += 1
		if (absf(point.x) > 1.0 or absf(point.z) > 1.0) and is_equal_approx(point.y, 0.05):
			exposed += 1
	_check(exposed > 20 and covered > 6 and exposed + covered == layer._rain_origins.size(), "Rain reaches open ground and stops above the roof")
	var puddle: MeshInstance3D = layer.get_node("RegionalRipples").surface_mesh(0)
	_check(is_equal_approx(puddle.material_override.get_shader_parameter("rain_amount"), 1.0), "Rain enables animated rings on the street puddle")
	layer.configure(true, false, true)
	puddle = layer.get_node("RegionalRipples").surface_mesh(0)
	var rain: Variant = puddle.material_override.get_shader_parameter("rain_amount")
	_check(rain == null or is_zero_approx(rain), "Weather toggle also removes rain rings")
	layer.configure(true, true, false)
	_check(layer.get_child_count() == 2 and layer.has_node("LocalWeather") and layer.has_node("RegionalRipples"), "Lighting switch is isolated")
	layer.set_level("GRANNY")
	_check(layer.get_child_count() == 4 and layer.has_node("WindblownReeds"), "Garden has a pond, willow and two flora patches")
	var leaves := layer.get_node_or_null("PondWillow/CutoutCanopy") as MultiMeshInstance3D
	_check(leaves != null and leaves.multimesh.instance_count == 90, "Willow uses 90 cutout sprays")
	layer.configure(true, true, true)
	_check(layer.has_node("PondWillow/CanopyLight"), "Willow uses a shadow light scoped to the new decoration")
	layer.set_level("CCINTRO")
	_check(layer.get_child_count() == 0, "Story transition clears the previous layers")
	layer.set_level("TRQ02")
	_check(layer.get_child_count() == 1, "Night pond has its own water profile")
	layer.configure(false, false, false, false)
	_check(layer.get_child_count() == 0, "Classic setting clears all effects")
	for description: String in failures:
		print("FAIL ", description)
	if failures.is_empty():
		print("PASS atmosphere layer lifecycle, profile counts, bounds, switches and frame phase")
	layer.queue_free()
	quit(0 if failures.is_empty() else 1)

