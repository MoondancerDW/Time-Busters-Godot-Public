extends SceneTree
## Fixed native-world views of the crossing, village bank and pyramid clearing.
const VIEWS := {
	"AZQ01":{
		"crossing":[Vector3(8.4,1.15,-10.4),Vector3(8.9,.75,-15.0)],
		"village":[Vector3(9.5,1.0,1.0),Vector3(10.3,.73,5.7)],
		"high-bank":[Vector3(1.1,2.12,-7.8),Vector3(3.85,1.95,-11.5)]},
	"AZQ02":{
		"approach":[Vector3(2.05,1.60,-6.86),Vector3(-2.7,.92,-10.70)],
		"clearing":[Vector3(7.0,1.62,-3.85),Vector3(10.30,.97,-6.5)]},
}
func _initialize() -> void: run.call_deferred()

func run() -> void:
	var out := OS.get_environment("TB_SURFACE_OUT")
	var viewer = preload("res://remaster/viewer/location_viewer.tscn").instantiate()
	root.add_child(viewer)
	viewer._interface.hide()
	viewer.set_process(false)
	var report: Dictionary = {}
	var valid := true
	for lv:String in VIEWS:
		if not viewer.load_location(lv): quit(1);return
		var g=viewer._game
		var stats: Dictionary = g.remaster_scenery.statistics().get("baboon_village",{})
		var expected := [19,4] if lv=="AZQ01" else [9,1]
		valid = valid and stats.get("palms",0)==expected[0] and stats.get("huts",0)==expected[1]
		if lv == "AZQ01":
			# Original VM switches to this fixed speaking camera on the idol terrace.
			# Leave both the near plane and the silhouette above the speaker's head clear.
			var eye := Vector2(11.979,-13.950)
			var look := Vector2(12.193,-15.130)
			var direction := (look-eye).normalized()
			var clear := true
			var sites: Array=preload("res://remaster/visuals/baboon_sites.json").data[lv]
			for site: Array in sites:
				if site[1]!="palm":continue
				var root_xz:=Vector2(site[2],site[4])
				var along:=clampf((root_xz-eye).dot(direction),-.45,2.35)
				if root_xz.distance_to(eye+direction*along)<.68 and float(site[3])<1.1 and float(site[3])+float(site[6])>.65:clear=false
			stats["monkey_dialogue_clear"]=clear
			valid=valid and clear
		report[lv] = stats
		var cam:Camera3D=g._camera
		g._native_overlay.hide();g._native_hud_sprites.hide();g._panel_toggle.hide();g._hud.hide();g._status.hide();g._fade.hide()
		var wide := Vector3(8,0,-4) if lv=="AZQ01" else Vector3(4,0,-4)
		if DisplayServer.get_name()=="headless":continue
		var views:Dictionary=VIEWS[lv].duplicate()
		views["overview"] = [wide+Vector3(0,41,.035),wide]
		for key:String in views:
			var shot:Array=views[key]
			cam.global_position=shot[0]
			cam.look_at(shot[1])
			viewer._update_camera_view()
			await process_frame
			await RenderingServer.frame_post_draw
			if root.get_texture().get_image().save_jpg(out.path_join(lv+"-"+key+".jpg"),.92)!=OK:
				quit(1);return
	var file := FileAccess.open(out.path_join("placement.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"  "))
	file.close()
	viewer.free()
	quit(0 if valid else 1)
