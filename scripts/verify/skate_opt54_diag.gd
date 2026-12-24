extends SceneTree
## Isolate remaining skate defects: robe shred, Mixamo kickflip, pigeon mesh.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
var _out_dir := ProjectSettings.globalize_path("res://screenshots/realism")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_out_dir)
	_dump_pigeons()
	_dump_mixamo()
	var packed := load(MAIN_SCENE_PATH) as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(24):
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
	qa.fov = 40.0
	main.add_child(qa)
	var flock := main.find_child("LakeFlock", true, false)
	if flock != null:
		flock.set("capture_frozen", true)

	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	skate.walk_tick_query()
	skate.try_mount()
	for _j in range(36):
		_hold(player, skate)
		await physics_frame
		await process_frame
	_dump_state(player, skate, "BASE")
	await _shot(qa, player, "skate_opt54_base")

	_set_clear(player, 0.0)
	if player.motion != null:
		player.motion.debug_skip_skate_bones = true
	for _a in range(10):
		_hold(player, skate)
		await physics_frame
		await process_frame
	await _shot(qa, player, "skate_opt54_clear0_nobones")

	if player.motion != null:
		player.motion.debug_skip_skate_bones = false
	_set_clear(player, 0.0)
	for _b in range(12):
		_hold(player, skate)
		await physics_frame
		await process_frame
	await _shot(qa, player, "skate_opt54_clear0_bones")

	_set_clear(player, 1.0)
	if player.motion != null:
		player.motion.debug_skip_skate_bones = true
	for _c in range(12):
		_hold(player, skate)
		await physics_frame
		await process_frame
	await _shot(qa, player, "skate_opt54_clear1_nobones")

	if player.motion != null:
		player.motion.debug_skip_skate_bones = false
	_lock_clear(player, -1.0)
	skate.mode = SkateStateModule.Mode.GLIDE
	skate.call("_do_ollie")
	for _e in range(6):
		_hold_xz(player)
		await physics_frame
		await process_frame
	skate.set("_air_used_trick", false)
	skate.call("_begin_trick")
	skate.set("_trick_name", "kickflip")
	for _f in range(16):
		_hold_xz(player)
		skate.mode = SkateStateModule.Mode.TRICK
		skate.set("_trick_name", "kickflip")
		await physics_frame
		await process_frame
	_dump_state(player, skate, "KICK")
	_dump_src_kick(player)
	await _shot(qa, player, "skate_opt54_kick")

	print("SKATE_OPT54_DIAG_DONE")
	quit(0)


func _dump_pigeons() -> void:
	for path in [
		"res://assets/models/creatures/city_pigeon.glb",
		"res://assets/models/creatures/_candidates/innerscene_urban_pigeon.glb",
		"res://assets/models/creatures/_candidates/city_pigeon_redownload.glb",
	]:
		if not ResourceLoader.exists(path):
			print("PIGEON_MISSING ", path)
			continue
		var packed := load(path) as PackedScene
		if packed == null:
			print("PIGEON_LOAD_FAIL ", path)
			continue
		var inst := packed.instantiate()
		var mi := _find_mesh(inst)
		if mi == null or mi.mesh == null:
			print("PIGEON_NOMESH ", path)
			inst.free()
			continue
		var aabb := mi.mesh.get_aabb()
		var mat := mi.get_active_material(0)
		var albedo := ""
		var nrm := ""
		if mat is BaseMaterial3D:
			var bm := mat as BaseMaterial3D
			albedo = str(bm.albedo_texture.resource_path) if bm.albedo_texture != null else "none"
			nrm = str(bm.normal_texture.resource_path) if bm.normal_texture != null else "none"
			print("PIGEON ", path, " AABB ", aabb.size, " SURF ", mi.mesh.get_surface_count(), " VERTS ", _vert_count(mi.mesh), " ALBEDO ", albedo, " NRM ", nrm, " METAL ", bm.metallic, " ROUGH ", bm.roughness)
		else:
			print("PIGEON ", path, " AABB ", aabb.size, " MAT ", mat)
		inst.free()


func _dump_mixamo() -> void:
	for path in [
		"res://assets/animations/mixamo/skate_idle.glb",
		"res://assets/animations/mixamo/skate_kickflip.glb",
		"res://assets/animations/mixamo/skate_ollie.glb",
		"res://assets/animations/mixamo/skate_grind.glb",
	]:
		if not ResourceLoader.exists(path):
			print("MIXAMO_MISSING ", path)
			continue
		var packed := load(path) as PackedScene
		var inst := packed.instantiate()
		var ap := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
		var skel := inst.find_child("Skeleton3D", true, false) as Skeleton3D
		print("MIXAMO ", path, " ANIMS ", ap.get_animation_list() if ap != null else [], " BONES ", skel.get_bone_count() if skel != null else -1)
		if ap != null and skel != null and ap.get_animation_list().size() > 0:
			var clip := String(ap.get_animation_list()[0])
			ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
			ap.play(clip)
			var anim := ap.get_animation(clip)
			var length := anim.length if anim != null else 0.0
			var foot := skel.find_bone("LeftFoot")
			if foot < 0:
				foot = skel.find_bone("mixamorig:LeftFoot")
			var samples := [0.0, 0.25, 0.5, 0.75, 1.0]
			for u in samples:
				ap.seek(float(u) * length, true)
				ap.advance(0.0)
				skel.force_update_all_bone_transforms()
				var fy := skel.get_bone_global_pose(foot).origin.y if foot >= 0 else -1.0
				var hips := skel.find_bone("Hips")
				if hips < 0:
					hips = skel.find_bone("mixamorig:Hips")
				var hy := skel.get_bone_global_pose(hips).origin.y if hips >= 0 else -1.0
				print("MIXAMO_SAMPLE ", path.get_file(), " u=", u, " footY=", fy, " hipsY=", hy)
		inst.free()


func _dump_src_kick(player: WalkerController) -> void:
	if player.motion == null:
		return
	var src := player.find_child("SkateSourceRig", true, false)
	if src == null:
		print("SRC_RIG missing")
		return
	var skel := src.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel == null:
		print("SRC_SKEL missing")
		return
	for bone in ["LeftFoot", "RightFoot", "Hips", "LeftArm"]:
		var i := skel.find_bone(bone)
		if i >= 0:
			print("SRC ", bone, " ", skel.get_bone_global_pose(i).origin)
	var dst := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if dst != null:
		for bone in ["foot_l", "foot_r", "hips", "upper_arm_l", "shin_l"]:
			var i := dst.find_bone(bone)
			if i >= 0:
				print("DST ", bone, " ", dst.get_bone_global_pose(i).origin)


func _dump_state(player: WalkerController, skate: SkateStateModule, tag: String) -> void:
	print(tag, " MODE ", skate.mode, " TRICK ", skate.get_pose_state().get("trick", ""), " CLIP ", player.motion.get("_mixamo_clip") if player.motion else "", " SRC ", player.motion.get("_src_ready") if player.motion else false)
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	if mi != null:
		var mat := mi.get_surface_override_material(0)
		if mat is ShaderMaterial:
			print(tag, " CLEAR ", (mat as ShaderMaterial).get_shader_parameter("skate_clear"))
	print(tag, " BOARD ", player.find_child("StreetSkateboard", true, false) != null, " FALLBACK ", player.find_child("FallbackDeck", true, false) != null)


func _set_clear(player: WalkerController, value: float) -> void:
	_lock_clear(player, value)


func _lock_clear(player: WalkerController, value: float) -> void:
	var model := player.find_child("WinterWalker", true, false)
	var host: Node = model.get_parent() if model != null else player
	while host != null and host != player and String(host.name) != "CharacterRoot":
		host = host.get_parent()
	if player.get("_character_model") != null:
		var cm: Node = player.get("_character_model")
		if value < 0.0:
			if cm.has_meta("debug_lock_clear"):
				cm.remove_meta("debug_lock_clear")
		else:
			cm.set_meta("debug_lock_clear", value)
			cm.set_meta("skate_clear", value)
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	if mi != null and mi.mesh != null and value >= 0.0:
		for s in mi.mesh.get_surface_count():
			var mat := mi.get_surface_override_material(s)
			if mat is ShaderMaterial:
				(mat as ShaderMaterial).set_shader_parameter("skate_clear", value)


func _hold(player: WalkerController, skate: SkateStateModule) -> void:
	_hold_xz(player)
	if skate != null:
		skate.mode = SkateStateModule.Mode.GLIDE


func _hold_xz(player: WalkerController) -> void:
	player.global_position.x = 5.0
	player.global_position.z = -74.2
	player.velocity.x = 0.0
	player.velocity.z = 0.0


func _shot(cam: Camera3D, player: WalkerController, name: String) -> void:
	cam.global_position = player.global_position + Vector3(1.85, 0.92, 1.95)
	cam.look_at(player.global_position + Vector3(0.02, 0.42, 0.0), Vector3.UP)
	cam.current = true
	for _i in range(12):
		cam.current = true
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(_out_dir.path_join("%s.png" % name))
	print("CAPTURED ", name)


func _find_mesh(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		return node as MeshInstance3D
	for child in node.get_children():
		var found := _find_mesh(child)
		if found != null:
			return found
	return null


func _vert_count(mesh: Mesh) -> int:
	if mesh is ArrayMesh:
		var arr := (mesh as ArrayMesh).surface_get_arrays(0)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		return verts.size()
	return -1
