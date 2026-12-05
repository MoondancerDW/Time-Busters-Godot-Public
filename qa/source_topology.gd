extends SceneTree
const ASSETS := preload("res://reference/asset_layout.gd")
const VIEWER := preload("res://remaster/viewer/location_viewer.gd")
var issues := []
func _initialize() -> void: run.call_deferred()

func borders(meshes: Array) -> Array:
	var keys := {}
	var pos := PackedVector3Array()
	var edges := {}
	for mesh: Dictionary in meshes:
		var vertices: PackedVector3Array = mesh.vertices
		var dedup := PackedInt32Array()
		for vertex: Vector3 in vertices:
			var key := Vector3i((vertex*1000.0).round())
			if not keys.has(key):
				keys[key] = pos.size()
				pos.append(vertex)
			dedup.append(keys[key])
		var indices: PackedInt32Array = mesh.indices
		for j in range(0,indices.size(),3):
			for side in 3:
				var a := dedup[indices[j + side]]
				var b := dedup[indices[j + ((side+1)%3)]]
				if a==b: continue
				var edge := Vector2i(mini(a,b),maxi(a,b))
				edges[edge] = int(edges.get(edge,0))+1
	var adj := {}
	for e: Vector2i in edges:
		if edges[e]!=1: continue
		if not adj.has(e.x): adj[e.x]=[]
		if not adj.has(e.y): adj[e.y]=[]
		adj[e.x].append(e.y)
		adj[e.y].append(e.x)
	var visited := {}
	var out := []
	for origin: int in adj:
		if visited.has(origin):continue
		var pending := PackedInt32Array([origin])
		visited[origin]=true
		var i:=0
		var box := AABB(pos[origin],Vector3.ZERO)
		var closed:=true
		while i<pending.size():
			var at:=pending[i]
			i+=1
			closed=closed and adj[at].size()==2
			box=box.expand(pos[at])
			for to: int in adj[at]:
				if not visited.has(to):
					visited[to]=true
					pending.append(to)
		if closed and pending.size()>=4 and pending.size()<=32 and box.size.y < .04 and minf(box.size.x,box.size.z)>=.18 and maxf(box.size.x,box.size.z)<=4.1:
			out.append(box)
	return out

func coverage(center: Vector3, meshes: Array) -> float:
	var best: float = INF
	for m: Dictionary in meshes:
		var vs: PackedVector3Array = m.vertices
		var ix: PackedInt32Array = m.indices
		var box:=AABB(vs[0],Vector3.ZERO)
		for q: Vector3 in vs:box=box.expand(q)
		if center.x<box.position.x-.001 or center.x>box.end.x+.001 or center.z<box.position.z-.001 or center.z>box.end.z+.001:
			continue
		for i in range(0,ix.size(),3):
			var point: Variant=Geometry3D.ray_intersects_triangle(center+Vector3.UP*2.0,Vector3.DOWN,vs[ix[i]],vs[ix[i+1]],vs[ix[i+2]])
			if point!=null:
				var gap: float=absf(center.y-point.y)
				best=minf(best,gap)
	return best

func run() -> void:
	var ext = load("res://native/tb_reference.gdextension")
	var b: Object = ClassDB.instantiate("TbReferenceBridge")
	b.call("set_audio_output_enabled",false)
	var folder:=ASSETS.default_data_root()
	var catalog:={}
	for file: String in DirAccess.open(folder.path_join("BZE")).get_files():
		if file.get_extension().to_lower()!="bzr": continue
		var level:=file.get_basename().to_upper()
		var opened: Dictionary=b.call("load_level",folder,level,"RU")
		if not opened.ok: issues.append(level);continue
		b.call("set_session_enabled",false)
		var frame:Dictionary=b.call("get_frame")
		var wait_for_play := level=="AZCASG05"
		var warmup := int(VIEWER.PREVIEW_TICKS.get(level,44))
		for tick in range(maxi(190 if wait_for_play else warmup,warmup)):
			var dialogue:=level in ["GRANNY","TRCA02"]
			if dialogue and tick%18==0: b.call("skip_speech")
			var stepped: Dictionary=b.call("step",0x40 if (dialogue and tick%18==7) or (wait_for_play and tick%20==12) else 0,0)
			if not stepped.get("ok",false) or stepped.level!=level: break
			frame=stepped
			if frame.get("restart",false) or (wait_for_play and tick>=warmup and frame.game_data[0x9f]==0):break
		var scene: Dictionary=b.call("get_scene")
		var review: Dictionary=b.call("get_review_frame")
		if scene.level!=level or review.level!=level: issues.append("BZR identity mismatch "+level);continue
		var meshes:Array=scene.static_meshes.duplicate()
		var actors:Array=review.actors
		var actors_with_mesh:=0
		var actor_batches:=0
		var all: Array = scene.sky_meshes.duplicate()
		all.append_array(meshes)
		for actor: Dictionary in actors:
			actors_with_mesh+=int(not actor.meshes.is_empty())
			actor_batches+=actor.meshes.size()
			all.append_array(actor.meshes)
		var bad:=0
		var color_only:=0
		for mesh: Dictionary in all:
			var slot:=int(mesh.texture)
			if slot>=scene.textures.size() or (slot<0 and int(mesh.texture_anim)>=frame.texture_links.size()):
				bad+=1
			if slot<0 and int(mesh.texture_anim)<0: color_only+=1
		if bad: issues.append(level+" invalid texture references")
		var spots: Array=[]
		for box: AABB in borders(meshes):
			var c:=box.get_center()
			var closest: Dictionary={}
			var nearest:=INF
			for actor: Dictionary in actors:
				var dd:float=actor.position.distance_to(c)
				if dd<nearest:
					nearest=dd
					closest=actor
			var gap:=coverage(c,meshes)
			var actor_floor:=INF
			if nearest<2.5:
				for actor: Dictionary in actors:
					if actor.position.distance_to(c)>3.5 or actor.meshes.is_empty():continue
					actor_floor=minf(actor_floor,coverage(c,actor.meshes))
			spots.append({"center":[snappedf(c.x,.001),snappedf(c.y,.001),snappedf(c.z,.001)],"size":[box.size.x,box.size.z],"static_gap":gap if is_finite(gap) else null,"actor_gap":actor_floor if is_finite(actor_floor) else null,"near_id":closest.get("source_id",-1),"near_class":closest.get("native_behaviour",-1),"near_visible":closest.get("visible",false),"near_distance":nearest})
		catalog[level]={"tick":frame.tick,"actors":actors.size(),"actors_with_geometry":actors_with_mesh,"actor_material_batches":actor_batches,"world_sky_material_batches":scene.static_meshes.size()+scene.sky_meshes.size(),"invalid_texture_references":bad,"vertex_colored_batches":color_only,"horizontal_closed_open_edges":spots}
		await process_frame
	FileAccess.open(OS.get_environment("TB_PORTAL_OUT").path_join("coverage.json"),FileAccess.WRITE).store_string(JSON.stringify(catalog,"\t"))
	print("RESOURCES ",catalog.size()," ERRORS ",issues)
	quit(0 if issues.is_empty() and catalog.size()==58 else 1)
