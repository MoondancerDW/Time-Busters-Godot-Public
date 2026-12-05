extends SceneTree
## Check the gameplay bench on a guest using the opposite graphics preference; the ordinary network path is covered separately.
const Game := preload("res://reference/main.tscn")
func _initialize(): run.call_deferred()
func run():
	var game=Game.instantiate()
	game.auto_start=false;game.automatic_simulation=false;game.native_audio_enabled=false
	root.add_child(game);game.set_host_panel_visible(false)
	game.start_level("GRANNY","RU")
	game.set_coop(true)
	var helper=load(get_script().resource_path.get_base_dir().path_join("granny_bench_approach.gd"))
	helper.walk(game,true)
	game.advance_frame(0,0)
	var frame:Dictionary=game.advance_frame(0x20,0x20)
	var site:Dictionary=frame.bench_site.duplicate()
	var frames_with_site:Dictionary=frame.duplicate(true)
	game.remaster_bench.release_controller(frame,1)
	var disconnect:bool=game.remaster_bench.occupants.has(0) and not game.remaster_bench.occupants.has(1)
	game._playing_from_host=true
	game._remote_world_generation=game.remaster_link.generation
	game.remaster_preferences.set_preferences({"remaster_enabled":false})
	game._render_remote_frame("GRANNY","RU",frames_with_site)
	var instance:MeshInstance3D=game.remaster_scenery.station_for_trade("cottage_seating")
	var paired:bool=is_instance_valid(instance) and instance.is_visible_in_tree() and instance.transform.is_equal_approx(site.placement)
	var empty_frame:Dictionary=frames_with_site.duplicate()
	empty_frame.erase("bench_site");empty_frame.erase("bench_seats");empty_frame.erase("bench_actions")
	game._render_remote_frame("GRANNY","RU",empty_frame)
	var removed:bool=not is_instance_valid(game.remaster_scenery.station_for_trade("cottage_seating"))
	game.remaster_preferences.set_preferences({"remaster_enabled":true})
	game._render_remote_frame("GRANNY","RU",empty_frame)
	instance=game.remaster_scenery.station_for_trade("cottage_seating")
	var concealed:bool=is_instance_valid(instance) and not instance.visible
	game._render_remote_frame("GRANNY","RU",frames_with_site)
	var restored:bool=instance.visible
	print("Guest bench: classic guest visible=",paired," removed=",removed," classic host hidden=",concealed," restored=",restored," host retained own seat after disconnect=",disconnect)
	game.free()
	quit(0 if paired and removed and concealed and restored and disconnect else 1)
