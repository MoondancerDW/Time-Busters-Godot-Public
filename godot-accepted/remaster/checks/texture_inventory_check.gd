extends SceneTree

const Game := preload("res://reference/main.tscn")
const Catalog := "res://remaster/viewer/locations.json"
const Enhancement := preload("res://remaster/visuals/texture_enhancement.gd")
var errors: Array[String] = []
var scenes: Dictionary = {}


func _initialize() -> void:
	call_deferred("run")


const LightShafts := preload("res://remaster/visuals/canopy_light_shafts.gd")
var assets := {}
var slot_count := 0


func run() -> void:
	_check_override()
	var game := Game.instantiate()
	game.auto_start = false
	game.automatic_simulation = false
	game.native_audio_enabled = false
	root.add_child(game)
	var locations: Array = JSON.parse_string(FileAccess.get_file_as_string(Catalog))
	var languages := ["RU", "EN"]
	for lang: String in languages:
		for item: Dictionary in locations:
			var level := String(item.id)
			if not game.start_level(level, lang):
				errors.append(level + "/" + lang + " load")
				continue
			_check_bank(game, level + "/" + lang)
			await process_frame
	game.free()
	await process_frame
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			var file := FileAccess.open(arg.trim_prefix("--out="), FileAccess.WRITE)
			if file != null:
				file.store_string(JSON.stringify({"errors": errors, "scenes": scenes,
					"distinct_images": assets.size(), "slots": slot_count}, "\t"))
	print("TEXTURE_CATALOG ", scenes.size(), " slots=", slot_count, " unique=", assets.size(), " errors=", errors)
	quit(0 if errors.is_empty() and scenes.size() == locations.size() * languages.size() else 1)


func _check_bank(game, scene_id: String) -> void:
	game.remaster_preferences.set_preferences({"remaster_enabled": true, "high_resolution_textures": true})
	game.advance_frame(0, 0)
	var library = game._texture_enhancement
	for slot in game._textures.size():
		var key: String = library.key_for(slot)
		if library._index.has(key):
			assets[key] = true
		else:
			errors.append("%s/%d missing from pack" % [scene_id, slot])
	slot_count += game._textures.size()
	var stock_states := {}
	var cutouts := 0
	var composited := 0
	var opaque := 0
	var light_masks := 0
	for mat: StandardMaterial3D in game._materials.values():
		var slot := int(mat.get_meta("native_texture_slot", -1))
		if slot < 0:
			continue
		var record: Array = library._index.get(library.key_for(slot), [])
		if record.is_empty():
			continue
		var expected := Vector2(record[2], record[3])
		var stock_size: Vector2 = game._textures[slot].get_size()
		var mode := int(mat.get_meta("composite_mode", -1))
		var tex := mat.albedo_texture
		var profile := int(mat.get_meta("light_shaft_profile", LightShafts.Profile.NONE))
		if profile != LightShafts.Profile.NONE:
			light_masks += 1
			expected = _shaft_size(profile, expected)
			stock_size = _shaft_size(profile, stock_size)
		elif tex == null or tex.get_meta("remaster_texture_source", "") != "bank":
			errors.append("%s/%d mode=%d bypassed pack" % [scene_id, slot, mode])
		if tex == null or tex.get_size() != expected:
			errors.append("%s/%d mode=%d expected %s" % [scene_id, slot, mode, expected])
		if mode >= 0:
			composited += 1
		else:
			opaque += 1
		if mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
			cutouts += 1
		stock_states[mat] = [stock_size, mat.transparency, mat.blend_mode]

	var ui_slots := {}
	for sheet_name: String in ["hud_sheet", "overlay_font"]:
		for slot: int in game.scene_info.get(sheet_name, PackedInt32Array()):
			if slot < 0 or slot >= game._textures.size() or ui_slots.has(slot):
				continue
			var record: Array = library._index.get(library.key_for(slot), [])
			if record.is_empty():
				continue
			var tex: Texture2D = game._ui_texture(slot, true)
			if tex == null or tex.get_size() != Vector2(record[2], record[3]):
				errors.append("%s/%s/%d incomplete HD atlas" % [scene_id, sheet_name, slot])
			ui_slots[slot] = true

	game.remaster_preferences.set_preferences({"high_resolution_textures": false})
	for mat: StandardMaterial3D in stock_states:
		var state: Array = stock_states[mat]
		if mat.albedo_texture == null or mat.albedo_texture.get_size() != state[0] or mat.transparency != state[1] or mat.blend_mode != state[2]:
			errors.append(scene_id + " HD toggle lost compositing, mask or native dimensions")
			break
	for slot: int in ui_slots:
		if game._ui_texture(slot, false).get_size() != game._textures[slot].get_size():
			errors.append("%s/%d UI toggle lost native dimensions" % [scene_id, slot])
			break
	scenes[scene_id] = {"materials": stock_states.size(), "ordinary": opaque, "cutout": cutouts,
		"pc_composited": composited, "shader_masks": light_masks, "ui_slots": ui_slots.size(),
		"slots": game._textures.size()}
	print("SURFACES ", scene_id, " materials=", stock_states.size(), " PC blends=", composited, " UI=", ui_slots.size())


func _shaft_size(profile: int, size: Vector2) -> Vector2:
	if profile == LightShafts.Profile.TEMPLE_CAP:
		return Vector2.ONE
	if profile == LightShafts.Profile.CANOPY:
		return Vector2(maxf(size.x, LightShafts.TEXTURE_WIDTH), size.y)
	return size


func _check_override() -> void:
	var folder := "user://remaster/textures/RU/TEXTURE_QA"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	var texture := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	texture.fill(Color.RED)
	var source := ImageTexture.create_from_image(texture)
	var replacement := Image.create_empty(48, 48, false, Image.FORMAT_RGBA8)
	replacement.fill(Color.GREEN)
	if replacement.save_png(folder.path_join("7.png")) != OK:
		errors.append("unable to save private QA override")
		return
	var system := Enhancement.new()
	var loaded := system.material_texture(source, "TEXTURE_QA", "RU", 7, true)
	if loaded.get_width() != 48 or loaded.get_image().get_pixel(0, 0).g < 0.9:
		errors.append("valid user PNG not used")
	system.clear()
	if system.material_texture(source, "TEXTURE_QA", "EN", 7, true).get_width() != 64:
		errors.append("localized replacement escaped language scope")
	replacement.fill(Color(1, 1, 1, 0.5))
	replacement.save_png(folder.path_join("8.png"))
	if system.material_texture(source, "TEXTURE_QA", "RU", 8, true).get_width() != 64:
		errors.append("rejected alpha override fell through")
