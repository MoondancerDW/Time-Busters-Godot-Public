extends SceneTree
## Inspect outdoor street pockets from a standing camera and exercise a native game walk.
const Game = preload("res://reference/main.tscn")
const Trees = preload("res://remaster/visuals/transylvanian_street_trees.gd")
var out := OS.get_environment("TB_SURFACE_OUT")
var draw := DisplayServer.get_name() != "headless"
var errors: Array[String] = []
var doc: Dictionary = {}
var game

func _initialize() -> void: run.call_deferred()

func capture(label:String) -> void:
	if not draw: return
	for node in [game._hud,game._status,game._fade,game._native_overlay,game._native_hud_sprites,game._top_bar,game._bottom_bar,game._panel_toggle]:
		node.hide()
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(out.path_join(label+".jpg"),.94)

func run() -> void:
	root.size = Vector2i(1280,720)
	root.content_scale_size = Vector2i.ZERO
	game = Game.instantiate()
	game.auto_start = false
	game.automatic_simulation = false
	game.native_audio_enabled = false
	root.add_child(game)
	game.set_host_panel_visible(false)
	game.remaster_preferences.set_preferences({"remaster_enabled":true,"weather_enabled":false})
	for level:String in ["TRCA01","TRCA02"]:
		if not game.start_level(level,"RU"):
			errors.append(level+" load failed")
			break
		var native:Dictionary=game.last_frame
		for tick in 175:
			if tick%18==0:game.request_speech_skip()
			native=game.bridge.step(0x40 if tick%18==1 else 0,0)
		game.last_frame=native
		game._present(native)
		await capture(level+"-arrival")
		var scenery=game.remaster_scenery
		var count:int = scenery.statistics().get("leafless_trees",0)
		var trees:Array = Trees.plantable(game.scene_info.static_meshes,game._scenery_guards) if level=="TRCA01" else []
		var points:Array = []
		if count != (Trees.SITES.size() if level=="TRCA01" else 0):
			errors.append(level+" tree count "+str(count))
		for site:Dictionary in trees:
			var tree:MeshInstance3D=scenery.get_node("StreetTree"+site.label)
			if tree.position.distance_to(site.position)>.006: errors.append(site.label)
			var near_actor:=INF
			for p:Vector3 in game._scenery_guards:
				near_actor=minf(near_actor,p.distance_to(tree.position))
			if near_actor<1.20:errors.append("Obstructs actor "+site.label)
			scenery.present_world_zones(PackedInt32Array([1]),{1:8})
			if tree.layers!=8 or not tree.visible:errors.append("Wrong split mask "+site.label)
			scenery.present_world_zones(PackedInt32Array([2]),{})
			if tree.visible:errors.append("Drawn across rooms "+site.label)
			scenery.present_world_zones(PackedInt32Array([1]),{})
			var tangent:Vector3=site.outward.cross(Vector3.UP)
			var center:Vector3=tree.position+Vector3.UP*site.height*.50
			var eye:Vector3=tree.position+Vector3.UP*.73+site.outward*1.91+tangent*.49
			game._camera.global_position=eye
			game._camera.look_at(center)
			game._sky.global_position=eye
			game._backdrop.follow()
			tree.hide()
			await capture(site.label+"-before")
			tree.show()
			await capture(site.label+"-after")
			points.append({"name":site.label,"foot":str(tree.position),"actor_clearance":near_actor,"height":site.height})
		var first:Vector3=native.actors[native.focus].position
		if level=="TRCA01":
			var goal:=Vector2(2.4,8.0)
			for tick in 300:
				var p:Vector3=native.actors[native.focus].position
				var delta:=goal-Vector2(p.x,p.z)
				if delta.length()<.23:break
				var heading:Vector3=native.camera.look-native.camera.eye
				var forward:=Vector2(heading.x,heading.z)
				var ahead:=delta.dot(forward)
				var side:=-delta.cross(forward)
				var pad:=0
				if absf(ahead)>.414*absf(side):pad|=0x1000 if ahead>0 else 0x4000
				if absf(side)>.414*absf(ahead):pad|=0x2000 if side>0 else 0x8000
				native=game.bridge.step(pad,0)
			game.last_frame=native
			game._present(native)
			await capture("TRCA01-native-street")
		var last:Vector3=native.actors[native.focus].position
		if level=="TRCA01" and first.distance_to(last)<.70:errors.append("Native walk failed "+str(last))
		game.remaster_preferences.set_preferences({"remaster_enabled":false})
		if scenery.has_node("StreetTreeQuayside"):errors.append("Trees remain after toggle")
		game.remaster_preferences.set_preferences({"remaster_enabled":true})
		doc[level]={"trees":points,"walk_from":str(first),"walk_to":str(last)}
	var file:=FileAccess.open(out.path_join("street-trees.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify({"levels":doc,"errors":errors},"\t"))
	file.close()
	print("Street trees ",errors)
	game.free()
	await process_frame
	quit(0 if errors.is_empty() else 1)
