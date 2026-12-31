class_name WalkerController
extends CharacterBody3D
## First-person winter walker controller for Yiheyuan Snow (V1).
## Calm stroll (2.2 m/s) / brisk walk (Shift 3.6 m/s), smooth damped mouse look,
## stride-synced head-bob, surface detection ("stone" vs "snow"), sheltered acoustic
## state tracking, and a 100-node recycled Decal footprint pool on snow.

signal step_taken(surface_type: String, foot_pos: Vector3, yaw: float, is_left: bool)
signal shelter_state_changed(is_sheltered: bool, surface_type: String)
signal walk_time_changed(total_walk_time: float)
signal view_mode_changed(is_third_person: bool)
signal player_state_changed(new_state: int)

enum PlayerState { WALK, SKATE, SIT }

const FOOTPRINT_ALBEDO_PATH := "res://assets/textures/environment/footprint_boot_albedo.png"
const FOOTPRINT_NORMAL_PATH := "res://assets/textures/environment/footprint_boot_normal.png"
const ORIGINAL_GLB := "res://assets/models/characters/winter_walker.glb"
const LEGACY_PERFORMER_GLB := "res://assets/models/characters/winter_performer.glb"
const TRIPO_BRIDGE_LOLITA_GLB := "res://TripoModels/LolitaPlayer/LolitaPlayer.glb"
const LOLITA_CHARACTER_GLB := "res://assets/models/characters/LolitaPlayer.glb"
const DEFAULT_CHARACTER_GLB := LOLITA_CHARACTER_GLB
const LOLITA_CHARACTER_SHADER_PATH := "res://assets/shaders/lolita_character.gdshader"
const WinterMotion = preload("res://scripts/player/winter_motion.gd")
const LolitaMotionScript = preload("res://scripts/player/lolita_motion.gd")
const SkateClothScript = preload("res://scripts/player/skate_cloth.gd")
var motion: WinterMotion
var lolita_motion: LolitaMotion
var seat_weight := 0.0
var seat_orbit := 0.0
var seat_pitch := 0.0
var player_state: PlayerState = PlayerState.WALK
var _seat_anchor := Vector3.ZERO
var _seat_facing_yaw: float = 0.34
var _seat_height: float = 0.6575
var _seat_cam_orbit: Vector3 = Vector3(-1.82, 0.34, 1.32)
var _seat_tween: Tween

@export var eye_height: float = 1.44
@export var stroll_speed: float = 1.25
@export var slow_walk_speed: float = 0.85
@export var brisk_speed: float = 3.5
@export var move_accel: float = 7.5
@export var move_decel: float = 9.0
@export var gravity: float = 18.0
@export var mouse_sensitivity: float = 0.0022
@export var look_damping: float = 13.5
@export var min_pitch_deg: float = -76.0
@export var max_pitch_deg: float = 78.0
@export var bob_amplitude_y: float = 0.026
@export var bob_amplitude_x: float = 0.012
@export var stride_distance: float = 0.60
@export var max_footprints: int = 100
@export var footprint_size: Vector3 = Vector3(0.17, 0.36, 0.26)
@export var footprint_lateral_offset: float = 0.095
@export var third_person_pivot_height: float = 1.40
@export var third_person_shoulder_offset: float = 0.24
@export var third_person_arm_length: float = 2.65
@export var character_glb_path: String = DEFAULT_CHARACTER_GLB
@export var character_target_height: float = 1.58

var current_surface_type: String = "stone"
var is_sheltered: bool = true
var is_movement_enabled: bool = true
var is_third_person: bool = false
var total_walk_time: float = 0.0

@onready var _head_pivot: Node3D = $HeadPivot
@onready var _camera: Camera3D = $HeadPivot/Camera3D
@onready var _tp_rig: Node3D = get_node_or_null("ThirdPersonRig") as Node3D
@onready var _tp_spring_arm: SpringArm3D = get_node_or_null("ThirdPersonRig/SpringArm3D") as SpringArm3D
@onready var _tp_camera: Camera3D = get_node_or_null("ThirdPersonRig/SpringArm3D/ThirdPersonCamera") as Camera3D
@onready var _visual_decouple_root: Node3D = get_node_or_null("VisualDecoupleRoot") as Node3D
@onready var _character_root: Node3D = find_child("CharacterRoot", true, false) as Node3D
@onready var _ground_ray: RayCast3D = $GroundRay

var _skate: SkateStateModule
var _spring_arm: SpringArm3D
var _view_tween: Tween
var _spring_target: float = 0.0
var _free_look: bool = false
var _body_yaw: float = 0.0
var _look_yaw_offset: float = 0.0
var _grind_cam_yaw_off: float = 0.0
var _camera_roll: float = 0.0
var _fov_target: float = 60.0
var _trick_camera: bool = false
var _trick_restore_first_person: bool = false
var _trick_restore_timer: SceneTreeTimer
var _land_shake: float = 0.0
var _land_fov_kick: float = 0.0
var _saved_photo_velocity: Vector3 = Vector3.ZERO
var _visual_world_y: float = 0.0
var _visual_world_y_init: bool = false
var _visual_roll: float = 0.0
var _visual_slope_lift: float = 0.0
var _visual_slope_pitch: float = 0.0
var _smooth_cam_y: float = 0.0
var _smooth_cam_y_init: bool = false
var _char_fill_light: DirectionalLight3D
var _scene_local_lamps: Array[OmniLight3D] = []
var _lamps_collected: bool = false
var _last_dom_light_dir: Vector3 = Vector3(-0.66, 0.34, 0.67)
var _last_active_shadow_lamps: Array[Dictionary] = []
var _shadow_lamp_refs: Array[OmniLight3D] = []
var _lamp_scan_accum: float = 99.0
var _last_lamp_night_f: float = -1.0
var _cached_lamp_info: Dictionary = {
	"has_lamp": false,
	"lamp_pos": Vector3(0.0, -100.0, 0.0),
	"lamp_dist": 999.0,
	"lamp_color": Color(1.0, 0.78, 0.42),
	"lamp_energy": 0.0,
}
var _lolita_shader_mats: Array[ShaderMaterial] = []
var _atmosphere_ctrl: AtmosphereController
var _head_meshes: Array[MeshInstance3D] = []
var _fp_fov: float = 60.0
var _tp_fov: float = 56.0

var _target_yaw: float = 0.0
var _current_yaw: float = 0.0
var _target_pitch: float = 0.0
var _current_pitch: float = 0.0
var _tp_target_arm_len: float = 3.1
var _photo_mode_override: bool = false
var _character_model: Node3D
var _skate_cloth
var _is_legacy_performer: bool = false
var _character_is_placeholder: bool = false
var _anim_player: AnimationPlayer
var _idle_anim_name: String = ""
var _walk_anim_name: String = ""
var _current_anim: String = ""
var _character_local_yaw: float = 0.0
var _last_move_dir: Vector3 = Vector3.ZERO
var _fallback_anim_time: float = 0.0

var _gait_phase: float = 0.0
var _last_step_index: int = 0
var _next_foot_left: bool = true
var _bob_offset: Vector3 = Vector3.ZERO

var _footprint_pool_root: Node3D
var _footprint_decals: Array[Decal] = []
var _footprint_cursor: int = 0
var _footprint_spawn_total: int = 0
var _footprint_albedo: Texture2D
var _footprint_normal: Texture2D
var _rmb_dragging: bool = false


func _ready() -> void:
	add_to_group("player_walker")
	add_to_group("player")

	_target_yaw = rotation.y
	_current_yaw = rotation.y
	if _head_pivot != null:
		_head_pivot.position = Vector3(0.0, eye_height, 0.0)
		_target_pitch = _head_pivot.rotation.x
		_current_pitch = _head_pivot.rotation.x

	floor_max_angle = deg_to_rad(52.0)
	floor_snap_length = 0.35

	if _ground_ray != null:
		_ground_ray.exclude_parent = true
		_ground_ray.add_exception(self)
		_ground_ray.enabled = true

	_ensure_input_map()
	_ensure_visual_decouple_root()
	_ensure_character_front_light()
	_setup_unified_camera()
	_setup_third_person_rig()
	_load_character_visual()
	_ensure_skate_module()
	_update_character_visibility()
	_init_footprint_pool()
	force_refresh_surface(true)
	_body_yaw = rotation.y
	_visual_world_y = global_position.y
	_visual_world_y_init = true
	_smooth_cam_y = global_position.y
	_smooth_cam_y_init = true


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var kc := (event as InputEventKey).keycode
		if kc == KEY_V:
			if not _photo_mode_override and not _is_bench_seated() and not _is_journal_open():
				toggle_third_person()
				get_viewport().set_input_as_handled()
				return

	if _skate != null and _skate.handle_unhandled_input(event):
		get_viewport().set_input_as_handled()
		return

	if not is_movement_enabled:
		return

	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_L and lolita_motion != null:
			lolita_motion.trigger_look_around()
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_ESCAPE:
			if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
				get_viewport().set_input_as_handled()

	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
				get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed and _skate != null and _skate.is_airborne():
				_rmb_dragging = false
			else:
				_rmb_dragging = mb.pressed

	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or _rmb_dragging:
			_target_yaw -= mm.relative.x * mouse_sensitivity
			_target_pitch = clampf(
				_target_pitch - mm.relative.y * mouse_sensitivity,
				deg_to_rad(min_pitch_deg),
				deg_to_rad(max_pitch_deg)
			)


func _physics_process(delta: float) -> void:
	if _photo_mode_override:
		_update_character_lighting(delta)
		return
	if not is_movement_enabled:
		velocity.x = lerpf(velocity.x, 0.0, minf(1.0, move_decel * delta))
		velocity.z = lerpf(velocity.z, 0.0, minf(1.0, move_decel * delta))
		_update_look_damping(delta)
		_update_character_animation(0.0, delta)
		if _skate != null and _skate.is_skating():
			_skate.apply_visual_pose(delta)
		_update_visual_decouple(delta)
		_update_character_lighting(delta)
		_sync_performer_skate_clear(delta)
		_update_camera_feel(delta)
		return

	_free_look = is_third_person and Input.is_key_pressed(KEY_ALT) and not _photo_mode_override
	_update_look_damping(delta)
	if _skate != null and _skate.owns_movement():
		_skate.physics_tick(delta)
	else:
		_update_movement(delta)
		if _skate != null:
			_skate.walk_tick_query()
			_skate.physics_tick(delta)
	_update_surface_detection(false)
	if _skate == null or not _skate.is_skating():
		_update_head_bob_and_steps(delta)
	_update_character_animation(Vector2(velocity.x, velocity.z).length(), delta)
	if _skate != null and _skate.is_skating():
		_skate.apply_visual_pose(delta)
	_update_visual_decouple(delta)
	_update_character_lighting(delta)
	_sync_performer_skate_clear(delta)
	_update_camera_feel(delta)


func set_movement_enabled(enabled: bool) -> void:
	is_movement_enabled = enabled
	if not enabled:
		_rmb_dragging = false
		velocity = Vector3.ZERO


func toggle_third_person() -> void:
	set_third_person(not is_third_person)


func set_third_person(enabled: bool) -> void:
	if is_third_person == enabled:
		return
	is_third_person = enabled
	if is_third_person and _character_is_placeholder and _character_glb_exists():
		_load_character_visual()
	if not _photo_mode_override:
		activate_walker_camera()
	_spring_target = _skate_arm_length() if is_third_person else 0.0
	_tween_spring_length(_spring_target, 0.25)
	if _spring_arm != null:
		_spring_arm.position.x = _skate_shoulder_offset() if is_third_person else 0.0
	_fov_target = _tp_fov if is_third_person else _fp_fov
	if not is_third_person:
		_free_look = false
		_look_yaw_offset = 0.0
	_apply_view_camera_offset()
	_update_character_visibility()
	view_mode_changed.emit(is_third_person)


func set_photo_mode_active(active: bool) -> void:
	if _photo_mode_override == active:
		return
	_photo_mode_override = active
	if active:
		_saved_photo_velocity = velocity
		if _skate != null:
			_skate.set_particles_frozen(true)
		if lolita_motion != null:
			lolita_motion.set_particles_frozen(true)
	else:
		if _skate != null:
			if _skate.is_skating():
				velocity = _saved_photo_velocity
			_skate.set_particles_frozen(false)
		if lolita_motion != null:
			lolita_motion.set_particles_frozen(false)
	if active and _character_is_placeholder and _character_glb_exists():
		_load_character_visual()
	_update_character_visibility()


func is_character_mesh_visible() -> bool:
	return _character_root != null and _character_root.visible


func has_loaded_character_glb() -> bool:
	return _character_model != null and not _character_is_placeholder


func reload_character_model() -> void:
	_load_character_visual()
	_update_character_visibility()


func get_camera() -> Camera3D:
	return _camera


func activate_walker_camera() -> void:
	if _camera != null:
		_camera.current = true
	if _tp_camera != null:
		_tp_camera.current = false


func get_move_basis_yaw() -> float:
	if _free_look:
		return _body_yaw
	return _current_yaw


func set_skate_camera_feel(speed: float, lean: float, doing_trick: bool) -> void:
	var cruise := clampf(speed / maxf(0.4, stroll_speed * 2.2), 0.0, 1.0)
	if is_third_person:
		_fov_target = lerpf(50.0, 54.0, cruise)
		if doing_trick:
			_fov_target = 52.0
	else:
		_fov_target = lerpf(68.0, 76.0, cruise)
		if doing_trick:
			_fov_target = 78.0
	if not is_third_person and not _trick_camera:
		_camera_roll = deg_to_rad(lerpf(3.0, 5.0, absf(lean))) * -signf(lean) if absf(lean) > 0.04 else 0.0
	else:
		_camera_roll = deg_to_rad(2.2) * -lean
	if is_third_person and not _photo_mode_override:
		_spring_target = _skate_arm_length() + (0.18 if doing_trick else 0.0)
		_tp_target_arm_len = _spring_target


func is_photo_mode_active() -> bool:
	return _photo_mode_override


func is_skating_air() -> bool:
	return _skate != null and _skate.is_airborne()


func begin_trick_camera() -> void:
	_trick_camera = true
	if _trick_restore_timer != null and _trick_restore_timer.timeout.is_connected(_restore_first_person_after_trick):
		_trick_restore_timer.timeout.disconnect(_restore_first_person_after_trick)
	_trick_restore_timer = null
	_fov_target = 52.0 if is_third_person else 78.0
	if not is_third_person:
		_trick_restore_first_person = true
		_tween_spring_length(3.2, 0.15)
		_spring_target = 3.2
		if _character_root != null:
			_character_root.visible = true
		_apply_head_shadow_mode(false)
	else:
		_trick_restore_first_person = false


func end_trick_camera() -> void:
	_trick_camera = false
	if _trick_restore_first_person:
		_trick_restore_first_person = false
		if _trick_restore_timer != null and _trick_restore_timer.timeout.is_connected(_restore_first_person_after_trick):
			_trick_restore_timer.timeout.disconnect(_restore_first_person_after_trick)
		_trick_restore_timer = get_tree().create_timer(0.42)
		_trick_restore_timer.timeout.connect(_restore_first_person_after_trick, CONNECT_ONE_SHOT)


func apply_land_shake() -> void:
	_land_shake = 0.16


func trigger_landing_fov_kick(deg: float = 4.5) -> void:
	_land_fov_kick = maxf(_land_fov_kick, deg)


func _restore_first_person_after_trick() -> void:
	_trick_restore_timer = null
	if _trick_camera or is_third_person or _photo_mode_override:
		return
	if _skate != null and (_skate.is_airborne() or _skate.is_grinding()):
		return
	_tween_spring_length(0.0, 0.22)
	_spring_target = 0.0
	_apply_head_shadow_mode(true)


func set_look_angles(yaw_rad: float, pitch_rad: float) -> void:
	_target_yaw = yaw_rad
	_current_yaw = yaw_rad
	_body_yaw = yaw_rad
	_target_pitch = clampf(pitch_rad, deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
	_current_pitch = _target_pitch
	rotation.y = _current_yaw
	if _head_pivot != null:
		_head_pivot.rotation.x = _current_pitch
	if _tp_rig != null:
		var min_set_pitch := deg_to_rad(-42.0)
		if _skate != null and _skate.is_skating():
			min_set_pitch = deg_to_rad(-62.0)
		_tp_rig.rotation.x = clampf(_current_pitch, min_set_pitch, deg_to_rad(45.0))


func get_surface_type() -> String:
	return current_surface_type


func get_footprint_count() -> int:
	return _footprint_spawn_total


func get_active_footprint_decals() -> int:
	var count := 0
	for d in _footprint_decals:
		if d.visible:
			count += 1
	return count


func force_refresh_surface(emit_always: bool = false) -> String:
	if _ground_ray != null:
		_ground_ray.force_raycast_update()
	_update_surface_detection(emit_always)
	return current_surface_type


func trigger_step_at_current_position() -> void:
	force_refresh_surface(false)
	_emit_footstep()


func spawn_footprint(foot_pos: Vector3, yaw: float, is_left: bool, surface_normal: Vector3 = Vector3.UP) -> Decal:
	if _footprint_decals.is_empty():
		return null

	var decal := _footprint_decals[_footprint_cursor]
	_footprint_cursor = (_footprint_cursor + 1) % _footprint_decals.size()
	_footprint_spawn_total += 1

	var up := surface_normal.normalized() if surface_normal.length_squared() > 0.001 else Vector3.UP
	# Slight natural outward boot splay (±5 deg)
	var splay := deg_to_rad(-5.0 if is_left else 5.0)
	var forward_flat := Vector3(-sin(yaw + splay), 0.0, -cos(yaw + splay))
	var right := forward_flat.cross(up)
	if right.length_squared() < 0.0001:
		right = Vector3.RIGHT
	right = right.normalized()
	var aligned_forward := up.cross(right).normalized()

	# Decal local -Z aligns with forward_flat (toe direction), +Y aligns with surface normal
	var decal_basis := Basis(right, up, -aligned_forward)
	decal.global_transform = Transform3D(decal_basis, foot_pos + up * 0.02)
	decal.size = footprint_size
	decal.modulate = Color(1.0, 1.0, 1.0, 0.88)
	decal.visible = true
	return decal


func _update_look_damping(delta: float) -> void:
	var weight := 1.0 - exp(-look_damping * delta)
	_current_yaw = lerp_angle(_current_yaw, _target_yaw, weight)
	_current_pitch = lerpf(_current_pitch, _target_pitch, weight)
	if _free_look:
		_look_yaw_offset = wrapf(_current_yaw - _body_yaw, -PI, PI)
		rotation.y = _body_yaw
		if _head_pivot != null:
			_head_pivot.rotation.y = _look_yaw_offset
	else:
		if is_third_person and _skate != null and _skate.is_skating():
			_body_yaw = lerp_angle(_body_yaw, _skate.heading_yaw, 1.0 - exp(-6.5 * delta))
			rotation.y = _body_yaw
			var target_grind_yaw := 0.0
			if _skate.is_grinding():
				var open_w := _skate.get_grind_open_side()
				var side_sign := -1.0
				if open_w.length_squared() > 0.01:
					var rider_right := Basis(Vector3.UP, _skate.heading_yaw).x
					var dot_r := open_w.dot(rider_right)
					if absf(dot_r) > 0.05:
						side_sign = 1.0 if dot_r > 0.0 else -1.0
				target_grind_yaw = side_sign * deg_to_rad(16.0)
			_grind_cam_yaw_off = lerpf(_grind_cam_yaw_off, target_grind_yaw, 1.0 - exp(-7.5 * delta))
			_look_yaw_offset = wrapf(_current_yaw - _body_yaw, -PI, PI)
			if _head_pivot != null:
				_head_pivot.rotation.y = _look_yaw_offset + _grind_cam_yaw_off
		else:
			_grind_cam_yaw_off = lerpf(_grind_cam_yaw_off, 0.0, 1.0 - exp(-9.0 * delta))
			_body_yaw = _current_yaw
			_look_yaw_offset = 0.0
			rotation.y = _current_yaw
			if _head_pivot != null:
				_head_pivot.rotation.y = 0.0
	if _head_pivot != null:
		var view_pitch := _current_pitch
		if is_third_person and _skate != null and _skate.is_skating():
			view_pitch = clampf(_current_pitch, deg_to_rad(-62.0), deg_to_rad(16.0))
		_head_pivot.rotation.x = view_pitch
		_head_pivot.rotation.z = lerpf(_head_pivot.rotation.z, _camera_roll, 1.0 - exp(-10.0 * delta))
	if _tp_rig != null:
		var min_tp_pitch := deg_to_rad(-42.0)
		if _skate != null and _skate.is_skating():
			min_tp_pitch = deg_to_rad(-62.0)
		var clamped_tp_pitch := clampf(_current_pitch, min_tp_pitch, deg_to_rad(45.0))
		_tp_rig.rotation.x = clamped_tp_pitch
	if _spring_arm != null and (_view_tween == null or not _view_tween.is_valid()):
		_spring_arm.spring_length = lerpf(_spring_arm.spring_length, _spring_target, 1.0 - exp(-10.0 * delta))
	if _tp_spring_arm != null:
		_tp_spring_arm.spring_length = lerpf(_tp_spring_arm.spring_length, _tp_target_arm_len, 1.0 - exp(-8.0 * delta))


func _update_movement(delta: float) -> void:
	var input_vec := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		input_vec.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		input_vec.y += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		input_vec.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		input_vec.x += 1.0

	if input_vec.length_squared() > 1.0:
		input_vec = input_vec.normalized()

	var is_brisk := Input.is_key_pressed(KEY_SHIFT)
	var target_speed := brisk_speed if is_brisk else stroll_speed
	if (Input.is_key_pressed(KEY_CTRL) or (Input.is_key_pressed(KEY_ALT) and not is_third_person)) and not is_brisk:
		target_speed = slow_walk_speed
	var move_yaw := get_move_basis_yaw() if _free_look else rotation.y
	var world_dir := Basis(Vector3.UP, move_yaw) * Vector3(input_vec.x, 0.0, input_vec.y)
	world_dir.y = 0.0
	if world_dir.length_squared() > 0.0001:
		world_dir = world_dir.normalized()

	var desired_vel := world_dir * target_speed
	if world_dir.length_squared() > 0.01:
		_last_move_dir = world_dir
	var rate := move_accel if world_dir.length_squared() > 0.01 else move_decel
	var blend := 1.0 - exp(-rate * delta)
	velocity.x = lerpf(velocity.x, desired_vel.x, blend)
	velocity.z = lerpf(velocity.z, desired_vel.z, blend)

	if not is_on_floor():
		velocity.y -= gravity * delta
	else:
		velocity.y = -0.25

	_try_step_up(delta, desired_vel)
	move_and_slide()

	var planar_speed := Vector2(velocity.x, velocity.z).length()
	if planar_speed > 0.35:
		total_walk_time += delta
		walk_time_changed.emit(total_walk_time)


func _try_step_up(delta: float, desired_vel: Vector3) -> void:
	const MAX_STEP_HEIGHT := 0.34
	var grounded := is_on_floor() or (_ground_ray != null and _ground_ray.is_colliding())
	if not grounded or desired_vel.length_squared() < 0.01:
		return

	var horiz_step := Vector3(velocity.x, 0.0, velocity.z) * delta
	if horiz_step.length_squared() < 0.0001:
		horiz_step = Vector3(desired_vel.x, 0.0, desired_vel.z).normalized() * (maxf(desired_vel.length(), 1.2) * delta)
	if not test_move(global_transform, horiz_step):
		return

	if test_move(global_transform, Vector3(0.0, MAX_STEP_HEIGHT, 0.0)):
		return

	var probe_xform := global_transform
	probe_xform.origin.y += MAX_STEP_HEIGHT
	var step_fwd := horiz_step.normalized() * maxf(horiz_step.length(), 0.08)
	if test_move(probe_xform, step_fwd):
		return

	probe_xform.origin += step_fwd
	var params := PhysicsTestMotionParameters3D.new()
	params.from = probe_xform
	params.motion = Vector3(0.0, -(MAX_STEP_HEIGHT + 0.04), 0.0)
	params.max_collisions = 1
	var result := PhysicsTestMotionResult3D.new()
	if not PhysicsServer3D.body_test_motion(get_rid(), params, result):
		return
	if result.get_collision_count() <= 0 or result.get_collision_normal().y < cos(floor_max_angle):
		return

	var step_delta_y := MAX_STEP_HEIGHT + result.get_travel().y
	if step_delta_y > 0.02 and step_delta_y <= MAX_STEP_HEIGHT:
		global_position.y += step_delta_y


func _update_surface_detection(force_emit: bool) -> void:
	var detected := current_surface_type
	if _ground_ray != null and _ground_ray.is_colliding():
		var col := _ground_ray.get_collider()
		detected = _extract_surface_type(col)

	# A stone pier is exposed to the lake. Only attenuate under the roof.
	var p := global_position
	var roof := absf(p.x) < 2.16 and p.z >= -52.0 and p.z <= 4.0
	var pavilion := absf(p.x) < 3.05 and p.z < -52.0 and p.z >= -58.0
	var new_sheltered := detected == "stone" and (roof or pavilion)
	var changed := (detected != current_surface_type) or (new_sheltered != is_sheltered)
	current_surface_type = detected
	is_sheltered = new_sheltered
	if changed or force_emit:
		shelter_state_changed.emit(is_sheltered, current_surface_type)


func _extract_surface_type(collider: Object) -> String:
	if collider == null:
		return "snow"
	if collider.has_meta("surface_type"):
		return String(collider.get_meta("surface_type", "snow"))
	if collider is Node:
		var node := (collider as Node).get_parent()
		var depth := 0
		while node != null and depth < 3:
			if node.has_meta("surface_type"):
				return String(node.get_meta("surface_type", "snow"))
			node = node.get_parent()
			depth += 1
	return "snow"


func _update_head_bob_and_steps(delta: float) -> void:
	var planar_speed := Vector2(velocity.x, velocity.z).length()
	var grounded := is_on_floor() or (_ground_ray != null and _ground_ray.is_colliding())

	if grounded and planar_speed > 0.25:
		var speed_ratio := clampf(planar_speed / stroll_speed, 0.2, 1.5)
		_gait_phase += (planar_speed * delta / maxf(0.2, stride_distance)) * PI
		var bob_y := sin(_gait_phase * 2.0 - PI * 0.5) * bob_amplitude_y * minf(1.25, speed_ratio)
		var bob_x := cos(_gait_phase) * bob_amplitude_x * minf(1.2, speed_ratio)
		_bob_offset = _bob_offset.lerp(Vector3(bob_x, bob_y, 0.0), 1.0 - exp(-14.0 * delta))

		var step_index := int(floor(_gait_phase / PI))
		if step_index > _last_step_index:
			_last_step_index = step_index
			_emit_footstep()
	else:
		_bob_offset = _bob_offset.lerp(Vector3.ZERO, 1.0 - exp(-9.0 * delta))

	if _head_pivot != null:
		_head_pivot.position = Vector3(_bob_offset.x, _view_pivot_height() + _bob_offset.y, 0.0)


func _emit_footstep() -> void:
	var is_left := _next_foot_left
	_next_foot_left = not _next_foot_left

	var right_vec := global_transform.basis.x
	right_vec.y = 0.0
	right_vec = right_vec.normalized() if right_vec.length_squared() > 0.001 else Vector3.RIGHT
	var side_sign := -1.0 if is_left else 1.0

	var foot_pos := global_position + right_vec * (side_sign * footprint_lateral_offset)
	var surf_normal := Vector3.UP
	if _ground_ray != null and _ground_ray.is_colliding():
		foot_pos.y = _ground_ray.get_collision_point().y
		surf_normal = _ground_ray.get_collision_normal()

	step_taken.emit(current_surface_type, foot_pos, _current_yaw, is_left)
	if current_surface_type == "snow":
		spawn_footprint(foot_pos, _current_yaw, is_left, surf_normal)


func _init_footprint_pool() -> void:
	_load_or_build_footprint_textures()

	_footprint_pool_root = Node3D.new()
	_footprint_pool_root.name = "FootprintPool"
	_footprint_pool_root.top_level = true
	add_child(_footprint_pool_root)
	_footprint_pool_root.global_transform = Transform3D.IDENTITY

	_footprint_decals.clear()
	for i in range(max_footprints):
		var d := Decal.new()
		d.name = "Footprint_%03d" % i
		d.size = footprint_size
		d.texture_albedo = _footprint_albedo
		if _footprint_normal != null:
			d.texture_normal = _footprint_normal
		d.albedo_mix = 0.72
		d.normal_fade = 0.38
		d.upper_fade = 0.25
		d.lower_fade = 0.25
		d.distance_fade_enabled = true
		d.distance_fade_begin = 28.0
		d.distance_fade_length = 12.0
		d.visible = false
		_footprint_pool_root.add_child(d)
		_footprint_decals.append(d)


func _load_or_build_footprint_textures() -> void:
	if ResourceLoader.exists(FOOTPRINT_ALBEDO_PATH):
		var res_a := ResourceLoader.load(FOOTPRINT_ALBEDO_PATH)
		if res_a is Texture2D:
			_footprint_albedo = res_a
	if ResourceLoader.exists(FOOTPRINT_NORMAL_PATH):
		var res_n := ResourceLoader.load(FOOTPRINT_NORMAL_PATH)
		if res_n is Texture2D:
			_footprint_normal = res_n

	if _footprint_albedo == null:
		var abs_a := ProjectSettings.globalize_path(FOOTPRINT_ALBEDO_PATH)
		if FileAccess.file_exists(abs_a):
			var img := Image.load_from_file(abs_a)
			if img != null:
				_footprint_albedo = ImageTexture.create_from_image(img)
	if _footprint_normal == null:
		var abs_n := ProjectSettings.globalize_path(FOOTPRINT_NORMAL_PATH)
		if FileAccess.file_exists(abs_n):
			var img_n := Image.load_from_file(abs_n)
			if img_n != null:
				_footprint_normal = ImageTexture.create_from_image(img_n)

	if _footprint_albedo == null:
		_footprint_albedo = _generate_fallback_footprint_texture()


func _setup_third_person_rig() -> void:
	if _tp_rig == null:
		_tp_rig = Node3D.new()
		_tp_rig.name = "ThirdPersonRig"
		add_child(_tp_rig)
	_tp_rig.position = Vector3(0.0, third_person_pivot_height, 0.0)

	if _tp_spring_arm == null:
		_tp_spring_arm = SpringArm3D.new()
		_tp_spring_arm.name = "SpringArm3D"
		_tp_rig.add_child(_tp_spring_arm)
	var tp_shape := SphereShape3D.new()
	tp_shape.radius = 0.22
	_tp_spring_arm.shape = tp_shape
	_tp_spring_arm.position = Vector3(_skate_shoulder_offset(), 0.0, 0.0)
	_tp_spring_arm.spring_length = third_person_arm_length
	_tp_spring_arm.collision_mask = 1
	_tp_spring_arm.margin = 0.28
	_tp_spring_arm.add_excluded_object(get_rid())
	_tp_target_arm_len = third_person_arm_length

	if _tp_camera == null:
		_tp_camera = Camera3D.new()
		_tp_camera.name = "ThirdPersonCamera"
		_tp_camera.fov = 56.0
		_tp_camera.near = 0.08
		_tp_camera.far = 1100.0
		_tp_spring_arm.add_child(_tp_camera)
	_tp_camera.current = false


func _resource_or_file_exists(res_path: String) -> bool:
	if ResourceLoader.exists(res_path):
		return true
	return FileAccess.file_exists(ProjectSettings.globalize_path(res_path))


func _character_glb_exists() -> bool:
	return _resource_or_file_exists(character_glb_path)


func _ensure_visual_decouple_root() -> void:
	if _visual_decouple_root == null or not is_instance_valid(_visual_decouple_root):
		_visual_decouple_root = get_node_or_null("VisualDecoupleRoot") as Node3D
	if _visual_decouple_root == null:
		_visual_decouple_root = Node3D.new()
		_visual_decouple_root.name = "VisualDecoupleRoot"
		add_child(_visual_decouple_root)
	if _character_root == null or not is_instance_valid(_character_root):
		_character_root = find_child("CharacterRoot", true, false) as Node3D
	if _character_root != null and _character_root.get_parent() != _visual_decouple_root:
		_character_root.get_parent().remove_child(_character_root)
		_visual_decouple_root.add_child(_character_root)
	var mount := find_child("SkateboardMount", true, false) as Node3D
	if mount != null and mount.get_parent() != _visual_decouple_root:
		mount.get_parent().remove_child(mount)
		_visual_decouple_root.add_child(mount)


func _update_visual_decouple(delta: float) -> void:
	if _visual_decouple_root == null:
		return
	if not _visual_world_y_init:
		_visual_world_y = global_position.y
		_visual_world_y_init = true
	if _photo_mode_override:
		return

	if seat_weight > 0.005 or _is_bench_seated():
		_visual_decouple_root.transform = Transform3D.IDENTITY
		_visual_roll = 0.0
		_visual_slope_lift = 0.0
		_visual_slope_pitch = 0.0
		_visual_world_y = global_position.y
		return

	if _skate == null or not _skate.is_skating():
		_visual_roll = lerpf(_visual_roll, 0.0, 1.0 - exp(-14.0 * delta))
		_visual_slope_lift = lerpf(_visual_slope_lift, 0.0, 1.0 - exp(-14.0 * delta))
		_visual_slope_pitch = lerpf(_visual_slope_pitch, 0.0, 1.0 - exp(-14.0 * delta))
		_visual_decouple_root.position = _visual_decouple_root.position.lerp(Vector3.ZERO, 1.0 - exp(-14.0 * delta))
		_visual_decouple_root.quaternion = _visual_decouple_root.quaternion.slerp(Quaternion.IDENTITY, 1.0 - exp(-14.0 * delta))
		_visual_world_y = global_position.y
		return

	var air := _skate.is_airborne()
	var y_rate := 28.0 if air else 20.0
	_visual_world_y = lerpf(_visual_world_y, global_position.y, 1.0 - exp(-y_rate * delta))

	var board_local_yaw := wrapf(
		_skate.heading_yaw + _skate.get_brake_yaw_visual() + _skate.get_air_spin_yaw() + _skate.get_revert_yaw_visual() + _skate.get_grind_board_yaw() - rotation.y,
		-PI, PI
	)
	var target_slope_pitch := 0.0
	var target_slope_lift := 0.0
	if not air and _skate.sub_state != SkateStateModule.SubState.SKATE_GRIND and is_on_floor():
		var space := get_world_3d().direct_space_state if get_world_3d() != null else null
		if space != null:
			var total_yaw := _skate.heading_yaw + _skate.get_brake_yaw_visual()
			var fwd_w := Vector3(-sin(total_yaw), 0.0, -cos(total_yaw)).normalized()
			var excl := [get_rid()]
			var nose_xy := global_position + fwd_w * 0.40
			var tail_xy := global_position - fwd_w * 0.40
			var q_n := PhysicsRayQueryParameters3D.create(Vector3(nose_xy.x, global_position.y + 0.55, nose_xy.z), Vector3(nose_xy.x, global_position.y - 0.85, nose_xy.z), 1, excl)
			var q_t := PhysicsRayQueryParameters3D.create(Vector3(tail_xy.x, global_position.y + 0.55, tail_xy.z), Vector3(tail_xy.x, global_position.y - 0.85, tail_xy.z), 1, excl)
			q_n.collide_with_areas = false
			q_t.collide_with_areas = false
			var h_n := space.intersect_ray(q_n)
			var h_t := space.intersect_ray(q_t)
			if not h_n.is_empty() and not h_t.is_empty():
				var ny: float = (h_n["position"] as Vector3).y
				var ty: float = (h_t["position"] as Vector3).y
				target_slope_pitch = clampf(atan2(ny - ty, 0.80), deg_to_rad(-26.0), deg_to_rad(26.0))
				target_slope_lift = clampf((ny + ty) * 0.5 - global_position.y, 0.0, 0.14)
		var press_pitch := _skate.get_press_pitch_rad()
		if absf(press_pitch) > 0.001:
			target_slope_pitch = clampf(target_slope_pitch + press_pitch, deg_to_rad(-26.0), deg_to_rad(26.0))
			target_slope_lift += sin(absf(press_pitch)) * 0.36

	var s_w := 1.0 - exp(-16.0 * delta)
	_visual_slope_pitch = lerpf(_visual_slope_pitch, target_slope_pitch, s_w)
	_visual_slope_lift = lerpf(_visual_slope_lift, target_slope_lift, s_w)
	var y_off := clampf(_visual_world_y - global_position.y, -0.18, 0.18) + _visual_slope_lift
	_visual_decouple_root.position = Vector3(0.0, y_off, 0.0)

	var local_up := (global_basis.inverse() * _skate.ground_normal).normalized()
	if local_up.y < 0.65:
		local_up = local_up.lerp(Vector3.UP, 0.65).normalized()
	var board_fwd := Vector3(-sin(board_local_yaw), 0.0, -cos(board_local_yaw))
	var right := board_fwd.cross(local_up)
	if right.length_squared() < 0.0001:
		right = Vector3(cos(board_local_yaw), 0.0, -sin(board_local_yaw))
	else:
		right = right.normalized()
	var pitched_fwd := (board_fwd * cos(_visual_slope_pitch) + Vector3.UP * sin(_visual_slope_pitch)).normalized()
	var aligned_up := right.cross(pitched_fwd)
	if aligned_up.length_squared() < 0.0001:
		aligned_up = local_up
	else:
		aligned_up = aligned_up.normalized()
	right = pitched_fwd.cross(aligned_up).normalized()
	var chassis_basis := Basis(right, aligned_up, -pitched_fwd)

	var target_roll := 0.0 if (_skate.sub_state == SkateStateModule.SubState.SKATE_GRIND or _skate.mode == SkateStateModule.Mode.DISMOUNTING) else (-_skate.lean_ratio * 0.16)
	_visual_roll = lerpf(_visual_roll, target_roll, 1.0 - exp(-11.0 * delta))
	var target_q := (chassis_basis * Basis(Vector3.BACK, _visual_roll)).get_rotation_quaternion()
	_visual_decouple_root.quaternion = _visual_decouple_root.quaternion.slerp(target_q, 1.0 - exp(-18.0 * delta))


func _load_character_visual() -> void:
	_ensure_visual_decouple_root()
	if _character_root == null:
		_character_root = Node3D.new()
		_character_root.name = "CharacterRoot"
		_visual_decouple_root.add_child(_character_root)

	motion = null
	lolita_motion = null
	_skate_cloth = null
	for child in _character_root.get_children():
		_character_root.remove_child(child)
		child.queue_free()
	if character_glb_path == DEFAULT_CHARACTER_GLB and _resource_or_file_exists(TRIPO_BRIDGE_LOLITA_GLB):
		character_glb_path = TRIPO_BRIDGE_LOLITA_GLB
	elif character_glb_path == DEFAULT_CHARACTER_GLB and not _character_glb_exists():
		character_glb_path = LEGACY_PERFORMER_GLB
		if not ResourceLoader.exists(character_glb_path):
			character_glb_path = ORIGINAL_GLB
	_is_legacy_performer = character_glb_path.ends_with("winter_performer.glb") or character_glb_path.ends_with("winter_walker.glb")
	_character_model = null
	_anim_player = null
	_idle_anim_name = ""
	_walk_anim_name = ""
	_current_anim = ""

	var loaded_node: Node3D = null
	if ResourceLoader.exists(character_glb_path):
		var res := ResourceLoader.load(character_glb_path)
		if res is PackedScene:
			loaded_node = (res as PackedScene).instantiate() as Node3D
	elif FileAccess.file_exists(ProjectSettings.globalize_path(character_glb_path)):
		var gltf := GLTFDocument.new()
		var state := GLTFState.new()
		var err := gltf.append_from_file(ProjectSettings.globalize_path(character_glb_path), state)
		if err == OK:
			loaded_node = gltf.generate_scene(state) as Node3D

	if loaded_node != null:
		_character_is_placeholder = false
		_character_model = loaded_node
		_character_root.add_child(_character_model)
		_normalize_character_model(_character_model, character_target_height)
		if _is_legacy_performer:
			_apply_performer_skate_shader(_character_model)
			_skate_cloth = SkateClothScript.new()
			_skate_cloth.setup(_character_model)
		else:
			_prepare_lolita_materials(_character_model)
		_find_and_configure_animations(_character_model)
		_collect_head_meshes()
		_update_character_visibility()
	else:
		_character_is_placeholder = true
		_character_model = _build_placeholder_winter_walker()
		_character_root.add_child(_character_model)
		_collect_head_meshes()
		_update_character_visibility()


func _apply_performer_skate_shader(model: Node3D) -> void:
	var shader := load("res://assets/shaders/winter_performer.gdshader") as Shader
	if shader == null or model == null:
		return
	var stack: Array[Node] = [model]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh != null:
				for s in mi.mesh.get_surface_count():
					var src := mi.get_active_material(s)
					var sm := ShaderMaterial.new()
					sm.shader = shader
					if src is BaseMaterial3D:
						var bm := src as BaseMaterial3D
						if bm.albedo_texture != null:
							sm.set_shader_parameter("albedo_texture", bm.albedo_texture)
						if bm.normal_texture != null:
							sm.set_shader_parameter("normal_texture", bm.normal_texture)
						var orm: Texture2D = bm.roughness_texture
						if orm == null:
							orm = bm.metallic_texture
						if orm != null:
							sm.set_shader_parameter("orm_texture", orm)
					if sm.get_shader_parameter("albedo_texture") == null and ResourceLoader.exists("res://assets/models/characters/winter_performer_walker_col.jpg"):
						sm.set_shader_parameter("albedo_texture", load("res://assets/models/characters/winter_performer_walker_col.jpg"))
					if sm.get_shader_parameter("normal_texture") == null and ResourceLoader.exists("res://assets/models/characters/winter_performer_walker_nor.jpg"):
						sm.set_shader_parameter("normal_texture", load("res://assets/models/characters/winter_performer_walker_nor.jpg"))
					if sm.get_shader_parameter("orm_texture") == null and ResourceLoader.exists("res://assets/models/characters/winter_performer_walker_met-walker_rgh.jpg"):
						sm.set_shader_parameter("orm_texture", load("res://assets/models/characters/winter_performer_walker_met-walker_rgh.jpg"))
					if ResourceLoader.exists("res://assets/textures/pbr/silk/silk_diff.jpg"):
						sm.set_shader_parameter("silk_albedo", load("res://assets/textures/pbr/silk/silk_diff.jpg"))
					if ResourceLoader.exists("res://assets/textures/pbr/silk/silk_nor_gl.jpg"):
						sm.set_shader_parameter("silk_normal", load("res://assets/textures/pbr/silk/silk_nor_gl.jpg"))
					if ResourceLoader.exists("res://assets/textures/pbr/silk/silk_rough.jpg"):
						sm.set_shader_parameter("silk_rough", load("res://assets/textures/pbr/silk/silk_rough.jpg"))
					sm.set_shader_parameter("skate_clear", 0.0)
					sm.set_shader_parameter("metallic_val", 0.0)
					sm.set_shader_parameter("roughness_val", 0.48)
					sm.set_shader_parameter("silk_scale", 3.6)
					sm.set_shader_parameter("silk_tint", Vector3(0.50, 0.36, 0.70))
					sm.set_shader_parameter("hair_tint", Vector3(0.07, 0.06, 0.08))
					sm.set_shader_parameter("skin_tint", Vector3(0.72, 0.58, 0.52))
					sm.set_shader_parameter("boot_tint", Vector3(0.16, 0.13, 0.12))
					sm.set_shader_parameter("skate_origin", global_position)
					sm.set_shader_parameter("skate_axis", Vector3(0.0, 0.0, -1.0))
					sm.set_shader_parameter("skate_foot_l", Vector3(0.0, 0.10, 0.0))
					sm.set_shader_parameter("skate_foot_r", Vector3(0.0, 0.10, 0.0))
					sm.set_shader_parameter("skate_body", Vector3(0.0, 0.86, 0.0))
					sm.set_shader_parameter("skate_hip_rest", Vector3(0.0, 0.90, 0.0))
					mi.set_surface_override_material(s, sm)
					mi.extra_cull_margin = 1.85
		for child in n.get_children():
			stack.append(child)


func _ensure_character_front_light() -> void:
	if _char_fill_light != null and is_instance_valid(_char_fill_light):
		return
	_char_fill_light = get_node_or_null("LolitaFrontFill") as DirectionalLight3D
	if _char_fill_light == null:
		_char_fill_light = DirectionalLight3D.new()
		_char_fill_light.name = "LolitaFrontFill"
		add_child(_char_fill_light)
	_char_fill_light.light_cull_mask = 2
	_char_fill_light.shadow_enabled = false
	_char_fill_light.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	_char_fill_light.light_energy = 0.07
	_char_fill_light.light_color = Color(0.92, 0.94, 0.98)


func _collect_local_lamps() -> void:
	_scene_local_lamps.clear()
	var root := get_tree().current_scene
	if root == null:
		return
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is OmniLight3D:
			var lname := String(n.name)
			if lname == "PierLanternLight" or lname == "LanternOmniLight":
				_scene_local_lamps.append(n as OmniLight3D)
		for child in n.get_children():
			stack.append(child)
	_lamps_collected = true


func _update_local_lamp_shadows(night_f: float, delta: float) -> Dictionary:
	var need_scan := (not _lamps_collected) or (absf(night_f - _last_lamp_night_f) > 0.05)
	_lamp_scan_accum += maxf(delta, 0.0)
	if not need_scan and _lamp_scan_accum < 0.12:
		return _cached_lamp_info
	_lamp_scan_accum = 0.0
	_last_lamp_night_f = night_f

	if not _lamps_collected:
		_collect_local_lamps()

	var active: Array[Dictionary] = []
	var player_pos := global_position + Vector3(0.0, 1.1, 0.0)
	for l in _scene_local_lamps:
		if l == null or not is_instance_valid(l):
			continue
		if l.visible and l.light_energy > 0.25:
			var d := l.global_position.distance_to(player_pos)
			if d < 18.0:
				active.append({"light": l, "dist": d})

	active.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["dist"]) < float(b["dist"])
	)

	# Keep only the closest 1 active lamp using Dual-Paraboloid (2 passes vs Cube 6 passes).
	# Preserve Vulkan shadow cache: only toggle lamps entering or leaving the active set!
	var new_refs: Array[OmniLight3D] = []
	_last_active_shadow_lamps.clear()
	var keep := mini(1, active.size())
	for i in range(keep):
		var lamp: OmniLight3D = active[i]["light"]
		new_refs.append(lamp)
		_last_active_shadow_lamps.append({
			"name": String(lamp.name),
			"pos": lamp.global_position,
			"dist": float(active[i]["dist"]),
			"energy": lamp.light_energy,
		})

	for old_l in _shadow_lamp_refs:
		if old_l != null and is_instance_valid(old_l) and not new_refs.has(old_l):
			old_l.shadow_enabled = false

	for new_l in new_refs:
		if not new_l.shadow_enabled or new_l.omni_shadow_mode != OmniLight3D.SHADOW_DUAL_PARABOLOID:
			new_l.omni_shadow_mode = OmniLight3D.SHADOW_DUAL_PARABOLOID
			new_l.shadow_bias = 0.05
			new_l.shadow_normal_bias = 1.6
			new_l.shadow_blur = 2.0
			new_l.shadow_enabled = true

	_shadow_lamp_refs = new_refs

	var closest_info := {
		"has_lamp": not active.is_empty(),
		"lamp_pos": Vector3(0.0, -100.0, 0.0),
		"lamp_dist": 999.0,
		"lamp_color": Color(1.0, 0.78, 0.42),
		"lamp_energy": 0.0,
	}
	if not active.is_empty():
		var cl: OmniLight3D = active[0]["light"]
		var cd := float(active[0]["dist"])
		var fade := 1.0 - smoothstep(3.0, 16.0, cd)
		closest_info["lamp_pos"] = cl.global_position
		closest_info["lamp_dist"] = cd
		closest_info["lamp_color"] = cl.light_color
		closest_info["lamp_energy"] = cl.light_energy
		RenderingServer.global_shader_parameter_set("local_lamp_pos", cl.global_position)
		RenderingServer.global_shader_parameter_set("local_lamp_energy", cl.light_energy * fade)
	else:
		RenderingServer.global_shader_parameter_set("local_lamp_pos", Vector3(0.0, -100.0, 0.0))
		RenderingServer.global_shader_parameter_set("local_lamp_energy", 0.0)

	if _atmosphere_ctrl != null:
		var relief := 0.0
		if night_f > 0.40 and bool(closest_info["has_lamp"]) and float(closest_info["lamp_dist"]) < 11.0:
			var dist := float(closest_info["lamp_dist"])
			var en := float(closest_info["lamp_energy"])
			relief = clampf((1.0 - dist / 11.0) * minf(en, 1.6) / 1.2, 0.0, 1.0) * night_f
		_atmosphere_ctrl.set_local_lamp_shadow_relief(relief)

	_cached_lamp_info = closest_info
	return closest_info


func get_character_lighting_debug() -> Dictionary:
	var sun_l := _atmosphere_ctrl.get_node_or_null("SunLight") as DirectionalLight3D if _atmosphere_ctrl != null else null
	return {
		"dominant_light_dir": _last_dom_light_dir,
		"fill_forward": -_char_fill_light.global_basis.z if _char_fill_light != null else Vector3.ZERO,
		"active_shadow_lamps": _last_active_shadow_lamps.duplicate(true),
		"sun_shadow_opacity": sun_l.shadow_opacity if sun_l != null else -1.0,
	}


func _update_character_lighting(delta: float) -> void:
	if _char_fill_light == null or not is_instance_valid(_char_fill_light):
		return
	if _atmosphere_ctrl == null or not is_instance_valid(_atmosphere_ctrl):
		_atmosphere_ctrl = get_tree().get_first_node_in_group("atmosphere_controller") as AtmosphereController

	var night_f := 0.0
	var preset_idx := 0
	var sun_dir_to_sky := Vector3(-0.66, 0.34, 0.67).normalized()
	if _atmosphere_ctrl != null:
		night_f = _atmosphere_ctrl.get_night_factor()
		preset_idx = _atmosphere_ctrl.current_preset_index
		sun_dir_to_sky = _atmosphere_ctrl.get_sun_direction()

	var lamp_info := _update_local_lamp_shadows(night_f, delta)

	# Drive character bounce fill strictly from the real world dominant light source (never mouse/camera yaw)
	var dom_to_light := sun_dir_to_sky
	var lamp_dominates := night_f > 0.35 and bool(lamp_info["has_lamp"]) and float(lamp_info["lamp_dist"]) < 12.0
	if lamp_dominates:
		var lpos: Vector3 = lamp_info["lamp_pos"]
		var to_lamp := lpos - (global_position + Vector3(0.0, 1.1, 0.0))
		if to_lamp.length_squared() > 0.0001:
			dom_to_light = to_lamp.normalized()
	_last_dom_light_dir = dom_to_light

	var travel := -dom_to_light
	var up_ref := Vector3.UP if absf(travel.y) < 0.96 else Vector3.RIGHT
	_char_fill_light.look_at(_char_fill_light.global_position + travel, up_ref)

	var target_col := Color(0.95, 0.96, 1.0)
	var target_e := 0.07
	if lamp_dominates:
		target_col = (lamp_info["lamp_color"] as Color).lerp(Color(1.0, 0.90, 0.76), 0.30)
		target_e = 0.08
	elif preset_idx == 1 or (night_f > 0.05 and night_f < 0.65):
		var b_w := clampf(night_f / 0.34, 0.0, 1.0)
		target_col = Color(0.95, 0.96, 1.0).lerp(Color(0.84, 0.90, 1.0), b_w)
		target_e = lerpf(0.07, 0.06, b_w)
	elif night_f >= 0.65:
		var n_w := clampf((night_f - 0.65) / 0.35, 0.0, 1.0)
		target_col = Color(0.84, 0.90, 1.0).lerp(Color(0.90, 0.92, 0.98), n_w)
		target_e = lerpf(0.06, 0.08, n_w)
	var w := 1.0 - exp(-8.0 * maxf(delta, 0.005))
	_char_fill_light.light_color = _char_fill_light.light_color.lerp(target_col, w)
	_char_fill_light.light_energy = lerpf(_char_fill_light.light_energy, target_e, w)
	_update_lolita_seat_shader()


func _update_lolita_seat_shader() -> void:
	if _lolita_shader_mats.is_empty():
		return
	var w := clampf(seat_weight, 0.0, 1.0)
	var seat_origin := Vector3(_seat_anchor.x, _seat_anchor.y + _seat_height, _seat_anchor.z)
	var seat_fwd := -(Basis(Vector3.UP, _seat_facing_yaw).z)
	seat_fwd.y = 0.0
	seat_fwd = seat_fwd.normalized() if seat_fwd.length_squared() > 0.0001 else Vector3(0.0, 0.0, -1.0)
	for sm in _lolita_shader_mats:
		if sm == null:
			continue
		sm.set_shader_parameter("sit_plane_weight", w)
		if w > 0.001:
			sm.set_shader_parameter("sit_seat_origin", seat_origin)
			sm.set_shader_parameter("sit_seat_fwd", seat_fwd)
			sm.set_shader_parameter("sit_plank_front", 0.19)


func _prepare_lolita_materials(model: Node3D) -> void:
	if model == null:
		return
	_lolita_shader_mats.clear()
	var char_shader: Shader = null
	if ResourceLoader.exists(LOLITA_CHARACTER_SHADER_PATH):
		char_shader = load(LOLITA_CHARACTER_SHADER_PATH) as Shader
	var stack: Array[Node] = [model]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			mi.extra_cull_margin = 1.25
			if mi.mesh != null:
				for s in mi.mesh.get_surface_count():
					var mat := mi.get_active_material(s)
					if mat is ShaderMaterial:
						_lolita_shader_mats.append(mat as ShaderMaterial)
						continue
					if mat is BaseMaterial3D and char_shader != null:
						var bm := mat as BaseMaterial3D
						var sm := ShaderMaterial.new()
						sm.shader = char_shader
						sm.set_shader_parameter("albedo_color", bm.albedo_color)
						sm.set_shader_parameter("roughness_val", maxf(bm.roughness, 0.72))
						sm.set_shader_parameter("metallic_val", bm.metallic)
						sm.set_shader_parameter("normal_scale", bm.normal_scale if bm.normal_enabled else 0.0)
						sm.set_shader_parameter("has_albedo_tex", bm.albedo_texture != null)
						if bm.albedo_texture != null:
							sm.set_shader_parameter("albedo_texture", bm.albedo_texture)
						sm.set_shader_parameter("has_normal_tex", bm.normal_texture != null and bm.normal_enabled)
						if bm.normal_texture != null:
							sm.set_shader_parameter("normal_texture", bm.normal_texture)
						sm.set_shader_parameter("has_roughness_tex", bm.roughness_texture != null)
						if bm.roughness_texture != null:
							sm.set_shader_parameter("roughness_texture", bm.roughness_texture)
						sm.set_shader_parameter("roughness_channel", int(bm.roughness_texture_channel) if int(bm.roughness_texture_channel) < 4 else 0)
						sm.set_shader_parameter("has_metallic_tex", bm.metallic_texture != null)
						if bm.metallic_texture != null:
							sm.set_shader_parameter("metallic_texture", bm.metallic_texture)
						sm.set_shader_parameter("metallic_channel", int(bm.metallic_texture_channel) if int(bm.metallic_texture_channel) < 4 else 0)
						mi.set_surface_override_material(s, sm)
						_lolita_shader_mats.append(sm)
					elif mat is StandardMaterial3D:
						var std := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
						std.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
						std.metallic_specular = 0.28
						std.roughness = maxf(std.roughness, 0.72)
						mi.set_surface_override_material(s, std)
		for child in n.get_children():
			stack.append(child)


func _sync_performer_skate_clear(delta: float) -> void:
	if _character_model == null or not _is_legacy_performer:
		return
	var target := 1.0 if _skate != null and _skate.is_skating() else 0.0
	if _character_model.has_meta("debug_lock_clear"):
		target = float(_character_model.get_meta("debug_lock_clear"))
	var current := float(_character_model.get_meta("skate_clear", 0.0))
	current = lerpf(current, target, 1.0 - exp(-12.0 * delta))
	_character_model.set_meta("skate_clear", current)
	var origin := global_position
	var axis := Vector3(0.0, 0.0, -1.0)
	var back := global_transform.basis.z
	if _character_root != null:
		back = _character_root.global_transform.basis.z
	if _skate != null and _skate.has_method("get_board_visual_origin"):
		origin = _skate.call("get_board_visual_origin")
		axis = _skate.call("get_board_axis")
	var walker_mesh := find_child("WinterWalker", true, false) as MeshInstance3D
	if walker_mesh != null:
		origin = walker_mesh.to_local(origin)
		axis = walker_mesh.global_transform.basis.inverse() * axis
		axis.y = 0.0
		if axis.length_squared() > 0.0001:
			axis = axis.normalized()
		else:
			axis = Vector3(0.0, 0.0, 1.0)
		back = walker_mesh.global_transform.basis.inverse() * back
		back.y = 0.0
		if back.length_squared() > 0.0001:
			back = back.normalized()
		else:
			back = Vector3(0.0, 0.0, 1.0)
	var foot_l := _skate_foot_local("l")
	var foot_r := _skate_foot_local("r")
	var body := _skate_body_local()
	var hand_l := _skate_bone_local("hand_l", Vector3(-0.18, 1.05, 0.0))
	var hand_r := _skate_bone_local("hand_r", Vector3(0.18, 1.05, 0.0))
	var head := _skate_bone_local("head", Vector3(0.0, 1.52, 0.0))
	var hip_rest := _skate_hip_rest_local()
	if _skate_cloth != null:
		_skate_cloth.set_skating(target > 0.5)
		_skate_cloth.apply_shader_params(current, origin, axis, foot_l, foot_r, back, body, hand_l, hand_r, head, hip_rest)
		return
	var stack: Array[Node] = [_character_model]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh != null:
				for s in mi.mesh.get_surface_count():
					var mat := mi.get_surface_override_material(s)
					if mat is ShaderMaterial:
						(mat as ShaderMaterial).set_shader_parameter("skate_clear", current)
						(mat as ShaderMaterial).set_shader_parameter("skate_origin", origin)
						(mat as ShaderMaterial).set_shader_parameter("skate_axis", axis)
						(mat as ShaderMaterial).set_shader_parameter("skate_back", back)
						(mat as ShaderMaterial).set_shader_parameter("skate_foot_l", foot_l)
						(mat as ShaderMaterial).set_shader_parameter("skate_foot_r", foot_r)
						(mat as ShaderMaterial).set_shader_parameter("skate_body", body)
						(mat as ShaderMaterial).set_shader_parameter("skate_hip_rest", hip_rest)
						(mat as ShaderMaterial).set_shader_parameter("skate_hand_l", hand_l)
						(mat as ShaderMaterial).set_shader_parameter("skate_hand_r", hand_r)
						(mat as ShaderMaterial).set_shader_parameter("skate_head", head)
		for child in n.get_children():
			stack.append(child)


func _skate_hip_rest_local() -> Vector3:
	var skel := find_child("Skeleton3D", true, false) as Skeleton3D
	var mi := find_child("WinterWalker", true, false) as MeshInstance3D
	if skel == null:
		return Vector3(0.0, 0.90, 0.0)
	var bone := skel.find_bone("hips")
	if bone < 0:
		return Vector3(0.0, 0.90, 0.0)
	var world := skel.global_transform * skel.get_bone_global_rest(bone).origin
	if mi != null:
		return mi.to_local(world)
	return skel.to_local(world)


func _skate_body_local() -> Vector3:
	var skel := find_child("Skeleton3D", true, false) as Skeleton3D
	var mi := find_child("WinterWalker", true, false) as MeshInstance3D
	if skel == null:
		return Vector3(0.0, 0.86, 0.0)
	var bone := skel.find_bone("hips")
	if bone < 0:
		return Vector3(0.0, 0.86, 0.0)
	var world := skel.global_transform * skel.get_bone_global_pose(bone).origin
	if mi != null:
		return mi.to_local(world)
	return skel.to_local(world)


func _skate_bone_local(bone_name: String, fallback: Vector3) -> Vector3:
	var skel := find_child("Skeleton3D", true, false) as Skeleton3D
	var mi := find_child("WinterWalker", true, false) as MeshInstance3D
	if skel == null:
		return fallback
	var bone := skel.find_bone(bone_name)
	if bone < 0:
		return fallback
	var world := skel.global_transform * skel.get_bone_global_pose(bone).origin
	if mi != null:
		return mi.to_local(world)
	return skel.to_local(world)


func _skate_foot_local(side: String) -> Vector3:
	var skel := find_child("Skeleton3D", true, false) as Skeleton3D
	var mi := find_child("WinterWalker", true, false) as MeshInstance3D
	if skel == null:
		return Vector3(0.0, 0.10, 0.0)
	var bone := skel.find_bone("foot_" + side)
	if bone < 0:
		return Vector3(0.0, 0.10, 0.0)
	var world := skel.global_transform * skel.get_bone_global_pose(bone).origin
	if mi != null:
		return mi.to_local(world)
	return skel.to_local(world)


func _normalize_character_model(model: Node3D, target_h: float) -> void:
	var bounds := _compute_descendant_aabb(model, Transform3D.IDENTITY)
	if bounds.size.y > 0.05:
		if absf(bounds.size.y - target_h) > 0.04:
			var scale_f := target_h / bounds.size.y
			model.scale = Vector3.ONE * scale_f
		var scaled_bounds := _compute_descendant_aabb(model, Transform3D.IDENTITY)
		var center_xz := scaled_bounds.position + scaled_bounds.size * 0.5
		var off_x := -center_xz.x if absf(center_xz.x) > 0.35 else 0.0
		var off_z := -center_xz.z if absf(center_xz.z) > 0.35 else 0.0
		model.position = Vector3(off_x, -scaled_bounds.position.y, off_z)


func _compute_descendant_aabb(node: Node, acc_xform: Transform3D) -> AABB:
	var combined := AABB()
	var has_box := false
	var cur_xform := acc_xform
	if node is Node3D and node != _character_model:
		cur_xform = acc_xform * (node as Node3D).transform
	elif node == _character_model:
		cur_xform = Transform3D(Basis.from_scale(node.scale), Vector3.ZERO)

	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			var aabb := cur_xform * mi.mesh.get_aabb()
			combined = aabb
			has_box = true

	for child in node.get_children():
		var child_box := _compute_descendant_aabb(child, cur_xform)
		if child_box.size.length_squared() > 0.00001:
			if not has_box:
				combined = child_box
				has_box = true
			else:
				combined = combined.merge(child_box)
	return combined if has_box else AABB()


func _find_and_configure_animations(root_node: Node) -> void:
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is AnimationPlayer:
			_anim_player = n as AnimationPlayer
			break
		for child in n.get_children():
			stack.append(child)

	if _anim_player == null:
		return

	for anim_name in _anim_player.get_animation_list():
		var low := String(anim_name).to_lower()
		var anim := _anim_player.get_animation(anim_name)
		if anim != null:
			anim.loop_mode = Animation.LOOP_LINEAR
		if low.contains("idle") and _idle_anim_name.is_empty():
			_idle_anim_name = String(anim_name)
		elif low.contains("walk") and _walk_anim_name.is_empty():
			_walk_anim_name = String(anim_name)

	var skel := root_node.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel and skel.find_bone("locks_tip") >= 0 and _anim_player.has_animation("LakeWalk") and _anim_player.has_animation("LakeRun"):
		motion = WinterMotion.new()
		skel.add_child(motion)
		motion.setup(self, _anim_player)
		return
	if skel and _skeleton_has_hips(skel):
		lolita_motion = LolitaMotionScript.new()
		skel.add_child(lolita_motion)
		lolita_motion.setup(self, _anim_player)
		return
	if not _idle_anim_name.is_empty():
		_anim_player.play(_idle_anim_name)
		_current_anim = _idle_anim_name


func _skeleton_has_hips(skel: Skeleton3D) -> bool:
	if skel == null:
		return false
	for i in skel.get_bone_count():
		var low := skel.get_bone_name(i).to_lower().replace("mixamorig:", "").replace("mixamorig_", "")
		if low == "hips":
			return true
	return false


func _build_placeholder_winter_walker() -> Node3D:
	var root_n := Node3D.new()
	root_n.name = "PlaceholderWalker"

	var coat_mat := StandardMaterial3D.new()
	coat_mat.albedo_color = Color(0.14, 0.16, 0.19)
	coat_mat.roughness = 0.85

	var scarf_mat := StandardMaterial3D.new()
	scarf_mat.albedo_color = Color(0.40, 0.42, 0.46)
	scarf_mat.roughness = 0.90

	var boot_mat := StandardMaterial3D.new()
	boot_mat.albedo_color = Color(0.10, 0.08, 0.07)
	boot_mat.roughness = 0.65

	var head_mat := StandardMaterial3D.new()
	head_mat.albedo_color = Color(0.84, 0.72, 0.64)
	head_mat.roughness = 0.65

	var hair_mat := StandardMaterial3D.new()
	hair_mat.albedo_color = Color(0.08, 0.08, 0.09)
	hair_mat.roughness = 0.75

	# Overcoat skirt & torso
	var torso := MeshInstance3D.new()
	var torso_m := CylinderMesh.new()
	torso_m.top_radius = 0.19
	torso_m.bottom_radius = 0.25
	torso_m.height = 0.98
	torso.mesh = torso_m
	torso.position = Vector3(0.0, 0.96, 0.0)
	torso.material_override = coat_mat
	root_n.add_child(torso)

	# Scarf wrap + back tail
	var scarf := MeshInstance3D.new()
	var scarf_m := CylinderMesh.new()
	scarf_m.top_radius = 0.15
	scarf_m.bottom_radius = 0.17
	scarf_m.height = 0.14
	scarf.mesh = scarf_m
	scarf.position = Vector3(0.0, 1.44, 0.0)
	scarf.material_override = scarf_mat
	root_n.add_child(scarf)

	var tail := MeshInstance3D.new()
	var tail_m := BoxMesh.new()
	tail_m.size = Vector3(0.10, 0.36, 0.04)
	tail.mesh = tail_m
	tail.position = Vector3(0.06, 1.28, 0.18)
	tail.rotation_degrees = Vector3(8.0, 0.0, -5.0)
	tail.material_override = scarf_mat
	root_n.add_child(tail)

	# Head & Hair
	var head := MeshInstance3D.new()
	var head_m := SphereMesh.new()
	head_m.radius = 0.115
	head_m.height = 0.23
	head.mesh = head_m
	head.position = Vector3(0.0, 1.60, 0.0)
	head.material_override = head_mat
	root_n.add_child(head)

	var hair := MeshInstance3D.new()
	var hair_m := SphereMesh.new()
	hair_m.radius = 0.122
	hair_m.height = 0.21
	hair.mesh = hair_m
	hair.position = Vector3(0.0, 1.63, 0.02)
	hair.material_override = hair_mat
	root_n.add_child(hair)

	# Legs/boots
	for side in [-0.10, 0.10]:
		var leg := MeshInstance3D.new()
		var leg_m := CylinderMesh.new()
		leg_m.top_radius = 0.065
		leg_m.bottom_radius = 0.055
		leg_m.height = 0.50
		leg.mesh = leg_m
		leg.position = Vector3(side, 0.25, 0.0)
		leg.material_override = boot_mat
		root_n.add_child(leg)

	return root_n


func _update_character_visibility() -> void:
	if _character_root == null:
		return
	# Keep the body in the tree in first person so snow shadows and ice SSR stay complete.
	_character_root.visible = true
	var first_person := (not is_third_person) and (not _photo_mode_override) and (not _trick_camera)
	_apply_head_shadow_mode(first_person)


func set_seat(spot: Dictionary, duration: float) -> void:
	if _seat_tween and _seat_tween.is_valid():
		_seat_tween.kill()
	if not spot.is_empty():
		if _skate != null and _skate.is_skating():
			_skate.dismount(true)
		_seat_anchor = spot.get("position", Vector3.ZERO)
		_seat_facing_yaw = float(spot.get("facing_yaw", 0.34))
		_seat_height = float(spot.get("seat_height", 0.6575))
		_seat_cam_orbit = spot.get("camera_orbit_local", Vector3(-1.82, 0.34, 1.32))
		seat_orbit = 0.0
		seat_pitch = 0.0
		if lolita_motion != null:
			lolita_motion.set_seat_collider(true, _seat_anchor.y + _seat_height)
			if duration >= 0.01:
				lolita_motion.trigger_sit_enter()
	else:
		if lolita_motion != null:
			lolita_motion.set_seat_collider(false, 0.0)
			if seat_weight > 0.1:
				lolita_motion.trigger_sit_exit()
	var target := 0.0 if spot.is_empty() else 1.0
	if duration < .01:
		seat_weight = target
	else:
		_seat_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_seat_tween.tween_property(self, "seat_weight", target, duration)


func _stage_seat() -> void:
	var seat_world := _seat_anchor + Vector3(0.0, _seat_height - 0.6575 + 0.038, 0.0)
	_character_root.position = Vector3.ZERO.lerp(to_local(seat_world), seat_weight)
	_character_root.rotation.y = lerp_angle(_character_local_yaw, _seat_facing_yaw - rotation.y, seat_weight)
	var orbit_world := Basis(Vector3.UP, _seat_facing_yaw + seat_orbit * 0.50) * _seat_cam_orbit
	orbit_world.y -= seat_pitch * 0.65
	var focus := seat_world + Vector3(0.0, _seat_height + 0.36, 0.0)
	var frame := Transform3D(Basis.IDENTITY, focus + orbit_world).looking_at(focus)
	_tp_rig.position = Vector3(0, third_person_pivot_height, 0).lerp(to_local(frame.origin), seat_weight)
	_tp_rig.quaternion = Quaternion(Vector3.RIGHT, clampf(_current_pitch, -.73, .78)).slerp((global_basis.inverse() * frame.basis).get_rotation_quaternion(), seat_weight)
	_tp_spring_arm.position.x = third_person_shoulder_offset * (1.0 - seat_weight)
	_tp_spring_arm.spring_length = lerpf(_tp_target_arm_len, .01, seat_weight)
	_update_lolita_seat_shader()


func get_player_state() -> PlayerState:
	return player_state


func _update_character_animation(planar_speed: float, delta: float) -> void:
	if _character_root == null:
		return

	var walking := planar_speed > 0.28 and is_movement_enabled
	if walking and _last_move_dir.length_squared() > 0.01:
		var world_move_yaw := atan2(-_last_move_dir.x, -_last_move_dir.z)
		var target_local_yaw := wrapf(world_move_yaw - _current_yaw, -PI, PI)
		_character_local_yaw = lerp_angle(_character_local_yaw, target_local_yaw, 1.0 - exp(-10.0 * delta))
	elif not _photo_mode_override:
		_character_local_yaw = lerp_angle(_character_local_yaw, 0.0, 1.0 - exp(-4.0 * delta))
	if _skate == null or not _skate.is_skating():
		_character_root.rotation.y = _character_local_yaw
	if seat_weight > 0.001 or (_seat_tween != null and _seat_tween.is_valid()):
		_stage_seat()

	var next_state := PlayerState.WALK
	if seat_weight > 0.01 or _is_bench_seated():
		next_state = PlayerState.SIT
	elif _skate != null and _skate.is_skating():
		next_state = PlayerState.SKATE
	if next_state != player_state:
		player_state = next_state
		player_state_changed.emit(int(player_state))

	if lolita_motion:
		var gait_speed := planar_speed
		if player_state == PlayerState.SIT:
			lolita_motion.set_motion_state("sit", {})
			gait_speed = 0.0
			_current_anim = "Sit_Idle"
		elif player_state == PlayerState.SKATE and _skate != null:
			var sk := _skate.get_pose_state()
			lolita_motion.set_motion_state("skate", sk)
			gait_speed = float(sk.get("speed", 0.0))
			if bool(sk.get("grind", false)):
				_current_anim = "Skate_Grind_Balance"
			elif float(sk.get("grab", 0.0)) > 0.35:
				_current_anim = "Skate_Grab_Indy"
			elif bool(sk.get("air", false)):
				_current_anim = "Skate_Air"
			elif bool(sk.get("braking", false)):
				_current_anim = "Skate_Brake"
			elif bool(sk.get("pushing", false)):
				_current_anim = "Skate_Push"
			elif float(sk.get("speed_norm", 0.0)) > 0.72:
				_current_anim = "Skate_Tuck"
			elif gait_speed < 0.25:
				_current_anim = "Skate_Stand"
			elif absf(float(sk.get("carve", 0.0))) > 0.35:
				_current_anim = "Skate_Lean_L" if float(sk.get("carve", 0.0)) < 0.0 else "Skate_Lean_R"
			else:
				_current_anim = "Skate_Idle"
		else:
			lolita_motion.set_motion_state("walk", {})
			_current_anim = "Run" if planar_speed > (stroll_speed + brisk_speed) * 0.5 else ("Walk" if walking else "Idle")
		lolita_motion.update_motion(delta, gait_speed, seat_weight)
		return
	if motion:
		var gait_speed := planar_speed
		if _skate != null and _skate.is_skating():
			gait_speed = 0.0
			_current_anim = "Skate"
		else:
			_current_anim = "LakeRun" if planar_speed > (stroll_speed + brisk_speed) * .5 else ("LakeWalk" if walking else "Idle")
		motion.update_motion(delta, gait_speed, seat_weight)
		return
	if not _character_root.visible:
		return

	var played_rigged_anim := false
	if _anim_player != null:
		var desired_anim := _walk_anim_name if (walking and not _walk_anim_name.is_empty()) else _idle_anim_name
		if not desired_anim.is_empty():
			played_rigged_anim = true
			if desired_anim != _current_anim:
				_anim_player.play(desired_anim, 0.22)
				_current_anim = desired_anim
			if walking and not _walk_anim_name.is_empty():
				_anim_player.speed_scale = clampf(planar_speed / maxf(0.5, stroll_speed), 0.72, 1.55)
			else:
				_anim_player.speed_scale = 1.0

	# Graceful fallback subtle breathing / stride sway if an animation track is missing
	if _skate != null and _skate.is_skating():
		pass
	elif not played_rigged_anim:
		_fallback_anim_time += delta * (8.2 if walking else 2.2)
		var amp_y := 0.028 if walking else 0.008
		var sway_z := 0.032 if walking else 0.008
		_character_root.position.y = absf(sin(_fallback_anim_time)) * amp_y
		_character_root.rotation.z = sin(_fallback_anim_time) * sway_z
	else:
		_character_root.position.y = lerpf(_character_root.position.y, 0.0, 1.0 - exp(-12.0 * delta))
		_character_root.rotation.z = lerpf(_character_root.rotation.z, 0.0, 1.0 - exp(-12.0 * delta))


func _is_bench_seated() -> bool:
	var bench := get_tree().get_first_node_in_group("bench_sit")
	return bench != null and bench.has_method("is_seated") and bool(bench.call("is_seated"))


func _is_journal_open() -> bool:
	var journal := get_tree().get_first_node_in_group("photo_journal")
	return journal != null and journal.has_method("is_open") and bool(journal.call("is_open"))


func _ensure_input_map() -> void:
	_bind_key_action("toggle_view", KEY_V)
	_bind_key_action("interact_skate", KEY_R)
	_bind_key_action("free_look", KEY_ALT)
	_bind_key_action("skate_jump", KEY_SPACE)


func _bind_key_action(action: String, keycode: Key) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey and ((ev as InputEventKey).physical_keycode == keycode or (ev as InputEventKey).keycode == keycode):
			return
	var key := InputEventKey.new()
	key.keycode = keycode
	key.physical_keycode = keycode
	InputMap.action_add_event(action, key)


func _setup_unified_camera() -> void:
	if _head_pivot == null:
		return
	_spring_arm = _head_pivot.get_node_or_null("SpringArm3D") as SpringArm3D
	if _spring_arm == null:
		_spring_arm = SpringArm3D.new()
		_spring_arm.name = "SpringArm3D"
		_head_pivot.add_child(_spring_arm)
	var fp_shape := SphereShape3D.new()
	fp_shape.radius = 0.22
	_spring_arm.shape = fp_shape
	_spring_arm.collision_mask = 1
	_spring_arm.margin = 0.28
	_spring_arm.add_excluded_object(get_rid())
	_spring_arm.spring_length = 0.0
	_spring_target = 0.0
	if _camera == null:
		_camera = _head_pivot.get_node_or_null("Camera3D") as Camera3D
	if _camera == null:
		_camera = _spring_arm.get_node_or_null("Camera3D") as Camera3D
	if _camera == null:
		_camera = Camera3D.new()
		_camera.name = "Camera3D"
		_camera.fov = 60.0
		_camera.near = 0.08
		_camera.far = 1100.0
	if _camera.get_parent() != _spring_arm:
		_camera.reparent(_spring_arm)
	_camera.current = true
	_fp_fov = 60.0
	_tp_fov = 56.0
	_fov_target = _fp_fov
	_apply_view_camera_offset()


func _ensure_skate_module() -> void:
	_skate = get_node_or_null("SkateStateModule") as SkateStateModule
	if _skate == null:
		_skate = SkateStateModule.new()
		_skate.name = "SkateStateModule"
		add_child(_skate)


func _tween_spring_length(target: float, duration: float) -> void:
	if _spring_arm == null:
		return
	if _view_tween != null and _view_tween.is_valid():
		_view_tween.kill()
	_view_tween = create_tween()
	_view_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_view_tween.tween_property(_spring_arm, "spring_length", target, duration)


func _collect_head_meshes() -> void:
	_head_meshes.clear()
	if _character_model == null:
		return
	_gather_head_meshes(_character_model)
	if _head_meshes.is_empty():
		_gather_high_meshes(_character_model)


func _gather_head_meshes(node: Node) -> void:
	if node is MeshInstance3D:
		var low := String(node.name).to_lower()
		if low.contains("head") or low.contains("hair") or low.contains("hat") or low.contains("face") or low.contains("eye") or low.contains("brow"):
			_head_meshes.append(node as MeshInstance3D)
	for child in node.get_children():
		_gather_head_meshes(child)


func _gather_high_meshes(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.global_position.y > global_position.y + 1.42:
			_head_meshes.append(mi)
	for child in node.get_children():
		_gather_high_meshes(child)


func _apply_head_shadow_mode(first_person: bool) -> void:
	var setting := GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if first_person else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for mi in _head_meshes:
		if mi != null and is_instance_valid(mi):
			mi.cast_shadow = setting
			mi.visible = true
	_apply_character_view_layers(first_person)


func _apply_character_view_layers(first_person: bool) -> void:
	# Single skinned mesh cannot isolate the head. In 1P keep the body out of the lens
	# (shadows still cast) while the skateboard stays on layer 1.
	if _character_model != null:
		_set_mesh_layers(_character_model, 2)
	if lolita_motion != null:
		lolita_motion.set_first_person_hidden(first_person)
	if _camera != null:
		if first_person:
			_camera.cull_mask = 0xFFFFF & ~2
		else:
			_camera.cull_mask = 0xFFFFF
	var mount := find_child("SkateboardMount", true, false)
	if mount != null:
		_set_mesh_layers(mount, 1)


func _set_mesh_layers(node: Node, layers: int) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).layers = layers
	for child in node.get_children():
		_set_mesh_layers(child, layers)


func _skate_shoulder_offset() -> float:
	if _skate != null and _skate.is_skating():
		if bool(_skate.get_pose_state().get("grind", false)):
			var open_w := _skate.get_grind_open_side()
			var side_sign := -1.0
			if open_w.length_squared() > 0.01:
				var cam_right := Basis(Vector3.UP, _current_yaw).x
				var dot_r := open_w.dot(cam_right)
				if absf(dot_r) > 0.05:
					side_sign = 1.0 if dot_r > 0.0 else -1.0
			return side_sign * 1.22
		return 0.72
	return third_person_shoulder_offset


func _skate_arm_length() -> float:
	if is_third_person and _skate != null and _skate.is_skating():
		if bool(_skate.get_pose_state().get("grind", false)):
			return 3.55
		return 3.18
	return third_person_arm_length


func _view_pivot_height() -> float:
	if is_third_person and _skate != null and _skate.is_skating():
		return 0.58
	return eye_height


func _apply_view_camera_offset(delta: float = 1.0) -> void:
	if _spring_arm == null:
		return
	var target_z := 0.0
	var target_x := 0.0
	var target_y := 0.0
	if is_third_person or _trick_camera:
		target_x = _skate_shoulder_offset()
		if _skate != null and _skate.is_skating():
			target_z = clampf(_skate.get_planar_speed() * 0.028, 0.0, 0.14)
			target_y = -0.22 if _skate.is_grinding() else -0.36
	else:
		# Sit the first-person lens in front of the face; looking down needs a bit more clearance.
		target_z = -0.34 if _current_pitch < deg_to_rad(-28.0) else -0.26
	var w := 1.0 if delta >= 0.99 else (1.0 - exp(-10.0 * delta))
	_spring_arm.position.x = lerpf(_spring_arm.position.x, target_x, w)
	_spring_arm.position.y = lerpf(_spring_arm.position.y, target_y, w)
	_spring_arm.position.z = lerpf(_spring_arm.position.z, target_z, w)


func _update_camera_feel(delta: float) -> void:
	if _camera == null:
		return
	if _skate == null or not _skate.is_skating():
		_fov_target = _tp_fov if is_third_person else _fp_fov
		_camera_roll = lerpf(_camera_roll, 0.0, 1.0 - exp(-8.0 * delta))
		if is_third_person and not _photo_mode_override:
			_spring_target = _skate_arm_length()
			_tp_target_arm_len = _skate_arm_length()
	elif is_third_person and not _photo_mode_override and not _trick_camera:
		_spring_target = _skate_arm_length()
		_tp_target_arm_len = _skate_arm_length()
	_land_fov_kick = lerpf(_land_fov_kick, 0.0, 1.0 - exp(-7.5 * delta))
	_camera.fov = lerpf(_camera.fov, _fov_target + _land_fov_kick, 1.0 - exp(-7.5 * delta))
	if not _smooth_cam_y_init:
		_smooth_cam_y = global_position.y
		_smooth_cam_y_init = true
	var skating_now := _skate != null and _skate.is_skating()
	if skating_now and not _photo_mode_override:
		var cam_y_rate := 24.0 if _skate.is_airborne() else 16.0
		_smooth_cam_y = lerpf(_smooth_cam_y, global_position.y, 1.0 - exp(-cam_y_rate * delta))
	else:
		_smooth_cam_y = global_position.y
	var cam_y_off := clampf(_smooth_cam_y - global_position.y, -0.20, 0.20) if skating_now else 0.0

	if _head_pivot != null:
		var shake_y := 0.0
		if _land_shake > 0.0:
			_land_shake = maxf(0.0, _land_shake - delta)
			shake_y = sin(_land_shake * 48.0) * 0.018
		_head_pivot.position.y = _view_pivot_height() + cam_y_off + shake_y
	if _tp_rig != null and seat_weight < 0.01 and not _photo_mode_override:
		var tp_base_y := 0.74 if skating_now else third_person_pivot_height
		_tp_rig.position.y = lerpf(_tp_rig.position.y, tp_base_y + cam_y_off, 1.0 - exp(-10.0 * delta))
	_apply_view_camera_offset(delta)


func _generate_fallback_footprint_texture() -> Texture2D:
	var sz := 64
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	for y in range(sz):
		var v := (float(y) / float(sz - 1)) * 2.0 - 1.0
		for x in range(sz):
			var u := (float(x) / float(sz - 1)) * 2.0 - 1.0
			var d_fore := Vector2(u / 0.38, (v + 0.26) / 0.44).length()
			var d_heel := Vector2(u / 0.28, (v - 0.44) / 0.26).length()
			var d := minf(d_fore, d_heel)
			var a := clampf(1.0 - smoothstep(0.75, 1.08, d), 0.0, 1.0)
			img.set_pixel(x, y, Color(0.56, 0.64, 0.78, a * 0.85))
	return ImageTexture.create_from_image(img)
