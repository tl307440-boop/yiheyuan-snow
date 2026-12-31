class_name SkateTricks
extends RefCounted
## Pure trick definition table and landing spin helpers for Snowskate.
## Independent of SceneTree so it can be unit-tested headless.

const FLIPS := {
	"": {"id": "kickflip", "name": "尖翻", "points": 100, "dur": 0.52, "roll": TAU, "yaw": 0.0, "drop": -0.10},
	"left": {"id": "kickflip", "name": "尖翻", "points": 100, "dur": 0.52, "roll": TAU, "yaw": 0.0, "drop": -0.10},
	"right": {"id": "heelflip", "name": "跟翻", "points": 100, "dur": 0.52, "roll": -TAU, "yaw": 0.0, "drop": -0.10},
	"down": {"id": "pop_shove_it", "name": "扫板", "points": 120, "dur": 0.50, "roll": 0.0, "yaw": PI, "drop": -0.08},
	"up": {"id": "treflip", "name": "360尖翻", "points": 350, "dur": 0.60, "roll": TAU, "yaw": TAU, "drop": -0.12},
}

const GRABS := {
	"": {"id": "indy_grab", "name": "印第抓板", "points": 180, "rate": 120.0},
	"right": {"id": "indy_grab", "name": "印第抓板", "points": 180, "rate": 120.0},
	"left": {"id": "melon_grab", "name": "侧腰抓板", "points": 180, "rate": 120.0},
	"up": {"id": "nose_grab", "name": "板头抓板", "points": 220, "rate": 120.0},
	"down": {"id": "tail_grab", "name": "板尾抓板", "points": 220, "rate": 120.0},
}

const GRINDS := {
	"": {"id": "boardslide", "name": "汉白玉板滑", "points": 150, "rate": 150.0, "board_yaw_deg": 85.0},
	"left": {"id": "boardslide", "name": "汉白玉板滑", "points": 150, "rate": 150.0, "board_yaw_deg": 85.0},
	"right": {"id": "boardslide", "name": "汉白玉板滑", "points": 150, "rate": 150.0, "board_yaw_deg": 85.0},
	"up": {"id": "grind_5050", "name": "50-50直滑", "points": 120, "rate": 150.0, "board_yaw_deg": 0.0},
	"down": {"id": "grind_5050", "name": "50-50直滑", "points": 120, "rate": 150.0, "board_yaw_deg": 0.0},
}

const PRESSES := {
	"tail_press": {"id": "tail_press", "name": "尾压滑行", "points": 100, "rate": 110.0, "pitch_deg": 14.0},
	"nose_press": {"id": "nose_press", "name": "头压滑行", "points": 130, "rate": 110.0, "pitch_deg": -14.0},
}

const REVERT := {"id": "auto_revert", "name": "雪雾回身", "points": 100}
const SPIN_ASSISTED := {"id": "spin_360", "name": "360°回旋", "points": 250, "dur": 0.62}
const SPECIAL := {"id": "lotus_treflip", "name": "雪舞回旋360", "points": 1500, "dur": 0.72, "roll": TAU * 2.0, "yaw": TAU, "drop": -0.13}
const SPINS := {180: 100, 360: 250, 540: 500, 720: 800, 900: 1200, 1080: 1600}
const REPEAT_FACTORS := [1.0, 0.75, 0.5, 0.25, 0.1]


static func resolve_flip(dir: String) -> Dictionary:
	return FLIPS.get(dir, FLIPS[""])


static func resolve_flip_by_id(trick_id: String) -> Dictionary:
	if trick_id == String(SPECIAL["id"]):
		return SPECIAL
	for k in FLIPS.keys():
		var d: Dictionary = FLIPS[k]
		if String(d["id"]) == trick_id:
			return d
	return {}


static func resolve_grab(dir: String) -> Dictionary:
	return GRABS.get(dir, GRABS[""])


static func resolve_grab_by_id(trick_id: String) -> Dictionary:
	for k in GRABS.keys():
		var d: Dictionary = GRABS[k]
		if String(d["id"]) == trick_id:
			return d
	return {}


static func resolve_grind(dir: String) -> Dictionary:
	return GRINDS.get(dir, GRINDS[""])


static func resolve_press(kind: String) -> Dictionary:
	return PRESSES.get(kind, PRESSES["tail_press"])


static func is_flip_id(trick_id: String) -> bool:
	return not resolve_flip_by_id(trick_id).is_empty()


static func is_grab_id(trick_id: String) -> bool:
	return not resolve_grab_by_id(trick_id).is_empty()


static func quantize_half_turns(spin_deg: float) -> int:
	return int(round(spin_deg / 180.0))


static func landing_spin_error_deg(spin_deg: float) -> float:
	var half_turns := quantize_half_turns(spin_deg)
	return absf(spin_deg - float(half_turns) * 180.0)


static func landing_spin_quality(spin_deg: float) -> String:
	var err := landing_spin_error_deg(spin_deg)
	if err <= 35.0:
		return "clean"
	if err <= 55.0:
		return "sketchy"
	return "stumble"


static func spin_points(half_turns: int) -> int:
	var n := absi(half_turns)
	if n <= 0:
		return 0
	var key := mini(n * 180, 1080)
	return int(SPINS.get(key, SPINS[1080]))


static func spin_name(half_turns: int) -> String:
	var n := absi(half_turns)
	if n <= 0:
		return ""
	var prefix := "正转 " if half_turns > 0 else "反转 "
	return "%s%d°" % [prefix, n * 180]
