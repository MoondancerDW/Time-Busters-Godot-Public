extends MeshInstance3D
## A flowing sheet tracking surveyed bank pairs along a shallow stream bed.

const FlowShader := preload("res://remaster/visuals/water_run.gdshader")


func configure(rows: Array, style: Dictionary, profile: Dictionary) -> bool:
	if rows.size() < 2:
		return false
	var distance := PackedFloat32Array([0.0])
	for index in range(rows.size()):
		var row: Array = rows[index]
		if row.size() != 2 or not row[0] is Vector3 or not row[1] is Vector3:
			return false
		if row[0].distance_squared_to(row[1]) < 0.005:
			return false
		if index > 0:
			var previous: Array = rows[index - 1]
			var run: float = (row[0] + row[1]).distance_to(previous[0] + previous[1]) * 0.5
			if run < 0.015:
				return false
			distance.append(distance[-1] + run)
	var points := PackedVector3Array()
	var coordinates := PackedVector2Array()
	var indices := PackedInt32Array()
	for index in range(rows.size()):
		var row: Array = rows[index]
		var along := distance[index] / distance[-1]
		points.append(row[0])
		points.append(row[1])
		coordinates.append(Vector2(0.0, along))
		coordinates.append(Vector2(1.0, along))
		if index > 0:
			var left := (index - 1) * 2
			indices.append_array([left, left + 1, left + 3, left, left + 3, left + 2])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = coordinates
	arrays[Mesh.ARRAY_INDEX] = indices
	var sheet := ArrayMesh.new()
	sheet.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh = sheet
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := ShaderMaterial.new()
	material.shader = FlowShader
	material.render_priority = 9
	material.set_shader_parameter("run_length", distance[-1])
	material.set_shader_parameter("base_color", profile.get("tone", Color("#2d7562")))
	material.set_shader_parameter("foam_color", style.get("light_color", Color("#beded2")))
	material.set_shader_parameter("flow_speed", clampf(float(profile.get("speed", 1.0)), 0.4, 3.0))
	material_override = material
	return true


func set_phase(seconds: float) -> void:
	var material := material_override as ShaderMaterial
	material.set_shader_parameter("phase_seconds", seconds)
