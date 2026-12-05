extends SceneTree
## Additional camera coverage when a normal entry or return leads directly into a transition.
const Game := preload("res://reference/main.tscn")
const LEVELS := ["TRBOSS01","ARR01"]
const BUTTONS := [0x8000,0x4000,0x2000]
var game
var output := ""

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	output=OS.get_environment("TB_SURFACE_OUT")
	root.size=Vector2i(1280,720)
	root.content_scale_size=Vector2i.ZERO
	game=Game.instantiate()
	game.auto_start=false
	game.automatic_simulation=false
	game.native_audio_enabled=false
	root.add_child(game)
	game.set_host_panel_visible(false)
	game._panel_toggle.hide()
	game._status.self_modulate.a=0
	game._hud.self_modulate.a=0
	var records := []
	for level: String in LEVELS:
		for path_index: int in BUTTONS.size():
			if not game.start_level(level,"RU"):
				quit(1); return
			var best: Dictionary={}
			var best_distance := -1.0
			var start_eye: Vector3=game.last_frame.camera.eye
			var start_p: Vector3=game.last_frame.actors[game.last_frame.focus].position
			for i in (200 if level=="TRBOSS01" else 1050):
				var pad: int=BUTTONS[path_index]
				if i%41==17:
					pad|=0x40
					game.request_speech_skip()
				var frame: Dictionary=game.bridge.call("step",pad,0)
				if not frame.get("ok") or frame.get("level")!=level: break
				if i<6 or int(frame.get("fade_dark",0))>512: continue
				var a: Dictionary=frame.actors[frame.focus]
				var distance: float=(a.position as Vector3).distance_to(start_p)+(frame.camera.eye as Vector3).distance_to(start_eye)
				if distance>best_distance:
					best_distance=distance
					best=frame
			if best.is_empty(): quit(2); return
			game.last_frame=best
			game._present(best)
			await process_frame
			await RenderingServer.frame_post_draw
			var img:=root.get_texture().get_image()
			var file := "%s-path-%d.jpg"%[level,path_index+1]
			if img.save_jpg(output.path_join(file),.92)!=OK: quit(3); return
			records.append({"id":level,"image":file,"tick":best.tick,"pad":BUTTONS[path_index],"eye":str(best.camera.eye),"look":str(best.camera.look),"position":str(best.actors[best.focus].position),"displacement":best_distance,"fade":best.get("fade_dark")})
			print("alternate ",file," ",best.tick," ",best_distance)
	var f:=FileAccess.open(output.path_join("angles.json"),FileAccess.WRITE)
	f.store_string(JSON.stringify(records,"  "))
	f.close()
	game.free()
	await process_frame
	quit()
