class_name SkateGapManager
extends Node3D
## Phase 4 Named Gap detector harmonized with Kunming Lake Hanbaiyu rails and P2 PentatonicTrack.
## Detects 4 signature freestyle gaps and feeds them into SkateStateModule's combo tracker,
## MinimalHUD corner toast, and SoundscapeManager's pentatonic chime.

signal gap_cleared(gap_id: String, gap_name: String, points: int)

const GAP_COOLDOWN := 4.0

const GAP_DEFS := [
	{"id": "terrace_stairs_gap", "name": "跃阶飞渡", "points": 260},
	{"id": "embankment_rail_transfer", "name": "御岸连滑", "points": 280},
	{"id": "kicker_to_coping", "name": "踏雪登栏", "points": 240},
	{"id": "pentatonic_arc_air", "name": "冰灯飞渡", "points": 220},
]

var _walker: WalkerController = null
var _skate: SkateStateModule = null
var _hud: Node = null
var _soundscape: Node = null

var _clock: float = 0.0
var _cooldowns: Dictionary = {}
var _cleared_history: Array[String] = []

var _last_rail_id: String = ""
var _last_rail_time: float = -99.0
var _north_kicker_time: float = -99.0
var _arc_kicker_time: float = -99.0


func _ready() -> void:
	name = "SkateGapManager"
	add_to_group("skate_gap_manager")


func bind_systems(walker: Node, hud: Node = null, soundscape: Node = null) -> void:
	_walker = walker as WalkerController
	_skate = _walker.get_node_or_null("SkateStateModule") as SkateStateModule if _walker != null else null
	_hud = hud
	_soundscape = soundscape


func get_gap_definitions() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for d in GAP_DEFS:
		out.append((d as Dictionary).duplicate())
	return out


func get_cleared_gaps() -> Array[String]:
	return _cleared_history.duplicate()


func reset_gaps() -> void:
	_cooldowns.clear()
	_cleared_history.clear()
	_last_rail_id = ""
	_last_rail_time = -99.0
	_north_kicker_time = -99.0
	_arc_kicker_time = -99.0


func _physics_process(delta: float) -> void:
	_clock += delta
	if _walker == null or _skate == null or not is_instance_valid(_walker) or not is_instance_valid(_skate):
		return
	if not _skate.is_skating() or _skate.is_stumbling():
		return

	var pos := _walker.global_position
	var pos_xz := Vector2(pos.x, pos.z)
	var airborne := _skate.is_airborne()
	var grinding := _skate.is_grinding()

	# Track launches from the 2 unified P2-to-rail flow kickers
	if pos_xz.distance_to(Vector2(12.0, -15.2)) <= 3.0:
		_north_kicker_time = _clock
	if pos_xz.distance_to(Vector2(27.8, -34.4)) <= 3.0:
		_arc_kicker_time = _clock

	# 1. pentatonic_arc_air: big air off FlowKicker_ArcMid inside the P2 lantern sweep
	if airborne and (_clock - _arc_kicker_time <= 2.2):
		var pose := _skate.get_pose_state()
		var air_h := float(pose.get("air_height", -1.0))
		if air_h >= 0.38 or pos.y >= -0.78:
			_trigger_gap("pentatonic_arc_air")
			_arc_kicker_time = -99.0

	# 2. terrace_stairs_gap (airborne over TerraceIceStairs)
	if airborne and pos.x >= 3.2 and pos.x <= 6.8 and pos.z >= -70.6 and pos.z <= -67.2 and pos.y > -0.95:
		_trigger_gap("terrace_stairs_gap")

	# Rail-based gaps & transfers
	if grinding:
		var cur_rail := _skate.get_active_rail_id()
		if not cur_rail.is_empty():
			# 3. kicker_to_coping: FlowKicker_NorthEntry -> EastIceCoping_GrindRail
			if cur_rail == "EastIceCoping_GrindRail" and (_clock - _north_kicker_time <= 3.8):
				_trigger_gap("kicker_to_coping")
				_north_kicker_time = -99.0

			if not _last_rail_id.is_empty() and cur_rail != _last_rail_id:
				var dt_rail := _clock - _last_rail_time
				# 2B. terrace_stairs_gap via SouthEast <-> SouthWest coping transfer
				if dt_rail <= 4.0 and (
					(_last_rail_id == "TerraceSouthEastIceCoping_GrindRail" and cur_rail == "TerraceSouthWestIceCoping_GrindRail")
					or (_last_rail_id == "TerraceSouthWestIceCoping_GrindRail" and cur_rail == "TerraceSouthEastIceCoping_GrindRail")
				):
					_trigger_gap("terrace_stairs_gap")
				# 4. embankment_rail_transfer: EastIceCoping <-> TerraceEastIceCoping
				elif dt_rail <= 4.5 and (
					(_last_rail_id == "EastIceCoping_GrindRail" and cur_rail == "TerraceEastIceCoping_GrindRail")
					or (_last_rail_id == "TerraceEastIceCoping_GrindRail" and cur_rail == "EastIceCoping_GrindRail")
				):
					_trigger_gap("embankment_rail_transfer")

			_last_rail_id = cur_rail
			_last_rail_time = _clock


func _trigger_gap(gap_id: String) -> void:
	var ready_at := float(_cooldowns.get(gap_id, -99.0))
	if _clock < ready_at:
		return
	var def: Dictionary = {}
	for d in GAP_DEFS:
		if String(d["id"]) == gap_id:
			def = d
			break
	if def.is_empty():
		return
	_cooldowns[gap_id] = _clock + GAP_COOLDOWN
	var gname := String(def["name"])
	var gpts := int(def["points"])
	_cleared_history.append(gap_id)
	if _skate != null:
		_skate.notify_named_gap(gap_id, gname, gpts)
	if _hud != null and _hud.has_method("show_gap_toast"):
		_hud.call("show_gap_toast", gname, gpts)
	if _soundscape != null and _soundscape.has_method("play_skate_gap"):
		_soundscape.call("play_skate_gap")
	gap_cleared.emit(gap_id, gname, gpts)
