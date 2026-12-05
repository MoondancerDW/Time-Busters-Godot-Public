extends SceneTree
## Exercise P1's native role switch and the seated prompt with Taz as the active solo character.
const Game := preload("res://reference/main.tscn")
func _initialize(): run.call_deferred()
func run():
	var game = Game.instantiate()
	game.auto_start=false
	game.automatic_simulation=false
	game.native_audio_enabled=false
	root.add_child(game)
	game.set_host_panel_visible(false)
	game.start_level("GRANNY","RU")
	game.set_coop(true)
	var helper = load(get_script().resource_path.get_base_dir().path_join("granny_bench_approach.gd"))
	helper.walk(game,true)
	game.set_coop(false)
	game.advance_frame(0,0)
	var frame:Dictionary=game.advance_frame(0x08,0)
	for i in 8: frame=game.advance_frame(0,0)
	var initial:int=frame.focus
	var hints:Dictionary=frame.get("bench_actions",{})
	frame=game.advance_frame(0x20,0)
	var held:Dictionary=frame.get("bench_seats",{}).duplicate()
	var seated_hint:Dictionary=frame.get("bench_actions",{})
	game.advance_frame(0,0)
	frame=game.advance_frame(0x20,0)
	var valid: bool = initial==1 and hints.get(1)=="sit" and held.has(1) and not held.has(0) and seated_hint.get(1)=="stand" and frame.get("bench_seats",{}).is_empty()
	print("Solo focus=",initial," standing=",hints," seated=",seated_hint," acquired=",held," after rise=",frame.get("bench_seats",{})," pass=",valid)
	game.free()
	quit(0 if valid else 1)
