extends SceneTree
## The native 30 Hz camera cuts from the stone room to the outdoor village at tick 1443.
const Game = preload("res://reference/main.tscn")
const Viewer = preload("res://remaster/viewer/location_viewer.tscn")
var out:=OS.get_environment("TB_SURFACE_OUT")
var draw:=DisplayServer.get_name()!="headless"
var checks:={}
var errors:Array[String]=[]

func _initialize()->void:run.call_deferred()

func expect(value:bool,label:String)->void:
	if not value:errors.append(label)

func shot(label:String)->void:
	if not draw:return
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(out.path_join(label+".jpg"),.95)

func inspect(g, expected:int)->Dictionary:
	var stage=g.cinematic_sets
	var counts:=[0,0]
	var shown:=[0,0]
	expect(stage.current==expected,"native stage "+str(expected))
	for record:Dictionary in stage._sections:
		expect(record.set!=stage.BOTH,"shared mesh crosses the gap")
		if record.set not in [0,1]:continue
		counts[record.set]+=1
		if record.mesh.visible:shown[record.set]+=1
	for side in 2:
		expect(counts[side]>0 and shown[side]==(counts[side] if expected in [-1,side] else 0),"wrong meshes "+str(expected))
	var pine=g.remaster_scenery._woodland
	var smoke=g.remaster_atmosphere.get_node_or_null("ChimneySmoke")
	if pine!=null:expect(pine.is_visible_in_tree()==(expected!=stage.ROOM),"pine leaks between shots")
	if smoke!=null:expect(smoke.is_visible_in_tree()==(expected!=stage.ROOM),"smoke leaks between shots")
	var actors:=[]
	for id in g._actor_nodes:
		var node:Node3D=g._actor_nodes[id]
		if node.visible:
			expect(stage.includes_actor(node),"visible actor across gap")
			actors.append(id)
	return {"expected":expected,"source_meshes":counts,"visible_meshes":shown,"actors":actors,"eye":str(g._camera.global_position)}

func run()->void:
	root.size=Vector2i(1920,1080)
	root.content_scale_size=Vector2i.ZERO
	var game=Game.instantiate()
	game.auto_start=false;game.automatic_simulation=false;game.native_audio_enabled=false
	root.add_child(game)
	game.set_host_panel_visible(false)
	game._hud.self_modulate.a=0;game._status.self_modulate.a=0;game._panel_toggle.hide()
	game.remaster_preferences.set_preferences({"remaster_enabled":true,"weather_enabled":true,"lighting_enabled":true})
	if not game.start_level("CCVIIN01","RU"):quit(2);return
	var f:Dictionary=game.last_frame
	for n in 1601:
		if n in [48,86,124,1442,1443,1500,1600]:
			game.last_frame=f;game._present(f)
			var expected:=0 if n<1443 else 1
			checks[str(n)]=inspect(game,expected)
			await shot("tick-"+str(n))
			if n in [124,1443,1600]:
				game.present_cinematic_set(game._camera.global_position,true)
				await shot("tick-"+str(n)+"-with-offstage")
				game._present(f)
				game.remaster_preferences.set_preferences({"remaster_enabled":false})
				game._present(f)
				inspect(game,expected)
				await shot("tick-"+str(n)+"-classic")
				game.remaster_preferences.set_preferences({"remaster_enabled":true})
				game._present(f)
		f=game.bridge.step(0,0)
	if not game.start_level("VICA01","RU"):quit(2);return
	expect(not game.cinematic_sets.enabled and game.remaster_scenery.visible,"mode leaked into next playable level")
	game.free()
	await process_frame
	var viewer=Viewer.instantiate()
	root.add_child(viewer)
	await process_frame
	if not viewer.load_location("CCVIIN01"):quit(2);return
	expect(viewer._all_zones.visible,"missing viewer control")
	checks["viewer-frozen"]=inspect(viewer._game,0)
	viewer._game._camera.global_position=Vector3(15,1,-16)
	viewer._update_camera_view()
	inspect(viewer._game,0)
	viewer._all_zones.button_pressed=true
	viewer._update_world_zones()
	checks["viewer-all"]=inspect(viewer._game,-1)
	viewer._all_zones.button_pressed=false
	viewer._update_world_zones()
	inspect(viewer._game,0)
	viewer.free()
	await process_frame
	var report:=FileAccess.open(out.path_join("cutscene-sets.json"),FileAccess.WRITE)
	report.store_string(JSON.stringify({"checks":checks,"errors":errors},"\t"));report.close()
	print("Viking arrival sets ",errors)
	quit(0 if errors.is_empty() else 1)
