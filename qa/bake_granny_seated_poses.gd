extends SceneTree
## Build the two chair-space meshes from GRANNY's original Bugs and Taz models.
## Use -- --bake-seated-poses to write the shared resource from the workspace.
const Game := preload("res://reference/main.tscn")
const Library := preload("res://remaster/visuals/bench_pose_library.gd")
const Seating := preload("res://remaster/visuals/granny_garden_seating.gd")
const OUTPUT := "res://remaster/visuals/granny_seated_poses.res"

var basis: Basis
var origin: Vector3
var batches: Array
var placements: Array[Transform3D] = []
var torso := Transform3D.IDENTITY

func _initialize() -> void:
	main.call_deferred()

func joint(parent: int, child: int) -> Vector3:
	# Skin groups on both sides of an authored joint share their boundary vertices.
	var parent_ring := {}
	for point: Vector3 in batches[parent].vertices:
		parent_ring[point] = true
	var ring := {}
	for point: Vector3 in batches[child].vertices:
		if parent_ring.has(point):
			ring[point] = true
	assert(not ring.is_empty(), "No native joint between %d and %d" % [parent,child])
	var sum := Vector3.ZERO
	for point: Vector3 in ring:
		sum += point
	return basis.inverse() * (sum / ring.size() - origin)

func map_limb(start: Vector3, end: Vector3, new_start: Vector3, direction: Vector3) -> Transform3D:
	var rotation := Basis(Quaternion(start.direction_to(end), direction.normalized()))
	return Transform3D(rotation, new_start-rotation*start)

func pose_leg(role: int, hip_part: int, knee_part: int, ankle_part: int, foot_parts: Array, sole_part: int) -> void:
	var hip := joint(0,hip_part)
	var knee := joint(hip_part,knee_part)
	var ankle := joint(knee_part,ankle_part)
	var side := signf(hip.x)
	var upper := map_limb(hip,knee,torso*hip,Vector3(side*.12, .06, 1))
	var lower_direction := Vector3(side*.06,-.95,.31) if role==0 else Vector3(side*.10,-.87,.49)
	var lower := map_limb(knee,ankle,upper*knee,lower_direction)
	placements[hip_part] = upper
	placements[knee_part] = lower
	var toes := Vector3.ZERO
	for point: Vector3 in batches[sole_part].vertices:
		toes += basis.inverse() * (point - origin)
	toes /= batches[sole_part].vertices.size()
	var old_heading := toes - ankle
	old_heading.y = 0
	var outward := Vector3(side*.26, 0, 1).normalized()
	var foot_basis := Basis(Quaternion(old_heading.normalized(),outward))
	var foot := Transform3D(foot_basis,lower*ankle-foot_basis*ankle)
	for index: int in foot_parts:
		placements[index] = foot

func pose_arm(shoulder_part: int, elbow_part: int, wrist_part: int, upper_parts: Array, forearm_parts: Array, hand_parts: Array) -> void:
	var shoulder := joint(1,shoulder_part)
	var elbow := joint(shoulder_part,elbow_part)
	var wrist := joint(elbow_part,wrist_part)
	var side := signf(shoulder.x)
	var upper := map_limb(shoulder,elbow,torso*shoulder,Vector3(side*.10,-.91,.39))
	var forearm := map_limb(elbow,wrist,upper*elbow,Vector3(-side*.28,-.23,.94))
	for i: int in upper_parts:
		placements[i] = upper
	for i: int in forearm_parts:
		placements[i] = forearm
	var hand := forearm
	for i: int in hand_parts:
		placements[i] = hand

func build(actor: Dictionary,role: int) -> Dictionary:
	batches = actor.meshes
	assert(batches.size() == (53 if role==0 else 36), "Unexpected neutral cast")
	origin = actor.position
	basis = Basis.IDENTITY
	var shoulders := [25,32] if role==0 else [13,20]
	var right := joint(1, shoulders[0]) - joint(1, shoulders[1])
	right.y = 0
	right = right.normalized()
	basis = Basis(right, Vector3.UP, right.cross(Vector3.UP))
	var hips := [39,46] if role==0 else [28,32]
	var pelvis := .5*(joint(0,hips[0])+joint(0,hips[1]))
	# The rump's underside touches the seat, the spine leans back a few degrees.
	var recline := Basis(Vector3.RIGHT,deg_to_rad(-6 if role==0 else -15))
	var support := Vector3(0,.022 if role==0 else .030,.047 if role==0 else .113)
	torso = Transform3D(recline,support-recline*pelvis)
	placements.resize(batches.size())
	placements.fill(torso)
	if role==0:
		pose_leg(0,39,40,42,[41,42,43,44,45],44)
		pose_leg(0,46,47,49,[48,49,50,51,52],51)
		pose_arm(25,27,28,[25,26],[27],[28,29,30,31])
		pose_arm(32,34,35,[32,33],[34],[35,36,37,38])
	else:
		pose_leg(1,28,29,30,[30,31],31)
		pose_leg(1,32,33,34,[34,35],35)
		pose_arm(13,14,16,[13],[14],[15,16,17,18,19])
		pose_arm(20,21,22,[20],[21],[22,23,24,25,26])
	# Blend shared joint rings in exactly one position, regardless of UV or
	# material splits on either side. This preserves wrists, knees and ankles.
	var totals := {}
	var counts := {}
	for i in batches.size():
		var unique := {}
		for p: Vector3 in batches[i].vertices:
			if unique.has(p):
				continue
			unique[p] = true
			var posed: Vector3 = placements[i] * (basis.inverse() * (p - origin))
			totals[p] = totals.get(p, Vector3.ZERO) + posed
			counts[p] = counts.get(p,0) + 1
	var surfaces: Array[Dictionary] = []
	for m: Dictionary in batches:
		var surface := m.duplicate()
		var verts := PackedVector3Array()
		for p: Vector3 in m.vertices:
			verts.append(totals[p] / counts[p])
		surface.vertices = verts
		surfaces.append(surface)
	return {"meshes":surfaces}

func main() -> void:
	if not OS.get_cmdline_user_args().has("--bake-seated-poses"):
		quit(2)
		return
	var game = Game.instantiate()
	game.auto_start=false
	game.automatic_simulation=false
	game.native_audio_enabled=false
	root.add_child(game)
	if not game.start_level("GRANNY","RU"):
		quit(2)
		return
	var frame: Dictionary = game.last_frame
	for tick in 390:
		var skip := tick<240 and tick%24==1
		if skip:
			game.request_speech_skip()
		frame=game.bridge.call("step", 64 if skip else 0, 0)
	var art := Library.new()
	for role in 2:
		art.characters.append(build(frame.actors[role],role))
	var result := ResourceSaver.save(art,OUTPUT,ResourceSaver.FLAG_COMPRESS)
	print("Saved seated meshes ",result," with ",art.characters[0].meshes.size()," and ",art.characters[1].meshes.size()," surfaces")
	game.free()
	quit(0 if result==OK else 1)
