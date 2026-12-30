class_name BoatRideController
extends Node
## Gentle moored rocking/bobbing + scenic Kunming Lake cruise toggle ([B]) for Qingyanfang Marble Boat.
## Zero keybind conflict: uses KEY_B (free across project; leaves R/E/F/C/G/X/V untouched).

signal cruise_state_changed(is_cruising: bool)

const CRUISE_DURATION := 56.0
const INTERACT_RADIUS := 10.5

var _boat_root: Node3D
var _boarding_steps: Node3D
var _walker: WalkerController
var _hud: MinimalHUD
var _photo_mode: PhotoModeController

var _dock_pos: Vector3
var _dock_yaw: float
var _clock: float = 0.0
var _cruise_t: float = 0.0
var _is_cruising: bool = false
var _player_on_board: bool = false
var _near_prompt_shown: bool = false
var _saved_player_offset: Vector3 = Vector3(3.0, 1.92, -0.4)


func setup(boat_root: Node3D, boarding_steps: Node3D) -> void:
	_boat_root = boat_root
	_boarding_steps = boarding_steps
	if _boat_root != null:
		_dock_pos = _boat_root.position
		_dock_yaw = _boat_root.rotation.y
	set_process(true)
	set_process_unhandled_input(true)
	call_deferred("_resolve_refs")


func _resolve_refs() -> void:
	var tree := get_tree()
	if tree == null:
		return
	_walker = tree.get_first_node_in_group("player_walker") as WalkerController
	_hud = tree.get_first_node_in_group("minimal_hud") as MinimalHUD
	if _walker != null:
		_photo_mode = _walker.get_node_or_null("PhotoModeController") as PhotoModeController


func is_cruising() -> bool:
	return _is_cruising


func is_player_on_board() -> bool:
	return _player_on_board


func set_cruising(enable: bool, teleport_player_off: bool = true) -> void:
	if _boat_root == null or enable == _is_cruising:
		return
	_is_cruising = enable
	if _is_cruising:
		_cruise_t = 0.0
		_player_on_board = true
		if _boarding_steps != null:
			_boarding_steps.visible = false
			_set_colliders_disabled(_boarding_steps, true)
		if _walker != null:
			_walker.velocity = Vector3.ZERO
			_walker.global_position = _boat_root.to_global(_saved_player_offset)
		if _hud != null:
			_hud.show_corner_toast("石舫启航 · [B] 靠岸返航", Color(1.0, 0.88, 0.62), 2.4)
	else:
		_player_on_board = false
		_boat_root.position = _dock_pos
		_boat_root.rotation = Vector3(0.0, _dock_yaw, 0.0)
		if _boarding_steps != null:
			_boarding_steps.visible = true
			_set_colliders_disabled(_boarding_steps, false)
		if _walker != null and teleport_player_off:
			_walker.velocity = Vector3.ZERO
			_walker.global_position = Vector3(-22.2, 0.05, -70.6)
		if _hud != null:
			_hud.show_corner_toast("石舫已靠岸", Color(0.88, 0.94, 1.0), 1.4)
	cruise_state_changed.emit(_is_cruising)


func _unhandled_input(event: InputEvent) -> void:
	if _boat_root == null:
		return
	if _photo_mode != null and _photo_mode.is_active:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var k := event as InputEventKey
		if k.keycode == KEY_B or k.physical_keycode == KEY_B:
			if _is_cruising:
				set_cruising(false)
				get_viewport().set_input_as_handled()
			elif _is_player_near_dock():
				set_cruising(true)
				get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _boat_root == null:
		return
	if _walker == null or not is_instance_valid(_walker):
		_resolve_refs()
	_clock += delta

	# Gentle waterline rocking (even while moored — subtle alive motion on Kunming Lake!)
	var bob := sin(_clock * 0.85) * 0.032
	var roll := sin(_clock * 0.62) * deg_to_rad(0.75)
	var pitch := cos(_clock * 0.48) * deg_to_rad(0.42)

	if _is_cruising:
		_cruise_t = fmod(_cruise_t + delta / CRUISE_DURATION, 1.0)
		var ang := _cruise_t * TAU
		# Smooth scenic oval gliding across open Kunming Lake facing Longevity Hill & 17-Arch Bridge
		var p_now := _cruise_pos(ang)
		var p_next := _cruise_pos(ang + 0.015)
		var dir := (p_next - p_now).normalized()
		var yaw := atan2(dir.x, dir.z)
		_boat_root.position = Vector3(p_now.x, _dock_pos.y + bob * 1.4, p_now.z)
		_boat_root.rotation = Vector3(pitch * 1.3, yaw, roll * 1.3)
		if _walker != null and _player_on_board:
			_walker.global_position = _boat_root.to_global(_saved_player_offset)
	else:
		_boat_root.position = Vector3(_dock_pos.x, _dock_pos.y + bob, _dock_pos.z)
		_boat_root.rotation = Vector3(pitch, _dock_yaw, roll)
		var near := _is_player_near_dock()
		if near and not _near_prompt_shown and _hud != null and (_photo_mode == null or not _photo_mode.is_active):
			_hud.show_corner_toast("[B] 乘石舫游昆明湖", Color(1.0, 0.90, 0.68), 2.2)
		_near_prompt_shown = near


func _cruise_pos(ang: float) -> Vector3:
	# Start & end smoothly at _dock_pos (-22, -1.2, -78.4)
	var cx := _dock_pos.x + 56.0
	var cz := _dock_pos.z - 52.0
	var s := 1.0 - cos(ang)
	var tx := lerpf(_dock_pos.x, cx + sin(ang) * 48.0, clampf(s * 0.65, 0.0, 1.0))
	var tz := lerpf(_dock_pos.z, cz + cos(ang) * 44.0, clampf(s * 0.65, 0.0, 1.0))
	return Vector3(tx, _dock_pos.y, tz)


func _is_player_near_dock() -> bool:
	if _walker == null or _boat_root == null:
		return false
	if _walker.player_state == WalkerController.PlayerState.SIT:
		return false
	var wp := _walker.global_position
	var dock_pt := Vector3(-22.2, 0.0, -72.0)
	return wp.distance_to(dock_pt) <= INTERACT_RADIUS


func _set_colliders_disabled(node: Node, disabled: bool) -> void:
	for c in node.get_children():
		if c is CollisionShape3D:
			(c as CollisionShape3D).disabled = disabled
		_set_colliders_disabled(c, disabled)
