extends SceneTree
## Isolate current robe / Mixamo / board / grind facts.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
var _out_dir := ProjectSettings.globalize_path("res://screenshots/realism")
var _player: WalkerController
var _skate: SkateStateModule
var _hold := ""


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
	_hide_ui(main)
	var atmo := main.get_node_or_null("AtmosphereRig")
	if atmo != null and atmo.has_method("set_preset"):
		atmo.call("set_preset", 0, true)
	_player = main.get_node_or_null("PlayerWalker") as WalkerController
	_skate = _player.get_node_or_null("SkateStateModule") as SkateStateModule
	var flock := main.find_child("LakeFlock", true, false)
	if flock != null:
		flock.set("capture_frozen", true)
	var qa := Camera3D.new()
	qa.fov = 36.0
	main.add_child(qa)

	_player.global_position = Vector3(5.0, -1.12, -74.2)
	_player.set_third_person(true)
	_player.set_movement_enabled(false)
	_hold = "walk"
	for _w in range(18):
		await physics_frame
		await process_frame
	_dump_mesh("WALK")
	_dump_bones("WALK")
	await _shot(qa, Vector3(-1.72, 1.12, -1.88), Vector3(0.0, 0.92, 0.0), "skate_opt84_iso_walk")

	_player.set_movement_enabled(true)
	if _skate != null:
		_skate.walk_tick_query()
		_skate.try_mount()
	_hold = "glide"
	for _j in range(36):
		_apply_hold()
		await physics_frame
		await process_frame
	_dump_mixamo()
	_dump_bones("GLIDE")
	await _shot(qa, Vector3(-2.15, 1.18, -2.25), Vector3(0.0, 0.55, 0.0), "skate_opt84_iso_glide")

	if _player.motion != null:
		_player.motion.debug_skip_skate_bones = true
	if _player._character_model != null:
		_player._character_model.set_meta("debug_lock_clear", 0.0)
	for _a in range(20):
		_apply_hold()
		await physics_frame
		await process_frame
	_dump_bones("SKIP_CLEAR0")
	await _shot(qa, Vector3(-2.15, 1.18, -2.25), Vector3(0.0, 0.55, 0.0), "skate_opt84_iso_skip_clear0")

	if _player._character_model != null:
		_player._character_model.set_meta("debug_lock_clear", 1.0)
	for _b in range(20):
		_apply_hold()
		await physics_frame
		await process_frame
	_dump_bones("SKIP_CLEAR1")
	await _shot(qa, Vector3(-2.15, 1.18, -2.25), Vector3(0.0, 0.55, 0.0), "skate_opt84_iso_skip_clear1")

	if _player.motion != null:
		_player.motion.debug_skip_skate_bones = false
	if _player._character_model != null:
		_player._character_model.set_meta("debug_lock_clear", 0.0)
	for _c in range(16):
		_apply_hold()
		await physics_frame
		await process_frame
	_dump_bones("BONES_CLEAR0")
	await _shot(qa, Vector3(-2.15, 1.18, -2.25), Vector3(0.0, 0.55, 0.0), "skate_opt84_iso_bones_clear0")

	if _player._character_model != null:
		_player._character_model.remove_meta("debug_lock_clear")
	_hold = "kickflip"
	if _skate != null:
		_skate.mode = SkateStateModule.Mode.TRICK
		_skate.set("_trick_name", "kickflip")
		_skate.set("_trick_t", 0.36)
		_skate.set("_trick_dur", 0.72)
	for _k in range(16):
		_apply_hold()
		await physics_frame
		await process_frame
	_dump_src()
	_dump_bones("KICK")
	await _shot(qa, Vector3(-2.35, 0.95, -2.25), Vector3(0.02, 0.40, 0.0), "skate_opt84_iso_kick")

	_hold = "grind"
	for _g in range(18):
		_apply_hold()
		await physics_frame
		await process_frame
	_dump_grind()
	await _cam_look(qa, Vector3(8.18, -0.18, -29.55), Vector3(9.52, -0.58, -30.40))
	await _save("skate_opt84_iso_grind")
	print("OPT84_ISO_DONE")
	quit(0)


func _apply_hold() -> void:
	if _player == null:
		return
	if _hold == "glide":
		if _skate != null and _skate.owns_movement():
			_skate.mode = SkateStateModule.Mode.GLIDE
		_player.global_position.x = 5.0
		_player.global_position.z = -74.2
		_player.velocity.x = 0.0
		_player.velocity.z = -0.4
	elif _hold == "kickflip" and _skate != null:
		_skate.mode = SkateStateModule.Mode.TRICK
		_skate.set("_trick_name", "kickflip")
		_skate.set("_trick_t", 0.36)
		_skate.set("_trick_dur", 0.72)
		_player.global_position = Vector3(5.0, -0.58, -74.2)
		_player.velocity = Vector3.ZERO
	elif _hold == "grind" and _skate != null:
		_skate.mode = SkateStateModule.Mode.GRIND
		_skate.set("_grind_a", Vector3(9.52, -1.2, -9.5))
		_skate.set("_grind_b", Vector3(9.52, -1.2, -49.8))
		_skate.set("_grind_top", -0.616)
		_skate.set("_grind_dir", Vector3(0.0, 0.0, -1.0))
		_player.global_position = Vector3(9.52, float(_skate.call("get_grind_ride_y")), -30.4)
		_player.velocity = Vector3(0.0, 0.0, -2.8)


func _shot(qa: Camera3D, offset: Vector3, look_off: Vector3, shot: String) -> void:
	var origin := _player.global_position
	await _cam_look(qa, origin + offset, origin + look_off)
	await _save(shot)


func _cam_look(qa: Camera3D, from: Vector3, to: Vector3) -> void:
	qa.global_position = from
	qa.look_at(to, Vector3.UP)
	qa.current = true
	for _i in range(8):
		_apply_hold()
		await physics_frame
		await process_frame


func _save(shot: String) -> void:
	for _i in range(4):
		_apply_hold()
		await physics_frame
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(_out_dir.path_join("%s.png" % shot))
	print("CAPTURED ", shot)


func _dump_mesh(tag: String) -> void:
	var mi := _player.find_child("WinterWalker", true, false) as MeshInstance3D
	if mi == null or mi.mesh == null:
		print(tag, " MESH_MISS")
		return
	print(tag, " SURF ", mi.mesh.get_surface_count(), " AABB ", mi.mesh.get_aabb(), " SKIN ", mi.skin != null)
	var fmt: int = mi.mesh.surface_get_format(0)
	print(tag, " CUSTOM0 ", (fmt & Mesh.ARRAY_FORMAT_CUSTOM0) != 0, " BONES ", (fmt & Mesh.ARRAY_FORMAT_BONES) != 0, " WEIGHTS ", (fmt & Mesh.ARRAY_FORMAT_WEIGHTS) != 0)
	var arrays: Array = mi.mesh.surface_get_arrays(0)
	print(tag, " VERTS ", (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())


func _dump_bones(tag: String) -> void:
	var skel := _player.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel == null:
		print(tag, " SKEL_MISS")
		return
	print(tag, " CLIP ", _player.motion._mixamo_clip if _player.motion else "", " SRC ", _player.motion._src_ready if _player.motion else false)
	for bone in ["hips", "spine", "chest", "head", "thigh_l", "shin_l", "foot_l", "foot_r", "hem_l", "train"]:
		var i := skel.find_bone(bone)
		if i < 0:
			print(tag, " MISS ", bone)
			continue
		var world := skel.global_transform * skel.get_bone_global_pose(i).origin
		print(tag, " ", bone, " REL ", world - _player.global_position)


func _dump_mixamo() -> void:
	if _player.motion == null:
		return
	var src: Skeleton3D = _player.motion._src_skel
	var player: AnimationPlayer = _player.motion._src_player
	print("SRC_SKEL ", src != null, " SRC_PLAYER ", player != null)
	if player != null:
		print("SRC_ANIMS ", player.get_animation_list())
		print("SRC_CUR ", player.current_animation, " PLAYING ", player.is_playing())
	if src != null:
		print("SRC_BONES ", src.get_bone_count())
		for i in src.get_bone_count():
			var n := src.get_bone_name(i)
			var p := src.get_bone_global_pose(i).origin
			if i < 8 or n.contains("Foot") or n.contains("Hips") or n.contains("Arm"):
				print("SRC_BONE ", n, " ", p)
	var dst := _player.find_child("Skeleton3D", true, false) as Skeleton3D
	if dst != null:
		print("DST_BONES")
		for i in dst.get_bone_count():
			print("DST ", dst.get_bone_name(i), " parent ", dst.get_bone_parent(i))


func _dump_src() -> void:
	if _player.motion == null or _player.motion._src_skel == null:
		print("SRC_DUMP_MISS")
		return
	var src: Skeleton3D = _player.motion._src_skel
	for bone in ["Hips", "LeftFoot", "RightFoot", "LeftArm", "Head"]:
		var i := src.find_bone(bone)
		if i < 0:
			print("SRC_MISS ", bone)
			continue
		print("KICK_SRC ", bone, " ", src.get_bone_global_pose(i).origin)


func _dump_grind() -> void:
	var mount := _player.find_child("SkateMount", true, false) as Node3D
	if mount == null:
		mount = _player.get_node_or_null("SkateMount") as Node3D
	print("GRIND_MOUNT ", mount.global_transform.basis.get_euler() if mount else Vector3.INF)
	var board := _player.find_child("skateboard_mesh", true, false) as MeshInstance3D
	if board != null and board.mesh != null:
		var box: AABB = board.global_transform * board.mesh.get_aabb()
		print("GRIND_DECK AABB ", box)
	var truck := _player.find_child("skateboard_truck_F_mesh", true, false) as MeshInstance3D
	var wheel := _player.find_child("skateboard_wheel_FL_mesh", true, false) as MeshInstance3D
	if truck != null and truck.mesh != null:
		var box: AABB = truck.global_transform * truck.mesh.get_aabb()
		print("GRIND_TRUCK ", box)
	if wheel != null and wheel.mesh != null:
		var box: AABB = wheel.global_transform * wheel.mesh.get_aabb()
		print("GRIND_WHEEL ", box)
	print("PLAYER_YAW ", _player.rotation.y, " HEADING ", _skate.heading_yaw if _skate else 0.0)


func _hide_ui(node: Node) -> void:
	if node is CanvasLayer:
		(node as CanvasLayer).visible = false
	for child in node.get_children():
		_hide_ui(child)
