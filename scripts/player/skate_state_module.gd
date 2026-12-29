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

enum Mode { WALK, MOUNTING, GLIDE, JUMP_1, TRICK, COAST_OFF, GRIND, DISMOUNTING }
enum SubState { NONE, SKATE_GROUND, SKATE_AIR, SKATE_GRIND }

const ICE_GROUP := "ice_surface"
const GRIND_GROUP := "ice_grind_rail"
const PROMPT_MOUNT := "[R] 踏上雪地滑板"
const PROMPT_DISMOUNT := "[R] 下板  ·  [W] 蹬雪  ·  [A/D] 压弯  ·  [S] 刹停  ·  [Shift] 俯冲"
const PROMPT_GRIND := "[Space] 跳离石栏  ·  [R] 下板"

const SNOWSKATE_GLB := "res://TripoModels/Snowskate/Snowskate.glb"
const SNOWSKATE_FALLBACK_GLB := "res://assets/models/props/Snowskate.glb"
const ICE_CREAK := "res://assets/audio/ambience/ice_creak_01.wav"
const SNOW_PACK := "res://assets/audio/ui/snow_pack.wav"
const IceSurface := preload("res://scripts/world/ice_surface_query.gd")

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
@export var trick_lift: float = 1.80
@export var hang_gravity_scale: float = 0.46
@export var hang_seconds: float = 0.36
@export var coast_off_seconds: float = 0.65
@export var perfect_boost: float = 1.12
@export var perfect_boost_seconds: float = 1.4
@export var coyote_seconds: float = 0.12

var walker: WalkerController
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
var _scrape_player: AudioStreamPlayer3D
var _oneshot_player: AudioStreamPlayer3D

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
var _trick_name: String = ""
var _trick_t: float = 0.0
var _trick_dur: float = 0.72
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
var _grind_a: Vector3 = Vector3.ZERO
var _grind_b: Vector3 = Vector3.ZERO
var _grind_top: float = -1.04
var _grind_dir: Vector3 = Vector3.FORWARD
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	walker = get_parent() as WalkerController
	_ensure_nodes()
	_build_board_visual()
	_init_track_pool()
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


func get_brake_yaw_visual() -> float:
	return _brake_yaw_visual


func is_using_snowskate() -> bool:
	return _is_snowskate


func get_track_count() -> int:
	return _track_total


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
	if walker == null or not walker.is_movement_enabled:
		return false
	if _blocked_by_other_interact():
		return false
	if event is InputEventKey and event.pressed and not event.echo:
		var key := event as InputEventKey
		var is_skate_key := (key.keycode == KEY_R or key.physical_keycode == KEY_R) or event.is_action_pressed("interact_skate")
		if is_skate_key:
			if mode == Mode.WALK and can_skate_here:
				try_mount()
				return true
			if mode != Mode.WALK and mode != Mode.DISMOUNTING:
				begin_dismount()
				return true
		if (key.keycode == KEY_SPACE or key.physical_keycode == KEY_SPACE) and mode != Mode.WALK and mode != Mode.MOUNTING and mode != Mode.DISMOUNTING:
			_jump_buffer = 0.12
			return true
	return false


func apply_visual_pose(delta: float) -> void:
	_update_board_pose(delta)


func physics_tick(delta: float) -> void:
	if walker == null:
		return
	if walker.has_method("is_photo_mode_active") and bool(walker.call("is_photo_mode_active")):
		_refresh_prompt()
		return
	_update_ice_query(delta)
	_update_snow_mask()
	_mount_lock = maxf(0.0, _mount_lock - delta)
	_jump_buffer = maxf(0.0, _jump_buffer - delta)
	_boost_left = maxf(0.0, _boost_left - delta)
	_hang_left = maxf(0.0, _hang_left - delta)
	_push_cooldown = maxf(0.0, _push_cooldown - delta)
	_push_anim_left = maxf(0.0, _push_anim_left - delta)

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
		Mode.JUMP_1:
			_tick_air(delta, false)
		Mode.TRICK:
			_tick_air(delta, true)
		Mode.COAST_OFF:
			_tick_coast_off(delta)
		Mode.GRIND:
			_tick_grind(delta)
		Mode.DISMOUNTING:
			_tick_dismounting(delta)
		_:
			pass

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
	if walker.lolita_motion != null:
		walker.lolita_motion.trigger_skate_action("mount")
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
		_tick_air(delta, false)
		return
	if not can_skate_here and grounded:
		mode = Mode.COAST_OFF
		_coast_left = coast_off_seconds
		_tick_coast_off(delta)
		return

	if _jump_buffer > 0.0 and grounded:
		_do_ollie()
		return

	_apply_carve_and_drive(delta, 1.0)
	_apply_gravity(delta, 1.0)
	_sync_board_collider()
	_resolve_board_turn_clearance()
	walker.move_and_slide()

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


func _tick_air(delta: float, doing_trick: bool) -> void:
	if doing_trick:
		_trick_t += delta
	if _jump_buffer > 0.0 and mode == Mode.JUMP_1 and not _air_used_trick:
		_begin_trick()

	if _try_begin_grind():
		return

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
	if _jump_buffer > 0.0:
		_jump_buffer = 0.0
		mode = Mode.JUMP_1
		_air_used_trick = false
		walker.velocity.y = ollie_speed * 0.92
		walker.global_position.y = _grind_ride_y()
		_play_oneshot(ICE_CREAK, 1.12, -7.0)
		return

	var along := _grind_dir
	var spd := maxf(get_planar_speed(), 2.4)
	spd *= exp(-0.22 * delta)
	var pos := walker.global_position
	pos += along * spd * delta
	var ab := _grind_b - _grind_a
	var ab_len2 := ab.length_squared()
	var t := 0.0
	if ab_len2 > 0.0001:
		t = (pos - _grind_a).dot(ab) / ab_len2
	if t < 0.0 or t > 1.0:
		mode = Mode.JUMP_1
		walker.velocity = along * spd
		walker.velocity.y = 0.4
		return
	var closest := _grind_a.lerp(_grind_b, t)
	walker.global_position = Vector3(closest.x, _grind_ride_y(), closest.z)
	walker.velocity = along * spd
	heading_yaw = atan2(-along.x, -along.z)
	_heading = along
	lean_ratio = lerpf(lean_ratio, 0.12, 1.0 - exp(-8.0 * delta))
	if walker.has_method("set_skate_camera_feel"):
		walker.call("set_skate_camera_feel", spd, lean_ratio, false)


func _tick_coast_off(delta: float) -> void:
	if can_skate_here:
		mode = Mode.GLIDE
		_tick_skate_ground(delta, walker.is_on_floor())
		return
	if _jump_buffer > 0.0 and walker.is_on_floor():
		_do_ollie()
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


func _do_ollie() -> void:
	_jump_buffer = 0.0
	mode = Mode.JUMP_1
	sub_state = SubState.SKATE_AIR
	_air_used_trick = false
	_push_anim_left = 0.0
	pushing = false
	walker.velocity.y = ollie_speed
	_coyote = 0.0
	if walker.lolita_motion != null:
		walker.lolita_motion.trigger_skate_action("abort_push")
		walker.lolita_motion.trigger_skate_action("ollie")
	_play_oneshot(ICE_CREAK if surface_kind == "ice" else SNOW_PACK, 1.16, -6.5)
	if _burst != null:
		_burst.restart()
		_burst.emitting = true


func _begin_trick() -> void:
	_jump_buffer = 0.0
	_air_used_trick = true
	mode = Mode.TRICK
	_trick_t = 0.0
	_trick_dur = 0.72
	_hang_left = hang_seconds
	walker.velocity.y = maxf(walker.velocity.y, 0.0) + trick_lift
	var steer := _steer_axis()
	var fwd := Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_SHIFT)
	if fwd:
		_trick_name = "kickflip"
	elif steer < -0.2:
		_trick_name = "grab_spin_l"
	elif steer > 0.2:
		_trick_name = "grab_spin_r"
	else:
		_trick_name = "shuvit"
	trick_started.emit(_trick_name)
	_play_oneshot(ICE_CREAK, 0.72, -10.0)
	if walker.has_method("begin_trick_camera"):
		walker.call("begin_trick_camera")


func _try_begin_grind() -> bool:
	if walker == null or get_planar_speed() < 1.6:
		return false
	if walker.velocity.y > 1.4:
		return false
	var rails := get_tree().get_nodes_in_group(GRIND_GROUP)
	var best_d := 0.58
	var chosen: Node = null
	var chosen_t := 0.0
	var p := walker.global_position
	for node in rails:
		if not (node is Node3D) or not node.has_meta("grind_a"):
			continue
		var a: Vector3 = node.get_meta("grind_a")
		var b: Vector3 = node.get_meta("grind_b")
		var top := float(node.get_meta("grind_top_y"))
		if p.y < top - 0.08 or p.y > top + 0.72:
			continue
		var ab := b - a
		var len2 := ab.length_squared()
		if len2 < 0.01:
			continue
		var t := clampf((p - a).dot(ab) / len2, 0.0, 1.0)
		var closest := a.lerp(b, t)
		var d := Vector2(p.x - closest.x, p.z - closest.z).length()
		if d < best_d:
			best_d = d
			chosen = node
			chosen_t = t
	if chosen == null:
		return false
	_grind_a = chosen.get_meta("grind_a")
	_grind_b = chosen.get_meta("grind_b")
	_grind_top = float(chosen.get_meta("grind_top_y"))
	_grind_dir = (_grind_b - _grind_a).normalized()
	var vel := Vector3(walker.velocity.x, 0.0, walker.velocity.z)
	if vel.dot(_grind_dir) < 0.0:
		_grind_dir = -_grind_dir
	mode = Mode.GRIND
	_trick_name = ""
	var snap := _grind_a.lerp(_grind_b, chosen_t)
	walker.global_position = Vector3(snap.x, _grind_ride_y(), snap.z)
	walker.velocity = _grind_dir * maxf(vel.length(), 2.6)
	_play_oneshot(ICE_CREAK, 0.64, -7.5)
	if walker.has_method("end_trick_camera"):
		walker.call("end_trick_camera")
	return true


func _on_landed() -> void:
	var perfect := true
	if mode == Mode.TRICK:
		perfect = _trick_t >= _trick_dur * 0.68
	var impact := absf(walker.velocity.y)
	mode = Mode.GLIDE if can_skate_here else Mode.COAST_OFF
	sub_state = SubState.SKATE_GROUND
	if mode == Mode.COAST_OFF:
		_coast_left = coast_off_seconds
	_reset_board_spin()
	if walker.lolita_motion != null:
		walker.lolita_motion.trigger_skate_action("land")
	if perfect and (_trick_name != "" or impact > 1.2):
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
		_play_oneshot(SNOW_PACK, 0.82, -5.5)
		if walker.has_method("apply_land_shake"):
			walker.call("apply_land_shake")
	skate_landed.emit(perfect)
	_trick_name = ""
	if walker.has_method("end_trick_camera"):
		walker.call("end_trick_camera")


func _is_snow_surface() -> bool:
	return surface_kind == "snow"


func _effective_max_speed(sprint: bool) -> float:
	var p: Dictionary = SURFACE_PARAMS.get(surface_kind, SURFACE_PARAMS["snow"])
	return float(p["sprint" if sprint else "cruise"])


func _apply_carve_and_drive(delta: float, control: float) -> void:
	var input := _move_axis()
	var vel := Vector3(walker.velocity.x, 0.0, walker.velocity.z)
	var spd := vel.length()
	var steer := _steer_axis()
	var want_brake := (Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_CTRL)) and control > 0.5
	var want_push := (input.y < -0.15) and not want_brake
	var sprint := Input.is_key_pressed(KEY_SHIFT)

	var pivot_scale := 1.0 if (spd >= 0.25 or want_push or want_brake) else 0.35
	var turn_speed := deg_to_rad(108.0 if spd >= 1.2 else 68.0) * pivot_scale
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
		# Airborne inertia preserves momentum with gentle mid-air trim
		edging = 0.0
		lateral_slip = lerpf(lateral_slip, 0.0, 1.0 - exp(-6.0 * delta))
		if vel.length() > 0.12 and absf(steer) > 0.05:
			vel = vel.rotated(Vector3.UP, d_yaw * 0.22 * delta)
		if vel.length() > soft_cap:
			vel = vel.normalized() * soft_cap
		v_fwd = vel.dot(_heading)
		walker.velocity.x = vel.x
		walker.velocity.z = vel.z
		return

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
			proj_fwd *= exp(-float(p["fwd_drag"]) * delta)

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
	ground_normal = ground_normal.slerp(target_normal, 1.0 - exp(-12.0 * maxf(delta, 0.005))).normalized()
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
		elif mode != Mode.WALK and mode != Mode.DISMOUNTING:
			show = true
			text = "%s · %s" % [PROMPT_DISMOUNT, "雪道" if not on_ice else ("积雪" if _on_packed_snow() else "冰面")]
	if show != _prompt_visible or text != _prompt_text:
		_prompt_visible = show
		_prompt_text = text
		skate_prompt_changed.emit(_prompt_visible, _prompt_text)


func _blocked_by_other_interact() -> bool:
	var bench := get_tree().get_first_node_in_group("bench_sit")
	if bench != null and bench.has_method("is_seated") and bool(bench.call("is_seated")):
		return true
	var snowman := get_tree().get_first_node_in_group("snowman_builder")
	if snowman != null and snowman.has_method("is_near_spot") and bool(snowman.call("is_near_spot")):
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
	_mount.add_child(_spray_l)
	_mount.add_child(_spray_r)
	_mount.add_child(_burst)
	_mount.add_child(_sparks)

	_scrape_player = AudioStreamPlayer3D.new()
	_scrape_player.name = "IceScrape"
	_scrape_player.max_distance = 18.0
	_scrape_player.volume_db = -18.0
	_mount.add_child(_scrape_player)
	if ResourceLoader.exists(ICE_CREAK):
		_scrape_player.stream = load(ICE_CREAK) as AudioStream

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


func _make_sparks() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = "GrindSparks"
	p.amount = 44
	p.lifetime = 0.18
	p.emitting = false
	p.local_coords = false
	p.position = Vector3(0.0, 0.02, 0.0)
	var proc := ParticleProcessMaterial.new()
	proc.direction = Vector3(0.0, 0.55, 0.0)
	proc.spread = 42.0
	proc.initial_velocity_min = 0.72
	proc.initial_velocity_max = 1.85
	proc.gravity = Vector3(0.0, -4.4, 0.0)
	proc.scale_min = 0.010
	proc.scale_max = 0.022
	proc.color = Color(1.0, 0.90, 0.62, 0.88)
	p.process_material = proc
	var q := QuadMesh.new()
	q.size = Vector2(0.016, 0.016)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_color = Color(1.0, 0.92, 0.70, 0.86)
	p.draw_pass_1 = q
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

	var stance := 0.0 if mode == Mode.GRIND else STANCE_YAW_RAD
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
	if mode == Mode.TRICK:
		var u := clampf(_trick_t / _trick_dur, 0.0, 1.0)
		var spin := u * TAU
		match _trick_name:
			"kickflip":
				_board.rotation = Vector3(0.0, 0.0, spin)
			"shuvit":
				_board.rotation = Vector3(sin(u * PI) * 0.18, spin, 0.0)
			"grab_spin_l":
				_board.rotation = Vector3(0.18, spin * 0.22, -0.36)
			"grab_spin_r":
				_board.rotation = Vector3(0.18, -spin * 0.22, 0.36)
			_:
				_board.rotation = Vector3.ZERO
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
	var base_wake := 0.22 if (grounded and surface_kind == "snow" and spd > 1.15) else 0.0
	var surf_gain := 1.0 if surface_kind == "snow" else 0.62

	var mag_l := clampf(maxf(slip_l, brake_mag * 0.88) * surf_gain + base_wake * 0.55, 0.0, 1.0)
	var mag_r := clampf(maxf(slip_r, brake_mag * 0.88) * surf_gain + base_wake * 0.55, 0.0, 1.0)

	_apply_spray_emitter(_spray_l, grounded and spd > 0.55 and mag_l > 0.06, mag_l, -1.0)
	_apply_spray_emitter(_spray_r, grounded and spd > 0.55 and mag_r > 0.06, mag_r, 1.0)
	if _sparks != null:
		_sparks.emitting = sub_state == SubState.SKATE_GRIND and spd > 1.2
	if _scrape_player != null and _scrape_player.stream != null:
		if mode != Mode.WALK and mode != Mode.DISMOUNTING and (grounded or sub_state == SubState.SKATE_GRIND) and spd > 0.6:
			if not _scrape_player.playing:
				_scrape_player.play()
			var grind_pitch := 1.22 if sub_state == SubState.SKATE_GRIND else 1.0
			var zone_pitch := 0.85 if surface_kind == "snow" else 1.08
			_scrape_player.pitch_scale = clampf((0.76 + spd * 0.07) * grind_pitch * zone_pitch, 0.70, 1.55)
			var slip_boost := clampf(absf(lateral_slip) * 2.2, 0.0, 5.0)
			var vol_hi := (-6.0 if surface_kind == "snow" else -9.0) + slip_boost
			_scrape_player.volume_db = lerpf(-22.0, minf(vol_hi, -2.5), clampf(spd / 6.0, 0.0, 1.0))
		elif _scrape_player.playing:
			_scrape_player.stop()
	if delta < 0.0:
		pass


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


func _update_snow_tracks(delta: float) -> void:
	if mode == Mode.WALK or mode == Mode.DISMOUNTING or mode == Mode.GRIND:
		_track_accum_dist = 0.0
		return
	if walker == null or not walker.is_on_floor() or _track_decals.is_empty():
		return
	var spd := get_planar_speed()
	if spd < 0.65:
		return
	_track_accum_dist += spd * delta
	if _track_accum_dist < 0.36:
		return
	_track_accum_dist = 0.0
	spawn_track_at(walker.global_position, heading_yaw + _brake_yaw_visual * 0.6)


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
	return _grind_top - 0.048


func get_grind_ride_y() -> float:
	return _grind_ride_y()


func _play_oneshot(path: String, pitch: float, db: float) -> void:
	if _oneshot_player == null or not ResourceLoader.exists(path):
		return
	_oneshot_player.stream = load(path) as AudioStream
	_oneshot_player.pitch_scale = pitch
	_oneshot_player.volume_db = db
	_oneshot_player.play()
