extends SceneTree
## Repeat the native opening pan at three fixed input ticks. The before images
## are CCINTRO-a-entry/b-travel/c-turn in the pre-fix survey, at the same ticks.
const GameScene := preload("res://reference/main.tscn")
const CHECKS := {
	48:[Vector3(13.646,2.329,-7.258),Vector3(12.978,2.194,-8.245001),3.8],
	86:[Vector3(13.701,2.323,-7.383),Vector3(13.226,2.202,-8.478001),3.8],
	124:[Vector3(14.066,2.170,-10.553),Vector3(15.033,2.152,-11.262),2.0],
}
var failures := PackedStringArray()
var frames := []

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var output := OS.get_environment("TB_PLAYER_VIEW")
	if output.is_empty(): quit(2); return
	var draw := DisplayServer.get_name() != "headless"
	root.size = Vector2i(1920,1080)
	root.content_scale_size = Vector2i.ZERO
	var game = GameScene.instantiate()
	game.auto_start = false
	game.automatic_simulation = false
	game.native_audio_enabled = false
	root.add_child(game)
	game.set_host_panel_visible(false)
	game._panel_toggle.hide()
	game._hud.self_modulate.a = 0.0
	game._status.self_modulate.a = 0.0
	game.remaster_preferences.set_preferences({"remaster_enabled":true,"weather_enabled":true,"water_enabled":true,"lighting_enabled":true,"show_performance":false})
	if not game.start_level("CCINTRO","RU"): quit(3); return
	for tick in range(1,125):
		var frame: Dictionary = game.bridge.call("step",0,0)
		if frame.get("level","")!="CCINTRO" or frame.get("tick",-1)!=tick: quit(4); return
		if not CHECKS.has(tick): continue
		var eye: Vector3=frame.camera.eye
		var look: Vector3=frame.camera.look
		if eye.distance_to(CHECKS[tick][0])>.003 or look.distance_to(CHECKS[tick][1])>.003:
			failures.append("Native pose divergence at " + str(tick))
		game.last_frame=frame
		for mode in ["classic","after"]:
			game.remaster_preferences.set_preferences({"remaster_enabled":mode=="after"})
			game._present(frame)
			var current: Dictionary = game.bridge.call("get_status")
			if current.level!="CCINTRO" or current.tick!=tick: failures.append("Unexpected tick")
			await process_frame
			if draw:
				await RenderingServer.frame_post_draw
				if root.get_texture().get_image().save_jpg(output.path_join("%03d-%s.jpg" % [tick,mode]),.91)!=OK: failures.append("Could not save " + mode)
		var tree_count: int=game.remaster_scenery.statistics().get("pines",0)
		if tree_count>=46 or tree_count<30: failures.append("Unexpected retained tree count " + str(tree_count))
		var data := {"tick":tick,"eye":str(eye),"look":str(look),"pines":tree_count}
		if draw:
			var a := Vector2(eye.x,eye.z)
			var direction := Vector2(look.x-eye.x,look.z-eye.z).normalized()
			var b := a + direction * float(CHECKS[tick][2])
			var nearest := INF
			var trees: Node3D=game.remaster_scenery.get_node("PineWoodland")
			for zone in trees.get_children():
				var trunks: MultiMesh=zone.get_node("Trunks").multimesh
				for i in trunks.visible_instance_count:
					var trunk:=trunks.get_instance_transform(i)
					var point:=Vector2(trunk.origin.x,trunk.origin.z)
					var foliage_radius:=.31*trunk.basis.y.length()/.74
					nearest=minf(nearest,point.distance_to(Geometry2D.get_closest_point_to_segment(point,a,b))-foliage_radius)
			data.minimum_branch_clearance=nearest
			if nearest<.10: failures.append("Pine enters the filmed foreground at " + str(tick))
		frames.append(data)
		print("CCINTRO ", data)
	var f:=FileAccess.open(output.path_join("shots.json"),FileAccess.WRITE)
	f.store_string(JSON.stringify({"frames":frames,"errors":Array(failures),"rendered":draw},"\t"))
	f.close()
	game.free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
