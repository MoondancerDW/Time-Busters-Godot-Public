extends SceneTree

const Props := preload("res://remaster/visuals/prop_models.gd")
const NativeAudio := preload("res://reference/native_audio.gd")

class MusicDriver extends RefCounted:
	var instance := 1
	func reconcile_music_output() -> Dictionary:
		return {"ok": true, "playing": true, "paused": false, "instance": instance, "sample_rate": 44100}
	func pull_music_frames(_count: int) -> Dictionary:
		return {"ok": true, "frames": PackedVector2Array()}

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("run")


func _check(condition: bool, label: String) -> void:
	if not condition:
		failures.append(label)


func run() -> void:
	var drive := MusicDriver.new()
	var audio := NativeAudio.new()
	root.add_child(audio)
	audio.render_latest(drive, 2)
	_check(audio._music_player.stream is AudioStreamOggVorbis and audio._music_player.stream.loop,
		"Local OGG replaces one track and loops")
	drive.instance = 2
	audio.render_latest(drive, 3)
	_check(audio._music_player.stream is AudioStreamGenerator, "Missing OGG uses native player")
	audio.stop_all()
	_check_models()
	print("MOD_ASSETS ", JSON.stringify({"errors": failures}))
	quit(0 if failures.is_empty() else 1)


func _check_models() -> void:
	var folder := "user://remaster/models/RU/MOD_QA"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	var prop := Node3D.new()
	var part := MeshInstance3D.new()
	part.mesh = BoxMesh.new()
	prop.add_child(part)
	part.owner = prop
	root.add_child(prop)
	var writer := GLTFDocument.new()
	var state := GLTFState.new()
	var target := ProjectSettings.globalize_path(folder.path_join("91-12345.glb"))
	if writer.append_from_scene(prop, state) != OK or writer.write_to_filesystem(state, target) != OK:
		failures.append("Generate original test model")
		return
	prop.queue_free()
	var renderer := Props.new()
	root.add_child(renderer)
	var native := Node3D.new()
	root.add_child(native)
	var actor := {"uid": 1, "source_id": 91, "source_chunk": 12345, "position": Vector3(2, 3, 4), "player": false}
	renderer.set_scene("MOD_QA", "RU", true)
	var hero := actor.duplicate()
	hero.player = true
	renderer.present([hero], {1: native})
	_check(renderer.get_child_count() == 0 and native.visible, "A native player must retain the character mesh")
	renderer.present([actor], {1: native})
	_check(renderer.get_child_count() == 1 and not native.visible, "GLB replaces visible prop")
	if renderer.get_child_count() == 1:
		var model := renderer.get_child(0) as Node3D
		_check(model.position == actor.position and model.visible, "Uses native position")
		_check(renderer.find_children("*", "CollisionObject3D", true, false).is_empty(), "Replacement adds no collisions")
		renderer.present([actor], {1: native})
		_check(not model.visible, "Native hidden actor hides replacement")
		native.show()
		renderer.present([actor], {1: native})
		renderer.set_scene("MOD_QA", "RU", false)
		_check(renderer.get_child_count() == 0 and native.visible, "Removing presentation restores native art")
	renderer.set_scene("MOD_QA", "EN", true)
	renderer.present([actor], {1: native})
	_check(renderer.get_child_count() == 0 and native.visible, "RU model does not leak into EN")
