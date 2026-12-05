extends SceneTree
## Run physical input through the same host update, occupancy and rendering path as the game.
const Game := preload("res://reference/main.tscn")
const FPS_ACTION := 0x20
var out := OS.get_environment("TB_SURFACE_OUT")
var record := {}
var errors: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func note(label: String, condition: bool, extra: Variant = "") -> void:
	if not condition:
		errors.append(label + " " + str(extra))

func snap(frame: Dictionary) -> Dictionary:
	return {"tick": frame.tick, "seats": frame.get("bench_seats",{}), "actions": frame.get("bench_actions",{}),
		"first":str(frame.actors[0].position), "second":str(frame.actors[1].position)}

func capture(game: Node, name: String) -> void:
	if DisplayServer.get_name() == "headless": return
	game._hud.hide()
	game._status.hide()
	game._panel_toggle.hide()
	await process_frame
	await RenderingServer.frame_post_draw
	var err := root.get_texture().get_image().save_jpg(out.path_join(name + ".jpg"),.94)
	note(name, err == OK)

func run_case(game: Node, together: bool) -> void:
	var name := "coop" if together else "solo"
	note("Load", game.start_level("GRANNY","RU"))
	game.set_coop(together)
	var route_script = load(get_script().resource_path.get_base_dir().path_join("granny_bench_approach.gd"))
	var route: Dictionary = route_script.walk(game,together)
	note(name + " approach",route.arrived[0] == 6 and (not together or route.arrived[1] == 6),route)
	var frames: Dictionary = {}
	var frame: Dictionary = game.advance_frame(0,0)
	frames["near"] = snap(frame)
	note(name+" prompt", frame.get("bench_actions",{}).get(0) == "sit",frames.near)
	frame = game.advance_frame(FPS_ACTION, FPS_ACTION if together else 0)
	frames["seated"] = snap(frame)
	var seats: Dictionary = frame.get("bench_seats",{}).duplicate()
	note(name+" occupied",seats.size() == (2 if together else 1),frames.seated)
	if together:
		note(name+" independent slots",seats.get(0,-1) != seats.get(1,-1))
	note(name+" stand hint",frame.get("bench_actions",{}).get(0) == "stand")
	var first: Vector3 = game.bridge.call("get_frame").actors[0].position
	var second: Vector3 = game.bridge.call("get_frame").actors[1].position
	await capture(game,name+"-seated-game")
	for i in 35:
		frame = game.advance_frame(FPS_ACTION | 0x4000, (FPS_ACTION | 0x1000) if together else 0)
	note(name+" held edge",frame.get("bench_seats",{}) == seats)
	var native_frame: Dictionary = game.bridge.call("get_frame")
	note(name+" fixed first",first.distance_to(native_frame.actors[0].position) < .003)
	if together:
		note("fixed second",second.distance_to(native_frame.actors[1].position) < .003)
	frames["held"] = snap(frame)
	await capture(game,name+"-held-game")
	game.advance_frame(0,0)
	frame = game.advance_frame(FPS_ACTION,0)
	frames["first_stood"] = snap(frame)
	await capture(game,name+"-first-stood-game")
	note(name+" released first",not frame.get("bench_seats",{}).has(0),frames.first_stood)
	if together:
		note("second still resting",frame.get("bench_seats",{}).has(1))
		frame = game.advance_frame(0,FPS_ACTION)
		note("both released",frame.get("bench_seats",{}).is_empty())
		frames["both_stood"] = snap(frame)
		await capture(game,name+"-both-stood-game")
	for i in 5: game.advance_frame(0,0)
	var before_walk: Vector3 = game.bridge.call("get_frame").actors[0].position
	for i in 28: frame = game.advance_frame(0x4000,0)
	note(name+" walk after stand",before_walk.distance_to(frame.actors[0].position) > .12,frame.actors[0].position)
	frames["walked"] = snap(frame)
	if together:
		game.start_level("GRANNY","RU")
		game.set_coop(true)
		route_script.walk(game,true)
		game.advance_frame(0,0)
		frame = game.advance_frame(FPS_ACTION,FPS_ACTION)
		game.remaster_preferences.set_preferences({"remaster_enabled":false})
		for i in 2: frame = game.advance_frame(0,0)
		note("classic released",frame.get("bench_seats",{}).is_empty() and game.remaster_bench.occupants.is_empty() and not frame.has("bench_actions"))
		game.remaster_preferences.set_preferences({"remaster_enabled":true})
		game.start_level("AZCA01","RU")
		frame = game.advance_frame(FPS_ACTION,FPS_ACTION)
		note("other level",not frame.has("bench_seats") and not frame.has("bench_actions"))
	record[name]=frames

func run() -> void:
	root.size = Vector2i(1440,900)
	var game := Game.instantiate()
	game.auto_start = false
	game.automatic_simulation = false
	game.native_audio_enabled = false
	root.add_child(game)
	game.set_host_panel_visible(false)
	game.remaster_preferences.set_preferences({"remaster_enabled":true})
	await run_case(game,false)
	await run_case(game,true)
	game.free()
	await process_frame
	record["errors"] = errors
	var f := FileAccess.open(out.path_join("bench.json"),FileAccess.WRITE)
	f.store_string(JSON.stringify(record,"  "))
	f.close()
	print("BENCH INTERACTION ",errors)
	quit(0 if errors.is_empty() else 1)
