extends SceneTree
## Exports the actual language-specific texture banks, including otherwise dormant slots.
func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var folder := OS.get_environment("TB_SURFACE_OUT")
	var data := ProjectSettings.globalize_path("res://bundled/TimeBusters")
	var locations: Array = JSON.parse_string(FileAccess.get_file_as_string("res://remaster/viewer/locations.json"))
	var bridge: Object = ClassDB.instantiate("TbReferenceBridge")
	var seen := {}
	var report := {}
	var store_path := folder.path_join("originals")
	DirAccess.make_dir_recursive_absolute(store_path)
	for lang: String in ["RU", "EN"]:
		for entry: Dictionary in locations:
			var level: String = entry.id
			var loaded: Dictionary = bridge.call("load_level", data, level, lang)
			if not loaded.ok:
				push_error(level + "/" + lang)
				quit(1)
				return
			var scene: Dictionary = bridge.call("get_scene")
			var bank := []
			for tex: Dictionary in scene.textures:
				var digest := HashingContext.new()
				digest.start(HashingContext.HASH_SHA256)
				digest.update(tex.rgba)
				var key := "%dx%d-%s" % [tex.width, tex.height, digest.finish().hex_encode().left(24)]
				if not seen.has(key):
					var image := Image.create_from_data(tex.width, tex.height, false, Image.FORMAT_RGBA8, tex.rgba)
					if image.save_png(store_path.path_join(key + ".png")) != OK:
						quit(1)
						return
					seen[key] = true
				bank.append(key)
			var world := {}
			for batch: Dictionary in scene.static_meshes:
				world[str(batch.texture)] = int(world.get(str(batch.texture),0)) + batch.indices.size()/3
			report[level + "/" + lang] = {"bank":bank, "world":world}
			print(level," ",lang," ",bank.size()," unique ",seen.size())
	var out := FileAccess.open(folder.path_join("catalog.json"),FileAccess.WRITE)
	out.store_string(JSON.stringify(report))
	out.close()
	quit(0)
