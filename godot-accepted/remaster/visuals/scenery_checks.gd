extends SceneTree
## Headless placement audit for the current scenic profiles. This inspects
## real bundled terrain with zero gameplay input.

const Scenery = preload("res://remaster/visuals/scenery.gd")
const Districts = preload("res://remaster/visuals/district_sites.gd")
const Profiles = preload("res://remaster/visuals/scenery_profiles.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game = load("res://reference/main.gd").new()
	game.auto_start = false
	game.automatic_simulation = false
	game.native_audio_enabled = false
	root.add_child(game)
	var ornament := Scenery.new()
	root.add_child(ornament)
	var failures: Array[String] = []
	for scene: String in Profiles.SITES:
		if not game.start_level(scene, "RU"):
			failures.append(scene + " failed to load")
			continue
		ornament.configure(game.scene_info, true)
		var stats := ornament.statistics()
		print("SCENERY ", scene, " ", JSON.stringify(stats))
		var playing_field: bool = Profiles.SITES[scene][0][4] == "sports"
		if Districts.STATIONS.has(scene) and int(stats.get("stations", 0)) < 1:
			failures.append(scene + " has no grounded authored station")
		if not playing_field and int(stats.get("groups", 0)) + int(stats.get("pines", 0)) + int(stats.get("ground_cover", 0)) == 0:
			failures.append(scene + " has no grounded scenery")
		if playing_field and not ornament.breakable_props().is_empty():
			failures.append(scene + " puts a breakable bonus on the active field")
		if Profiles.BACKDROPS.has(scene) and ornament.required_far() <= 0.0:
			failures.append(scene + " skyline unavailable")
		if not ornament.find_children("*", "CollisionObject3D", true, false).is_empty():
			failures.append(scene + " generated scenery collision")
		if ornament.has_node("RegionBackdrop"):
			var safe := float(stats["first_backdrop"]) > float(stats["stock_edge"])
			if not safe:
				failures.append(scene + " skyline intrudes on scene boundary")
		ornament.configure({}, false)
		if ornament.required_far() != 0.0 or ornament.get_child_count() != 0:
			failures.append(scene + " was not cleared")
		await process_frame
	for failure in failures:
		printerr(failure)
	quit(0 if failures.is_empty() else 1)

