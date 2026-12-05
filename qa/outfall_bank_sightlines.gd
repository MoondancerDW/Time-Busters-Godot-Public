extends SceneTree
## Native cinematic poses plus both mouths of the shared greenery/outfall mesh
## in the location viewer. The camera rays also verify a real recessed throat.
const SOURCE_KEY := "64x16-a9f10214259926dd9ed1c0ed"
const LEVELS := ["CCINTRO","GRANNY","CCERACUT","CCEND"]
const TICKS := [48,86]
var out: String
var records := []
var failures := []
func _initialize() -> void: run.call_deferred()

func save_frame(label: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	if root.get_texture().get_image().save_jpg(out.path_join(label+".jpg"),.95)!=OK:
		failures.append(label)

func nearest(mesh: ArrayMesh, eye: Vector3, end: Vector3) -> float:
	var closest := INF
	var faces := mesh.get_faces()
	for i in range(0,faces.size(),3):
		var hit = Geometry3D.segment_intersects_triangle(eye,end,faces[i],faces[i+1],faces[i+2])
		if hit!=null: closest=minf(closest,eye.distance_to(hit))
	return closest

func run() -> void:
	out=OS.get_environment("TB_PLAYER_VIEW")
	if out.is_empty(): quit(2); return
	root.size=Vector2i(1920,1080)
	root.content_scale_size=Vector2i.ZERO
	var viewer=preload("res://remaster/viewer/location_viewer.tscn").instantiate()
	root.add_child(viewer)
	viewer._interface.hide()
	while viewer.loading_location: await process_frame
	var game=viewer._game
	game.remaster_preferences.set_preferences({"remaster_enabled":true,"lighting_enabled":true,"water_enabled":true,"high_resolution_textures":true,"show_performance":false})
	for level: String in LEVELS:
		if not viewer.load_location(level): quit(3); return
		var mouths := 0
		# The finale opens on another set. Inspect its parked exterior explicitly.
		if level=="CCEND": viewer._all_zones.button_pressed=true
		for facade: MeshInstance3D in game._facade_instances:
			var slot: int=facade.material_override.get_meta("native_texture_slot",-1)
			if game._texture_enhancement.key_for(slot)!=SOURCE_KEY: continue
			var flat: ArrayMesh=facade.get_meta("flat_facade")
			var arrays:=flat.surface_get_arrays(0)
			var verts: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
			var ids: PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
			for start in range(0,ids.size(),6):
				var mouth_ids := {}
				for j in 6: mouth_ids[ids[start+j]]=true
				if mouth_ids.size()!=4: failures.append(level+" native topology"); continue
				var center:=Vector3.ZERO
				for id: int in mouth_ids: center+=verts[id]*.25
				var outward:=-(verts[ids[start+1]]-verts[ids[start]]).cross(verts[ids[start+2]]-verts[ids[start]]).normalized()
				outward.y=0
				outward=outward.normalized()
				var side:=outward.cross(Vector3.UP)
				center.y-=.045
				mouths+=1
				for pose: String in ["front","oblique"]:
					var eye:=center+outward*.68+Vector3.UP*.30
					if pose=="oblique": eye+=side*.46
					var end:=center+eye.direction_to(center)*1.2
					var deep:=nearest(facade.get_meta("recessed_facade"),eye,end)-nearest(flat,eye,end)
					var label:="%s-%d-%s"%[level,mouths,pose]
					var cam: Camera3D=game._camera
					cam.position=eye
					cam.look_at(center)
					viewer._update_camera_view()
					if not facade.is_visible_in_tree() or not is_finite(deep) or deep<.035 or deep>1.1: failures.append(label+" cavity/visibility")
					records.append({"key":label,"eye":str(eye),"target":str(center),"throat_metres":deep})
					await save_frame(label)
		if mouths!=2: failures.append(level+" mouth count "+str(mouths))
		if level=="GRANNY":
			var front: Camera3D=game._camera
			front.position=Vector3(13.701,2.323,-7.383)
			front.look_at(Vector3(13.226,2.202,-8.478001))
			viewer._update_camera_view()
			await save_frame("GRANNY-t086-matching-angle")
	viewer.free()
	await process_frame
	var game_mode=preload("res://reference/main.tscn").instantiate()
	game_mode.auto_start=false
	game_mode.automatic_simulation=false
	game_mode.native_audio_enabled=false
	root.add_child(game_mode)
	game_mode.set_host_panel_visible(false)
	game_mode._panel_toggle.hide()
	game_mode._hud.self_modulate.a=0
	game_mode._status.self_modulate.a=0
	if not game_mode.start_level("CCINTRO","RU"): quit(4); return
	for tick in range(1,87):
		var frame: Dictionary=game_mode.bridge.step(0,0)
		if tick not in TICKS: continue
		if frame.get("tick")!=tick or frame.get("level")!="CCINTRO": failures.append("Native frame "+str(tick))
		game_mode.last_frame=frame
		for mode in ["classic","after"]:
			game_mode.remaster_preferences.set_preferences({"remaster_enabled":mode=="after"})
			game_mode._present(frame)
			await save_frame("CCINTRO-t%03d-%s"%[tick,mode])
		records.append({"key":"CCINTRO-player","tick":tick,"eye":str(frame.camera.eye),"target":str(frame.camera.look)})
	var f:=FileAccess.open(out.path_join("sightlines.json"),FileAccess.WRITE)
	f.store_string(JSON.stringify({"checks":records,"failures":failures},"  "))
	f.close()
	print("Outfall checks: ",records.size()," failures ",failures)
	game_mode.free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
