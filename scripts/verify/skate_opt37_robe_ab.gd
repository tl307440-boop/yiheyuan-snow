extends SceneTree
## Isolate robe shred: tree off, hem lift, Mixamo, shader.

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
	qa.fov = 42.0
	main.add_child(qa)
	var model := player.find_child("winter_performer", true, false)

	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	player.motion.debug_skip_skate_bones = true
	player.motion.debug_keep_tree = true
	if model != null:
		model.set_meta("debug_lock_clear", 0.0)
	skate.walk_tick_query()
	skate.try_mount()
	await _hold(player, skate, 20)
	await _shot(qa, player, "skate_opt37_ab_tree_idle")
	_dump(player, "TREE_IDLE")

	player.motion.debug_keep_tree = false
	player.motion.debug_skip_skate_bones = true
	await _hold(player, skate, 16)
	await _shot(qa, player, "skate_opt37_ab_tree_off")
	_dump(player, "TREE_OFF")

	player.motion.debug_keep_tree = true
	player.motion.debug_skip_skate_bones = false
	player.motion.debug_identity_retarget = true
	await _hold(player, skate, 16)
	await _shot(qa, player, "skate_opt37_ab_identity_tree")
	_dump(player, "IDENTITY_TREE")

	print("ROBE_AB_DONE")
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


func _dump(player: WalkerController, tag: String) -> void:
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	print(tag, " TREE ", player.motion.tree.active, " SKIP ", player.motion.debug_skip_skate_bones, " KEEP ", player.motion.debug_keep_tree)
	if skel != null:
		var hem := skel.find_bone("hem_l")
		print(tag, " HEM ", skel.get_bone_pose_position(hem), " HIPS ", skel.get_bone_pose_position(skel.find_bone("hips")))


func _shot(qa: Camera3D, player: WalkerController, tag: String) -> void:
	qa.global_position = player.global_position + Vector3(1.85, 0.72, 2.05)
	qa.look_at(player.global_position + Vector3(0.04, 0.28, 0.0), Vector3.UP)
	qa.current = true
	for _i in range(10):
		qa.current = true
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(_out_dir.path_join("%s.png" % tag))
	print("CAPTURED ", tag)
