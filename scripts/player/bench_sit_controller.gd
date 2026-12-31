class_name BenchSitController
extends Node
## 长廊美人靠「静坐观雪」控制器 (V2.2a).
## Detects proximity (<= 2.3m) to LongCorridor lakeside benches (`get_bench_spots()`
## with graceful fallback), prompts `[E] 坐下赏雪 · 聆听《发如雪》`, smoothly glides
## the camera (0.9s) to seated eye height (~1.22m) overlooking Kunming Lake & Foxiangge,
## allows gentle seated look-around (±75° yaw, -20°..+35° pitch), auto-plays/resumes
## AmbientMusicPlayer, and drives a continuous ~299s dusk-to-night cycle (16:25 -> 19:41).
## Pressing E, Esc, or WASD stands up smoothly; Photo Mode (C) remains fully usable while seated.

signal bench_prompt_changed(visible: bool, prompt_text: String)
signal sit_state_changed(seated: bool, spot: Dictionary)

const PROMPT_SIT := "[E] 坐下赏雪 · 聆听《发如雪》"
const PROMPT_SEATED := "静坐观雪中  ·  [F] 放飞孔明灯  ·  [E / WASD] 起身"
const CYCLE_START_HOURS := 16.4167 # 16:25 暮雪
const CYCLE_END_HOURS := 19.6833   # 19:41 雪夜亮灯

@export var walker_path: NodePath
@export var long_corridor_path: NodePath
@export var atmosphere_path: NodePath
@export var music_player_path: NodePath
@export var photo_mode_path: NodePath

@export var sit_trigger_radius: float = 2.3
@export var seated_eye_height: float = 1.22
@export var sit_glide_duration: float = 0.90
@export var stand_glide_duration: float = 0.72
@export var dusk_to_night_cycle_sec: float = 299.0
@export var max_yaw_offset_deg: float = 120.0
@export var min_pitch_deg: float = -20.0
@export var max_pitch_deg: float = 35.0
@export var mouse_sensitivity: float = 0.0020
@export var look_damping: float = 10.5

var _walker: WalkerController
var _head_pivot: Node3D
var _long_corridor: Node
var _atmosphere: AtmosphereController
var _music_player: AmbientMusicPlayer
var _photo_mode: PhotoModeController

var _bench_spots: Array[Dictionary] = []
var _nearest_spot: Dictionary = {}
var _near_bench: bool = false
var _prompt_visible: bool = false
var _prompt_text: String = ""

var _seated: bool = false
var _transitioning: bool = false
var _active_spot: Dictionary = {}
var _glide_tween: Tween
var _sit_anchor_eye: Vector3 = Vector3.ZERO
var _stand_eye_pos: Vector3 = Vector3.ZERO
var _stand_return_yaw: float = 0.0
var _stand_return_pitch: float = 0.0

var _base_yaw: float = 0.0
var _target_yaw_offset: float = 0.0
var _current_yaw_offset: float = 0.0
var _target_pitch: float = 0.0
var _current_pitch: float = 0.0
var _rmb_dragging: bool = false
var _breath_time: float = 0.0
var _seated_age: float = 0.0

var _auto_cycle_active: bool = false
var _cycle_elapsed: float = 0.0


func _ready() -> void:
	add_to_group("bench_sit")
	call_deferred("_auto_wire_and_load_spots")


func bind_systems(
	walker: Node,
	corridor: Node,
	atmo: Node,
	music: Node,
	photo: Node
) -> void:
	if walker is WalkerController:
		_walker = walker as WalkerController
		_head_pivot = _walker.get_node_or_null("HeadPivot") as Node3D
	if corridor != null:
		_long_corridor = corridor
	if atmo is AtmosphereController:
		_atmosphere = atmo as AtmosphereController
	if music is AmbientMusicPlayer:
		_music_player = music as AmbientMusicPlayer
	if photo is PhotoModeController:
		_photo_mode = photo as PhotoModeController
		if not _photo_mode.photo_mode_changed.is_connected(_on_photo_mode_changed):
			_photo_mode.photo_mode_changed.connect(_on_photo_mode_changed)
	_refresh_bench_spots()


func get_bench_spots() -> Array[Dictionary]:
	if _bench_spots.is_empty():
		_refresh_bench_spots()
	return _bench_spots


func is_seated() -> bool:
	return _seated


func is_near_bench() -> bool:
	return _near_bench


func listening_time() -> float:
	if _music_player and _music_player.is_playing():
		return _music_player.get_playback_position()
	return _seated_age


func get_sit_cycle_progress() -> float:
	return clampf(_cycle_elapsed / maxf(1.0, dusk_to_night_cycle_sec), 0.0, 1.0)


func sit_at_nearest_bench(instant: bool = false) -> bool:
	if _walker != null and _walker.is_skating_air():
		return false
	if _seated or _transitioning or _walker == null or _head_pivot == null:
		return false
	if _is_photo_mode_active():
		return false

	_update_proximity()
	if _walker != null and _walker.is_skating_air():
		return false
	if not _near_bench or _nearest_spot.is_empty():
		return false

	_start_sit_down(_nearest_spot, instant)
	return true


func sit_at_spot_index(index: int, instant: bool = false) -> bool:
	if _walker != null and _walker.is_skating_air():
		return false
	if _seated or _transitioning or _walker == null or _head_pivot == null:
		return false
	var spots := get_bench_spots()
	if spots.is_empty():
		return false
	var idx := clampi(index, 0, spots.size() - 1)
	_start_sit_down(spots[idx], instant)
	return true


func stand_up(instant: bool = false) -> void:
	if not _seated or _transitioning or _walker == null or _head_pivot == null:
		return
	_start_stand_up(instant)


func _unhandled_input(event: InputEvent) -> void:
	# Never interfere while Photo Mode owns the camera & controls (WASD / E / Esc)
	if _is_photo_mode_active():
		return
	if not _seated and _walker != null and _walker.is_skating_air():
		return

	if event is InputEventKey and event.pressed and not event.echo:
		var kc := (event as InputEventKey).keycode
		if not _seated and not _transitioning:
			if kc == KEY_E and _near_bench:
				sit_at_nearest_bench(false)
				get_viewport().set_input_as_handled()
		elif _seated and not _transitioning:
			# Respect manual 1/2/3 or [/] time override by pausing auto-cycle
			if kc == KEY_1 or kc == KEY_2 or kc == KEY_3 or kc == KEY_BRACKETLEFT or kc == KEY_BRACKETRIGHT:
				_auto_cycle_active = false
				return
			if _seated_age < 0.22:
				return
			if kc == KEY_E or kc == KEY_ESCAPE or kc == KEY_W or kc == KEY_A or kc == KEY_S or kc == KEY_D or kc == KEY_UP or kc == KEY_DOWN or kc == KEY_LEFT or kc == KEY_RIGHT:
				if kc == KEY_ESCAPE and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
					Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
				stand_up(false)
				get_viewport().set_input_as_handled()

	elif _seated and not _transitioning:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
					Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
					get_viewport().set_input_as_handled()
			elif mb.button_index == MOUSE_BUTTON_RIGHT:
				_rmb_dragging = mb.pressed
		elif event is InputEventMouseMotion:
			var mm := event as InputEventMouseMotion
			if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or _rmb_dragging:
				var max_yaw := deg_to_rad(max_yaw_offset_deg)
				_target_yaw_offset = clampf(
					_target_yaw_offset - mm.relative.x * mouse_sensitivity,
					-max_yaw,
					max_yaw
				)
				_target_pitch = clampf(
					_target_pitch - mm.relative.y * mouse_sensitivity,
					deg_to_rad(min_pitch_deg),
					deg_to_rad(max_pitch_deg)
				)


func _process(delta: float) -> void:
	if _walker == null:
		return

	if not _seated and not _transitioning:
		if _is_photo_mode_active() or (_walker != null and _walker.is_skating_air()):
			_near_bench = false
			_set_prompt(false, "")
		else:
			_update_proximity()
			var p_text := String(_nearest_spot.get("prompt", PROMPT_SIT)) if _near_bench else ""
			_set_prompt(_near_bench, p_text)
		return

	if _seated:
		_seated_age += delta
		# Continuous 5-minute dusk-to-night cycle (16:25 -> 17:45 -> 19:41 over ~299s)
		if _auto_cycle_active and _atmosphere != null:
			if Input.is_key_pressed(KEY_BRACKETLEFT) or Input.is_key_pressed(KEY_BRACKETRIGHT):
				_auto_cycle_active = false
			else:
				_cycle_elapsed = minf(_cycle_elapsed + delta, dusk_to_night_cycle_sec)
				var progress := clampf(_cycle_elapsed / maxf(1.0, dusk_to_night_cycle_sec), 0.0, 1.0)
				var target_h := lerpf(CYCLE_START_HOURS, CYCLE_END_HOURS, progress)
				_atmosphere.set_time_hours(target_h, false)
				if progress >= 1.0:
					_auto_cycle_active = false

		if not _transitioning and not _is_photo_mode_active():
			_update_seated_look(delta)


func _update_seated_look(delta: float) -> void:
	if _head_pivot == null:
		return
	var w := 1.0 - exp(-look_damping * delta)
	_current_yaw_offset = lerpf(_current_yaw_offset, _target_yaw_offset, w)
	_current_pitch = lerpf(_current_pitch, _target_pitch, w)

	_breath_time += delta
	var breath_y := sin(_breath_time * 1.45) * 0.006
	var total_yaw := _base_yaw + _current_yaw_offset
	var cam_basis := Basis(Vector3.UP, total_yaw) * Basis(Vector3.RIGHT, _current_pitch)
	_head_pivot.global_transform = Transform3D(cam_basis, _sit_anchor_eye + Vector3(0.0, breath_y, 0.0))
	_walker.seat_orbit = _current_yaw_offset + .14 * sin(_seated_age * .19)
	_walker.seat_pitch = _current_pitch


func _start_sit_down(spot: Dictionary, instant: bool) -> void:
	_kill_glide_tween()
	_active_spot = spot.duplicate()
	_seated = true
	_seated_age = 0.0
	_breath_time = 0.0
	_rmb_dragging = false

	# Save safe standing return pose
	_stand_eye_pos = _head_pivot.global_position
	var cur_euler := _head_pivot.global_basis.get_euler()
	_stand_return_yaw = cur_euler.y
	_stand_return_pitch = cur_euler.x

	# Compute seated eye position from SeatAnchor height (0.6575 + 0.58 ≈ 1.24m)
	var spot_pos: Vector3 = spot.get("position", Vector3(1.86, 0.0, -30.0))
	var seat_h: float = float(spot.get("seat_height", 0.6575))
	var eye_y := spot_pos.y + seat_h + 0.58
	if seat_h <= 0.01:
		eye_y = spot_pos.y
	_sit_anchor_eye = Vector3(spot_pos.x, eye_y, spot_pos.z)

	var look_target: Vector3 = spot.get("look_target", Vector3(185.0, 16.0, -320.0))
	var delta_vec := look_target - _sit_anchor_eye
	var horiz := Vector2(delta_vec.x, delta_vec.z).length()
	_base_yaw = atan2(-delta_vec.x, -delta_vec.z)
	_target_yaw_offset = 0.0
	_current_yaw_offset = 0.0
	_target_pitch = clampf(
		atan2(delta_vec.y, maxf(0.001, horiz)),
		deg_to_rad(min_pitch_deg),
		deg_to_rad(max_pitch_deg)
	)
	_current_pitch = _target_pitch

	var start_xform := _head_pivot.global_transform
	var end_basis := Basis(Vector3.UP, _base_yaw) * Basis(Vector3.RIGHT, _target_pitch)
	var end_xform := Transform3D(end_basis, _sit_anchor_eye)

	# Lock walker movement & detach HeadPivot to world space for buttery glide
	_walker.set_movement_enabled(false)
	_head_pivot.top_level = true
	_head_pivot.global_transform = start_xform

	# Auto-play / resume AmbientMusicPlayer (《发如雪》)
	if _music_player == null:
		_music_player = get_tree().get_first_node_in_group("music_player") as AmbientMusicPlayer
	if _music_player != null:
		_music_player.play_music()

	# Continue smooth dusk-to-night cycle only when earlier than 19:41; never rewind night to 16:25
	if _atmosphere != null:
		var cur_h := _atmosphere.current_time_hours
		if cur_h >= CYCLE_END_HOURS - 0.05:
			_cycle_elapsed = dusk_to_night_cycle_sec
			_auto_cycle_active = false
		else:
			var prog := clampf((cur_h - CYCLE_START_HOURS) / maxf(0.01, CYCLE_END_HOURS - CYCLE_START_HOURS), 0.0, 1.0)
			_cycle_elapsed = prog * dusk_to_night_cycle_sec
			_auto_cycle_active = true
	else:
		_cycle_elapsed = 0.0
		_auto_cycle_active = true

	_set_prompt(true, PROMPT_SEATED)
	_walker.set_seat(_active_spot, 0.0 if instant else sit_glide_duration)
	sit_state_changed.emit(true, _active_spot)

	if instant or sit_glide_duration <= 0.01:
		_transitioning = false
		_head_pivot.global_transform = end_xform
		return

	_transitioning = true
	_glide_tween = create_tween()
	_glide_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_glide_tween.tween_method(
		func(t: float) -> void:
			if _head_pivot != null:
				_head_pivot.global_transform = start_xform.interpolate_with(end_xform, t),
		0.0,
		1.0,
		sit_glide_duration
	)
	_glide_tween.tween_callback(func() -> void:
		_transitioning = false
		if _head_pivot != null and _seated and not _is_photo_mode_active():
			_head_pivot.global_transform = end_xform
	)


func _start_stand_up(instant: bool) -> void:
	_kill_glide_tween()
	_auto_cycle_active = false
	_walker.set_seat({}, 0.0 if instant else stand_glide_duration)
	_rmb_dragging = false

	var final_yaw := _base_yaw + _current_yaw_offset
	var final_pitch := clampf(_current_pitch, deg_to_rad(-60.0), deg_to_rad(60.0))
	var start_xform := _head_pivot.global_transform
	var return_eye := _walker.global_position + Vector3(0.0, _walker.eye_height, 0.0)
	var end_basis := Basis(Vector3.UP, final_yaw) * Basis(Vector3.RIGHT, final_pitch)
	var end_xform := Transform3D(end_basis, return_eye)

	var finish_stand := func() -> void:
		_transitioning = false
		_seated = false
		_active_spot = {}
		if _head_pivot != null and _walker != null:
			_head_pivot.top_level = false
			_head_pivot.position = Vector3(0.0, _walker.eye_height, 0.0)
			_head_pivot.rotation = Vector3(final_pitch, 0.0, 0.0)
			_walker.set_look_angles(final_yaw, final_pitch)
			if not _is_photo_mode_active():
				_walker.set_movement_enabled(true)
		_set_prompt(false, "")
		sit_state_changed.emit(false, {})

	if instant or stand_glide_duration <= 0.01:
		finish_stand.call()
		return

	_transitioning = true
	_set_prompt(false, "")
	_glide_tween = create_tween()
	_glide_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_glide_tween.tween_method(
		func(t: float) -> void:
			if _head_pivot != null:
				_head_pivot.global_transform = start_xform.interpolate_with(end_xform, t),
		0.0,
		1.0,
		stand_glide_duration
	)
	_glide_tween.tween_callback(finish_stand)


func _on_photo_mode_changed(active: bool) -> void:
	if not _seated:
		return
	if active:
		# Hide prompt while in Photo Mode (MinimalHUD hides entire HUDRoot too)
		_rmb_dragging = false
		_set_prompt(false, "")
	else:
		# Exiting Photo Mode while still seated: keep walker locked & camera at bench
		if _walker != null:
			_walker.set_movement_enabled(false)
			_walker.activate_walker_camera()
		if _head_pivot != null:
			_head_pivot.top_level = true
			var total_yaw := _base_yaw + _current_yaw_offset
			var cam_basis := Basis(Vector3.UP, total_yaw) * Basis(Vector3.RIGHT, _current_pitch)
			_head_pivot.global_transform = Transform3D(cam_basis, _sit_anchor_eye)
		_set_prompt(true, PROMPT_SEATED)


func _update_proximity() -> void:
	if _walker == null:
		_near_bench = false
		_nearest_spot = {}
		return
	if _bench_spots.is_empty():
		_refresh_bench_spots()

	var p := _walker.global_position
	var best_dist := INF
	var best_spot: Dictionary = {}
	for spot in _bench_spots:
		var sp: Vector3 = spot.get("position", Vector3.ZERO)
		if absf(p.y - sp.y) > 1.25:
			continue
		var d := Vector2(p.x - sp.x, p.z - sp.z).length()
		if d < best_dist:
			best_dist = d
			best_spot = spot

	_near_bench = (best_dist <= sit_trigger_radius) and not best_spot.is_empty()
	_nearest_spot = best_spot if _near_bench else {}


func _refresh_bench_spots() -> void:
	_bench_spots.clear()
	if is_inside_tree():
		for node in get_tree().get_nodes_in_group("seat_anchors"):
			if node != null and node.has_method("to_spot_dict"):
				var item: Variant = node.call("to_spot_dict")
				if item is Dictionary and item.has("position"):
					_bench_spots.append(item as Dictionary)

	if _bench_spots.is_empty() and _long_corridor != null and _long_corridor.has_method("get_bench_spots"):
		var raw: Variant = _long_corridor.call("get_bench_spots")
		if raw is Array:
			for item in raw:
				if item is Dictionary and item.has("position"):
					_bench_spots.append({
						"id": String(item.get("id", "bench")),
						"position": item["position"],
						"facing_yaw": float(item.get("facing_yaw", 0.34)),
						"seat_height": float(item.get("seat_height", 0.6575)),
						"look_target": item.get("look_target", Vector3(185.0, 16.0, -320.0)),
						"camera_orbit_local": item.get("camera_orbit_local", Vector3(-1.82, 0.34, 1.32)),
						"label": String(item.get("label", "长廊美人靠")),
						"prompt": String(item.get("prompt", PROMPT_SIT)),
						"is_pavilion": bool(item.get("is_pavilion", false)),
					})

	# Graceful fallback lakeside benches centered inside real 美人靠 bays along +X corridor
	if _bench_spots.is_empty():
		_bench_spots = [
			{
				"id": "corridor_front",
				"position": Vector3(1.86, 0.0, -14.0),
				"facing_yaw": 0.34,
				"seat_height": 0.6575,
				"look_target": Vector3(185.0, 16.0, -320.0),
				"camera_orbit_local": Vector3(-1.82, 0.34, 1.32),
				"label": "长廊东段 · 美人靠",
				"prompt": PROMPT_SIT,
				"is_pavilion": false,
			},
			{
				"id": "corridor_willow",
				"position": Vector3(1.86, 0.0, -34.0),
				"facing_yaw": 0.34,
				"seat_height": 0.6575,
				"look_target": Vector3(185.0, 16.0, -320.0),
				"camera_orbit_local": Vector3(-1.82, 0.34, 1.32),
				"label": "长廊中段 · 赏柳美人靠",
				"prompt": PROMPT_SIT,
				"is_pavilion": false,
			},
			{
				"id": "corridor_lakeside",
				"position": Vector3(1.86, 0.0, -46.0),
				"facing_yaw": 0.34,
				"seat_height": 0.6575,
				"look_target": Vector3(185.0, 16.0, -320.0),
				"camera_orbit_local": Vector3(-1.82, 0.34, 1.32),
				"label": "长廊临湖 · 望阁美人靠",
				"prompt": PROMPT_SIT,
				"is_pavilion": false,
			},
		]


func _auto_wire_and_load_spots() -> void:
	if _walker == null:
		if not walker_path.is_empty():
			_walker = get_node_or_null(walker_path) as WalkerController
		if _walker == null:
			_walker = get_tree().get_first_node_in_group("player_walker") as WalkerController
	if _walker != null and _head_pivot == null:
		_head_pivot = _walker.get_node_or_null("HeadPivot") as Node3D

	if _long_corridor == null and not long_corridor_path.is_empty():
		_long_corridor = get_node_or_null(long_corridor_path)
	if _long_corridor == null:
		var root := get_tree().current_scene
		if root != null:
			_long_corridor = root.get_node_or_null("LongCorridor")

	if _atmosphere == null:
		if not atmosphere_path.is_empty():
			_atmosphere = get_node_or_null(atmosphere_path) as AtmosphereController
		if _atmosphere == null:
			_atmosphere = get_tree().get_first_node_in_group("atmosphere_controller") as AtmosphereController

	if _music_player == null:
		if not music_player_path.is_empty():
			_music_player = get_node_or_null(music_player_path) as AmbientMusicPlayer
		if _music_player == null:
			_music_player = get_tree().get_first_node_in_group("music_player") as AmbientMusicPlayer

	if _photo_mode == null:
		if not photo_mode_path.is_empty():
			_photo_mode = get_node_or_null(photo_mode_path) as PhotoModeController
		if _photo_mode == null:
			_photo_mode = get_tree().get_first_node_in_group("photo_mode") as PhotoModeController
	if _photo_mode != null and not _photo_mode.photo_mode_changed.is_connected(_on_photo_mode_changed):
		_photo_mode.photo_mode_changed.connect(_on_photo_mode_changed)

	_refresh_bench_spots()


func _set_prompt(vis: bool, text: String) -> void:
	if vis == _prompt_visible and text == _prompt_text:
		return
	_prompt_visible = vis
	_prompt_text = text
	bench_prompt_changed.emit(_prompt_visible, _prompt_text)


func _is_photo_mode_active() -> bool:
	return _photo_mode != null and _photo_mode.is_active


func _kill_glide_tween() -> void:
	if _glide_tween != null and _glide_tween.is_valid():
		_glide_tween.kill()
