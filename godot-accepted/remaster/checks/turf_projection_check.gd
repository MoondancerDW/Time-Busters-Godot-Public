extends SceneTree
## Exercise the same static mesh, graphics settings, split view and mirror as the player.
const Game := preload("res://reference/main.tscn")
const Turf := preload("res://remaster/visuals/turf_projection.gd")
const Library := preload("res://remaster/visuals/texture_enhancement.gd")
var errors: Array[String] = []
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		errors.append(label)
		push_error(label)

func run() -> void:
	var game := Game.instantiate()
	game.auto_start = false
	game.automatic_simulation = false
	game.native_audio_enabled = false
	root.add_child(game)
	game.remaster_preferences.set_preferences({"remaster_enabled":true, "high_resolution_textures":true, "water_enabled":true})
	if not game.start_level("VICA01","RU") or game._turf_projection._sections.size() != 1:
		push_error("Expected one registered static turf section in Viking Village")
		quit(1)
		return
	var current: Dictionary = game._turf_projection._sections[0]
	var node: MeshInstance3D = current.instance
	var source: Dictionary = game.scene_info.static_meshes[node.get_index()]
	compare_corners(source,current.native,current.projected,840,854,"VICA01")
	check(node.mesh == current.projected,"restored bank activates projection")
	var neighbors := {}
	for i in game.scene_info.static_meshes.size():
		if game.scene_info.static_meshes[i].texture in [307,317,321]:
			neighbors[i] = game._world.get_child(i).mesh
	check(not neighbors.is_empty(),"marked terrain present in fixture")
	game.remaster_preferences.set_preferences({"high_resolution_textures":false})
	check(node.mesh == current.native,"HD off restores original object")
	game.remaster_preferences.set_preferences({"high_resolution_textures":true})
	check(node.mesh == current.projected,"HD on reuses projected mesh")
	game.remaster_preferences.set_preferences({"remaster_enabled":false})
	check(node.mesh == current.native,"remaster off restores original object")
	game.remaster_preferences.set_preferences({"remaster_enabled":true})
	check(node.mesh == current.projected,"second enable restores the same enhanced object")
	for i:int in neighbors:
		check(game._world.get_child(i).mesh == neighbors[i],"adjacent authored material "+str(i))
	test_local_png(game, current, int(source.texture))
	var rejected := Turf.new()
	for change: Dictionary in [{"texture_anim":1},{"blend":1},{"blend":3}]:
		var alternate := source.duplicate()
		alternate.merge(change,true)
		rejected.register(node, alternate, Turf.TURF_KEY)
	rejected.register(node,source,"different-key")
	check(rejected._sections.is_empty(),"other content, blending and animated slots keep original UVs")

	game.remaster_preferences.set_preferences({"coop_mode":"split_side_by_side"})
	game.set_coop(true)
	var viewports: Array = game.remaster_views.viewports()
	check(viewports.size()==2 and game.remaster_views.mode=="split_side_by_side","split-screen cameras active")
	for viewport: SubViewport in viewports:
		check(viewport.find_world_3d()==node.get_world_3d(),"co-op camera sees the same world mesh")
	game.set_coop(false)
	var water: Node = game.remaster_atmosphere._water
	if is_instance_valid(water) and not water._plane_heights.is_empty():
		if not is_instance_valid(water._mirror):
			water._allocate_mirror()
		var plane: float = water._plane_heights[0]
		for on:bool in [true,false,true]:
			game._turf_projection.apply(on)
			water._sync_reflectors(plane,game._camera.global_position)
			var reflected: MeshInstance3D = water._reflectors.get(node.get_instance_id())
			check(reflected!=null and reflected.mesh==node.mesh,"water mirror reuses current turf mesh "+str(on))
	else:
		check(false, "coastal reflector present at VICA01")
	if not game.start_level("GRANNY","EN") or game._turf_projection._sections.size() != 1:
		check(false, "Greenwich bank registers its single turf batch")
	else:
		current = game._turf_projection._sections[0]
		node = current.instance
		source = game.scene_info.static_meshes[node.get_index()]
		check(source.texture == 299 and node.mesh == current.projected, "Greenwich selects the shared material from slot 299")
		compare_corners(source,current.native,current.projected,605,623,"GRANNY")
		var protected := 0
		for i in game.scene_info.static_meshes.size():
			var native_part: Dictionary = game.scene_info.static_meshes[i]
			if native_part.texture == 316:
				var rendered: MeshInstance3D = game._world.get_child(i)
				var arrays := rendered.mesh.surface_get_arrays(0)
				var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
				check(uvs == native_part.uvs, "Greenwich flower-marked tile retains its native UV")
				protected += 1
		check(protected > 0, "Greenwich marked material is present")
	check(game.start_level("AZQ01","EN") and game._turf_projection._sections.is_empty(),"level reload clears previous terrain bindings")
	game.free()
	print("TURF_PROJECTION checks=",checks," errors=",errors)
	quit(0 if errors.is_empty() else 1)

func compare_corners(data: Dictionary, native: ArrayMesh, projected: ArrayMesh, expected_flat: int, expected_faces: int, level: String) -> void:
	var a := native.surface_get_arrays(0)
	var b := projected.surface_get_arrays(0)
	var indices: PackedInt32Array = data.indices
	var raw: PackedVector3Array = data.vertices
	var unchanged := true
	var correctly_mapped := true
	var flat_count := 0
	for face in range(0, indices.size(), 3):
		var origin := raw[indices[face]]
		var n := (raw[indices[face+2]]-origin).cross(raw[indices[face+1]]-origin).normalized()
		var flat := n.y >= Turf.MIN_UP_COMPONENT
		if flat:
			flat_count += 1
		for i in range(face,face+3):
			var s: int = a[Mesh.ARRAY_INDEX][i]
			var t: int = b[Mesh.ARRAY_INDEX][i]
			var uv: Vector2 = Vector2(raw[s].x,raw[s].z) if flat else data.uvs[s]
			correctly_mapped = correctly_mapped and b[Mesh.ARRAY_TEX_UV][t].is_equal_approx(uv)
			for kind: int in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_COLOR]:
				unchanged = unchanged and a[kind][s] == b[kind][t]
	check(unchanged, "every corner preserves native position, uploaded normal and vertex colour")
	check(correctly_mapped and flat_count == expected_flat and indices.size() == expected_faces * 3, "%s uses metric XZ for %d/%d grass faces" % [level,expected_flat,expected_faces])

func test_local_png(game: Node, section: Dictionary, slot: int) -> void:
	# A temporary level name tests the actual PNG resolver without touching a player's replacements.
	var fake_level := "TurfTest%d" % Time.get_ticks_usec()
	var directory := "user://remaster/textures/RU/" + fake_level
	var created := DirAccess.make_dir_recursive_absolute(directory)
	if created!=OK:
		check(false,"create isolated mod folder")
		return
	var path := directory.path_join(str(slot)+".png")
	var png := Image.create_empty(64,64,false,Image.FORMAT_RGBA8)
	png.fill(Color.ORANGE)
	check(png.save_png(path)==OK, "write isolated mod PNG")
	var lib := Library.new()
	lib.configure(game.scene_info.textures)
	var modded := lib.material_texture(game._textures[slot],fake_level,"RU",slot,true)
	var material: StandardMaterial3D = section.instance.material_override
	var bank := material.albedo_texture
	material.albedo_texture = modded
	game._turf_projection.apply(true)
	check(modded.get_meta("remaster_texture_source","")=="override" and section.instance.mesh==section.native,"mod PNG receives original mapping")
	material.albedo_texture = bank
	game._turf_projection.apply(true)
	check(section.instance.mesh==section.projected,"restoring bank restores projection")
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(directory)
