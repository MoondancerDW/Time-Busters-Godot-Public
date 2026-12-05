extends RefCounted
## Coordinates are measured in the native world. Each station uses a specific
## facade and a continuous floor apron. Rows contain the trade, sole and the
## outward wall normal in XZ. Deliberately leave entrances and stairs clear.
# The cottage side wall faces the stream. The house and its sloping lawn are
# shared between the playable garden, the opening, the era cut and the finale.
const COTTAGE_SEATING := ["cottage_seating", Vector3(19.10, 2.10, -8.45), Vector2(-.05, -1.0), "freestanding"]
const STATIONS := {
	"CCINTRO": [COTTAGE_SEATING],
	"CCERACUT": [COTTAGE_SEATING],
	"CCEND": [COTTAGE_SEATING],
	"GRANNY": [
		COTTAGE_SEATING,
		["woodpile", Vector3(26.15,2.14,-14.85), Vector2(-.71,-.71)],
		["garden_tools", Vector3(8.44,2.24,-6.29), Vector2(-.88,.47)],
	],
	"AZCA01": [
		["offering", Vector3(.54,2.10,-15.98), Vector2(1,-.06)],
		["offering", Vector3(6.36,2.10,-16.06), Vector2(-1,.03)],
	],
	"AZQ01": [
		["fish_trap", Vector3(7.94,.15,3.78), Vector2(1,0)],
		["fish_trap", Vector3(5.51,.09,-14.14), Vector2(1,.05)],
	],
	"ARCA04": [
		["bath_linen", Vector3(6.09,-5,9.84), Vector2(1,0)],
		["bath_pitcher", Vector3(9.82,-5,6.56), Vector2(0,1)],
		["bath_linen", Vector3(13.11,-5,9.84), Vector2(-1,0)],
		["bath_pitcher", Vector3(11.10,-5,13.48), Vector2(0,-1)],
	],
	"ARQ01": [
		["planter", Vector3(-9.93,-.05,-1.37), Vector2(.81,-.59)],
		["planter", Vector3(-5.11,1,-7.22), Vector2(1,0)],
		["planter", Vector3(.10,1,-8.20), Vector2(-1,.05)],
		["garden_tools", Vector3(-7.99,-.05,4.61), Vector2(-.98,-.19)],
	],
	"ARQ02": [
		["planter", Vector3(-10.87,.31,-4.43), Vector2(.71,.71)],
		["garden_tools", Vector3(-10.84,.40,6.32), Vector2(.71,-.71)],
	],
	"ARCA01": [
		["loom", Vector3(-11.08, 1.75, -4.51), Vector2(0, 1)],
		["dyer", Vector3(-12.51, 1.15, 1.78), Vector2(1, 0)],
		["rugs", Vector3(-8.49, 1.15, 3.99), Vector2(0, 1)],
		["spice_stall", Vector3(5.48, 1.0, -2.09), Vector2(-0.97, 0.24)],
		["spice_sacks", Vector3(9.78, 1.10, -1.51), Vector2(0, 1)],
		["spice_stall", Vector3(14.23, 1.10, 2.99), Vector2(0, 1)],
		["water_carrier", Vector3(-3.96, 2.24, -7.38), Vector2(0.96, 0.28)],
		["water_carrier", Vector3(0.60, 1.0, -9.79), Vector2(-0.99, -0.10)],
		["dyer", Vector3(4.49, 0.55, 2.50), Vector2(1, 0)],
	],
	"TRCA01": [
		["lantern_repair", Vector3(-11.37, 1.34, 1.08), Vector2(-0.01, -1)],
		["lamp_post", Vector3(-9.78, 1.0, 10.01), Vector2(0, -1)],
		["lamp_post", Vector3(-5.78, 0.8, 10.01), Vector2(0, -1)],
		["rain_catch", Vector3(-7.51, 2.15, -4.50), Vector2(1, 0)],
		["rain_catch", Vector3(4.51, 3.0, -9.51), Vector2(-0.02, 1)],
		["rain_catch", Vector3(11.38, 3.48, -10.36), Vector2(-0.98, -0.21)],
		["log_delivery", Vector3(14.50, 3.0, -1.37), Vector2(-0.96, -0.28)],
		["woodpile", Vector3(8.55, 2.02, 2.39), Vector2(0, 1)],
		["woodpile", Vector3(11.64, 1.10, 9.40), Vector2(-0.29, -0.96)],
		["rain_catch", Vector3(1.51, 1.19, 6.22), Vector2(-1, 0)],
	],
	"TRCA02": [
		["lantern_repair", Vector3(1.50, 3.75, 1.51), Vector2(0, -1)],
	],
	"VICA01": [
		["fish_rack", Vector3(2.45, -1.15, 1.44), Vector2(-0.10, 1)],
		["net_rack", Vector3(1.25, -0.59, -2.22), Vector2(0.82, 0.58)],
		["woodpile", Vector3(6.61, 0.50, -14.62), Vector2(-0.35, 0.94)],
		["log_delivery", Vector3(13.97, 0, -10.74), Vector2(-0.04, 1)],
		["woodpile", Vector3(22.51, 2.16, -9.50), Vector2(-1, 0)],
	],
}

# The landing, load-out jetty and delivery lane with the original nine breakable
# casks. Preserve their order for recorded attacks, co-op events and reloading.
# Vectors hold X, Z, barrel height, and rotation. Y is resolved on the dock.
const PORT_CARGO := [
	Vector4(1.485203, 4.215589, 0.244372, 4.194186), Vector4(1.276743, 8.280997, 0.333981, 0.582353),
	Vector4(1.733401, 8.572043, 0.466934, 0.047596), Vector4(1.559762, 8.991060, 0.445056, 0.279969),
	Vector4(1.976953, 9.321106, 0.410773, 0.628008), Vector4(0.839404, 3.826174, 0.240581, 1.913651),
	Vector4(0.634565, 3.394356, 0.271198, 0.051612), Vector4(0.184286, 3.028390, 0.246800, 1.642577),
	Vector4(0.007728, 2.521656, 0.226168, 0.320784),
]
# Approved grass ridges for additional northern groves. Each ellipse supplies
# an upper bound, ground material, water, actor and footprint tests select trees.
const VILLAGE_GROVES := [
	[Vector2(7.15,-21.7),Vector2(1.95,1.45),6], [Vector2(11.65,-19.45),Vector2(1.45,1.50),5],
	[Vector2(2.05,-17.00),Vector2(1.65,2.0),6], [Vector2(6.1,-13.7),Vector2(2,1.8),5],
	[Vector2(20.60,-15.15),Vector2(1.9,1.3),5], [Vector2(24.65,-13.95),Vector2(1.4,1.8),5],
	[Vector2(21.80,-6.00),Vector2(1.7,2.2),5], [Vector2(1.25,-8.9),Vector2(1.6,1.5),4],
	# Lower shore: follow the crest above the landing, leaving the working jetty clear.
	[Vector2(3.55,-6.58),Vector2(1.50,.69),4], [Vector2(5.81,-7.40),Vector2(.82,.50),2],
	# Upper terraces: extend the western copse behind the houses to the northern ridge.
	[Vector2(2.70,-15.55),Vector2(.85,1.15),3], [Vector2(9.40,-18.45),Vector2(.94,1.54),4],
	[Vector2(14.58,-17.53),Vector2(.85,.73),3],
	# Eastern hillside: trees stand behind the log yard, then follow the rim above the street.
	[Vector2(17.30,-15.52),Vector2(1.63,.88),4], [Vector2(22.35,-9.00),Vector2(.72,1.65),4],
	[Vector2(15.18,-16.86),Vector2(.50,1.22),3], [Vector2(24.04,-11.80),Vector2(.53,1.19),3],
	# The lower terraces curl around the village. Plant along the edges of the
	# two meadows, so people can still cross their open centres.
	[Vector2(4.78,-4.78),Vector2(1.54,.63),3], [Vector2(8.45,-8.23),Vector2(1.67,.58),4],
	[Vector2(14.43,-6.43),Vector2(1.35,.53),3], [Vector2(17.85,-7.45),Vector2(1.27,.54),3],
]
# Slot 0 in the snowball arena is the permanent snowbank. Moving floes and the
# frozen channel are different surfaces. Snow carries trees but no grass cards.
const FOREST_ONLY_GROUND := {"VICASG04":[0]}
const NORTH_GROVES := {
	"VICASG04":[
		[Vector2(11.58,-19.82),Vector2(1.21,.73),3], # uphill behind the start
		[Vector2(4.57,-11.15),Vector2(.94,1.64),4], [Vector2(18.32,-10.84),Vector2(.97,1.45),4],
		[Vector2(6.64,-2.62),Vector2(.88,.83),3], [Vector2(15.96,-2.86),Vector2(.83,1.11),3],
		[Vector2(13.18,1.37),Vector2(.57,.93),2], [Vector2(7.58,3.83),Vector2(.40,.62),2],
		[Vector2(9.21,9.50),Vector2(.81,.69),3], [Vector2(12.0,9.06),Vector2(.57,.81),2],
	],
	"VICA01": VILLAGE_GROVES, "CCVIIN01": VILLAGE_GROVES,
	"VIQ01": [
		[Vector2(2.9,-17.4),Vector2(2.1,1.4),5], [Vector2(8.8,-19.2),Vector2(2.3,1.2),5],
		[Vector2(17.7,-22.5),Vector2(2.0,1.55),6], [Vector2(22.5,-17.4),Vector2(1.55,2.1),5],
		[Vector2(28.0,-9.4),Vector2(1.4,2.1),5], [Vector2(15.1,-2.5),Vector2(2.35,1.4),4],
	],
	"VICASG05": [
		[Vector2(5.6,-14.8),Vector2(1.75,1.3),5], [Vector2(1.5,-12.55),Vector2(1.3,1.2),3],
		[Vector2(13.5,-6.4),Vector2(1.5,1.6),4], [Vector2(-1.45,-5.2),Vector2(1.3,1.6),4],
	],
	"VIQ02": [
		[Vector2(-17.8,-20.4),Vector2(1.5,1.3),5], [Vector2(-11.0,-20.1),Vector2(1.85,1.1),5],
		[Vector2(12.2,-20.4),Vector2(1.5,1.3),5], [Vector2(19.0,-20.1),Vector2(1.85,1.1),5],
	],
}

