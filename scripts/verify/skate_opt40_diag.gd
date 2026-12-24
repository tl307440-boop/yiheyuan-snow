extends SceneTree
## Runtime facts for robe covering, Mixamo pose, GLB assets, ice/snow masks.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
const IceSurface := preload("res://scripts/world/ice_surface_query.gd")
const OUT := "D:/godot/颐和园/screenshots/realism"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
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
	if player == null:
		push_error("PlayerWalker missing")
		quit(1)
		return
	player.set_third_person(true)
	player.set_movement_enabled(false)
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.velocity = Vector3.ZERO
	await _wait_frames(10)

	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	_dump_mesh(mi, skel)
	_dump_assets(player, main)
	_dump_char(player, "WALK")
	await _shot(player, "skate_opt40_walk")

	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.set_movement_enabled(true)
	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _j in range(28):
		player.global_position.x = 5.0
		player.global_position.z = -74.2
		player.velocity = Vector3.ZERO
		if skate != null:
			skate.mode = SkateStateModule.Mode.GLIDE
		await physics_frame
		await process_frame
	_dump_char(player, "SKATE")
	_dump_pose(player, skel, "SKATE")
	_dump_shader(mi)
	if player.get_camera() != null:
		player.get_camera().current = true
	await _wait_frames(8)
	await _save_view("skate_opt40_3p_game")
	await _shot(player, "skate_opt40_skate")

	if player.motion != null:
		player.motion.debug_skip_skate_bones = true
	_lock_clear(player, 0.0)
	await _wait_frames(10)
	_dump_char(player, "SKIP0")
	await _shot(player, "skate_opt40_skip0")

	if player.motion != null:
		player.motion.debug_skip_skate_bones = false
	_lock_clear(player, 1.0)
	await _wait_frames(10)
	await _shot(player, "skate_opt40_clear1")

	print("SNOW ice76 ", IceSurface.snow_mask_at(5.0, -76.0))
	print("SNOW ice78 ", IceSurface.snow_mask_at(5.1, -78.6))
	print("SNOW shore ", IceSurface.snow_mask_at(8.55, -18.9))
	print("SNOW split ", IceSurface.snow_mask_at(6.4, -22.4))
	print("SNOW open ", IceSurface.snow_mask_at(-8.0, -90.0))
	print("OPT40_DIAG_DONE")
	quit(0)


func _dump_assets(player: Node, main: Node) -> void:
	print("BOARD_GLB ", player.find_child("StreetSkateboard", true, false) != null)
	print("FALLBACK ", player.find_child("FallbackDeck", true, false) != null)
	var board := player.find_child("StreetSkateboard", true, false)
	if board != null:
		print("BOARD_CHILDREN ", board.get_child_count())
		for c in board.get_children():
			print("BOARD_CHILD ", c.name, " ", c.get_class())
	var flock := main.find_child("LakeFlock", true, false) as MultiMeshInstance3D
	if flock != null and flock.multimesh != null and flock.multimesh.mesh != null:
		print("PIGEON_AABB ", flock.multimesh.mesh.get_aabb())
		print("PIGEON_SCALE ", flock.get("_mesh_scale"))
	if player.get("motion") != null:
		var motion: Node = player.motion
		print("SRC_READY ", motion.get("_src_ready"), " CLIP ", motion.get("_mixamo_clip"))
		var src_player: AnimationPlayer = motion.get("_src_player")
		if src_player != null:
			print("SRC_CLIPS ", src_player.get_animation_list())
		var src_skel: Skeleton3D = motion.get("_src_skel")
		if src_skel != null:
			print("SRC_BONES ", src_skel.get_bone_count())
			for i in mini(8, src_skel.get_bone_count()):
				print("SRC_BONE ", src_skel.get_bone_name(i))


func _dump_mesh(mi: MeshInstance3D, skel: Skeleton3D) -> void:
	if mi == null or mi.mesh == null:
		print("MESH missing")
		return
	print("MESH_NAME ", mi.name, " SURFACES ", mi.mesh.get_surface_count(), " AABB ", mi.mesh.get_aabb())
	print("MESH_PATH ", mi.get_path())
	print("SKIN ", mi.skin != null, " SKELETON ", mi.skeleton)
	if skel != null:
		print("BONE_COUNT ", skel.get_bone_count())
		for i in skel.get_bone_count():
			print("BONE ", i, " ", skel.get_bone_name(i), " parent=", skel.get_bone_parent(i))
	var arrays := mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	print("VERT_COUNT ", verts.size())
	var ymin := INF
	var ymax := -INF
	for v in verts:
		ymin = minf(ymin, v.y)
		ymax = maxf(ymax, v.y)
	print("REST_Y ", ymin, " ", ymax)


func _dump_char(player: Node3D, tag: String) -> void:
	var root := player.get_node_or_null("CharacterRoot") as Node3D
	if root != null:
		print(tag, " ROOT y=", root.position.y, " rot=", root.rotation_degrees)
	var cam := player.get_viewport().get_camera_3d()
	if cam != null:
		print(tag, " CAM ", cam.global_position, " fwd=", -cam.global_transform.basis.z)
	var board := player.find_child("StreetSkateboard", true, false) as Node3D
	print(tag, " BOARD_VIS ", board != null and board.is_visible_in_tree(), " pos=", board.global_position if board else Vector3.ZERO)


func _dump_pose(player: Node, skel: Skeleton3D, tag: String) -> void:
	if skel == null:
		return
	print(tag, " CLIP ", player.motion.get("_mixamo_clip") if player.motion else "")
	for bone in ["hips", "spine", "chest", "upper_arm_l", "upper_arm_r", "thigh_l", "shin_l", "foot_l", "foot_r", "hem_l", "train", "silk_l", "ribbon_l"]:
		var i := skel.find_bone(bone)
		if i >= 0:
			var p := skel.get_bone_global_pose(i)
			print(tag, " ", bone, " o=", p.origin)


func _dump_shader(mi: MeshInstance3D) -> void:
	if mi == null or mi.mesh == null:
		return
	for s in mi.mesh.get_surface_count():
		var mat := mi.get_surface_override_material(s)
		if mat is ShaderMaterial:
			var sm := mat as ShaderMaterial
			print("SHADER s", s, " clear=", sm.get_shader_parameter("skate_clear"), " origin=", sm.get_shader_parameter("skate_origin"), " body=", sm.get_shader_parameter("skate_body"), " axis=", sm.get_shader_parameter("skate_axis"))


func _lock_clear(player: Node, value: float) -> void:
	var model := player.get("_character_model") as Node
	if model != null:
		model.set_meta("debug_lock_clear", value)
	var stack: Array[Node] = [player]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mesh := n as MeshInstance3D
			if mesh.mesh != null:
				for s in mesh.mesh.get_surface_count():
					var mat := mesh.get_surface_override_material(s)
					if mat is ShaderMaterial:
						(mat as ShaderMaterial).set_shader_parameter("skate_clear", value)
		for c in n.get_children():
			stack.append(c)


func _shot(player: Node3D, tag: String) -> void:
	var cam := Camera3D.new()
	cam.fov = 42.0
	current_scene.add_child(cam)
	cam.global_position = player.global_position + Vector3(1.85, 0.72, 1.55)
	cam.look_at(player.global_position + Vector3(0.02, 0.28, 0.0), Vector3.UP)
	cam.current = true
	for _i in range(10):
		cam.current = true
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png("%s/%s.png" % [OUT, tag])
	print("SHOT ", tag)
	cam.queue_free()


func _save_view(tag: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png("%s/%s.png" % [OUT, tag])
	print("SHOT ", tag)


func _wait_frames(n: int) -> void:
	for _i in range(n):
		await process_frame
		await physics_frame
