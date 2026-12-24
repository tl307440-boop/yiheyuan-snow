extends SceneTree
## Shrink cloth bones so boots/legs can be checked against the deck.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var out_dir := ProjectSettings.globalize_path("res://screenshots/realism")
	var packed := load(MAIN_SCENE_PATH) as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(28):
		await process_frame
	var atmo := main.get_node_or_null("AtmosphereRig")
	if atmo != null and atmo.has_method("set_preset"):
		atmo.call("set_preset", 0, true)
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	var cam := Camera3D.new()
	cam.fov = 34.0
	main.add_child(cam)
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	skate.walk_tick_query()
	skate.try_mount()
	player._character_model.set_meta("debug_lock_clear", 0.0)
	for _j in range(24):
		skate.mode = SkateStateModule.Mode.GLIDE
		player.global_position.x = 5.0
		player.global_position.z = -74.2
		await physics_frame
		await process_frame
	var rig := player.find_child("Skeleton3D", true, false) as Skeleton3D
	print("BONES ", rig.get_bone_count())
	for i in rig.get_bone_count():
		print("  ", rig.get_bone_name(i))
	for bone in ["hem_l", "hem_r", "train", "ribbon_l", "ribbon_r", "silk_l", "silk_r"]:
		var idx := rig.find_bone(bone)
		if idx >= 0:
			rig.set_bone_pose_scale(idx, Vector3(0.02, 0.02, 0.02))
	rig.force_update_all_bone_transforms()
	for _k in range(4):
		await process_frame
		for bone in ["hem_l", "hem_r", "train", "ribbon_l", "ribbon_r", "silk_l", "silk_r"]:
			var idx := rig.find_bone(bone)
			if idx >= 0:
				rig.set_bone_pose_scale(idx, Vector3(0.02, 0.02, 0.02))
	cam.current = true
	cam.global_position = player.global_position + Vector3(-1.35, 0.72, -1.45)
	cam.look_at(player.global_position + Vector3(0.0, 0.42, 0.0), Vector3.UP)
	for _m in range(6):
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out_dir.path_join("skate_opt93_legs.png"))
	cam.global_position = player.global_position + Vector3(-0.78, 0.38, -0.92)
	cam.look_at(player.global_position + Vector3(0.02, 0.18, 0.0), Vector3.UP)
	for _n in range(6):
		await process_frame
		for bone in ["hem_l", "hem_r", "train", "ribbon_l", "ribbon_r", "silk_l", "silk_r"]:
			var idx := rig.find_bone(bone)
			if idx >= 0:
				rig.set_bone_pose_scale(idx, Vector3(0.02, 0.02, 0.02))
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out_dir.path_join("skate_opt93_legs_feet.png"))
	print("skate_opt93_LEGS_DONE")
	quit(0)
