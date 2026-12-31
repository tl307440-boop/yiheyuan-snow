class_name LolitaMotion
extends SkeletonModifier3D
## Runtime animation blend tree, secondary spring physics (twin-tails, 8-way skirt,
## bonnet ribbons), breath mist, and snow-step puffs for LolitaPlayer.glb.

const EXTRAS_GLB_PATH := "res://assets/animations/lolita_extras.glb"
const SKIRT_DIRS := {
	"Skirt_F": Vector2(0.0, -1.0),
	"Skirt_FL": Vector2(-0.7071, -0.7071),
	"Skirt_L": Vector2(-1.0, 0.0),
	"Skirt_BL": Vector2(-0.7071, 0.7071),
	"Skirt_B": Vector2(0.0, 1.0),
	"Skirt_BR": Vector2(0.7071, 0.7071),
	"Skirt_R": Vector2(1.0, 0.0),
	"Skirt_FR": Vector2(0.7071, -0.7071),
}

var walker: CharacterBody3D
var sky: AtmosphereController
var rig: Skeleton3D
var tree: AnimationTree
var anim_player: AnimationPlayer

var ids: Dictionary = {}
var rest_axes: Dictionary = {}
var spring_angles: Dictionary = {}
var spring_rates: Dictionary = {}

var speed: float = 0.0
var blend_speed: float = 0.0
var elapsed: float = 0.0
var idle_age: float = 0.0
var sitting: float = 0.0
var sheltered: bool = true
var exposure: float = 0.15
var last_yaw: float = 0.0
var turn_rate: float = 0.0
var wind_local: Vector3 = Vector3.ZERO
var accel_local: Vector3 = Vector3.ZERO
var _prev_vel: Vector3 = Vector3.ZERO

var _mouth_bone_id: int = -1
var _mouth_local_offset: Vector3 = Vector3(0.0, 0.048, -0.125)
var _mouth_local_dir: Vector3 = Vector3(0.0, 0.12, -1.0)
var breath: GPUParticles3D
var step_puff: GPUParticles3D

var _look_cooldown: float = 2.0
var _look_active: bool = false
var _manual_look_queued: bool = false

var motion_state: String = "walk"
var _prev_motion_state: String = "walk"
var _has_extras_skate: bool = false
var _has_extras_sit: bool = false
var _skate_weight: float = 0.0
var _skate_speed: float = 0.0
var _skate_speed_norm: float = 0.0
var _skate_lean: float = 0.0
var _skate_brake: float = 0.0
var _skate_air: bool = false
var _skate_air_blend: float = 0.0
var _skate_slip: float = 0.0
var _skate_ang_vel: float = 0.0
var _skate_vel_y: float = 0.0
var _skate_grind: bool = false
var _skate_grind_blend: float = 0.0
var _skate_grab: float = 0.0
var _skate_grab_blend: float = 0.0
var _skate_grab_kind: String = ""
var _skate_crouch_charge: float = 0.0
var _skate_press_pitch: float = 0.0
var _skate_stumble: float = 0.0
var _skate_revert: float = 0.0
var _skate_trick_name: String = ""
var _skate_trick_u: float = 0.0
var _sit_look_cooldown: float = 4.5
var _seat_plane_active: bool = false
var _seat_plane_y: float = 0.6575
var _seat_plane_margin: float = 0.032
var _playback: AnimationNodeStateMachinePlayback


func setup(body: CharacterBody3D, player: AnimationPlayer) -> void:
	walker = body
	anim_player = player
	rig = get_skeleton()
	if rig == null or anim_player == null:
		return

	ids.clear()
	rest_axes.clear()
	for i in rig.get_bone_count():
		var bname := rig.get_bone_name(i)
		ids[bname] = i
		rest_axes[bname] = rig.get_bone_global_rest(i).basis.orthonormalized().get_rotation_quaternion()

	var head_id := _find_bone_by_suffix("head")
	if head_id >= 0:
		_mouth_bone_id = head_id
		var head_rest := rig.get_bone_global_rest(head_id)
		var mouth_char := head_rest.origin + Vector3(0.0, 0.048, -0.125)
		_mouth_local_offset = head_rest.affine_inverse() * mouth_char
		_mouth_local_dir = (head_rest.basis.orthonormalized().inverse() * Vector3(0.0, 0.10, -1.0)).normalized()

	sky = get_tree().get_first_node_in_group("atmosphere_controller") as AtmosphereController
	last_yaw = rig.global_rotation.y

	_load_extras_library()
	_configure_loop_modes()
	_setup_tree(anim_player)
	_make_breath()
	_make_step_puff()

	if walker != null and walker.has_signal("step_taken"):
		if not walker.step_taken.is_connected(_on_step_taken):
			walker.step_taken.connect(_on_step_taken)


func set_seat_collider(active: bool, plane_y_world: float, margin: float = 0.032) -> void:
	_seat_plane_active = active
	_seat_plane_y = plane_y_world
	_seat_plane_margin = maxf(margin, 0.015)


func set_motion_state(state_name: String, skate_data: Dictionary = {}) -> void:
	motion_state = state_name
	if not skate_data.is_empty():
		_skate_speed = float(skate_data.get("speed", 0.0))
		_skate_speed_norm = float(skate_data.get("speed_norm", clampf(_skate_speed / 5.5, 0.0, 1.0)))
		_skate_lean = float(skate_data.get("carve", skate_data.get("lean", 0.0)))
		_skate_brake = 1.0 if bool(skate_data.get("braking", false)) else 0.0
		_skate_air = bool(skate_data.get("air", false))
		_skate_slip = float(skate_data.get("slip", 0.0))
		_skate_ang_vel = float(skate_data.get("ang_vel", 0.0))
		_skate_vel_y = float(skate_data.get("vy", 0.0))
		_skate_grind = bool(skate_data.get("grind", false))
		_skate_grab = clampf(float(skate_data.get("grab", 0.0)), 0.0, 1.0)
		_skate_grab_kind = String(skate_data.get("grab_kind", ""))
		_skate_crouch_charge = clampf(float(skate_data.get("crouch_charge", 0.0)), 0.0, 1.0)
		_skate_press_pitch = float(skate_data.get("press_pitch", 0.0))
		_skate_stumble = clampf(float(skate_data.get("stumble", 0.0)), 0.0, 1.0)
		_skate_revert = clampf(float(skate_data.get("revert", 0.0)), 0.0, 1.0)
		_skate_trick_name = String(skate_data.get("trick", ""))
		_skate_trick_u = clampf(float(skate_data.get("trick_u", 0.0)), 0.0, 1.0)
	elif state_name != "skate":
		_skate_grind = false
		_skate_grab = 0.0
		_skate_grab_kind = ""
		_skate_crouch_charge = 0.0
		_skate_press_pitch = 0.0
		_skate_stumble = 0.0
		_skate_revert = 0.0
		_skate_trick_name = ""
		_skate_trick_u = 0.0


func trigger_skate_action(action_name: String) -> void:
	if tree == null or not _has_extras_skate:
		return
	match action_name:
		"mount":
			tree.set("parameters/Skate/MountOneShot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
		"abort_mount":
			tree.set("parameters/Skate/MountOneShot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)
		"push":
			tree.set("parameters/Skate/PushOneShot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
		"abort_push":
			tree.set("parameters/Skate/PushOneShot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)
		"land":
			tree.set("parameters/Skate/LandOneShot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
		"ollie":
			tree.set("parameters/Skate/OllieOneShot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
		"double_jump":
			tree.set("parameters/Skate/DoubleJumpOneShot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
		"dismount":
			tree.set("parameters/Skate/DismountOneShot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


func set_particles_frozen(frozen: bool) -> void:
	var spd := 0.0 if frozen else 1.0
	if breath != null and is_instance_valid(breath):
		breath.speed_scale = spd
	if step_puff != null and is_instance_valid(step_puff):
		step_puff.speed_scale = spd


func trigger_sit_enter() -> void:
	if tree == null or not _has_extras_sit:
		return
	_sit_look_cooldown = 4.2
	tree.set("parameters/Sit/SitExitOneShot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)
	tree.set("parameters/Sit/SitEnterOneShot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


func trigger_sit_exit() -> void:
	if tree == null or not _has_extras_sit:
		return
	tree.set("parameters/Sit/SitEnterOneShot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)
	tree.set("parameters/Sit/SitLookOneShot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)
	tree.set("parameters/Sit/SitExitOneShot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


func has_extras_library() -> bool:
	return _has_extras_skate and _has_extras_sit


func trigger_look_around() -> void:
	if tree == null or speed > 0.25:
		return
	if motion_state == "sit" and _has_extras_sit and anim_player != null and anim_player.has_animation("Look_Around"):
		tree.set("parameters/Sit/SitLookOneShot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
		return
	if sitting > 0.1 or motion_state != "walk":
		return
	_manual_look_queued = true


func set_first_person_hidden(first_person: bool) -> void:
	if breath != null and is_instance_valid(breath):
		breath.layers = 2 if first_person else 1


func get_secondary_bone_names() -> Array[String]:
	var out: Array[String] = []
	for key in ids.keys():
		var s := String(key)
		if s.begins_with("Hair_") or s.begins_with("Skirt_") or s.begins_with("Ribbon_"):
			out.append(s)
	out.sort()
	return out


func update_motion(dt: float, planar_speed: float, seated_weight: float) -> void:
	if tree == null or rig == null or dt <= 0.0:
		return

	elapsed += dt
	speed = planar_speed
	sitting = seated_weight
	_look_cooldown = maxf(0.0, _look_cooldown - dt)
	_skate_weight = lerpf(_skate_weight, 1.0 if motion_state == "skate" else 0.0, 1.0 - exp(-10.0 * dt))
	if _lantern_gesture_t >= 0.0:
		if sitting < 0.2:
			_lantern_gesture_t = -1.0
		else:
			_lantern_gesture_t += dt
			if _lantern_gesture_t >= LANTERN_GESTURE_DUR:
				_lantern_gesture_t = -1.0

	var target_state := motion_state
	if target_state == "skate" and not _has_extras_skate:
		target_state = "walk"
	elif target_state == "sit" and not _has_extras_sit:
		target_state = "walk"

	if _playback != null and target_state != _prev_motion_state:
		var sm_name := "Walk"
		if target_state == "skate":
			sm_name = "Skate"
		elif target_state == "sit":
			sm_name = "Sit"
		_playback.travel(sm_name)
		_prev_motion_state = target_state

	var is_moving := speed > 0.18 and sitting < 0.1 and motion_state == "walk"
	idle_age = 0.0 if is_moving or sitting > 0.1 or motion_state != "walk" else (idle_age + dt)
	blend_speed = lerpf(blend_speed, 0.0 if sitting > 0.1 or motion_state != "walk" else speed, 1.0 - exp(-9.5 * dt))

	tree.set("parameters/Walk/Gait/blend_position", clampf(blend_speed, 0.0, 3.5))
	var time_scale := 1.0
	if blend_speed > 0.25 and blend_speed < 2.2:
		time_scale = clampf(blend_speed / 1.25, 0.78, 1.28)
	elif blend_speed >= 2.2:
		time_scale = clampf(blend_speed / 3.4, 0.85, 1.22)
	tree.set("parameters/Walk/GaitScale/scale", time_scale)

	_look_active = bool(tree.get("parameters/Walk/LookOneShot/active"))
	if is_moving or sitting > 0.1 or motion_state != "walk":
		if _look_active:
			tree.set("parameters/Walk/LookOneShot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)
		_manual_look_queued = false
	elif _manual_look_queued or (idle_age > 7.5 and _look_cooldown <= 0.0 and not _look_active):
		if anim_player != null and anim_player.has_animation("Look_Around"):
			tree.set("parameters/Walk/LookOneShot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
			_look_cooldown = 16.0
		_manual_look_queued = false

	if _has_extras_skate:
		var carve_pos := clampf(_skate_lean, -1.0, 1.0)
		var spd_pos := clampf(maxf(_skate_speed_norm, _skate_crouch_charge * 0.92), 0.0, 1.0)
		_skate_air_blend = lerpf(_skate_air_blend, 1.0 if (_skate_air and motion_state == "skate") else 0.0, 1.0 - exp(-12.0 * dt))
		_skate_grind_blend = lerpf(_skate_grind_blend, 1.0 if (_skate_grind and motion_state == "skate") else 0.0, 1.0 - exp(-15.0 * dt))
		_skate_grab_blend = lerpf(_skate_grab_blend, _skate_grab if motion_state == "skate" else 0.0, 1.0 - exp(-16.0 * dt))
		tree.set("parameters/Skate/GroundSpace/blend_position", Vector2(carve_pos, spd_pos))
		tree.set("parameters/Skate/BrakeBlend/blend_amount", clampf(_skate_brake, 0.0, 1.0))
		tree.set("parameters/Skate/AirBlend/blend_amount", clampf(_skate_air_blend, 0.0, 1.0))
		tree.set("parameters/Skate/GrindBlend/blend_amount", clampf(_skate_grind_blend, 0.0, 1.0))
		tree.set("parameters/Skate/GrabBlend/blend_amount", clampf(_skate_grab_blend, 0.0, 1.0))

	if _has_extras_sit:
		if motion_state == "sit" and sitting > 0.75:
			_sit_look_cooldown = maxf(0.0, _sit_look_cooldown - dt)
			var sit_look_active := bool(tree.get("parameters/Sit/SitLookOneShot/active"))
			if _sit_look_cooldown <= 0.0 and not sit_look_active and anim_player != null and anim_player.has_animation("Look_Around"):
				tree.set("parameters/Sit/SitLookOneShot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
				_sit_look_cooldown = 11.5

	tree.advance(dt)

	var yaw := rig.global_rotation.y
	turn_rate = lerpf(turn_rate, clampf(angle_difference(last_yaw, yaw) / dt, -5.0, 5.0), 1.0 - exp(-9.0 * dt))
	last_yaw = yaw

	var inside := bool(walker.get("is_sheltered")) if walker != null else false
	sheltered = inside
	exposure = lerpf(exposure, 0.14 if inside else 1.0, 1.0 - exp(-3.5 * dt))
	var wind: Vector3 = sky.lake_wind if sky != null else Vector3(0.45, 0.0, 0.18)
	var cur_vel: Vector3 = walker.velocity if walker != null else Vector3.ZERO
	var raw_accel := (cur_vel - _prev_vel) / maxf(dt, 0.005)
	_prev_vel = cur_vel
	var inv_basis := rig.global_basis.orthonormalized().inverse()
	var drag_mul := 0.44 if motion_state == "skate" else 0.28
	wind_local = inv_basis * (wind * exposure - cur_vel * drag_mul)
	accel_local = (inv_basis * raw_accel).limit_length(12.0)

	_update_springs(dt)

	if breath != null:
		var mist := breath.process_material as ParticleProcessMaterial
		if mist != null:
			mist.gravity = Vector3.UP * 0.15 + wind * exposure * 0.30
			if _mouth_bone_id >= 0:
				var h_pose := rig.get_bone_global_pose(_mouth_bone_id)
				var breath_dir := (h_pose.basis * _mouth_local_dir).normalized()
				mist.direction = breath_dir
		var cycle := 2.3 if (speed > 2.2 or motion_state == "skate") else (2.6 if sitting >= 0.2 else 3.0)
		breath.emitting = rig.is_visible_in_tree() and fmod(elapsed, cycle) < 1.25


func _load_extras_library() -> void:
	_has_extras_skate = false
	_has_extras_sit = false
	if anim_player == null or rig == null:
		return

	var extras_root: Node = null
	var abs_glb := ProjectSettings.globalize_path(EXTRAS_GLB_PATH)
	if FileAccess.file_exists(abs_glb):
		var gltf := GLTFDocument.new()
		var state := GLTFState.new()
		if gltf.append_from_file(abs_glb, state) == OK:
			extras_root = gltf.generate_scene(state)
	if extras_root == null and ResourceLoader.exists(EXTRAS_GLB_PATH):
		var packed := ResourceLoader.load(EXTRAS_GLB_PATH) as PackedScene
		if packed != null:
			extras_root = packed.instantiate()

	if extras_root == null:
		return

	var extras_ap: AnimationPlayer = null
	var stack: Array[Node] = [extras_root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is AnimationPlayer:
			extras_ap = n as AnimationPlayer
			break
		for child in n.get_children():
			stack.append(child)

	if extras_ap == null:
		extras_root.queue_free()
		return

	var anim_root := anim_player.get_node_or_null(anim_player.root_node)
	if anim_root == null:
		anim_root = anim_player.get_parent()
	var skel_rel := String(anim_root.get_path_to(rig))

	var lib := AnimationLibrary.new()
	for anim_key in extras_ap.get_animation_list():
		var raw_name := String(anim_key)
		var orig := extras_ap.get_animation(raw_name)
		if orig == null:
			continue
		var short_name := raw_name.get_slice("/", 1) if raw_name.contains("/") else raw_name
		var dup := orig.duplicate(true) as Animation
		for t in range(dup.get_track_count() - 1, -1, -1):
			var tp := String(dup.track_get_path(t))
			var colon_idx := tp.find(":")
			var sub := tp.substr(colon_idx + 1) if colon_idx >= 0 else ""
			var suffix := sub.to_lower().replace("mixamorig:", "").replace("mixamorig_", "")
			var resolved := _find_bone_name_by_suffix(suffix)
			if resolved.is_empty() and not sub.is_empty() and ids.has(sub):
				resolved = sub
			if resolved.is_empty():
				dup.remove_track(t)
			else:
				dup.track_set_path(t, NodePath("%s:%s" % [skel_rel, resolved]))
		lib.add_animation(short_name, dup)

	if anim_player.has_animation_library("extras"):
		anim_player.remove_animation_library("extras")
	if not lib.get_animation_list().is_empty():
		anim_player.add_animation_library("extras", lib)
		_has_extras_skate = anim_player.has_animation("extras/Skate_Idle") and anim_player.has_animation("extras/Skate_Stand") and anim_player.has_animation("extras/Skate_Tuck") and anim_player.has_animation("extras/Skate_Push") and anim_player.has_animation("extras/Skate_Brake")
		_has_extras_sit = anim_player.has_animation("extras/Sit_Idle") and anim_player.has_animation("extras/Sit_Enter")

	extras_root.free()


func _configure_loop_modes() -> void:
	for anim_name in anim_player.get_animation_list():
		var anim := anim_player.get_animation(anim_name)
		if anim == null:
			continue
		var low := String(anim_name).to_lower()
		if low.contains("look") or low.ends_with("mount") or low.ends_with("push") or low.ends_with("land") or low.ends_with("ollie") or low.contains("doublejump") or low.ends_with("enter") or low.ends_with("exit"):
			anim.loop_mode = Animation.LOOP_NONE
		else:
			anim.loop_mode = Animation.LOOP_LINEAR


func _setup_tree(player: AnimationPlayer) -> void:
	player.stop()

	var sm := AnimationNodeStateMachine.new()

	# 1. Walk state (exact original BlendSpace1D + GaitScale + LookOneShot)
	var walk_bt := AnimationNodeBlendTree.new()
	var space := AnimationNodeBlendSpace1D.new()
	space.min_space = 0.0
	space.max_space = 3.5
	space.sync = false

	var idle_name := _resolve_anim_name(["Idle", "idle"])
	var walk_name := _resolve_anim_name(["Walk", "walk"])
	var run_name := _resolve_anim_name(["Run", "run"])
	var look_name := _resolve_anim_name(["Look_Around", "look_around", "Look"])

	for pair in [[idle_name, 0.0], [walk_name, 1.2], [run_name, 3.5]]:
		if String(pair[0]).is_empty():
			continue
		var clip := AnimationNodeAnimation.new()
		clip.animation = String(pair[0])
		space.add_blend_point(clip, float(pair[1]), -1, String(pair[0]))

	var time_scale := AnimationNodeTimeScale.new()
	var look_anim := AnimationNodeAnimation.new()
	look_anim.animation = look_name if not look_name.is_empty() else idle_name

	var oneshot := AnimationNodeOneShot.new()
	oneshot.fadein_time = 0.35
	oneshot.fadeout_time = 0.45
	oneshot.autorestart = false
	oneshot.mix_mode = AnimationNodeOneShot.MIX_MODE_BLEND

	walk_bt.add_node("Gait", space, Vector2(-420, 40))
	walk_bt.add_node("GaitScale", time_scale, Vector2(-180, 40))
	walk_bt.add_node("LookAnim", look_anim, Vector2(-180, 220))
	walk_bt.add_node("LookOneShot", oneshot, Vector2(60, 80))

	walk_bt.connect_node("GaitScale", 0, "Gait")
	walk_bt.connect_node("LookOneShot", 0, "GaitScale")
	walk_bt.connect_node("LookOneShot", 1, "LookAnim")
	walk_bt.connect_node("output", 0, "LookOneShot")
	sm.add_node("Walk", walk_bt, Vector2(0, 0))

	# 2. Skate state (GroundSpace 2D [Carve x Speed] -> BrakeBlend -> AirBlend -> Push/Land/Ollie/Mount/Dismount OneShots)
	if _has_extras_skate:
		var skate_bt := AnimationNodeBlendTree.new()
		var ground_space := AnimationNodeBlendSpace2D.new()
		ground_space.min_space = Vector2(-1.0, 0.0)
		ground_space.max_space = Vector2(1.0, 1.0)
		ground_space.sync = true
		ground_space.blend_mode = AnimationNodeBlendSpace2D.BLEND_MODE_INTERPOLATED
		for spec in [
			["extras/Skate_Stand", Vector2(0.0, 0.0), "Stand"],
			["extras/Skate_Idle", Vector2(0.0, 0.48), "Idle"],
			["extras/Skate_Tuck", Vector2(0.0, 1.0), "Tuck"],
			["extras/Skate_Lean_L", Vector2(-1.0, 0.48), "LeanL_Mid"],
			["extras/Skate_Lean_L", Vector2(-0.85, 1.0), "LeanL_Fast"],
			["extras/Skate_Lean_R", Vector2(1.0, 0.48), "LeanR_Mid"],
			["extras/Skate_Lean_R", Vector2(0.85, 1.0), "LeanR_Fast"],
		]:
			var ga := AnimationNodeAnimation.new()
			ga.animation = String(spec[0])
			ground_space.add_blend_point(ga, spec[1], -1, String(spec[2]))

		var brake_anim := AnimationNodeAnimation.new()
		brake_anim.animation = "extras/Skate_Brake"
		var brake_blend := AnimationNodeBlend2.new()
		brake_blend.sync = false

		var air_name := _resolve_anim_name(["extras/Skate_Air_Float", "extras/Skate_Idle"])
		var air_anim := AnimationNodeAnimation.new()
		air_anim.animation = air_name
		var air_blend := AnimationNodeBlend2.new()
		air_blend.sync = false

		var grind_anim := AnimationNodeAnimation.new()
		grind_anim.animation = _resolve_anim_name(["extras/Skate_Grind_Balance", "extras/Skate_Idle"])
		var grind_blend := AnimationNodeBlend2.new()
		grind_blend.sync = false

		var grab_anim := AnimationNodeAnimation.new()
		grab_anim.animation = _resolve_anim_name(["extras/Skate_Grab_Indy", "extras/Skate_Air_Float", "extras/Skate_Idle"])
		var grab_blend := AnimationNodeBlend2.new()
		grab_blend.sync = false

		var push_anim := AnimationNodeAnimation.new()
		push_anim.animation = "extras/Skate_Push"
		var push_os := AnimationNodeOneShot.new()
		push_os.fadein_time = 0.12
		push_os.fadeout_time = 0.20
		push_os.autorestart = false
		push_os.mix_mode = AnimationNodeOneShot.MIX_MODE_BLEND

		var land_anim := AnimationNodeAnimation.new()
		land_anim.animation = _resolve_anim_name(["extras/Skate_Land", "extras/Skate_Idle"])
		var land_os := AnimationNodeOneShot.new()
		land_os.fadein_time = 0.06
		land_os.fadeout_time = 0.18
		land_os.autorestart = false
		land_os.mix_mode = AnimationNodeOneShot.MIX_MODE_BLEND

		var ollie_anim := AnimationNodeAnimation.new()
		ollie_anim.animation = _resolve_anim_name(["extras/Skate_Ollie", "extras/Skate_Air_Float", "extras/Skate_Idle"])
		var ollie_os := AnimationNodeOneShot.new()
		ollie_os.fadein_time = 0.06
		ollie_os.fadeout_time = 0.16
		ollie_os.autorestart = false
		ollie_os.mix_mode = AnimationNodeOneShot.MIX_MODE_BLEND

		var djump_anim := AnimationNodeAnimation.new()
		djump_anim.animation = _resolve_anim_name(["extras/Skate_DoubleJump", "extras/Skate_Ollie", "extras/Skate_Air_Float"])
		var djump_os := AnimationNodeOneShot.new()
		djump_os.fadein_time = 0.05
		djump_os.fadeout_time = 0.16
		djump_os.autorestart = false
		djump_os.mix_mode = AnimationNodeOneShot.MIX_MODE_BLEND

		var mount_anim := AnimationNodeAnimation.new()
		mount_anim.animation = "extras/Skate_Mount"
		var mount_os := AnimationNodeOneShot.new()
		mount_os.fadein_time = 0.08
		mount_os.fadeout_time = 0.16
		mount_os.autorestart = false
		mount_os.mix_mode = AnimationNodeOneShot.MIX_MODE_BLEND

		var dismount_anim := AnimationNodeAnimation.new()
		dismount_anim.animation = "extras/Skate_Dismount"
		var dismount_os := AnimationNodeOneShot.new()
		dismount_os.fadein_time = 0.10
		dismount_os.fadeout_time = 0.14
		dismount_os.autorestart = false
		dismount_os.mix_mode = AnimationNodeOneShot.MIX_MODE_BLEND

		skate_bt.add_node("GroundSpace", ground_space, Vector2(-1060, 0))
		skate_bt.add_node("PushAnim", push_anim, Vector2(-1060, 180))
		skate_bt.add_node("PushOneShot", push_os, Vector2(-840, 20))
		skate_bt.add_node("BrakeAnim", brake_anim, Vector2(-840, 200))
		skate_bt.add_node("BrakeBlend", brake_blend, Vector2(-640, 40))
		skate_bt.add_node("AirAnim", air_anim, Vector2(-640, 220))
		skate_bt.add_node("AirBlend", air_blend, Vector2(-440, 50))
		skate_bt.add_node("GrindAnim", grind_anim, Vector2(-440, 230))
		skate_bt.add_node("GrindBlend", grind_blend, Vector2(-240, 55))
		skate_bt.add_node("GrabAnim", grab_anim, Vector2(-240, 235))
		skate_bt.add_node("GrabBlend", grab_blend, Vector2(-40, 60))
		skate_bt.add_node("LandAnim", land_anim, Vector2(-40, 240))
		skate_bt.add_node("LandOneShot", land_os, Vector2(140, 65))
		skate_bt.add_node("OllieAnim", ollie_anim, Vector2(140, 245))
		skate_bt.add_node("OllieOneShot", ollie_os, Vector2(320, 75))
		skate_bt.add_node("DoubleJumpAnim", djump_anim, Vector2(320, 250))
		skate_bt.add_node("DoubleJumpOneShot", djump_os, Vector2(500, 80))
		skate_bt.add_node("MountAnim", mount_anim, Vector2(500, 255))
		skate_bt.add_node("MountOneShot", mount_os, Vector2(680, 90))
		skate_bt.add_node("DismountAnim", dismount_anim, Vector2(680, 265))
		skate_bt.add_node("DismountOneShot", dismount_os, Vector2(860, 100))

		skate_bt.connect_node("PushOneShot", 0, "GroundSpace")
		skate_bt.connect_node("PushOneShot", 1, "PushAnim")
		skate_bt.connect_node("BrakeBlend", 0, "PushOneShot")
		skate_bt.connect_node("BrakeBlend", 1, "BrakeAnim")
		skate_bt.connect_node("AirBlend", 0, "BrakeBlend")
		skate_bt.connect_node("AirBlend", 1, "AirAnim")
		skate_bt.connect_node("GrindBlend", 0, "AirBlend")
		skate_bt.connect_node("GrindBlend", 1, "GrindAnim")
		skate_bt.connect_node("LandOneShot", 0, "GrindBlend")
		skate_bt.connect_node("LandOneShot", 1, "LandAnim")
		skate_bt.connect_node("OllieOneShot", 0, "LandOneShot")
		skate_bt.connect_node("OllieOneShot", 1, "OllieAnim")
		skate_bt.connect_node("DoubleJumpOneShot", 0, "OllieOneShot")
		skate_bt.connect_node("DoubleJumpOneShot", 1, "DoubleJumpAnim")
		skate_bt.connect_node("GrabBlend", 0, "DoubleJumpOneShot")
		skate_bt.connect_node("GrabBlend", 1, "GrabAnim")
		skate_bt.connect_node("MountOneShot", 0, "GrabBlend")
		skate_bt.connect_node("MountOneShot", 1, "MountAnim")
		skate_bt.connect_node("DismountOneShot", 0, "MountOneShot")
		skate_bt.connect_node("DismountOneShot", 1, "DismountAnim")
		skate_bt.connect_node("output", 0, "DismountOneShot")

		sm.add_node("Skate", skate_bt, Vector2(280, -110))
		_add_sm_xfade(sm, "Walk", "Skate", 0.18)
		_add_sm_xfade(sm, "Skate", "Walk", 0.22)

	# 3. Sit state (SitIdle + SitEnter/SitExit OneShots + Upper-body filtered scenic LookOneShot)
	if _has_extras_sit:
		var sit_bt := AnimationNodeBlendTree.new()
		var sit_idle := AnimationNodeAnimation.new()
		sit_idle.animation = "extras/Sit_Idle"

		var sit_enter := AnimationNodeAnimation.new()
		sit_enter.animation = "extras/Sit_Enter"
		var enter_os := AnimationNodeOneShot.new()
		enter_os.fadein_time = 0.12
		enter_os.fadeout_time = 0.22
		enter_os.autorestart = false
		enter_os.mix_mode = AnimationNodeOneShot.MIX_MODE_BLEND

		var sit_exit := AnimationNodeAnimation.new()
		sit_exit.animation = "extras/Sit_Exit"
		var exit_os := AnimationNodeOneShot.new()
		exit_os.fadein_time = 0.14
		exit_os.fadeout_time = 0.18
		exit_os.autorestart = false
		exit_os.mix_mode = AnimationNodeOneShot.MIX_MODE_BLEND

		var sit_look_anim := AnimationNodeAnimation.new()
		sit_look_anim.animation = look_name if not look_name.is_empty() else "extras/Sit_Idle"
		var sit_look_os := AnimationNodeOneShot.new()
		sit_look_os.fadein_time = 0.45
		sit_look_os.fadeout_time = 0.55
		sit_look_os.autorestart = false
		sit_look_os.mix_mode = AnimationNodeOneShot.MIX_MODE_BLEND
		sit_look_os.filter_enabled = true
		var anim_root := anim_player.get_node_or_null(anim_player.root_node)
		if anim_root == null:
			anim_root = anim_player.get_parent()
		var skel_rel := String(anim_root.get_path_to(rig))
		for upper_suffix in ["spine1", "spine2", "neck", "head"]:
			var bname := _find_bone_name_by_suffix(upper_suffix)
			if not bname.is_empty():
				sit_look_os.set_filter_path(NodePath("%s:%s" % [skel_rel, bname]), true)

		sit_bt.add_node("SitIdle", sit_idle, Vector2(-460, 40))
		sit_bt.add_node("SitEnterAnim", sit_enter, Vector2(-460, 210))
		sit_bt.add_node("SitEnterOneShot", enter_os, Vector2(-240, 60))
		sit_bt.add_node("SitExitAnim", sit_exit, Vector2(-240, 230))
		sit_bt.add_node("SitExitOneShot", exit_os, Vector2(-20, 80))
		sit_bt.add_node("SitLookAnim", sit_look_anim, Vector2(-20, 250))
		sit_bt.add_node("SitLookOneShot", sit_look_os, Vector2(200, 100))

		sit_bt.connect_node("SitEnterOneShot", 0, "SitIdle")
		sit_bt.connect_node("SitEnterOneShot", 1, "SitEnterAnim")
		sit_bt.connect_node("SitExitOneShot", 0, "SitEnterOneShot")
		sit_bt.connect_node("SitExitOneShot", 1, "SitExitAnim")
		sit_bt.connect_node("SitLookOneShot", 0, "SitExitOneShot")
		sit_bt.connect_node("SitLookOneShot", 1, "SitLookAnim")
		sit_bt.connect_node("output", 0, "SitLookOneShot")

		sm.add_node("Sit", sit_bt, Vector2(280, 130))
		_add_sm_xfade(sm, "Walk", "Sit", 0.24)
		_add_sm_xfade(sm, "Sit", "Walk", 0.28)
		if _has_extras_skate:
			_add_sm_xfade(sm, "Skate", "Sit", 0.25)
			_add_sm_xfade(sm, "Sit", "Skate", 0.25)

	tree = AnimationTree.new()
	tree.name = "LolitaGait"
	tree.tree_root = sm
	tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	player.get_parent().add_child(tree)
	tree.anim_player = tree.get_path_to(player)
	tree.active = true
	_playback = tree.get("parameters/playback") as AnimationNodeStateMachinePlayback
	if _playback != null:
		_playback.start("Walk")
	_prev_motion_state = "walk"
	tree.set("parameters/Walk/Gait/blend_position", 0.0)
	tree.set("parameters/Walk/GaitScale/scale", 1.0)
	tree.advance(0.0)


func _add_sm_xfade(sm: AnimationNodeStateMachine, from_state: String, to_state: String, xfade_sec: float) -> void:
	var tr := AnimationNodeStateMachineTransition.new()
	tr.xfade_time = xfade_sec
	tr.switch_mode = AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE
	sm.add_transition(from_state, to_state, tr)


func _resolve_anim_name(candidates: Array[String]) -> String:
	for c in candidates:
		if anim_player.has_animation(c):
			return c
	for anim_name in anim_player.get_animation_list():
		var low := String(anim_name).to_lower()
		for c in candidates:
			if low.contains(c.to_lower()):
				return String(anim_name)
	var all_list := anim_player.get_animation_list()
	return String(all_list[0]) if not all_list.is_empty() else ""


func _find_bone_id(candidates: Array[String]) -> int:
	for c in candidates:
		if ids.has(c):
			return int(ids[c])
		var norm_c := c.to_lower().replace(":", "_")
		for k in ids.keys():
			if String(k).to_lower().replace(":", "_") == norm_c:
				return int(ids[k])
	return -1


func _find_bone_by_suffix(suffix: String) -> int:
	var target := suffix.to_lower().replace(":", "_")
	for k in ids.keys():
		var low := String(k).to_lower().replace("mixamorig:", "").replace("mixamorig_", "")
		if low == target:
			return int(ids[k])
	return -1


func _find_bone_name_by_suffix(suffix: String) -> String:
	var target := suffix.to_lower().replace(":", "_")
	for k in ids.keys():
		var low := String(k).to_lower().replace("mixamorig:", "").replace("mixamorig_", "")
		if low == target:
			return String(k)
	return ""


func _update_springs(dt: float) -> void:
	var sit_w := clampf(sitting, 0.0, 1.0)
	var skate_w := clampf(_skate_weight, 0.0, 1.0) * (1.0 - sit_w)
	var skate_spd_ratio := clampf(_skate_speed / 5.5, 0.0, 1.35) * skate_w
	var run_ratio := clampf(blend_speed / 3.5, 0.0, 1.0) * (1.0 - sit_w) * (1.0 - skate_w)
	var dyn_ratio := maxf(run_ratio, skate_spd_ratio)

	var flutter := sin(elapsed * 3.3) * 0.10 + sin(elapsed * 5.2) * 0.05
	var stride_wave := sin(elapsed * (7.5 + dyn_ratio * 6.5)) * (0.04 + dyn_ratio * 0.09)

	# Forward motion / lake wind + 3D vel.y airflow + centrifugal turn sway drive secondary springs
	var air_w := (1.0 if _skate_air else 0.0) * skate_w
	var press_w := clampf(absf(_skate_press_pitch) / 0.25, 0.0, 1.0) * skate_w
	var crouch_w := clampf(maxf(_skate_speed_norm * 0.85, _skate_brake) + air_w * 0.65 + _skate_crouch_charge * 0.35 + _skate_stumble * 0.45 + press_w * 0.28, 0.0, 1.0) * skate_w
	var up_airflow := clampf(-_skate_vel_y * 0.055, -0.06, 0.24) * skate_w
	var centrifugal_x := clampf(_skate_ang_vel * 0.11, -0.24, 0.24) * skate_w

	var drag_boost := 1.0 + 0.55 * skate_w
	var spin_sway := sin(_skate_trick_u * TAU) * 0.24 if (_skate_trick_name == "spin_360" and _skate_air) else 0.0
	var trail_back := clampf((wind_local.z * 0.16 * drag_boost + dyn_ratio * 0.28 + up_airflow * 0.35 - accel_local.z * 0.022) * (1.0 - 0.55 * sit_w), -0.18, 0.58)
	var side_sway := clampf(wind_local.x * 0.16 * drag_boost + turn_rate * 0.10 + centrifugal_x + spin_sway - _skate_lean * 0.10 * skate_w - accel_local.x * 0.02, -0.52, 0.52)

	# Analytical body spheres (head/cheeks/shoulders/chest) keep twin-tails & ribbons out of face and fur cape
	var body_spheres := _build_upper_body_spheres()
	for side in ["L", "R"]:
		var s := -1.0 if side == "L" else 1.0
		var flare := 0.08 + dyn_ratio * 0.10 + up_airflow * 0.55 + flutter * 0.05 * s
		var hair_back := trail_back
		var h1_push := _solve_hair_sphere_clearance("Hair_%s_01" % side, s, body_spheres, 0.16)
		var h2_push := _solve_hair_sphere_clearance("Hair_%s_02" % side, s, body_spheres, 0.22)
		var h3_push := _solve_hair_sphere_clearance("Hair_%s_03" % side, s, body_spheres, 0.24)
		var rib_push := _solve_hair_sphere_clearance("Ribbon_%s_01" % side, s, body_spheres, 0.14)

		var fl_1 := flare + maxf(h1_push.x, h2_push.x * 0.45)
		var bk_1 := hair_back + maxf(h1_push.y, h2_push.y * 0.35)
		var fl_2 := flare * 1.12 + h2_push.x
		var bk_2 := hair_back * 1.20 + h2_push.y
		var fl_3 := flare * 1.20 + h3_push.x
		var bk_3 := hair_back * 1.32 + h3_push.y

		_spring("Hair_%s_01" % side, Vector3(-bk_1 * 0.65, side_sway * 0.35, s * fl_1 + side_sway * 0.45), 9.5, dt, 0.72)
		_spring("Hair_%s_02" % side, Vector3(-bk_2 * 0.85 + stride_wave * 0.35, side_sway * 0.45, s * fl_2 + side_sway * 0.55), 7.2, dt, 0.72)
		_spring("Hair_%s_03" % side, Vector3(-bk_3 * 0.98 + stride_wave * 0.55, side_sway * 0.50, s * fl_3 + side_sway * 0.65), 5.6, dt, 0.72)
		_spring("Ribbon_%s_01" % side, Vector3(-(hair_back + rib_push.y) * 0.55 + flutter * 0.06, 0.0, s * (0.07 + up_airflow * 0.45 + rib_push.x) + side_sway * 0.35), 11.0, dt, 0.72)

	# Analytical leg capsules + Seat Plane Half-Space prevent knee poke-through & bench plank penetration
	var leg_capsules := _build_leg_capsules()
	var base_flare := 0.03 + run_ratio * 0.13 + absf(stride_wave) * 0.45 + skate_w * (0.08 + skate_spd_ratio * 0.10) + up_airflow * 0.45
	var char_inv_basis := rig.global_basis.orthonormalized().inverse()
	for bname in SKIRT_DIRS.keys():
		if not ids.has(bname):
			continue
		var dir2: Vector2 = SKIRT_DIRS[bname]
		var wind_push := (dir2.x * (wind_local.x + centrifugal_x * 1.4) + dir2.y * wind_local.z) * (0.08 + 0.06 * skate_w)
		var back_billow := maxf(0.0, dir2.y) * (run_ratio * 0.12 + skate_spd_ratio * 0.06)
		var phase_ripple := sin(elapsed * (6.8 + dyn_ratio * 5.0) + atan2(dir2.x, dir2.y) * 2.0) * (0.025 + dyn_ratio * 0.055)
		var front_crouch_guard := crouch_w * (0.14 if dir2.y < -0.35 else (0.07 if absf(dir2.x) > 0.55 else 0.0))
		var grab_guard := _skate_grab_blend * (0.34 if dir2.y < -0.25 else (0.22 if absf(dir2.x) > 0.45 else 0.08))
		var press_guard := press_w * (0.14 if absf(dir2.y) > 0.30 else 0.08)
		var stumble_guard := _skate_stumble * (0.20 if dir2.y < -0.25 else 0.12)
		var min_flare := (0.05 if skate_w > 0.2 else -0.03) + front_crouch_guard * 0.65 + grab_guard * 0.80 + press_guard * 0.70 + stumble_guard * 0.75
		var flare := clampf(base_flare + back_billow + wind_push + phase_ripple + front_crouch_guard + grab_guard + press_guard + stumble_guard, min_flare, 0.72 if (_skate_grab_blend > 0.1 or _skate_stumble > 0.1) else 0.42)

		if sit_w > 0.01:
			var sit_flare := 0.34
			if dir2.y > 0.5:
				sit_flare = 0.85
			elif dir2.y < -0.5:
				sit_flare = 0.32
			elif absf(dir2.x) > 0.5:
				sit_flare = 0.68
			flare = lerpf(flare, sit_flare + sin(elapsed * 1.8) * 0.010, sit_w)

		# 1. Thigh / Calf capsule collision resolution in skeleton space
		var cap_push := _solve_skirt_leg_clearance(bname, dir2, flare, leg_capsules)
		flare += cap_push

		# 2. Seated plank half-space hard constraint for rear & side petals (y >= seat_plane + margin)
		var hard_sit_floor := 0.0
		if sit_w > 0.05 and _seat_plane_active and dir2.y >= -0.45:
			var bone_idx: int = int(ids[bname])
			var root_w: Vector3 = (rig.global_transform * rig.get_bone_global_pose(bone_idx).origin)
			var target_y := _seat_plane_y + _seat_plane_margin
			var hem_len := 0.34
			var up_dir := char_inv_basis * Vector3.UP
			var avail := clampf((root_w.y - target_y) / maxf(hem_len * absf(up_dir.y), 0.12), -0.22, 1.0)
			var theta_req := acos(avail)
			var flare_req := maxf(0.0, theta_req - 0.42)
			var side_blend := smoothstep(-0.65, -0.05, dir2.y)
			var max_petal_flare := 1.22 if dir2.y > 0.25 else 1.08
			var min_req := minf(flare_req * side_blend * sit_w, max_petal_flare)
			flare = maxf(flare, min_req)
			hard_sit_floor = min_req * 0.96 if sit_w > 0.55 else 0.0

		flare = clampf(flare, min_flare, 1.24)
		var target_euler := Vector3(-dir2.y * flare, 0.0, dir2.x * flare)
		_spring(bname, target_euler, 13.5 if sit_w > 0.2 else 10.5, dt, 1.25)

		if hard_sit_floor > 0.05:
			var cur_a: Vector3 = spring_angles.get(bname, Vector3.ZERO)
			var cur_mag := Vector2(cur_a.z, -cur_a.x).length()
			if cur_mag < hard_sit_floor:
				spring_angles[bname] = Vector3(-dir2.y * hard_sit_floor, 0.0, dir2.x * hard_sit_floor)


func _build_upper_body_spheres() -> Array:
	var out: Array = []
	if rig == null:
		return out
	var h_id := _find_bone_by_suffix("head")
	if h_id >= 0:
		var hx := rig.get_bone_global_pose(h_id)
		out.append([hx * Vector3(0.0, 0.055, -0.015), 0.132])
		out.append([hx * Vector3(0.0, 0.010, -0.045), 0.112])
	var sp2_id := _find_bone_by_suffix("spine2")
	if sp2_id >= 0:
		var sx := rig.get_bone_global_pose(sp2_id)
		out.append([sx * Vector3(0.0, 0.04, 0.01), 0.152])
	for arm_s in ["leftarm", "rightarm"]:
		var a_id := _find_bone_by_suffix(arm_s)
		if a_id >= 0:
			var ax := rig.get_bone_global_pose(a_id)
			out.append([ax.origin + Vector3(0.0, -0.02, 0.0), 0.136])
	return out


func _build_leg_capsules() -> Array:
	var out: Array = []
	if rig == null:
		return out
	for side in ["left", "right"]:
		var u_id := _find_bone_by_suffix(side + "upleg")
		var l_id := _find_bone_by_suffix(side + "leg")
		var f_id := _find_bone_by_suffix(side + "foot")
		if u_id >= 0 and l_id >= 0:
			var ua := rig.get_bone_global_pose(u_id).origin
			var lb := rig.get_bone_global_pose(l_id).origin
			out.append([ua, lb, 0.092])
			if f_id >= 0:
				var fc := rig.get_bone_global_pose(f_id).origin
				out.append([lb, fc, 0.072])
	return out


func _solve_hair_sphere_clearance(bone_key: String, side_sign: float, spheres: Array, seg_len: float) -> Vector2:
	if not ids.has(bone_key) or spheres.is_empty():
		return Vector2.ZERO
	var idx: int = int(ids[bone_key])
	var origin: Vector3 = rig.get_bone_global_pose(idx).origin
	var margin := 0.024
	var add_flare := 0.0
	var add_back := 0.0
	for frac: float in [0.35, 0.85]:
		var p: Vector3 = origin + Vector3(side_sign * 0.03 * frac, -seg_len * frac, 0.03 * frac)
		for sp in spheres:
			var c: Vector3 = sp[0]
			var r: float = float(sp[1]) + margin
			var delta: Vector3 = p - c
			var d: float = delta.length()
			if d < r and d > 0.0001:
				var pen: float = (r - d) / maxf(seg_len * frac, 0.06)
				var dir: Vector3 = delta / d
				add_flare = maxf(add_flare, maxf(0.0, dir.x * side_sign) * pen * 0.95)
				add_back = maxf(add_back, maxf(0.0, dir.z) * pen * 1.10)
	return Vector2(clampf(add_flare, 0.0, 0.42), clampf(add_back, 0.0, 0.48))


func _solve_skirt_leg_clearance(bone_key: String, dir2: Vector2, flare: float, capsules: Array) -> float:
	if not ids.has(bone_key) or capsules.is_empty():
		return 0.0
	var idx: int = int(ids[bone_key])
	var origin: Vector3 = rig.get_bone_global_pose(idx).origin
	var theta := clampf(0.42 + flare, 0.0, 1.48)
	var ray_dir := Vector3(dir2.x * sin(theta), -cos(theta), dir2.y * sin(theta)).normalized()
	var hem_len := 0.34
	var add_flare := 0.0
	for frac: float in [0.55, 0.95]:
		var p: Vector3 = origin + ray_dir * (hem_len * frac)
		for cap in capsules:
			var a: Vector3 = cap[0]
			var b: Vector3 = cap[1]
			var r: float = float(cap[2]) + 0.020
			var ab: Vector3 = b - a
			var len2: float = ab.length_squared()
			var t: float = clampf((p - a).dot(ab) / len2, 0.0, 1.0) if len2 > 0.0001 else 0.0
			var closest: Vector3 = a.lerp(b, t)
			var diff: Vector3 = p - closest
			var d: float = diff.length()
			if d < r:
				var pen: float = r - d
				add_flare = maxf(add_flare, pen / maxf(hem_len * frac, 0.12) * 1.15)
	return clampf(add_flare, 0.0, 0.48)


func _spring(key: String, target: Vector3, frequency: float, dt: float, max_rad: float = 0.45) -> void:
	if not ids.has(key):
		return
	var a: Vector3 = spring_angles.get(key, Vector3.ZERO)
	var v: Vector3 = spring_rates.get(key, Vector3.ZERO)
	var k := frequency * frequency
	v = (v + (target.limit_length(max_rad) - a) * (dt * k)) / (1.0 + 1.32 * frequency * dt + k * dt * dt)
	spring_angles[key] = a + v * dt
	spring_rates[key] = v


func _rotate(key: String, angles: Vector3) -> void:
	if not ids.has(key) or not rest_axes.has(key):
		return
	var axis: Quaternion = rest_axes[key]
	var i: int = ids[key]
	rig.set_bone_pose_rotation(i, (rig.get_bone_pose_rotation(i) * axis.inverse() * Quaternion.from_euler(angles) * axis).normalized())


func _process_modification_with_delta(_delta: float) -> void:
	if rig == null or not rig.is_visible_in_tree():
		return

	# Gentle arm abduction clearance during Walk so sleeves clear the puffy skirt
	var run_ratio := clampf(blend_speed / 3.5, 0.0, 1.0)
	var arm_clear := lerpf(0.18, 0.06, run_ratio) * (1.0 - maxf(sitting, _skate_weight))
	if arm_clear > 0.005:
		var l_arm := _find_bone_name_by_suffix("leftarm")
		var r_arm := _find_bone_name_by_suffix("rightarm")
		if not l_arm.is_empty():
			_rotate(l_arm, Vector3(0.0, 0.0, -arm_clear))
		if not r_arm.is_empty():
			_rotate(r_arm, Vector3(0.0, 0.0, arm_clear))

	# Skate procedural responsiveness: head peeks into carve turn + torso counter-twists during lateral slip
	if _skate_weight > 0.02 and sitting < 0.1:
		var yaw_look := clampf(-_skate_lean * 0.14 + clampf(_skate_ang_vel * 0.045, -0.14, 0.14), -0.26, 0.26) * _skate_weight * (1.0 - _skate_brake * 0.4)
		if absf(yaw_look) > 0.004:
			var neck_b := _find_bone_name_by_suffix("neck")
			var head_b := _find_bone_name_by_suffix("head")
			if not neck_b.is_empty():
				_rotate(neck_b, Vector3(0.0, yaw_look * 0.35, 0.0))
			if not head_b.is_empty():
				_rotate(head_b, Vector3(0.0, yaw_look * 0.65, 0.0))
		var slip_twist := clampf(-_skate_slip * 0.065, -0.16, 0.16) * _skate_weight * (1.0 - _skate_brake)
		if absf(slip_twist) > 0.004:
			var spine_b := _find_bone_name_by_suffix("spine")
			var spine1_b := _find_bone_name_by_suffix("spine1")
			if not spine_b.is_empty():
				_rotate(spine_b, Vector3(0.0, slip_twist * 0.45, 0.0))
			if not spine1_b.is_empty():
				_rotate(spine1_b, Vector3(0.0, slip_twist * 0.55, 0.0))

		if _skate_grind_blend > 0.05:
			var arm_tilt := clampf(_skate_lean, -1.0, 1.0) * 0.18 * _skate_grind_blend
			var l_arm_g := _find_bone_name_by_suffix("leftarm")
			var r_arm_g := _find_bone_name_by_suffix("rightarm")
			if not l_arm_g.is_empty():
				_rotate(l_arm_g, Vector3(0.0, 0.0, arm_tilt))
			if not r_arm_g.is_empty():
				_rotate(r_arm_g, Vector3(0.0, 0.0, -arm_tilt))
			var neck_g := _find_bone_name_by_suffix("neck")
			if not neck_g.is_empty():
				_rotate(neck_g, Vector3(0.0, 0.14 * _skate_grind_blend, 0.0))

		if _skate_trick_name == "spin_360" and _skate_air:
			var spin_env := sin(_skate_trick_u * PI)
			var spine2_s := _find_bone_name_by_suffix("spine2")
			if not spine2_s.is_empty():
				_rotate(spine2_s, Vector3(0.0, spin_env * 0.22, 0.0))
			var l_fore_s := _find_bone_name_by_suffix("leftforearm")
			var r_fore_s := _find_bone_name_by_suffix("rightforearm")
			if not l_fore_s.is_empty():
				_rotate(l_fore_s, Vector3(spin_env * 0.32, 0.0, 0.0))
			if not r_fore_s.is_empty():
				_rotate(r_fore_s, Vector3(spin_env * 0.32, 0.0, 0.0))

		# Upper-body-only poses (zero hip/leg/foot modification to keep boot_sole_y locked on deck)
		if _skate_crouch_charge > 0.02:
			var sp1_c := _find_bone_name_by_suffix("spine1")
			if not sp1_c.is_empty():
				_rotate(sp1_c, Vector3(0.08 * _skate_crouch_charge, 0.0, 0.0))

		if _skate_grab_blend > 0.05 and _skate_air:
			var gb := _skate_grab_blend
			match _skate_grab_kind:
				"melon_grab":
					var sp2_m := _find_bone_name_by_suffix("spine2")
					var la_m := _find_bone_name_by_suffix("leftarm")
					if not sp2_m.is_empty():
						_rotate(sp2_m, Vector3(0.0, -0.18 * gb, 0.0))
					if not la_m.is_empty():
						_rotate(la_m, Vector3(0.20 * gb, 0.0, -0.12 * gb))
				"nose_grab":
					var sp1_n := _find_bone_name_by_suffix("spine1")
					var la_n := _find_bone_name_by_suffix("leftarm")
					var ra_n := _find_bone_name_by_suffix("rightarm")
					if not sp1_n.is_empty():
						_rotate(sp1_n, Vector3(0.16 * gb, 0.0, 0.0))
					if not la_n.is_empty():
						_rotate(la_n, Vector3(0.24 * gb, 0.0, 0.0))
					if not ra_n.is_empty():
						_rotate(ra_n, Vector3(0.0, 0.0, 0.18 * gb))
				"tail_grab":
					var sp1_t := _find_bone_name_by_suffix("spine1")
					var ra_t := _find_bone_name_by_suffix("rightarm")
					var la_t := _find_bone_name_by_suffix("leftarm")
					if not sp1_t.is_empty():
						_rotate(sp1_t, Vector3(-0.14 * gb, 0.0, 0.0))
					if not ra_t.is_empty():
						_rotate(ra_t, Vector3(0.22 * gb, 0.0, 0.0))
					if not la_t.is_empty():
						_rotate(la_t, Vector3(0.0, 0.0, -0.18 * gb))
				_:
					pass # indy_grab uses base Skate_Grab_Indy untouched

		if absf(_skate_press_pitch) > 0.01:
			var pw := clampf(absf(_skate_press_pitch) / 0.25, 0.0, 1.0)
			var sp_p := _find_bone_name_by_suffix("spine")
			var sp1_p := _find_bone_name_by_suffix("spine1")
			var la_p := _find_bone_name_by_suffix("leftarm")
			var ra_p := _find_bone_name_by_suffix("rightarm")
			if not sp_p.is_empty():
				_rotate(sp_p, Vector3(-0.30 * _skate_press_pitch, 0.0, 0.0))
			if not sp1_p.is_empty():
				_rotate(sp1_p, Vector3(-0.25 * _skate_press_pitch, 0.0, 0.0))
			if not la_p.is_empty():
				_rotate(la_p, Vector3(0.0, 0.0, -0.20 * pw))
			if not ra_p.is_empty():
				_rotate(ra_p, Vector3(0.0, 0.0, 0.20 * pw))

		if _skate_stumble > 0.02:
			var st_env := sin(_skate_stumble * PI)
			var sp_st := _find_bone_name_by_suffix("spine")
			var la_st := _find_bone_name_by_suffix("leftarm")
			var ra_st := _find_bone_name_by_suffix("rightarm")
			var hd_st := _find_bone_name_by_suffix("head")
			if not sp_st.is_empty():
				_rotate(sp_st, Vector3(0.18 * st_env, 0.0, 0.0))
			if not la_st.is_empty():
				_rotate(la_st, Vector3(0.0, 0.0, -0.38 * st_env))
			if not ra_st.is_empty():
				_rotate(ra_st, Vector3(0.0, 0.0, 0.38 * st_env))
			if not hd_st.is_empty():
				_rotate(hd_st, Vector3(0.08 * st_env, 0.0, 0.0))

		if _skate_revert > 0.02:
			var sp2_rv := _find_bone_name_by_suffix("spine2")
			if not sp2_rv.is_empty():
				_rotate(sp2_rv, Vector3(0.0, 0.18 * _skate_revert, 0.0))

	# Fallback procedural seated posture ONLY if external Sit_* animation library is missing
	if sitting > 0.005 and not _has_extras_sit:
		_apply_seated_pose(sitting)

	# P2: Natural seated two-hand sky-lantern cradle -> release -> gaze additive gesture
	if sitting > 0.45 and _lantern_gesture_t >= 0.0:
		var u := clampf(_lantern_gesture_t / LANTERN_GESTURE_DUR, 0.0, 1.0)
		var lift_env := smoothstep(0.0, 0.24, u) * (1.0 - smoothstep(0.76, 1.0, u))
		var release_env := smoothstep(0.28, 0.62, u) * (1.0 - smoothstep(0.80, 1.0, u))
		var l_arm_l := _find_bone_name_by_suffix("leftarm")
		var r_arm_l := _find_bone_name_by_suffix("rightarm")
		var l_fore_l := _find_bone_name_by_suffix("leftforearm")
		var r_fore_l := _find_bone_name_by_suffix("rightforearm")
		var neck_l := _find_bone_name_by_suffix("neck")
		var head_l := _find_bone_name_by_suffix("head")
		var arm_pitch := lift_env * 0.68 + release_env * 0.36
		var fore_pitch := lift_env * 0.44 - release_env * 0.18
		if not l_arm_l.is_empty():
			_rotate(l_arm_l, Vector3(arm_pitch, -0.22 * lift_env, 0.0))
		if not r_arm_l.is_empty():
			_rotate(r_arm_l, Vector3(arm_pitch, 0.22 * lift_env, 0.0))
		if not l_fore_l.is_empty():
			_rotate(l_fore_l, Vector3(fore_pitch, -0.28 * lift_env, 0.0))
		if not r_fore_l.is_empty():
			_rotate(r_fore_l, Vector3(fore_pitch, 0.28 * lift_env, 0.0))
		if not neck_l.is_empty():
			_rotate(neck_l, Vector3(release_env * 0.10, 0.0, 0.0))
		if not head_l.is_empty():
			_rotate(head_l, Vector3(release_env * 0.16, 0.0, 0.0))

	for key in spring_angles:
		_rotate(String(key), spring_angles[key])

	if breath != null and breath.emitting and _mouth_bone_id >= 0:
		breath.position = rig.get_bone_global_pose(_mouth_bone_id) * _mouth_local_offset


var _lantern_gesture_t: float = -1.0
const LANTERN_GESTURE_DUR := 2.4


func trigger_lantern_release() -> void:
	_lantern_gesture_t = 0.0


func is_releasing_lantern() -> bool:
	return _lantern_gesture_t >= 0.0


func get_palm_release_world_pos() -> Vector3:
	if rig == null:
		return Vector3.ZERO
	var l_hand := _find_bone_by_suffix("lefthand")
	var r_hand := _find_bone_by_suffix("righthand")
	var fwd := (rig.global_basis * Vector3(0.0, 0.0, -1.0)).normalized()
	if l_hand >= 0 and r_hand >= 0:
		var pl := rig.global_transform * rig.get_bone_global_pose(l_hand).origin
		var pr := rig.global_transform * rig.get_bone_global_pose(r_hand).origin
		return (pl + pr) * 0.5 + Vector3(0.0, 0.18, 0.0) + fwd * 0.26
	return rig.global_position + Vector3(0.0, 1.05, 0.0) + fwd * 0.42


func _apply_seated_pose(w: float) -> void:
	var hips := _find_bone_by_suffix("hips")
	if hips >= 0:
		var pos := rig.get_bone_pose_position(hips)
		rig.set_bone_pose_position(hips, pos + Vector3.DOWN * (0.28 * w))
	for side in ["left", "right"]:
		var thigh := _find_bone_name_by_suffix(side + "upleg")
		var shin := _find_bone_name_by_suffix(side + "leg")
		var foot := _find_bone_name_by_suffix(side + "foot")
		if not thigh.is_empty():
			_rotate(thigh, Vector3(1.38 * w, 0.0, 0.0))
		if not shin.is_empty():
			_rotate(shin, Vector3(-1.45 * w, 0.0, 0.0))
		if not foot.is_empty():
			_rotate(foot, Vector3(-0.15 * w, 0.0, 0.0))


func _make_breath() -> void:
	breath = GPUParticles3D.new()
	breath.name = "LolitaBreath"
	breath.amount = 28
	breath.lifetime = 1.25
	breath.local_coords = false
	breath.emitting = false

	var proc := ParticleProcessMaterial.new()
	proc.direction = Vector3(0.0, 0.12, -1.0)
	proc.spread = 20.0
	proc.initial_velocity_min = 0.18
	proc.initial_velocity_max = 0.36
	proc.gravity = Vector3(0.02, 0.15, 0.0)
	proc.scale_min = 0.65
	proc.scale_max = 1.25

	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.22, 1.0])
	fade.colors = PackedColorArray([Color.TRANSPARENT, Color(0.96, 0.98, 1.0, 0.24), Color(1.0, 1.0, 1.0, 0.0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	proc.color_ramp = ramp
	breath.process_material = proc

	var puff := QuadMesh.new()
	puff.size = Vector2(0.18, 0.18)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.vertex_color_use_as_albedo = true
	var mist := GradientTexture2D.new()
	mist.fill = GradientTexture2D.FILL_RADIAL
	mist.fill_from = Vector2(0.5, 0.5)
	mist.fill_to = Vector2(1.0, 0.5)
	mist.gradient = Gradient.new()
	mist.gradient.colors = PackedColorArray([Color(0.93, 0.97, 1.0, 0.72), Color(1.0, 1.0, 1.0, 0.0)])
	mat.albedo_texture = mist
	puff.material = mat
	breath.draw_pass_1 = puff
	rig.add_child(breath)


func _make_step_puff() -> void:
	step_puff = GPUParticles3D.new()
	step_puff.name = "SnowStepPuff"
	step_puff.top_level = true
	step_puff.amount = 16
	step_puff.lifetime = 0.55
	step_puff.one_shot = true
	step_puff.explosiveness = 0.90
	step_puff.local_coords = false
	step_puff.emitting = false

	var proc := ParticleProcessMaterial.new()
	proc.direction = Vector3(0.0, 0.85, 0.35)
	proc.spread = 58.0
	proc.initial_velocity_min = 0.25
	proc.initial_velocity_max = 0.65
	proc.gravity = Vector3(0.0, -1.8, 0.0)
	proc.scale_min = 0.45
	proc.scale_max = 0.95

	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.18, 1.0])
	fade.colors = PackedColorArray([Color(1.0, 1.0, 1.0, 0.0), Color(0.96, 0.98, 1.0, 0.42), Color(0.96, 0.98, 1.0, 0.0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	proc.color_ramp = ramp
	step_puff.process_material = proc

	var puff := QuadMesh.new()
	puff.size = Vector2(0.11, 0.11)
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
	tex.gradient.colors = PackedColorArray([Color(1.0, 1.0, 1.0, 0.85), Color(1.0, 1.0, 1.0, 0.0)])
	mat.albedo_texture = tex
	puff.material = mat
	step_puff.draw_pass_1 = puff
	rig.add_child(step_puff)


func _on_step_taken(surface_type: String, foot_pos: Vector3, _yaw: float, _is_left: bool) -> void:
	if step_puff == null or surface_type != "snow" or sitting > 0.1:
		return
	step_puff.global_position = foot_pos + Vector3(0.0, 0.03, 0.0)
	step_puff.restart()
	step_puff.emitting = true
