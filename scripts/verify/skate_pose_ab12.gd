extends SceneTree

var _out := "D:/godot/颐和园/screenshots/realism"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(12):
		await process_frame
	var hud := main.get_node_or_null("MinimalHUD")
	if hud is CanvasLayer:
		(hud as CanvasLayer).visible = false
	var atmo := main.get_node_or_null("AtmosphereRig")
	if atmo != null and atmo.has_method("set_preset"):
		atmo.call("set_preset", 0, true)
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	var flock := main.find_child("LakeFlock", true, false)
	if flock != null:
		flock.set("capture_frozen", true)
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	skate.walk_tick_query()
	skate.try_mount()
	for _j in range(24):
		await physics_frame
		await process_frame
	player.set_look_angles(deg_to_rad(88.0), deg_to_rad(-8.0))
	for _a in range(10):
		await process_frame
	await _save("skate_ab12_mixamo")
	print("MIXAMO_CACHE ", player.motion.get("_retarget_cached"), " clip=", player.motion.get("_mixamo_clip"))
	var src: Skeleton3D = player.motion.get("_src_skel")
	var idle_basis: Dictionary = player.motion.get("_src_idle_basis")
	if src != null and idle_basis.has("Head"):
		var now_b: Basis = player.motion.call("_mirror_src_basis", src.get_bone_global_pose(src.find_bone("Head")).basis)
		var idle_b: Basis = idle_basis["Head"]
		var delta := (now_b * idle_b.inverse()).orthonormalized()
		print("HEAD_DELTA_ANGLE ", delta.get_rotation_quaternion().get_angle(), " identity=", player.motion.get("debug_identity_retarget"))
		var max_ang := 0.0
		var max_bone := ""
		for pair in [["Hips","Hips"],["Spine1","Spine1"],["Chest","Chest"],["Head","Head"],["LeftArm","LeftArm"],["LeftHand","LeftHand"],["LeftLeg","LeftLeg"],["LeftFoot","LeftFoot"],["RightArm","RightArm"]]:
			if not idle_basis.has(pair[1]):
				continue
			var nb: Basis = player.motion.call("_mirror_src_basis", src.get_bone_global_pose(src.find_bone(pair[1])).basis)
			var ib: Basis = idle_basis[pair[1]]
			var ang := ((nb * ib.inverse()).orthonormalized()).get_rotation_quaternion().get_angle()
			print("DELTA_ANG ", pair[1], " ", ang)
			if ang > max_ang:
				max_ang = ang
				max_bone = String(pair[1])
		print("MAX_DELTA ", max_bone, " ", max_ang)
		var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
		print("DST_HEAD_Q ", skel.get_bone_global_pose(skel.find_bone("head")).basis.get_rotation_quaternion())
		print("DST_IDLE_HEAD ", player.motion.get("_dst_idle_basis")["head"])

	player.motion.set("_src_ready", false)
	player.motion.set("_mixamo_clip", "")
	for _b in range(16):
		await physics_frame
		await process_frame
	await _save("skate_ab12_generated")

	var model := player.find_child("winter_performer", true, false) as Node3D
	if model != null:
		model.set_meta("debug_lock_clear", 0.0)
	player.motion.set("debug_skip_skate_bones", true)
	player.motion.set("debug_keep_tree", true)
	for _c in range(16):
		await physics_frame
		await process_frame
	await _save("skate_ab12_walk_idle")
	print("AB12_DONE")
	quit(0)


func _save(shot: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(_out.path_join("%s.png" % shot))
	print("CAPTURED ", shot)
