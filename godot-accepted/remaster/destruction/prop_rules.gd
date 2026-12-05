extends RefCounted
## Authored breakable prop identities shared by both bundled language editions.

# Section-1 offsets distinguish instances with a repeated source_id. The
# original box collider and hit transition 3 -> 377 identify the ACME family.
# ARQ02 and AZQ01 include spawn prototypes whose inherited transition matches.
const WOOD_CHUNKS := {
	"ARBOSS01": [100619, 106839, 137591, 145209, 145456],
	"ARCA01": [84429, 106513, 106650, 106787, 106924],
	"ARQ01": [78404, 95526, 95805, 96084],
	"ARQ02": [17843, 78756],
	"ARR01": [42149, 42865, 43061, 43257, 67064],
	"AZBOSS01": [103032, 120411, 141822, 149091, 149327],
	"AZCA01": [20482, 21219, 21457, 21712, 21967],
	"AZQ01": [43691, 44533, 44795, 45076, 45340],
	"AZR01": [30044, 30788, 30976, 58655, 69905],
	"TRBOSS01": [81145, 112352, 112560, 112768, 128980],
	"TRCA01": [53217, 53927, 54064, 54201, 54338],
	"TRQ01": [82522, 98218, 98469, 98720, 98971],
	"TRQ02": [78740, 79417, 80094, 80771, 116815],
	"TRR01": [13341, 14077, 14276, 14475, 14674],
	"VIBOSS01": [23769, 24449, 25126, 115081, 128049],
	"VICA01": [19990, 20848, 21047, 21246, 21445],
	"VIQ01": [74858, 75538, 76215, 120992, 132974],
	"VIR01": [15709, 16463, 16659, 16855, 17051],
}
# Event 247 enters the shattering animation in all three vase rooms.
# The room controller uses event 341 to set an already-broken pose.
const CERAMIC_CHUNKS := {
	"ARCASG02": [71146, 71992, 72126, 72260, 81851, 82697, 82831, 82965, 83099,
		89901, 90747, 90881, 91015, 91149, 91283],
}

# The Aztec clay jars share the ACME hit state, but have their own
# collider, loot and removal script. The minigame copies can stay in 331.
const AZTEC_JAR_CHUNKS := {
	"AZCA01": [68837, 69462, 69658, 69864, 70070, 70276, 70482, 70688, 71464, 71670, 71876, 72604, 72810],
	"AZBOSS01": [93568, 98907, 99064, 99486, 104284, 104441, 104598, 104755, 117504, 117661, 120647,
		120804, 124574, 124731, 137076, 137233, 137390, 137547, 144264, 144421, 159612, 159769],
	"AZCASG02": [68733, 69169, 69303, 69631, 77158, 77292, 77426, 77583, 86395, 86663, 86820,
		87245, 88809, 88943, 89077, 89211],
	"AZCASG04": [79074, 79687, 79844, 80001],
}

# The carved baboon containers can enter state 377 without actually breaking.
# Their controller removes the intact original only after the attack is accepted.
const BABOON_STONE_CHUNKS := {"AZQ01": [74553, 75274, 75424, 75574]}

const WOOD := {"kind": "wood", "intact": [2, 331, 362, 463], "fracture": [377, 380], "shatter_on_removal": true}
const CERAMIC := {"kind": "ceramic", "intact": [2], "fracture": [383]}
# Some native types remove themselves in the same tick as their last state.
const AZTEC_JAR := {"kind": "ceramic", "intact": [3, 331], "fracture": [377, 394], "shatter_on_removal": true}

const BABOON_STONE := {"kind": "stone", "intact": [2, 3], "fracture": [], "shatter_on_removal": true,
	"removed_with_progress": [172, 178]}
const NATIVE_PROGRESS_BITS := 500

static func native_profile(scene: String, actor: Dictionary) -> Dictionary:
	var chunk := int(actor.get("source_chunk", -1))
	if chunk < 0 or bool(actor.get("player", false)):
		return {}
	if chunk in WOOD_CHUNKS.get(scene, []):
		return WOOD
	if chunk in CERAMIC_CHUNKS.get(scene, []):
		return CERAMIC
	if chunk in AZTEC_JAR_CHUNKS.get(scene, []):
		return AZTEC_JAR
	if chunk in BABOON_STONE_CHUNKS.get(scene, []):
		return BABOON_STONE
	return {}

# Some authored quests also clear intact props after a separate objective.
static func native_progress_removed(profile: Dictionary, game_data: PackedByteArray) -> bool:
	var prerequisite_bits: Array = profile.get("removed_with_progress", [])
	if prerequisite_bits.is_empty():
		return false
	for bit: int in prerequisite_bits:
		var offset := NATIVE_PROGRESS_BITS + (bit >> 3)
		if offset >= game_data.size() or (int(game_data[offset]) & (1 << (bit & 7))) == 0:
			return false
	return true
