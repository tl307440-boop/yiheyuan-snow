class_name PhotoModeController
extends Node
## Cinematic Photography Mode controller for Yiheyuan Snow (V1).
## Attached to or sibling of WalkerController. Press C to toggle free-fly camera
## and hide all HUD smoothly. Keeps 1/2/3 and [/] atmosphere time controls active.
## Controls in Photo Mode:
##   WASD: smooth damped fly | Q/E: down/up | Mouse: damped look
##   Scroll wheel: FOV 24°..75° | Z/X: DoF blur | Shift+Z/X: exposure | R: reset lens
##   Space / F12: clean full-res PNG capture -> screenshots/yiheyuan_YYYYMMDD_HHMMSS.png

signal photo_mode_changed(active: bool)
signal photo_captured(abs_path: String, cam_pos: Vector3, cam_forward: Vector3, time_label: String, weather_label: String)
signal camera_params_changed(fov_deg: float, dof_blur: float, exposure_ev: float)

@export var walker_path: NodePath
@export var fly_speed: float = 5.5
@export var fast_fly_speed: float = 12.0
@export var slow_fly_speed: float = 2.0
@export var move_damping: float = 7.5
@export var look_damping: float = 11.5
@export var mouse_sensitivity: float = 0.0020
@export var min_fov: float = 24.0
@export var max_fov: float = 75.0
@export var fov_step: float = 3.0
@export var fov_damping: float = 10.0
@export var min_camera_y: float = -0.85
@export var screenshots_dir: String = "res://screenshots"

var is_active: bool = false
var target_fov: float = 52.0
var dof_blur_amount: float = 0.0
var exposure_multiplier: float = 1.0

var _walker: WalkerController
var _photo_cam: Camera3D
var _cam_attrs: CameraAttributesPractical
var _target_pos: Vector3 = Vector3.ZERO
var _target_yaw: float = 0.0
var _target_pitch: float = 0.0
var _current_yaw: float = 0.0
var _current_pitch: float = 0.0
var _rmb_dragging: bool = false
var _capture_busy: bool = false
var _focus_distance: float = 18.0


func _ready() -> void:
	add_to_group("photo_mode")
	_resolve_walker()
	_setup_photo_camera()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var kc := (event as InputEventKey).keycode
		if kc == KEY_C:
			var journal := get_tree().get_first_node_in_group("photo_journal")
			if journal != null and journal.has_method("is_open") and bool(journal.call("is_open")):
				return
			toggle_photo_mode()
			get_viewport().set_input_as_handled()
			return

		if not is_active:
			return

		if kc == KEY_SPACE or kc == KEY_F12:
			capture_screenshot()
			get_viewport().set_input_as_handled()
		elif kc == KEY_R:
			reset_lens()
			get_viewport().set_input_as_handled()
		elif kc == KEY_ESCAPE:
			if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			else:
				set_photo_mode(false)
			get_viewport().set_input_as_handled()

	elif is_active and event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			target_fov = clampf(target_fov - fov_step, min_fov, max_fov)
			camera_params_changed.emit(target_fov, dof_blur_amount, exposure_multiplier)
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			target_fov = clampf(target_fov + fov_step, min_fov, max_fov)
			camera_params_changed.emit(target_fov, dof_blur_amount, exposure_multiplier)
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
				get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			_rmb_dragging = mb.pressed

	elif is_active and event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or _rmb_dragging:
			_target_yaw -= mm.relative.x * mouse_sensitivity
			_target_pitch = clampf(
				_target_pitch - mm.relative.y * mouse_sensitivity,
				deg_to_rad(-82.0),
				deg_to_rad(82.0)
			)


func _process(delta: float) -> void:
	if not is_active or _photo_cam == null:
		return

	_update_camera_motion(delta)
	_update_lens_controls(delta)


func toggle_photo_mode() -> void:
	set_photo_mode(not is_active)


func set_photo_mode(active: bool, instant_hud: bool = false) -> void:
	if is_active == active:
		return
	_resolve_walker()
	is_active = active

	if is_active:
		_enter_photo_mode()
	else:
		_exit_photo_mode()

	_sync_hud_visibility(not is_active, instant_hud)
	photo_mode_changed.emit(is_active)


func reset_lens() -> void:
	target_fov = 52.0
	dof_blur_amount = 0.0
	exposure_multiplier = 1.0
	_apply_camera_attributes()
	camera_params_changed.emit(target_fov, dof_blur_amount, exposure_multiplier)


func get_photo_camera() -> Camera3D:
	return _photo_cam


func is_action_frozen() -> bool:
	return is_active and _walker != null and _walker.is_photo_mode_active()


func set_camera_pose(pos: Vector3, look_at_target: Vector3, fov_deg: float = 52.0) -> void:
	if _photo_cam == null:
		return
	_target_pos = pos
	_photo_cam.global_position = pos
	_photo_cam.look_at(look_at_target, Vector3.UP)
	var euler := _photo_cam.global_basis.get_euler()
	_target_pitch = euler.x
	_current_pitch = euler.x
	_target_yaw = euler.y
	_current_yaw = euler.y
	target_fov = clampf(fov_deg, min_fov, max_fov)
	_photo_cam.fov = target_fov


func capture_screenshot(custom_abs_path: String = "") -> String:
	if _capture_busy:
		return ""
	_capture_busy = true
	var saved_path := await _do_capture_async(custom_abs_path)
	_capture_busy = false
	return saved_path


func _do_capture_async(custom_abs_path: String) -> String:
	var out_path := custom_abs_path
	if out_path.is_empty():
		var dir_abs := ProjectSettings.globalize_path(screenshots_dir)
		DirAccess.make_dir_recursive_absolute(dir_abs)
		var dt := Time.get_datetime_dict_from_system()
		var stamp := "%04d%02d%02d_%02d%02d%02d" % [
			int(dt["year"]), int(dt["month"]), int(dt["day"]),
			int(dt["hour"]), int(dt["minute"]), int(dt["second"])
		]
		out_path = dir_abs.path_join("yiheyuan_%s.png" % stamp)
		var counter := 1
		while FileAccess.file_exists(out_path):
			out_path = dir_abs.path_join("yiheyuan_%s_%02d.png" % [stamp, counter])
			counter += 1
	else:
		DirAccess.make_dir_recursive_absolute(out_path.get_base_dir())

	# Wait for clean completed frame BEFORE playing flash so saved PNG is pristine
	await RenderingServer.frame_post_draw
	var vp := get_viewport()
	if vp == null:
		return ""
	var tex := vp.get_texture()
	if tex == null:
		return ""
	var img := tex.get_image()
	if img == null or img.is_empty():
		return ""

	var err := img.save_png(out_path)
	if err != OK:
		push_warning("PhotoModeController: failed to save screenshot to %s (err=%d)" % [out_path, err])
		return ""

	# Trigger shutter audio + brief white shutter flash strictly AFTER capture
	var soundscape := get_tree().get_first_node_in_group("soundscape_manager")
	if soundscape != null and soundscape.has_method("play_shutter"):
		soundscape.call("play_shutter")

	var hud := get_tree().get_first_node_in_group("minimal_hud")
	if hud != null and hud.has_method("trigger_shutter_flash"):
		hud.call("trigger_shutter_flash")

	var cam_pos := _photo_cam.global_position if _photo_cam != null else Vector3.ZERO
	var cam_fwd := (-_photo_cam.global_basis.z).normalized() if _photo_cam != null else Vector3.FORWARD
	var time_lbl := "16:25"
	var weather_lbl := "暮雪"
	var atmo := get_tree().get_first_node_in_group("atmosphere_controller")
	if atmo != null and atmo.has_method("get_display_summary"):
		var summary: Dictionary = atmo.call("get_display_summary")
		time_lbl = String(summary.get("time_label", time_lbl))
		weather_lbl = String(summary.get("weather_label", weather_lbl))

	photo_captured.emit(out_path, cam_pos, cam_fwd, time_lbl, weather_lbl)
	return out_path


func _enter_photo_mode() -> void:
	if _walker != null:
		_walker.set_photo_mode_active(true)
		_walker.set_movement_enabled(false)
		var wcam := _walker.get_camera()
		if wcam != null:
			_photo_cam.global_transform = wcam.global_transform
			_target_pos = wcam.global_position
			var euler := wcam.global_basis.get_euler()
			_target_pitch = clampf(euler.x, deg_to_rad(-82.0), deg_to_rad(82.0))
			_current_pitch = _target_pitch
			_target_yaw = euler.y
			_current_yaw = _target_yaw
			target_fov = clampf(wcam.fov, min_fov, max_fov)
			_photo_cam.fov = target_fov
	_photo_cam.current = true
	_apply_camera_attributes()


func _exit_photo_mode() -> void:
	_rmb_dragging = false
	_photo_cam.current = false
	if _walker != null:
		_walker.set_photo_mode_active(false)
		_walker.activate_walker_camera()
		var bench := get_tree().get_first_node_in_group("bench_sit")
		var seated := bench != null and bench.has_method("is_seated") and bool(bench.call("is_seated"))
		if not seated:
			_walker.set_movement_enabled(true)


func _update_camera_motion(delta: float) -> void:
	var look_w := 1.0 - exp(-look_damping * delta)
	_current_yaw = lerp_angle(_current_yaw, _target_yaw, look_w)
	_current_pitch = lerpf(_current_pitch, _target_pitch, look_w)

	var cam_basis := Basis(Vector3.UP, _current_yaw) * Basis(Vector3.RIGHT, _current_pitch)
	_photo_cam.global_basis = cam_basis

	var move_local := Vector3.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		move_local.z -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		move_local.z += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		move_local.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		move_local.x += 1.0

	var vertical := 0.0
	if Input.is_key_pressed(KEY_E):
		vertical += 1.0
	if Input.is_key_pressed(KEY_Q):
		vertical -= 1.0

	var world_move := cam_basis * move_local + Vector3(0.0, vertical, 0.0)
	if world_move.length_squared() > 1.0:
		world_move = world_move.normalized()

	var spd := fly_speed
	if Input.is_key_pressed(KEY_SHIFT):
		spd = fast_fly_speed
	elif Input.is_key_pressed(KEY_ALT):
		spd = slow_fly_speed

	_target_pos += world_move * spd * delta
	_target_pos.y = maxf(_target_pos.y, min_camera_y)

	var pos_w := 1.0 - exp(-move_damping * delta)
	_photo_cam.global_position = _photo_cam.global_position.lerp(_target_pos, pos_w)

	var fov_w := 1.0 - exp(-fov_damping * delta)
	_photo_cam.fov = lerpf(_photo_cam.fov, target_fov, fov_w)


func _update_lens_controls(delta: float) -> void:
	var z_held := Input.is_key_pressed(KEY_Z)
	var x_held := Input.is_key_pressed(KEY_X)
	var changed := false

	if z_held or x_held:
		var dir := (1.0 if x_held else 0.0) - (1.0 if z_held else 0.0)
		if Input.is_key_pressed(KEY_SHIFT):
			# Shift + Z/X: exposure fine adjustment
			exposure_multiplier = clampf(exposure_multiplier + dir * 0.55 * delta, 0.60, 1.65)
		else:
			# Z/X: cinematic DoF blur amount (also gently opens exposure micro-compensation)
			dof_blur_amount = clampf(dof_blur_amount + dir * 0.14 * delta, 0.0, 0.18)
		changed = true

	# Gentle autofocus distance estimation when DoF is enabled
	if dof_blur_amount > 0.004 and _photo_cam.get_world_3d() != null:
		var space := _photo_cam.get_world_3d().direct_space_state
		if space != null:
			var from := _photo_cam.global_position
			var to := from + (-_photo_cam.global_basis.z * 160.0)
			var query := PhysicsRayQueryParameters3D.create(from, to)
			if _walker != null:
				query.exclude = [_walker.get_rid()]
			var hit := space.intersect_ray(query)
			if not hit.is_empty():
				var dist := clampf(from.distance_to(hit["position"]), 3.0, 140.0)
				_focus_distance = lerpf(_focus_distance, dist, 1.0 - exp(-5.0 * delta))

	if changed or dof_blur_amount > 0.004:
		_apply_camera_attributes()
	if changed:
		camera_params_changed.emit(target_fov, dof_blur_amount, exposure_multiplier)


func _apply_camera_attributes() -> void:
	if _cam_attrs == null:
		return
	_cam_attrs.exposure_multiplier = exposure_multiplier
	var enable_dof := dof_blur_amount > 0.004
	_cam_attrs.dof_blur_far_enabled = enable_dof
	_cam_attrs.dof_blur_far_distance = maxf(4.0, _focus_distance * 1.25)
	_cam_attrs.dof_blur_far_transition = maxf(6.0, _focus_distance * 0.65)
	_cam_attrs.dof_blur_near_enabled = enable_dof and _focus_distance > 5.0
	_cam_attrs.dof_blur_near_distance = maxf(1.5, _focus_distance * 0.35)
	_cam_attrs.dof_blur_near_transition = maxf(2.0, _focus_distance * 0.25)
	_cam_attrs.dof_blur_amount = dof_blur_amount


func _sync_hud_visibility(hud_visible: bool, instant: bool) -> void:
	var hud := get_tree().get_first_node_in_group("minimal_hud")
	if hud != null and hud.has_method("set_hud_visible"):
		hud.call("set_hud_visible", hud_visible, instant)
	else:
		var mp := get_tree().get_first_node_in_group("music_player")
		if mp != null and mp.has_method("set_hud_visible"):
			mp.call("set_hud_visible", hud_visible, instant)


func _resolve_walker() -> void:
	if _walker != null:
		return
	if not walker_path.is_empty():
		_walker = get_node_or_null(walker_path) as WalkerController
	if _walker == null and get_parent() is WalkerController:
		_walker = get_parent() as WalkerController
	if _walker == null:
		_walker = get_tree().get_first_node_in_group("player_walker") as WalkerController


func _setup_photo_camera() -> void:
	_photo_cam = get_node_or_null("PhotoCamera") as Camera3D
	if _photo_cam == null:
		_photo_cam = Camera3D.new()
		_photo_cam.name = "PhotoCamera"
		add_child(_photo_cam)
	_photo_cam.top_level = true
	_photo_cam.near = 0.08
	_photo_cam.far = 1100.0
	_photo_cam.fov = target_fov
	_photo_cam.current = false

	_cam_attrs = CameraAttributesPractical.new()
	_cam_attrs.exposure_multiplier = exposure_multiplier
	_cam_attrs.dof_blur_far_enabled = false
	_cam_attrs.dof_blur_near_enabled = false
	_photo_cam.attributes = _cam_attrs
