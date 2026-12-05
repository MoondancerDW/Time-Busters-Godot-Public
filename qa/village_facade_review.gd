extends SceneTree
## Survey all native house-door and lamplit-window triangles, including shared scenes and both banks.
const Viewer := preload("res://remaster/viewer/location_viewer.tscn")
const Lamp := preload("res://remaster/visuals/palace_window_light.gd")
const DOOR := "96x48-1b1608757e37b823006f3301"
const LEVELS := ["VICA01","VICASG05","CCVIIN01","ARCA01","ARCASG04","ARQ01","ARR01"]
var out := OS.get_environment("TB_SURFACE_OUT")
var failures: Array[String] = []
var report := {}
var game
var viewer
var selected := {}
var display := DisplayServer.get_name()!="headless"
var shots := {"VICA01":[0,2],"VICASG05":[0],"CCVIIN01":[0],"ARCA01":[0,1,2]}

func _initialize(): run.call_deferred()

func surfaces(key: String, sample: Vector2) -> Dictionary:
	var count:=0
	var points := {}
	for batch: Dictionary in game.scene_info.static_meshes:
		if game._texture_enhancement.key_for(batch.texture)!=key:
			continue
		for i in range(0,batch.indices.size(),3):
			count+=1
			var j:int=batch.indices[i]
			var k:int=batch.indices[i+1]
			var h:int=batch.indices[i+2]
			var uv:Vector2=batch.uvs[j]
			var edge1:Vector2=batch.uvs[k]-uv
			var edge2:Vector2=batch.uvs[h]-uv
			var div:=edge1.cross(edge2)
			if absf(div)<.00001:continue
			var u:float=(sample-uv).cross(edge2)/div
			var v:float=edge1.cross(sample-uv)/div
			if minf(u,v)<-.00001 or u+v>1.00001:continue
			var a:Vector3=batch.vertices[j]
			var ab:Vector3=batch.vertices[k]-a
			var ac:Vector3=batch.vertices[h]-a
			var pt:=a+u*ab+v*ac
			var outward:=ac.cross(ab).normalized()
			if absf(outward.y)>.85:continue
			points[pt.snapped(Vector3.ONE*.05)]={"p":pt,"n":outward,"zone":batch.zone}
	return {"triangles":count,"points":points.values()}

func ray(mesh:ArrayMesh,start: Vector3,finish:Vector3)->float:
	var near:=INF
	var faces:=mesh.get_faces()
	for i in range(0,faces.size(),3):
		var p=Geometry3D.segment_intersects_triangle(start,finish,faces[i],faces[i+1],faces[i+2])
		if p!=null:near=minf(start.distance_to(p),near)
	return near

func capture(key: String, level: String, bases:Array) -> void:
	for shot: Dictionary in bases:
		var n:Vector3=shot.n
		var p:Vector3=shot.p
		var normal:=Vector3(n.x,0,n.z).normalized()
		var cross_dir:=Vector3.UP.cross(normal)
		var d:float=shot.get("range",.95 if key==DOOR else 1.45)
		var align:float=shot.get("oblique",0)
		var eye:Vector3=shot.get("eye",p+d*normal+d*align*cross_dir+Vector3.UP*d*.10)
		game._camera.global_position=eye
		game._camera.look_at(p)
		viewer._sync_angles()
		viewer._update_camera_view()
		viewer._set_native_overlay(false)
		for enabled in [false,true]:
			game.remaster_preferences.set_preferences({"remaster_enabled":enabled})
			game._hud.hide()
			game._native_overlay.hide()
			game._native_hud_sprites.hide()
			game._fade.hide()
			game._status.hide()
			game._panel_toggle.hide()
			await process_frame
			await RenderingServer.frame_post_draw
			var pic:=root.get_texture().get_image()
			var name: String=level+"-"+shot.id+("-after.jpg" if enabled else "-before.jpg")
			if pic.save_jpg(out.path_join(name),.95)!=OK:failures.append("capture "+name)

func run():
	root.size=Vector2i(1440,900)
	root.content_scale_size=Vector2i.ZERO
	viewer=Viewer.instantiate()
	root.add_child(viewer)
	viewer.set_process(false)
	viewer._interface.hide()
	game=viewer._game
	for level in LEVELS:
		var key:String=DOOR if level in ["VICA01","VICASG05","CCVIIN01"] else Lamp.TEXTURE_KEY
		var sample:=Vector2(.495,.786) if key==DOOR else Vector2(.510,.675)
		for lang in ["RU","EN"]:
			if display and lang=="EN":continue
			if display:
				if not viewer.load_location(level):quit(3);return
			elif not game.start_level(level,lang):quit(3);return
			game.remaster_preferences.set_preferences({"remaster_enabled":true})
			var hits:=surfaces(key,sample)
			var inspect:Array=hits.points
			var mats:Array[StandardMaterial3D]=[]
			var faces:Array[MeshInstance3D]=[]
			for part:MeshInstance3D in game._facade_instances:
				var mat:StandardMaterial3D=part.material_override
				if game._texture_enhancement.key_for(mat.get_meta("native_texture_slot",-1))==key:
					mats.append(mat)
					faces.append(part)
			var depths:=[]
			for loc:Dictionary in inspect:
				var p:Vector3=loc.p
				var n:Vector3=loc.n
				var start:=p+n*.13
				var end:=p-n*.32
				var stock:=INF
				var painted:=INF
				for f:MeshInstance3D in faces:
					stock=minf(stock,ray(f.get_meta("flat_facade"),start,end))
					painted=minf(painted,ray(f.get_meta("recessed_facade"),start,end))
				var delta:=painted-stock
				depths.append(snappedf(delta,.001) if is_finite(delta) else -99.0)
				if not is_finite(delta) or delta<.02:
					failures.append(level+"/"+lang+" no depth "+str(p))
			var lit:=0
			for m in mats:
				if m.emission_enabled and m.emission_texture!=null:lit+=1
			if key==Lamp.TEXTURE_KEY and lit!=mats.size():
				failures.append(level+"/"+lang+" missing emission")
			game.remaster_preferences.set_preferences({"remaster_enabled":false})
			for m in mats:
				if m.emission_enabled:failures.append(level+"/"+lang+" lights while disabled")
			for f in faces:
				if f.mesh!=f.get_meta("flat_facade"):failures.append(level+"/"+lang+" original mesh while disabled")
			var img_size:=Vector2.ZERO
			game.remaster_preferences.set_preferences({"remaster_enabled":true})
			if not mats.is_empty():img_size=mats[0].albedo_texture.get_size()
			if inspect.is_empty() or faces.is_empty():failures.append(level+"/"+lang+" no mapped arch")
			var site_rows:=[]
			for p:Dictionary in inspect:
				site_rows.append({"p":Array([p.p.x,p.p.y,p.p.z]),"n":Array([p.n.x,p.n.y,p.n.z]),"zone":p.zone})
			report[level+"/"+lang]={"source_triangles":hits.triangles,"sites":site_rows,"depths":depths,"batches":faces.size(),"emission_batches":lit,"texture":str(img_size)}
			if display and not inspect.is_empty() and level in ["ARCA01","VICA01","VICASG05","CCVIIN01"]:
				var which: Array=shots.get(level,[0])
				var angles:=[]
				for idx in which:
					if int(idx)>=inspect.size():continue
					for oblique in [false,true]:
						var at:Dictionary=inspect[int(idx)].duplicate()
						at.id="%d-%s"%[int(idx),"angle" if oblique else "front"]
						at.oblique=.61 if oblique else 0
						angles.append(at)
				await capture(key,level,angles)
	var file:=FileAccess.open(out.path_join("facades.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify({"banks":report,"errors":failures},"  "))
	print("Door / light banks ",report.size()," errors ",failures)
	viewer.free()
	quit(0 if failures.is_empty() else 1)
