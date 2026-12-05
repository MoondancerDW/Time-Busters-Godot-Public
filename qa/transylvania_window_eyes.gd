extends SceneTree
## Captures authored windows at a repeatable point on a real pad route. Only the
## close inspection camera and the eye animation clock are controlled for comparison.
const Game := preload("res://reference/main.tscn")
const RESOLUTION := Vector2i(1280,720)
const WAYPOINTS := [Vector2(-8,10), Vector2(-8,6), Vector2(-9.22,4.0), Vector2(-9.32,1.3), Vector2(-9.4,0.2)]
const REGIONS := ["TRCA01","TRCA02","TRCASG01","TRQ01","TRQ02","TRR01","TRBOSS01","TRBOSS02","CCTRIN01","GRANNY"]
const WITH_EYES := ["TRCA01","TRQ02","TRR01","CCTRIN01"]

var game
var eyes
var camera: Camera3D
var out := OS.get_environment("TB_SURFACE_OUT")
var failures: Array[String] = []
var report := {"regions": {}, "shots": {}}

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, detail: String) -> void:
	if not ok:
		failures.append(detail)
		push_error(detail)

func exercise_levels() -> void:
	for level: String in REGIONS:
		if not game.start_level(level,"RU"):
			check(false,"Cannot start " + level)
			continue
		var count: int = eyes.pairs.size()
		check((count > 0) == (level in WITH_EYES), "Unexpected eye population in " + level)
		report.regions[level] = count
		if level=="TRCA01" and count>0:
			eyes.set_review_time(-1)
			var start: float=eyes._material.get_shader_parameter("clock_seconds")
			var tick: int=game.last_frame.tick
			for i in 15:
				game.advance_frame(0,0)
			var finish: float=eyes._material.get_shader_parameter("clock_seconds")
			check(is_equal_approx(finish-start,float(game.last_frame.tick-tick)/30.0) and finish>start,
				"Presentation clock did not advance with the native game")
			report.native_clock={"from":start,"to":finish,"ticks":int(game.last_frame.tick)-tick}

func steer(frame: Dictionary, waypoint: Vector2) -> int:
	var pos: Vector3 = frame.actors[frame.focus].position
	var delta := waypoint - Vector2(pos.x,pos.z)
	var heading: Vector3 = frame.camera.look - frame.camera.eye
	var forward := Vector2(heading.x,heading.z)
	var along := delta.dot(forward)
	var side := -delta.cross(forward)
	var pad := 0
	if absf(along) > 0.414*absf(side):
		pad |= 0x1000 if along>0 else 0x4000
	if absf(side) > 0.414*absf(along):
		pad |= 0x2000 if side>0 else 0x8000
	return pad

func draw_image() -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	var frame: Image = root.get_texture().get_image()
	check(frame.get_size()==RESOLUTION,"Unexpected screenshot dimensions " + str(frame.get_size()))
	return frame

func snap(label: String) -> void:
	var im := await draw_image()
	check(im.save_png(out.path_join(label+".png"))==OK, "Saving "+label)

func xyz(v: Vector3) -> Array:
	return [v.x,v.y,v.z]

func screen(pos: Vector3) -> Vector2:
	var mapped := camera.unproject_position(pos)
	return mapped*Vector2(RESOLUTION)/camera.get_viewport().get_visible_rect().size

func select_pair(target: Vector3) -> Dictionary:
	var choice: Dictionary = {}
	var best := INF
	for pair: Dictionary in eyes.pairs:
		var distance: float = pair.center.distance_squared_to(target)
		if distance < best:
			best=distance
			choice=pair
	return choice

func take_state(t: float, name: String) -> void:
	eyes.set_review_time(t)
	await snap(name)

func report_pair(p: Dictionary) -> Dictionary:
	var xy := screen(p.center)
	var size: float = p.eye_width
	var extent := screen(p.center+p.right*size).distance_to(xy)
	return {"center":xyz(p.center),"outward":xyz(p.outward),"eye_width":size,
		"screen":[xy.x,xy.y],"eye_width_px":extent,"period":p.period,"phase":p.phase}

func compare(name: String, target: Dictionary, neighbor: Dictionary, frame: Dictionary) -> void:
	var close: float = target.phase + target.period
	var transform := camera.global_transform
	var loc := report_pair(target)
	var witness := report_pair(neighbor)
	loc.camera = xyz(camera.global_position)
	loc.actor = xyz(frame.actors[frame.focus].position)
	loc.camera_tick=frame.get("tick",-1)
	loc.neighbor=witness
	report.shots[name]=loc
	check(Rect2(Vector2.ZERO,Vector2(RESOLUTION)).has_point(Vector2(loc.screen[0],loc.screen[1])),name+" clipped")
	await take_state(close-0.55,name+"-open")
	await take_state(close,name+"-closed")
	await take_state(close+0.57,name+"-reopened")
	game.remaster_preferences.set_preferences({"remaster_enabled":false})
	await snap(name+"-classic")
	game.remaster_preferences.set_preferences({"remaster_enabled":true})
	await take_state(close-0.55,name+"-restored")
	check(camera.global_transform.is_equal_approx(transform),name+" toggle changed camera")

func player_look(frame: Dictionary, target: Vector3) -> void:
	var player: Vector3 = frame.actors[frame.focus].position
	var to_window: Vector3 = target-(player+Vector3.UP*.56)
	var along: Vector3 = frame.camera.eye-frame.camera.look
	var desired := wrapf(atan2(-to_window.x,-to_window.z) - atan2(along.x,along.z),-PI,PI)
	var change: Vector2 = Vector2(desired,0.61)-game._camera_offsets[0]
	var event := InputEventMouseMotion.new()
	event.relative = -change/(0.004*float(game.remaster_preferences.get_value("mouse_sensitivity")))
	var saved := Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	game.remaster_input.consume_event(event)
	game._update_view_input(1.0/30.0)
	Input.mouse_mode=saved
	game._present(frame)

func clip(name: String, target: Dictionary) -> void:
	if OS.get_environment("TB_EYES_CLIP")!="1":
		return
	var dir := out.path_join(name+"-frames")
	DirAccess.make_dir_recursive_absolute(dir)
	var start: float = target.phase+target.period-0.83
	for i in 63:
		eyes.set_review_time(start+float(i)/30.0)
		var image := await draw_image()
		check(image.save_jpg(dir.path_join("%03d.jpg"%i),.95)==OK,"Saving continuous animation")

func compare_two_windows(a: Dictionary, b: Dictionary) -> void:
	var center: Vector3 = (a.center+b.center)*0.5
	camera.position=center+a.outward*1.94+a.up*0.54
	camera.look_at(center)
	game._sky.position=camera.position
	game._backdrop.follow()
	var a_close: float=a.phase+a.period
	var b_close: float=b.phase+b.period
	for n in 8:
		if absf(wrapf(a_close-b.phase, -b.period*0.5,b.period*0.5))>.6:
			break
		a_close+=a.period
	for n in 8:
		if absf(wrapf(b_close-a.phase, -a.period*0.5,a.period*0.5))>.6:
			break
		b_close+=b.period
	var both_open: float=a_close+0.65
	for n in 10:
		if absf(wrapf(both_open-b.phase,-b.period*0.5,b.period*0.5))>0.55:
			break
		both_open+=0.1
	report.shots["neighbors"]={"first":report_pair(a),"second":report_pair(b),
		"both_open":both_open,"first_closed":a_close,"second_closed":b_close}
	await take_state(both_open,"neighbors-open")
	await take_state(a_close,"neighbors-first-closed")
	await take_state(b_close,"neighbors-second-closed")

func survey() -> void:
	if not game.start_level("TRCA01","RU") or eyes.pairs.is_empty():
		check(false,"Authored eyes unavailable at TRCA01")
		return
	var frame: Dictionary = game.last_frame
	var waypoint := 0
	for tick in range(1,481):
		var pad := 0
		if tick<150:
			if tick%18==1:
				pad=0x40
				game.request_speech_skip()
		else:
			var p: Vector3 = frame.actors[frame.focus].position
			if Vector2(p.x,p.z).distance_to(WAYPOINTS[waypoint]) < .26 and waypoint+1<WAYPOINTS.size():
				waypoint+=1
			pad=steer(frame,WAYPOINTS[waypoint])
			if tick%55==19:
				pad|=0x40
		frame=game.bridge.call("step",pad,0)
		if tick in [344,480]:
			game.last_frame=frame
			game._present(frame)
			var pair := select_pair(Vector3(-9.46,2.8,-1.0))
			var other := select_pair(Vector3(-12.48,3.0,-1.0))
			if tick==344:
				await compare("street-distant",pair,other,frame)
			else:
				player_look(frame,pair.center)
				await compare("street-near",pair,other,frame)
				await clip("street-near",pair)
				var scaled := clampf(float(pair.eye_width)*22.0,0.77,1.35)
				camera.position=pair.center + scaled*(pair.outward+0.57*pair.right+0.13*pair.up)
				camera.look_at(pair.center)
				game._sky.position=camera.position
				game._backdrop.follow()
				await compare("oblique",pair,other,frame)
				await clip("oblique",pair)
				var close: float=pair.phase+pair.period
				for n in range(-8,12):
					await take_state(close+n/60.0,"phase-%02d"%(n+8))
				await compare_two_windows(pair,other)
				eyes.set_review_time(-1)
				report.pairs_trca01=eyes.pairs.size()

func check_pixels(view: Dictionary, prefix: String, closed: String, control: String) -> void:
	var opened := Image.load_from_file(out.path_join(prefix+"-open.png"))
	var shut := Image.load_from_file(out.path_join(closed+".png"))
	var again := Image.load_from_file(out.path_join(control+".png"))
	if opened == null or shut == null or again == null:
		check(false, "Missing screenshots for "+prefix)
		return
	var center := Vector2i(roundi(view.screen[0]), roundi(view.screen[1]))
	var span := Vector2i(maxi(5,ceili(view.eye_width_px*2.7)),maxi(3,ceili(view.eye_width_px*1.1)))
	var region := Rect2i(center-span,span*2+Vector2i.ONE).intersection(Rect2i(Vector2i.ZERO,opened.get_size()))
	var lit := 0
	var similar := 0
	for y in range(region.position.y,region.end.y):
		for x in range(region.position.x,region.end.x):
			var value := opened.get_pixel(x,y).get_luminance()
			if value>0.19 and value-shut.get_pixel(x,y).get_luminance()>0.10:
				lit+=1
				if absf(value-again.get_pixel(x,y).get_luminance()) < 0.08:
					similar+=1
	check(lit>=3 and similar*2>=lit,prefix+" failed rendered blink or matching control frame")

func check_rendered_results() -> void:
	for name: String in ["street-distant","street-near","oblique"]:
		check_pixels(report.shots[name],name,name+"-closed",name+"-reopened")
		check_pixels(report.shots[name],name,name+"-closed",name+"-restored")
	check_pixels(report.shots.neighbors.first,"neighbors","neighbors-first-closed","neighbors-second-closed")
	check_pixels(report.shots.neighbors.second,"neighbors","neighbors-second-closed","neighbors-first-closed")

func run() -> void:
	root.size=RESOLUTION
	root.content_scale_size=Vector2i.ZERO
	game=Game.instantiate()
	game.auto_start=false
	game.automatic_simulation=false
	game.native_audio_enabled=false
	root.add_child(game)
	game.set_host_panel_visible(false)
	for control: Control in [game._hud,game._status,game._panel_toggle]:
		control.hide()
	game.remaster_preferences.set_preferences({"remaster_enabled":true,"show_performance":false,"mouse_invert_x":false,"mouse_invert_y":false})
	camera=game._camera
	eyes=game.get("remaster_window_eyes")
	if eyes==null:
		check(false,"Game window-eye subsystem unavailable")
	else:
		if OS.get_environment("TB_EYES_REGIONS")=="1":
			exercise_levels()
		if DisplayServer.get_name()!="headless":
			await survey()
			if report.shots.has("neighbors"):
				check_rendered_results()
	report["failures"]=failures
	var filename := "regions-result.json" if DisplayServer.get_name()=="headless" else "result.json"
	var file := FileAccess.open(out.path_join(filename),FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t"))
	file.close()
	print("Window-eye checks ",report)
	game.free()
	await process_frame
	quit(0 if failures.is_empty() else 1)


