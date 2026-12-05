extends SceneTree
## Look at each native perimeter from a nearby supported camera where one is available.
## The camera never changes game state. A separate input survey covers authored player views.
const Viewer := preload("res://remaster/viewer/location_viewer.tscn")

func _initialize() -> void:
	run.call_deferred()

func hit(space: PhysicsDirectSpaceState3D, a: Vector3,b: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a,b)
	q.hit_back_faces = true
	return space.intersect_ray(q)

func location(camera_space: PhysicsDirectSpaceState3D, center: Vector3, radius: float, toward: Vector3) -> Dictionary:
	var angle := atan2(toward.z-center.z,toward.x-center.x)
	var best := {"score":-INF}
	for i in [0,1,-1,2,-2,3,-3,4]:
		var heading := angle+float(i)*TAU/8
		var foot := center+Vector3(cos(heading),0.0,sin(heading))*radius
		var floor_hit := hit(camera_space,foot+Vector3.UP*0.88,foot+Vector3.DOWN*1.45)
		var standing := not floor_hit.is_empty() and absf(floor_hit.normal.y) > 0.56
		var eye: Vector3 = (floor_hit.position if standing else foot)+Vector3.UP*clampf(radius*.36,.72,1.25)
		var sight := hit(camera_space,eye,center+Vector3.UP*.12)
		var clear := sight.is_empty() or (sight.position as Vector3).distance_to(center)<.32
		var score := (2.0 if clear else 0.0)+(1.0 if standing else 0.0)-absf(float(i))*.015
		if score > float(best.score):best={"score":score,"eye":eye,"supported":standing,"clear":clear}
		if clear and standing: break
	return best

func run() -> void:
	var out := OS.get_environment("TB_SURFACE_OUT")
	var source := OS.get_environment("TB_EDGES_JSON")
	if source.is_empty():
		source = get_script().resource_path.get_base_dir().path_join("fixtures/native-edges.json")
	var scan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(source))
	root.size=Vector2i(960,540)
	var viewer=Viewer.instantiate()
	root.add_child(viewer)
	viewer._interface.hide()
	var rows := []
	var expected := 0
	var requested := OS.get_environment("TB_EDGE_LEVELS").split(",",false)
	var report_path := out.path_join("views.json")
	if not requested.is_empty() and FileAccess.file_exists(report_path):
		var previous: Array = JSON.parse_string(FileAccess.get_file_as_string(report_path))
		for record: Dictionary in previous:
			if not requested.has(str(record.location)): rows.append(record)
	for lv: String in scan:
		var loops: Array = scan[lv].horizontal_closed_open_edges
		expected += loops.size()
		if loops.is_empty() or (not requested.is_empty() and not requested.has(lv)): continue
		if not viewer.load_location(lv): quit(1); return
		var game = viewer._game
		if game.last_frame.get("level", "") != lv: quit(4); return
		var cam: Camera3D=game._camera
		var source_eye := cam.position
		if not game.remaster_views._camera_space.is_valid():
			game.remaster_views._build_camera_space()
		await physics_frame
		var space := PhysicsServer3D.space_get_direct_state(game.remaster_views._camera_space)
		if space==null: quit(2); return
		for i in loops.size():
			var row: Dictionary=loops[i]
			var pt: Array=row.center
			var center:=Vector3(pt[0],pt[1],pt[2])
			var radius:=clampf(maxf(row.size[0],row.size[1])*0.87+0.77,1.25,5.5)
			var pose:=location(space,center,radius,source_eye)
			viewer._viewer_room=game.room_visibility.room_at(center+Vector3.UP*.1,-1)
			cam.position=pose.eye
			cam.look_at(center+Vector3.UP*.065)
			viewer._update_camera_view()
			await process_frame
			await RenderingServer.frame_post_draw
			var file:="%s-%03d.jpg"%[lv,i]
			var img:=root.get_texture().get_image()
			img.resize(640,360,Image.INTERPOLATE_BILINEAR)
			if img.save_jpg(out.path_join(file),.89)!=OK: quit(3); return
			rows.append({"location":lv,"index":i,"file":file,"point":pt,"eye":str(cam.position),"supported":pose.supported,"clear_terrain_sightline":pose.clear,"zone":viewer._viewer_room})
		print("Perimeter views ",lv," ",loops.size())
	rows.sort_custom(func(a: Dictionary,b: Dictionary) -> bool:
		return a.index < b.index if a.location == b.location else a.location < b.location)
	var report:=FileAccess.open(report_path,FileAccess.WRITE)
	report.store_string(JSON.stringify(rows))
	report.close()
	viewer.free()
	await process_frame
	quit(0 if rows.size()==expected and expected>0 and scan.size()==58 else 1)
