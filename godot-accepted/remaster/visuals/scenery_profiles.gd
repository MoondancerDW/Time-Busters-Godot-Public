extends RefCounted
## Placement cameras and a floor height tolerance for each commissioned area.
## These coordinates are review anchors. Gameplay never uses these cameras.

const SITES := {
	"GRANNY": [
		[Vector3(17.65, 3.0, -5.0), Vector3(21.9, 1.42, -7.7), 1.44, 0.38, "garden"],
		[Vector3(25.6, 2.7, -5.1), Vector3(21.0, 1.35, -8.4), 1.43, 0.38, "garden"],
	],
	"AZCA01": [
		[Vector3(11.7, 2.55, -6.5), Vector3(1.1, 2.25, -7.4), 1.62, 0.6, "plaza"],
		[Vector3(-9.62, 2.4, -9.98), Vector3(-8.37, 2.13, -10.48), 1.67, 0.62, "plaza"],
	],
	"AZQ01": [
		[Vector3(9.03, 1.17, -5.52), Vector3(10.33, 0.42, -1.58), 1.50, 0.16, "bank", 1.1],
		[Vector3(9.03, 1.17, -5.52), Vector3(10.33, 0.42, -1.58), 0.00, 0.10, "bank", 1.1],
	],
	"AZQ02": [
		[Vector3(1.754, 1.487, -7.204), Vector3(2.309, 1.13, -6.372), 0.0, 0.055, "bank", 1.3],
	],
	"AZCASG05": [
		[Vector3(2.865, 0.228, -8.629), Vector3(1.679, 0.043, -8.637), -0.21, 0.0, "sports"],
	],
	"AZR01": [
		# The race starts low in the violet canyon and finishes on its high rim.
		[Vector3(-25.753, -18.974, 29.623), Vector3(-25.199, -19.297, 28.61), -19.4, 0.0, "sports"],
	],
	"VICA01": [
		[Vector3(-0.49, -0.56, 4.08), Vector3(1.18, -0.88, 5.77), -1.10, 0.22, "wharf"],
		[Vector3(1.65, -0.56, 5.84), Vector3(-0.55, -1.05, 4.12), -1.10, 0.22, "wharf"],
	],
	"VIQ01": [
		[Vector3(14.72, 0.72, 0.93), Vector3(19.35, 0.65, 5.7), -1.04, 0.22, "wharf"],
	],
	"VIQ02": [
		[Vector3(-8.649, 1.095, -7.414), Vector3(-9.645, 1.01, -6.749), 0.55, 0.12, "deck", 1.3],
	],
	"VICASG01": [
		[Vector3(5.122, 1.07, -3.031), Vector3(4.711, 0.669, -2.272), 0.22, 0.0, "sports"],
	],
	"VICASG03": [
		[Vector3(0.369, 0.18, -0.19), Vector3(0.771, 0.222, -1.319), -0.6, 0.0, "sports"],
	],
	"VICASG04": [
		# Behind the ice shelf, the first unobstructed sight lines rise by at least 0.25.
		[Vector3(11.315, 4.595, -16.793), Vector3(11.223, 4.486, -15.601), 12.7, 0.0, "sports"],
	],
	"VICASG05": [
		# The canopy is beyond the green ravine, with no fixtures on the course.
		[Vector3(3.554, 1.374, -1.072), Vector3(2.752, 1.049, -1.903), 6.0, 0.0, "sports"],
	],
	"VIR01": [
		[Vector3(-27.429, 29.697, -26.855), Vector3(-28.48, 29.582, -27.423), 32.75, 0.0, "sports"],
	],
	"VIBOSS02": [
		[Vector3(-0.039, 1.062, -0.553), Vector3(0.225, 0.599, 1.974), -1.56, 0.0, "sports"],
	],
	"ARCA01": [
		[Vector3(0.0, 4.4, 0.0), Vector3(-5.0, 3.23, -5.0), 3.03, 0.22, "court", 0.8],
		[Vector3(0.0, 4.4, 0.0), Vector3(-5.0, 3.23, -5.0), 0.50, 0.22, "court", 0.8],
	],
	"ARCA04": [
		[Vector3(6.69, -4.19, 21.64), Vector3(9.85, -5.02, 20.83), -5.07, 0.29, "bath"],
	],
	"ARCASG01": [
		[Vector3(3.201, 0.512, -2.661), Vector3(3.969, 0.185, -3.522), -0.30, 0.0, "sports"],
	],
	"ARQ01": [
		[Vector3(-9.271, 1.413, 4.319), Vector3(-9.146, 1.16, 3.162), -0.30, 0.09, "garden", 1.35],
	],
	"ARR01": [
		# The low entrance hides the skyline; the carpet rises over the roofs before this turn.
		[Vector3(-20.495, -8.148, -13.356), Vector3(-21.703, -8.278, -13.077), -6.8, 0.0, "sports"],
	],
	"TRCA01": [
		[Vector3(-12.3, 1.71, 3.15), Vector3(-10.0, 1.60, 3.08), 1.15, 0.19, "alley"],
		[Vector3(-7.17, 1.8, 10.0), Vector3(-7.6, 1.67, 7.52), 1.16, 0.24, "alley"],
	],
	"TRCASG01": [
		[Vector3(4.087, 0.625, -2.951), Vector3(6.167, -0.889, -1.074), -0.30, 0.0, "sports"],
	],
	"TRQ01": [
		[Vector3(-4.65, 1.27, -13.33), Vector3(-4.40, 0.68, -8.33), -0.01, 0.40, "zoo_day"],
	],
	"TRQ02": [
		[Vector3(-4.65, 1.27, -13.33), Vector3(-4.40, 0.68, -8.33), -0.01, 0.40, "zoo_night"],
	],
	"TRR01": [
		# Low trees behind the native silhouettes, viewed from the pool and tunnel.
		[Vector3(12.211, 5.488, -21.452), Vector3(12.21, 5.387, -20.188), 10.5, 0.0, "sports"],
	],
}

# Complete terrain panoramas supply their own skyline.
const SKY_PALETTES := {
	"canopy": [Color("#445249"), Color("#727361")],
}

# Sky profiles extend the terrain silhouettes as world-space geometry in
# the indicated compass sector. Rock walls of the existing fjords stay
# in their dedicated atmosphere layer.
const BACKDROPS := {
	"GRANNY": ["pine_woodland", "#79855d", "#4a684f", "#274e36", "#869c86"],
	"AZCA01": ["aztec_city", "#c5ae72", "#456d53", "#254b37", "#9992a0"],
	"AZQ01": ["canopy", "#68724a", "#405c4a", "#3d5b46", "#7f9f76"],
	"AZQ02": ["canopy", "#506f44", "#395841", "#334f3b", "#708967"],
	"AZCASG05": ["canopy", "#435b32", "#30472e", "#435b38", "#5c7851"],
	"AZR01": ["high_canyon", "#705e8b", "#655578", "#353251", "#777096"],
	"VIQ02": ["fjord_exit", "#555f82", "#283d5a", "#192a54", "#465774"],
	"VICASG01": ["norse_hamlet", "#7d8197", "#5a6e86", "#566682", "#7388a7"],
	# The skating arena continues its own mirrored ice bowl in ArenaBackdrop.
	"VICASG04": ["ice_range", "#819eae", "#52738f", "#335367", "#829fb9"],
	"VICASG05": ["nordic_forest", "#5c6a50", "#536c61", "#2f4b43", "#788d7c"],
	# VIBOSS02 has a complete 3-D backdrop (sky112159): the keep and the ridgeline
	# share that native sky pass. A second foreground horizon cuts across the keep.
	"VIR01": ["ice_range", "#a2b2d0", "#687e9b", "#476a7b", "#8aacc8"],
	"ARCA01": ["domes", "#d3a773", "#c39c72", "#8b8870", "#d0b085"],
	"ARCASG01": ["field_dunes", "#c49c64", "#aea35c", "#bd8458", "#d3ad70"],
	"ARQ01": ["domes", "#bd9874", "#728063", "#8d7b64", "#bcab85"],
	"ARR01": ["domes", "#b49c6d", "#8b815d", "#627d6e", "#b29b89"],
	# The unlit skyline uses cool night tones to sit behind the moonlit streets.
	"TRCA01": ["gables", "#202b48", "#171f3b", "#293653", "#1c2948"],
	# The rugby pitch is enclosed by its original grassy berm; roofs beyond it cross the stands from pitch level.
	"TRQ01": ["arboretum", "#82966d", "#58775e", "#526d5c", "#9caf83"],
	"TRQ02": ["arboretum", "#303e51", "#192e42", "#263b4b", "#343f5b"],
	"TRR01": ["arboretum", "#2f4143", "#1c2a31", "#273736", "#3c5053"],
}

# Ground the skyline below steep courses. Weight moves the ridge elevation
# from the authored viewpoint toward the lowest native terrain.
const GROUNDED_VISTAS := {"AZR01": 0.0, "VIR01": 0.8}

# Continue the sand below the street district and the later overhead district.
const TERRAIN_APRONS := {"ARR01": [[1, 2], "#cba56a", "#b5ada4"]}

# The river places both its outdoor reaches and masonry vaults in native room 1.
# Match the opaque underside of the entrance tunnel and inner channel vault.
const HORIZON_ROOF_MATERIALS := {"TRR01": [283, 287]}

const PALETTES := {
	"garden": ["#667938", "#8da74a", "#ffd296", "#9a7b57"],
	"plaza": ["#a97744", "#397267", "#c4af77", "#8b714f"],
	"bank": ["#476431", "#6d882c", "#cfb06c", "#776f49"],
	"wharf": ["#85582f", "#4d504f", "#d9b98a", "#777665"],
	"deck": ["#6b543e", "#525769", "#d5b586", "#777665"],
	"court": ["#b17347", "#46767b", "#e0b579", "#8f6948"],
	"bath": ["#926443", "#387a82", "#f1c891", "#6c6059"],
	"alley": ["#4e3b31", "#414751", "#ffc077", "#514a4b"],
	"zoo_day": ["#546b3b", "#6a8f4a", "#dcc17f", "#8d8162"],
	"zoo_night": ["#4a654d", "#57745e", "#d3b784", "#675d54"],
}

# Exclude the verified water texture regions before selecting a floor.
const WATER_LEVELS := {"GRANNY": 1.14, "AZQ01": -0.176, "VICA01": -1.405,
	"VIQ01": -1.35, "ARCA04": -5.25, "TRQ01": -0.197, "TRQ02": -0.2, "TRR01": 5.0}

# Native skyline landmarks need a clear corridor through all three added
# landscape ranges. The AZQ01 snow-covered cone rises almost due east in the
# original sky layer. Settle the added jungle into foothills under both flanks.
# [world bearing (XZ), half width, transition width, maximum elevation (degrees)].
const LANDMARK_SIGHTLINES := {
	"AZQ01": [Vector2(1.0,-0.08), 24.0, 28.0, 1.20],
}

# Surveyed opaque grass slots only. Stone paths and painted marks use other
# slots, even on the same lawn. Keep this independent of review camera sites.
# [slots, root color, blade color, candidates per m², instance cap]
const GROUND_COVER := {
	"GRANNY": [[299], "#365625", "#68843b", 2.65, 500],
	"AZCA01": [[307], "#244c26", "#496d36", 2.25, 420],
	"AZQ01": [[1], "#355b2b", "#689230", 2.90, 680],
	"AZQ02": [[283], "#244620", "#587b35", 2.45, 330],
	"AZCASG05": [[252], "#426228", "#789546", 2.15, 330],
	"VICA01": [[231], "#716238", "#a99a57", 2.10, 470],
	"VIQ01": [[0], "#193c3e", "#315e58", 2.15, 420],
	"VIQ02": [[14], "#193c3e", "#315e58", 2.15, 320],
	"VICASG05": [[260], "#716139", "#9a8d4f", 1.95, 260],
	"ARQ01": [[4], "#515d23", "#7d873e", 2.35, 370],
	"ARQ02": [[235], "#515d23", "#7d873e", 2.35, 180],
	"TRCASG01": [[208], "#173832", "#386554", 1.85, 310],
	"TRQ01": [[0], "#3c5b35", "#6d8e43", 2.45, 490],
	"TRQ02": [[1], "#143b3d", "#366159", 2.15, 395],
	"TRR01": [[285], "#173c3d", "#386660", 1.90, 140],
	"CCINTRO": [[3], "#365625", "#68843b", 2.40, 440],
	"CCERACUT": [[207], "#365625", "#68843b", 2.40, 390],
	"CCAZIN01": [[0], "#244c26", "#496d36", 2.40, 190],
	"CCVIIN01": [[75], "#716238", "#a99a57", 2.10, 130],
	"CCEND": [[210], "#365625", "#68843b", 2.40, 405],
}

# Measured dry recesses away from the active path. Each group is one ceramic vessel.
const WALL_VESSELS := {
	"ARCA05": [
		[Vector3(1.215, 1.513, 19.115), 0.25, Color("#94816d"), Color("#538197"), 0.6],
		[Vector3(-0.248, 1.513, 19.801), 0.22, Color("#878778"), Color("#497177"), 2.3],
	],
}

