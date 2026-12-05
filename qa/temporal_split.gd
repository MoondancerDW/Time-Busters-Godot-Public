extends SceneTree
## Both local cameras share the same world and time. Each must sample its
## own opaque buffer and calculate its fade from its own eye position.
const Game=preload("res://reference/main.tscn")
const Thresholds=preload("res://remaster/visuals/temporal_thresholds.gd")
var out:=OS.get_environment("TB_SURFACE_OUT")
var game
var gates:Node3D
func _initialize()->void:run.call_deferred()

func pair(tag:String,visible:bool)->void:
	gates.visible=visible
	for frame in 2:
		await process_frame
		await RenderingServer.frame_post_draw
	for i in 2:
		var target:SubViewport=game.remaster_views.viewports()[i]
		target.get_texture().get_image().save_png(out.path_join("%s-%d.png"%[tag,i]))

func pose(i:int,era:Dictionary,near:bool)->void:
	var plane:Node3D=gates.get_node("Threshold_"+era.era)
	var normal:=Vector3(era.inward.x,0,era.inward.y).normalized()
	var camera:Camera3D=game.remaster_views.camera_for(i)
	var side:=normal.cross(Vector3.UP)
	camera.global_position=plane.position-normal*.06 if near else plane.position-normal*2.6+side*.47+Vector3.UP*.24
	camera.look_at(plane.position+normal*.5)
	game.remaster_views._sync_sky_camera(i)

func run()->void:
	Engine.time_scale=0
	root.size=Vector2i(1280,720)
	root.content_scale_size=Vector2i.ZERO
	game=Game.instantiate()
	game.auto_start=false
	game.automatic_simulation=false
	game.native_audio_enabled=false
	root.add_child(game)
	game.remaster_preferences.set_preferences({"remaster_enabled":true,"weather_enabled":false})
	if not game.start_level("GRANNY","RU"):quit(2);return
	game.remaster_views.set_mode("split_side_by_side")
	gates=game.remaster_atmosphere.get_node("EraThresholds")
	game.remaster_atmosphere.set_presentation_time(1.3)
	pose(0,Thresholds.SEAMS[0],false)
	pose(1,Thresholds.SEAMS[1],true)
	await pair("first-plain",false)
	await pair("first-wave",true)
	pose(0,Thresholds.SEAMS[0],true)
	pose(1,Thresholds.SEAMS[1],false)
	await pair("second-plain",false)
	await pair("second-wave",true)
	var results:={}
	var ok:=true
	for phase in ["first","second"]:
		for i in 2:
			var plain:=Image.load_from_file(out.path_join("%s-plain-%d.png"%[phase,i]))
			var wave:=Image.load_from_file(out.path_join("%s-wave-%d.png"%[phase,i]))
			var changed:=0
			for y in plain.get_height():
				for x in plain.get_width():
					var diff:=plain.get_pixel(x,y)-wave.get_pixel(x,y)
					if maxf(absf(diff.r),maxf(absf(diff.g),absf(diff.b)))>.02:changed+=1
			var should_change:bool=(phase=="first")==(i==0)
			ok=ok and (changed>300 if should_change else changed==0)
			results["%s-%d"%[phase,i]]={"different_pixels":changed,"camera_views_ripple":should_change,"size":str(plain.get_size())}
	var f:=FileAccess.open(out.path_join("split.json"),FileAccess.WRITE)
	f.store_string(JSON.stringify({"checks":results,"passed":ok},"\t"))
	f.close()
	print("Temporal split cameras ",ok," ",results)
	game.free()
	await process_frame
	quit(0 if ok else 1)
