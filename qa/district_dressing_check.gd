extends SceneTree

const Game = preload("res://reference/main.tscn")
const Sites = preload("res://remaster/visuals/district_sites.gd")
const ModelCheck = preload("res://remaster/checks/mod_assets.gd")
const Finish = preload("res://remaster/visuals/prop_finish.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var game = Game.instantiate()
	game.auto_start = false
	game.automatic_simulation = false
	game.native_audio_enabled = false
	root.add_child(game)
	game.remaster_preferences.set_preferences({"remaster_enabled":true})
	var errors: Array[String] = []
	var rows := {}
	var levels := Sites.STATIONS.keys()
	for level: String in Sites.NORTH_GROVES:
		if not level in levels:
			levels.append(level)
	for level: String in levels:
		if not game.start_level(level,"RU"):
			errors.append(level+" could not load")
			continue
		var scenery = game.remaster_scenery
		# Architectural inserts share room culling with furniture. Only the
		# authored district stations carry trade metadata and painted props.
		var stations: Array = scenery._stations.filter(
			func(item: MeshInstance3D) -> bool: return str(item.name).begins_with("Station_"))
		var trades := {}
		var aabb: AABB
		var zone_ids := {}
		for i in range(stations.size()):
			var station = stations[i]
			var trade: String = station.get_meta("trade")
			var zone: int = station.get_meta("dressing_zone")
			zone_ids[zone] = true
			trades[trade] = int(trades.get(trade,0))+1
			var origin: Vector3 = station.position
			aabb = AABB(origin,Vector3.ZERO) if i==0 else aabb.expand(origin)
			for guard: Vector3 in game._scenery_guards:
				if origin.distance_to(guard) < .87:
					errors.append(level+" station obstructs original actor")
			if station.mesh.get_surface_count()==0 or station.material_override.albedo_texture==null:
				errors.append(level+" lacks its painted material")
			var faces: PackedVector3Array = station.mesh.get_faces()
			if faces.size()<60:
				errors.append(level+" incomplete "+trade)
		if level in ["ARCA01","TRCA01"] and (stations.size()<9 or aabb.size.x<21.0 or aabb.size.z<9.0):
			errors.append(level+" does not span the districts")
		var woodland = scenery._woodland
		var pines: int = scenery.statistics().get("pines",0)
		if level in Sites.NORTH_GROVES:
			if pines<3:
				errors.append(level+" is missing a grounded grove")
			elif woodland:
				for zone: int in woodland._zones:
					var section=woodland._zones[zone]
					var trunks: MultiMesh = section.get_node("Trunks").multimesh
					var crowns: MultiMesh = section.get_node("NeedleCards").multimesh
					if crowns.instance_count!=trunks.instance_count*3:
						errors.append(level+" has uncovered trunks")
		var parts: Array = scenery.breakable_props()
		for p: Dictionary in parts:
			if p.node.material_override.albedo_texture==null:
				errors.append(level+" missing prop surface")
		if scenery.find_children("*","CollisionObject3D",true,false).size() != 0:
			errors.append(level+" scenery obstructs native collision")
		for i in range(45):
			game.advance_frame(0x1000 if i<26 else 0x2000,0)
		var before = scenery.statistics()
		game.remaster_preferences.set_preferences({"remaster_enabled":false})
		game.remaster_preferences.set_preferences({"remaster_enabled":true})
		if before!=scenery.statistics():
			errors.append(level+" differs on graphics toggle")
		rows[level]={"stations":stations.size(),"trades":trades,"trees":pines,"breakables":parts.size(),
			"extent":str(aabb.size),"zones":zone_ids.keys()}
		await process_frame
	var test = ModelCheck.new()
	test._check_models()
	errors.append_array(test.failures)
	test.free()
	print(JSON.stringify({"districts":rows,"errors":errors}))
	game.free()
	await process_frame
	quit(0 if errors.is_empty() else 1)

