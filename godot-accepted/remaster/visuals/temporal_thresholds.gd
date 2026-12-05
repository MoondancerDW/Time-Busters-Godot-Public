extends Node3D
## The four era crossings in Granwich. The Viking ripple lies at the carved gate,
## the other three at the approach to each biome. Distances are in scene metres.
const Ripple := preload("res://remaster/visuals/temporal_threshold.gdshader")
const SEAMS := [
	{"era":"AZ", "foot":Vector3(24.78,1.40,-8.99), "inward":Vector2(1.0,0.0),
	 "size":Vector2(2.65,2.12), "rim":Color("#edc77d"), "phase":0.3},
	# The front timber arch is at Z 4.39, with a level sill at Y 2.72.
	{"era":"VI", "foot":Vector3(21.45,2.72,4.30), "inward":Vector2(0.0,1.0),
	 "size":Vector2(1.18,.98), "rim":Color("#a9dddf"), "phase":1.8},
	{"era":"AR", "foot":Vector3(8.10,1.64,-13.03), "inward":Vector2(-.94,-.35),
	 "size":Vector2(2.14,1.89), "rim":Color("#edc0a5"), "phase":3.7},
	{"era":"TR", "foot":Vector3(8.32,2.08,-3.55), "inward":Vector2(-.57,-.82),
	 "size":Vector2(1.61,1.72), "rim":Color("#bdb1df"), "phase":5.3},
]

var _phases: Array[ShaderMaterial] = []

static func crowds_crossing(tree_foot: Vector3, tree_height: float) -> bool:
	# Keep the fork and the first steps beyond it visible from either side.
	# Extend the path radius by each tree's actual crown, like the intro camera.
	var point := Vector2(tree_foot.x, tree_foot.z)
	var clearance := .45 + .31 * tree_height
	for seam: Dictionary in SEAMS:
		var axis: Vector2 = seam.inward.normalized()
		var foot := Vector2(seam.foot.x, seam.foot.z)
		var closest := Geometry2D.get_closest_point_to_segment(point, foot-axis*3.4, foot+axis*1.55)
		if point.distance_squared_to(closest) < clearance*clearance:
			return true
	return false

func build() -> void:
	for seam: Dictionary in SEAMS:
		var quad := QuadMesh.new()
		quad.size = seam.size
		var skin := ShaderMaterial.new()
		skin.shader = Ripple
		skin.set_shader_parameter("edge_color",seam.rim)
		skin.set_shader_parameter("local_phase",seam.phase)
		# Refraction runs before other transparent geometry. In the garden,
		# the water and its highlights can then blend over the lower edge.
		skin.render_priority = -5
		var mesh := MeshInstance3D.new()
		mesh.name = "Threshold_" + String(seam.era)
		mesh.mesh = quad
		mesh.material_override = skin
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		var heading: Vector2 = seam.inward.normalized()
		mesh.rotation.y = atan2(heading.x, heading.y)
		mesh.position = (seam.foot as Vector3) + Vector3.UP*(quad.size.y*.48)
		add_child(mesh)
		_phases.append(skin)

func set_phase(seconds: float) -> void:
	for skin: ShaderMaterial in _phases:
		skin.set_shader_parameter("phase_seconds", seconds)