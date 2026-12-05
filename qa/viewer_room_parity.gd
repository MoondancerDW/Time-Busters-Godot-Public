extends SceneTree
## Compare the original play camera with the default viewer opening the same
## level and tick. Both images come directly from the immutable camera pose.
const Viewer := preload("res://remaster/viewer/location_viewer.tscn")
const LEVELS := ["ARCA05","ARCA02","ARCA03","ARCA04","ARQ01","VIQ01"]
var failures: Array[String] = []
var out := OS.get_environment("TB_SURFACE_OUT")
var results := {}

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, text: String) -> void:
	if not ok:
		failures.append(text)
		push_error(text)

func capture(id: String) -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	var im: Image=root.get_texture().get_image()
	check(im.save_png(out.path_join(id+".png"))==OK,"Capture "+id)
	return im

func teal_pixels(im: Image) -> int:
	var count := 0
	var size := im.get_size()
	var rect := Rect2i(roundi(size.x*.26),roundi(size.y*.12),roundi(size.x*.45),roundi(size.y*.47))
	for y in range(rect.position.y,rect.end.y,2):
		for x in range(rect.position.x,rect.end.x,2):
			var color:=im.get_pixel(x,y)
			if color.g>0.43 and color.g-color.r>0.07 and color.b-color.r>0.06:
				count+=1
	return count

func run() -> void:
	root.size=Vector2i(960,540)
	root.content_scale_size=Vector2i.ZERO
	var viewer=Viewer.instantiate()
	root.add_child(viewer)
	viewer._interface.hide()
	viewer.set_process(false)
	var game=viewer._game
	game.remaster_preferences.set_preferences({"remaster_enabled":true})
	var pixel_test := DisplayServer.get_name()!="headless"
	for level: String in LEVELS:
		if not viewer.load_location(level):
			check(false,"Load "+level)
			continue
		var native: Dictionary=game.bridge.call("get_frame")
		var authored: PackedInt32Array=native.world_draw_zones
		var assigned := {}
		var is_hall := level=="ARCA05"
		for actor: Dictionary in game.last_frame.actors:
			if not actor.visible or actor.meshes.is_empty():
				continue
			var simulation_zone := int(actor.review_zone)
			if simulation_zone<=0 or game._world_zone_meshes.has(simulation_zone):
				continue
			var room: int=game.room_visibility.room_at(actor.position,-1)
			if room<0:
				continue
			var uid := int(actor.uid)
			assigned[uid] = room
			check(viewer._review_actors.get(uid)==room,level+" unresolved actor "+str(uid))
			if not authored.is_empty() and not authored.has(room):
				check(not game._actor_nodes[uid].visible,level+" rendered a detached room actor "+str(uid))
		if is_hall:
			check(assigned.get(11,-1)==1 and assigned.size()>=8,"Imported wind temple and floor plates")
		var matched := 0
		for actor: Dictionary in native.actors:
			if not assigned.has(actor.uid) or not authored.has(assigned[actor.uid]) or not actor.visible or actor.meshes.is_empty():
				continue
			var node: Node3D=game._actor_nodes[actor.uid]
			check(node.is_visible_in_tree(),level+" hides native actor "+str(actor.uid))
			matched+=1
		results[level] = {"simulated_actor_rooms":assigned,"visible_matched":matched}
		if is_hall:
			var eye: Transform3D=game._camera.global_transform
			var tick: int=native.tick
			var from_viewer: Image
			if pixel_test:
				from_viewer=await capture("ARCA05-viewer")
			viewer._all_zones.set_pressed_no_signal(true)
			viewer._update_world_zones()
			viewer._all_zones.set_pressed_no_signal(false)
			viewer.reset_camera()
			check(game._actor_nodes[11].is_visible_in_tree(),"Reset lost the hall after All zones")
			if not game.start_level(level,"RU"):
				check(false,"Start game")
				continue
			var frame: Dictionary=game.last_frame
			for i in tick: frame=game.bridge.call("step",0,0)
			game.last_frame=frame
			game._present(frame)
			check(eye.is_equal_approx(game._camera.global_transform),"Viewer and gameplay cameras differ")
			results[level].tick=tick
			results[level].eye=str(frame.camera.eye)
			results[level].look=str(frame.camera.look)
			if pixel_test:
				viewer._set_native_overlay(false)
				var from_game:=await capture("ARCA05-game")
				var standard:=teal_pixels(from_game)
				var inspection:=teal_pixels(from_viewer)
				check(standard>1500 and absf(float(inspection)/maxi(standard,1)-1)<0.04,"Wind temple turquoise walls differ")
				results[level].teal_sample_counts=[inspection,standard]
				print("Viewer / game teal checks ",inspection," ",standard)
	var sub := "gpu" if pixel_test else "headless"
	var file:=FileAccess.open(out.path_join("parity-"+sub+".json"),FileAccess.WRITE)
	file.store_string(JSON.stringify({"levels":results,"failures":failures},"\t"))
	file.close()
	viewer.free()
	await process_frame
	quit(0 if failures.is_empty() else 1)

