extends SceneTree
## Trace actual backdrop triangles at player-facing and oblique angles.
const Kit := preload("res://remaster/visuals/scenery_mesh.gd")

func hit_z(vertices: PackedVector3Array, start: Vector3, direction: Vector3) -> float:
	var front := -INF
	for i in range(0, vertices.size(), 3):
		var point: Variant = Geometry3D.ray_intersects_triangle(start, direction, vertices[i], vertices[i + 1], vertices[i + 2])
		if point is Vector3:
			front = maxf(front, point.z)
	return front

func _initialize() -> void:
	var kit := Kit.new()
	kit.begin()
	kit.roof_house(Vector3.ZERO, 2.0, 2.4, 1.9, Color.GRAY, Color.BROWN, Color.GOLD)
	var mesh := kit.finish()
	var vertices: PackedVector3Array = mesh.get_faces()
	var valid := true
	for center: float in [-.46, .46]:
		var face := hit_z(vertices, Vector3(center, 1.12, 3.0), Vector3.FORWARD)
		var jamb := hit_z(vertices, Vector3(center + .27, 1.12, 3.0), Vector3.FORWARD)
		var slope := Vector3(.36,0,-1).normalized()
		var angled := hit_z(vertices, Vector3(center + .19, 1.12, 1.2) - slope, slope)
		valid = valid and absf(face - 1.026) < .001 and absf(jamb - 1.2) < .001 and angled > face and angled < jamb
	print("Both scenic window panes and their oblique reveals: ", valid)
	quit(0 if valid else 1)
