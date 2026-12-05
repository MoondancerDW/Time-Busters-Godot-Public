extends RefCounted
## Lift native ground decals that are coplanar with the authored floor.

const LIFTS := {"GRANNY": {265: {264: 0.005}}}

static func height(level: String, actor: Dictionary, surface: Dictionary) -> float:
	var marks: Dictionary = LIFTS.get(level, {})
	var textures: Dictionary = marks.get(int(actor.get("source_id", -1)), {})
	return float(textures.get(int(surface.get("texture", -1)), 0.0))
