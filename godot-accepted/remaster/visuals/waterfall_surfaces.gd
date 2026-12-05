extends RefCounted
## Reuse authored posed sheets. The original batches can change when an actor
## is culled and when its texture link advances. Never substitute another actor.

const Curtain := preload("res://remaster/visuals/waterfall.gdshader")
const Impact := preload("res://remaster/visuals/waterfall_foam.gdshader")
const Geometry := preload("res://remaster/visuals/water_contact_geometry.gd")
# Original actor section offset -> animated texture link.
const SOURCES := {"AZQ01":{87077:7}, "GRANNY":{27706:1,83550:1}, "VIQ01":{98671:5}}

var geometry := Geometry.new()
var _profile: Dictionary
var _mounted := {}
var _originals := {}
var _last_geometry: Array = []
var _fixed_impacts: Array[ShaderMaterial] = []
var _phase := 0.0

func configure(level: String) -> void:
	_profile = SOURCES.get(level, {})

func restore() -> void:
	for binding: Dictionary in _originals.values():
		_restore_binding(binding)
	_originals.clear()

func _restore_binding(binding: Dictionary) -> void:
	var instance := binding.instance.get_ref() as MeshInstance3D
	if instance != null and instance.material_override is ShaderMaterial and instance.material_override.shader == Curtain:
		instance.material_override = binding.original

func set_phase(seconds: float) -> void:
	_phase = seconds
	for material: ShaderMaterial in _fixed_impacts:
		material.set_shader_parameter("phase_seconds", seconds)
	for entry: Dictionary in _mounted.values():
		entry.material.set_shader_parameter("phase_seconds", seconds)
		entry.impact.material_override.set_shader_parameter("phase_seconds", seconds)

func present(parent: Node3D, level: String, actors: Array, nodes: Dictionary) -> void:
	if _profile.is_empty():
		return
	var used_instances := {}
	var visible_sources := {}
	var sheets: Array = []
	for a: Dictionary in actors:
		var chunk := int(a.get("source_chunk",-1))
		if not _profile.has(chunk) or not bool(a.get("visible", false)):
			continue
		var node: Node3D = nodes.get(a.uid)
		if node == null:
			continue
		var entry: Dictionary = _mounted.get(chunk,{})
		var actor_sheets := []
		var parts: Array = a.get("meshes",[])
		for i in mini(node.get_child_count(), parts.size()):
			var batch: Dictionary = parts[i]
			if int(batch.get("texture_anim",-1)) != _profile[chunk] or int(batch.get("blend",0)) < 2:
				continue
			if batch.vertices.is_empty() or batch.indices.is_empty():
				continue
			var instance := node.get_child(i) as MeshInstance3D
			if instance == null:
				continue
			if entry.is_empty():
				entry = _make_source(parent, level)
				_mounted[chunk] = entry
			var id := instance.get_instance_id()
			if instance.material_override != entry.material:
				_originals[id] = {"instance":weakref(instance), "original":instance.material_override}
				instance.material_override = entry.material
			used_instances[id] = true
			actor_sheets.append([batch.vertices,batch.indices])
		if not actor_sheets.is_empty():
			if actor_sheets != entry.sheets:
				_place_source(entry, actor_sheets)
				entry.sheets = actor_sheets
			entry.impact.visible = node.is_visible_in_tree()
			visible_sources[chunk] = true
			sheets.append_array(actor_sheets)
	for chunk: int in _mounted:
		if not visible_sources.has(chunk):
			_mounted[chunk].impact.hide()
	for id: int in _originals.keys():
		if not used_instances.has(id):
			_restore_binding(_originals[id])
			_originals.erase(id)
	if sheets != _last_geometry:
		geometry.clear()
		for sheet: Array in sheets:
			geometry.add_mesh(sheet[0],sheet[1],true)
		_last_geometry = sheets

func _make_source(parent: Node3D, level: String) -> Dictionary:
	var material := ShaderMaterial.new()
	material.shader = Curtain
	material.render_priority = 9
	material.set_shader_parameter("phase_seconds",_phase)
	var foam := Color("#c2d8e9") if level == "VIQ01" else Color("#d1e9df")
	if level == "VIQ01":
		material.set_shader_parameter("body",Color("#294462"))
	material.set_shader_parameter("foam",foam)
	return {"material": material, "impact": _make_impact(parent, foam), "sheets": []}

func add_surface_impact(parent: Node3D, position: Vector3, size: Vector2, foam: Color) -> void:
	var patch := _make_impact(parent, foam)
	patch.position = position
	(patch.mesh as PlaneMesh).size = size
	_fixed_impacts.append(patch.material_override as ShaderMaterial)

func _make_impact(parent: Node3D, foam: Color) -> MeshInstance3D:
	var patch := MeshInstance3D.new()
	patch.name = "WaterfallImpact"
	patch.mesh = PlaneMesh.new()
	patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rim := ShaderMaterial.new()
	rim.shader = Impact
	rim.render_priority = 10
	rim.set_shader_parameter("foam",foam)
	rim.set_shader_parameter("phase_seconds",_phase)
	patch.material_override = rim
	parent.add_child(patch,true)
	return patch

func _place_source(entry: Dictionary, sheets: Array) -> void:
	var points := PackedVector3Array()
	for sheet: Array in sheets:
		points.append_array(sheet[0])
	var low := INF
	var high := -INF
	for p in points:
		low = minf(low,p.y)
		high = maxf(high,p.y)
	var head := Vector3.ZERO
	var tail := Vector3.ZERO
	var heads := 0
	var tails := 0
	for p in points:
		if p.y >= high - 0.11:
			head += p
			heads += 1
		if p.y <= low + 0.10:
			tail += p
			tails += 1
	head /= maxi(heads,1)
	tail /= maxi(tails,1)
	var heading := Vector2(tail.x-head.x,tail.z-head.z).normalized()
	if heading.is_zero_approx():
		heading = Vector2.RIGHT
	var width := 0.12
	for p in points:
		if p.y <= low + 0.10:
			width = maxf(width,absf(Vector2(p.x-tail.x,p.z-tail.z).dot(heading.orthogonal())))
	_set_rims(entry.material, heading, sheets)
	entry.material.set_shader_parameter("downhill",heading)
	entry.material.set_shader_parameter("elevations",Vector2(low,high))
	var impact: MeshInstance3D = entry.impact
	impact.position = Vector3(tail.x, low + 0.066, tail.z) + 0.07*Vector3(heading.x,0.0,heading.y)
	impact.rotation.y = -heading.angle()
	impact.scale = Vector3(clampf(width*0.70,0.15,1.1),1.0,clampf(width*1.25,0.22,1.60))

# Sample both outer banks of the welded curtain in cross-sections, so its soft
# edge follows the bend. The native UV islands repeat inside every quad.
func _set_rims(material: ShaderMaterial, heading: Vector2, sheets: Array) -> void:
	var along := Vector3(heading.x, -1.0, heading.y)
	var across := Vector3(-heading.y, 0.0, heading.x)
	var projected := PackedVector2Array()
	var bounds := Vector2(INF,-INF)
	for sheet: Array in sheets:
		var points: PackedVector3Array = sheet[0]
		for index: int in sheet[1]:
			var p := points[index]
			var v := Vector2(p.dot(along),p.dot(across))
			projected.append(v)
			bounds.x = minf(bounds.x,v.x)
			bounds.y = maxf(bounds.y,v.x)
	var rims := PackedVector2Array()
	for row in 12:
		var slice := lerpf(bounds.x,bounds.y,clampf(row/11.0,0.02,0.98))
		var edges := Vector2(INF,-INF)
		for t in range(0,projected.size(),3):
			for e in 3:
				var a := projected[t+e]
				var b := projected[t+(e+1)%3]
				if (a.x-slice)*(b.x-slice)>0.0 or is_equal_approx(a.x,b.x):
					continue
				var side := lerpf(a.y,b.y,(slice-a.x)/(b.x-a.x))
				edges.x = minf(edges.x,side)
				edges.y = maxf(edges.y,side)
		rims.append(edges if edges.is_finite() else Vector2(-10000,10000))
	material.set_shader_parameter("flow_bounds",bounds)
	material.set_shader_parameter("outer_banks",rims)

