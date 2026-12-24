extends SceneTree
## Isolate skate robe shred: yaw, camera, mesh visibility.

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
	qa.name = "SkateQaCam"
	qa.fov = 42.0
	main.add_child(qa)
	var model := player.find_child("winter_performer", true, false)
	if model != null:
		model.set_meta("debug_lock_clear", 0.0)
	player.motion.debug_skip_skate_bones = true

	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	skate.walk_tick_query()
	skate.try_mount()
	await _hold(player, skate, 18)
	_dump(player, "MOUNTED")

	var root_n := player.get_node_or_null("CharacterRoot") as Node3D
	if root_n != null:
		root_n.rotation.y = 0.0
	await _hold_keep_yaw(player, skate, 8, 0.0)
	await _shot(qa, player, "skate_opt37_iso_yaw0", true)
	_dump(player, "YAW0")

	await _hold_keep_yaw(player, skate, 8, deg_to_rad(78.0))
	await _shot(qa, player, "skate_opt37_iso_yaw78", true)
	_dump(player, "YAW78")

	await _shot_walkcam(qa, player, "skate_opt37_iso_yaw78_walkcam")

	print("ISO_DONE")
	quit(0)


func _hold(player: WalkerController, skate: SkateStateModule, frames: int) -> void:
	for _i in range(frames):
		player.global_position.x = 5.0
		player.global_position.z = -74.2
		player.velocity = Vector3.ZERO
		skate.mode = SkateStateModule.Mode.GLIDE
		await physics_frame
		await process_frame


func _hold_keep_yaw(player: WalkerController, skate: SkateStateModule, frames: int, yaw: float) -> void:
	var root_n := player.get_node_or_null("CharacterRoot") as Node3D
	for _i in range(frames):
		player.global_position.x = 5.0
		player.global_position.z = -74.2
		player.velocity = Vector3.ZERO
		skate.mode = SkateStateModule.Mode.GLIDE
		if root_n != null:
			root_n.rotation.y = yaw
		await physics_frame
		await process_frame
		if root_n != null:
			root_n.rotation.y = yaw


func _dump(player: WalkerController, tag: String) -> void:
	var root_n := player.get_node_or_null("CharacterRoot") as Node3D
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	var skate_mi := player.find_child("WinterWalkerSkate", true, false) as MeshInstance3D
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	print(tag, " ROOT_YAW ", root_n.rotation.y if root_n else -99.0, " ROOT_POS ", root_n.position if root_n else Vector3.ZERO)
	print(tag, " WALK_VIS ", mi.visible if mi else false, " SKATE_VIS ", skate_mi.visible if skate_mi else false)
	if mi != null:
		print(tag, " MESH_G ", mi.global_transform.origin, " MESH_SCALE ", mi.global_transform.basis.get_scale())
	if skel != null:
		print(tag, " SKEL_G ", skel.global_transform.origin, " SKEL_SCALE ", skel.global_transform.basis.get_scale(), " HIPS ", skel.get_bone_pose_position(skel.find_bone("hips")))
	var meshes := 0
	if player.find_child("winter_performer", true, false) != null:
		var stack: Array[Node] = [player.find_child("winter_performer", true, false)]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			if n is MeshInstance3D and (n as MeshInstance3D).visible:
				meshes += 1
				print(tag, " VIS_MESH ", n.name)
			for c in n.get_children():
				stack.append(c)
	print(tag, " VIS_MESH_COUNT ", meshes)


func _shot(qa: Camera3D, player: WalkerController, tag: String, skate_cam: bool) -> void:
	if skate_cam:
		qa.global_position = player.global_position + Vector3(1.85, 0.72, 2.05)
		qa.look_at(player.global_position + Vector3(0.04, 0.28, 0.0), Vector3.UP)
	qa.current = true
	for _i in range(8):
		qa.current = true
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(_out_dir.path_join("%s.png" % tag))
	print("CAPTURED ", tag)


func _shot_walkcam(qa: Camera3D, player: WalkerController, tag: String) -> void:
	qa.global_position = player.global_position + Vector3(1.55, 0.85, 2.15)
	qa.look_at(player.global_position + Vector3(0.0, 0.85, 0.0), Vector3.UP)
	qa.current = true
	for _i in range(8):
		qa.current = true
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(_out_dir.path_join("%s.png" % tag))
	print("CAPTURED ", tag)
