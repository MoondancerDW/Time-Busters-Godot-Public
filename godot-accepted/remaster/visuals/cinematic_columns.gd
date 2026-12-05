extends RefCounted
## The final and era cinematics reuse the garden floor without instancing
## its puzzle actors. Reuse their original closed crown purely as scenery.
const SURFACE := preload("res://remaster/visuals/garden_column_cap.tres")
const TEXTURE_KEY := "128x128-9bb9f90b98be8d84011cdb87"
const BINDINGS := {"CCEND": [2, 207], "CCERACUT": [1, 209]}
const ORIGINS := [Vector3(16.165,1.99,-14.740), Vector3(15.450,1.99,-14.725), Vector3(16.915,1.99,-14.750)]
const RIM := [Vector3(0,.01,-.319),Vector3(-.310,.01,-.098),Vector3(-.192,.01,.259),Vector3(.309,.01,-.098),Vector3(.191,.01,.259)]

static func matching_origins(world: Array, zone: int) -> Array[Vector3]:
	var vertices := {}
	for batch: Dictionary in world:
		if int(batch.get("zone",-1)) != zone: continue
		for point: Vector3 in batch.vertices:
			if absf(point.y-2.0) < .001:
				vertices[Vector3i((point*1000.0).round())] = true
	var matched: Array[Vector3] = []
	for origin: Vector3 in ORIGINS:
		var complete := true
		for offset: Vector3 in RIM:
			if not vertices.has(Vector3i(((origin+offset)*1000.0).round())):
				complete = false
				break
		if complete: matched.append(origin)
	return matched
