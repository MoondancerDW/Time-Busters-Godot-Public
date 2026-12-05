extends SceneTree
## Isolated presentation fixture using real Moon Valley geometry. No simulation
## step, save or teleport is issued. Place the two camera subjects on opposite
## sides of a disconnected room boundary, then return to one shared territory.
const VIEWER := preload("res://remaster/viewer/location_viewer.tscn")
var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func verify(value: bool, message: String) -> void:
	if not value:
		failures.append(message)
		push_error(message)

func run() -> void:
	var viewer = VIEWER.instantiate()
	root.add_child(viewer)
	if not viewer.load_location("VIQ01"):
		quit(1)
		return
	var game = viewer._game
	var native: Dictionary = game.bridge.get_frame()
	var frame: Dictionary = game.last_frame.duplicate(true)
	var rooms: Array = game.scene_info.room_layout
	frame.bars = 0
	var flags: PackedByteArray = frame.script_state.duplicate()
	flags[9] = 0
	frame.script_state = flags
	frame.actors[0].position = (rooms[0].bounds as AABB).get_center()
	frame.actors[1].position = (rooms[1].bounds as AABB).get_center()
	for mode: String in ["split_side_by_side", "split_stacked", "two_windows"]:
		game.remaster_views.set_mode(mode)
		game._present(frame)
		var viewports: Array = game.remaster_views.viewports()
		verify(viewports.size()==2,mode+" provides two cameras")
		if viewports.size()!=2:
			continue
		var first: Camera3D = viewports[0].get_camera_3d()
		var second: Camera3D = viewports[1].get_camera_3d()
		for zone: int in game._world_zone_meshes:
			for instance: MeshInstance3D in game._world_zone_meshes[zone]:
				verify((instance.visible and bool(first.cull_mask & instance.layers)) == (zone == 1), mode+" primary room "+str(zone))
				verify((instance.visible and bool(second.cull_mask & instance.layers)) == (zone == 2), mode+" secondary room "+str(zone))
		for actor: Dictionary in frame.actors:
			if not actor.visible or actor.meshes.is_empty() or actor.review_zone not in [1,2]:
				continue
			var actor_room: int = game.room_visibility.room_at(actor.position,-1)
			if actor_room not in [1,2]: continue
			var node: Node3D = game._actor_nodes[actor.uid]
			var mesh := node.get_child(0) as MeshInstance3D
			verify(bool(first.cull_mask & mesh.layers)==(actor_room==1),mode+" primary mobile object")
			verify(bool(second.cull_mask & mesh.layers)==(actor_room==2),mode+" secondary mobile object")
	game.remaster_views.set_mode("single")
	game._present(native)
	for instance: MeshInstance3D in game._world_zone_meshes[1]:
		verify(instance.visible and instance.layers==1,"ordinary view restored")
	verify(hash(native)==hash(game.bridge.get_frame()),"presentation must not mutate native gameplay")
	print("Individual camera rooms in horizontal, vertical and dual-window layouts: ",failures)
	viewer.free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
