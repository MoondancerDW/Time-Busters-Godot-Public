extends Node3D
## Observe the original player and actor poses and moving debris. Never write
## simulation, collision or native sound state. Both cameras see the same burst.
const Geometry := preload("res://remaster/visuals/water_contact_geometry.gd")
const Splash := preload("res://remaster/visuals/water_splash.gdshader")
const MAX_BURSTS := 8
const SFX_BUS := "TimeBusters SFX"
const TAP := "res://remaster/visuals/water_tap.wav"
const PLUNGE := "res://remaster/visuals/water_plunge.wav"

var surfaces := Geometry.new()
var contact_count := 0
var sound_count := 0
var last_contact := {}
var _last_tick := -1
var _bodies := {}
var _last_passive_tick := -1
var _last_passive_point := Vector3.INF
var _bursts: Array[Dictionary] = []
var _cursor := 0
static var _mesh: ArrayMesh
static var _sounds := {}

func present(frame: Dictionary, falling: Geometry, audio_enabled: bool) -> void:
	var tick := int(frame.get("tick", -1))
	if tick < 0 or tick == _last_tick:
		return
	if tick < _last_tick or tick > _last_tick + 4:
		_bodies.clear()
		_last_passive_tick = -1
		for burst: Dictionary in _bursts:
			burst.node.hide()
			burst.audio.stop()
	_last_tick = tick
	for actor: Dictionary in frame.get("actors", []):
		var player := bool(actor.get("player", false))
		if not bool(actor.get("active", true)):
			continue
		if not player and not _grounded_body(actor):
			continue
		_observe(int(actor.uid), actor.get("position", Vector3.INF), tick, falling, audio_enabled, player, true)
	for shard: RigidBody3D in get_tree().get_nodes_in_group("water_contact_debris"):
		if not shard.sleeping and shard.get_world_3d() == get_world_3d():
			_observe(-shard.get_instance_id(), shard.global_position, tick, falling, audio_enabled, false, false)
	if tick % 32 == 0:
		for uid: int in _bodies.keys():
			if tick - int(_bodies[uid].seen) > 8:
				_bodies.erase(uid)

# Ground contact is assigned by the native movement solver. Script controllers,
# translucent emitters and backdrop objects have no physical walking body.
func _grounded_body(actor: Dictionary) -> bool:
	if not actor.get("visible", false) or int(actor.get("native_behaviour", 0)) == 0:
		return false
	if int(actor.get("research_debug", {}).get("ground_poly", -1)) < 0:
		return false
	for mesh: Dictionary in actor.get("meshes", []):
		if int(mesh.get("blend", 0)) <= 1:
			return true
	return false

func _observe(uid: int, foot: Vector3, tick: int, falling: Geometry, sound: bool, player: bool, footsteps: bool) -> void:
	if not foot.is_finite():
		_bodies.erase(uid)
		return
	var old: Dictionary = _bodies.get(uid, {})
	if tick - int(old.get("seen",tick)) > 4:
		old = {}
	var prior: Vector3 = old.get("foot",foot)
	var move := foot - prior
	if not player and (old.is_empty() or move.length_squared() < 0.000001):
		if old.is_empty():
			old = {"foot":foot, "kind":"", "spacing":0.0, "event_tick":-60}
		old.seen = tick
		_bodies[uid] = old
		return
	var hit := falling.intersect(foot) if falling != null else {}
	if hit.is_empty():
		hit = surfaces.intersect(foot)
	var kind := "" if hit.is_empty() else ("curtain" if hit.curtain else "surface")
	var entered: bool = not hit.is_empty() and old.get("kind","") != kind
	var spacing := float(old.get("spacing",0.0)) + Vector2(move.x,move.z).length()
	var event_tick := int(old.get("event_tick",-60))
	if not old.is_empty() and not hit.is_empty() and move.length_squared() < 1.35 * 1.35:
		var paced := footsteps and spacing >= (0.35 if hit.curtain else 0.42) and move.length_squared() > 0.00003
		# One small spray when several fragments hit the same spot together.
		var clustered := not player and tick-_last_passive_tick <= 3 and _last_passive_point.distance_squared_to(hit.point) < 0.35*0.35
		if (entered or paced) and not clustered and tick-event_tick >= (3 if entered else 8):
			var strength := clampf(0.32 + maxf(0.0,-move.y)*3.3 + minf(move.length()*1.1,0.34) + (0.12 if entered else 0.0),0.30,1.0)
			if not player:
				strength *= 0.68
				_last_passive_tick = tick
				_last_passive_point = hit.point
			_emit(hit,strength,tick,sound,uid)
			spacing = 0.0
			event_tick = tick
	if hit.is_empty():
		spacing = 0.0
	_bodies[uid] = {"foot":foot,"kind":kind,"spacing":spacing,"event_tick":event_tick,"seen":tick}

func set_phase(seconds: float) -> void:
	for burst: Dictionary in _bursts:
		var node: MeshInstance3D = burst.node
		if not node.visible:
			continue
		var age := seconds - float(burst.start)
		if age < 0.0 or age > 0.70:
			node.hide()
		else:
			node.material_override.set_shader_parameter("age",age)

func _emit(hit: Dictionary, strength: float, tick: int, audio_enabled: bool, uid: int) -> void:
	if _bursts.size() < MAX_BURSTS:
		_bursts.append(_make_burst())
	var burst: Dictionary = _bursts[_cursor]
	_cursor = (_cursor+1)%MAX_BURSTS
	var node: MeshInstance3D = burst.node
	# Surface ripples float over the displaced remaster waves and native decals.
	var normal: Vector3 = hit.normal
	if normal.y < 0.22 and _bodies.has(uid):
		if normal.dot((_bodies[uid].foot as Vector3) - hit.point) < 0.0:
			normal = -normal
	var side := Vector3.FORWARD.cross(normal)
	if side.length_squared() < 0.0001:
		side = Vector3.RIGHT.cross(normal)
	side = side.normalized()
	node.transform = Transform3D(Basis(side,normal,side.cross(normal)), hit.point + normal * float(hit.lift))
	node.material_override.set_shader_parameter("strength",strength)
	node.material_override.set_shader_parameter("age",0.0)
	burst.start = tick/30.0
	node.show()
	contact_count += 1
	last_contact = {"tick":tick,"uid":uid,"kind":"curtain" if hit.curtain else "surface","point":hit.point,"strength":strength}
	if audio_enabled:
		var audio: AudioStreamPlayer3D = burst.audio
		var path := PLUNGE if strength >= 0.57 else TAP
		if not _sounds.has(path):
			_sounds[path] = AudioStreamWAV.load_from_file(path)
		audio.stream = _sounds[path]
		if audio.stream != null:
			audio.position = node.position
			audio.volume_db = lerpf(-12.0,-4.0,strength)
			audio.pitch_scale = lerpf(1.1,0.88,strength) + sin(float(tick+uid)*0.61)*0.063
			audio.play()
			sound_count += 1

func _make_burst() -> Dictionary:
	if _mesh == null:
		_mesh = _make_mesh()
	var node := MeshInstance3D.new()
	node.mesh = _mesh
	node.extra_cull_margin = 1.0
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ink := ShaderMaterial.new()
	ink.shader = Splash
	ink.render_priority = 12
	node.material_override = ink
	node.hide()
	add_child(node)
	var audio := AudioStreamPlayer3D.new()
	audio.bus = SFX_BUS
	audio.unit_size = 3.0
	audio.max_distance = 16.0
	add_child(audio)
	return {"node":node,"audio":audio,"start":-1.0}

func _make_mesh() -> ArrayMesh:
	var positions := PackedVector3Array([Vector3(-1,0,-1),Vector3(1,0,-1),Vector3(1,0,1),Vector3(-1,0,1)])
	var uv := PackedVector2Array([Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN])
	var ids := PackedVector2Array([Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO])
	var indices := PackedInt32Array([0,1,2,0,2,3])
	for i in range(10):
		var start := positions.size()
		var radius := 0.006 + float(i%3)*0.0025
		for p: Vector3 in [Vector3(0,2.2,0),Vector3(1,0,0),Vector3(-0.5,0,0.86),Vector3(-0.5,0,-0.86)]:
			positions.append(p*radius)
			uv.append(Vector2.ZERO)
			ids.append(Vector2((i+0.55)/10.0,1.0))
		for j in [0,1,2,0,2,3,0,3,1,1,3,2]:
			indices.append(start+j)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = positions
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = ids
	arrays[Mesh.ARRAY_INDEX] = indices
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return result

