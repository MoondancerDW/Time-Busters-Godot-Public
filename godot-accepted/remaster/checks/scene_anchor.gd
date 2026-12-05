extends SceneTree
const S := preload("res://reference/main.tscn")

func _initialize() -> void:
	call_deferred("scan")

func scan() -> void:
	var g := S.instantiate()
	g.auto_start = false
	g.automatic_simulation = false
	g.native_audio_enabled = false
	root.add_child(g)
	g.start_level("TRCA02", "RU")
	for i in range(150):
		if i % 18 == 0:
			g.request_speech_skip()
		g.advance_frame(0x40 if i % 18 == 7 else 0, 0)
		if i in [20, 44, 90, 149]:
			var zones: PackedInt32Array = g.last_frame.get("world_draw_zones", PackedInt32Array())
			print("FRAME ", i, " ",g.last_frame.get("camera")," zones ",zones)
			var poses: Array = g.last_frame.get("actors", [])
			for n in range(mini(poses.size(),2)):
				print("PLAYER ", n, " ",poses[n].get("position")," ",poses[n].get("visible"))
		if i % 30 == 0:
			await process_frame
	for child: MeshInstance3D in g._world.get_children():
		print("MESH ", child.get_aabb())
	quit()

