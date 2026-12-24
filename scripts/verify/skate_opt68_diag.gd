extends SceneTree
## Runtime facts: walk vs skate mesh, bones, CUSTOM0, board/bird assets.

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
	qa.name = "SkateQaCam"
	qa.fov = 38.0
	main.add_child(qa)

	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.velocity = Vector3.ZERO
	player.set_third_person(true)
	player.set_movement_enabled(false)
	for _w in range(16):
		await physics_frame
		await process_frame
	_dump_mesh(player, "WALK")
	_dump_bones(player, "WALK")
	_dump_assets(player)
	await _shot_body(qa, player, "skate_opt68_walk_body")

	player.set_movement_enabled(true)
	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _j in range(36):
		_hold(player, skate)
		await physics_frame
		await process_frame
	_dump_mesh(player, "SKATE")
	_dump_bones(player, "SKATE")
	_dump_src(player, "SKATE")
	await _shot_body(qa, player, "skate_opt68_skate_body")
	await _shot_close(qa, player, "skate_opt68_skate_close")

	if player.get_node_or_null("CharacterRoot") != null:
		var model := _model(player)
		if model != null:
			model.set_meta("debug_lock_clear", 0.0)
	if player.motion != null:
		player.motion.debug_skip_skate_bones = true
	for _k in range(16):
		_hold(player, skate)
		await physics_frame
		await process_frame
	_dump_mesh(player, "NOBONES_CLEAR0")
	_dump_bones(player, "NOBONES_CLEAR0")
	await _shot_body(qa, player, "skate_opt68_nobones_clear0")

	print("skate_opt68_DIAG_DONE")
	quit(0)


func _hold(player: WalkerController, skate: SkateStateModule) -> void:
	if skate != null:
		skate.mode = SkateStateModule.Mode.GLIDE
	player.global_position.x = 5.0
	player.global_position.z = -74.2
	player.velocity.x = 0.0
	player.velocity.z = 0.0


func _model(player: WalkerController) -> Node:
	var root_n := player.get_node_or_null("CharacterRoot")
	if root_n == null:
		return null
	if root_n.get_child_count() > 0:
		return root_n.get_child(0)
	return root_n


func _dump_mesh(player: WalkerController, tag: String) -> void:
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	if mi == null or mi.mesh == null:
		print(tag, " MESH missing")
		return
	print(tag, " MI_POS ", mi.global_position, " AABB ", mi.get_aabb(), " SKIN ", mi.skin != null, " SKEL ", mi.get_skeleton_path())
	print(tag, " SURF ", mi.mesh.get_surface_count(), " FORMAT0 ", mi.mesh.surface_get_format(0))
	var arrays: Array = mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var custom = arrays[Mesh.ARRAY_CUSTOM0]
	var bones = arrays[Mesh.ARRAY_BONES]
	var weights = arrays[Mesh.ARRAY_WEIGHTS]
	print(tag, " VERTS ", verts.size(), " BONES_TYPE ", typeof(bones), " WEIGHTS_TYPE ", typeof(weights), " CUSTOM_TYPE ", typeof(custom))
	if custom is PackedFloat32Array:
		var c: PackedFloat32Array = custom
		var ymin := 999.0
		var ymax := -999.0
		var mismatch := 0
		for i in verts.size():
			var rest := Vector3(c[i * 3], c[i * 3 + 1], c[i * 3 + 2])
			ymin = minf(ymin, rest.y)
			ymax = maxf(ymax, rest.y)
			if rest.distance_to(verts[i]) > 0.0001:
				mismatch += 1
		print(tag, " CUSTOM0 y ", ymin, "..", ymax, " mismatch_vs_rest_verts ", mismatch, " floats ", c.size())
	var mat := mi.get_surface_override_material(0)
	if mat is ShaderMaterial:
		var sm := mat as ShaderMaterial
		print(tag, " CLEAR ", sm.get_shader_parameter("skate_clear"), " REST ", sm.get_shader_parameter("skate_rest_ready"), " BODY ", sm.get_shader_parameter("skate_body"), " ORIGIN ", sm.get_shader_parameter("skate_origin"))
	var aabb := mi.get_aabb()
	print(tag, " AABB_SIZE ", aabb.size, " AABB_POS ", aabb.position)


func _dump_bones(player: WalkerController, tag: String) -> void:
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel == null:
		print(tag, " SKEL missing")
		return
	print(tag, " SKEL_POS ", skel.global_position, " BONES ", skel.get_bone_count())
	for bone in ["hips", "spine", "chest", "head", "upper_arm_l", "upper_arm_r", "thigh_l", "shin_l", "foot_l", "foot_r", "hem_l", "hem_r", "train", "ribbon_l"]:
		var i := skel.find_bone(bone)
		if i < 0:
			print(tag, " BONE_MISSING ", bone)
			continue
		var pose := skel.get_bone_global_pose(i)
		var world := skel.global_transform * pose.origin
		print(tag, " BONE ", bone, " local ", pose.origin, " world ", world, " scale ", pose.basis.get_scale())
	var board := player.find_child("StreetSkateboard", true, false) as Node3D
	var fallback := player.find_child("FallbackDeck", true, false)
	print(tag, " BOARD_GLB ", board != null, " FALLBACK ", fallback != null, " BOARD_POS ", board.global_position if board else Vector3.ZERO)
	print(tag, " PLAYER ", player.global_position, " CLIP ", player.motion.get("_mixamo_clip") if player.motion else "", " SRC ", player.motion.get("_src_ready") if player.motion else false)


func _dump_src(player: WalkerController, tag: String) -> void:
	var src := player.find_child("SkateSourceRig", true, false)
	if src == null:
		print(tag, " SRC_RIG missing")
		return
	var skel := src.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel == null:
		print(tag, " SRC_SKEL missing")
		return
	print(tag, " SRC_BONES ", skel.get_bone_count())
	for bone in ["Hips", "Spine1", "Chest", "Head", "LeftArm", "LeftFoot", "RightFoot", "LeftShin"]:
		var i := skel.find_bone(bone)
		if i < 0:
			print(tag, " SRC_MISSING ", bone)
			continue
		print(tag, " SRC ", bone, " rest ", skel.get_bone_global_rest(i).origin, " pose ", skel.get_bone_global_pose(i).origin)


func _dump_assets(player: WalkerController) -> void:
	print("GLB_BOARD ", ResourceLoader.exists("res://assets/models/props/street_skateboard.glb"))
	print("GLB_PIGEON ", ResourceLoader.exists("res://assets/models/creatures/city_pigeon.glb"))
	var flock := current_scene.find_child("LakeFlock", true, false) as MultiMeshInstance3D
	if flock != null and flock.multimesh != null and flock.multimesh.mesh != null:
		var mesh := flock.multimesh.mesh
		print("PIGEON_MESH ", mesh.get_class(), " SURF ", mesh.get_surface_count(), " AABB ", mesh.get_aabb())
		if mesh.get_surface_count() > 0:
			var mat := mesh.surface_get_material(0)
			print("PIGEON_MAT ", mat.get_class() if mat else "none")
			if mat is ShaderMaterial:
				print("PIGEON_SHADER ", (mat as ShaderMaterial).shader.resource_path if (mat as ShaderMaterial).shader else "none")
				print("PIGEON_ALBEDO ", (mat as ShaderMaterial).get_shader_parameter("albedo_texture") != null)
	var board := player.find_child("StreetSkateboard", true, false)
	print("BOARD_NODE_AT_WALK ", board != null)


func _shot_body(cam: Camera3D, player: Node3D, tag: String) -> void:
	cam.global_position = player.global_position + Vector3(-1.55, 1.05, -1.72)
	cam.look_at(player.global_position + Vector3(0.0, 0.82, 0.0), Vector3.UP)
	cam.current = true
	for _i in range(10):
		cam.current = true
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(_out_dir.path_join("%s.png" % tag))
	print("CAPTURED ", tag)


func _shot_close(cam: Camera3D, player: Node3D, tag: String) -> void:
	cam.global_position = player.global_position + Vector3(1.85, 0.78, 1.95)
	cam.look_at(player.global_position + Vector3(0.02, 0.32, 0.0), Vector3.UP)
	cam.current = true
	for _i in range(10):
		cam.current = true
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(_out_dir.path_join("%s.png" % tag))
	print("CAPTURED ", tag)
