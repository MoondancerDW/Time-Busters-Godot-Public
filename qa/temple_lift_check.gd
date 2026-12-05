extends SceneTree
## AZCASG05 original input replay exercises the empty socket, widescreen-only stone and native ride contact.
const GAME := preload("res://reference/main.tscn")
const CENTER := Vector3(8.253,.410,-16.886)
var game
var out:=OS.get_environment("TB_SURFACE_OUT")
var failures:Array[String]=[]
var samples:={}
var contact:=false

func _initialize() -> void: run.call_deferred()
func check(ok:bool,label:String) -> void:
	if not ok:
		failures.append(label)
		push_error(label)

func capture(name:String,eye:Vector3,look:Vector3) -> void:
	if DisplayServer.get_name()=="headless":return
	game._camera.global_position=eye
	game._camera.look_at(look)
	game._backdrop.follow()
	for ui in [game._hud,game._status,game._panel_toggle,game._native_overlay,game._native_hud_sprites,game._fade]:ui.hide()
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(out.path_join(name+".jpg"),.94)

func input_at(i:int,frame:Dictionary) -> int:
	if i<48:return 0
	if i<124:
		var part:=i-48
		var pad:int=[0x1000,0x2000,0x8000,0x4000][floori(part/38.0)*2+int(part%38>=25)]
		return pad|0x40 if part%38==21 else pad
	if i<544:
		var part:=(i-124)%210
		var pad:=0x1000 if i<334 else 0x2000
		if part%64>=33:pad|=0x8000 if i<334 else 0x1000
		if part%31==6:
			pad|=0x40
			if frame.script_state.size()>3 and (int(frame.script_state[3])&12)!=0:game.request_speech_skip()
		return pad
	var pos:Vector3=frame.actors[0].position
	var delta:=Vector2(CENTER.x-pos.x,CENTER.z-pos.z)
	var cam:Vector3=frame.camera.look-frame.camera.eye
	var forward:=Vector2(cam.x,cam.z)
	var along:=delta.dot(forward)
	var side:float=-delta.cross(forward)
	var pad:=0
	if delta.length()>.12:
		if absf(along)>.41*absf(side):pad|=0x1000 if along>0 else 0x4000
		if absf(side)>.41*absf(along):pad|=0x2000 if side>0 else 0x8000
	return pad|0x40 if i%34==17 else pad

func check_pose(frame:Dictionary) -> void:
	var stone:Dictionary={}
	for row:Dictionary in frame.actors:
		if row.source_id==233:
			stone=row
			break
	if stone.is_empty():
		check(false,"source stone");return
	game.last_frame=frame
	game._present(frame)
	var tick:int=frame.tick
	var log:={}
	for enabled in [false,true]:
		game.remaster_preferences.set_preferences({"remaster_enabled":enabled})
		var extra:Node3D=game.temple_lift_view._display
		var extra_drawn:=is_instance_valid(extra) and extra.is_visible_in_tree()
		var stock:Node3D=game._actor_nodes[int(stone.uid)]
		var liner:MeshInstance3D=game.remaster_scenery.find_child("ShaftReveal",true,false)
		check(extra_drawn==(tick==334 and enabled),"wide pose %d, remaster %s"%[tick,enabled])
		check(stock.visible==(tick==544),"native pose %d"%tick)
		check((liner!=null)==enabled,"shaft by master preference")
		if extra_drawn:
			check(extra.get_child_count()==2 and extra.get_child(0).material_override!=null,"two original textured batches")
		var native_now:Dictionary=game.bridge.call("get_frame")
		check(native_now.tick==frame.tick and native_now.script_state==frame.script_state and native_now.game_data==frame.game_data,"unchanged script/tick")
		log[str(enabled)]={"native":stock.visible,"wide":extra_drawn,"lined":liner!=null}
		var name:="%03d-%s"%[tick,"remaster" if enabled else "classic"]
		await capture(name,CENTER+Vector3(.78,1.04,2.2),CENTER)
		if tick==334:await capture(name+"-player",frame.camera.eye,frame.camera.look)
	samples[str(tick)]=log

func run() -> void:
	root.size=Vector2i(1280,720)
	root.content_scale_size=Vector2i.ZERO
	game=GAME.instantiate()
	game.auto_start=false
	game.automatic_simulation=false
	game.native_audio_enabled=false
	root.add_child(game)
	game.set_host_panel_visible(false)
	game.start_level("AZCASG05","RU")
	var frame:Dictionary=game.last_frame
	for i in 690:
		if frame.tick in [48,334,544]:await check_pose(frame)
		if i>544 and frame.actors[0].research_debug.ride_record and frame.actors[0].research_debug.parent==74 and absf(frame.actors[0].position.y-.712)<.02:
			contact=true
			samples.ride={"tick":frame.tick,"uid":74,"position":str(frame.actors[0].position)}
			break
		frame=game.bridge.call("step",input_at(i,frame),0)
	check(contact,"Bugs lands on the native stone")
	FileAccess.open(out.path_join("temple-lift.json"),FileAccess.WRITE).store_string(JSON.stringify({"samples":samples,"failures":failures},"  "))
	print("Temple lift ",failures)
	game.free()
	quit(0 if failures.is_empty() else 1)