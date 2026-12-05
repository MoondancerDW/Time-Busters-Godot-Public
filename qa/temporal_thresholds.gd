extends SceneTree
## Render the entrances and exits on the original map. Compare identical frames
## with just the ripples hidden, as well as far from and inside the effect plane.
const Game = preload("res://reference/main.tscn")
const Thresholds = preload("res://remaster/visuals/temporal_thresholds.gd")
var out := OS.get_environment("TB_SURFACE_OUT")
var failures: Array[String] = []
var game
var camera: Camera3D
var gates: Node3D
var shots: Array = []
var woodland_count := 0
var render := DisplayServer.get_name()!="headless"

func _initialize() -> void:
	run.call_deferred()

func capture(tag: String, phase: float, active: bool, eye: Vector3, target: Vector3) -> void:
	camera.global_position=eye
	camera.look_at(target)
	game._sky.global_position=eye
	game._backdrop.follow()
	gates.visible=active
	gates.set_phase(phase)
	await process_frame
	await RenderingServer.frame_post_draw
	var im: Image=root.get_texture().get_image()
	if not tag.is_empty():
		if im.save_png(out.path_join(tag+".png"))!=OK: failures.append("Image "+tag)
	shots.append({"name":tag,"eye":str(eye),"target":str(target),"time":phase,"enabled":active})

func film(tag:String,eye:Vector3,target:Vector3) -> void:
	var folder := out.path_join("movie-"+tag)
	DirAccess.make_dir_recursive_absolute(folder)
	for f in 48:
		gates.visible=true
		gates.set_phase(f/16.0)
		camera.global_position=eye
		camera.look_at(target)
		game._sky.global_position=eye
		game._backdrop.follow()
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg(folder.path_join("%03d.jpg"%f),.96)

func run() -> void:
	Engine.time_scale=0.0 # Native ticks and ripple phase advance explicitly in this test.
	root.size=Vector2i(1280,720)
	root.content_scale_size=Vector2i.ZERO
	game=Game.instantiate()
	game.auto_start=false
	game.automatic_simulation=false
	game.native_audio_enabled=false
	root.add_child(game)
	game.set_host_panel_visible(false)
	game._panel_toggle.hide()
	game._hud.hide()
	game._status.hide()
	game.remaster_preferences.set_preferences({"remaster_enabled":true,"water_enabled":true,"weather_enabled":false})
	if not game.start_level("GRANNY","RU"):quit(2);return
	var frame: Dictionary=game.last_frame
	for tick in 124:
		if tick%18==0:game.request_speech_skip()
		frame=game.bridge.step(0x40 if tick%18==7 else 0,0)
	game.last_frame=frame
	game._present(frame)
	game._hud.hide()
	game._status.hide()
	game._fade.visible=false
	game._native_overlay.hide()
	game._native_hud_sprites.hide()
	game._top_bar.hide()
	game._bottom_bar.hide()
	camera=game._camera
	gates=game.remaster_atmosphere.get_node_or_null("EraThresholds")
	if gates==null or gates.get_child_count()!=4:quit(3);return
	if not gates.find_children("*","CollisionObject3D",true,false).is_empty(): failures.append("Collision in the visual effect")
	var woodland := game.remaster_scenery.get_node("PineWoodland") as Node3D
	for zone in woodland.get_children():
		var trunks: MultiMesh = zone.get_node("Trunks").multimesh
		woodland_count += trunks.visible_instance_count
		for i in trunks.visible_instance_count:
			var pose := trunks.get_instance_transform(i)
			var height := pose.basis.y.length()/.74
			if Thresholds.crowds_crossing(pose.origin, height): failures.append("Pine blocks a crossing")
	if woodland_count<20: failures.append("The garden lost its woodland")
	for s: Dictionary in Thresholds.SEAMS:
		var seam: MeshInstance3D=gates.get_node("Threshold_"+s.era)
		var dir:=Vector3(s.inward.x,0,s.inward.y).normalized()
		var side:=dir.cross(Vector3.UP)
		var eye:=seam.position-dir*2.6+side*.47+Vector3.UP*.24
		var aim:=seam.position+dir*.5
		var front:String=s.era+"-garden"
		if render:
			await capture(front+"-plain",.32,false,eye,aim)
			await capture(front+"-wave",.32,true,eye,aim)
			await capture(front+"-later",1.66,true,eye,aim)
			if OS.get_environment("TB_RIFT_MOVIE")=="1":await film(s.era,eye,aim)
			eye=seam.position+dir*2.0-side*.24+Vector3.UP*.21
			if s.era == "VI":
				# Inside the shallow gate, before its solid rear wall.
				eye=seam.position+dir*.34-side*.24+Vector3.UP*.17
			aim=seam.position-dir*.70
			await capture(s.era+"-return-plain",.32,false,eye,aim)
			await capture(s.era+"-return-wave",.32,true,eye,aim)
			eye=seam.position-dir*.06
			await capture(s.era+"-cross-plain",.32,false,eye,eye+dir)
			await capture(s.era+"-cross-wave",.32,true,eye,eye+dir)
	gates.visible=true
	var original: PackedByteArray=frame.game_data.duplicate()
	game.remaster_preferences.set_preferences({"remaster_enabled":false})
	if game.remaster_atmosphere.has_node("EraThresholds"):failures.append("Classic mode kept the ripples")
	game.remaster_preferences.set_preferences({"remaster_enabled":true})
	if not game.remaster_atmosphere.has_node("EraThresholds"):failures.append("Re-enable did not restore the ripples")
	var check: Dictionary=game.bridge.get_frame()
	if check.tick!=frame.tick or check.game_data!=original or check.script_state!=frame.script_state:failures.append("Effect changed game state")
	if not game.start_level("AZCA01","RU") or game.remaster_atmosphere.has_node("EraThresholds"):failures.append("Ripples remained after travelling")
	var result=FileAccess.open(out.path_join("result.json"),FileAccess.WRITE)
	result.store_string(JSON.stringify({"shots":shots,"garden_pines":woodland_count,"failures":failures}, "\t"))
	result.close()
	print("Temporal thresholds: ",shots.size()," shots; ",failures)
	game.free()
	await process_frame
	quit(0 if failures.is_empty() else 1)