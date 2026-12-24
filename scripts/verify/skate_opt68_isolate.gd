extends SceneTree
## Isolate robe shredding: shader clear vs skate bones vs foot IK.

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
	var qa := Camera3D.new()
	qa.fov = 38.0
	main.add_child(qa)
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _j in range(28):
		_hold(player, skate)
		await physics_frame
		await process_frame

	await _case(qa, player, skate, "SKIP_CLEAR1", true, 1.0, false)
	await _case(qa, player, skate, "BONES_CLEAR0", false, 0.0, false)
	await _case(qa, player, skate, "IDENTITY_CLEAR0", false, 0.0, true)
	print("skate_opt68_ISOLATE_DONE")
	quit(0)


func _case(cam: Camera3D, player: WalkerController, skate: SkateStateModule, tag: String, skip_bones: bool, clear: float, identity: bool) -> void:
	var model := _model(player)
	if model != null:
		model.set_meta("debug_lock_clear", clear)
	if player.motion != null:
		player.motion.debug_skip_skate_bones = skip_bones
		player.motion.debug_identity_retarget = identity
	for _i in range(14):
		_hold(player, skate)
		await physics_frame
		await process_frame
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	var sm := mi.get_surface_override_material(0) as ShaderMaterial if mi != null else null
	print(tag, " CLEAR ", sm.get_shader_parameter("skate_clear") if sm else -1, " SKIP ", skip_bones, " ID ", identity)
	_dump_legs(player, tag)
	cam.global_position = player.global_position + Vector3(-1.55, 1.05, -1.72)
	cam.look_at(player.global_position + Vector3(0.0, 0.82, 0.0), Vector3.UP)
	cam.current = true
	for _k in range(10):
		_hold(player, skate)
		cam.current = true
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(_out_dir.path_join("skate_opt68_%s.png" % tag.to_lower()))
	print("CAPTURED ", tag)


func _hold(player: WalkerController, skate: SkateStateModule) -> void:
	if skate != null:
		skate.mode = SkateStateModule.Mode.GLIDE
	player.global_position.x = 5.0
	player.global_position.z = -74.2
	player.velocity.x = 0.0
	player.velocity.z = 0.0


func _model(player: WalkerController) -> Node:
	var root_n := player.get_node_or_null("CharacterRoot")
	if root_n != null and root_n.get_child_count() > 0:
		return root_n.get_child(0)
	return root_n


func _dump_legs(player: WalkerController, tag: String) -> void:
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel == null:
		return
	for bone in ["hips", "thigh_l", "shin_l", "foot_l", "foot_r"]:
		var i := skel.find_bone(bone)
		if i >= 0:
			print(tag, " ", bone, " ", skel.get_bone_global_pose(i).origin, " q ", skel.get_bone_pose_rotation(i))
