extends SceneTree
## Second A/B: facing, skate_clear, and a held rest pose.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
var _out_dir := "D:/godot/颐和园/screenshots/realism"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_out_dir)
	var packed := load(MAIN_SCENE_PATH) as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(16):
		await process_frame
	var hud := main.get_node_or_null("MinimalHUD")
	if hud is CanvasLayer:
		(hud as CanvasLayer).visible = false
	var atmo := main.get_node_or_null("AtmosphereRig")
	if atmo != null and atmo.has_method("set_preset"):
		atmo.call("set_preset", 0, true)
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	var qa := Camera3D.new()
	qa.name = "SkateQaCam"
	qa.fov = 42.0
	main.add_child(qa)

	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.velocity = Vector3.ZERO
	player.set_third_person(true)
	player.set_movement_enabled(true)
	for _w in range(14):
		await physics_frame
		await process_frame
	await _shot_rel(qa, player, "skate_opt33_ab2_walk_front")
	player.rotation.y = PI
	player.set_look_angles(PI, 0.0)
	for _y in range(8):
		await physics_frame
		await process_frame
	await _shot_rel(qa, player, "skate_opt33_ab2_walk_back")

	player.rotation.y = 0.0
	player.set_look_angles(0.0, 0.0)
	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _j in range(20):
		await physics_frame
		await process_frame
	_print_pose(player, "SKATE")
	await _shot_rel(qa, player, "skate_opt33_ab2_skate")

	player._character_model.set_meta("debug_lock_clear", 0.0)
	if player.motion != null:
		player.motion.debug_skip_skate_bones = true
		player.motion.debug_keep_tree = true
	for _k in range(16):
		await physics_frame
		await process_frame
	_print_pose(player, "IDLE_CLEAR0")
	await _shot_rel(qa, player, "skate_opt33_ab2_idle_clear0")

	player._character_model.set_meta("debug_lock_clear", 1.0)
	for _c in range(10):
		await process_frame
	await _shot_rel(qa, player, "skate_opt33_ab2_idle_clear1")

	if player.motion != null:
		player.motion.set_process(false)
		player.motion.debug_skip_skate_bones = true
	var tree := player.find_child("WinterGait", true, false) as AnimationTree
	if tree != null:
		tree.active = false
	var anim := player.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if anim != null:
		anim.stop()
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel != null:
		for i in skel.get_bone_count():
			skel.reset_bone_pose(i)
		skel.force_update_all_bone_transforms()
	for _r in range(8):
		if skel != null:
			for i in skel.get_bone_count():
				skel.reset_bone_pose(i)
		await process_frame
	_print_pose(player, "REST")
	await _shot_rel(qa, player, "skate_opt33_ab2_rest")

	print("SKATE_OPT33_AB2_DONE")
	quit(0)


func _print_pose(player: WalkerController, tag: String) -> void:
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel == null:
		return
	print(tag, " yaw=", player.rotation.y, " root_yaw=", (player.get_node("CharacterRoot") as Node3D).rotation.y)
	for bone in ["thigh_l", "shin_l", "foot_l", "upper_arm_l", "hem_l"]:
		var i := skel.find_bone(bone)
		if i >= 0:
			print(tag, " ", bone, " pose=", skel.get_bone_pose_rotation(i), " w=", skel.global_transform * skel.get_bone_global_pose(i).origin)
	var mesh := player.find_child("WinterWalker", true, false) as MeshInstance3D
	if mesh != null:
		var mat := mesh.get_surface_override_material(0)
		if mat is ShaderMaterial:
			print(tag, " clear=", (mat as ShaderMaterial).get_shader_parameter("skate_clear"), " origin=", (mat as ShaderMaterial).get_shader_parameter("skate_origin"))


func _shot_rel(cam: Camera3D, player: Node3D, name: String) -> void:
	var back := player.global_transform.basis.z
	var right := player.global_transform.basis.x
	cam.global_position = player.global_position + back * 2.15 + right * 1.15 + Vector3(0.0, 0.95, 0.0)
	cam.look_at(player.global_position + Vector3(0.0, 0.55, 0.0), Vector3.UP)
	cam.current = true
	for _i in range(10):
		cam.current = true
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(_out_dir.path_join("%s.png" % name))
	print("CAPTURED ", name)
