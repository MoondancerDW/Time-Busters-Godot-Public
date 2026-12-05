extends RefCounted
## The Viking arrival places two successive sets inside one native draw zone.
## No native mesh crosses the gap between them. The camera cuts across it.

const LEVEL := "CCVIIN01"
const DIVIDE_X := 7.0
const BOTH := -1
const ROOM := 0
const VILLAGE := 1
var enabled := false
var current := BOTH
var _sections: Array[Dictionary] = []

func clear(scenery: Node3D) -> void:
	_sections.clear()
	enabled = false
	current = BOTH
	scenery.show()

func configure(level: String, world: Node3D) -> void:
	enabled = level == LEVEL
	if not enabled:
		return
	for child: Node in world.get_children():
		var mesh := child as MeshInstance3D
		if mesh == null or mesh.mesh == null:
			continue
		var bounds := mesh.get_aabb()
		var section := BOTH
		if bounds.end.x < DIVIDE_X:
			section = ROOM
		elif bounds.position.x > DIVIDE_X:
			section = VILLAGE
		_sections.append({"mesh":mesh, "set":section, "native_visible":mesh.visible})

func present(eye: Vector3, all: bool, scenery: Node3D, smoke: Node3D) -> void:
	if not enabled:
		return
	var next := BOTH if all else (ROOM if eye.x < DIVIDE_X else VILLAGE)
	if current != next:
		for row: Dictionary in _sections:
			row.mesh.visible = row.native_visible and (next == BOTH or row.set == BOTH or row.set == next)
		current = next
	# These are all exterior additions in CCVIIN01. The graphics preset can
	# recreate smoke without advancing the native camera, so reapply each time.
	scenery.visible = current != ROOM
	if smoke != null:
		smoke.visible = current != ROOM

func includes_actor(stock: Node3D) -> bool:
	if not enabled or current == BOTH:
		return true
	# Animated native parts already use world-space vertices. Their authoring
	# origin can stay at (0, 0, 0) even while they play across the village set.
	for part: Node in stock.get_children():
		var mesh := part as MeshInstance3D
		if mesh == null or mesh.mesh == null:
			continue
		var bounds := mesh.get_aabb()
		if (current == ROOM and bounds.position.x < DIVIDE_X) or (current == VILLAGE and bounds.end.x > DIVIDE_X):
			return true
	return false
