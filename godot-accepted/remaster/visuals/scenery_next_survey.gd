extends "res://remaster/visuals/scenery_surplus_survey.gd"
## Survey stock sightlines using native camera frames, with no GPU or save writes.

const CANDIDATES: Array[String] = [
	"AZCASG01", "AZCASG03", "AZCASG04", "AZR01", "AZBOSS02", "VICASG02",
	"VICASG05", "ARBOSS01", "ARCASG02", "ARCASG03", "ARCASG04", "ARQ02",
	"TRBOSS01", "TRBOSS02",
]
const CONFIRM := 0x0040
const FORWARD := 0x1000
const BACK := 0x4000
const NATIVE_ANCHORS := {"AZR01": 45, "VICASG05": 185, "ARR01": 1200}

func _run() -> void:
	var extension: GDExtension = load("res://native/tb_reference.gdextension")
	if extension == null or not extension.is_library_open():
		quit(2)
		return
	var bridge: RefCounted = ClassDB.instantiate("TbReferenceBridge")
	bridge.call("set_audio_output_enabled", false)
	var levels := CANDIDATES.duplicate()
	var arguments := OS.get_cmdline_user_args()
	var chase := "--chase" in arguments
	var verify := "--validate" in arguments
	if verify:
		levels.assign(NATIVE_ANCHORS.keys())
	elif chase:
		levels.assign(["ARR01"])
	var placement := Scenery.new()
	root.add_child(placement)
	var success := true
	for level: String in levels:
		var status: Dictionary = bridge.call("load_level", ProjectSettings.globalize_path("res://bundled/TimeBusters"), level, "RU")
		if not status.get("ok", false):
			printerr(level, " ", status)
			success = false
			continue
		var scene: Dictionary = bridge.call("get_scene")
		if verify:
			success = _verify_next(level, bridge, placement, scene) and success
		elif chase:
			_trace_chase(bridge, scene, placement)
		else:
			for tick in range(111):
				var frame: Dictionary = bridge.call("step", 0, 0)
				if tick in [45, 110]:
					_inspect(level, tick, frame, scene, placement)
		await process_frame
	placement.queue_free()
	quit(0 if success else 1)

func _verify_next(level: String, bridge: RefCounted, placement: Node3D, scene: Dictionary) -> bool:
	placement.configure(scene, true, true)
	var stats: Dictionary = placement.statistics()
	var site: Array = Profiles.SITES[level][0]
	var world: Array = scene.get("static_meshes", [])
	var backdrop: MeshInstance3D = placement.get_node_or_null("RegionBackdrop")
	var frame: Dictionary
	var hidden_entrance := true
	for tick in range(int(NATIVE_ANCHORS[level]) + 1):
		frame = bridge.call("step", _chase_input(tick) if level == "ARR01" else 0, 0)
		if level == "ARR01" and tick in [45, 145, 225]:
			var arrival: Dictionary = frame["camera"]
			hidden_entrance = _sample_visibility(backdrop, world, [arrival.eye, arrival.look]) == 0 and hidden_entrance
	var camera: Dictionary = frame["camera"]
	var eye: Vector3 = camera["eye"]
	var aim: Vector3 = camera["look"]
	var matches_anchor := eye.distance_to(site[0]) < 0.02 and aim.distance_to(site[1]) < 0.02
	stats["visible_samples"] = _sample_visibility(backdrop, world, [eye, aim])
	stats["camera_matches"] = matches_anchor
	stats["entrance_hidden"] = hidden_entrance
	stats["native_zones"] = frame.get("world_draw_zones")
	var no_collision := placement.find_children("*", "CollisionObject3D", true, false).is_empty()
	var behind_scenery := float(stats.get("first_backdrop", 0)) > float(stats.get("stock_edge", 0))
	print("VERIFY ", level, " ", JSON.stringify(stats), " no_collision=", no_collision)
	placement.configure({}, false)
	return no_collision and behind_scenery and matches_anchor and hidden_entrance and int(stats.visible_samples) >= 3 and placement.get_child_count() == 0

func _chase_input(tick: int) -> int:
	if tick <= 250:
		return CONFIRM if tick % 9 == 0 else 0
	if tick < 370:
		return FORWARD
	# The native carpet steers upwards with the Down action.
	return BACK

func _trace_chase(bridge: RefCounted, scene: Dictionary, placement: Node3D) -> void:
	var last_zone := PackedInt32Array()
	var last_clip := -1
	for tick in range(1201):
		var frame: Dictionary = bridge.call("step", _chase_input(tick), 0)
		var zone: PackedInt32Array = frame.get("world_draw_zones", PackedInt32Array())
		var speech: Dictionary = frame.get("speech", {})
		var script: PackedByteArray = frame.get("script_state", PackedByteArray())
		var clip := int(speech.get("clip", -1))
		if zone != last_zone or clip != last_clip or tick in [45, 110, 125, 145, 165, 185, 205, 225, 250, 290, 340, 400, 600, 900, 1200]:
			_inspect("ARR01", tick, frame, scene, placement)
			print("CHASE tick=", tick, " active_speech=", speech.get("playing"), " clip=", clip,
				" S152=", script[152], " S153=", script[153])
			for actor: Dictionary in frame.get("actors", []):
				if (tick <= 1 and int(actor.get("source_id")) >= 322) or bool(actor.get("player")):
					var physics: Dictionary = actor.get("research_debug", {})
					print("ACTOR ", actor.get("source_id"), " ", actor.get("position"), " state=", actor.get("state"),
						" yaw=", physics.get("yaw"), " pitch=", physics.get("pitch"))
			last_zone = zone
			last_clip = clip

func _inspect(level: String, tick: int, frame: Dictionary, scene: Dictionary, placement: Node3D) -> void:
	var camera: Dictionary = frame.get("camera", {})
	var eye: Vector3 = camera.get("eye", Vector3.ZERO)
	var aim: Vector3 = camera.get("look", Vector3.ZERO)
	var delta := aim - eye
	var forward := Vector3(delta.x, 0.0, delta.z).normalized()
	if forward.length_squared() < 0.9:
		return
	var world: Array = scene.get("static_meshes", [])
	var sky := PackedStringArray()
	for yaw: float in [-0.52, -0.26, 0.0, 0.26, 0.52]:
		var heading := forward.rotated(Vector3.UP, yaw)
		var column := ""
		for pitch: float in [-0.12, 0.0, 0.13, 0.25, 0.42]:
			column += "o" if _is_open(world, eye, heading + Vector3.UP * pitch) else "x"
		sky.append(column)
	var path: Dictionary = camera.get("research_paths", {})
	print("VIEW ", level, " tick=", tick, " eye=", eye, " aim=", aim,
		" edge=%.2f" % placement._outer_edge(world, eye, forward), " sky=", " ".join(sky),
		" zones=", frame.get("world_draw_zones"), " path=", path.get("path_id"), "/", path.get("point_index"))
