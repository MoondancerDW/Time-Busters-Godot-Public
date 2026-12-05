extends SceneTree

const GameScene := preload("res://reference/main.tscn")
const Lighting := preload("res://remaster/visuals/world_lighting.gd")
var issues: Array[String] = []
var results: Dictionary = {}

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var output := ""
	for opt in OS.get_cmdline_user_args():
		if opt.begins_with("--out="):
			output = opt.trim_prefix("--out=")
	var game = GameScene.instantiate()
	game.auto_start = false
	game.automatic_simulation = false
	game.native_audio_enabled = false
	root.add_child(game)
	game.remaster_preferences.set_preferences({
		"remaster_enabled": true, "lighting_enabled": true, "water_enabled": true, "weather_enabled": true
	})
	for key: String in Lighting.SCENES:
		if not game.start_level(key, "RU"):
			issues.append(key + " load")
			continue
		var light: DirectionalLight3D = game.remaster_lighting.get_node("RemasterKey")
		var count := 0
		for node: MeshInstance3D in game._world.get_children():
			var material := node.material_override as StandardMaterial3D
			if material != null and material.get_meta("can_light", false) and material.shading_mode == BaseMaterial3D.SHADING_MODE_PER_PIXEL and node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
				count += 1
		var water: Node = game.remaster_atmosphere.get_node_or_null("RegionalRipples")
		var scene: Dictionary = game.remaster_scenery.statistics()
		if not light.visible or not light.shadow_enabled or not game.remaster_lighting.is_active() or count == 0:
			issues.append(key + " lighting")
		results[key] = {"light": light.visible and light.shadow_enabled, "lit_world_meshes": count, "water": water != null, "scenery": scene}
		game.advance_frame(0, 0)
		await process_frame
	if not output.is_empty():
		var f := FileAccess.open(output, FileAccess.WRITE)
		f.store_string(JSON.stringify({"loaded_profiles": results.size(), "issues": issues, "scenes": results}, "\t"))
	print("PROFILES ", results.size(), " issues=", issues)
	quit(0 if issues.is_empty() and results.size() == 45 else 1)

