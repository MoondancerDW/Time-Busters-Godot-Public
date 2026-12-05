extends SceneTree
## Inspect both authored meshes at the actual station, along their contact plane
## and from three views, separately from native interaction/state tests.
const Viewer := preload("res://remaster/viewer/location_viewer.tscn")
const Pose := preload("res://remaster/visuals/bench_seated_pose.gd")
const Seat := preload("res://remaster/visuals/granny_garden_seating.gd")
var game
var viewer
var out := OS.get_environment("TB_SURFACE_OUT")
var errors: Array[String] = []
var bounds := {}

func _initialize(): main.call_deferred()

func frame(path: String, eye: Vector3, focus: Vector3):
	if DisplayServer.get_name()=="headless":return
	var camera:Camera3D=game._camera
	camera.global_position=eye
	camera.look_at(focus)
	viewer._update_camera_view()
	game._hud.hide()
	game._native_overlay.hide()
	game._native_hud_sprites.hide()
	game._panel_toggle.hide()
	game._fade.hide()
	game._status.hide()
	await process_frame
	await RenderingServer.frame_post_draw
	if root.get_texture().get_image().save_jpg(out.path_join(path+".jpg"),.95)!=OK:
		errors.append("Frame save failed")

func placed(station: Node3D, f: Dictionary,role:int) -> Dictionary:
	var top := station.to_global(Seat.seat_anchor(role))
	var a := Pose.apply(f.actors[role],top,station.global_basis.z,role)
	if not a.visible or a.meshes==f.actors[role].meshes:
		errors.append("Pose invisible or unchanged")
	var minimum:=Vector3(INF,INF,INF)
	var maximum:=-minimum
	var unique: Dictionary = {}
	var penetrating := {}
	for j in a.meshes.size():
		for v:Vector3 in a.meshes[j].vertices:
			var p:= station.to_local(v) - Seat.BENCH
			minimum=minimum.min(p)
			maximum=maximum.max(p)
			if p.y>Seat.SEAT_HEIGHT-.034 and p.y<Seat.SEAT_HEIGHT-.004 and absf(p.z)<.081 and absf(p.x)<.268:
				penetrating[j]=true
			unique[p]=true
	bounds[role]={"min":str(minimum),"max":str(maximum),"surfaces":a.meshes.size(),"vertices":unique.size(),"potential_plank_intersections":penetrating.keys()}
	if not penetrating.is_empty():
		errors.append("Visible limb intersects the solid front slats "+str(role)+" "+str(penetrating.keys()))
	if minimum.y < -.02 or maximum.y < Seat.SEAT_HEIGHT+.13 or unique.size()<100:
		errors.append("Invalid extent for "+str(role))
	return a

func main():
	root.size=Vector2i(1440,900)
	root.content_scale_size=Vector2i.ZERO
	viewer=Viewer.instantiate()
	root.add_child(viewer)
	viewer._interface.hide()
	viewer.set_process(false)
	if not viewer.load_location("GRANNY"):
		quit(1);return
	game=viewer._game
	var station:Node3D
	for node:MeshInstance3D in game.remaster_scenery._stations:
		if node.get_meta("trade","")=="cottage_seating":
			station=node
			break
	if station==null:
		quit(1);return
	# Capture the furniture by itself with exactly the former distribution camera.
	await frame("scaled-bench",Vector3(19.82,2.91,-10.24),Vector3(19.11,2.41,-8.44))
	var f:Dictionary=game.last_frame.duplicate()
	f.actors=game.last_frame.actors.duplicate()
	for role in 2:
		f.actors[role]=placed(station,f,role)
	game._present(f)
	var focus:=Seat.BENCH+Vector3(0,.21,-.01)
	for side in [["front",Vector3(.10,.32,.79)],["oblique",Vector3(-.48,.33,.68)],["side",Vector3(.65,.28,.29)]]:
		await frame(side[0],station.to_global(Seat.BENCH+side[1]),station.to_global(focus))
	print("Chair-space bounds ",bounds,", errors ",errors)
	var report:=FileAccess.open(out.path_join("pose.json"),FileAccess.WRITE)
	report.store_string(JSON.stringify({"actors":bounds, "errors":errors},"  "))
	viewer.free()
	quit(0 if errors.is_empty() else 1)
