extends RefCounted
## Place authored sitting poses derived from the two native garden character models.
const Seating := preload("res://remaster/visuals/granny_garden_seating.gd")
const Library := preload("res://remaster/visuals/bench_pose_library.gd")
const POSE_PATH := "res://remaster/visuals/granny_seated_poses.res"

static var _library: Library
static var _placed: Dictionary = {}

static func apply(actor: Dictionary, seat_top: Vector3, facing: Vector3, role: int) -> Dictionary:
	if _library == null and ResourceLoader.exists(POSE_PATH):
		_library = load(POSE_PATH) as Library
	if _library == null or role < 0 or role >= _library.characters.size():
		return actor
	var forward := Vector3(facing.x, 0, facing.z).normalized()
	var basis := Basis(Vector3.UP.cross(forward), Vector3.UP, forward)
	var pose := Transform3D(basis, seat_top)
	var cached: Dictionary = _placed.get(role, {})
	if cached.is_empty() or pose != cached.pose:
		var world_parts: Array = []
		for part: Dictionary in _library.characters[role].meshes:
			var placed := part.duplicate()
			placed.vertices = pose * (part.vertices as PackedVector3Array)
			world_parts.append(placed)
		cached = {"pose":pose, "meshes":world_parts}
		_placed[role] = cached
	var result := actor.duplicate()
	result.position = seat_top - Vector3.UP * Seating.SEAT_HEIGHT
	result.meshes = cached.meshes if actor.get("visible", true) else []
	result["actor_mod_variant"] = "seated"
	result["actor_model_pose"] = {"root":pose, "parts":[], "model_asset":-1, "skeleton_asset":-1}
	return result
