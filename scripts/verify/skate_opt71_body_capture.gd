extends SceneTree
## Full-body 3P framing so Mixamo crouch, arms and kickflip are readable.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
var _out_dir := ProjectSettings.globalize_path("res://screenshots/realism")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_out_dir)
	var packed := load(MAIN_SCENE_PATH) as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(28):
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
	var qa := Camera3D.new()
	qa.fov = 42.0
	main.add_child(qa)

	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _j in range(36):
		_hold(player, skate)
		await physics_frame
		await process_frame
	print("GLIDE CLIP ", player.motion.get("_mixamo_clip") if player.motion else "", " SRC ", player.motion.get("_src_ready") if player.motion else false)
	await _shot(qa, player, Vector3(-2.15, 1.35, -2.35), Vector3(0.0, 0.92, 0.0), "skate_opt71_body_glide")
	await _shot(qa, player, Vector3(2.15, 1.28, 2.20), Vector3(0.0, 0.88, 0.0), "skate_opt71_body_glide_front")
	if player.get_camera() != null:
		player.get_camera().current = true
	await _save("skate_opt71_body_game")
	qa.current = true

	if skate != null:
		skate.mode = SkateStateModule.Mode.GLIDE
		skate.call("_do_ollie")
		for _e in range(8):
			player.global_position.x = 5.0
			player.global_position.z = -74.2
			await physics_frame
			await process_frame
		skate.set("_air_used_trick", false)
		skate.call("_begin_trick")
		skate.set("_trick_name", "kickflip")
		for _f in range(18):
			skate.mode = SkateStateModule.Mode.TRICK
			skate.set("_trick_name", "kickflip")
			skate.set("_trick_t", 0.36)
			player.global_position.x = 5.0
			player.global_position.z = -74.2
			player.velocity.x = 0.0
			player.velocity.z = 0.0
			await physics_frame
			await process_frame
		print("KICK CLIP ", player.motion.get("_mixamo_clip") if player.motion else "", " TRICK ", skate.get("_trick_name"), " T ", skate.get("_trick_t"))
		_dump_bones(player, "KICK")
		await _shot(qa, player, Vector3(-2.20, 1.42, -2.30), Vector3(0.0, 0.95, 0.0), "skate_opt71_body_kickflip")
		await _shot(qa, player, Vector3(2.10, 1.30, 2.15), Vector3(0.0, 0.90, 0.0), "skate_opt71_body_kickflip_front")

	print("skate_opt71_BODY_DONE")
	quit(0)


func _hold(player: WalkerController, skate: SkateStateModule) -> void:
	if skate != null and skate.owns_movement():
		skate.mode = SkateStateModule.Mode.GLIDE
	player.global_position.x = 5.0
	player.global_position.z = -74.2
	player.velocity.x = 0.0
	player.velocity.z = -0.4


func _dump_bones(player: WalkerController, tag: String) -> void:
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel == null:
		return
	for bone in ["hips", "head", "foot_l", "foot_r", "hand_l", "hand_r", "thigh_l", "shin_l"]:
		var i := skel.find_bone(bone)
		if i < 0:
			continue
		print(tag, " BONE ", bone, " local=", skel.get_bone_global_pose(i).origin)


func _shot(cam: Camera3D, player: Node3D, offset: Vector3, look: Vector3, name: String) -> void:
	cam.global_position = player.global_position + offset
	cam.look_at(player.global_position + look, Vector3.UP)
	cam.current = true
	for _i in range(8):
		await process_frame
	await _save(name)


func _save(shot_name: String) -> void:
	await process_frame
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(_out_dir.path_join(shot_name + ".png"))
	print("SAVED ", shot_name)
