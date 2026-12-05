extends SceneTree
## Compare native and remaster geometry through the reference game's normal actor
## presentation path. The mirrored pane is sampled on both sides of both seams.
const LEVELS := ["TRCA01","TRCA02","TRCASG01","TRQ01","TRQ02","TRR01","TRBOSS01","TRBOSS02","CCTRIN01","CCTRBO02"]
const EYE_PAIRS := {"TRCA01":72,"TRQ02":45,"TRR01":43,"CCTRIN01":12}
const STATIC_BATCHES := {"TRCA01":6,"TRCA02":2,"TRQ01":1,"TRQ02":8,"TRR01":8,"TRBOSS01":3,"CCTRIN01":2,"CCTRBO02":1}
var failures := []
func _initialize(): run.call_deferred()
func hit(mesh: ArrayMesh,start: Vector3,finish: Vector3)->float:
	var faces := mesh.get_faces()
	var closest := INF
	for i in range(0,faces.size(),3):
		var p=Geometry3D.segment_intersects_triangle(start,finish,faces[i],faces[i+1],faces[i+2])
		if p != null: closest=minf(closest,start.distance_to(p))
	return closest
func run():
	var game=preload("res://reference/main.tscn").instantiate()
	game.auto_start=false;game.automatic_simulation=false
	root.add_child(game)
	var banks:Dictionary={}
	for language in ["RU","EN"]:
		for level: String in LEVELS:
			var id=level+"/"+language
			if not game.start_level(level,language): failures.append(id+" load");continue
			var review:Dictionary=game.bridge.get_review_frame()
			game._present(review)
			var static_uses={}
			for i in game.scene_info.static_meshes.size():
				var part:Dictionary=game.scene_info.static_meshes[i]
				var key:String=game._texture_enhancement.key_for(part.texture)
				if not game._facade_builder.profiles.has(key):continue
				var wall:MeshInstance3D=game._world.get_child(i)
				if wall.has_meta("recessed_facade"):
					static_uses[key]=int(static_uses.get(key,0))+1
			var count := 0
			for total: int in static_uses.values(): count+=total
			if count!=int(STATIC_BATCHES.get(level,0)): failures.append(id+" static batches "+str(count))
			var eye_pairs:int=game.remaster_window_eyes.pairs.size()
			if eye_pairs!=int(EYE_PAIRS.get(level,0)): failures.append(id+" native eyes "+str(eye_pairs))
			var adaptive:Array[MeshInstance3D]=[]
			var actor_keys={}
			for actor:Dictionary in review.actors:
				var node:Node3D=game._actor_nodes[int(actor.uid)]
				for i in actor.meshes.size():
					var key:String=game._texture_enhancement.key_for(actor.meshes[i].texture)
					if not game._facade_builder.handles_actor(key):continue
					var part=node.get_child(i)
					if not part.has_meta("recessed_facade"):failures.append(id+" actor missing "+key);continue
					if part.get_meta("flat_facade").get_faces().size()>=part.get_meta("recessed_facade").get_faces().size(): failures.append(id+" no relief "+key)
					adaptive.append(part)
					actor_keys[key]=int(actor_keys.get(key,0))+1
			for enabled in [false,true]:
				game.remaster_preferences.set_preferences({"remaster_enabled":enabled})
				for part in adaptive:
					if part.mesh!=part.get_meta("recessed_facade" if enabled else "flat_facade"):failures.append(id+" switch")
			var depths=[]
			if level=="TRCA01":
				for dx in [-.05,.05]:
					for dy in [-.013,.013]:
						var eye:=Vector3(-4.0+dx,4.15+dy,-3.50)
						var finish:=eye+Vector3.FORWARD*1.5
						var f:=INF;var m:=INF
						for part in adaptive:
							f=minf(f,hit(part.get_meta("flat_facade"),eye,finish))
							m=minf(m,hit(part.get_meta("recessed_facade"),eye,finish))
						if not is_finite(m-f) or m-f<.145 or m-f>.23:failures.append(id+" glass seam "+str([dx,dy,m-f]))
						else:depths.append(m-f)
				if adaptive.size()!=12:failures.append(id+" coloured window batches "+str(adaptive.size()))
			if level in ["TRBOSS02","CCTRBO02"] and adaptive.size()!=(8 if level=="TRBOSS02" else 4):
				failures.append(id+" portrait batches "+str(adaptive.size()))
			if level=="TRBOSS02":
				# A destroyed actor can later reuse its native ID and unchanged source
				# geometry. Restoration must rebuild the moulding on the new instance.
				var reduced:Dictionary=review.duplicate()
				var remaining:Array=review.actors.duplicate()
				var removed:Dictionary={}
				for actor:Dictionary in review.actors:
					if int(actor.source_id)==228:
						removed=actor;remaining.erase(actor);break
				if removed.is_empty(): failures.append(id+" missing original stained glass")
				else:
					reduced.actors=remaining
					game._present(reduced)
					if game._actor_nodes.has(int(removed.uid)): failures.append(id+" vanished pane retained")
					game._present(review)
					var restored:Node3D=game._actor_nodes[int(removed.uid)]
					for i in removed.meshes.size():
						var part:Dictionary=removed.meshes[i]
						var key:String=game._texture_enhancement.key_for(part.texture)
						if not game._facade_builder.handles_actor(key): continue
						if not restored.get_child(i).has_meta("recessed_facade"): failures.append(id+" recycled pane")
						var shard:=part.duplicate()
						shard.indices=part.indices.slice(0,3)
						if not game._facade_builder.build(shard,key).is_empty(): failures.append(id+" framed loose shard")
			banks[id]={"static_batches":static_uses,"actor_batches":actor_keys,"tower_seam_m":depths,"original_eye_pairs":eye_pairs}
	var path=OS.get_environment("TB_SURFACE_OUT").path_join("window-check.json")
	FileAccess.open(path,FileAccess.WRITE).store_string(JSON.stringify({"banks":banks,"failures":failures},"  "))
	print("Transylvania window banks ",banks.size()," failures ",failures)
	game.free();await process_frame
	quit(0 if failures.is_empty() else 1)
