extends SkeletonModifier3D
## Applied after the locomotion tree. Godot restores the unmodified pose each frame.
## Angles are expressed in the character's rest coordinate system, not bone roll.
var walker: CharacterBody3D
var sky: AtmosphereController
var snowman: SnowmanBuilder
var bench: BenchSitController
var rig: Skeleton3D
var tree: AnimationTree
var ids := {}
var rest_axes := {}
var spring_angles := {}
var spring_rates := {}
var speed := 0.0
var elapsed := 0.0
var idle_age := 0.0
var sheltered := true
var exposure := 0.0
var gust_age := 99.0
var glance_age := 99.0
var hat_age := 99.0
var has_greeted := false
var hat_reach := 0.0
var hat_yaw := 0.0
var greeted_close := false
var sitting := 0.0
var stair := 0.0
var last_yaw := 0.0
var turn_rate := 0.0
var wind_local := Vector3.ZERO
var floor_offsets := Vector2.ZERO
var last_pose := {}
var breath: GPUParticles3D
var smoothed_floor := Vector2.ZERO
var seat_song_time := 0.0
var skate_pose := {}
var _mixamo_player: AnimationPlayer
var _mixamo_clip := ""
var _generated_skate_clips := {}
var _src_root: Node3D
var _src_skel: Skeleton3D
var _src_player: AnimationPlayer
var _src_ready := false
var _player_cb_restore := -1
var _skate_stamp_frame := -1
var debug_skip_skate_bones := false
var debug_keep_tree := false
var debug_identity_retarget := false
var _src_idle_basis := {}
var _src_idle_origin := {}
var _dst_idle_basis := {}
var _retarget_cached := false
func setup(body: CharacterBody3D, player: AnimationPlayer) -> void:
	walker = body
	rig = get_skeleton()
	for i in rig.get_bone_count():
		var key := rig.get_bone_name(i)
		ids[key] = i
		rest_axes[key] = rig.get_bone_global_rest(i).basis.orthonormalized().get_rotation_quaternion()
	sky = get_tree().get_first_node_in_group("atmosphere_controller") as AtmosphereController
	if sky:
		sky.lamps_ignited.connect(on_lamps)
	snowman = get_tree().get_first_node_in_group("snowman_builder") as SnowmanBuilder
	if snowman:
		snowman.stage_changed.connect(on_stage)
	bench = get_tree().get_first_node_in_group("bench_sit") as BenchSitController
	last_yaw = rig.global_rotation.y
	_setup_tree(player)
	_register_skate_clips()
	_import_authored_mixamo_clips()
	_make_breath()


func _setup_tree(player: AnimationPlayer) -> void:
	player.stop()
	var space := AnimationNodeBlendSpace1D.new()
	space.min_space = 0.0
	space.max_space = walker.brisk_speed
	space.sync = true
	for pair in [["Idle", 0.0], ["LakeWalk", walker.stroll_speed], ["LakeRun", walker.brisk_speed]]:
		var clip := AnimationNodeAnimation.new()
		clip.animation = pair[0]
		space.add_blend_point(clip, pair[1], -1, pair[0])
	tree = AnimationTree.new()
	tree.name = "WinterGait"
	tree.tree_root = space
	tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	player.get_parent().add_child(tree)
	tree.anim_player = tree.get_path_to(player)
	tree.active = true
	tree.advance(0.0)
	_mixamo_player = player


func on_lamps() -> void:
	if glance_age > 5.0:
		glance_age = 0.0


func on_stage(stage: int, maximum: int) -> void:
	if stage < maximum:
		has_greeted = false
		greeted_close = false
		hat_age = 99.0
	elif _facing_snowman() and speed < .25:
		hat_age = 0.0
		has_greeted = true
		greeted_close = walker.global_position.distance_to(snowman.global_position) < 1.05


func _facing_snowman() -> bool:
	var toward := rig.to_local(snowman.global_position)
	toward.y = 0
	return toward.length() < 2.4 and -toward.normalized().z > .7


func update_motion(dt: float, velocity: float, seated_weight: float) -> void:
	elapsed += dt
	gust_age += dt
	hat_age += dt
	glance_age += dt
	sitting = seated_weight
	speed = velocity
	idle_age = idle_age + dt if speed < .1 else 0.0
	_refresh_skate_pose()
	var skating := bool(skate_pose.get("skating", false))
	# Both captured clips are resampled to one second per two footfalls.
	var gait_speed := 0.0 if skating else speed
	var walk_weight := smoothstep(.03, walker.slow_walk_speed, gait_speed)
	tree.set("parameters/blend_position", maxf(gait_speed, walker.stroll_speed * walk_weight) if not skating else 0.0)
	var rate: float = gait_speed / (2.0 * walker.stride_distance)
	if skating:
		# Keep the authored Idle drape on the performer. Mixamo lives only on the
		# hidden source rig and is retargeted onto body bones after Idle restores.
		# Playing SkateIdle on this AnimationPlayer used to overwrite Idle cloth
		# and shred the long robe into paper shards.
		_try_mixamo_skate_clip()
		if _mixamo_player != null:
			var playing := String(_mixamo_player.current_animation)
			if playing.begins_with("Skate") or playing.begins_with("skate"):
				_mixamo_player.stop()
		tree.active = true
		tree.set("parameters/blend_position", 0.0)
		tree.advance(dt)
		if _player_cb_restore >= 0 and _mixamo_player != null:
			_mixamo_player.callback_mode_process = _player_cb_restore
			_player_cb_restore = -1
		var clip := _mixamo_clip
		var trick := String(skate_pose.get("trick", ""))
		var air := bool(skate_pose.get("air", false))
		var scrub := not trick.is_empty() or air or bool(skate_pose.get("bail", false))
		var u := 0.0
		if scrub:
			if not trick.is_empty():
				var dur := maxf(float(skate_pose.get("trick_dur", 0.48)), 0.08)
				u = clampf(float(skate_pose.get("trick_t", 0.0)) / dur, 0.0, 1.0)
			elif bool(skate_pose.get("bail", false)):
				u = 1.0
			else:
				u = clampf(0.35 + float(skate_pose.get("vy", 0.0)) * -0.04, 0.18, 0.82)
		if _src_ready and not clip.is_empty():
			_drive_source_clip(clip, u, scrub, dt)
	else:
		tree.active = true
		_mixamo_clip = ""
		if _mixamo_player != null:
			if String(_mixamo_player.current_animation).begins_with("Skate"):
				_mixamo_player.stop()
			if _player_cb_restore >= 0:
				_mixamo_player.callback_mode_process = _player_cb_restore
				_player_cb_restore = -1
		tree.advance(dt * (rate if gait_speed > .25 else 1.0))
	var yaw := rig.global_rotation.y
	turn_rate = lerpf(turn_rate, clampf(angle_difference(last_yaw, yaw) / dt, -4, 4), 1.0 - exp(-8.0 * dt))
	last_yaw = yaw
	var p := walker.global_position
	var inside: bool = walker.is_sheltered
	if sheltered and not inside and gust_age > 4.5:
		gust_age = 0.0
	sheltered = inside
	exposure = lerpf(exposure, .12 if inside else 1.0, 1.0 - exp(-3.2 * dt))
	var wind: Vector3 = sky.lake_wind if sky else Vector3(.5, 0, .2)
	wind_local = rig.global_basis.orthonormalized().inverse() * (wind * exposure - walker.velocity * .18)
	if snowman and snowman.is_complete():
		var dist := p.distance_to(snowman.global_position)
		if dist > 3.4:
			has_greeted = false
			greeted_close = false
		var nearby := _facing_snowman() and speed < .28
		if nearby and idle_age > .35 and (not has_greeted or (dist < 1.05 and not greeted_close and hat_age > 4.7)):
			on_stage(snowman.get_stage(), snowman.MAX_STAGE)
		var local_target := rig.to_local(snowman.global_position)
		hat_yaw = lerpf(hat_yaw, clampf(atan2(-local_target.x, -local_target.z), -.6, .6) if nearby else 0.0, 1.0 - exp(-6 * dt))
		hat_reach = lerpf(hat_reach, 1.0 - smoothstep(.88, 1.26, dist) if nearby else 0.0, 1.0 - exp(-8.0 * dt))
	if not bench:
		bench = get_tree().get_first_node_in_group("bench_sit") as BenchSitController
	if bench and sitting > .0:
		seat_song_time = bench.listening_time()
	var ramp := false
	if rig.is_visible_in_tree() and sitting < .05 and not skating:
		for i in 2:
			var foot_id: int = ids["foot_l" if i == 0 else "foot_r"]
			var foot_pose := rig.get_bone_global_pose(foot_id)
			var ankle := rig.global_transform * foot_pose.origin
			var toe := ankle
			if i == 1:
				var shoe_tip := rig.get_bone_global_rest(foot_id).affine_inverse() * Vector3(.038, .055, -.16)
				toe = rig.global_transform * (foot_pose * shoe_tip)
			ankle.y = p.y
			var ray := PhysicsRayQueryParameters3D.create(ankle + Vector3.UP * .40, ankle - Vector3.UP * .46, 1, [walker.get_rid()])
			var hit := walker.get_world_3d().direct_space_state.intersect_ray(ray)
			var offset := 0.0
			if not hit.is_empty() and hit.normal.y > .55:
				offset = hit.position.y - p.y
				if hit.collider.has_meta("stair_treads"):
					var treads: Array = hit.collider.get_meta("stair_treads")
					var tread_height := -INF
					for tread: Vector2 in treads:
						if absf(ankle.z - tread.x) <= .211 or absf(toe.z - tread.x) <= .211:
							tread_height = maxf(tread_height, tread.y)
					if is_finite(tread_height):
						offset = tread_height - p.y
						ramp = true
			floor_offsets[i] = clampf(offset, -.27, .27)
	else:
		floor_offsets = Vector2.ZERO
	smoothed_floor = smoothed_floor.lerp(floor_offsets, 1.0 - exp(-24.0 * dt))
	stair = lerpf(stair, 1.0 if ramp or absf(floor_offsets.x - floor_offsets.y) > .08 else 0.0, 1.0 - exp(-7.0 * dt))
	_update_springs(dt)
	# SkeletonModifier3D can miss a frame after the player is advanced manually.
	# Stamp the skate bones here so Idle never leaves the rider in a walk pose.
	if skating and not debug_skip_skate_bones:
		if _src_ready and not _mixamo_clip.is_empty():
			_apply_source_skate_pose()
			_overlay_skate_clip()
		elif _mixamo_clip.is_empty():
			_apply_skate_bones()
		else:
			_overlay_skate_clip()
		_finish_skate_cloth()
		_apply_skate_springs()
		_skate_stamp_frame = Engine.get_process_frames()
	elif skating:
		_skate_stamp_frame = Engine.get_process_frames()
	var mist := breath.process_material as ParticleProcessMaterial
	mist.gravity = Vector3.UP * .17 + wind * exposure * .34
	breath.emitting = rig.is_visible_in_tree() and fmod(elapsed, 4.6) < .62 and speed < 2.7


func _update_springs(dt: float) -> void:
	var flutter := sin(elapsed * 3.1) * .12 + sin(elapsed * 4.6) * .06
	var breeze := wind_local.x + flutter * exposure - turn_rate * .20
	var lift := clampf(wind_local.z, -.8, 1.0)
	var skating := bool(skate_pose.get("skating", false))
	var cloth_mul := 0.38 if skating else 1.0
	_spring("locks", Vector3(-lift * .13, breeze * .22, breeze * .15) * cloth_mul, 9.0, dt)
	_spring("locks_tip", Vector3(-lift * .16, breeze * .28, breeze * .19) * cloth_mul, 5.5, dt)
	_spring("train", Vector3(-lift * .09, breeze * .13, breeze * .10) * cloth_mul, 5.0, dt)
	for side in ["l", "r"]:
		var sign_x := -1.0 if side == "l" else 1.0
		_spring("silk_" + side, Vector3(-lift * .13, breeze * .11, breeze * .20) * cloth_mul, 7.0, dt)
		_spring("ribbon_" + side, Vector3(-lift * .18 + flutter * sign_x * .23, breeze * .21, breeze * .22) * cloth_mul, 4.8, dt)
		_spring("hem_" + side, Vector3(-lift * .10, breeze * .12, breeze * .08) * cloth_mul, 6.0, dt)


func _apply_skate_springs() -> void:
	# Hair may drift a little. Cloth / ribbon springs used to fan the silk cards
	# into horizontal shards as soon as the rider mounted the board.
	for key in spring_angles:
		var bone := String(key)
		if bone.begins_with("hem") or bone.begins_with("ribbon") or bone.begins_with("silk") or bone == "train" or bone.begins_with("locks"):
			continue
		_rotate(bone, spring_angles[key] * 0.08)


func _spring(key: String, target: Vector3, frequency: float, dt: float) -> void:
	var a: Vector3 = spring_angles.get(key, Vector3.ZERO)
	var v: Vector3 = spring_rates.get(key, Vector3.ZERO)
	# Implicit damped spring. Stable even on a long frame after loading a photo.
	var k := frequency * frequency
	v = (v + (target.limit_length(.43) - a) * (dt * k)) / (1.0 + 1.24 * frequency * dt + k * dt * dt)
	spring_angles[key] = a + v * dt
	spring_rates[key] = v


func _rotate(key: String, angles: Vector3) -> void:
	var axis: Quaternion = rest_axes[key]
	var i: int = ids[key]
	rig.set_bone_pose_rotation(i, (rig.get_bone_pose_rotation(i) * axis.inverse() * Quaternion.from_euler(angles) * axis).normalized())


func _pulse(t: float, up: float, hold: float, end: float) -> float:
	return smoothstep(0, up, t) * (1.0 - smoothstep(hold, end, t))


func _refresh_skate_pose() -> void:
	skate_pose = {}
	if walker == null:
		return
	var skate := walker.get_node_or_null("SkateStateModule")
	if skate != null and skate.has_method("get_pose_state"):
		skate_pose = skate.call("get_pose_state")


func _try_mixamo_skate_clip() -> void:
	if _mixamo_player == null:
		return
	var wanted := _mixamo_clip_for_pose()
	if wanted.is_empty():
		_mixamo_clip = ""
		return
	_mixamo_clip = wanted


func _mixamo_clip_for_pose() -> String:
	if _mixamo_player == null:
		return ""
	var aliases: Array[String] = []
	if bool(skate_pose.get("bail", false)):
		aliases = ["SkateBail", "skate_bail", "Falling"]
	elif bool(skate_pose.get("grind", false)):
		aliases = ["SkateGrind", "skate_grind", "Grind"]
	elif String(skate_pose.get("trick", "")) == "kickflip":
		aliases = ["SkateKickflip", "skate_kickflip", "Kickflip"]
	elif String(skate_pose.get("trick", "")).begins_with("grab_spin"):
		aliases = ["SkateGrab", "skate_grab", "Grab"]
	elif String(skate_pose.get("trick", "")) == "shuvit":
		aliases = ["SkateShuvit", "skate_shuvit", "Shuvit"]
	elif bool(skate_pose.get("air", false)):
		aliases = ["SkateOllie", "skate_ollie", "Ollie"]
	else:
		aliases = ["SkateIdle", "skate_idle", "Skate"]
	# Authored Mixamo files win. Generated bone clips still drive the rider until
	# a real Mixamo/FBX drop-in is imported into assets/animations/mixamo.
	if _src_player != null:
		for clip in aliases:
			if _src_player.has_animation(clip):
				return clip
	for clip in aliases:
		if _mixamo_player.has_animation(clip) and not _generated_skate_clips.has(clip):
			return clip
	for clip in aliases:
		if _mixamo_player.has_animation(clip):
			return clip
	return ""


func _overlay_skate_clip() -> void:
	# Mixamo owns crouch / trick timing. Overlay keeps a readable skate stance,
	# lean, hem lift and foot plant without wiping authored trick bones.
	var lean := float(skate_pose.get("lean", 0.0))
	var trick := String(skate_pose.get("trick", ""))
	var air := bool(skate_pose.get("air", false))
	var grind := bool(skate_pose.get("grind", false))
	var bail := bool(skate_pose.get("bail", false))
	var trick_on := not trick.is_empty()
	# Authored Mixamo already owns crouch, arms and trick timing. Re-applying a
	# second stance on top of that crumpled the robe into a ball.
	var source_driven := _src_ready and not _mixamo_clip.is_empty()
	if not source_driven:
		_rotate("spine", Vector3(0.10 if not trick_on else 0.04, lean * 0.16, -lean * 0.08))
		_rotate("chest", Vector3(0.05, lean * 0.08, -lean * 0.05))
		if not bail and not trick_on:
			for side in ["l", "r"]:
				var left: bool = side == "l"
				var s := -1.0 if left else 1.0
				var arm_z := s * (0.58 + absf(lean) * 0.10 + (0.16 if grind else 0.0) + (0.10 if air else 0.0))
				var arm_x := 0.26 + (0.18 if grind else 0.0)
				_rotate("upper_arm_" + side, Vector3(arm_x, 0.0, arm_z))
				_rotate("lower_arm_" + side, Vector3(0.28, -s * 0.10, 0.0))
				_rotate("thigh_" + side, Vector3(0.34, s * 0.06, 0.0))
				_rotate("shin_" + side, Vector3(-0.52, 0.0, 0.0))
			if ids.has("hips"):
				var hips: int = ids.hips
				rig.set_bone_pose_position(hips, rig.get_bone_pose_position(hips) + Vector3.UP * -0.07)
	else:
		# Mixamo already owns crouch, arms and trick timing. A second stance
		# overlay folded the long-robe cards over the deck and hid the boots.
		_rotate("spine", Vector3(0.04 if not trick_on else 0.02, lean * 0.08, -lean * 0.04))
		_rotate("chest", Vector3(0.02, lean * 0.04, -lean * 0.02))
	# Keep authored Idle cloth. Hem lift is done in the intact-mesh shader so
	# silk cards stay connected and the deck stays readable.
	_restore_cloth_from_idle()
	_gather_skate_hem()
	_lift_trick_feet_from_source()
	if not source_driven:
		_overlay_trick_pose()
	elif trick_on or air or grind:
		_overlay_trick_pose_light()
	_restore_cloth_from_idle()
	_gather_skate_hem()
	_plant_skate_feet()


func _overlay_trick_pose_light() -> void:
	# Mixamo owns the trick. Keep a small readable accent so the lead boot and
	# arms stay visible on the long-robe rig without exploding silk cards.
	var trick := String(skate_pose.get("trick", ""))
	var grind := bool(skate_pose.get("grind", false))
	var air := bool(skate_pose.get("air", false))
	var dur := maxf(float(skate_pose.get("trick_dur", 0.82)), 0.08)
	var u := clampf(float(skate_pose.get("trick_t", 0.0)) / dur, 0.0, 1.0)
	var peak := sin(u * PI)
	if grind:
		_rotate("spine", Vector3(0.04, 0.06, 0.02))
		_rotate("upper_arm_l", Vector3(0.04, 0.0, -0.10))
		_rotate("upper_arm_r", Vector3(0.04, 0.0, 0.10))
	if air and trick.is_empty():
		_rotate("spine", Vector3(0.08, 0.0, 0.0))
		_rotate("upper_arm_l", Vector3(0.10, 0.0, -0.22))
		_rotate("upper_arm_r", Vector3(0.10, 0.0, 0.22))
		_rotate("thigh_l", Vector3(0.16, -0.04, 0.0))
		_rotate("thigh_r", Vector3(0.16, 0.04, 0.0))
		_rotate("shin_l", Vector3(-0.22, 0.0, 0.0))
		_rotate("shin_r", Vector3(-0.22, 0.0, 0.0))
	if trick == "kickflip":
		var lead := _kickflip_lead_side()
		var trail := "r" if lead == "l" else "l"
		var lead_s := -1.0 if lead == "l" else 1.0
		_rotate("spine", Vector3(0.18 + 0.08 * peak, 0.06 * lead_s, 0.12 * peak * lead_s))
		_rotate("chest", Vector3(0.08, 0.0, 0.08 * peak * lead_s))
		_rotate("upper_arm_l", Vector3(0.30, 0.0, -0.78 * peak - 0.22))
		_rotate("upper_arm_r", Vector3(0.30, 0.0, 0.78 * peak + 0.22))
		_rotate("lower_arm_l", Vector3(0.24, 0.0, 0.0))
		_rotate("lower_arm_r", Vector3(0.24, 0.0, 0.0))
		_rotate("thigh_" + lead, Vector3(0.58 + 0.34 * peak, -0.14 * lead_s, -0.22 * peak * lead_s))
		_rotate("shin_" + lead, Vector3(-0.74 - 0.30 * peak, 0.0, 0.0))
		_rotate("foot_" + lead, Vector3(0.48 + 0.22 * peak, -0.20 * peak * lead_s, 0.0))
		_rotate("thigh_" + trail, Vector3(0.22 + 0.10 * peak, 0.06 * lead_s, 0.0))
		_rotate("shin_" + trail, Vector3(-0.28 - 0.10 * peak, 0.0, 0.0))
		_rotate("hips", Vector3(0.08, 0.0, 0.08 * peak * lead_s))
	elif trick == "shuvit":
		_rotate("hips", Vector3(0.04, 0.16 * peak, 0.0))
		_rotate("upper_arm_l", Vector3(0.08, 0.0, -0.18))
		_rotate("upper_arm_r", Vector3(0.08, 0.0, 0.18))
	elif trick.begins_with("grab_spin"):
		var grab_l := trick.ends_with("_l")
		_rotate("upper_arm_" + ("l" if grab_l else "r"), Vector3(0.28 * peak, 0.0, 0.0))
		_rotate("lower_arm_" + ("l" if grab_l else "r"), Vector3(0.16 * peak, 0.0, 0.0))
		_rotate("spine", Vector3(0.06, (-0.12 if grab_l else 0.12) * peak, 0.0))


func _overlay_trick_pose() -> void:
	# Mixamo skate files drive timing, but the imported kickflip barely lifts a foot.
	# A readable overlay keeps crouch, arm flare and the flick visible on the performer.
	var trick := String(skate_pose.get("trick", ""))
	var air := bool(skate_pose.get("air", false))
	var grind := bool(skate_pose.get("grind", false))
	var dur := maxf(float(skate_pose.get("trick_dur", 0.82)), 0.08)
	var u := clampf(float(skate_pose.get("trick_t", 0.0)) / dur, 0.0, 1.0)
	var peak := sin(u * PI)
	if grind:
		_rotate("spine", Vector3(0.08, 0.10, 0.04))
		_rotate("upper_arm_l", Vector3(0.10, 0.0, -0.22))
		_rotate("upper_arm_r", Vector3(0.10, 0.0, 0.22))
		_rotate("thigh_l", Vector3(0.08, -0.04, 0.0))
		_rotate("thigh_r", Vector3(0.08, 0.04, 0.0))
	if air and trick.is_empty():
		_rotate("upper_arm_l", Vector3(0.05, 0.0, -0.12))
		_rotate("upper_arm_r", Vector3(0.05, 0.0, 0.12))
	if trick == "kickflip":
		var src_w := 0.78 if _src_ready else 1.0
		_rotate("spine", Vector3(0.16 * src_w + 0.08, 0.0, 0.16 * peak))
		_rotate("upper_arm_l", Vector3(0.22 * src_w + 0.10, 0.0, -0.42 * src_w - 0.12))
		_rotate("upper_arm_r", Vector3(0.22 * src_w + 0.10, 0.0, 0.42 * src_w + 0.12))
		_rotate("lower_arm_l", Vector3(0.18 * src_w + 0.08, 0.0, 0.0))
		_rotate("lower_arm_r", Vector3(0.18 * src_w + 0.08, 0.0, 0.0))
		# Mixamo clip owns timing. Overlay keeps the lead-boot flick readable
		# without throwing the boot up to hip height and exploding the robe.
		var flick := (0.46 + 0.22 * peak) if _src_ready else (0.52 + 0.18 * peak)
		_rotate("thigh_l", Vector3(0.22 + flick, -0.10, -0.16 * peak))
		_rotate("shin_l", Vector3(-0.28 - flick, 0.0, 0.0))
		_rotate("foot_l", Vector3(0.34 + 0.18 * peak, -0.14 * peak, 0.0))
		_rotate("thigh_r", Vector3(0.20 + 0.12 * peak, 0.06, 0.0))
		_rotate("shin_r", Vector3(-0.26 - 0.12 * peak, 0.0, 0.0))
		_rotate("hips", Vector3(0.06, 0.0, 0.08 * peak))
	elif trick == "shuvit":
		_rotate("hips", Vector3(0.03, 0.12 * peak, 0.0))
		_rotate("upper_arm_l", Vector3(0.05, 0.0, -0.12))
		_rotate("upper_arm_r", Vector3(0.05, 0.0, 0.12))
	elif trick.begins_with("grab_spin"):
		var grab_l := trick.ends_with("_l")
		_rotate("upper_arm_" + ("l" if grab_l else "r"), Vector3(0.22 * peak, 0.0, 0.0))
		_rotate("lower_arm_" + ("l" if grab_l else "r"), Vector3(0.12 * peak, 0.0, 0.0))
		_rotate("spine", Vector3(0.04, (-0.10 if grab_l else 0.10) * peak, 0.0))


func _apply_skate_bones() -> void:
	var lean := float(skate_pose.get("lean", 0.0))
	var trick := String(skate_pose.get("trick", ""))
	var u := 0.0
	var dur := float(skate_pose.get("trick_dur", 0.48))
	if dur > 0.001:
		u = clampf(float(skate_pose.get("trick_t", 0.0)) / dur, 0.0, 1.0)
	var crouch := 0.34
	var air := bool(skate_pose.get("air", false))
	var grind := bool(skate_pose.get("grind", false))
	var bail := bool(skate_pose.get("bail", false))
	var vy := float(skate_pose.get("vy", 0.0))
	var ollie_extend := 0.0
	if air and trick.is_empty():
		ollie_extend = clampf(vy / 4.2, 0.0, 1.0)
		crouch = lerpf(0.46, 0.18, ollie_extend)
	elif air:
		crouch = 0.38 + sin(u * PI) * 0.08
	if grind:
		crouch = 0.32
	if bail:
		crouch = 0.46
	var shuvit_yaw := 0.42 * sin(u * PI) if trick == "shuvit" else 0.0
	var grab_yaw := 0.0
	if trick.begins_with("grab_spin"):
		grab_yaw = (-0.48 if trick.ends_with("_l") else 0.48) * sin(u * PI)
	_rotate("hips", Vector3(0.06, shuvit_yaw * 0.28 + grab_yaw * 0.40, lean * 0.10))
	_rotate("spine", Vector3(0.12 + crouch * 0.16, lean * 0.18 + shuvit_yaw + grab_yaw, -lean * 0.14))
	_rotate("chest", Vector3(0.08, lean * 0.12 + shuvit_yaw * 0.5 + grab_yaw * 0.35, -lean * 0.10))
	_rotate("neck", Vector3(-0.08, 0.0, 0.0))
	_rotate("head", Vector3(-0.10 - ollie_extend * 0.06, lean * 0.06, 0.0))
	for side in ["l", "r"]:
		var left: bool = side == "l"
		var s := -1.0 if left else 1.0
		var arm_z := s * (0.58 + absf(lean) * 0.12 + (0.18 if grind else 0.0) + ollie_extend * 0.10)
		var arm_x := 0.22 + crouch * 0.14 - ollie_extend * 0.12
		var thigh := 0.26 + crouch * 0.34
		var shin := -0.42 - crouch * 0.28
		var foot_x := 0.08
		var foot_y := s * 0.12
		if trick.begins_with("grab_spin") and ((left and trick.ends_with("_l")) or ((not left) and trick.ends_with("_r"))):
			arm_x = 0.92
			arm_z = s * 0.08
		if trick == "kickflip":
			arm_x = 0.48
			if left:
				foot_x = 0.32 + sin(u * PI) * 0.28
				foot_y = -0.22
				shin -= 0.16
			else:
				thigh += 0.08
		if trick == "shuvit":
			thigh += 0.08 * sin(u * TAU)
		_rotate("upper_arm_" + side, Vector3(arm_x, 0.0, arm_z))
		_rotate("lower_arm_" + side, Vector3(0.28 + crouch * 0.12, -s * 0.12, 0.0))
		_rotate("thigh_" + side, Vector3(thigh, s * 0.06, 0.0))
		_rotate("shin_" + side, Vector3(shin, 0.0, 0.0))
		_rotate("foot_" + side, Vector3(foot_x, foot_y, 0.0))
	_restore_cloth_from_idle()
	_gather_skate_hem()
	var hips: int = ids.hips
	rig.set_bone_pose_position(hips, rig.get_bone_rest(hips).origin + Vector3.UP * (-0.07 - crouch * 0.04 + ollie_extend * 0.04))
	_plant_skate_feet()
	if grind:
		_rotate("hips", Vector3(0.10, 0.14, lean * 0.12))
	if bail:
		_rotate("spine", Vector3(0.85, 0.2, 0.35))
		_rotate("hips", Vector3(0.25, 0.0, 0.4))
		_rotate("head", Vector3(0.35, 0.2, 0.15))


func _lift_cloth_bone_local(bone: String, lift: float) -> void:
	if not ids.has(bone):
		return
	var i: int = ids[bone]
	rig.set_bone_pose_scale(i, Vector3.ONE)
	var pos := _sample_idle_position(bone)
	pos.y += lift
	rig.set_bone_pose_position(i, pos)


func _gather_skate_hem() -> void:
	# Hem / train stay children of hips, so a local lift follows the crouch and
	# clears the deck. Keep the lift small and identical on both hems so
	# UV-split silk cards stay welded.
	var trick_lift := 0.015 if not String(skate_pose.get("trick", "")).is_empty() or bool(skate_pose.get("air", false)) else 0.0
	_lift_cloth_bone_local("hem_l", 0.096 + trick_lift)
	_lift_cloth_bone_local("hem_r", 0.096 + trick_lift)
	_lift_cloth_bone_local("train", 0.104 + trick_lift)
	rig.force_update_all_bone_transforms()


func _finish_skate_cloth() -> void:
	# Keep the authored Idle drape. Ribbon tucks used to fan silk cards and
	# explode the hair; a small shared hem lift opens the deck without tearing.
	_restore_cloth_from_idle()
	_gather_skate_hem()


func _tuck_skate_ribbons() -> void:
	# Keep fluttering silk cards close to the torso while skating so they do not
	# fan across the deck in third person.
	for pair in [["ribbon_l", Vector3(0.10, 0.12, 0.04)], ["ribbon_r", Vector3(0.10, -0.12, -0.04)], ["silk_l", Vector3(0.06, 0.08, 0.03)], ["silk_r", Vector3(0.06, -0.08, -0.03)]]:
		var bone := String(pair[0])
		if not ids.has(bone):
			continue
		_rotate(bone, pair[1])


func _restore_cloth_from_idle() -> void:
	if rig == null:
		return
	for bone in ["hem_l", "hem_r", "train", "ribbon_l", "ribbon_r", "locks", "locks_tip", "silk_l", "silk_r"]:
		if not ids.has(bone):
			continue
		var i: int = ids[bone]
		rig.set_bone_pose_rotation(i, _sample_idle_rotation(bone))
		rig.set_bone_pose_position(i, _sample_idle_position(bone))
		rig.set_bone_pose_scale(i, Vector3.ONE)


func _reset_cloth_bones() -> void:
	for bone in ["hem_l", "hem_r", "train", "ribbon_l", "ribbon_r"]:
		if not ids.has(bone):
			continue
		var i: int = ids[bone]
		rig.set_bone_pose_position(i, rig.get_bone_rest(i).origin)
		rig.set_bone_pose_scale(i, Vector3.ONE)


func _deck_foot_y() -> float:
	if walker == null:
		return 0.145
	var skate := walker.get_node_or_null("SkateStateModule")
	if skate != null and skate.has_method("get_board_visual_origin"):
		var origin: Vector3 = skate.call("get_board_visual_origin")
		# Street deck top sits ~16 cm above the rider origin. Idle ankles sit
		# ~10 cm above the sole, so plant the ankles on the grip tape.
		return origin.y - walker.global_position.y + 0.162
	return 0.230


func _foot_world_rel_y(side: String) -> float:
	var foot_id: int = ids["foot_" + side]
	var world := rig.global_transform * rig.get_bone_global_pose(foot_id).origin
	return world.y - walker.global_position.y


func _plant_skate_feet() -> void:
	# Keep both boots on the deck after the crouch. Folded clips used to drop the
	# feet through the board, which also dragged the robe hem onto the ice.
	# During ollie / kickflip the authored clip must be free to lift a foot.
	if walker == null or rig == null:
		return
	rig.force_update_all_bone_transforms()
	var deck := _deck_foot_y()
	var trick := String(skate_pose.get("trick", ""))
	var air := bool(skate_pose.get("air", false))
	var plant_sides: Array[String] = ["l", "r"]
	if trick == "kickflip":
		# Keep the trail boot on the flipping deck so the rider stays with the
		# board. The lead boot stays free for the flick.
		var lead := _kickflip_lead_side()
		plant_sides = ["r" if lead == "l" else "l"]
	elif air or not trick.is_empty():
		return
	if not ids.has("hips"):
		return
	# Keep the Mixamo crouch. Short two-link corrections put the soles on the
	# grip tape. Raising the hips to chase a high ankle target used to stand
	# the rider back up and drop the hem over the deck.
	for _pass in range(3):
		for side in plant_sides:
			if not ids.has("foot_" + side):
				continue
			var err := deck - _foot_world_rel_y(side)
			if absf(err) < 0.006:
				continue
			_fit_leg(side, clampf(err, -0.11, 0.11))
		rig.force_update_all_bone_transforms()
	var planted := 0.0
	var count := 0
	for side in plant_sides:
		if not ids.has("foot_" + side):
			continue
		planted += _foot_world_rel_y(side)
		count += 1
	if count < 1:
		return
	var foot_y := planted / float(count)
	if foot_y > deck + 0.012:
		var hips: int = ids.hips
		var pose := rig.get_bone_pose_position(hips)
		pose.y += clampf(deck - foot_y, -0.10, 0.0)
		rig.set_bone_pose_position(hips, pose)
		rig.force_update_all_bone_transforms()


func _process_modification_with_delta(_delta: float) -> void:
	if not rig or not rig.is_visible_in_tree():
		return
	_refresh_skate_pose()
	if bool(skate_pose.get("skating", false)):
		if _skate_stamp_frame != Engine.get_process_frames():
			if not debug_skip_skate_bones:
				if _src_ready and not _mixamo_clip.is_empty():
					_apply_source_skate_pose()
					_overlay_skate_clip()
				elif _mixamo_clip.is_empty():
					_apply_skate_bones()
				else:
					_overlay_skate_clip()
				_finish_skate_cloth()
				_apply_skate_springs()
			_skate_stamp_frame = Engine.get_process_frames()
		if breath.emitting:
			var mouth := rig.get_bone_global_pose(ids.head) * Vector3(0, .022, -.139)
			breath.position = mouth
		_capture_pose()
		return
	_reset_cloth_bones()
	var shield := _pulse(gust_age, .65, 1.45, 2.85) * (1.0 - sitting) * exposure
	var look := _pulse(glance_age, .83, 2.15, 3.65)
	var shoulder := _pulse(glance_age - .21, .92, 1.96, 3.62)
	var hat := _pulse(hat_age, .9, 1.45, 2.35) * (1.0 - sitting) * hat_reach
	var tilt := _pulse(hat_age - 1.3, 1.0, 2.1, 3.35)
	var reach := _pulse(fmod(idle_age, 18.0) - 8.0, 1.25, 2.65, 4.4) * (1.0 - sitting) * (1.0 - stair)
	reach *= smoothstep(3.5, 5.0, minf(hat_age, glance_age))
	var warm := _pulse(fmod(seat_song_time, 43.0) - 4.0, 1.5, 3.3, 5.0) * sitting
	var bow := sin(sitting * PI) * .27
	var breathe := sin(elapsed * TAU / 4.6)
	_rotate("spine", Vector3(-bow - .22 * hat, .27 * shoulder + .45 * hat_yaw * hat, -.04 * shield))
	_rotate("chest", Vector3(.012 * breathe - .07 * shield, .30 * shoulder - .16 * shield, .055 * tilt))
	_rotate("neck", Vector3(.05 * look - .06 * stair, .25 * look, 0))
	_rotate("head", Vector3(.12 * look - .13 * shield - .14 * warm - .08 * reach, .40 * look + .24 * sitting + .05 * sin(elapsed * .61) + hat_yaw * (.6 * tilt + .4 * hat), -.15 * tilt))
	for side in ["l", "r"]:
		var left: bool = side == "l"
		var s := -1.0 if left else 1.0
		var guard := shield if left else 0.0
		var offer := maxf(hat, reach * .61) if not left else 0.0
		var lift := stair if not left else 0.0
		_rotate("upper_arm_" + side, Vector3(1.19 * guard + 1.78 * offer + .29 * sitting + .32 * warm + .20 * lift, 0, s * (.05 * guard + .08 * sitting + .18 * lift)))
		_rotate("lower_arm_" + side, Vector3(1.28 * guard + .45 * offer + .49 * sitting + .88 * warm + .35 * lift, -s * (.78 * guard + .27 * offer + .21 * sitting), 0))
		_rotate("thigh_" + side, Vector3(1.43 * sitting, .12 * sitting, 0))
		_rotate("shin_" + side, Vector3(-1.54 * sitting, 0, 0))
		_rotate("foot_" + side, Vector3(-.21 * sitting, 0, 0))
		_rotate("hem_" + side, Vector3(.13 * stair, 0, s * .055 * stair))
	for key in spring_angles:
		_rotate(key, spring_angles[key])
	var hips: int = ids.hips
	var drop := clampf(minf(smoothed_floor.x, smoothed_floor.y), -.21, .15)
	rig.set_bone_pose_position(hips, rig.get_bone_pose_position(hips) + Vector3.UP * (drop - .14 * sitting))
	if sitting < .01:
		for i in 2:
			var side := "l" if i == 0 else "r"
			var rise := clampf(smoothed_floor[i] - drop, 0, .29)
			if rise > .002:
				_fit_leg(side, rise)
	if breath.emitting:
		var mouth := rig.get_bone_global_pose(ids.head) * Vector3(0, .022, -.139)
		breath.position = mouth
	_capture_pose()


func _fit_leg(side: String, rise: float) -> void:
	# Two-link IK, preserving the captured swing, ankle orientation and forward knee bend.
	var hip: int = ids["thigh_" + side]
	var knee: int = ids["shin_" + side]
	var foot: int = ids["foot_" + side]
	var a := rig.get_bone_global_pose(hip)
	var b := rig.get_bone_global_pose(knee)
	var c := rig.get_bone_global_pose(foot)
	var goal := c.origin + Vector3.UP * rise
	var upper := a.origin.distance_to(b.origin)
	var lower := b.origin.distance_to(c.origin)
	var ray := goal - a.origin
	var length := clampf(ray.length(), .15, upper + lower - .0001)
	var along := (upper * upper - lower * lower + length * length) / (2 * length)
	var forward := Vector3.FORWARD.slide(ray.normalized()).normalized()
	var bend := ray.normalized() * along + forward * sqrt(maxf(0, upper * upper - along * along))
	a.basis = Basis(Quaternion((b.origin - a.origin).normalized(), bend.normalized())) * a.basis
	rig.set_bone_global_pose(hip, a)
	b = rig.get_bone_global_pose(knee)
	var current := rig.get_bone_global_pose(foot).origin
	b.basis = Basis(Quaternion((current - b.origin).normalized(), (goal - b.origin).normalized())) * b.basis
	rig.set_bone_global_pose(knee, b)
	c.origin = rig.get_bone_global_pose(foot).origin
	rig.set_bone_global_pose(foot, c)


func _capture_pose() -> void:
	if not walker._photo_mode_override:
		return
	var bones := {}
	for key in ids:
		var i: int = ids[key]
		var q := rig.get_bone_pose_rotation(i)
		var v := rig.get_bone_pose_position(i)
		bones[key] = [q.x, q.y, q.z, q.w, v.x, v.y, v.z]
	var p := rig.global_position
	last_pose = {"p": [p.x, p.y, p.z], "yaw": rig.global_rotation.y, "bones": bones}


func _import_authored_mixamo_clips() -> void:
	if _mixamo_player == null:
		return
	var folders := [
		"res://assets/models/characters/mixamo",
		"res://assets/animations/mixamo",
		"res://assets/models/characters"
	]
	for folder in folders:
		var dir := DirAccess.open(folder)
		if dir == null:
			continue
		var files: Array[String] = []
		dir.list_dir_begin()
		var fname := dir.get_next()
		while fname != "":
			var low := fname.to_lower()
			if (not dir.current_is_dir()) and (low.ends_with(".fbx") or low.ends_with(".glb")) and low.contains("skate"):
				files.append("%s/%s" % [folder, fname])
			fname = dir.get_next()
		dir.list_dir_end()
		files.sort_custom(func(a: String, b: String) -> bool:
			var ai := 0 if a.to_lower().contains("idle") else 1
			var bi := 0 if b.to_lower().contains("idle") else 1
			return ai < bi
		)
		for path in files:
			_try_merge_mixamo_file(path)


func _try_merge_mixamo_file(path: String) -> void:
	if not ResourceLoader.exists(path):
		return
	var packed := load(path) as PackedScene
	if packed == null:
		return
	var inst := packed.instantiate()
	var src := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if src == null:
		inst.free()
		return
	var host: Node = self if is_inside_tree() else get_tree().root
	host.add_child(inst)
	var lib := _mixamo_player.get_animation_library("")
	if lib == null:
		lib = AnimationLibrary.new()
		_mixamo_player.add_animation_library("", lib)
	for anim_name in src.get_animation_list():
		var mapped := _map_mixamo_clip_name(String(anim_name), path)
		if mapped.is_empty() or _mixamo_player.has_animation(mapped) and not _generated_skate_clips.has(mapped):
			continue
		var clip := src.get_animation(anim_name)
		if clip == null:
			continue
		var src_skel := inst.find_child("Skeleton3D", true, false) as Skeleton3D
		_ensure_source_rig(inst)
		if _src_player != null:
			var src_lib := _src_player.get_animation_library("")
			if src_lib == null:
				src_lib = AnimationLibrary.new()
				_src_player.add_animation_library("", src_lib)
			var stored := clip.duplicate(true) as Animation
			var src_root := _src_player.get_node_or_null(_src_player.root_node)
			var src_skel_path := String(src_root.get_path_to(_src_skel)) if src_root != null and _src_skel != null else "Skeleton3D"
			for t in stored.get_track_count():
				var track_path := String(stored.track_get_path(t))
				if track_path.contains(":"):
					stored.track_set_path(t, NodePath("%s:%s" % [src_skel_path, track_path.get_slice(":", 1)]))
			if mapped == "SkateIdle" or mapped == "SkateGrind":
				stored.loop_mode = Animation.LOOP_LINEAR
			if src_lib.has_animation(mapped):
				src_lib.remove_animation(mapped)
			src_lib.add_animation(mapped, stored)
			_src_ready = true
			_generated_skate_clips.erase(mapped)
	host.remove_child(inst)
	inst.free()


func _mixamo_bone_name(raw: String, src_skel: Skeleton3D = null) -> String:
	var key := raw.to_lower().replace("mixamorig:", "").replace("mixamorig_", "").replace("mixamorig", "")
	var shin_named := false
	if src_skel != null:
		shin_named = src_skel.find_bone("LeftShin") >= 0 or src_skel.find_bone("leftshin") >= 0
	match key:
		"hips":
			return "hips"
		"spine", "spine1":
			return "spine"
		"spine2":
			if src_skel != null and (src_skel.find_bone("Chest") >= 0 or src_skel.find_bone("chest") >= 0):
				return ""
			return "chest"
		"chest":
			return "chest"
		"neck", "neck1":
			return "neck"
		"head":
			return "head"
		"leftarm":
			return "upper_arm_l"
		"leftforearm":
			return "lower_arm_l"
		"lefthand":
			return "hand_l"
		"rightarm":
			return "upper_arm_r"
		"rightforearm":
			return "lower_arm_r"
		"righthand":
			return "hand_r"
		"leftupleg":
			return "thigh_l"
		"leftleg":
			return "thigh_l" if shin_named else "shin_l"
		"leftshin":
			return "shin_l"
		"leftfoot":
			return "foot_l"
		"rightupleg":
			return "thigh_r"
		"rightleg":
			return "thigh_r" if shin_named else "shin_r"
		"rightshin":
			return "shin_r"
		"rightfoot":
			return "foot_r"
		_:
			return ""


func _bake_retarget_clip(src_player: AnimationPlayer, anim_name: String, src_skel: Skeleton3D) -> Animation:
	# Source rest pose lies along +X, while the performer rest pose stands on +Y.
	# Bake global pose deltas so local Mixamo-like rotations land on the rider.
	var anim := Animation.new()
	var src_clip := src_player.get_animation(anim_name)
	anim.length = src_clip.length if src_clip != null else 1.0
	var anim_root := _mixamo_player.get_node_or_null(_mixamo_player.root_node)
	var skel_path := String(anim_root.get_path_to(rig)) if anim_root != null else "Armature/Skeleton3D"
	var pairs: Array = []
	if src_skel != null:
		for i in src_skel.get_bone_count():
			var mapped := _mixamo_bone_name(src_skel.get_bone_name(i), src_skel)
			if mapped.is_empty() or not ids.has(mapped):
				continue
			pairs.append([i, int(ids[mapped]), mapped])
	pairs.sort_custom(func(a: Array, b: Array) -> bool: return int(a[1]) < int(b[1]))
	var rot_tracks := {}
	var hip_pos_track := -1
	for pair in pairs:
		var mapped := String(pair[2])
		var rot_path := NodePath("%s:%s" % [skel_path, mapped])
		rot_tracks[mapped] = _ensure_track(anim, rot_path, Animation.TYPE_ROTATION_3D)
		if mapped == "hips":
			hip_pos_track = _ensure_track(anim, rot_path, Animation.TYPE_POSITION_3D)
	var fps := 30.0
	var steps := maxi(1, int(ceil(anim.length * fps)))
	src_player.play(anim_name)
	var dst_rest_g := {}
	for pair in pairs:
		dst_rest_g[String(pair[2])] = rig.get_bone_global_rest(int(pair[1])).basis.get_rotation_quaternion()
	var src_hips := src_skel.find_bone("Hips") if src_skel != null else -1
	var src_hip_rest := src_skel.get_bone_global_rest(src_hips).origin if src_hips >= 0 else Vector3.ZERO
	var dst_hip_rest := rig.get_bone_rest(int(ids.hips)).origin
	var unit_scale := 0.01 if absf(src_hip_rest.y) > 8.0 else 1.0
	for s in range(steps + 1):
		var t := minf(anim.length, float(s) / fps)
		src_player.seek(t, true)
		src_player.advance(0.0)
		src_skel.force_update_all_bone_transforms()
		var dst_pose_g := {}
		for pair in pairs:
			var src_i := int(pair[0])
			var mapped := String(pair[2])
			var src_rest_q := src_skel.get_bone_global_rest(src_i).basis.get_rotation_quaternion()
			var src_pose_q := src_skel.get_bone_global_pose(src_i).basis.get_rotation_quaternion()
			# Source rest lies on +X; performer rest stands on +Y. Align rests, then copy the live pose.
			var align := ((dst_rest_g[mapped] as Quaternion) * src_rest_q.inverse()).normalized()
			dst_pose_g[mapped] = (align * src_pose_q).normalized()
		for pair in pairs:
			var dst_i := int(pair[1])
			var mapped := String(pair[2])
			var parent := rig.get_bone_parent(dst_i)
			var local_q: Quaternion = dst_pose_g[mapped]
			if parent >= 0:
				var parent_name := rig.get_bone_name(parent)
				var parent_q: Quaternion = dst_pose_g[parent_name] if dst_pose_g.has(parent_name) else rig.get_bone_global_rest(parent).basis.get_rotation_quaternion()
				local_q = (parent_q.inverse() * local_q).normalized()
			anim.rotation_track_insert_key(int(rot_tracks[mapped]), t, local_q)
		if hip_pos_track >= 0 and src_hips >= 0:
			var hip_pose := src_skel.get_bone_global_pose(src_hips).origin
			var delta_y := (hip_pose.y - src_hip_rest.y) * unit_scale
			anim.position_track_insert_key(hip_pos_track, t, dst_hip_rest + Vector3(0.0, delta_y, 0.0))
	src_player.stop()
	return anim


func _map_mixamo_clip_name(anim_name: String, path: String) -> String:
	var key := (anim_name + " " + path.get_file()).to_lower()
	if key.contains("bail") or key.contains("fall"):
		return "SkateBail"
	if key.contains("grind"):
		return "SkateGrind"
	if key.contains("kick"):
		return "SkateKickflip"
	if key.contains("grab"):
		return "SkateGrab"
	if key.contains("shuv"):
		return "SkateShuvit"
	if key.contains("ollie") or key.contains("jump"):
		return "SkateOllie"
	if key.contains("idle") or key.contains("ride") or key.contains("skate"):
		return "SkateIdle"
	return ""


func _register_skate_clips() -> void:
	if _mixamo_player == null or rig == null:
		return
	var lib := _mixamo_player.get_animation_library("")
	if lib == null:
		lib = AnimationLibrary.new()
		_mixamo_player.add_animation_library("", lib)
	var anim_root := _mixamo_player.get_node_or_null(_mixamo_player.root_node)
	var skel_path := String(anim_root.get_path_to(rig)) if anim_root != null else "Armature/Skeleton3D"
	for pair in [
		["SkateIdle", "idle"], ["SkateOllie", "ollie"], ["SkateKickflip", "kickflip"],
		["SkateShuvit", "shuvit"], ["SkateGrab", "grab"], ["SkateGrind", "grind"], ["SkateBail", "bail"]
	]:
		var clip_name := String(pair[0])
		if lib.has_animation(clip_name):
			lib.remove_animation(clip_name)
		lib.add_animation(clip_name, _make_skate_clip(skel_path, String(pair[1])))
		_generated_skate_clips[clip_name] = true


func _make_skate_clip(skel_path: String, kind: String) -> Animation:
	var anim := Animation.new()
	anim.length = 0.72 if kind != "idle" and kind != "grind" else 1.0
	anim.loop_mode = Animation.LOOP_LINEAR if kind == "idle" or kind == "grind" else Animation.LOOP_NONE
	var keys: Array = [0.0, 0.25, 0.50, 0.75, 1.0]
	if kind != "idle" and kind != "grind":
		keys = [0.0, anim.length * 0.22, anim.length * 0.48, anim.length * 0.74, anim.length]
	for t in keys:
		var key_t: float = float(t)
		_seed_clip_from_idle(anim, skel_path, key_t)
		var u := 0.0 if anim.length <= 0.001 else key_t / anim.length
		_key_skate_pose(anim, skel_path, key_t, kind, u)
	return anim


func _idle_animation() -> Animation:
	if _mixamo_player != null and _mixamo_player.has_animation("Idle"):
		return _mixamo_player.get_animation("Idle")
	return null


func _seed_idle_pose() -> void:
	if rig == null:
		return
	for i in rig.get_bone_count():
		var bone := rig.get_bone_name(i)
		rig.set_bone_pose_rotation(i, _sample_idle_rotation(bone))
		rig.set_bone_pose_position(i, _sample_idle_position(bone))
		rig.set_bone_pose_scale(i, Vector3.ONE)
	rig.force_update_all_bone_transforms()


func _sample_idle_rotation(bone: String) -> Quaternion:
	var idle := _idle_animation()
	if idle != null:
		for t in idle.get_track_count():
			if idle.track_get_type(t) != Animation.TYPE_ROTATION_3D:
				continue
			if String(idle.track_get_path(t)).ends_with(":" + bone):
				return idle.rotation_track_interpolate(t, 0.0)
	if ids.has(bone):
		return rig.get_bone_rest(int(ids[bone])).basis.get_rotation_quaternion()
	return Quaternion.IDENTITY


func _sample_idle_position(bone: String) -> Vector3:
	var idle := _idle_animation()
	if idle != null:
		for t in idle.get_track_count():
			if idle.track_get_type(t) != Animation.TYPE_POSITION_3D:
				continue
			if String(idle.track_get_path(t)).ends_with(":" + bone):
				return idle.position_track_interpolate(t, 0.0)
	if ids.has(bone):
		return rig.get_bone_rest(int(ids[bone])).origin
	return Vector3.ZERO


func _seed_clip_from_idle(anim: Animation, skel_path: String, time: float) -> void:
	if rig == null:
		return
	for i in rig.get_bone_count():
		var bone := rig.get_bone_name(i)
		var rot_path := NodePath("%s:%s" % [skel_path, bone])
		var rot_track := _ensure_track(anim, rot_path, Animation.TYPE_ROTATION_3D)
		anim.rotation_track_insert_key(rot_track, time, _sample_idle_rotation(bone))
		var pos_path := NodePath("%s:%s" % [skel_path, bone])
		var pos_track := _ensure_track(anim, pos_path, Animation.TYPE_POSITION_3D)
		anim.position_track_insert_key(pos_track, time, _sample_idle_position(bone))


func _key_skate_pose(anim: Animation, skel_path: String, time: float, kind: String, u: float) -> void:
	var crouch := 0.40
	var hip_yaw := 0.0
	var sway := 0.0
	if kind == "idle" or kind == "grind":
		sway = sin(u * TAU) * 0.034
		crouch = 0.40 + sway
	if kind == "ollie":
		crouch = lerpf(0.54, 0.20, sin(u * PI))
	elif kind == "kickflip" or kind == "shuvit" or kind == "grab":
		crouch = 0.42 + sin(u * PI) * 0.12
	elif kind == "grind":
		crouch = 0.34 + sway
	elif kind == "bail":
		crouch = 0.50
	if kind == "shuvit":
		hip_yaw = 0.55 * sin(u * PI)
	elif kind == "grab":
		hip_yaw = 0.62 * sin(u * PI)
	_insert_rot(anim, skel_path, "hips", time, Vector3(0.08, hip_yaw, sway * 0.4))
	_insert_pos(anim, skel_path, "hips", time, Vector3(0.0, -0.12 - crouch * 0.07, 0.0))
	_insert_rot(anim, skel_path, "spine", time, Vector3(0.16 + crouch * 0.18, hip_yaw * 0.55, -sway))
	_insert_rot(anim, skel_path, "chest", time, Vector3(0.10, hip_yaw * 0.35, 0.0))
	_insert_rot(anim, skel_path, "head", time, Vector3(-0.12, 0.0, 0.0))
	for side in ["l", "r"]:
		var left: bool = side == "l"
		var s := -1.0 if left else 1.0
		var arm_x := 0.18 + crouch * 0.12
		var arm_z := s * (0.72 + absf(sway) * 0.4)
		var thigh := 0.32 + crouch * 0.38
		var shin := -0.50 - crouch * 0.30
		var foot_x := 0.10
		if kind == "grab" and left:
			arm_x = 1.08
			arm_z = s * 0.06
		if kind == "kickflip" and left:
			foot_x = 0.52 + sin(u * PI) * 0.42
			shin -= 0.28
			thigh += 0.14
		if kind == "kickflip":
			arm_x = 0.64
			arm_z = s * 0.86
		_insert_rot(anim, skel_path, "upper_arm_" + side, time, Vector3(arm_x, 0.0, arm_z))
		_insert_rot(anim, skel_path, "lower_arm_" + side, time, Vector3(0.32 + crouch * 0.12, -s * 0.12, 0.0))
		_insert_rot(anim, skel_path, "thigh_" + side, time, Vector3(thigh, s * 0.08, 0.0))
		_insert_rot(anim, skel_path, "shin_" + side, time, Vector3(shin, 0.0, 0.0))
		_insert_rot(anim, skel_path, "foot_" + side, time, Vector3(foot_x, s * 0.12, 0.0))
	# Cloth / hair stay on authored Idle. Generated skate clips must not key hem,
	# ribbon or train, or the long-robe silk cards crumple as soon as the rider mounts.


func _insert_rot(anim: Animation, skel_path: String, bone: String, time: float, euler: Vector3) -> void:
	var path := NodePath("%s:%s" % [skel_path, bone])
	var track := _ensure_track(anim, path, Animation.TYPE_ROTATION_3D)
	var q := _sample_idle_rotation(bone)
	if rest_axes.has(bone):
		var axis: Quaternion = rest_axes[bone]
		q = (q * axis.inverse() * Quaternion.from_euler(euler) * axis).normalized()
	# Replace the Idle seed key at this time so skate offsets stay in the authored pose space.
	for k in range(anim.track_get_key_count(track) - 1, -1, -1):
		if is_equal_approx(anim.track_get_key_time(track, k), time):
			anim.track_remove_key(track, k)
	anim.rotation_track_insert_key(track, time, q)


func _insert_pos(anim: Animation, skel_path: String, bone: String, time: float, pos: Vector3) -> void:
	var path := NodePath("%s:%s" % [skel_path, bone])
	var track := _ensure_track(anim, path, Animation.TYPE_POSITION_3D)
	var rest := _sample_idle_position(bone)
	for k in range(anim.track_get_key_count(track) - 1, -1, -1):
		if is_equal_approx(anim.track_get_key_time(track, k), time):
			anim.track_remove_key(track, k)
	anim.position_track_insert_key(track, time, rest + pos)


func _ensure_track(anim: Animation, path: NodePath, type: int) -> int:
	for i in anim.get_track_count():
		if anim.track_get_path(i) == path and anim.track_get_type(i) == type:
			return i
	var track := anim.add_track(type)
	anim.track_set_path(track, path)
	return track


func _make_breath() -> void:
	breath = GPUParticles3D.new()
	breath.name = "WinterBreath"
	breath.amount = 26
	breath.lifetime = 1.25
	breath.local_coords = false
	breath.emitting = false
	var proc := ParticleProcessMaterial.new()
	proc.direction = Vector3(0, .14, -1)
	proc.spread = 19
	proc.initial_velocity_min = .18
	proc.initial_velocity_max = .39
	proc.gravity = Vector3(.03, .17, 0)
	proc.scale_min = .6
	proc.scale_max = 1.3
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, .2, 1.0])
	fade.colors = PackedColorArray([Color.TRANSPARENT, Color(1, 1, 1, .15), Color(1, 1, 1, 0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	proc.color_ramp = ramp
	breath.process_material = proc
	var puff := QuadMesh.new()
	puff.size = Vector2(.21, .21)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.vertex_color_use_as_albedo = true
	var mist := GradientTexture2D.new()
	mist.fill = GradientTexture2D.FILL_RADIAL
	mist.fill_from = Vector2(.5, .5)
	mist.fill_to = Vector2(1, .5)
	mist.gradient = Gradient.new()
	mist.gradient.colors = PackedColorArray([Color(.92, .97, 1, .7), Color(1, 1, 1, 0)])
	mat.albedo_texture = mist
	puff.material = mat
	breath.draw_pass_1 = puff
	rig.add_child(breath)


func _ensure_source_rig(template: Node) -> void:
	if _src_skel != null and _src_player != null:
		return
	_src_root = template.duplicate() as Node3D
	if _src_root == null:
		return
	_src_root.name = "SkateSourceRig"
	_src_root.visible = false
	var host: Node = walker if walker != null else self
	host.add_child(_src_root)
	_src_skel = _src_root.find_child("Skeleton3D", true, false) as Skeleton3D
	_src_player = _src_root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _src_player != null:
		_src_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL


func _drive_source_clip(clip: String, u: float, scrub: bool, dt: float) -> void:
	if _src_player == null or not _src_player.has_animation(clip):
		return
	if String(_src_player.current_animation) != clip or not _src_player.is_playing():
		# Blend keeps the previous idle pose on this MANUAL player, so skate
		# clips must cut over before seek/advance can write the new bones.
		_src_player.play(clip)
	if scrub:
		var clip_len := maxf(_src_player.get_animation(clip).length, 0.08)
		_src_player.seek(u * clip_len, true)
		# MANUAL AnimationPlayer updates position on seek, but Godot 4.7 only
		# writes bone tracks after advance(). Without this, tricks stay on idle.
		_src_player.advance(0.0)
	else:
		_src_player.advance(dt)
	if _src_skel != null:
		_src_skel.force_update_all_bone_transforms()


func _src_point(bone_name: String) -> Vector3:
	if _src_skel == null:
		return Vector3.ZERO
	var i := _src_skel.find_bone(bone_name)
	if i < 0:
		return Vector3.ZERO
	var p := _src_skel.get_bone_global_pose(i).origin
	# Source rest lies on +X and left/right runs along Z/X differently from the performer.
	return Vector3(-p.x, p.y, p.z) * 0.01


func _mirror_src_basis(basis: Basis) -> Basis:
	var mx := Basis(Vector3(-1.0, 0.0, 0.0), Vector3(0.0, 1.0, 0.0), Vector3(0.0, 0.0, 1.0))
	return (mx * basis.orthonormalized() * mx).orthonormalized()


func _cache_retarget_refs() -> void:
	if _retarget_cached or _src_skel == null or _src_player == null or rig == null:
		return
	var prev := String(_src_player.current_animation)
	var prev_pos := _src_player.current_animation_position
	if _src_player.has_animation("SkateIdle"):
		_src_player.play("SkateIdle")
		_src_player.seek(0.30, true)
		_src_player.advance(0.0)
	_src_skel.force_update_all_bone_transforms()
	var foot_i := _src_skel.find_bone("LeftFoot")
	if foot_i >= 0 and _src_skel.get_bone_global_pose(foot_i).origin.y > 40.0:
		_src_player.advance(0.0)
		_src_skel.force_update_all_bone_transforms()
	_src_idle_basis.clear()
	_src_idle_origin.clear()
	for i in _src_skel.get_bone_count():
		var bone_name := _src_skel.get_bone_name(i)
		_src_idle_basis[bone_name] = _mirror_src_basis(_src_skel.get_bone_global_pose(i).basis)
		_src_idle_origin[bone_name] = _src_point(bone_name)
	_dst_idle_basis.clear()
	var idle := _idle_animation()
	for i in rig.get_bone_count():
		rig.reset_bone_pose(i)
	if idle != null and _mixamo_player != null:
		_mixamo_player.play("Idle")
		_mixamo_player.seek(0.0, true)
		_mixamo_player.advance(0.0)
	rig.force_update_all_bone_transforms()
	for i in rig.get_bone_count():
		_dst_idle_basis[rig.get_bone_name(i)] = rig.get_bone_global_pose(i).basis.orthonormalized()
	if not prev.is_empty() and _src_player.has_animation(prev):
		_src_player.play(prev)
		_src_player.seek(prev_pos, true)
		_src_player.advance(0.0)
		_src_skel.force_update_all_bone_transforms()
	_retarget_cached = not _src_idle_basis.is_empty() and not _dst_idle_basis.is_empty()


func _apply_source_skate_pose() -> void:
	if not _src_ready or _src_skel == null or rig == null:
		return
	_cache_retarget_refs()
	_src_skel.force_update_all_bone_transforms()
	# Keep the authored Idle drape on cloth / hair bones. Resetting the whole
	# rig collapsed the robe into a crumpled ball and hid the skateboard.
	_seed_idle_pose()
	if not _retarget_cached:
		return
	var hips_now := _src_point("Hips")
	var hips_idle: Vector3 = _src_idle_origin.get("Hips", hips_now)
	var hip_delta := hips_now - hips_idle
	var dst_hip_rest := rig.get_bone_rest(int(ids.hips)).origin
	# Keep a readable Mixamo crouch without dropping the long robe onto the deck.
	# Tricks follow the source hip rise so a kickflip does not sink the feet.
	var trick_on := not String(skate_pose.get("trick", "")).is_empty() or bool(skate_pose.get("air", false))
	var crouch_y := clampf(hip_delta.y * 0.55 - 0.062, -0.098, -0.042)
	if trick_on:
		crouch_y = clampf(hip_delta.y * 0.92 - 0.018, -0.078, 0.118)
	rig.set_bone_pose_position(int(ids.hips), dst_hip_rest + Vector3(0.0, crouch_y, 0.0))
	rig.force_update_all_bone_transforms()
	var mapped := [
		["hips", "spine", "Hips", "Spine1"],
		["spine", "chest", "Spine1", "Chest"],
		["chest", "neck", "Chest", "Neck1"],
		["neck", "head", "Neck1", "Head"],
		["head", "", "Head", ""],
		["thigh_l", "shin_l", "LeftLeg", "LeftShin"],
		["shin_l", "foot_l", "LeftShin", "LeftFoot"],
		["foot_l", "", "LeftFoot", ""],
		["thigh_r", "shin_r", "RightLeg", "RightShin"],
		["shin_r", "foot_r", "RightShin", "RightFoot"],
		["foot_r", "", "RightFoot", ""],
		["upper_arm_l", "lower_arm_l", "LeftArm", "LeftForeArm"],
		["lower_arm_l", "hand_l", "LeftForeArm", "LeftHand"],
		["hand_l", "", "LeftHand", ""],
		["upper_arm_r", "lower_arm_r", "RightArm", "RightForeArm"],
		["lower_arm_r", "hand_r", "RightForeArm", "RightHand"],
		["hand_r", "", "RightHand", ""],
	]
	# Mixamo owns crouch, arms, head and trick timing, including kickflip legs.
	# Swing retarget follows bone direction and keeps the authored silk weights
	# intact. Full basis deltas used to twist sleeve / hem cards into ribbons.
	for pair in mapped:
		var dst_bone := String(pair[0])
		var dst_child := String(pair[1])
		var src_bone := String(pair[2])
		var src_child := String(pair[3])
		if dst_child.is_empty() or src_child.is_empty():
			_apply_delta_bone(dst_bone, src_bone)
		else:
			_apply_swing_bone(dst_bone, dst_child, src_bone, src_child)
	_restore_cloth_from_idle()
	rig.force_update_all_bone_transforms()


func _apply_skate_leg_stance() -> void:
	for side in ["l", "r"]:
		var left: bool = side == "l"
		var s := -1.0 if left else 1.0
		_rotate("thigh_" + side, Vector3(0.34, s * 0.06, 0.0))
		_rotate("shin_" + side, Vector3(-0.52, 0.0, 0.0))
		_rotate("foot_" + side, Vector3(0.08, s * 0.10, 0.0))


func _lift_trick_feet_from_source() -> void:
	if String(skate_pose.get("trick", "")).is_empty() and not bool(skate_pose.get("air", false)):
		return
	# Local shin/foot flicks keep the long robe skinned. Global-pose IK on thighs
	# used to shred the skirt into paper shards during kickflip.
	for pair in [["l", "LeftFoot"], ["r", "RightFoot"]]:
		var side := String(pair[0])
		var src_name := String(pair[1])
		if not _src_idle_origin.has(src_name) or not ids.has("foot_" + side):
			continue
		var lift := _src_point(src_name).y - float((_src_idle_origin[src_name] as Vector3).y)
		# Source kickflip only lifts ~2-4 cm. Amplify so the lead boot clears the deck.
		if lift > 0.003:
			var rise := clampf(lift * 4.6, 0.0, 0.22)
			_rotate("shin_" + side, Vector3(-rise * 1.05, 0.0, 0.0))
			_rotate("foot_" + side, Vector3(rise * 0.82, 0.0, 0.0))
			_rotate("thigh_" + side, Vector3(rise * 0.52, 0.0, 0.0))


func _kickflip_lead_side() -> String:
	if not _src_idle_origin.has("LeftFoot") or not _src_idle_origin.has("RightFoot"):
		return "l"
	var lift_l := _src_point("LeftFoot").y - float((_src_idle_origin["LeftFoot"] as Vector3).y)
	var lift_r := _src_point("RightFoot").y - float((_src_idle_origin["RightFoot"] as Vector3).y)
	return "l" if lift_l >= lift_r else "r"


func _apply_swing_bone(dst_bone: String, dst_child: String, src_bone: String, src_child: String) -> void:
	if not ids.has(dst_bone) or not _dst_idle_basis.has(dst_bone):
		return
	var dst_idle: Basis = _dst_idle_basis[dst_bone]
	var desired_basis := dst_idle
	if not debug_identity_retarget and not src_child.is_empty() and _src_idle_origin.has(src_bone) and _src_idle_origin.has(src_child):
		var idle_dir: Vector3 = (_src_idle_origin[src_child] as Vector3) - (_src_idle_origin[src_bone] as Vector3)
		var now_dir := _src_point(src_child) - _src_point(src_bone)
		if idle_dir.length_squared() > 0.000001 and now_dir.length_squared() > 0.000001:
			var swing := Quaternion(idle_dir.normalized(), now_dir.normalized())
			var ang := swing.get_angle()
			var limit := 0.72
			var trick_on := not String(skate_pose.get("trick", "")).is_empty() or bool(skate_pose.get("air", false))
			if dst_bone.begins_with("hand"):
				limit = 1.15 if trick_on else 0.62
			elif dst_bone.contains("arm"):
				limit = 1.25 if trick_on else 0.70
			elif dst_bone.begins_with("foot") or dst_bone.begins_with("shin") or dst_bone.begins_with("thigh"):
				limit = 1.82 if trick_on else 0.92
			if ang > limit and ang > 0.0001:
				swing = Quaternion.IDENTITY.slerp(swing, limit / ang)
			desired_basis = (Basis(swing) * dst_idle).orthonormalized()
	var desired := Transform3D(desired_basis, rig.get_bone_global_pose(int(ids[dst_bone])).origin)
	var parent := rig.get_bone_parent(int(ids[dst_bone]))
	var parent_global := Transform3D.IDENTITY
	if parent >= 0:
		parent_global = rig.get_bone_global_pose(parent)
	var pose_xf := parent_global.affine_inverse() * desired
	rig.set_bone_pose_rotation(int(ids[dst_bone]), pose_xf.basis.get_rotation_quaternion().normalized())
	rig.force_update_all_bone_transforms()


func _apply_delta_bone(dst_bone: String, src_bone: String) -> void:
	if not ids.has(dst_bone) or _src_skel == null:
		return
	var src_i := _src_skel.find_bone(src_bone)
	if src_i < 0 or not _src_idle_basis.has(src_bone) or not _dst_idle_basis.has(dst_bone):
		return
	var src_now := _mirror_src_basis(_src_skel.get_bone_global_pose(src_i).basis)
	var src_idle: Basis = _src_idle_basis[src_bone]
	var dst_idle: Basis = _dst_idle_basis[dst_bone]
	var delta := (src_now * src_idle.inverse()).orthonormalized()
	var dq := delta.get_rotation_quaternion()
	var ang := dq.get_angle()
	var trick_on := not String(skate_pose.get("trick", "")).is_empty() or bool(skate_pose.get("air", false))
	var limit := 1.48 if trick_on else 1.08
	if dst_bone == "hips" or dst_bone == "spine":
		limit = 0.92 if trick_on else 0.58
	elif dst_bone == "chest":
		limit = 0.98 if trick_on else 0.64
	elif dst_bone.begins_with("hand") or dst_bone.begins_with("foot"):
		limit = 1.96 if trick_on else 1.22
	elif dst_bone.contains("arm"):
		limit = 1.42 if trick_on else 0.86
	elif dst_bone.begins_with("shin") or dst_bone.begins_with("thigh"):
		limit = 2.20 if trick_on else 1.18
	if ang > limit and ang > 0.0001:
		dq = Quaternion.IDENTITY.slerp(dq, limit / ang)
		delta = Basis(dq).orthonormalized()
	var desired_basis := dst_idle if debug_identity_retarget else (delta * dst_idle).orthonormalized()
	var desired := Transform3D(desired_basis, rig.get_bone_global_pose(int(ids[dst_bone])).origin)
	var parent := rig.get_bone_parent(int(ids[dst_bone]))
	var parent_global := Transform3D.IDENTITY
	if parent >= 0:
		parent_global = rig.get_bone_global_pose(parent)
	var pose_xf := parent_global.affine_inverse() * desired
	rig.set_bone_pose_rotation(int(ids[dst_bone]), pose_xf.basis.get_rotation_quaternion().normalized())
	rig.force_update_all_bone_transforms()


func _aim_bone(dst_bone: String, dst_child: String, src_bone: String, src_child: String) -> void:
	if not ids.has(dst_bone) or not ids.has(dst_child) or _src_skel == null:
		return
	var target := (_src_point(src_child) - _src_point(src_bone)).normalized()
	if target.length_squared() < 0.01:
		return
	rig.force_update_all_bone_transforms()
	var dst_i: int = ids[dst_bone]
	var child_i: int = ids[dst_child]
	var bone_xf := rig.get_bone_global_pose(dst_i)
	var child_xf := rig.get_bone_global_pose(child_i)
	var current := child_xf.origin - bone_xf.origin
	if current.length_squared() < 0.000001:
		return
	current = current.normalized()
	var swing := Quaternion(current, target)
	var ang := swing.get_angle()
	var trick_on := not String(skate_pose.get("trick", "")).is_empty() or bool(skate_pose.get("air", false))
	var limit := 0.52
	if dst_bone.begins_with("hand"):
		limit = 0.95 if trick_on else 0.62
	elif dst_bone.contains("arm"):
		limit = 1.05 if trick_on else 0.70
	elif dst_bone.begins_with("foot") or dst_bone.begins_with("shin") or dst_bone.begins_with("thigh"):
		limit = 0.92 if trick_on else 0.58
	elif dst_bone == "hips" or dst_bone == "spine" or dst_bone == "chest":
		limit = 0.48 if trick_on else 0.32
	if ang > limit and ang > 0.0001:
		swing = Quaternion.IDENTITY.slerp(swing, limit / ang)
	var new_basis := (Basis(swing) * bone_xf.basis).orthonormalized()
	var parent := rig.get_bone_parent(dst_i)
	var parent_global := Transform3D.IDENTITY
	if parent >= 0:
		parent_global = rig.get_bone_global_pose(parent)
	# Godot 4.7 pose includes rest: global = parent_global * pose.
	var desired := Transform3D(new_basis, bone_xf.origin)
	var pose_xf := parent_global.affine_inverse() * desired
	rig.set_bone_pose_rotation(dst_i, pose_xf.basis.get_rotation_quaternion().normalized())
	rig.force_update_all_bone_transforms()
