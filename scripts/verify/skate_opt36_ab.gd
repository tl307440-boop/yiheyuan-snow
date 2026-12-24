extends SceneTree
## A/B: skip Mixamo bones, identity retarget, full retarget, shader off.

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
	for _i in range(18):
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
	qa.name = "SkateQaCam"
	qa.fov = 46.0
	main.add_child(qa)

	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	if player.has_method("set_look_angles"):
		player.call("set_look_angles", player.rotation.y, deg_to_rad(-28.0))
	skate.walk_tick_query()
	skate.try_mount()
	await _hold(player, skate, 24)

	player.motion.debug_skip_skate_bones = true
	player.motion.debug_identity_retarget = false
	await _hold(player, skate, 10)
	await _shot(qa, player, "skate_opt36_ab_skip_bones")

	player.motion.debug_skip_skate_bones = false
	player.motion.debug_identity_retarget = true
	await _hold(player, skate, 12)
	await _shot(qa, player, "skate_opt36_ab_identity")

	player.motion.debug_identity_retarget = false
	await _hold(player, skate, 12)
	await _shot(qa, player, "skate_opt36_ab_full")

	var model := player.find_child("winter_performer", true, false)
	if model != null:
		model.set_meta("debug_lock_clear", 0.0)
	await _hold(player, skate, 10)
	await _shot(qa, player, "skate_opt36_ab_clear0")
	if model != null:
		model.set_meta("debug_lock_clear", 1.0)

	print("AB_DONE clip=", player.motion.get("_mixamo_clip"))
	quit(0)


func _hold(player: WalkerController, skate: SkateStateModule, frames: int) -> void:
	for _i in range(frames):
		player.global_position.x = 5.0
		player.global_position.z = -74.2
		player.velocity.x = 0.0
		player.velocity.z = 0.0
		skate.mode = SkateStateModule.Mode.GLIDE
		await physics_frame
		await process_frame


func _shot(qa: Camera3D, player: WalkerController, tag: String) -> void:
	qa.global_position = player.global_position + Vector3(1.85, 0.72, 2.05)
	qa.look_at(player.global_position + Vector3(0.04, 0.28, 0.0), Vector3.UP)
	qa.current = true
	for _i in range(10):
		qa.current = true
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	var path := _out_dir.path_join("%s.png" % tag)
	img.save_png(path)
	print("CAPTURED ", path)
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel != null:
		print(tag, " HEAD ", (skel.global_transform * skel.get_bone_global_pose(skel.find_bone("head")).origin).y - player.global_position.y,
			" HAND ", (skel.global_transform * skel.get_bone_global_pose(skel.find_bone("hand_l")).origin).y - player.global_position.y,
			" FOOT ", (skel.global_transform * skel.get_bone_global_pose(skel.find_bone("foot_l")).origin).y - player.global_position.y)
