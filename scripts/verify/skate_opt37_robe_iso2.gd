extends SceneTree
## Clean isolate: walk yaw, skate with yaw forced, skate_clear.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
var _out_dir := "D:/godot/颐和园/screenshots/realism"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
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
	qa.fov = 42.0
	main.add_child(qa)
	var model := player.find_child("winter_performer", true, false)

	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(false)
	player.velocity = Vector3.ZERO
	for _w in range(12):
		await process_frame
	await _shot(qa, player, "skate_opt37_iso2_walk")

	var root_n := player.get_node_or_null("CharacterRoot") as Node3D
	if root_n != null:
		root_n.rotation.y = deg_to_rad(78.0)
	for _y in range(8):
		if root_n != null:
			root_n.rotation.y = deg_to_rad(78.0)
		await process_frame
	await _shot(qa, player, "skate_opt37_iso2_walk_yaw78")
	print("WALK_YAW78 ", root_n.rotation.y if root_n else -1.0)

	if root_n != null:
		root_n.rotation.y = 0.0
	player.set_movement_enabled(true)
	if model != null:
		model.set_meta("debug_lock_clear", 0.0)
	player.motion.debug_skip_skate_bones = true
	skate.walk_tick_query()
	skate.try_mount()
	for _j in range(16):
		player.global_position.x = 5.0
		player.global_position.z = -74.2
		player.velocity = Vector3.ZERO
		skate.mode = SkateStateModule.Mode.GLIDE
		if root_n != null:
			root_n.rotation.y = 0.0
		await physics_frame
		await process_frame
		if root_n != null:
			root_n.rotation.y = 0.0
	player.set_movement_enabled(false)
	if root_n != null:
		root_n.rotation.y = 0.0
	await process_frame
	if root_n != null:
		root_n.rotation.y = 0.0
	print("SKATE_YAW0 ", root_n.rotation.y if root_n else -1.0, " HIPS ", _hips(player), " CLEARLOCK")
	await _shot(qa, player, "skate_opt37_iso2_skate_yaw0")

	print("ISO2_DONE")
	quit(0)


func _hips(player: WalkerController) -> float:
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel == null:
		return -1.0
	return skel.get_bone_pose_position(skel.find_bone("hips")).y


func _shot(qa: Camera3D, player: WalkerController, tag: String) -> void:
	qa.global_position = player.global_position + Vector3(1.55, 0.85, 2.15)
	qa.look_at(player.global_position + Vector3(0.0, 0.85, 0.0), Vector3.UP)
	qa.current = true
	for _i in range(8):
		qa.current = true
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(_out_dir.path_join("%s.png" % tag))
	print("CAPTURED ", tag)
