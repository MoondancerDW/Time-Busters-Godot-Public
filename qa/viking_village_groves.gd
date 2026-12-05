extends SceneTree
## Sample three streets on grassy terraces and the native intro camera at the dock.
const Game := preload("res://reference/main.tscn")
const Profiles := preload("res://remaster/visuals/scenery_profiles.gd")
const VIEWS := {
	"quay-rise":[Vector3(5.1,.62,-5.3),Vector3(3.25,.63,-7.15)],
	"western-houses":[Vector3(4.5,1.28,-13.17),Vector3(2.6,1.09,-15.1)],
	"upper-ridge":[Vector3(10.57,1.40,-16.4),Vector3(9.45,1.56,-18.45)],
	"eastern-street":[Vector3(19.68,1.17,-7.15),Vector3(21.84,2.12,-8.83)],
	"woodcutters":[Vector3(16.32,1.20,-12.22),Vector3(17.32,1.34,-15.22)]
}
var output := OS.get_environment("TB_SURFACE_OUT")
var game
var errors: Array[String]=[]
var capture := DisplayServer.get_name()!="headless"

func _initialize() -> void: run.call_deferred()

func screenshot(label:String) -> void:
	game._hud.hide()
	game._status.hide()
	game._fade.hide()
	game._native_overlay.hide()
	game._native_hud_sprites.hide()
	game._top_bar.hide()
	game._bottom_bar.hide()
	await process_frame
	await RenderingServer.frame_post_draw
	if root.get_texture().get_image().save_jpg(output.path_join(label+".jpg"),.93)!=OK:errors.append(label)

func run() -> void:
	root.size=Vector2i(1440,900)
	root.content_scale_size=Vector2i.ZERO
	game=Game.instantiate()
	game.auto_start=false
	game.automatic_simulation=false
	game.native_audio_enabled=false
	root.add_child(game)
	game.set_host_panel_visible(false)
	game._panel_toggle.hide()
	game.remaster_preferences.set_preferences({"remaster_enabled":true,"weather_enabled":false})
	var results:={}
	for level:String in ["VICA01","CCVIIN01"]:
		if not game.start_level(level,"RU"):quit(2);return
		var wood=game.remaster_scenery._woodland
		var tree_count:int=game.remaster_scenery.statistics().get("pines",0)
		var floors:Array=wood._ground_triangles(game.scene_info.static_meshes,Profiles.GROUND_COVER[level][0])
		var trees:=[]
		if capture:
			await process_frame
			await RenderingServer.frame_post_draw
			for section:Node3D in wood.get_children():
				var trunks:MultiMesh=section.get_node("Trunks").multimesh
				for i in trunks.visible_instance_count:
					var xf:=trunks.get_instance_transform(i)
					var h:=xf.basis.y.length()/.74
					var foot:=xf.origin-Vector3.UP*.36*h
					var contact:Dictionary=wood._support(floors,Vector2(foot.x,foot.z))
					if contact.is_empty() or absf(foot.y+.018-float(contact.height))>.01:errors.append("Unsupported "+str(foot))
					if not wood._away_from_actors(foot,game._scenery_guards):errors.append("Obstructs actor "+str(foot))
					trees.append([foot.x,foot.y,foot.z,h])
			if trees.size()!=tree_count:errors.append("Tree count mismatch")
		var samples:={}
		var f:Dictionary=game.last_frame
		for n in 337:
			var pad:=0
			if level=="VICA01":
				if n<125 and n%18==0:game.request_speech_skip()
				pad=0x40 if n<125 and n%18==1 else (0x1000 if n>126 else 0)
			f=game.bridge.step(pad,0)
			if (level=="VICA01" and n in [124,201,301]) or (level=="CCVIIN01" and n in [44,104,160,320]):
				game.last_frame=f
				game._present(f)
				var p:Vector3=f.actors[f.focus].position if f.focus>=0 else Vector3.ZERO
				samples[str(n)]={"eye":str(f.camera.eye),"actor":str(p)}
				if capture:await screenshot(level+"-player-"+str(n))
		if level=="VICA01" and capture:
			for label:String in VIEWS:
				var cam:Camera3D=game._camera
				cam.global_position=VIEWS[label][0]
				cam.look_at(VIEWS[label][1])
				game._sky.global_position=cam.global_position
				game._backdrop.follow()
				await screenshot(label)
		results[level]={"count":tree_count,"trees":trees,"cameras":samples}
	var file:=FileAccess.open(output.path_join("hillsides.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify({"levels":results,"errors":errors},"\t"));file.close()
	print("Village groves ",results["VICA01"].count," intro ",results["CCVIIN01"].count,", failures ",errors.size())
	game.free()
	await process_frame
	quit(0 if errors.is_empty() else 1)
