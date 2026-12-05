extends SceneTree
## Run twice in separate processes with TB_DETAIL_CLASSIC=1 or 0.
## Compare tick hashes; both passes also check the bridge's read-only display switch in place.
const FAMILY := {"ARCA01":[53,87,88,89,90,91,92],"ARR01":[20,21,22,23,72,113],"ARBOSS01":[207,208,209,210,211]}
func _initialize() -> void: run.call_deferred()

func _faces(actor: Dictionary) -> int:
	var result := 0
	for mesh: Dictionary in actor.meshes: result += mesh.indices.size()/3
	return result

func _state(frame: Dictionary) -> Array:
	var out := [frame.tick,frame.camera,frame.focus,frame.get("game_data",{})]
	for actor: Dictionary in frame.actors:
		out.append([actor.uid,actor.raw_position,actor.state,actor.active,actor.anim,actor.anim_frame])
	return out

func run() -> void:
	var enabled := OS.get_environment("TB_DETAIL_CLASSIC") != "1"
	var game = preload("res://reference/main.tscn").instantiate()
	game.auto_start=false
	game.automatic_simulation=false
	game.native_audio_enabled=false
	root.add_child(game)
	var report := {}
	var passed := true
	for level: String in FAMILY:
		if not game.start_level(level,"RU"): quit(1);return
		game.bridge.set_high_detail_actors(enabled)
		var corrected := {}
		var matched := true
		var seen: Dictionary = {}
		var digest := HashingContext.new()
		digest.start(HashingContext.HASH_SHA256)
		for tick in range(121):
			var buttons := 0x1000 if tick in range(20,68) else (0x40 if tick%24==1 else 0)
			game.advance_frame(buttons,0)
			var normal: Dictionary = game.bridge.get_frame()
			var states := _state(normal)
			digest.update(var_to_bytes(states))
			if tick%15==0:
				game.bridge.set_high_detail_actors(not enabled)
				var alternate: Dictionary = game.bridge.get_frame()
				matched = matched and states == _state(alternate)
				var review: Dictionary = game.bridge.get_review_frame()
				for actor: Dictionary in review.actors:
					if actor.uid in FAMILY[level] and not actor.meshes.is_empty():
						var count := _faces(actor)
						seen[actor.uid]=maxi(int(seen.get(actor.uid,0)),count)
						matched = matched and actor.presented_lod==0
				var high: Dictionary=normal if enabled else alternate
				var low: Dictionary=alternate if enabled else normal
				for i in high.actors.size():
					var a: Dictionary=high.actors[i]
					if a.uid in FAMILY[level] and _faces(a)>_faces(low.actors[i]):
						corrected[a.uid]=[_faces(low.actors[i]),_faces(a)]
				game.bridge.set_high_detail_actors(enabled)
		var family_ok: bool = seen.size()==FAMILY[level].size() and seen.values().all(func(n):return n>=300)
		report[level]={"same_tick_on_toggle":matched,"native_trace":digest.finish().hex_encode(),"steps":121,"reviewed":seen,"gameplay_upgrades":corrected}
		passed=passed and family_ok and matched
	var file:=FileAccess.open(OS.get_environment("TB_SURFACE_OUT").path_join("gameplay.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"  "))
	file.close()
	game.free()
	quit(0 if passed else 1)
