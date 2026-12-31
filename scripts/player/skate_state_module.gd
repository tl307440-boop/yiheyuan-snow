class_name SkateStateModule
extends Node
## Wheelless Snowskate locomotion & FX module for Yiheyuan Snow.
## Mounted under WalkerController; walk locomotion stays in walker_controller.gd
## and seating stays decoupled in BenchSitController.
## Supports riding Snowskate.glb (0.82m x 0.22m, origin top-center) across BOTH
## Kunming Lake ice and outdoor snow roads via [R] mount/dismount, with push impulses,
## synchronized board/body carve banking, side-slide snow braking, spray particles,
## and a 90-node twin-groove Decal track pool.

signal skate_prompt_changed(visible: bool, prompt_text: String)
signal trick_started(trick_name: String)
signal skate_landed(is_perfect: bool)
signal carve_changed(lean_ratio: float)
signal skate_mounted(from_runup: bool)
signal skate_dismounted()
signal ribbon_toast_requested(text: String, accent: Color)
signal combo_changed()
signal combo_landed(points: int, trick_count: int)
signal combo_stumbled(lost_points: int, reason: String)
signal balance_changed(kind: String, value: float, active: bool)
signal auto_revert_started(spin_deg: float)
signal stumbled(reason: String)
signal flow_ready_changed(ready: bool)

enum Mode { WALK, MOUNTING, GLIDE, JUMP_1, TRICK, COAST_OFF, GRIND, DISMOUNTING, PRESS, STUMBLE }
enum SubState { NONE, SKATE_GROUND, SKATE_AIR, SKATE_GRIND }

const ICE_GROUP := "ice_surface"
const GRIND_GROUP := "ice_grind_rail"
const PROMPT_MOUNT := "[R] 踏上雪地滑板"
const PROMPT_DISMOUNT := "[W]蹬雪 [A/D]压弯 [S]刹 [Ctrl]压板 [Space]跳 [R]下板"
const PROMPT_AIR := "[Space]二段跳 [LMB/E]翻板 [RMB/F]抓板 [A/D]空转 [Q]360°"
const PROMPT_GRIND := "[A/D]平衡 [A/D+Space]方向跳离 [R]下板"
const PROMPT_PRESS := "[W/S]压板平衡 [Space]衔接起跳 [R]下板"

const SNOWSKATE_GLB := "res://TripoModels/Snowskate/Snowskate.glb"
const SNOWSKATE_FALLBACK_GLB := "res://assets/models/props/Snowskate.glb"
const ICE_CREAK := "res://assets/audio/ambience/ice_creak_01.wav"
const SNOW_PACK := "res://assets/audio/ui/snow_pack.wav"
const IceSurface := preload("res://scripts/world/ice_surface_query.gd")
const GrindRailScript := preload("res://scripts/world/grind_rail.gd")
const SnowTrailPainterScript := preload("res://scripts/player/snow_trail_painter.gd")
const IceRibbonDrawerScript := preload("res://scripts/player/ice_ribbon_drawer.gd")
const SkateTricksScript := preload("res://scripts/player/skate_tricks.gd")
const SkateComboTrackerScript := preload("res://scripts/player/skate_combo_tracker.gd")

const SNOWSKATE_DECK_Y := 0.024
const STANCE_YAW_RAD := -0.95993109 # -55 deg: 55-deg standard duck snowboard stance, left foot leads nose (-Z)
const TRACK_POOL_SIZE := 90

const SURFACE_PARAMS := {
	"ice": {
		"fwd_drag": 0.12,
		"lat_grip_flat": 1.65,
		"lat_grip_edge": 5.50,
		"rebound_eff": 0.24,
		"brake_decel": 5.60,
		"cruise": 6.40,
		"sprint": 8.00,
		"accel": 6.00,
	},
	"snow": {
		"fwd_drag": 0.48,
		"lat_grip_flat": 3.25,
		"lat_grip_edge": 8.60,
		"rebound_eff": 0.32,
		"brake_decel": 7.80,
		"cruise": 5.10,
		"sprint": 6.20,
		"accel": 5.00,
	},
	"stone": {
		"fwd_drag": 1.55,
		"lat_grip_flat": 4.60,
		"lat_grip_edge": 9.40,
		"rebound_eff": 0.10,
		"brake_decel": 8.60,
		"cruise": 4.10,
		"sprint": 4.80,
		"accel": 4.20,
	},
}

@export var max_speed_mul: float = 2.1
@export var accel: float = 5.4
@export var ice_drag: float = 0.14
@export var snow_drag: float = 0.56
@export var carve_grip: float = 5.6
@export var ollie_speed: float = 4.45
@export var double_jump_speed: float = 4.35
@export var auto_level_height: float = 0.60
@export var trick_lift: float = 1.80
@export var hang_gravity_scale: float = 0.46
@export var hang_seconds: float = 0.36
@export var coast_off_seconds: float = 0.65
@export var perfect_boost: float = 1.12
@export var perfect_boost_seconds: float = 1.4
@export var coyote_seconds: float = 0.12
@export var casual_assist: bool = false
@export var max_ollie_charge_seconds: float = 0.25
@export var max_ollie_charge_mul: float = 1.18
@export var stumble_seconds: float = 0.45
@export var revert_seconds: float = 0.35

var walker: WalkerController
var combo: SkateComboTrackerScript
var mode: Mode = Mode.WALK
var sub_state: SubState = SubState.NONE
var on_ice: bool = false
var on_snow: bool = false
var can_skate_here: bool = false
var surface_kind: String = "snow"
var lean_ratio: float = 0.0
var heading_yaw: float = 0.0
var snow_mask: float = 0.0
var braking: bool = false
var pushing: bool = false
var v_fwd: float = 0.0
var lateral_slip: float = 0.0
var edging: float = 0.0
var angular_vel: float = 0.0
var speed_norm: float = 0.0
var ground_normal: Vector3 = Vector3.UP

var _ice_ray: RayCast3D
var _board_col: CollisionShape3D
var _mount: Node3D
var _board: Node3D
var _is_snowskate: bool = true
var _spray_l: GPUParticles3D
var _spray_r: GPUParticles3D
var _burst: GPUParticles3D
var _sparks: GPUParticles3D
var _double_jump_ring: GPUParticles3D
var _grind_ice_chips: GPUParticles3D
var _scrape_player: AudioStreamPlayer3D
var _oneshot_player: AudioStreamPlayer3D
var _snow_painter: SnowTrailPainterScript
var _ice_ribbon: IceRibbonDrawerScript
var _soundscape_ref: Node = null

var _track_pool_root: Node3D
var _track_decals: Array[Decal] = []
var _track_cursor: int = 0
var _track_total: int = 0
var _track_accum_dist: float = 0.0
var _track_albedo: Texture2D
var _track_normal: Texture2D

var _prompt_visible: bool = false
var _prompt_text: String = ""
var _heading: Vector3 = Vector3.FORWARD
var _coyote: float = 0.0
var _air_used_trick: bool = false
var _double_jump_used: bool = false
var _air_trick_count: int = 0
var _trick_name: String = ""
var _trick_t: float = 0.0
var _trick_dur: float = 0.62
var _air_spin_yaw: float = 0.0
var _spin_start_yaw: float = 0.0
var _spin_target_yaw: float = 0.0
var _used_assisted_spin: bool = false
var _air_spin_accum_deg: float = 0.0
var _board_flip_roll: float = 0.0
var _flip_start_roll: float = 0.0
var _flip_target_roll: float = 0.0
var _board_flip_yaw: float = 0.0
var _flip_start_yaw: float = 0.0
var _flip_target_yaw: float = 0.0
var _flip_busy_left: float = 0.0
var _flip_drop_amp: float = 0.10
var _board_flip_drop: float = 0.0
var _grab_blend: float = 0.0
var _grab_hold_left: float = 0.0
var _grab_kind: String = ""
var _grab_idx: int = -1
var _grab_input_held: bool = false
var _grab_min_left: float = 0.0
var _grab_source_mouse: bool = false
var _auto_leveling: bool = false
var _air_height_above_ground: float = 0.0
var _djump_ring_left: float = 0.0
var _land_burst_left: float = 0.0
var _last_land_auto_leveled: bool = false
var _last_land_touch_err: float = 0.0
var _last_land_quality: String = "clean"
var _hang_left: float = 0.0
var _coast_left: float = 0.0
var _boost_left: float = 0.0
var _mount_t: float = 0.0
var _dismount_t: float = 0.0
var _push_cooldown: float = 0.0
var _push_anim_left: float = 0.0
var _brake_yaw_visual: float = 0.0
var _was_on_floor: bool = true
var _jump_buffer: float = 0.0
var _mount_lock: float = 0.0
var _mesh_lean: float = 0.0
var _active_grind_rail: GrindRailScript = null
var _grind_offset: float = 0.0
var _grind_sign: float = 1.0
var _grind_speed: float = 3.4
var _grind_cooldown: float = 0.0
var _grind_board_yaw: float = 0.0
var _grind_kind: String = "boardslide"
var _grind_target_yaw: float = deg_to_rad(85.0)
var _grind_idx: int = -1
var _grind_bal: float = 0.0
var _grind_bal_v: float = 0.0
var _grind_t: float = 0.0
var _press_kind: String = ""
var _press_idx: int = -1
var _press_pitch_rad: float = 0.0
var _press_bal: float = 0.0
var _press_bal_v: float = 0.0
var _press_t: float = 0.0
var _press_via_ctrl: bool = false
var _revert_left: float = 0.0
var _revert_start_yaw: float = 0.0
var _revert_yaw_visual: float = 0.0
var _stumble_left: float = 0.0
var _stumble_reason: String = ""
var _was_climbing_ramp: bool = false
var _now: float = 0.0
var _buf: Dictionary = {"flip": -1.0, "grab": -1.0, "grind": -1.0}
var _dir_hist: Array = []
var _crouch_charging: bool = false
var _crouch_charge_t: float = 0.0
var _pending_ollie_charge: float = 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	combo = SkateComboTrackerScript.new()
	combo.combo_changed.connect(func() -> void:
		combo_changed.emit()
	)
	combo.combo_landed.connect(func(pts: int, cnt: int, _best: bool) -> void:
		combo_landed.emit(pts, cnt)
		var sc_cb := _get_soundscape()
		if sc_cb != null and sc_cb.has_method("play_skate_combo_bank"):
			sc_cb.call("play_skate_combo_bank", pts, cnt, combo.flow_ready)
	)
	combo.combo_stumbled.connect(func(lost: int, reason: String) -> void:
		combo_stumbled.emit(lost, reason)
	)
	combo.flow_ready_changed.connect(func(ready: bool) -> void:
		flow_ready_changed.emit(ready)
	)
	walker = get_parent() as WalkerController
	_ensure_nodes()
	_build_board_visual()
	_snow_painter = SnowTrailPainterScript.new()
	add_child(_snow_painter)
	_ice_ribbon = IceRibbonDrawerScript.new()
	add_child(_ice_ribbon)
	_ice_ribbon.ribbon_toast_requested.connect(func(txt: String, col: Color) -> void:
		ribbon_toast_requested.emit(txt, col)
	)
	_set_board_visible(false)
	if walker != null:
		heading_yaw = walker.rotation.y
		_heading = Vector3(-sin(heading_yaw), 0.0, -cos(heading_yaw))


func owns_movement() -> bool:
	return mode != Mode.WALK


func is_skating() -> bool:
	return mode != Mode.WALK


func get_sub_state() -> SubState:
	return sub_state


func is_airborne() -> bool:
	return sub_state == SubState.SKATE_AIR


func is_grinding() -> bool:
	return sub_state == SubState.SKATE_GRIND


func is_double_jump_ring_active() -> bool:
	return _djump_ring_left > 0.0 or (_double_jump_ring != null and _double_jump_ring.emitting)


func get_last_land_info() -> Dictionary:
	return {
		"auto_leveled": _last_land_auto_leveled,
		"touch_err": _last_land_touch_err,
		"quality": _last_land_quality,
		"burst_active": _land_burst_left > 0.0 or (_burst != null and _burst.emitting),
	}


func get_air_spin_yaw() -> float:
	return _air_spin_yaw


func get_revert_yaw_visual() -> float:
	return _revert_yaw_visual


func get_press_pitch_rad() -> float:
	return _press_pitch_rad


func get_combo_tracker() -> SkateComboTrackerScript:
	return combo


func is_pressing() -> bool:
	return mode == Mode.PRESS


func is_stumbling() -> bool:
	return mode == Mode.STUMBLE


func get_stumble_reason() -> String:
	return _stumble_reason


func get_grind_kind() -> String:
	return _grind_kind


func get_grind_board_yaw() -> float:
	return _grind_board_yaw


func get_active_rail_id() -> String:
	if _active_grind_rail != null and is_instance_valid(_active_grind_rail):
		return _active_grind_rail.rail_id
	return ""


func notify_pentatonic_lantern(note_name: String, _lantern_combo: int, harmonic_played: bool) -> void:
	if not is_skating() or combo == null or mode == Mode.STUMBLE:
		return
	var cn_map := {"C": "宫", "D": "商", "E": "角", "G": "徵", "A": "羽"}
	var cn_note := String(cn_map.get(note_name, note_name))
	combo.begin_trick("penta_%s" % note_name, "冰灯·%s" % cn_note, 180 if harmonic_played else 90)
	if mode == Mode.GLIDE:
		combo.start_bank_window()


func notify_named_gap(gap_id: String, gap_name: String, points: int) -> void:
	if not is_skating() or combo == null or mode == Mode.STUMBLE:
		return
	combo.begin_trick("gap_%s" % gap_id, "飞跃·%s" % gap_name, points)
	if mode == Mode.GLIDE:
		combo.start_bank_window()


func get_grind_open_side() -> Vector3:
	if _active_grind_rail != null and is_instance_valid(_active_grind_rail):
		return _active_grind_rail.open_side_world
	return Vector3.ZERO


func set_particles_frozen(frozen: bool) -> void:
	var spd := 0.0 if frozen else 1.0
	for p in [_spray_l, _spray_r, _burst, _sparks, _double_jump_ring, _grind_ice_chips]:
		if p != null and is_instance_valid(p):
			p.speed_scale = spd


func get_brake_yaw_visual() -> float:
	return _brake_yaw_visual


func is_using_snowskate() -> bool:
	return _is_snowskate


func get_track_count() -> int:
	if _snow_painter != null:
		return _snow_painter.get_stamp_count()
	return _track_total


func get_snow_painter() -> SnowTrailPainterScript:
	return _snow_painter


func get_ice_ribbon() -> IceRibbonDrawerScript:
	return _ice_ribbon


func is_on_ice_for_ribbon() -> bool:
	return on_ice and not _is_photo_mode_active()


func _is_photo_mode_active() -> bool:
	return walker != null and walker.has_method("is_photo_mode_active") and bool(walker.call("is_photo_mode_active"))


func _get_soundscape() -> Node:
	if _soundscape_ref == null or not is_instance_valid(_soundscape_ref):
		_soundscape_ref = get_tree().get_first_node_in_group("soundscape_manager")
	return _soundscape_ref


func get_active_track_decals() -> int:
	var n := 0
	for d in _track_decals:
		if d != null and is_instance_valid(d) and d.visible:
			n += 1
	return n


func get_planar_speed() -> float:
	if walker == null:
		return 0.0
	return Vector2(walker.velocity.x, walker.velocity.z).length()


func get_board_visual_origin() -> Vector3:
	var h := SNOWSKATE_DECK_Y if _is_snowskate else 0.092
	if _mount != null:
		return _mount.global_position + Vector3(0.0, h, 0.0)
	if walker != null:
		return walker.global_position + Vector3(0.0, h, 0.0)
	return Vector3.ZERO


func get_board_axis() -> Vector3:
	if _mount != null:
		var axis := -_mount.global_transform.basis.z if _is_snowskate else _mount.global_transform.basis.z
		axis.y = 0.0
		if axis.length_squared() > 0.0001:
			return axis.normalized()
	if walker != null:
		return Vector3(-sin(heading_yaw), 0.0, -cos(heading_yaw))
	return Vector3(0.0, 0.0, -1.0)


func get_pose_state() -> Dictionary:
	return {
		"skating": is_skating(),
		"snowskate": _is_snowskate,
		"mode": int(mode),
		"sub_state": int(sub_state),
		"mounting": mode == Mode.MOUNTING,
		"dismounting": mode == Mode.DISMOUNTING,
		"trick": _trick_name,
		"trick_t": _trick_t,
		"trick_dur": _trick_dur,
		"trick_u": clampf(_trick_t / maxf(_trick_dur, 0.01), 0.0, 1.0) if not _trick_name.is_empty() else 0.0,
		"grab": _grab_blend,
		"grab_kind": _grab_kind,
		"spin_yaw": _air_spin_yaw,
		"board_flip": _board_flip_roll,
		"board_flip_yaw": _board_flip_yaw,
		"double_jump_used": _double_jump_used,
		"auto_leveling": _auto_leveling,
		"air_height": _air_height_above_ground,
		"grind_rail_id": _active_grind_rail.rail_id if _active_grind_rail != null else "",
		"grind_kind": _grind_kind if mode == Mode.GRIND else "",
		"crouch_charge": clampf(_crouch_charge_t / maxf(max_ollie_charge_seconds, 0.05), 0.0, 1.0) if _crouch_charging else 0.0,
		"press_pitch": _press_pitch_rad,
		"press_kind": _press_kind if mode == Mode.PRESS else "",
		"stumble": clampf(_stumble_left / maxf(stumble_seconds, 0.05), 0.0, 1.0) if mode == Mode.STUMBLE else 0.0,
		"revert": clampf(_revert_left / maxf(revert_seconds, 0.05), 0.0, 1.0) if _revert_left > 0.0 else 0.0,
		"combo_score": combo.combo_score() if combo != null else 0,
		"combo_mult": combo.multiplier() if combo != null else 0,
		"lean": lean_ratio,
		"carve": lean_ratio,
		"braking": braking,
		"pushing": _push_anim_left > 0.0,
		"grind": sub_state == SubState.SKATE_GRIND,
		"air": sub_state == SubState.SKATE_AIR,
		"on_ice": on_ice,
		"snow": snow_mask,
		"surface_mode": surface_kind,
		"speed_norm": speed_norm,
		"v_fwd": v_fwd,
		"slip": lateral_slip,
		"edging": edging,
		"ang_vel": angular_vel,
		"vy": walker.velocity.y if walker != null else 0.0,
		"speed": get_planar_speed(),
	}


func handle_unhandled_input(event: InputEvent) -> bool:
	if walker == null:
		return false
	# Always allow grab button releases so input state never sticks across state/mode changes
	if event is InputEventMouseButton:
		var mb_rel := event as InputEventMouseButton
		if mb_rel.button_index == MOUSE_BUTTON_RIGHT and not mb_rel.pressed:
			if _grab_source_mouse:
				_grab_input_held = false
				_grab_source_mouse = false
	elif event is InputEventKey:
		var k_rel := event as InputEventKey
		if (k_rel.keycode == KEY_F or k_rel.physical_keycode == KEY_F) and not k_rel.pressed:
			if not _grab_source_mouse:
				_grab_input_held = false
		if (k_rel.keycode == KEY_SPACE or k_rel.physical_keycode == KEY_SPACE) and not k_rel.pressed:
			if _crouch_charging:
				_crouch_charging = false
				_pending_ollie_charge = clampf(_crouch_charge_t / maxf(max_ollie_charge_seconds, 0.05), 0.0, 1.0)
				_crouch_charge_t = 0.0
				_jump_buffer = 0.14
				return true

	if _ice_ribbon != null and _ice_ribbon.handle_unhandled_input(event, is_on_ice_for_ribbon(), _is_photo_mode_active()):
		return true
	if not walker.is_movement_enabled:
		return false
	if _blocked_by_other_interact():
		return false

	var is_air := sub_state == SubState.SKATE_AIR or mode == Mode.JUMP_1 or mode == Mode.TRICK

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and is_air and mode != Mode.WALK and mode != Mode.MOUNTING and mode != Mode.DISMOUNTING:
			if mb.button_index == MOUSE_BUTTON_LEFT:
				_buf["flip"] = _now
				_try_consume_air_trick_buffers()
				return true
			if mb.button_index == MOUSE_BUTTON_RIGHT:
				_grab_input_held = true
				_grab_source_mouse = true
				_buf["grab"] = _now
				_try_consume_air_trick_buffers()
				return true

	if event is InputEventKey and event.pressed and not event.echo:
		var key := event as InputEventKey
		var kc := key.keycode
		var pkc := key.physical_keycode
		# Record directional taps for sequence detection (Press / Flow Special)
		if mode != Mode.WALK:
			if kc == KEY_W or pkc == KEY_W or kc == KEY_UP:
				_push_dir_hist("up")
			elif kc == KEY_S or pkc == KEY_S or kc == KEY_DOWN:
				_push_dir_hist("down")
			elif kc == KEY_A or pkc == KEY_A or kc == KEY_LEFT:
				_push_dir_hist("left")
			elif kc == KEY_D or pkc == KEY_D or kc == KEY_RIGHT:
				_push_dir_hist("right")

		var is_skate_key := (kc == KEY_R or pkc == KEY_R) or event.is_action_pressed("interact_skate")
		if is_skate_key:
			if mode == Mode.WALK and can_skate_here and not _is_near_snowman():
				try_mount()
				return true
			if mode != Mode.WALK and mode != Mode.DISMOUNTING:
				begin_dismount()
				return true
		if (kc == KEY_SPACE or pkc == KEY_SPACE) and mode != Mode.WALK and mode != Mode.MOUNTING and mode != Mode.DISMOUNTING:
			if mode == Mode.STUMBLE:
				return true
			if mode == Mode.GRIND or mode == Mode.PRESS or is_air:
				_jump_buffer = 0.14
				_pending_ollie_charge = 0.0
				_crouch_charging = false
				return true
			# Grounded: start crisp light crouch charge (upper cap 0.25s, fires on release)
			_crouch_charging = true
			_crouch_charge_t = 0.0
			return true
		if is_air and mode != Mode.WALK and mode != Mode.MOUNTING and mode != Mode.DISMOUNTING:
			if kc == KEY_Q or pkc == KEY_Q:
				return trigger_air_trick("spin_360")
			if kc == KEY_E or pkc == KEY_E:
				_buf["flip"] = _now
				_try_consume_air_trick_buffers()
				return true
			if kc == KEY_F or pkc == KEY_F:
				_grab_input_held = true
				_grab_source_mouse = false
				_buf["grab"] = _now
				_try_consume_air_trick_buffers()
				return true
	return false


func _push_dir_hist(d: String) -> void:
	_dir_hist.append([d, _now])
	while _dir_hist.size() > 6:
		_dir_hist.pop_front()


func _buffered(k: String, window: float = 0.16) -> bool:
	var t := float(_buf.get(k, -1.0))
	if t >= 0.0 and _now - t <= window:
		_buf[k] = -1.0
		return true
	return false


func _peek_buffered(k: String, window: float = 0.16) -> bool:
	var t := float(_buf.get(k, -1.0))
	return t >= 0.0 and _now - t <= window


func _check_dir_seq(a: String, b: String, window: float = 0.24) -> bool:
	var n := _dir_hist.size()
	if n < 2:
		return false
	var last: Array = _dir_hist[n - 1]
	var prev: Array = _dir_hist[n - 2]
	if String(last[0]) == b and String(prev[0]) == a and _now - float(prev[1]) <= window and _now - float(last[1]) <= 0.16:
		_dir_hist.clear()
		return true
	return false


func _recent_dir_seq(a: String, b: String, window: float = 0.55) -> bool:
	var n := _dir_hist.size()
	for i in range(n - 1):
		if String(_dir_hist[i][0]) == a and String(_dir_hist[i + 1][0]) == b and _now - float(_dir_hist[i][1]) <= window:
			return true
	return false


func _resolve_input_dir() -> String:
	var v := _move_axis()
	if v.length() < 0.45:
		return ""
	if absf(v.x) > absf(v.y):
		return "right" if v.x > 0.0 else "left"
	return "up" if v.y < 0.0 else "down"


func _try_consume_air_trick_buffers() -> bool:
	if _auto_leveling or _flip_busy_left > 0.0:
		return false
	# Special trick when Flow meter is full: Left, Right + Flip
	if combo != null and combo.flow_ready and _peek_buffered("flip", 0.16) and _recent_dir_seq("left", "right", 0.55):
		_buffered("flip", 0.16)
		combo.consume_flow()
		_dir_hist.clear()
		return trigger_air_trick(String(SkateTricksScript.SPECIAL["id"]))
	if _buffered("flip", 0.16):
		var finfo: Dictionary = SkateTricksScript.resolve_flip(_resolve_input_dir())
		return trigger_air_trick(String(finfo["id"]))
	if _buffered("grab", 0.16):
		var ginfo: Dictionary = SkateTricksScript.resolve_grab(_resolve_input_dir())
		return trigger_air_trick(String(ginfo["id"]))
	return false


func trigger_air_trick(trick_id: String) -> bool:
	if walker == null or mode == Mode.WALK or mode == Mode.MOUNTING or mode == Mode.DISMOUNTING:
		return false
	if sub_state != SubState.SKATE_AIR and mode != Mode.JUMP_1 and mode != Mode.TRICK:
		return false
	if _auto_leveling:
		return false
	mode = Mode.TRICK
	sub_state = SubState.SKATE_AIR
	_air_used_trick = true
	_trick_name = trick_id
	_trick_t = 0.0
	_hang_left = 0.30
	if _air_trick_count == 0:
		walker.velocity.y = maxf(walker.velocity.y, 0.0) + 1.15
	_air_trick_count += 1

	var flip_info: Dictionary = SkateTricksScript.resolve_flip_by_id(trick_id)
	var grab_info: Dictionary = SkateTricksScript.resolve_grab_by_id(trick_id)

	if trick_id == "spin_360":
		_used_assisted_spin = true
		_trick_dur = float(SkateTricksScript.SPIN_ASSISTED["dur"])
		_spin_start_yaw = _air_spin_yaw
		_spin_target_yaw = roundf(_air_spin_yaw / TAU) * TAU + TAU
		_grab_kind = ""
		_grab_idx = -1
		_grab_min_left = 0.0
		if combo != null:
			combo.begin_trick(trick_id, String(SkateTricksScript.SPIN_ASSISTED["name"]), int(SkateTricksScript.SPIN_ASSISTED["points"]))
	elif not flip_info.is_empty():
		_trick_dur = float(flip_info["dur"])
		_flip_busy_left = _trick_dur * 0.80
		_flip_drop_amp = absf(float(flip_info["drop"]))
		_flip_start_roll = _board_flip_roll
		_flip_target_roll = _board_flip_roll + float(flip_info["roll"])
		_flip_start_yaw = _board_flip_yaw
		_flip_target_yaw = _board_flip_yaw + float(flip_info["yaw"])
		_grab_kind = ""
		_grab_idx = -1
		_grab_min_left = 0.0
		_grab_hold_left = 0.0
		if combo != null:
			combo.begin_trick(trick_id, String(flip_info["name"]), int(flip_info["points"]))
	elif not grab_info.is_empty():
		_trick_dur = 0.68
		_grab_kind = trick_id
		_grab_min_left = 0.38
		_grab_hold_left = 0.58
		_flip_busy_left = 0.0
		if combo != null:
			_grab_idx = combo.begin_trick(trick_id, String(grab_info["name"]), int(grab_info["points"]))
	else:
		_trick_dur = 0.58

	trick_started.emit(_trick_name)
	_play_oneshot(ICE_CREAK, 0.78, -9.5)
	if walker.has_method("begin_trick_camera"):
		walker.call("begin_trick_camera")
	return true


func apply_visual_pose(delta: float) -> void:
	_update_board_pose(delta)


func physics_tick(delta: float) -> void:
	if walker == null:
		return
	if walker.has_method("is_photo_mode_active") and bool(walker.call("is_photo_mode_active")):
		_refresh_prompt()
		return
	_now += delta
	_update_ice_query(delta)
	_update_snow_mask()
	_mount_lock = maxf(0.0, _mount_lock - delta)
	_jump_buffer = maxf(0.0, _jump_buffer - delta)
	_boost_left = maxf(0.0, _boost_left - delta)
	_hang_left = maxf(0.0, _hang_left - delta)
	_push_cooldown = maxf(0.0, _push_cooldown - delta)
	_push_anim_left = maxf(0.0, _push_anim_left - delta)
	_grind_cooldown = maxf(0.0, _grind_cooldown - delta)
	_djump_ring_left = maxf(0.0, _djump_ring_left - delta)
	_land_burst_left = maxf(0.0, _land_burst_left - delta)
	var prev_flip_busy := _flip_busy_left
	_flip_busy_left = maxf(0.0, _flip_busy_left - delta)
	if prev_flip_busy > 0.0 and _flip_busy_left <= 0.0 and sub_state == SubState.SKATE_AIR:
		var sc_cat := _get_soundscape()
		if sc_cat != null and sc_cat.has_method("play_skate_catch"):
			sc_cat.call("play_skate_catch")

	if _crouch_charging:
		_crouch_charge_t = minf(_crouch_charge_t + delta, max_ollie_charge_seconds)

	if _revert_left > 0.0:
		_revert_left = maxf(0.0, _revert_left - delta)
		var u_rev := 1.0 - (_revert_left / maxf(revert_seconds, 0.01))
		_revert_yaw_visual = lerpf(_revert_start_yaw, 0.0, smoothstep(0.0, 1.0, u_rev))
	else:
		_revert_yaw_visual = 0.0

	if mode != Mode.PRESS:
		_press_pitch_rad = lerpf(_press_pitch_rad, 0.0, 1.0 - exp(-14.0 * delta))

	var grounded := walker.is_on_floor() or _coyote > 0.0
	if walker.is_on_floor():
		_coyote = coyote_seconds
	else:
		_coyote = maxf(0.0, _coyote - delta)

	braking = false
	pushing = false

	match mode:
		Mode.MOUNTING:
			_tick_mounting(delta)
		Mode.GLIDE:
			_tick_skate_ground(delta, grounded)
		Mode.PRESS:
			_tick_press(delta, grounded)
		Mode.JUMP_1:
			_tick_air(delta, false)
		Mode.TRICK:
			_tick_air(delta, true)
		Mode.COAST_OFF:
			_tick_coast_off(delta)
		Mode.GRIND:
			_tick_grind(delta)
		Mode.STUMBLE:
			_tick_stumble(delta)
		Mode.DISMOUNTING:
			_tick_dismounting(delta)
		_:
			pass

	if combo != null:
		var hold_bank := (_revert_left > 0.0) or mode == Mode.PRESS or mode == Mode.GRIND or sub_state == SubState.SKATE_AIR
		combo.tick(delta, hold_bank)

	_sync_sub_state()
	_update_board_pose(delta)
	_update_fx(delta)
	_update_snow_tracks(delta)
	_was_on_floor = walker.is_on_floor()
	_refresh_prompt()


func walk_tick_query() -> void:
	sub_state = SubState.NONE
	_sync_board_collider()
	_update_ice_query(0.016)
	_update_snow_mask()
	if _snow_painter != null:
		_snow_painter.reset_stroke()
	if _ice_ribbon != null:
		_ice_ribbon.break_stroke()
	var sc := _get_soundscape()
	if sc != null and sc.has_method("update_skate_audio"):
		sc.call("update_skate_audio", false, false, false, 0.0, 0.0, 0.0, false, surface_kind, 0.016)
	_refresh_prompt()


func try_mount(immediate: bool = false) -> void:
	_update_ice_query(0.016)
	if walker == null or mode != Mode.WALK:
		return
	if not immediate and not can_skate_here:
		return
	if _mount_lock > 0.0 and not immediate:
		return
	var planar := Vector3(walker.velocity.x, 0.0, walker.velocity.z)
	var runup := planar.length() > walker.stroll_speed * 0.72
	mode = Mode.GLIDE if immediate else Mode.MOUNTING
	_mount_t = 0.0
	_air_used_trick = false
	_double_jump_used = false
	_air_trick_count = 0
	_trick_name = ""
	_air_spin_yaw = 0.0
	_used_assisted_spin = false
	_air_spin_accum_deg = 0.0
	_board_flip_roll = 0.0
	_board_flip_yaw = 0.0
	_flip_busy_left = 0.0
	_board_flip_drop = 0.0
	_grab_blend = 0.0
	_grab_hold_left = 0.0
	_grab_kind = ""
	_grab_idx = -1
	_grab_min_left = 0.0
	_grab_input_held = false
	_grab_source_mouse = false
	_auto_leveling = false
	_air_height_above_ground = 0.0
	_active_grind_rail = null
	_grind_board_yaw = 0.0
	_grind_idx = -1
	_grind_bal = 0.0
	_grind_bal_v = 0.0
	_press_kind = ""
	_press_idx = -1
	_press_pitch_rad = 0.0
	_press_bal = 0.0
	_press_bal_v = 0.0
	_revert_left = 0.0
	_revert_yaw_visual = 0.0
	_stumble_left = 0.0
	_stumble_reason = ""
	_crouch_charging = false
	_crouch_charge_t = 0.0
	_pending_ollie_charge = 0.0
	_was_climbing_ramp = false
	_buf["flip"] = -1.0
	_buf["grab"] = -1.0
	_buf["grind"] = -1.0
	_dir_hist.clear()
	_push_cooldown = 0.35
	_set_board_visible(true)
	if planar.length() > 0.15:
		_heading = planar.normalized()
	else:
		_heading = Vector3(-sin(walker.rotation.y), 0.0, -cos(walker.rotation.y))
	heading_yaw = atan2(-_heading.x, -_heading.z)
	if runup:
		walker.velocity.x = planar.x * 1.08
		walker.velocity.z = planar.z * 1.08
	else:
		var init_spd := maxf(planar.length(), 1.35)
		walker.velocity.x = _heading.x * init_spd
		walker.velocity.z = _heading.z * init_spd
	_play_oneshot(ICE_CREAK if (on_ice and not _on_packed_snow()) else SNOW_PACK, 0.94, -8.0)
	if not immediate and walker.lolita_motion != null:
		walker.lolita_motion.trigger_skate_action("mount")
	elif immediate and walker.lolita_motion != null:
		walker.lolita_motion.trigger_skate_action("abort_mount")
	skate_mounted.emit(runup)
	_snap_rider_onto_deck()
	if walker.has_method("set_skate_camera_feel"):
		walker.call("set_skate_camera_feel", get_planar_speed(), 0.0, false)
	_refresh_prompt()


func begin_dismount() -> void:
	if mode == Mode.WALK or mode == Mode.DISMOUNTING:
		return
	mode = Mode.DISMOUNTING
	_dismount_t = 0.0
	braking = false
	_play_oneshot(SNOW_PACK, 0.88, -8.5)
	if walker != null and walker.lolita_motion != null:
		walker.lolita_motion.trigger_skate_action("dismount")


func dismount(automatic: bool) -> void:
	if mode == Mode.WALK:
		return
	mode = Mode.WALK
	sub_state = SubState.NONE
	_coast_left = 0.0
	_mount_t = 0.0
	_dismount_t = 0.0
	_air_used_trick = false
	_double_jump_used = false
	_air_trick_count = 0
	_trick_name = ""
	_air_spin_yaw = 0.0
	_used_assisted_spin = false
	_air_spin_accum_deg = 0.0
	_board_flip_roll = 0.0
	_board_flip_yaw = 0.0
	_flip_busy_left = 0.0
	_board_flip_drop = 0.0
	_grab_blend = 0.0
	_grab_hold_left = 0.0
	_grab_kind = ""
	_grab_idx = -1
	_grab_min_left = 0.0
	_grab_input_held = false
	_grab_source_mouse = false
	_auto_leveling = false
	_air_height_above_ground = 0.0
	_active_grind_rail = null
	_grind_board_yaw = 0.0
	_grind_idx = -1
	_press_kind = ""
	_press_idx = -1
	_press_pitch_rad = 0.0
	_revert_left = 0.0
	_revert_yaw_visual = 0.0
	_stumble_left = 0.0
	_crouch_charging = false
	_crouch_charge_t = 0.0
	_pending_ollie_charge = 0.0
	_was_climbing_ramp = false
	_dir_hist.clear()
	balance_changed.emit("grind", 0.0, false)
	balance_changed.emit("press", 0.0, false)
	if combo != null and combo.in_combo:
		combo.land_now()
	braking = false
	pushing = false
	lean_ratio = 0.0
	v_fwd = 0.0
	lateral_slip = 0.0
	edging = 0.0
	angular_vel = 0.0
	speed_norm = 0.0
	ground_normal = Vector3.UP
	_brake_yaw_visual = 0.0
	_sync_board_collider()
	_set_board_visible(false)
	_reset_mesh_pose()
	if walker != null and walker.has_method("end_trick_camera"):
		walker.call("end_trick_camera")
	skate_dismounted.emit()
	if not automatic:
		_refresh_prompt()


func trigger_push_impulse(boost: float = 1.65) -> void:
	if walker == null or not is_skating():
		return
	var cur := Vector3(walker.velocity.x, 0.0, walker.velocity.z)
	var fwd := _heading.normalized() if _heading.length_squared() > 0.01 else Vector3(-sin(heading_yaw), 0.0, -cos(heading_yaw))
	var new_vel := cur + fwd * boost
	var cap := _effective_max_speed(Input.is_key_pressed(KEY_SHIFT))
	if new_vel.length() > cap:
		new_vel = new_vel.normalized() * cap
	walker.velocity.x = new_vel.x
	walker.velocity.z = new_vel.z
	pushing = true
	_push_anim_left = 0.85
	_push_cooldown = 0.95 if _is_snow_surface() else 1.15
	if walker.lolita_motion != null:
		walker.lolita_motion.trigger_skate_action("push")
	_play_oneshot(SNOW_PACK if _is_snow_surface() else ICE_CREAK, _rng.randf_range(0.92, 1.06), -8.0)


func _tick_mounting(delta: float) -> void:
	_mount_t += delta
	_apply_carve_and_drive(delta, 0.72)
	_apply_gravity(delta, 1.0)
	_sync_board_collider()
	_resolve_board_turn_clearance()
	walker.move_and_slide()
	if _mount_t >= 0.34:
		mode = Mode.GLIDE


func _tick_dismounting(delta: float) -> void:
	_dismount_t += delta
	walker.velocity.x = lerpf(walker.velocity.x, 0.0, 1.0 - exp(-5.8 * delta))
	walker.velocity.z = lerpf(walker.velocity.z, 0.0, 1.0 - exp(-5.8 * delta))
	_apply_gravity(delta, 1.0)
	_sync_board_collider()
	walker.move_and_slide()
	lean_ratio = lerpf(lean_ratio, 0.0, 1.0 - exp(-10.0 * delta))
	if _dismount_t >= 0.34:
		dismount(false)


func _tick_skate_ground(delta: float, grounded: bool) -> void:
	if not grounded:
		mode = Mode.JUMP_1
		if _was_climbing_ramp:
			walker.velocity.y = maxf(walker.velocity.y, clampf(get_planar_speed() * 0.52, 2.2, 3.8))
			_was_climbing_ramp = false
			_hang_left = 0.14
		_tick_air(delta, false)
		return
	if not can_skate_here and grounded:
		mode = Mode.COAST_OFF
		_coast_left = coast_off_seconds
		_tick_coast_off(delta)
		return

	if _jump_buffer > 0.0 and grounded:
		_do_ollie(_pending_ollie_charge)
		return

	# Press / Manual triggers (clean Ctrl+W/S or strict rapid W->S / S->W double-tap)
	if get_planar_speed() >= 0.75 and not _crouch_charging:
		if Input.is_key_pressed(KEY_CTRL):
			var p_kind := "nose_press" if (Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)) else "tail_press"
			_enter_press(p_kind, true)
			_tick_press(delta, grounded)
			return
		elif _check_dir_seq("up", "down", 0.24):
			_enter_press("tail_press", false)
			_tick_press(delta, grounded)
			return
		elif _check_dir_seq("down", "up", 0.24):
			_enter_press("nose_press", false)
			_tick_press(delta, grounded)
			return

	_apply_carve_and_drive(delta, 1.0)
	_apply_gravity(delta, 1.0)
	_sync_board_collider()
	_resolve_board_turn_clearance()
	walker.move_and_slide()
	_was_climbing_ramp = ground_normal.y < 0.97 and walker.velocity.y > 0.35 and get_planar_speed() > 3.2

	var spd := get_planar_speed()
	var target_sn := clampf((spd - 0.18) / 3.2, 0.0, 0.52)
	if Input.is_key_pressed(KEY_SHIFT) and spd > 1.8:
		target_sn = lerpf(target_sn, 1.0, smoothstep(1.8, 4.4, spd))
	elif spd > 4.2:
		target_sn = clampf(target_sn + smoothstep(4.2, 6.0, spd) * 0.48, 0.0, 1.0)
	speed_norm = lerpf(speed_norm, target_sn, 1.0 - exp(-9.0 * delta))

	var target_lean := 0.0
	if spd > 0.28:
		var slip_carve := clampf(-lateral_slip * 0.22, -0.35, 0.35)
		target_lean = clampf(_steer_axis() * clampf(spd / 3.2, 0.30, 1.0) + slip_carve, -1.0, 1.0)
	if braking:
		target_lean = clampf(target_lean - 0.18, -1.0, 1.0)
	lean_ratio = lerpf(lean_ratio, target_lean, 1.0 - exp(-9.5 * delta))
	carve_changed.emit(lean_ratio)
	if walker.has_method("set_skate_camera_feel"):
		walker.call("set_skate_camera_feel", spd, lean_ratio, false)


func _enter_press(kind: String, via_ctrl: bool) -> void:
	var pinfo: Dictionary = SkateTricksScript.resolve_press(kind)
	mode = Mode.PRESS
	sub_state = SubState.SKATE_GROUND
	_press_kind = kind
	_press_via_ctrl = via_ctrl
	_press_bal = _rng.randf_range(-0.08, 0.08)
	_press_bal_v = 0.0
	_press_t = 0.0
	_crouch_charging = false
	_crouch_charge_t = 0.0
	if combo != null:
		_press_idx = combo.begin_trick(String(pinfo["id"]), String(pinfo["name"]), int(pinfo["points"]))
	balance_changed.emit("press", _press_bal, true)
	trick_started.emit(String(pinfo["id"]))


func _exit_press(start_bank: bool) -> void:
	_press_kind = ""
	_press_idx = -1
	_press_bal = 0.0
	_press_bal_v = 0.0
	_press_via_ctrl = false
	balance_changed.emit("press", 0.0, false)
	if start_bank and combo != null:
		combo.start_bank_window()


func _tick_press(delta: float, grounded: bool) -> void:
	if not grounded:
		_exit_press(false)
		mode = Mode.JUMP_1
		_tick_air(delta, false)
		return
	if _jump_buffer > 0.0:
		var ch := _pending_ollie_charge
		_exit_press(false)
		_do_ollie(ch)
		return
	if (_press_via_ctrl and not Input.is_key_pressed(KEY_CTRL)) or get_planar_speed() < 0.45:
		_exit_press(true)
		mode = Mode.GLIDE if can_skate_here else Mode.COAST_OFF
		return

	_press_t += delta
	var pinfo: Dictionary = SkateTricksScript.resolve_press(_press_kind)
	if combo != null and _press_idx >= 0:
		combo.add_hold(_press_idx, float(pinfo["rate"]) * delta)

	# Friendly inverted-pendulum balance for Press/Manual
	var bal_in := -_move_axis().y # W=+1, S=-1
	if _press_kind == "nose_press":
		bal_in = -bal_in
	var diff := 1.0 + _press_t * 0.16
	_press_bal_v += (_press_bal * 1.30 + _rng.randf_range(-1.0, 1.0) * 0.90 * diff) * delta - bal_in * 5.6 * delta
	_press_bal_v *= exp(-2.2 * delta)
	_press_bal += _press_bal_v * delta
	if casual_assist:
		_press_bal = clampf(_press_bal, -0.82, 0.82)
	balance_changed.emit("press", _press_bal, true)

	if absf(_press_bal) >= 1.0 and not casual_assist:
		_enter_stumble("press_balance")
		return

	var target_pitch := deg_to_rad(float(pinfo["pitch_deg"])) + _press_bal * deg_to_rad(3.5)
	_press_pitch_rad = lerpf(_press_pitch_rad, target_pitch, 1.0 - exp(-14.0 * delta))

	_apply_carve_and_drive(delta, 0.72, true)
	_apply_gravity(delta, 1.0)
	_sync_board_collider()
	_resolve_board_turn_clearance()
	walker.move_and_slide()

	var spd := get_planar_speed()
	speed_norm = lerpf(speed_norm, clampf((spd - 0.18) / 3.8, 0.10, 0.60), 1.0 - exp(-8.0 * delta))
	lean_ratio = lerpf(lean_ratio, _steer_axis() * 0.45, 1.0 - exp(-9.0 * delta))
	if walker.has_method("set_skate_camera_feel"):
		walker.call("set_skate_camera_feel", spd, lean_ratio, false)


func _tick_air(delta: float, doing_trick: bool) -> void:
	if doing_trick:
		_trick_t += delta
	if _jump_buffer > 0.0:
		if _coyote > 0.0:
			_do_ollie(_pending_ollie_charge)
			return
		elif not _double_jump_used:
			_do_double_jump()

	_try_consume_air_trick_buffers()

	_air_height_above_ground = _measure_air_ground_height()
	if _try_magnet_and_grind(delta):
		return

	# Free A/D air spin (independent of camera/heading yaw)
	if not _auto_leveling and not (_trick_name == "spin_360" and doing_trick):
		var spin_steer := _steer_axis()
		if absf(spin_steer) > 0.05:
			_used_assisted_spin = false
			var spin_rate := 6.6 * (0.82 if (_flip_busy_left > 0.0 or _grab_idx >= 0) else 1.0)
			var d_spin := -spin_steer * spin_rate * delta
			_air_spin_yaw += d_spin
			_air_spin_accum_deg += rad_to_deg(d_spin)

	# Auto-level below 0.60m when assisted Q spin, casual_assist, or safe landing posture
	var can_auto := _used_assisted_spin or casual_assist or (
		_flip_busy_left <= 0.06 and not _grab_input_held and SkateTricksScript.landing_spin_error_deg(rad_to_deg(_air_spin_yaw)) <= 38.0
	)
	if walker.velocity.y < 0.0 and _air_height_above_ground >= 0.0 and _air_height_above_ground < auto_level_height and can_auto:
		_auto_leveling = true
		_grab_hold_left = 0.0
		_grab_min_left = 0.0
		var snap_step := TAU if _used_assisted_spin else PI
		var target_spin := roundf(_air_spin_yaw / snap_step) * snap_step
		var target_flip_r := roundf(_board_flip_roll / TAU) * TAU
		var target_flip_y := roundf(_board_flip_yaw / PI) * PI
		_air_spin_yaw = lerpf(_air_spin_yaw, target_spin, 1.0 - exp(-24.0 * delta))
		_board_flip_roll = lerpf(_board_flip_roll, target_flip_r, 1.0 - exp(-26.0 * delta))
		_board_flip_yaw = lerpf(_board_flip_yaw, target_flip_y, 1.0 - exp(-26.0 * delta))
		_board_flip_drop = lerpf(_board_flip_drop, 0.0, 1.0 - exp(-24.0 * delta))
	elif doing_trick:
		var u := clampf(_trick_t / maxf(_trick_dur, 0.01), 0.0, 1.0)
		var s := smoothstep(0.0, 1.0, u)
		if _trick_name == "spin_360":
			_air_spin_yaw = lerpf(_spin_start_yaw, _spin_target_yaw, s)
		elif SkateTricksScript.is_flip_id(_trick_name):
			_board_flip_roll = lerpf(_flip_start_roll, _flip_target_roll, s)
			_board_flip_yaw = lerpf(_flip_start_yaw, _flip_target_yaw, s)
			_board_flip_drop = -_flip_drop_amp * sin(u * PI)
		elif not _grab_kind.is_empty():
			_grab_hold_left = maxf(0.0, _grab_hold_left - delta)

	# Holdable grab lifecycle
	_grab_min_left = maxf(0.0, _grab_min_left - delta)
	var grab_active := (not _grab_kind.is_empty()) and (_grab_min_left > 0.0 or _grab_input_held) and not _auto_leveling
	if grab_active and _grab_idx >= 0 and _grab_input_held and combo != null:
		combo.add_hold(_grab_idx, 120.0 * delta)
	if not grab_active and not _grab_kind.is_empty():
		_grab_kind = ""
		_grab_idx = -1
	var want_grab := 1.0 if grab_active else 0.0
	_grab_blend = lerpf(_grab_blend, want_grab, 1.0 - exp(-15.0 * delta))

	_apply_carve_and_drive(delta, 0.28)
	var g_scale := hang_gravity_scale if _hang_left > 0.0 else 1.0
	_apply_gravity(delta, g_scale)
	_sync_board_collider()
	_resolve_board_turn_clearance()
	walker.move_and_slide()

	speed_norm = lerpf(speed_norm, clampf(get_planar_speed() / 5.5, 0.25, 0.90), 1.0 - exp(-6.0 * delta))
	if walker.has_method("set_skate_camera_feel"):
		walker.call("set_skate_camera_feel", get_planar_speed(), lean_ratio, mode == Mode.TRICK)

	if walker.is_on_floor() and not _was_on_floor:
		_on_landed()


func _tick_grind(delta: float) -> void:
	if _active_grind_rail == null or not is_instance_valid(_active_grind_rail):
		_grind_idx = -1
		balance_changed.emit("grind", 0.0, false)
		mode = Mode.JUMP_1
		sub_state = SubState.SKATE_AIR
		return

	if _jump_buffer > 0.0:
		_jump_buffer = 0.0
		_pending_ollie_charge = 0.0
		_crouch_charging = false
		_grind_cooldown = 0.28
		_double_jump_used = false
		_air_trick_count = 0
		_auto_leveling = false
		_active_grind_rail = null
		_grind_idx = -1
		balance_changed.emit("grind", 0.0, false)
		var rail_right := Vector3(_heading.z, 0.0, -_heading.x)
		var side_pop := rail_right * _steer_axis() * 2.2
		mode = Mode.JUMP_1
		sub_state = SubState.SKATE_AIR
		_hang_left = 0.18
		walker.global_position.y += 0.24
		walker.velocity = _heading * _grind_speed + side_pop + Vector3.UP * ollie_speed
		if walker.lolita_motion != null:
			walker.lolita_motion.trigger_skate_action("ollie")
		if _burst != null:
			_burst.restart()
			_burst.emitting = true
		var sc_pop := _get_soundscape()
		if sc_pop != null and sc_pop.has_method("play_skate_ollie"):
			sc_pop.call("play_skate_ollie", "stone")
		return

	_grind_speed = maxf(_grind_speed * exp(-0.14 * delta), _active_grind_rail.min_grind_speed)
	_grind_offset += _grind_sign * _grind_speed * delta
	var sample: Dictionary = _active_grind_rail.sample_at_offset(_grind_offset)
	if sample.is_empty() or bool(sample.get("at_end", false)):
		_grind_cooldown = 0.28
		_double_jump_used = false
		_air_trick_count = 0
		_active_grind_rail = null
		_grind_idx = -1
		balance_changed.emit("grind", 0.0, false)
		mode = Mode.JUMP_1
		sub_state = SubState.SKATE_AIR
		walker.velocity = _heading * _grind_speed + Vector3.UP * 1.15
		if walker.has_method("end_trick_camera"):
			walker.call("end_trick_camera")
		return

	_grind_t += delta
	var ginfo: Dictionary = SkateTricksScript.resolve_grind("up" if _grind_kind == "grind_5050" else "")
	if combo != null and _grind_idx >= 0:
		combo.add_hold(_grind_idx, float(ginfo["rate"]) * delta)

	# Friendly inverted-pendulum balance during grind
	var diff := 1.0 + _grind_t * 0.16
	_grind_bal_v += (_grind_bal * 1.35 + _rng.randf_range(-1.0, 1.0) * 0.95 * diff) * delta - _steer_axis() * 5.8 * delta
	_grind_bal_v *= exp(-2.2 * delta)
	_grind_bal += _grind_bal_v * delta
	if casual_assist:
		_grind_bal = clampf(_grind_bal, -0.82, 0.82)
	balance_changed.emit("grind", _grind_bal, true)

	if absf(_grind_bal) >= 1.0 and not casual_assist:
		var exit_right := Vector3(_heading.z, 0.0, -_heading.x)
		walker.global_position += exit_right * signf(_grind_bal) * 0.35
		_active_grind_rail = null
		_grind_idx = -1
		_grind_cooldown = 0.32
		balance_changed.emit("grind", 0.0, false)
		_enter_stumble("grind_balance")
		return

	var pt: Vector3 = sample["point"]
	var tan: Vector3 = (sample["tangent"] as Vector3).normalized()
	var ride_tan := (tan * _grind_sign).normalized()
	var h_fwd := Vector3(ride_tan.x, 0.0, ride_tan.z)
	if h_fwd.length_squared() > 0.0001:
		_heading = h_fwd.normalized()
		heading_yaw = atan2(-_heading.x, -_heading.z)
	var rail_right := Vector3(_heading.z, 0.0, -_heading.x)
	var rail_up := rail_right.cross(ride_tan)
	if rail_up.y < 0.0:
		rail_up = -rail_up
	if rail_up.length_squared() > 0.0001:
		ground_normal = ground_normal.lerp(rail_up.normalized(), 1.0 - exp(-18.0 * delta)).normalized()

	walker.global_position = Vector3(pt.x, pt.y + 0.004, pt.z)
	walker.velocity = ride_tan * _grind_speed
	v_fwd = _grind_speed
	lateral_slip = 0.0
	speed_norm = clampf(_grind_speed / 6.0, 0.35, 1.0)
	lean_ratio = clampf(lerpf(lean_ratio, _grind_bal * 0.65, 1.0 - exp(-12.0 * delta)), -1.0, 1.0)
	if walker.has_method("set_skate_camera_feel"):
		walker.call("set_skate_camera_feel", _grind_speed, lean_ratio, true)


func _enter_stumble(reason: String) -> void:
	_active_grind_rail = null
	_grind_idx = -1
	_press_kind = ""
	_press_idx = -1
	_press_pitch_rad = 0.0
	_press_via_ctrl = false
	_air_spin_yaw = 0.0
	_used_assisted_spin = false
	_air_spin_accum_deg = 0.0
	_board_flip_roll = 0.0
	_board_flip_yaw = 0.0
	_flip_busy_left = 0.0
	_board_flip_drop = 0.0
	_grab_blend = 0.0
	_grab_hold_left = 0.0
	_grab_kind = ""
	_grab_idx = -1
	_grab_min_left = 0.0
	_auto_leveling = false
	_air_height_above_ground = 0.0
	_revert_left = 0.0
	_revert_yaw_visual = 0.0
	_crouch_charging = false
	_crouch_charge_t = 0.0
	_pending_ollie_charge = 0.0
	_stumble_left = stumble_seconds
	_stumble_reason = reason
	_last_land_quality = "stumble"
	_trick_name = ""
	mode = Mode.STUMBLE
	sub_state = SubState.SKATE_GROUND
	walker.velocity.x *= 0.48
	walker.velocity.z *= 0.48
	balance_changed.emit("grind", 0.0, false)
	balance_changed.emit("press", 0.0, false)
	if combo != null:
		combo.stumble(reason)
	if walker.lolita_motion != null:
		walker.lolita_motion.trigger_skate_action("land")
	if _burst != null:
		_burst.restart()
		_burst.emitting = true
	_land_burst_left = 0.45
	var sc_st := _get_soundscape()
	if sc_st != null and sc_st.has_method("play_skate_stumble"):
		sc_st.call("play_skate_stumble")
	else:
		_play_oneshot(SNOW_PACK, 0.80, -6.5)
	if walker.has_method("apply_land_shake"):
		walker.call("apply_land_shake")
	if walker.has_method("end_trick_camera"):
		walker.call("end_trick_camera")
	skate_landed.emit(false)
	stumbled.emit(reason)


func _tick_stumble(delta: float) -> void:
	_stumble_left = maxf(0.0, _stumble_left - delta)
	walker.velocity.x = lerpf(walker.velocity.x, 0.0, 1.0 - exp(-4.8 * delta))
	walker.velocity.z = lerpf(walker.velocity.z, 0.0, 1.0 - exp(-4.8 * delta))
	_apply_gravity(delta, 1.0)
	_sync_board_collider()
	walker.move_and_slide()
	lean_ratio = lerpf(lean_ratio, 0.0, 1.0 - exp(-10.0 * delta))
	if _stumble_left <= 0.0:
		mode = Mode.GLIDE if can_skate_here else Mode.COAST_OFF
		if mode == Mode.COAST_OFF:
			_coast_left = coast_off_seconds


func _tick_coast_off(delta: float) -> void:
	if can_skate_here:
		mode = Mode.GLIDE
		_tick_skate_ground(delta, walker.is_on_floor())
		return
	if _jump_buffer > 0.0 and walker.is_on_floor():
		_do_ollie(_pending_ollie_charge)
		return
	_coast_left -= delta
	_apply_carve_and_drive(delta, 0.50)
	var extra := 5.2
	walker.velocity.x = lerpf(walker.velocity.x, 0.0, 1.0 - exp(-extra * delta))
	walker.velocity.z = lerpf(walker.velocity.z, 0.0, 1.0 - exp(-extra * delta))
	_apply_gravity(delta, 1.0)
	_sync_board_collider()
	_resolve_board_turn_clearance()
	walker.move_and_slide()
	if _coast_left <= 0.0:
		dismount(true)


func _sync_board_collider() -> void:
	if _board_col == null or walker == null:
		return
	var active := is_skating() and mode != Mode.GRIND and walker.seat_weight <= 0.01
	_board_col.disabled = not active
	if active:
		_board_col.rotation = Vector3(0.0, wrapf(heading_yaw + _brake_yaw_visual - walker.rotation.y, -PI, PI), 0.0)


func _resolve_board_turn_clearance() -> void:
	if walker == null or not is_skating() or mode == Mode.GRIND:
		return
	var world := walker.get_world_3d()
	if world == null:
		return
	var space := world.direct_space_state
	if space == null:
		return
	var total_yaw := heading_yaw + _brake_yaw_visual
	var fwd := Vector3(-sin(total_yaw), 0.0, -cos(total_yaw)).normalized()
	var right := Vector3(cos(total_yaw), 0.0, -sin(total_yaw)).normalized()
	var origin := walker.global_position + Vector3(0.0, 0.22, 0.0)
	var excl := [walker.get_rid()]
	var push := Vector3.ZERO

	for probe in [
		[fwd, 0.45],
		[-fwd, 0.45],
		[right, 0.14],
		[-right, 0.14],
	]:
		var dir: Vector3 = probe[0]
		var reach: float = float(probe[1])
		var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * reach, 1, excl)
		q.collide_with_areas = false
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			continue
		var n: Vector3 = hit["normal"]
		if absf(n.y) >= 0.55:
			continue
		var hit_pos: Vector3 = hit["position"]
		var pen := reach - origin.distance_to(hit_pos)
		if pen <= 0.0:
			continue
		var n_xz := Vector3(n.x, 0.0, n.z)
		if n_xz.length_squared() < 0.0001:
			continue
		n_xz = n_xz.normalized()
		push += n_xz * minf(pen + 0.015, 0.12)
		var v_xz := Vector3(walker.velocity.x, 0.0, walker.velocity.z)
		var vn := v_xz.dot(n_xz)
		if vn < 0.0:
			v_xz -= n_xz * vn
			walker.velocity.x = v_xz.x
			walker.velocity.z = v_xz.z

	if push.length_squared() > 0.000001:
		walker.global_position += push.limit_length(0.14)


func _sync_sub_state() -> void:
	match mode:
		Mode.WALK:
			sub_state = SubState.NONE
		Mode.JUMP_1, Mode.TRICK:
			sub_state = SubState.SKATE_AIR
		Mode.GRIND:
			sub_state = SubState.SKATE_GRIND
		_:
			sub_state = SubState.SKATE_GROUND


func _do_ollie(charge: float = 0.0) -> void:
	_jump_buffer = 0.0
	_pending_ollie_charge = 0.0
	_crouch_charging = false
	_crouch_charge_t = 0.0
	mode = Mode.JUMP_1
	sub_state = SubState.SKATE_AIR
	_air_used_trick = false
	_double_jump_used = false
	_air_trick_count = 0
	_trick_name = ""
	_air_spin_yaw = 0.0
	_used_assisted_spin = false
	_air_spin_accum_deg = 0.0
	_board_flip_roll = 0.0
	_board_flip_yaw = 0.0
	_flip_busy_left = 0.0
	_board_flip_drop = 0.0
	_grab_blend = 0.0
	_grab_hold_left = 0.0
	_grab_kind = ""
	_grab_idx = -1
	_grab_min_left = 0.0
	_auto_leveling = false
	_was_climbing_ramp = false
	_push_anim_left = 0.0
	pushing = false
	var charge_mul := lerpf(1.0, max_ollie_charge_mul, clampf(charge, 0.0, 1.0))
	walker.velocity.y = ollie_speed * charge_mul
	_coyote = 0.0
	if combo != null and combo.in_combo:
		combo.cancel_bank_window()
	if walker.lolita_motion != null:
		walker.lolita_motion.trigger_skate_action("abort_mount")
		walker.lolita_motion.trigger_skate_action("abort_push")
		walker.lolita_motion.trigger_skate_action("ollie")
	var sc_o := _get_soundscape()
	if sc_o != null and sc_o.has_method("play_skate_ollie"):
		sc_o.call("play_skate_ollie", surface_kind)
	if _burst != null:
		_burst.restart()
		_burst.emitting = true


func _do_double_jump() -> void:
	_jump_buffer = 0.0
	_double_jump_used = true
	if mode != Mode.TRICK:
		mode = Mode.JUMP_1
	sub_state = SubState.SKATE_AIR
	_hang_left = 0.24
	_auto_leveling = false
	walker.velocity.y = maxf(walker.velocity.y * 0.20, 0.0) + double_jump_speed
	if walker.lolita_motion != null:
		walker.lolita_motion.trigger_skate_action("double_jump")
	if _double_jump_ring != null:
		_double_jump_ring.global_position = walker.global_position + Vector3(0.0, 0.08, 0.0)
		_double_jump_ring.restart()
		_double_jump_ring.emitting = true
	_djump_ring_left = 0.45
	var sc_dj := _get_soundscape()
	if sc_dj != null and sc_dj.has_method("play_skate_double_jump"):
		sc_dj.call("play_skate_double_jump")


func _measure_air_ground_height() -> float:
	if walker == null:
		return -1.0
	var world := walker.get_world_3d()
	if world == null or world.direct_space_state == null:
		return -1.0
	var excl: Array[RID] = [walker.get_rid()]
	for node in get_tree().get_nodes_in_group(GRIND_GROUP):
		if node is CollisionObject3D:
			excl.append((node as CollisionObject3D).get_rid())
	var from := walker.global_position + Vector3(0.0, 0.25, 0.0)
	var to := walker.global_position + Vector3(0.0, -5.0, 0.0)
	var q := PhysicsRayQueryParameters3D.create(from, to, 1, excl)
	q.collide_with_areas = false
	var hit := world.direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return -1.0
	return walker.global_position.y - (hit["position"] as Vector3).y


func _try_magnet_and_grind(delta: float) -> bool:
	if walker == null or _grind_cooldown > 0.0:
		return false
	if get_planar_speed() < 1.0 or walker.velocity.y > 1.2:
		return false
	var rails := get_tree().get_nodes_in_group("grind_rails")
	if rails.is_empty():
		return false

	var best_rail: GrindRailScript = null
	var best_q: Dictionary = {}
	var best_d := 1e9
	var p := walker.global_position
	for node in rails:
		if not (node is GrindRailScript):
			continue
		var rail: GrindRailScript = node as GrindRailScript
		var q: Dictionary = rail.query_closest(p)
		if q.is_empty():
			continue
		var hd := float(q["horiz_dist"])
		var dy := float(q["dy"])
		var off := float(q["offset"])
		var rlen := float(q["length"])
		if off < 0.12 or off > rlen - 0.12:
			continue
		if dy < -0.25 or dy > 1.05:
			continue
		if hd <= rail.magnet_radius and hd < best_d:
			best_d = hd
			best_rail = rail
			best_q = q

	if best_rail == null:
		return false

	var dy_best := float(best_q["dy"])
	if best_d <= best_rail.snap_radius and dy_best >= -0.22 and dy_best <= 0.48 and walker.velocity.y <= 0.65:
		_enter_grind(best_rail, best_q)
		return true

	if walker.velocity.y <= 0.45:
		var pt: Vector3 = best_q["point"]
		var to_pt := Vector3(pt.x - p.x, 0.0, pt.z - p.z)
		if to_pt.length_squared() > 0.0001:
			var pull_spd := clampf(best_d * 4.8, 1.4, 4.5)
			var pull := to_pt.normalized() * minf(pull_spd * delta, to_pt.length())
			walker.global_position.x += pull.x
			walker.global_position.z += pull.z
	return false


func _enter_grind(rail: GrindRailScript, q: Dictionary) -> void:
	_active_grind_rail = rail
	_grind_offset = float(q["offset"])
	var pt: Vector3 = q["point"]
	var tan: Vector3 = (q["tangent"] as Vector3).normalized()
	var vel := Vector3(walker.velocity.x, 0.0, walker.velocity.z)
	var flat_tan := Vector3(tan.x, 0.0, tan.z)
	var flat_dir := flat_tan.normalized() if flat_tan.length_squared() > 0.0001 else Vector3.FORWARD
	_grind_sign = 1.0 if vel.dot(flat_dir) >= 0.0 else -1.0
	_grind_speed = maxf(vel.length(), rail.min_grind_speed)

	var ride_tan := (tan * _grind_sign).normalized()
	var h_fwd := Vector3(ride_tan.x, 0.0, ride_tan.z)
	_heading = h_fwd.normalized() if h_fwd.length_squared() > 0.0001 else flat_dir
	heading_yaw = atan2(-_heading.x, -_heading.z)

	_trick_name = ""
	_air_trick_count = 0
	_double_jump_used = false
	_auto_leveling = false
	_air_spin_yaw = 0.0
	_used_assisted_spin = false
	_air_spin_accum_deg = 0.0
	_board_flip_roll = 0.0
	_board_flip_yaw = 0.0
	_flip_busy_left = 0.0
	_board_flip_drop = 0.0
	_grab_blend = 0.0
	_grab_hold_left = 0.0
	_grab_kind = ""
	_grab_idx = -1
	_grab_min_left = 0.0
	_revert_left = 0.0
	_revert_yaw_visual = 0.0

	var ginfo: Dictionary = SkateTricksScript.resolve_grind(_resolve_input_dir())
	_grind_kind = String(ginfo["id"])
	_grind_target_yaw = deg_to_rad(float(ginfo["board_yaw_deg"]))
	_grind_bal = _rng.randf_range(-0.08, 0.08)
	_grind_bal_v = 0.0
	_grind_t = 0.0
	if combo != null:
		_grind_idx = combo.begin_trick(_grind_kind, String(ginfo["name"]), int(ginfo["points"]))
	balance_changed.emit("grind", _grind_bal, true)

	mode = Mode.GRIND
	sub_state = SubState.SKATE_GRIND
	walker.global_position = Vector3(pt.x, pt.y + 0.004, pt.z)
	walker.velocity = ride_tan * _grind_speed
	_play_oneshot(ICE_CREAK, 0.68, -6.5)
	if walker.has_method("begin_trick_camera"):
		walker.call("begin_trick_camera")


func _on_landed() -> void:
	var spin_deg := rad_to_deg(_air_spin_yaw)
	var spin_err := absf(wrapf(_air_spin_yaw, -PI, PI))
	var flip_err := absf(wrapf(_board_flip_roll, -PI, PI))
	var half_turns := SkateTricksScript.quantize_half_turns(spin_deg)
	var spin_quality := "clean" if _used_assisted_spin else SkateTricksScript.landing_spin_quality(spin_deg)
	var impact := absf(walker.velocity.y)
	var had_trick := (not _trick_name.is_empty()) or _double_jump_used
	var was_assisted := _used_assisted_spin

	var fail_reason := ""
	if not casual_assist:
		if _flip_busy_left > 0.06:
			fail_reason = "mid_flip"
		elif _grab_input_held:
			fail_reason = "grab_held"
		elif not was_assisted and spin_quality == "stumble":
			fail_reason = "sideways"

	_last_land_auto_leveled = _auto_leveling
	_last_land_touch_err = maxf(spin_err, flip_err)
	if not fail_reason.is_empty():
		_enter_stumble(fail_reason)
		return

	var perfect := (spin_quality == "clean" and flip_err < 0.38)
	_last_land_quality = spin_quality

	if combo != null and not was_assisted and absi(half_turns) >= 1:
		combo.begin_trick(
			"spin_%d" % (absi(half_turns) * 180),
			SkateTricksScript.spin_name(half_turns),
			SkateTricksScript.spin_points(half_turns),
			0.7 if spin_quality == "sketchy" else 1.0
		)

	# Odd 180° / 540° landing stays 100% compatible with -55° animation library via 0.35s Auto-Revert
	if absi(half_turns) % 2 == 1:
		_revert_left = revert_seconds
		_revert_start_yaw = PI if _air_spin_yaw >= 0.0 else -PI
		_revert_yaw_visual = _revert_start_yaw
		if combo != null:
			combo.begin_trick(
				String(SkateTricksScript.REVERT["id"]),
				String(SkateTricksScript.REVERT["name"]),
				int(SkateTricksScript.REVERT["points"])
			)
		auto_revert_started.emit(spin_deg)
		if _burst != null:
			_burst.restart()
			_burst.emitting = true
		_play_oneshot(SNOW_PACK, 1.06, -8.0)

	_double_jump_used = false
	_air_trick_count = 0
	_auto_leveling = false
	_air_spin_yaw = 0.0
	_used_assisted_spin = false
	_air_spin_accum_deg = 0.0
	_board_flip_roll = 0.0
	_board_flip_yaw = 0.0
	_flip_busy_left = 0.0
	_board_flip_drop = 0.0
	_grab_blend = 0.0
	_grab_hold_left = 0.0
	_grab_kind = ""
	_grab_idx = -1
	_grab_min_left = 0.0
	_air_height_above_ground = 0.0
	_reset_board_spin()
	if walker.lolita_motion != null:
		walker.lolita_motion.trigger_skate_action("land")
	if perfect and (had_trick or impact > 1.2):
		_boost_left = perfect_boost_seconds
		var p: Dictionary = SURFACE_PARAMS[surface_kind]
		var soft_cap := float(p["sprint" if Input.is_key_pressed(KEY_SHIFT) else "cruise"]) * 1.12
		var planar := Vector3(walker.velocity.x, 0.0, walker.velocity.z)
		if planar.length() > 0.2:
			planar = planar * perfect_boost
			if planar.length() > soft_cap:
				planar = planar.normalized() * soft_cap
			walker.velocity.x = planar.x
			walker.velocity.z = planar.z
		if _burst != null:
			_burst.restart()
			_burst.emitting = true
		_land_burst_left = 0.48
		if walker.has_method("trigger_landing_fov_kick"):
			walker.call("trigger_landing_fov_kick", 4.5)
		if walker.has_method("apply_land_shake"):
			walker.call("apply_land_shake")
	if had_trick or impact > 1.2:
		var sc_ld := _get_soundscape()
		if sc_ld != null and sc_ld.has_method("play_skate_land"):
			sc_ld.call("play_skate_land", impact, surface_kind)
	skate_landed.emit(perfect)
	_trick_name = ""
	if walker.has_method("end_trick_camera"):
		walker.call("end_trick_camera")

	# Seamless landing -> Press chain if holding Ctrl or rapid W->S / S->W tapped
	if can_skate_here and get_planar_speed() >= 0.75:
		if Input.is_key_pressed(KEY_CTRL):
			var p_kind := "nose_press" if (Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)) else "tail_press"
			_enter_press(p_kind, true)
			return
		elif _check_dir_seq("up", "down", 0.30):
			_enter_press("tail_press", false)
			return
		elif _check_dir_seq("down", "up", 0.30):
			_enter_press("nose_press", false)
			return

	mode = Mode.GLIDE if can_skate_here else Mode.COAST_OFF
	sub_state = SubState.SKATE_GROUND
	if mode == Mode.COAST_OFF:
		_coast_left = coast_off_seconds
	if combo != null:
		combo.start_bank_window()


func _is_snow_surface() -> bool:
	return surface_kind == "snow"


func _effective_max_speed(sprint: bool) -> float:
	var p: Dictionary = SURFACE_PARAMS.get(surface_kind, SURFACE_PARAMS["snow"])
	return float(p["sprint" if sprint else "cruise"])


func _apply_carve_and_drive(delta: float, control: float, is_press: bool = false) -> void:
	var input := _move_axis()
	var vel := Vector3(walker.velocity.x, 0.0, walker.velocity.z)
	var spd := vel.length()
	var steer := _steer_axis()
	var want_brake := (Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)) and control > 0.5 and not is_press
	var want_push := (input.y < -0.15) and not want_brake and not is_press
	var sprint := Input.is_key_pressed(KEY_SHIFT)

	var pivot_scale := 1.0 if (spd >= 0.25 or want_push or want_brake) else 0.35
	var turn_scale := 0.60 if is_press else 1.0
	var turn_speed := deg_to_rad(108.0 if spd >= 1.2 else 68.0) * pivot_scale * turn_scale
	var d_yaw := -steer * turn_speed * control
	angular_vel = lerpf(angular_vel, d_yaw, 1.0 - exp(-14.0 * delta))
	heading_yaw += d_yaw * delta
	_heading = Vector3(-sin(heading_yaw), 0.0, -cos(heading_yaw)).normalized()
	var right := Vector3(cos(heading_yaw), 0.0, -sin(heading_yaw)).normalized()

	var p: Dictionary = SURFACE_PARAMS.get(surface_kind, SURFACE_PARAMS["snow"])
	var max_spd: float = float(p["sprint" if sprint else "cruise"])
	if _boost_left > 0.0:
		max_spd *= 1.10
	var soft_cap := max_spd * 1.08

	if control <= 0.5:
		# Airborne inertia preserves momentum with gentle mid-air trim (don't turn heading yaw during free spin)
		edging = 0.0
		lateral_slip = lerpf(lateral_slip, 0.0, 1.0 - exp(-6.0 * delta))
		if vel.length() > 0.12 and absf(steer) > 0.05:
			vel = vel.rotated(Vector3.UP, d_yaw * 0.14 * delta)
		if vel.length() > soft_cap:
			vel = vel.normalized() * soft_cap
		v_fwd = vel.dot(_heading)
		walker.velocity.x = vel.x
		walker.velocity.z = vel.z
		return

	# Gravity projection along slope surface + subtle pumping while holding W on ramps
	if ground_normal.y < 0.985 and ground_normal.y > 0.55:
		var g_slope := (Vector3.DOWN - ground_normal * Vector3.DOWN.dot(ground_normal)) * walker.gravity * 0.45
		vel.x += g_slope.x * delta
		vel.z += g_slope.z * delta
		if not is_press and (input.y < -0.15) and spd > 0.6:
			var pump_dir := Vector3(vel.x, 0.0, vel.z).normalized()
			vel += pump_dir * (0.9 * delta)

	# Orthogonal velocity decomposition into forward along board (-Z) and lateral perpendicular (+right)
	var proj_fwd := vel.dot(_heading)
	var proj_lat := vel.dot(right)
	edging = clampf(absf(steer) * smoothstep(0.35, 1.85, spd), 0.0, 1.0)

	if want_brake and spd > 0.35:
		braking = true
		edging = 0.0
		if _push_anim_left > 0.0:
			_push_anim_left = 0.0
			pushing = false
			if walker.lolita_motion != null:
				walker.lolita_motion.trigger_skate_action("abort_push")
		var lat_grip_b: float = float(p["lat_grip_flat"]) * 0.55
		proj_lat *= exp(-lat_grip_b * delta)
		proj_fwd = move_toward(proj_fwd, 0.0, float(p["brake_decel"]) * delta)
	else:
		var lat_grip: float = lerpf(float(p["lat_grip_flat"]), float(p["lat_grip_edge"]), edging)
		var lat_next := proj_lat * exp(-lat_grip * delta)
		var lat_scrub := absf(proj_lat - lat_next)
		proj_lat = lat_next

		# Edging converts scrubbed lateral momentum into forward carve drive with a smooth soft cap
		if proj_fwd >= 0.0 and edging > 0.08:
			var headroom := clampf(1.0 - smoothstep(max_spd * 0.72, soft_cap, proj_fwd), 0.0, 1.0)
			var rebound := lat_scrub * float(p["rebound_eff"]) * edging * headroom
			proj_fwd = minf(proj_fwd + rebound, soft_cap)

		if absf(steer) > 0.35 and _push_anim_left > 0.0:
			_push_anim_left = 0.0
			pushing = false
			if walker.lolita_motion != null:
				walker.lolita_motion.trigger_skate_action("abort_push")

		if want_push:
			if _push_cooldown <= 0.0 and walker.is_on_floor() and spd < 3.1 and proj_fwd < max_spd * 0.62 and absf(steer) < 0.35:
				var boost := (1.45 if sprint else 1.18) if surface_kind == "snow" else (1.25 if sprint else 0.98)
				proj_fwd = minf(proj_fwd + boost, max_spd)
				pushing = true
				_push_anim_left = 0.80
				_push_cooldown = 1.25 if surface_kind == "snow" else 1.35
				if walker.lolita_motion != null:
					walker.lolita_motion.trigger_skate_action("push")
				_play_oneshot(SNOW_PACK if surface_kind == "snow" else ICE_CREAK, _rng.randf_range(0.92, 1.06), -8.5)
			var drive_rate: float = float(p["accel"]) * (1.25 if sprint else 1.0)
			proj_fwd = lerpf(proj_fwd, max_spd, 1.0 - exp(-drive_rate * 0.45 * control * delta))
		else:
			var drag_mul := 0.55 if is_press else 1.0
			proj_fwd *= exp(-float(p["fwd_drag"]) * drag_mul * delta)

		if absf(steer) < 0.05 and spd > 0.6:
			heading_yaw = lerp_angle(heading_yaw, atan2(-vel.x, -vel.z), 1.0 - exp(-2.2 * delta))
			_heading = Vector3(-sin(heading_yaw), 0.0, -cos(heading_yaw)).normalized()
			right = Vector3(cos(heading_yaw), 0.0, -sin(heading_yaw)).normalized()

	vel = _heading * proj_fwd + right * proj_lat
	if vel.length() > soft_cap:
		vel = vel.normalized() * soft_cap
	v_fwd = vel.dot(_heading)
	lateral_slip = vel.dot(right)
	walker.velocity.x = vel.x
	walker.velocity.z = vel.z


func _apply_gravity(delta: float, scale: float) -> void:
	if not walker.is_on_floor():
		walker.velocity.y -= walker.gravity * scale * delta
	elif walker.velocity.y < 0.0:
		walker.velocity.y = -0.2


func _exclude_grind_rails_from_ice_ray() -> void:
	if _ice_ray == null or not is_inside_tree():
		return
	for node in get_tree().get_nodes_in_group(GRIND_GROUP):
		if node is CollisionObject3D:
			_ice_ray.add_exception(node as CollisionObject3D)


func _update_ice_query(delta: float = 0.016) -> void:
	on_ice = false
	on_snow = false
	can_skate_here = false
	var target_normal := Vector3.UP
	if _ice_ray != null:
		if _ice_ray.get_collision_mask() != 0:
			_exclude_grind_rails_from_ice_ray()
		_ice_ray.force_raycast_update()
		if _ice_ray.is_colliding():
			var col := _ice_ray.get_collider()
			on_ice = _collider_is_ice(col)
			on_snow = _collider_is_snow(col)
			var hit_n := _ice_ray.get_collision_normal()
			if hit_n.y > 0.72:
				target_normal = hit_n.normalized()
	if mode == Mode.JUMP_1 or mode == Mode.TRICK or (walker != null and not walker.is_on_floor()):
		target_normal = Vector3.UP
	ground_normal = ground_normal.lerp(target_normal.normalized(), 1.0 - exp(-12.0 * maxf(delta, 0.005)))
	ground_normal = ground_normal.normalized() if ground_normal.length_squared() > 0.0001 else Vector3.UP
	if walker != null:
		if walker.current_surface_type == "snow":
			on_snow = true
		var sheltered_stone := walker.is_sheltered and walker.current_surface_type == "stone"
		can_skate_here = (on_ice or on_snow) and not sheltered_stone

	if on_ice and not _on_packed_snow():
		surface_kind = "ice"
	elif on_snow or _on_packed_snow():
		surface_kind = "snow"
	else:
		surface_kind = "stone"


func _update_snow_mask() -> void:
	if walker == null:
		snow_mask = 0.0
		return
	if on_ice:
		snow_mask = IceSurface.snow_mask_at(walker.global_position.x, walker.global_position.z)
	elif on_snow:
		snow_mask = 1.0
	else:
		snow_mask = 0.0


func _collider_is_ice(collider: Object) -> bool:
	if collider == null or not (collider is Node):
		return false
	var node := collider as Node
	var depth := 0
	while node != null and depth < 4:
		if node.is_in_group(ICE_GROUP):
			return true
		if node.has_meta("ice_surface") and bool(node.get_meta("ice_surface")):
			return true
		node = node.get_parent()
		depth += 1
	return false


func _collider_is_snow(collider: Object) -> bool:
	if collider == null or not (collider is Node):
		return false
	var node := collider as Node
	var depth := 0
	while node != null and depth < 4:
		if node.has_meta("surface_type") and String(node.get_meta("surface_type")) == "snow":
			return true
		node = node.get_parent()
		depth += 1
	return false


func _on_packed_snow() -> bool:
	return (not on_ice and on_snow) or snow_mask >= 0.50


func _refresh_prompt() -> void:
	var show := false
	var text := ""
	if walker != null and walker.is_movement_enabled and not _blocked_by_other_interact():
		if mode == Mode.WALK and can_skate_here:
			show = true
			text = "%s · %s" % [PROMPT_MOUNT, "雪道" if not on_ice else ("积雪" if _on_packed_snow() else "冰面")]
		elif mode == Mode.GRIND:
			show = true
			text = PROMPT_GRIND
		elif mode == Mode.PRESS:
			show = true
			text = PROMPT_PRESS
		elif mode == Mode.JUMP_1 or mode == Mode.TRICK:
			show = true
			text = PROMPT_AIR
		elif mode != Mode.WALK and mode != Mode.DISMOUNTING:
			show = true
			text = "%s · %s" % [PROMPT_DISMOUNT, "雪道" if not on_ice else ("积雪" if _on_packed_snow() else "冰面")]
	if show != _prompt_visible or text != _prompt_text:
		_prompt_visible = show
		_prompt_text = text
		skate_prompt_changed.emit(_prompt_visible, _prompt_text)


func _is_near_snowman() -> bool:
	var snowman := get_tree().get_first_node_in_group("snowman_builder")
	return snowman != null and snowman.has_method("is_near_spot") and bool(snowman.call("is_near_spot"))


func _blocked_by_other_interact() -> bool:
	var bench := get_tree().get_first_node_in_group("bench_sit")
	if bench != null and bench.has_method("is_seated") and bool(bench.call("is_seated")):
		return true
	var photo := get_tree().get_first_node_in_group("photo_mode")
	if photo != null and "is_active" in photo and bool(photo.get("is_active")):
		return true
	return false


func _move_axis() -> Vector2:
	var v := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		v.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		v.y += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		v.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		v.x += 1.0
	if v.length_squared() > 1.0:
		v = v.normalized()
	return v


func _steer_axis() -> float:
	return _move_axis().x


func _get_character_root() -> Node3D:
	if walker == null:
		return null
	return walker.find_child("CharacterRoot", true, false) as Node3D


func _get_visual_parent() -> Node3D:
	if walker == null:
		return null
	var decouple := walker.get_node_or_null("VisualDecoupleRoot") as Node3D
	return decouple if decouple != null else walker


func _ensure_nodes() -> void:
	if walker == null:
		return
	_ice_ray = walker.get_node_or_null("IceRayCast") as RayCast3D
	if _ice_ray == null:
		_ice_ray = RayCast3D.new()
		_ice_ray.name = "IceRayCast"
		walker.add_child(_ice_ray)
	_ice_ray.position = Vector3(0.0, 0.45, 0.0)
	_ice_ray.target_position = Vector3(0.0, -1.45, 0.0)
	_ice_ray.collide_with_areas = false
	_ice_ray.enabled = true
	_ice_ray.exclude_parent = true
	_ice_ray.add_exception(walker)
	_exclude_grind_rails_from_ice_ray()

	_board_col = walker.get_node_or_null("BoardCollisionHelper") as CollisionShape3D
	if _board_col == null:
		_board_col = CollisionShape3D.new()
		_board_col.name = "BoardCollisionHelper"
		var bshape := BoxShape3D.new()
		bshape.size = Vector3(0.24, 0.14, 0.86)
		_board_col.shape = bshape
		_board_col.position = Vector3(0.0, 0.19, 0.0)
		_board_col.disabled = true
		walker.add_child(_board_col)

	var vis_parent := _get_visual_parent()
	_mount = walker.find_child("SkateboardMount", true, false) as Node3D
	if _mount != null and _mount.get_parent() != vis_parent and vis_parent != null:
		_mount.get_parent().remove_child(_mount)
		vis_parent.add_child(_mount)
	if _mount == null:
		_mount = Node3D.new()
		_mount.name = "SkateboardMount"
		(vis_parent if vis_parent != null else walker).add_child(_mount)
	_mount.position = Vector3.ZERO
	_mount.scale = Vector3.ONE


func _build_board_visual() -> void:
	if _mount == null:
		return
	var existing := _mount.get_node_or_null("BoardMesh")
	if existing != null:
		existing.queue_free()
	_board = Node3D.new()
	_board.name = "BoardMesh"
	_mount.add_child(_board)
	_is_snowskate = false
	if not _try_load_board_glb():
		_build_fallback_board()

	_spray_l = _make_spray("SnowSprayLeft", Vector3(-0.11, 0.02, 0.28))
	_spray_r = _make_spray("SnowSprayRight", Vector3(0.11, 0.02, 0.28))
	_burst = _make_burst()
	_sparks = _make_sparks()
	_double_jump_ring = _make_double_jump_ring()
	_grind_ice_chips = _make_grind_ice_chips()
	_mount.add_child(_spray_l)
	_mount.add_child(_spray_r)
	_mount.add_child(_burst)
	_mount.add_child(_sparks)
	_mount.add_child(_grind_ice_chips)
	if walker != null:
		walker.add_child.call_deferred(_double_jump_ring)

	_scrape_player = AudioStreamPlayer3D.new()
	_scrape_player.name = "IceScrape"
	_scrape_player.max_distance = 18.0
	_scrape_player.volume_db = -80.0
	_mount.add_child(_scrape_player)

	_oneshot_player = AudioStreamPlayer3D.new()
	_oneshot_player.name = "SkateOneShot"
	_oneshot_player.max_distance = 22.0
	_mount.add_child(_oneshot_player)


func _instantiate_glb(res_path: String) -> Node3D:
	if ResourceLoader.exists(res_path):
		var packed := ResourceLoader.load(res_path) as PackedScene
		if packed != null:
			return packed.instantiate() as Node3D
	var abs_path := ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(abs_path):
		var gltf := GLTFDocument.new()
		var state := GLTFState.new()
		if gltf.append_from_file(abs_path, state) == OK:
			return gltf.generate_scene(state) as Node3D
	return null


func _try_load_board_glb() -> bool:
	for snow_path in [SNOWSKATE_GLB, SNOWSKATE_FALLBACK_GLB]:
		var inst := _instantiate_glb(snow_path)
		if inst != null:
			_is_snowskate = true
			inst.name = "SnowskateDeck"
			inst.position = Vector3.ZERO
			inst.scale = Vector3.ONE
			_board.add_child(inst)
			_tune_snowskate_materials(inst)
			return true
	return false


func _tune_snowskate_materials(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		mi.layers = 1
		if mi.mesh != null:
			for s in mi.mesh.get_surface_count():
				var mat := mi.get_active_material(s)
				if mat is BaseMaterial3D:
					var bm := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
					bm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
					bm.clearcoat_enabled = true
					bm.clearcoat = 0.22
					bm.clearcoat_roughness = 0.22
					mi.set_surface_override_material(s, bm)
	for child in node.get_children():
		_tune_snowskate_materials(child)


func _build_fallback_board() -> void:
	_is_snowskate = true
	var deck := MeshInstance3D.new()
	deck.name = "FallbackSnowskateDeck"
	deck.mesh = _make_board_mesh()
	deck.material_override = _make_board_material()
	_board.add_child(deck)


func _make_board_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hx := 0.11
	var hz := 0.41
	var hy := 0.010
	var nose := 0.08
	var pts := [
		Vector3(-hx, 0.0, -hz + nose), Vector3(hx, 0.0, -hz + nose),
		Vector3(hx, 0.0, hz - nose), Vector3(-hx, 0.0, hz - nose),
	]
	_quad(st, pts[0], pts[1], pts[2], pts[3])
	_quad(st, Vector3(-hx, -hy * 2.0, -hz + nose), Vector3(-hx, -hy * 2.0, hz - nose), Vector3(hx, -hy * 2.0, hz - nose), Vector3(hx, -hy * 2.0, -hz + nose))
	st.generate_normals()
	return st.commit()


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	st.set_uv(Vector2(0, 0))
	st.add_vertex(a)
	st.set_uv(Vector2(1, 1))
	st.add_vertex(c)
	st.set_uv(Vector2(0, 1))
	st.add_vertex(d)
	st.set_uv(Vector2(0, 0))
	st.add_vertex(a)
	st.set_uv(Vector2(1, 0))
	st.add_vertex(b)
	st.set_uv(Vector2(1, 1))
	st.add_vertex(c)


func _make_board_material() -> Material:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.85, 0.88)
	mat.roughness = 0.35
	mat.metallic = 0.06
	return mat


func _make_spray(node_name: String, pos: Vector3) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = node_name
	p.amount = 56
	p.lifetime = 0.52
	p.emitting = false
	p.local_coords = false
	p.position = pos
	var proc := ParticleProcessMaterial.new()
	proc.direction = Vector3(0.0, 0.42, 0.92)
	proc.spread = 32.0
	proc.initial_velocity_min = 0.70
	proc.initial_velocity_max = 2.05
	proc.gravity = Vector3(0.0, -2.1, 0.0)
	proc.scale_min = 0.07
	proc.scale_max = 0.15
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.20, 1.0])
	fade.colors = PackedColorArray([Color(0.96, 0.98, 1.0, 0.0), Color(0.95, 0.98, 1.0, 0.52), Color(0.95, 0.98, 1.0, 0.0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	proc.color_ramp = ramp
	p.process_material = proc
	p.draw_pass_1 = _particle_quad()
	return p


func _make_burst() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = "LandingBurst"
	p.amount = 36
	p.lifetime = 0.48
	p.one_shot = true
	p.emitting = false
	p.explosiveness = 0.92
	p.local_coords = false
	var proc := ParticleProcessMaterial.new()
	proc.direction = Vector3(0.0, 0.2, 0.0)
	proc.spread = 180.0
	proc.initial_velocity_min = 1.1
	proc.initial_velocity_max = 2.6
	proc.gravity = Vector3(0.0, -2.2, 0.0)
	proc.scale_min = 0.09
	proc.scale_max = 0.18
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.18, 1.0])
	fade.colors = PackedColorArray([Color(0.96, 0.98, 1.0, 0.0), Color(0.96, 0.98, 1.0, 0.65), Color(0.96, 0.98, 1.0, 0.0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	proc.color_ramp = ramp
	p.process_material = proc
	p.draw_pass_1 = _particle_quad()
	return p


func _crystalline_quad(sz: Vector2, core_col: Color, edge_col: Color) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = sz
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.vertex_color_use_as_albedo = true
	var tex := GradientTexture2D.new()
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.gradient = Gradient.new()
	tex.gradient.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	tex.gradient.colors = PackedColorArray([core_col, edge_col, Color(edge_col.r, edge_col.g, edge_col.b, 0.0)])
	mat.albedo_texture = tex
	q.material = mat
	return q


func _make_sparks() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = "GrindSparks"
	p.amount = 64
	p.lifetime = 0.22
	p.emitting = false
	p.local_coords = false
	p.position = Vector3(0.0, 0.015, 0.0)
	var proc := ParticleProcessMaterial.new()
	proc.direction = Vector3(0.0, 0.45, 0.0)
	proc.spread = 58.0
	proc.initial_velocity_min = 0.95
	proc.initial_velocity_max = 2.45
	proc.gravity = Vector3(0.0, -4.6, 0.0)
	proc.scale_min = 0.75
	proc.scale_max = 1.45
	proc.color = Color(1.0, 0.95, 0.80, 0.95)
	p.process_material = proc
	p.draw_pass_1 = _crystalline_quad(Vector2(0.036, 0.036), Color(1.0, 0.98, 0.88, 1.0), Color(0.86, 0.95, 1.0, 0.55))
	return p


func _make_double_jump_ring() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = "DoubleJumpSnowRing"
	p.top_level = true
	p.amount = 72
	p.lifetime = 0.45
	p.one_shot = true
	p.emitting = false
	p.explosiveness = 0.82
	p.local_coords = false
	var proc := ParticleProcessMaterial.new()
	proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	proc.emission_ring_axis = Vector3.UP
	proc.emission_ring_height = 0.04
	proc.emission_ring_radius = 0.34
	proc.emission_ring_inner_radius = 0.20
	proc.direction = Vector3(0.0, 0.12, 0.0)
	proc.spread = 22.0
	proc.radial_velocity_min = 1.8
	proc.radial_velocity_max = 3.2
	proc.gravity = Vector3(0.0, -0.6, 0.0)
	proc.scale_min = 1.1
	proc.scale_max = 1.9
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.18, 1.0])
	fade.colors = PackedColorArray([
		Color(0.95, 0.99, 1.0, 0.0),
		Color(0.92, 0.98, 1.0, 0.90),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	proc.color_ramp = ramp
	p.process_material = proc
	p.draw_pass_1 = _particle_quad()
	return p


func _make_grind_ice_chips() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = "GrindIceChips"
	p.amount = 48
	p.lifetime = 0.32
	p.emitting = false
	p.local_coords = false
	p.position = Vector3(0.0, 0.018, 0.0)
	var proc := ParticleProcessMaterial.new()
	proc.direction = Vector3(0.0, 0.38, 0.65)
	proc.spread = 52.0
	proc.initial_velocity_min = 1.1
	proc.initial_velocity_max = 2.8
	proc.gravity = Vector3(0.0, -5.8, 0.0)
	proc.scale_min = 0.6
	proc.scale_max = 1.25
	proc.color = Color(0.90, 0.97, 1.0, 0.92)
	p.process_material = proc
	p.draw_pass_1 = _crystalline_quad(Vector2(0.048, 0.048), Color(0.96, 0.99, 1.0, 0.95), Color(0.76, 0.92, 1.0, 0.45))
	return p


func _particle_quad() -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(0.14, 0.14)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.vertex_color_use_as_albedo = true
	var tex := GradientTexture2D.new()
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.gradient = Gradient.new()
	tex.gradient.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	tex.gradient.colors = PackedColorArray([
		Color(0.98, 0.99, 1.0, 0.90),
		Color(0.95, 0.98, 1.0, 0.42),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	mat.albedo_texture = tex
	q.material = mat
	return q


func _set_board_visible(vis: bool) -> void:
	if _mount != null:
		_mount.visible = vis
	if not vis:
		if _spray_l != null:
			_spray_l.emitting = false
		if _spray_r != null:
			_spray_r.emitting = false
		if _sparks != null:
			_sparks.emitting = false
		if _grind_ice_chips != null:
			_grind_ice_chips.emitting = false


func _deck_height() -> float:
	return SNOWSKATE_DECK_Y + absf(lean_ratio) * 0.010


func _update_board_pose(delta: float) -> void:
	if walker == null:
		return
	var root := _get_character_root()
	if root == null:
		return
	if mode == Mode.WALK:
		_mesh_lean = lerpf(_mesh_lean, 0.0, 1.0 - exp(-10.0 * delta))
		root.quaternion = root.quaternion.slerp(Quaternion.IDENTITY, 1.0 - exp(-10.0 * delta))
		root.position.y = lerpf(root.position.y, 0.0, 1.0 - exp(-10.0 * delta))
		root.position.z = lerpf(root.position.z, 0.0, 1.0 - exp(-10.0 * delta))
		root.scale = root.scale.lerp(Vector3.ONE, 1.0 - exp(-10.0 * delta))
		return

	var stance := STANCE_YAW_RAD
	var target_grind_yaw := _grind_target_yaw if mode == Mode.GRIND else 0.0
	_grind_board_yaw = lerpf(_grind_board_yaw, target_grind_yaw, 1.0 - exp(-18.0 * delta))
	var ride_blend := 1.0
	if mode == Mode.MOUNTING:
		ride_blend = clampf(_mount_t / 0.34, 0.0, 1.0)
	elif mode == Mode.DISMOUNTING:
		ride_blend = 1.0 - clampf(_dismount_t / 0.34, 0.0, 1.0)

	var board_local_yaw := wrapf(heading_yaw - walker.rotation.y, -PI, PI)
	var target_brake_yaw := (deg_to_rad(28.0) * (1.0 if lean_ratio >= 0.0 else -1.0)) if braking else 0.0
	_brake_yaw_visual = lerpf(_brake_yaw_visual, target_brake_yaw, 1.0 - exp(-11.0 * delta))
	var target_deck_y := _deck_height() * ride_blend
	var has_decouple := walker.get_node_or_null("VisualDecoupleRoot") != null

	if has_decouple:
		# VisualDecoupleRoot owns heading yaw, brake yaw, ground normal alignment & carve roll
		# so SnowskateMount and CharacterRoot stay locked in one chassis space with zero boot lift.
		var rider_stance := Quaternion(Vector3.UP, stance * ride_blend)
		root.quaternion = root.quaternion.slerp(rider_stance, 1.0 - exp(-16.0 * delta))
		root.position.y = lerpf(root.position.y, maxf(0.0, target_deck_y - 0.008), 1.0 - exp(-16.0 * delta))
		root.position.z = lerpf(root.position.z, 0.0, 1.0 - exp(-12.0 * delta))
		root.scale = root.scale.lerp(Vector3.ONE, 1.0 - exp(-12.0 * delta))
		if _mount != null:
			_mount.rotation = Vector3.ZERO
			_mount.position = Vector3(0.0, target_deck_y, 0.0)
	else:
		var carve_roll := 0.0 if (mode == Mode.GRIND or mode == Mode.DISMOUNTING) else (-lean_ratio * 0.20 * ride_blend)
		var rider_basis := Basis(Vector3.UP, board_local_yaw + _brake_yaw_visual) \
			* Basis(Vector3.BACK, carve_roll) \
			* Basis(Vector3.UP, stance * ride_blend)
		root.quaternion = root.quaternion.slerp(rider_basis.get_rotation_quaternion(), 1.0 - exp(-15.0 * delta))
		root.position.y = lerpf(root.position.y, maxf(0.0, target_deck_y - 0.008), 1.0 - exp(-15.0 * delta))
		root.position.z = lerpf(root.position.z, 0.0, 1.0 - exp(-10.0 * delta))
		root.scale = root.scale.lerp(Vector3.ONE, 1.0 - exp(-10.0 * delta))
		if _mount != null:
			_mount.rotation = Vector3(0.0, board_local_yaw + _brake_yaw_visual, carve_roll)
			_mount.position = Vector3(0.0, target_deck_y, 0.0)

	if _board == null:
		return
	if mode == Mode.TRICK or absf(_board_flip_roll) > 0.001 or absf(_board_flip_yaw) > 0.001 or _grab_blend > 0.01:
		_board.rotation = Vector3(0.08 * _grab_blend, _board_flip_yaw, _board_flip_roll)
		_board.position = Vector3(0.0, _board_flip_drop, 0.0)
	else:
		_board.rotation = _board.rotation.lerp(Vector3.ZERO, 1.0 - exp(-14.0 * delta))
		_board.position = _board.position.lerp(Vector3.ZERO, 1.0 - exp(-14.0 * delta))


func _reset_mesh_pose() -> void:
	if walker == null:
		return
	var root := _get_character_root()
	if root == null:
		return
	root.rotation = Vector3.ZERO
	root.position.y = 0.0
	root.position.z = 0.0
	root.scale = Vector3.ONE
	if _mount != null:
		_mount.rotation = Vector3.ZERO
		_mount.position = Vector3.ZERO
	_reset_board_spin()


func _snap_rider_onto_deck() -> void:
	if walker == null:
		return
	var root := _get_character_root()
	if root == null:
		return
	var deck_h := _deck_height()
	var has_decouple := walker.get_node_or_null("VisualDecoupleRoot") != null
	if has_decouple:
		root.position.y = 0.0 if mode == Mode.MOUNTING else maxf(0.0, deck_h - 0.008)
		root.rotation = Vector3(0.0, 0.0 if mode == Mode.MOUNTING else STANCE_YAW_RAD, 0.0)
		if _mount != null:
			_mount.rotation = Vector3.ZERO
			_mount.position = Vector3(0.0, 0.0 if mode == Mode.MOUNTING else deck_h, 0.0)
	else:
		var board_local_yaw := wrapf(heading_yaw - walker.rotation.y, -PI, PI)
		if mode == Mode.MOUNTING:
			root.position.y = 0.0
			root.rotation.y = board_local_yaw
		else:
			root.position.y = deck_h
			root.rotation.y = board_local_yaw + STANCE_YAW_RAD
		if _mount != null:
			_mount.rotation.y = board_local_yaw
			_mount.position = Vector3(0.0, 0.0 if mode == Mode.MOUNTING else deck_h, 0.0)


func _reset_board_spin() -> void:
	if _board != null:
		_board.rotation = Vector3.ZERO
		_board.position = Vector3.ZERO


func _update_fx(delta: float) -> void:
	var spd := get_planar_speed()
	var grounded := walker != null and walker.is_on_floor() and sub_state == SubState.SKATE_GROUND
	var slip_r := clampf((maxf(lateral_slip, 0.0) - 0.12) / 1.35, 0.0, 1.0)
	var slip_l := clampf((maxf(-lateral_slip, 0.0) - 0.12) / 1.35, 0.0, 1.0)
	var brake_mag := clampf(spd / 3.0, 0.0, 1.0) if (braking and grounded and spd > 0.45) else 0.0
	var revert_mag := 0.85 if (grounded and _revert_left > 0.0) else 0.0
	var base_wake := 0.22 if (grounded and surface_kind == "snow" and spd > 1.15) else 0.0
	var surf_gain := 1.0 if surface_kind == "snow" else 0.62

	var mag_l := clampf(maxf(maxf(slip_l, brake_mag * 0.88), revert_mag) * surf_gain + base_wake * 0.55, 0.0, 1.0)
	var mag_r := clampf(maxf(maxf(slip_r, brake_mag * 0.88), revert_mag) * surf_gain + base_wake * 0.55, 0.0, 1.0)

	_apply_spray_emitter(_spray_l, grounded and spd > 0.55 and mag_l > 0.06, mag_l, -1.0)
	_apply_spray_emitter(_spray_r, grounded and spd > 0.55 and mag_r > 0.06, mag_r, 1.0)
	if _sparks != null:
		_sparks.emitting = sub_state == SubState.SKATE_GRIND and spd > 1.2
	if _grind_ice_chips != null:
		_grind_ice_chips.emitting = sub_state == SubState.SKATE_GRIND and spd > 1.2
	if _scrape_player != null and _scrape_player.playing:
		_scrape_player.stop()
	var sc_fx := _get_soundscape()
	if sc_fx != null and sc_fx.has_method("update_skate_audio"):
		var audio_on := mode != Mode.WALK and mode != Mode.DISMOUNTING
		sc_fx.call("update_skate_audio", audio_on, grounded, sub_state == SubState.SKATE_GRIND, spd, lateral_slip, edging, braking, surface_kind, delta, mode == Mode.PRESS)


func _apply_spray_emitter(p: GPUParticles3D, active: bool, mag: float, side_sign: float) -> void:
	if p == null:
		return
	p.emitting = active
	if not active:
		return
	p.amount_ratio = clampf(mag, 0.08, 1.0)
	var proc := p.process_material as ParticleProcessMaterial
	if proc != null:
		proc.direction = Vector3(side_sign * (0.28 + 0.45 * mag), 0.36 + 0.20 * mag, 0.78).normalized()
		proc.initial_velocity_min = lerpf(0.45, 1.75, mag)
		proc.initial_velocity_max = lerpf(1.15, 3.85, mag)


func _init_track_pool() -> void:
	if walker == null or not is_inside_tree():
		return
	_track_pool_root = walker.get_node_or_null("SnowskateTrackPool") as Node3D
	if _track_pool_root == null:
		_track_pool_root = Node3D.new()
		_track_pool_root.name = "SnowskateTrackPool"
		_track_pool_root.top_level = true
		walker.add_child.call_deferred(_track_pool_root)

	var tex_pair := _build_twin_track_textures()
	_track_albedo = tex_pair[0]
	_track_normal = tex_pair[1]

	for i in range(TRACK_POOL_SIZE):
		var decal := Decal.new()
		decal.name = "SnowskateTrack_%02d" % i
		decal.size = Vector3(0.28, 0.24, 0.62)
		decal.texture_albedo = _track_albedo
		decal.texture_normal = _track_normal
		decal.upper_fade = 0.30
		decal.lower_fade = 0.30
		decal.cull_mask = 1
		decal.visible = false
		_track_pool_root.add_child(decal)
		_track_decals.append(decal)


func _build_twin_track_textures() -> Array[Texture2D]:
	var sz := 128
	var alb := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var nor := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	for y in range(sz):
		var v := (float(y) / float(sz - 1)) * 2.0 - 1.0
		var v_fade := smoothstep(1.0, 0.68, absf(v))
		for x in range(sz):
			var u := (float(x) / float(sz - 1)) * 2.0 - 1.0
			var d_l := absf(u + 0.42) / 0.16
			var d_r := absf(u - 0.42) / 0.16
			var g_l := clampf(1.0 - smoothstep(0.35, 1.0, d_l), 0.0, 1.0)
			var g_r := clampf(1.0 - smoothstep(0.35, 1.0, d_r), 0.0, 1.0)
			var groove := maxf(g_l, g_r) * v_fade
			alb.set_pixel(x, y, Color(0.58, 0.68, 0.84, groove * 0.78))
			var slope_x := 0.0
			if d_l < 1.2:
				slope_x += clampf((u + 0.42) / 0.16, -1.0, 1.0) * 0.55 * v_fade
			if d_r < 1.2:
				slope_x += clampf((u - 0.42) / 0.16, -1.0, 1.0) * 0.55 * v_fade
			var n := Vector3(slope_x, 0.0, 1.0).normalized()
			nor.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5, 1.0))
	var out: Array[Texture2D] = [ImageTexture.create_from_image(alb), ImageTexture.create_from_image(nor)]
	return out


func _update_snow_tracks(_delta: float) -> void:
	if walker == null:
		return
	var skating := mode != Mode.WALK and mode != Mode.DISMOUNTING
	var grounded_now := walker.is_on_floor() and mode != Mode.GRIND
	var on_snow_ground := grounded_now and (surface_kind == "snow" or (on_ice and _on_packed_snow()))
	if _snow_painter != null:
		_snow_painter.update_skate_stamp(skating, on_snow_ground, walker.global_position, lateral_slip, edging, braking)
	if _ice_ribbon != null:
		_ice_ribbon.update_draw(skating, grounded_now and on_ice, walker.global_position)


func spawn_track_at(world_pos: Vector3, yaw: float) -> Decal:
	if _track_decals.is_empty():
		return null
	var decal := _track_decals[_track_cursor]
	_track_cursor = (_track_cursor + 1) % _track_decals.size()
	_track_total += 1
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw)).normalized()
	var right := fwd.cross(Vector3.UP).normalized()
	var basis := Basis(right, Vector3.UP, -fwd)
	decal.global_transform = Transform3D(basis, world_pos + Vector3(0.0, 0.015, 0.0))
	decal.size = Vector3(0.32 if braking else 0.25, 0.22, 0.62)
	var alpha := 0.80 if _is_snow_surface() else 0.44
	decal.modulate = Color(1.0, 1.0, 1.0, alpha)
	decal.visible = true
	return decal


func _grind_ride_y() -> float:
	if _active_grind_rail != null and is_instance_valid(_active_grind_rail) and walker != null:
		var q: Dictionary = _active_grind_rail.query_closest(walker.global_position)
		if q.has("point"):
			return (q["point"] as Vector3).y + 0.004
	return walker.global_position.y if walker != null else 0.0


func get_grind_ride_y() -> float:
	return _grind_ride_y()


func _play_oneshot(path: String, pitch: float, db: float) -> void:
	if _oneshot_player == null or not ResourceLoader.exists(path):
		return
	_oneshot_player.stream = load(path) as AudioStream
	_oneshot_player.pitch_scale = pitch
	_oneshot_player.volume_db = db
	_oneshot_player.play()
