class_name SkateStateModule
extends Node
## Non-invasive ice skate module for Yiheyuan Snow.
## Mounted under WalkerController; walk locomotion stays in walker_controller.gd.
## Ice carve / coyote / imperfect-land bail are ice-tuned descendants of the
## every-skater ride feel (MIT, Ryan Wright) — not a merge of that project.

signal skate_prompt_changed(visible: bool, prompt_text: String)
signal trick_started(trick_name: String)
signal skate_landed(is_perfect: bool)
signal carve_changed(lean_ratio: float)
signal skate_mounted(from_runup: bool)
signal skate_dismounted()

enum Mode { WALK, GLIDE, JUMP_1, TRICK, BAIL, COAST_OFF, GRIND }

const ICE_GROUP := "ice_surface"
const GRIND_GROUP := "ice_grind_rail"
const PROMPT_MOUNT := "[E] 踏上冰板"
const PROMPT_DISMOUNT := "[E] 收起冰板"
const PROMPT_GRIND := "[Space] 跳离石栏"
const BOARD_GLB := "res://assets/models/props/street_skateboard.glb"
const WOOD_DIFF := "res://assets/textures/pbr/wood/wood_diff.jpg"
const WOOD_NOR := "res://assets/textures/pbr/wood/wood_nor_gl.png"
const WOOD_RGH := "res://assets/textures/pbr/wood/wood_rough.png"
const SNOW_DIFF := "res://assets/textures/pbr/snow/snow_diff.jpg"
const ICE_CREAK := "res://assets/audio/ambience/ice_creak_01.wav"
const SNOW_PACK := "res://assets/audio/ui/snow_pack.wav"
const IceSurface := preload("res://scripts/world/ice_surface_query.gd")

@export var max_speed_mul: float = 2.2
@export var accel: float = 5.2
@export var ice_drag: float = 0.003
@export var snow_drag: float = 2.15
@export var carve_grip: float = 5.4
@export var ollie_speed: float = 4.55
@export var trick_lift: float = 1.85
@export var hang_gravity_scale: float = 0.46
@export var hang_seconds: float = 0.38
@export var coast_off_seconds: float = 1.0
@export var perfect_boost: float = 1.25
@export var perfect_boost_seconds: float = 1.5
@export var coyote_seconds: float = 0.14
@export var bail_recover_seconds: float = 1.35
@export var wall_bail_speed: float = 5.1

var walker: WalkerController
var mode: Mode = Mode.WALK
var on_ice: bool = false
var lean_ratio: float = 0.0
var heading_yaw: float = 0.0
var snow_mask: float = 0.0

var _ice_ray: RayCast3D
var _mount: Node3D
var _board: Node3D
var _wheels: Array[Node3D] = []
var _wheel_rest: Dictionary = {}
var _spray_l: GPUParticles3D
var _spray_r: GPUParticles3D
var _burst: GPUParticles3D
var _sparks: GPUParticles3D
var _scrape_player: AudioStreamPlayer3D
var _oneshot_player: AudioStreamPlayer3D

var _prompt_visible: bool = false
var _prompt_text: String = ""
var _heading: Vector3 = Vector3.FORWARD
var _coyote: float = 0.0
var _air_used_trick: bool = false
var _trick_name: String = ""
var _trick_t: float = 0.0
var _trick_dur: float = 0.82
var _hang_left: float = 0.0
var _coast_left: float = 0.0
var _boost_left: float = 0.0
var _bail_left: float = 0.0
var _was_on_floor: bool = true
var _jump_buffer: float = 0.0
var _mount_lock: float = 0.0
var _mesh_lean: float = 0.0
var _wheel_spin: float = 0.0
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
	_set_board_visible(false)
	if walker != null:
		heading_yaw = walker.rotation.y
		_heading = Vector3(-sin(heading_yaw), 0.0, -cos(heading_yaw))


func owns_movement() -> bool:
	return mode != Mode.WALK


func is_skating() -> bool:
	return mode != Mode.WALK


func get_planar_speed() -> float:
	if walker == null:
		return 0.0
	return Vector2(walker.velocity.x, walker.velocity.z).length()


func get_board_visual_origin() -> Vector3:
	if _mount != null:
		return _mount.global_position + Vector3(0.0, 0.092, 0.0)
	if walker != null:
		return walker.global_position + Vector3(0.0, 0.092, 0.0)
	return Vector3.ZERO


func get_board_axis() -> Vector3:
	if _mount != null:
		var axis := _mount.global_transform.basis.z
		axis.y = 0.0
		if axis.length_squared() > 0.0001:
			return axis.normalized()
	if walker != null:
		return Vector3(-sin(heading_yaw), 0.0, -cos(heading_yaw))
	return Vector3(0.0, 0.0, -1.0)


func get_pose_state() -> Dictionary:
	return {
		"skating": is_skating(),
		"mode": int(mode),
		"trick": _trick_name,
		"trick_t": _trick_t,
		"trick_dur": _trick_dur,
		"lean": lean_ratio,
		"grind": mode == Mode.GRIND,
		"air": mode == Mode.JUMP_1 or mode == Mode.TRICK,
		"bail": mode == Mode.BAIL,
		"snow": snow_mask,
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
		if key.keycode == KEY_E or key.physical_keycode == KEY_E:
			if mode == Mode.WALK and on_ice:
				try_mount()
				return true
			if mode != Mode.WALK and mode != Mode.BAIL:
				dismount(false)
				return true
		if (key.keycode == KEY_SPACE or key.physical_keycode == KEY_SPACE) and mode != Mode.WALK:
			_jump_buffer = 0.12
			return true
	return false


func apply_visual_pose(delta: float) -> void:
	_update_board_pose(delta)


func physics_tick(delta: float) -> void:
	if walker == null:
		return
	_update_ice_query()
	_update_snow_mask()
	_mount_lock = maxf(0.0, _mount_lock - delta)
	_jump_buffer = maxf(0.0, _jump_buffer - delta)
	_boost_left = maxf(0.0, _boost_left - delta)
	_hang_left = maxf(0.0, _hang_left - delta)

	var grounded := walker.is_on_floor() or _coyote > 0.0
	if walker.is_on_floor():
		_coyote = coyote_seconds
	else:
		_coyote = maxf(0.0, _coyote - delta)

	match mode:
		Mode.GLIDE:
			_tick_glide(delta, grounded)
		Mode.JUMP_1:
			_tick_air(delta, false)
		Mode.TRICK:
			_tick_air(delta, true)
		Mode.BAIL:
			_tick_bail(delta)
		Mode.COAST_OFF:
			_tick_coast_off(delta)
		Mode.GRIND:
			_tick_grind(delta)
		_:
			pass

	_update_board_pose(delta)
	_update_fx(delta)
	_was_on_floor = walker.is_on_floor()
	_refresh_prompt()


func walk_tick_query() -> void:
	_update_ice_query()
	_update_snow_mask()
	_refresh_prompt()


func try_mount() -> void:
	if walker == null or mode != Mode.WALK or not on_ice:
		return
	if _mount_lock > 0.0:
		return
	var planar := Vector3(walker.velocity.x, 0.0, walker.velocity.z)
	var runup := planar.length() > walker.stroll_speed * 0.72
	mode = Mode.GLIDE
	_air_used_trick = false
	_set_board_visible(true)
	if planar.length() > 0.15:
		_heading = planar.normalized()
	else:
		_heading = Vector3(-sin(walker.rotation.y), 0.0, -cos(walker.rotation.y))
	heading_yaw = atan2(-_heading.x, -_heading.z)
	if runup:
		walker.velocity.y = 2.35
		walker.velocity.x = planar.x * 1.06
		walker.velocity.z = planar.z * 1.06
	else:
		walker.velocity.x = _heading.x * maxf(planar.length(), 1.15)
		walker.velocity.z = _heading.z * maxf(planar.length(), 1.15)
	_play_oneshot(ICE_CREAK, 0.92, -8.0)
	skate_mounted.emit(runup)
	_snap_rider_onto_deck()
	if walker != null and walker.has_method("set_look_angles"):
		walker.call("set_look_angles", walker.rotation.y, deg_to_rad(-34.0))
	if walker != null and walker.has_method("set_skate_camera_feel"):
		walker.call("set_skate_camera_feel", get_planar_speed(), 0.0, false)
	_refresh_prompt()


func dismount(automatic: bool) -> void:
	if mode == Mode.WALK:
		return
	mode = Mode.WALK
	_coast_left = 0.0
	_bail_left = 0.0
	_set_board_visible(false)
	_reset_mesh_pose()
	if walker != null and walker.has_method("end_trick_camera"):
		walker.call("end_trick_camera")
	skate_dismounted.emit()
	if not automatic:
		_refresh_prompt()


func _tick_glide(delta: float, grounded: bool) -> void:
	if not on_ice:
		mode = Mode.COAST_OFF
		_coast_left = coast_off_seconds
		_tick_coast_off(delta)
		return

	if _jump_buffer > 0.0 and grounded:
		_do_ollie()
		return

	_apply_carve_and_drive(delta, 1.0)
	_apply_gravity(delta, 1.0)
	walker.move_and_slide()
	_check_wall_bail()

	var spd := get_planar_speed()
	var target_lean := 0.0
	if spd > 0.4:
		target_lean = clampf(_steer_axis() * clampf(spd / 4.5, 0.25, 1.0), -1.0, 1.0)
	lean_ratio = lerpf(lean_ratio, target_lean, 1.0 - exp(-8.0 * delta))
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

	_apply_carve_and_drive(delta, 0.25)
	var g_scale := hang_gravity_scale if _hang_left > 0.0 else 1.0
	_apply_gravity(delta, g_scale)
	walker.move_and_slide()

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


func _tick_bail(delta: float) -> void:
	_bail_left -= delta
	var drag := 3.4
	walker.velocity.x = lerpf(walker.velocity.x, 0.0, 1.0 - exp(-drag * delta))
	walker.velocity.z = lerpf(walker.velocity.z, 0.0, 1.0 - exp(-drag * delta))
	_apply_gravity(delta, 1.0)
	walker.move_and_slide()
	if walker.has_method("set_skate_camera_feel"):
		walker.call("set_skate_camera_feel", get_planar_speed(), 0.85, false)
	if _bail_left <= 0.0:
		if on_ice:
			mode = Mode.GLIDE
		else:
			mode = Mode.COAST_OFF
			_coast_left = coast_off_seconds
		_reset_board_spin()


func _tick_coast_off(delta: float) -> void:
	if on_ice:
		mode = Mode.GLIDE
		_tick_glide(delta, walker.is_on_floor())
		return
	_coast_left -= delta
	_apply_carve_and_drive(delta, 0.55)
	var extra := 4.6
	walker.velocity.x = lerpf(walker.velocity.x, 0.0, 1.0 - exp(-extra * delta))
	walker.velocity.z = lerpf(walker.velocity.z, 0.0, 1.0 - exp(-extra * delta))
	_apply_gravity(delta, 1.0)
	walker.move_and_slide()
	if _coast_left <= 0.0:
		dismount(true)


func _do_ollie() -> void:
	_jump_buffer = 0.0
	mode = Mode.JUMP_1
	_air_used_trick = false
	walker.velocity.y = ollie_speed
	_coyote = 0.0
	_play_oneshot(ICE_CREAK, 1.18, -6.5)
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
	var perfect := false
	if mode == Mode.TRICK:
		perfect = _trick_t >= _trick_dur * 0.72
	elif mode == Mode.JUMP_1:
		perfect = true
	var impact := absf(walker.velocity.y)
	if mode == Mode.TRICK and not perfect:
		_enter_bail("late_trick")
		skate_landed.emit(false)
		return
	if impact > 11.5:
		_enter_bail("hard_land")
		skate_landed.emit(false)
		return

	mode = Mode.GLIDE if on_ice else Mode.COAST_OFF
	if mode == Mode.COAST_OFF:
		_coast_left = coast_off_seconds
	_reset_board_spin()
	if perfect and (_trick_name != "" or impact > 1.2):
		_boost_left = perfect_boost_seconds
		var planar := Vector3(walker.velocity.x, 0.0, walker.velocity.z)
		if planar.length() > 0.2:
			planar *= perfect_boost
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


func _enter_bail(why: String) -> void:
	mode = Mode.BAIL
	_bail_left = bail_recover_seconds
	_trick_name = ""
	walker.velocity.y = minf(walker.velocity.y, 0.4)
	_play_oneshot(SNOW_PACK, 0.7, -4.0)
	if walker.has_method("end_trick_camera"):
		walker.call("end_trick_camera")
	if walker.has_method("apply_land_shake"):
		walker.call("apply_land_shake")
	print("SKATE_BAIL=", why)


func _apply_carve_and_drive(delta: float, control: float) -> void:
	var input := _move_axis()
	var cam_fwd := Vector3(-sin(walker.rotation.y), 0.0, -cos(walker.rotation.y))
	if walker.has_method("get_move_basis_yaw"):
		var yaw: float = float(walker.call("get_move_basis_yaw"))
		cam_fwd = Vector3(-sin(yaw), 0.0, -cos(yaw))
	var cam_right := Vector3(cam_fwd.z, 0.0, -cam_fwd.x)
	var wish := cam_right * input.x + cam_fwd * (-input.y)
	if wish.length_squared() > 1.0:
		wish = wish.normalized()

	var spd := get_planar_speed()
	var steer := _steer_axis()
	var turn_rate := deg_to_rad(128.0 if spd < 1.4 else 78.0)
	if spd > 0.35:
		heading_yaw += -steer * turn_rate * delta * control
	_heading = Vector3(-sin(heading_yaw), 0.0, -cos(heading_yaw))

	var vel := Vector3(walker.velocity.x, 0.0, walker.velocity.z)
	if vel.length() > 0.08:
		var vel_dir := vel.normalized()
		var grip := lerpf(carve_grip * 0.34, carve_grip * 2.15, snow_mask)
		var max_turn := (grip / maxf(spd, 0.35)) * delta * lerpf(0.55, 1.0, control)
		var ang := vel_dir.signed_angle_to(_heading, Vector3.UP)
		ang = clampf(ang, -max_turn, max_turn)
		vel = vel.rotated(Vector3.UP, ang)

	var zone_mul := lerpf(2.58, 0.28, snow_mask)
	var max_spd := walker.stroll_speed * max_speed_mul * zone_mul
	if Input.is_key_pressed(KEY_SHIFT):
		max_spd = walker.brisk_speed * max_speed_mul * zone_mul
	if _boost_left > 0.0:
		max_spd *= perfect_boost

	var drag := lerpf(ice_drag, snow_drag, snow_mask)
	var zone_accel := lerpf(accel * 2.28, accel * 0.22, snow_mask)
	if wish.length_squared() > 0.02:
		var target := wish.normalized() * max_spd
		var blend := 1.0 - exp(-zone_accel * control * delta)
		vel = vel.lerp(target, blend)
	else:
		vel *= exp(-drag * delta)

	if vel.length() > max_spd * 1.08:
		vel = vel.normalized() * (max_spd * 1.08)

	walker.velocity.x = vel.x
	walker.velocity.z = vel.z
	if vel.length() > 0.2:
		heading_yaw = lerp_angle(heading_yaw, atan2(-vel.x, -vel.z), 1.0 - exp(-3.4 * delta))


func _apply_gravity(delta: float, scale: float) -> void:
	if not walker.is_on_floor():
		walker.velocity.y -= walker.gravity * scale * delta
	elif walker.velocity.y < 0.0:
		walker.velocity.y = -0.2


func _check_wall_bail() -> void:
	if walker.get_slide_collision_count() <= 0:
		return
	var spd := get_planar_speed()
	if spd < wall_bail_speed:
		return
	for i in range(walker.get_slide_collision_count()):
		var col := walker.get_slide_collision(i)
		if col == null:
			continue
		if col.get_normal().y > 0.55:
			continue
		var collider := col.get_collider()
		if collider is Node and (collider as Node).is_in_group(GRIND_GROUP) and spd < 7.4:
			continue
		_enter_bail("wall")
		return


func _exclude_grind_rails_from_ice_ray() -> void:
	if _ice_ray == null or not is_inside_tree():
		return
	for node in get_tree().get_nodes_in_group(GRIND_GROUP):
		if node is CollisionObject3D:
			_ice_ray.add_exception(node as CollisionObject3D)


func _update_ice_query() -> void:
	on_ice = false
	if _ice_ray == null:
		return
	if _ice_ray.get_collision_mask() != 0:
		_exclude_grind_rails_from_ice_ray()
	_ice_ray.force_raycast_update()
	if not _ice_ray.is_colliding():
		return
	var col := _ice_ray.get_collider()
	on_ice = _collider_is_ice(col)


func _update_snow_mask() -> void:
	if walker == null:
		snow_mask = 0.0
		return
	snow_mask = IceSurface.snow_mask_at(walker.global_position.x, walker.global_position.z)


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


func _on_packed_snow() -> bool:
	return snow_mask >= 0.50


func _refresh_prompt() -> void:
	var show := false
	var text := ""
	if walker != null and walker.is_movement_enabled and not _blocked_by_other_interact():
		if mode == Mode.WALK and on_ice:
			show = true
			text = "%s · %s" % [PROMPT_MOUNT, "积雪" if _on_packed_snow() else "裸冰"]
		elif mode == Mode.GRIND:
			show = true
			text = PROMPT_GRIND
		elif mode != Mode.WALK and mode != Mode.BAIL:
			show = true
			text = "%s · %s" % [PROMPT_DISMOUNT, "积雪" if _on_packed_snow() else "裸冰"]
	if show != _prompt_visible or text != _prompt_text:
		_prompt_visible = show
		_prompt_text = text
		skate_prompt_changed.emit(_prompt_visible, _prompt_text)


func _blocked_by_other_interact() -> bool:
	var bench := get_tree().get_first_node_in_group("bench_sit")
	if bench != null and bench.has_method("is_near_bench") and bool(bench.call("is_near_bench")):
		return true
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

	_mount = walker.get_node_or_null("SkateboardMount") as Node3D
	if _mount == null:
		var old_root := walker.get_node_or_null("CharacterRoot") as Node3D
		if old_root != null:
			_mount = old_root.get_node_or_null("SkateboardMount") as Node3D
			if _mount != null:
				old_root.remove_child(_mount)
				walker.add_child(_mount)
	if _mount == null:
		_mount = Node3D.new()
		_mount.name = "SkateboardMount"
		walker.add_child(_mount)
	_mount.position = Vector3(0.0, 0.0, 0.0)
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
	_wheels.clear()
	_wheel_rest.clear()
	if not _try_load_board_glb():
		_build_fallback_board()

	_spray_l = _make_spray("SnowSprayLeft", Vector3(-0.12, 0.02, 0.34))
	_spray_r = _make_spray("SnowSprayRight", Vector3(0.12, 0.02, 0.34))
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


func _try_load_board_glb() -> bool:
	if not ResourceLoader.exists(BOARD_GLB):
		return false
	var packed := load(BOARD_GLB) as PackedScene
	if packed == null:
		return false
	var inst := packed.instantiate() as Node3D
	if inst == null:
		return false
	inst.name = "StreetSkateboard"
	inst.position = Vector3(0.0, -0.004, 0.0)
	inst.scale = Vector3.ONE * 1.08
	_board.add_child(inst)
	_collect_wheels(inst)
	_tune_board_materials(inst)
	return true


func _collect_wheels(node: Node) -> void:
	if node is Node3D:
		var n := String(node.name)
		if n.begins_with("skateboard_wheel_") and not n.ends_with("_mesh") and not n.ends_with("_fittings"):
			_wheels.append(node as Node3D)
			_wheel_rest[node] = (node as Node3D).transform
	for child in node.get_children():
		_collect_wheels(child)


func _tune_board_materials(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		mi.layers = 1
		if mi.mesh != null:
			for s in mi.mesh.get_surface_count():
				var mat := mi.get_active_material(s)
				var mesh_name_early := String(mi.name).to_lower()
				if mesh_name_early.contains("skateboard_mesh"):
					mi.set_surface_override_material(s, _make_deck_material(mat))
					continue
				if mat is BaseMaterial3D:
					var bm := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
					bm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
					var mesh_name := String(mi.name).to_lower()
					if mesh_name.contains("wheel") and mesh_name.contains("fittings"):
						bm.metallic = 0.88
						bm.roughness = minf(bm.roughness, 0.22)
					elif mesh_name.contains("wheel"):
						bm.metallic = 0.04
						bm.roughness = clampf(bm.roughness, 0.38, 0.54)
						bm.albedo_color = bm.albedo_color.lerp(Color(0.78, 0.70, 0.52), 0.28)
						bm.clearcoat_enabled = true
						bm.clearcoat = 0.18
						bm.clearcoat_roughness = 0.42
					elif mesh_name.contains("fittings") or (mesh_name.contains("truck") and not mesh_name.contains("mesh")):
						bm.metallic = 0.86
						bm.roughness = minf(bm.roughness, 0.24)
					elif mesh_name.contains("truck"):
						bm.metallic = 0.68
						bm.roughness = clampf(bm.roughness, 0.22, 0.38)
					mi.set_surface_override_material(s, bm)
	for child in node.get_children():
		_tune_board_materials(child)


func _build_fallback_board() -> void:
	var deck := MeshInstance3D.new()
	deck.name = "FallbackDeck"
	deck.mesh = _make_board_mesh()
	deck.material_override = _make_board_material()
	_board.add_child(deck)
	for spec in [[-0.07, 0.24], [0.07, 0.24], [-0.07, -0.24], [0.07, -0.24]]:
		var wheel := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.028
		cyl.bottom_radius = 0.028
		cyl.height = 0.022
		cyl.radial_segments = 12
		wheel.mesh = cyl
		wheel.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		wheel.position = Vector3(spec[0], 0.028, spec[1])
		var wmat := StandardMaterial3D.new()
		wmat.albedo_color = Color(0.86, 0.86, 0.84)
		wmat.roughness = 0.38
		wmat.metallic = 0.08
		wheel.material_override = wmat
		_board.add_child(wheel)


func _make_board_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hx := 0.105
	var hz := 0.42
	var hy := 0.018
	var nose := 0.08
	var pts := [
		Vector3(-hx, hy, -hz + nose), Vector3(hx, hy, -hz + nose),
		Vector3(hx, hy, hz - nose), Vector3(-hx, hy, hz - nose),
	]
	_quad(st, pts[0], pts[1], pts[2], pts[3])
	_quad(st, Vector3(-hx, -hy, -hz + nose), Vector3(-hx, -hy, hz - nose), Vector3(hx, -hy, hz - nose), Vector3(hx, -hy, -hz + nose))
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


func _make_deck_material(src: Material = null) -> Material:
	var shader := load("res://assets/shaders/skate_deck.gdshader") as Shader
	if shader == null:
		return _make_board_material()
	var sm := ShaderMaterial.new()
	sm.shader = shader
	var atlas: Texture2D = null
	var atlas_n: Texture2D = null
	var atlas_r: Texture2D = null
	if src is BaseMaterial3D:
		var bm := src as BaseMaterial3D
		atlas = bm.albedo_texture
		atlas_n = bm.normal_texture
		atlas_r = bm.roughness_texture
	if atlas == null and ResourceLoader.exists("res://assets/models/props/street_skateboard_body_color.png"):
		atlas = load("res://assets/models/props/street_skateboard_body_color.png") as Texture2D
	if atlas_n == null and ResourceLoader.exists("res://assets/models/props/street_skateboard_body_normal.png"):
		atlas_n = load("res://assets/models/props/street_skateboard_body_normal.png") as Texture2D
	if atlas_r == null and ResourceLoader.exists("res://assets/models/props/street_skateboard_rough0.png"):
		atlas_r = load("res://assets/models/props/street_skateboard_rough0.png") as Texture2D
	if atlas != null:
		sm.set_shader_parameter("deck_albedo", atlas)
	if atlas_n != null:
		sm.set_shader_parameter("deck_normal", atlas_n)
	if atlas_r != null:
		sm.set_shader_parameter("deck_rough", atlas_r)
	if ResourceLoader.exists(WOOD_DIFF):
		sm.set_shader_parameter("wood_albedo", load(WOOD_DIFF))
	if ResourceLoader.exists(WOOD_NOR):
		sm.set_shader_parameter("wood_normal", load(WOOD_NOR))
	if ResourceLoader.exists(WOOD_RGH):
		sm.set_shader_parameter("wood_rough", load(WOOD_RGH))
	return sm


func _make_board_material() -> Material:
	var mat := StandardMaterial3D.new()
	mat.roughness = 0.48
	mat.metallic = 0.04
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if ResourceLoader.exists(WOOD_DIFF):
		mat.albedo_texture = load(WOOD_DIFF) as Texture2D
		if ResourceLoader.exists(WOOD_NOR):
			mat.normal_enabled = true
			mat.normal_texture = load(WOOD_NOR) as Texture2D
		if ResourceLoader.exists(WOOD_RGH):
			mat.roughness_texture = load(WOOD_RGH) as Texture2D
	else:
		mat.albedo_color = Color(0.28, 0.18, 0.12)
	return mat


func _make_spray(node_name: String, pos: Vector3) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = node_name
	p.amount = 28
	p.lifetime = 0.55
	p.emitting = false
	p.local_coords = false
	p.position = pos
	var proc := ParticleProcessMaterial.new()
	proc.direction = Vector3(0.0, 0.35, 1.0)
	proc.spread = 22.0
	proc.initial_velocity_min = 0.6
	proc.initial_velocity_max = 1.8
	proc.gravity = Vector3(0.0, -1.4, 0.0)
	proc.scale_min = 0.08
	proc.scale_max = 0.18
	proc.color = Color(0.92, 0.95, 1.0, 0.55)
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
	proc.scale_min = 0.10
	proc.scale_max = 0.22
	proc.color = Color(0.94, 0.96, 1.0, 0.7)
	p.process_material = proc
	p.draw_pass_1 = _particle_quad()
	return p


func _make_sparks() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = "GrindSparks"
	p.amount = 52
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
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mat.albedo_color = Color(1.0, 0.92, 0.70, 0.86)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.86, 0.48)
	mat.emission_energy_multiplier = 2.15
	var spark := GradientTexture2D.new()
	spark.fill = GradientTexture2D.FILL_RADIAL
	spark.fill_from = Vector2(0.5, 0.5)
	spark.fill_to = Vector2(1.0, 0.5)
	spark.gradient = Gradient.new()
	spark.gradient.colors = PackedColorArray([Color(1.0, 0.94, 0.78, 0.92), Color(1.0, 0.82, 0.48, 0.0)])
	mat.albedo_texture = spark
	q.material = mat
	p.draw_pass_1 = q
	return p


func _particle_quad() -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(0.16, 0.16)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.vertex_color_use_as_albedo = true
	if ResourceLoader.exists(SNOW_DIFF):
		mat.albedo_texture = load(SNOW_DIFF) as Texture2D
	mat.albedo_color = Color(0.93, 0.96, 1.0, 0.72)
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


func _update_board_pose(delta: float) -> void:
	if walker == null:
		return
	var root := walker.get_node_or_null("CharacterRoot") as Node3D
	if root == null:
		return
	if mode == Mode.WALK:
		_mesh_lean = lerpf(_mesh_lean, 0.0, 1.0 - exp(-10.0 * delta))
		root.rotation.z = lerpf(root.rotation.z, 0.0, 1.0 - exp(-10.0 * delta))
		root.rotation.x = lerpf(root.rotation.x, 0.0, 1.0 - exp(-10.0 * delta))
		root.position.y = lerpf(root.position.y, 0.0, 1.0 - exp(-10.0 * delta))
		root.position.z = lerpf(root.position.z, 0.0, 1.0 - exp(-10.0 * delta))
		root.scale = root.scale.lerp(Vector3.ONE, 1.0 - exp(-10.0 * delta))
		return

	# Glide keeps a sideways stance. 50-50 grind turns the deck parallel to the
	# rail so both hangers sit in the worn 汉白玉 grooves and the wheels hang clear.
	var stance := 0.0 if mode == Mode.GRIND else deg_to_rad(78.0)
	# Street deck top is ~16 cm above the rider origin. Raise the performer
	# so planted soles sit on the grip tape instead of sinking through it.
	# Rest soles sit at CharacterRoot y=0. Street deck grip is ~16 cm up, so the
	# rider stands on the board instead of hovering or sinking through it.
	var deck_y := 0.156
	root.rotation.y = stance
	_mesh_lean = lerpf(_mesh_lean, lean_ratio * deg_to_rad(8.0), 1.0 - exp(-9.0 * delta))
	root.rotation.z = lerpf(root.rotation.z, 0.0, 1.0 - exp(-12.0 * delta))
	root.rotation.x = lerpf(root.rotation.x, 0.0, 1.0 - exp(-10.0 * delta))
	root.position.y = lerpf(root.position.y, deck_y, 1.0 - exp(-12.0 * delta))
	root.position.z = lerpf(root.position.z, 0.00, 1.0 - exp(-10.0 * delta))
	root.scale = root.scale.lerp(Vector3.ONE, 1.0 - exp(-10.0 * delta))
	if _mount != null:
		_mount.rotation.y = heading_yaw - walker.rotation.y + stance
		_mount.rotation.z = 0.0 if mode == Mode.GRIND else lean_ratio * 0.16
		_mount.position = Vector3.ZERO if mode == Mode.GRIND else Vector3(0.08, 0.0, -0.04)

	_wheel_spin += get_planar_speed() * delta * 9.5
	for wheel in _wheels:
		if wheel != null and is_instance_valid(wheel) and _wheel_rest.has(wheel):
			var rest: Transform3D = _wheel_rest[wheel]
			wheel.transform = rest * Transform3D(Basis(Vector3.RIGHT, _wheel_spin), Vector3.ZERO)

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
	elif mode == Mode.BAIL:
		_board.rotation.y += delta * 7.5
		_board.position = Vector3(0.35, 0.02, 0.55)
	elif mode == Mode.GRIND:
		_board.rotation = _board.rotation.lerp(Vector3.ZERO, 1.0 - exp(-10.0 * delta))
		_board.position = _board.position.lerp(Vector3.ZERO, 1.0 - exp(-12.0 * delta))
	else:
		_board.rotation = _board.rotation.lerp(Vector3(0.0, 0.0, lean_ratio * 0.18), 1.0 - exp(-10.0 * delta))
		_board.position = _board.position.lerp(Vector3.ZERO, 1.0 - exp(-12.0 * delta))


func _reset_mesh_pose() -> void:
	if walker == null:
		return
	var root := walker.get_node_or_null("CharacterRoot") as Node3D
	if root == null:
		return
	root.rotation.x = 0.0
	root.rotation.z = 0.0
	root.position.y = 0.0
	root.position.z = 0.0
	root.rotation.y = 0.0
	root.scale = Vector3.ONE
	if _mount != null:
		_mount.rotation = Vector3.ZERO
		_mount.position = Vector3.ZERO
	_reset_board_spin()


func _snap_rider_onto_deck() -> void:
	if walker == null:
		return
	var root := walker.get_node_or_null("CharacterRoot") as Node3D
	if root == null:
		return
	root.position.y = 0.156
	root.rotation.y = 0.0 if mode == Mode.GRIND else deg_to_rad(78.0)
	if _mount != null:
		var stance := 0.0 if mode == Mode.GRIND else deg_to_rad(78.0)
		_mount.rotation.y = heading_yaw - walker.rotation.y + stance
		_mount.position = Vector3.ZERO if mode == Mode.GRIND else Vector3(0.08, 0.0, -0.04)


func _reset_board_spin() -> void:
	if _board != null:
		_board.rotation = Vector3.ZERO
		_board.position = Vector3.ZERO


func _update_fx(delta: float) -> void:
	var spd := get_planar_speed()
	var carving := mode == Mode.GLIDE and absf(lean_ratio) > 0.32 and spd > 1.6
	var snow_ride := mode == Mode.GLIDE and _on_packed_snow() and spd > 0.85
	var spray_n := 128 if _on_packed_snow() else 6
	if _spray_l != null:
		_spray_l.emitting = (carving and lean_ratio < 0.0) or snow_ride
		_spray_l.amount = spray_n
	if _spray_r != null:
		_spray_r.emitting = (carving and lean_ratio > 0.0) or snow_ride
		_spray_r.amount = spray_n
	if _sparks != null:
		_sparks.emitting = mode == Mode.GRIND and get_planar_speed() > 1.2
	if _scrape_player != null and _scrape_player.stream != null:
		if mode != Mode.WALK and spd > 0.6:
			if not _scrape_player.playing:
				_scrape_player.play()
			var grind_pitch := 1.22 if mode == Mode.GRIND else 1.0
			var zone_pitch := lerpf(1.08, 0.86, snow_mask)
			_scrape_player.pitch_scale = clampf((0.78 + spd * 0.07) * grind_pitch * zone_pitch, 0.72, 1.55)
			var vol_hi := lerpf(-9.0, -5.5, snow_mask)
			_scrape_player.volume_db = lerpf(-22.0, vol_hi, clampf(spd / 7.0, 0.0, 1.0))
		elif _scrape_player.playing:
			_scrape_player.stop()
	if delta < 0.0:
		pass


func _grind_ride_y() -> float:
	# 50-50: truck hangers rest in the worn 汉白玉 grooves. Crest meta is 0.584
	# above the ice; groove floors sit ~4.4 cm lower, so the ride height drops
	# the hangers into those tracks while the outer wheels hang clear.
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
