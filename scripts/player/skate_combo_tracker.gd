class_name SkateComboTracker
extends RefCounted
## Pure unit-testable combo/score tracker for Snowskate.
## Follows THPS-style rules adapted to Yiheyuan's cozy tone:
##   combo score = (sum of trick points) * (number of tricks)
##   repeated trick id decays: 100%, 75%, 50%, 25%, 10%
##   0.28s grace bank window on landing to chain press/ollie/grind
##   stumble drops only the active unbanked combo, never total_score

signal combo_changed
signal combo_landed(points: int, trick_count: int, best_broken: bool)
signal combo_stumbled(lost_points: int, reason: String)
signal flow_ready_changed(ready: bool)

const SkateTricksScript := preload("res://scripts/player/skate_tricks.gd")

const BANK_WINDOW := 0.28
const FLOW_DRAIN_PER_SEC := 1.8

var total_score: int = 0
var best_combo: int = 0
var last_land_points: int = 0
var tricks: Array[Dictionary] = []
var counts: Dictionary = {}
var in_combo: bool = false
var bank_timer: float = -1.0
var flow_meter: float = 0.0
var flow_ready: bool = false
var last_combo_names: PackedStringArray = []


func begin_trick(trick_id: String, display_name: String, base_points: int, score_mul: float = 1.0) -> int:
	in_combo = true
	bank_timer = -1.0
	var n: int = int(counts.get(trick_id, 0))
	counts[trick_id] = n + 1
	var factors: Array = SkateTricksScript.REPEAT_FACTORS
	var f: float = float(factors[mini(n, factors.size() - 1)])
	var eff_base := float(base_points) * score_mul
	tricks.append({
		"id": trick_id,
		"name": display_name,
		"base": eff_base,
		"held": 0.0,
		"factor": f,
		"points": int(round(eff_base * f)),
	})
	combo_changed.emit()
	return tricks.size() - 1


func add_hold(index: int, extra: float) -> void:
	if index < 0 or index >= tricks.size() or extra <= 0.0:
		return
	var t: Dictionary = tricks[index]
	t["held"] = float(t["held"]) + extra
	t["points"] = int(round((float(t["base"]) + float(t["held"])) * float(t["factor"])))
	tricks[index] = t
	combo_changed.emit()


func base_sum() -> int:
	var s := 0
	for t in tricks:
		s += int(t["points"])
	return s


func multiplier() -> int:
	return tricks.size()


func combo_score() -> int:
	return base_sum() * multiplier()


func combo_text() -> String:
	var names := PackedStringArray()
	for t in tricks:
		names.append(String(t["name"]))
	return " + ".join(names)


func start_bank_window() -> void:
	if in_combo:
		bank_timer = 0.0


func cancel_bank_window() -> void:
	bank_timer = -1.0


func tick(delta: float, hold_bank_open: bool = false) -> int:
	if in_combo and bank_timer >= 0.0 and not hold_bank_open:
		bank_timer += delta
		if bank_timer >= BANK_WINDOW:
			return land_now()
	if not in_combo and not flow_ready and flow_meter > 0.0:
		flow_meter = maxf(0.0, flow_meter - FLOW_DRAIN_PER_SEC * delta)
	return 0


func land_now() -> int:
	if not in_combo:
		return 0
	var pts := combo_score()
	var trick_cnt := tricks.size()
	var names := PackedStringArray()
	for t in tricks:
		names.append(String(t["name"]))
	last_combo_names = names
	total_score += pts
	var best_broken := pts > best_combo
	if best_broken:
		best_combo = pts
	last_land_points = pts
	var was_ready := flow_ready
	flow_meter = minf(100.0, flow_meter + clampf(float(pts) / 90.0, 5.0, 45.0))
	if flow_meter >= 100.0:
		flow_ready = true
		if not was_ready:
			flow_ready_changed.emit(true)
	_clear()
	combo_landed.emit(pts, trick_cnt, best_broken)
	return pts


func stumble(reason: String) -> int:
	var lost := combo_score()
	var was_ready := flow_ready
	flow_meter *= 0.35
	flow_ready = false
	if was_ready:
		flow_ready_changed.emit(false)
	_clear()
	combo_stumbled.emit(lost, reason)
	return lost


func consume_flow() -> bool:
	if not flow_ready:
		return false
	flow_ready = false
	flow_meter = 0.0
	flow_ready_changed.emit(false)
	return true


func reset() -> void:
	total_score = 0
	best_combo = 0
	last_land_points = 0
	last_combo_names = PackedStringArray()
	var was_ready := flow_ready
	flow_meter = 0.0
	flow_ready = false
	if was_ready:
		flow_ready_changed.emit(false)
	_clear()


func _clear() -> void:
	tricks.clear()
	counts.clear()
	in_combo = false
	bank_timer = -1.0
	combo_changed.emit()


static func format_points(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out
