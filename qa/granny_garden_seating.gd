extends SceneTree
## Exercise the shared native exterior and walk around the seating using controller input.
const Game := preload("res://reference/main.tscn")
const Viewer := preload("res://remaster/viewer/location_viewer.tscn")
const Set := preload("res://remaster/visuals/granny_garden_seating.gd")
const Levels := ["GRANNY","CCINTRO","CCERACUT","CCEND"]
const Look := Vector3(19.11,2.41,-8.44)
const Eye := Vector3(16.93,3.16,-10.64)
const Route := [Vector2(16.00,-7.93),Vector2(16.32,-8.57),Vector2(16.98,-9.07),
	Vector2(17.40,-9.78),Vector2(18.03,-9.84),Vector2(18.98,-9.02),
	Vector2(19.65,-8.97),Vector2(20.08,-9.00),
	Vector2(19.05,-9.13),Vector2(17.08,-9.12),Vector2(16.28,-8.47),Vector2(16.13,-7.10)]
var errors: Array[String] = []
var out := OS.get_environment("TB_SURFACE_OUT")
var display := DisplayServer.get_name()!="headless"
var report := {"exteriors":{},"arrivals":[]}

func _initialize() -> void:
	run.call_deferred()

func matching(game) -> Array[MeshInstance3D]:
	var candidates: Array[MeshInstance3D] = []
	for mesh: MeshInstance3D in game.remaster_scenery._stations:
		if mesh.get_meta("trade","")=="cottage_seating":
			candidates.append(mesh)
	return candidates

func pad_for(frame: Dictionary, goal: Vector2) -> int:
	var pos: Vector3 = frame.actors[frame.focus].position
	var delta := goal-Vector2(pos.x,pos.z)
	var heading: Vector3 = frame.camera.look - frame.camera.eye
	var forward := Vector2(heading.x,heading.z)
	var along := delta.dot(forward)
	var side := -delta.cross(forward)
	var pad := 0
	if absf(along)>.414*absf(side): pad |= 0x1000 if along>0 else 0x4000
	if absf(side)>.414*absf(along): pad |= 0x2000 if side>0 else 0x8000
	return pad

func capture(label: String) -> void:
	if not display: return
	await process_frame
	await RenderingServer.frame_post_draw
	if root.get_texture().get_image().save_jpg(out.path_join(label+".jpg"),.94)!=OK:
		errors.append("Failed to save "+label)

func scan(game, level: String) -> void:
	var instances := matching(game)
	if instances.size()!=1:
		errors.append("%s contains %s cottage seating groups" % [level,instances.size()])
		return
	var group := instances[0]
	var route := preload("res://remaster/visuals/route_dressing.gd").new()
	# Use the original floor triangles to independently measure all seven feet.
	for batch: Dictionary in game.scene_info.static_meshes:
		if int(batch.get("blend",0))!=0: continue
		var vertices: PackedVector3Array=batch.vertices
		var ids: PackedInt32Array=batch.indices
		for i in range(0,ids.size()-2,3):
			route._collect_triangle(vertices[ids[i]],vertices[ids[i+1]],vertices[ids[i+2]],1.44,int(batch.zone))
	var feet: Array[Vector3] = []
	for x: float in [-Set.LEG_X,Set.LEG_X]:
		for z: float in [Set.BACK_FOOT,Set.FRONT_FOOT]: feet.append(Set.BENCH+Vector3(x,Set.FOOT_Y,z))
	for leg in 3:
		var theta:=TAU*leg/3.0+PI*.5
		feet.append(Set.TABLE+Vector3(cos(theta)*.092,Set.FOOT_Y,sin(theta)*.092))
	var depths := []
	for foot in feet:
		var actual:=group.to_global(foot)
		var h:float=route._height_near(actual)
		var depth:= h-actual.y
		if not is_finite(depth) or depth<-.001 or depth>.079:
			errors.append("%s unsupported foot %s" % [level,depth])
		depths.append(depth)
	report["exteriors"][level]={"origin":str(group.position),"room":group.get_meta("dressing_zone"),
		"native_floor_depth_m": depths,"faces":group.mesh.get_faces().size()/3,"triangles_visible_at_entry":group.visible}

func walk(game) -> void:
	var f:Dictionary=game.last_frame
	var target:=0
	for i in 1260:
		var pad:=0
		if i >= 145:
			pad=pad_for(f, Route[target])
		if i < 253 and i%24==1:
			game.request_speech_skip()
			pad |= 0x40
		f=game.bridge.call("step",pad,0)
		if not f.get("ok") or f.level!="GRANNY":
			errors.append("Unexpected exit at tick "+str(i)); break
		if i<145: continue
		var player:Vector3=f.actors[f.focus].position
		if Vector2(player.x,player.z).distance_to(Route[target])<.17:
			report.arrivals.append({"waypoint":target,"tick":f.tick,"position":str(player),"camera":str(f.camera.eye)})
			if target in [4,5,6,7,8,10]:
				game.last_frame=f
				game._present(f)
				await capture("game-porch-%d"%target)
			target+=1
			if target==Route.size(): break
	report["route_tick"]=f.tick
	report["route_final"]=str(f.actors[f.focus].position)
	if target!=Route.size(): errors.append("Only %s/%s waypoints reached, last %s" % [target,Route.size(),report.route_final])

func run() -> void:
	root.size=Vector2i(1440,900)
	root.content_scale_size=Vector2i.ZERO
	var game=Game.instantiate()
	game.auto_start=false
	game.automatic_simulation=false
	game.native_audio_enabled=false
	root.add_child(game)
	game.set_host_panel_visible(false)
	game._panel_toggle.hide()
	game.remaster_preferences.set_preferences({"remaster_enabled":true})
	for level: String in Levels:
		if not game.start_level(level,"RU"):
			errors.append("Failed opening "+level); continue
		scan(game,level)
		game.remaster_preferences.set_preferences({"remaster_enabled":false})
		if matching(game).size()!=0: errors.append("Classic left seating visible in "+level)
		game.remaster_preferences.set_preferences({"remaster_enabled":true})
		if matching(game).size()!=1: errors.append("Duplicate or missing set on theme toggle in "+level)
	if game.start_level("GRANNY","RU"): await walk(game)
	game.free()
	await process_frame
	var viewer=Viewer.instantiate()
	root.add_child(viewer)
	viewer._interface.hide()
	viewer.set_process(false)
	if not viewer.load_location("GRANNY"): errors.append("Viewer could not open garden")
	var g=viewer._game
	var groups:=matching(g)
	if groups.size()!=1 or not groups[0].is_visible_in_tree(): errors.append("Viewer missing seating group")
	for shot in ["context","close"]:
		var cam:Camera3D=g._camera
		cam.position=Eye if shot=="context" else Vector3(19.82,2.91,-10.24)
		cam.look_at(Look)
		viewer._update_camera_view()
		g._panel_toggle.hide(); g._hud.hide(); g._status.hide()
		await capture("viewer-"+shot)
	viewer.free()
	report["errors"]=errors
	var file:=FileAccess.open(out.path_join("seating.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"  "))
	file.close()
	print("Granny seating ",JSON.stringify(report))
	await process_frame
	quit(0 if errors.is_empty() else 1)

