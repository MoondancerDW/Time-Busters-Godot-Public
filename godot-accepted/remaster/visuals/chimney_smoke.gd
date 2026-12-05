extends Node3D
## Positions measured at the open lips in the original meshes. The arrival
## cutscene contains only the upper longhouse from the playable village.
const Smoke := preload("res://remaster/visuals/chimney_smoke.gdshader")
const UPPER_LONGHOUSE := Vector4(17.943,2.281,-13.274,.058)
# X,Y,Z are the mouth centre. W sets the initial plume width for this hearth.
const MOUTHS := {
	"VICA01":[Vector4(9.127,2.341,-4.746,.058), Vector4(17.914,.941,2.883,.058),
		Vector4(17.117,.941,-3.906,.058), Vector4(5.014,1.901,-13.017,.058),
		Vector4(20.336,.941,-3.753,.058), Vector4(13.834,1.741,-11.287,.058),
		UPPER_LONGHOUSE, Vector4(10.974,2.081,-13.947,.058)],
	"CCVIIN01":[UPPER_LONGHOUSE],
	"VICASG05":[Vector4(2.108,3.913,-5.921,.12)],
}
const ROOM := 1
const PUFFS := 9
var _material: ShaderMaterial

func build(level:String) -> void:
	_material=ShaderMaterial.new()
	_material.shader=Smoke
	var card:=QuadMesh.new()
	card.size=Vector2.ONE
	for mouth:Vector4 in MOUTHS[level]:
		var stones:=Vector3(mouth.x,mouth.y,mouth.z)
		var seed_phase:=fposmod(stones.dot(Vector3(.37,.13,.53)),1.0)
		var batch:=MultiMesh.new()
		batch.transform_format=MultiMesh.TRANSFORM_3D
		batch.use_custom_data=true
		batch.mesh=card
		batch.instance_count=PUFFS
		for i in PUFFS:
			batch.set_instance_transform(i,Transform3D.IDENTITY)
			var age:=fposmod(float(i)/PUFFS+seed_phase,1.0)
			batch.set_instance_custom_data(i,Color(age,fposmod(.618034*i+seed_phase,1.0),mouth.w,seed_phase))
		var vent:=MultiMeshInstance3D.new()
		vent.name="Hearth%d"%get_child_count()
		vent.multimesh=batch
		vent.material_override=_material
		vent.position=stones
		vent.custom_aabb=AABB(Vector3(-.65,-.1,-.65),Vector3(2.2,2.3,1.7))
		vent.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		vent.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
		add_child(vent)

func set_phase(seconds:float) -> void:
	_material.set_shader_parameter("phase_seconds",seconds)

func show_zones(zones:PackedInt32Array,masks:Dictionary) -> void:
	visible=zones.is_empty() or zones.has(ROOM)
	for vent:MultiMeshInstance3D in get_children():
		vent.layers=int(masks.get(ROOM,1)) if visible else 0
