extends SceneTree
## Exercise the frozen channel and the emitters mounted at native roof openings.
const Game := preload("res://reference/main.tscn")
const Hearths := preload("res://remaster/visuals/chimney_smoke.gd")
const Wood := preload("res://remaster/visuals/pine_woodland.gd")
const BANK_VIEWS := {
	"start":[Vector3(10.9,5.12,-17),Vector3(11.4,4.64,-13)],
	"west-bank":[Vector3(7.25,3.9,-9.8),Vector3(4.0,4.12,-10.9)],
	"east-bank":[Vector3(14,3.98,-6.9),Vector3(18.3,5.12,-10.8)],
	"crossing":[Vector3(11.22,3.94,-.64),Vector3(10.55,3.62,7.12)],
	"far-bank":[Vector3(10.6,4.51,9.9),Vector3(9.35,4.13,6.87)]
}
var out:=OS.get_environment("TB_SURFACE_OUT")
var drawing:=DisplayServer.get_name()!="headless"
var game
var errors:Array[String]=[]
var record:={}

func _initialize()->void:run.call_deferred()

func hide_ui()->void:
	game.set_host_panel_visible(false)
	for node in [game._hud,game._status,game._panel_toggle,game._fade,game._native_overlay,game._native_hud_sprites,game._top_bar,game._bottom_bar]:node.hide()

func camera(eye:Vector3,aim:Vector3)->void:
	game._camera.global_position=eye
	game._camera.look_at(aim)
	game._sky.global_position=eye
	game._backdrop.follow()

func shot(label:String)->void:
	await process_frame
	await RenderingServer.frame_post_draw
	var im:Image=root.get_texture().get_image()
	if im.save_png(out.path_join(label+".png"))!=OK:errors.append(label)

func test_hearths(level:String)->void:
	var smoke=game.remaster_atmosphere.get_node_or_null("ChimneySmoke")
	if not is_instance_valid(smoke) or smoke.get_child_count()!=Hearths.MOUTHS[level].size():
		errors.append(level+" hearth count")
		return
	var roof_points:=PackedVector3Array()
	for mesh:Dictionary in game.scene_info.static_meshes:
		if mesh.zone==1:roof_points.append_array(mesh.vertices)
	var lips:=[]
	for vent:MultiMeshInstance3D in smoke.get_children():
		var lip:=vent.position
		var neighbors:=PackedVector3Array()
		for p:Vector3 in roof_points:
			if absf(p.y-lip.y)<.008 and p.distance_to(lip)<(.33 if level=="VICASG05" else .14) and not neighbors.has(p):
				neighbors.append(p)
		var center:=Vector3.ZERO
		for p:Vector3 in neighbors:center+=p
		if neighbors.size()>0:center/=neighbors.size()
		if neighbors.size()!=(4 if level=="VICASG05" else 3) or center.distance_to(lip)>.009:errors.append("Unattached hearth at "+str(lip)+" "+str(neighbors))
		lips.append([str(lip),neighbors.size(),center.distance_to(lip)])
	game.remaster_atmosphere.present_world_zones(PackedInt32Array([2]),{2:4})
	if smoke.visible or smoke.get_child(0).layers!=0:errors.append("Other room draws smoke")
	game.remaster_atmosphere.present_world_zones(PackedInt32Array([1]),{1:8})
	if not smoke.visible or smoke.get_child(0).layers!=8:errors.append("Wrong split mask")
	game.remaster_atmosphere.present_world_zones(PackedInt32Array([1]),{})
	if drawing:
		var vent:MultiMeshInstance3D=smoke.get_child(-1)
		var center:=vent.position+Vector3.UP*.46
		var offset:=Vector3(2.15,.77,2.63) if level!="VICASG05" else Vector3(3.25,1.21,2.15)
		camera(center+offset,center)
		game.remaster_atmosphere.set_presentation_time(.41)
		var stem:=level+"-chimney-"
		smoke.hide()
		await shot(stem+"off")
		smoke.show()
		await shot(stem+"first")
		game.remaster_atmosphere.set_presentation_time(1.89)
		await shot(stem+"second")
		if level=="VICA01" or level=="VICASG05":
			var dir:=out.path_join("film-"+level)
			DirAccess.make_dir_recursive_absolute(dir)
			for f in 48:
				game.remaster_atmosphere.set_presentation_time(.41+float(f)/16.0)
				await process_frame
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_jpg(dir.path_join("%03d.jpg"%f),.94)
	record[level]={"roof_openings":lips}
	game.remaster_preferences.set_preferences({"remaster_enabled":false})
	if game.remaster_atmosphere.has_node("ChimneySmoke"):errors.append("Smoke in classic mode")
	game.remaster_preferences.set_preferences({"remaster_enabled":true})
	if not game.remaster_atmosphere.has_node("ChimneySmoke"):errors.append("Failed to restore smoke")

func test_banks()->void:
	var wood:Wood=game.remaster_scenery._woodland
	if not wood:errors.append("No bankside trees");return
	var native_floor:Array=wood._ground_triangles(game.scene_info.static_meshes,[0])
	var rows:=[]
	var regions:={}
	var count:int=game.remaster_scenery.statistics().pines
	if count<9:errors.append("Only "+str(count)+" bank trees")
	if drawing:
		await process_frame
		await RenderingServer.frame_post_draw
		for section:Node3D in wood.get_children():
			var trees:MultiMesh=section.get_node("Trunks").multimesh
			for i in trees.visible_instance_count:
				var t:=trees.get_instance_transform(i)
				var h:=t.basis.y.length()/.74
				var p:=t.origin-Vector3.UP*.36*h
				var support:Dictionary=wood._support(native_floor,Vector2(p.x,p.z))
				if support.is_empty() or absf(float(support.height)-.018-p.y)>.02:errors.append("No native snow support "+str(p))
				if p.z>0 and p.z<7.22 and absf(p.x-10.50)<1.53:errors.append("Tree in jumping lane "+str(p))
				if not wood._away_from_actors(p,game._scenery_guards):errors.append("Tree near native actor")
				if p.z>7.22:regions["landing"]=true
				elif p.z>-3.6:regions["crossing"]=true
				elif p.z<-14:regions["start"]=true
				elif p.x<10:regions["western"]=true
				else:regions["eastern"]=true
				rows.append([p.x,p.y,p.z,h])
		for region in ["start","western","eastern","crossing","landing"]:
			if not regions.has(region):errors.append("No pine on "+region)
		for label:String in BANK_VIEWS:
			var view:Array=BANK_VIEWS[label]
			camera(view[0],view[1])
			wood.hide()
			await shot("snow-"+label+"-before")
			wood.show()
			await shot("snow-"+label+"-after")
	record["VICASG04"]={"count":count,"trees":rows,"regions":regions.keys()}

func run()->void:
	Engine.time_scale=0.0
	root.size=Vector2i(1280,720);root.content_scale_size=Vector2i.ZERO
	game=Game.instantiate();game.auto_start=false;game.automatic_simulation=false;game.native_audio_enabled=false
	root.add_child(game)
	game.remaster_preferences.set_preferences({"remaster_enabled":true,"weather_enabled":false})
	for level:String in ["VICA01","CCVIIN01","VICASG05","VICASG04"]:
		if not game.start_level(level,"RU"):quit(2);return
		var f:Dictionary
		var shoot_village := level=="CCVIIN01"
		for n in (1500 if shoot_village else 172):
			if not shoot_village and n%24==0:game.request_speech_skip()
			f=game.bridge.step(0x40 if not shoot_village and n%24==2 else 0,0)
		game.last_frame=f;game._present(f);hide_ui()
		if level=="VICASG04":
			if drawing:await shot("snow-native-entry")
			await test_banks()
		else:await test_hearths(level)
	var file:=FileAccess.open(out.path_join("hearths-and-banks.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify({"levels":record,"errors":errors},"\t"));file.close()
	print("Viking hearths and banks: ",errors)
	game.free()
	await process_frame
	quit(0 if errors.is_empty() else 1)
