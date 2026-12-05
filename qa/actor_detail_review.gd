extends SceneTree
## Inventory and render the native character models from the public free camera.
func _initialize() -> void: run.call_deferred()

func run() -> void:
	var viewer=preload("res://remaster/viewer/location_viewer.tscn").instantiate()
	root.add_child(viewer)
	viewer._interface.hide()
	viewer.set_process(false)
	var out:=OS.get_environment("TB_SURFACE_OUT")
	var targets:=OS.get_environment("TB_DETAIL_TARGETS").split(",",false)
	var all:Dictionary={}
	for item: Dictionary in viewer.locations:
		var level: String=item.id
		if OS.get_environment("TB_DETAIL_ALL")!="1" and level!="ARCA01":continue
		if not viewer.load_location(level): quit(1);return
		var g=viewer._game
		var f:Dictionary=g.bridge.get_review_frame()
		var entries: Array=[]
		for a:Dictionary in f.actors:
			if a.meshes.is_empty(): continue
			var count:=0
			var painted:=0
			var box:=AABB()
			var blend:Dictionary={}
			for m:Dictionary in a.meshes:
				blend[m.texture]=true
				count+=m.indices.size()/3
				if int(m.texture)>=0: painted+=m.indices.size()/3
				for v:Vector3 in m.vertices:
					if not box.has_surface() and box.size==Vector3.ZERO: box=AABB(v,Vector3.ONE*.00001)
					box=box.expand(v)
			entries.append({"uid":a.uid,"id":a.source_id,"chunk":a.source_chunk,"behavior":a.native_behaviour,"detail":a.get("presented_lod",-1),"native_lod":a.get("native_lod",-1),"state":a.state,"pos":Array([a.position.x,a.position.y,a.position.z]),"size":str(box.size),"faces":count,"painted":painted,"textures":blend.keys()})
			if level=="ARCA01" and targets.has(str(a.uid)) and DisplayServer.get_name()!="headless":
				var aim:=box.get_center()
				var cam:Camera3D=g._camera
				var offset := Vector3(.65,.22,1.)
				if OS.get_environment("TB_DETAIL_FRONT") == "1": offset = Vector3(-.65,.19,-1.)
				cam.global_position=aim+offset*maxf(box.size.y,box.size.x)*1.7
				cam.look_at(aim)
				viewer._update_camera_view()
				g._hud.hide(); g._status.hide(); g._panel_toggle.hide();g._native_hud_sprites.hide();g._native_overlay.hide()
				await process_frame
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_jpg(out.path_join(level+"-"+str(a.uid)+".jpg"),.94)
		all[level]=entries
	var report:=FileAccess.open(out.path_join("actors.json"),FileAccess.WRITE)
	report.store_string(JSON.stringify(all))
	report.close()
	viewer.free()
	quit()
