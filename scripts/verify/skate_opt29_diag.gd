extends SceneTree
## Runtime facts for board/pigeon assets, robe clearance, Mixamo bones, grind crest, ice/snow zones.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_dump_glb_character()
	_dump_mixamo()
	var packed := load(MAIN_SCENE_PATH) as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(18):
		await process_frame
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	_dump_runtime_char(player, "SPAWN")
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.velocity = Vector3.ZERO
	player.set_third_person(true)
	player.set_movement_enabled(false)
	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _j in range(28):
		await physics_frame
		await process_frame
	_dump_runtime_char(player, "SKATE")
	var cam := player.get_camera()
	var arm := player.get_node_or_null("HeadPivot/SpringArm3D") as SpringArm3D
	print("CAM fov=", cam.fov if cam else -1.0, " pos=", cam.global_position if cam else Vector3.ZERO)
	print("ARM len=", arm.spring_length if arm else -1.0, " pos=", arm.position if arm else Vector3.ZERO)
	print("PLAYER ", player.global_position, " 3P ", player.is_third_person)
	if player.motion != null:
		print("CLIP ", player.motion.get("_mixamo_clip"), " SRC ", player.motion.get("_src_ready"))
		var src_skel: Skeleton3D = player.motion.get("_src_skel")
		if src_skel != null:
			var names: PackedStringArray = PackedStringArray()
			for i in src_skel.get_bone_count():
				names.append(src_skel.get_bone_name(i))
			print("SRC_BONES ", names)
	var board := player.find_child("StreetSkateboard", true, false)
	print("BOARD_GLB ", board != null, " FALLBACK ", player.find_child("FallbackDeck", true, false) != null)
	if board != null:
		print("BOARD_AABB_LEN ", _len(board as Node3D))
		_dump_meshes(board, "BOARD")
	var flock := main.find_child("LakeFlock", true, false) as MultiMeshInstance3D
	if flock != null and flock.multimesh != null and flock.multimesh.mesh != null:
		var mesh := flock.multimesh.mesh
		print("PIGEON_AABB ", mesh.get_aabb(), " SURF ", mesh.get_surface_count())
		print("PIGEON_MAT ", mesh.surface_get_material(0))
	var IceQ = load("res://scripts/world/ice_surface_query.gd")
	print("MASK ice=", IceQ.snow_mask_at(5.0, -76.0), " shore=", IceQ.snow_mask_at(10.4, -24.0), " mid=", IceQ.snow_mask_at(7.2, -24.0))
	if skate != null:
		print("SNOW_MASK_RUNTIME ", skate.snow_mask, " MODE ", skate.mode)
	var east := main.find_child("EastIceCoping", true, false) as Node3D
	if east != null:
		print("RAIL ", east.global_position, " TOP ", east.get_meta("grind_top_y"))
		_dump_meshes(east, "RAIL")
	print("DIAG29_DONE")
	quit(0)


func _dump_glb_character() -> void:
	var packed := load("res://assets/models/characters/winter_performer.glb") as PackedScene
	var inst := packed.instantiate()
	root.add_child(inst)
	_dump_meshes(inst, "GLBCHAR")
	var skel := inst.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel != null:
		print("GLBCHAR BONES ", skel.get_bone_count())
		for i in skel.get_bone_count():
			print("  bone ", i, " ", skel.get_bone_name(i), " parent=", skel.get_bone_parent(i))
	inst.queue_free()


func _dump_mixamo() -> void:
	for path in [
		"res://assets/animations/mixamo/skate_idle.glb",
		"res://assets/animations/mixamo/skate_kickflip.glb",
		"res://assets/animations/mixamo/skate_ollie.glb",
	]:
		if not ResourceLoader.exists(path):
			print("MIXAMO missing ", path)
			continue
		var packed := load(path) as PackedScene
		var inst := packed.instantiate()
		root.add_child(inst)
		var skel := inst.find_child("Skeleton3D", true, false) as Skeleton3D
		var anim := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
		print("MIXAMO ", path.get_file(), " bones=", skel.get_bone_count() if skel else -1, " anims=", anim.get_animation_list() if anim else [])
		if skel != null:
			var names: PackedStringArray = PackedStringArray()
			for i in mini(skel.get_bone_count(), 24):
				names.append(skel.get_bone_name(i))
			print("  names ", names)
			var hips := skel.find_bone("Hips")
			if hips < 0:
				hips = skel.find_bone("mixamorig:Hips")
			if hips >= 0:
				print("  hips_rest ", skel.get_bone_global_rest(hips).origin)
		if anim != null:
			for clip_name in anim.get_animation_list():
				var clip := anim.get_animation(clip_name)
				print("  clip ", clip_name, " len=", clip.length, " tracks=", clip.get_track_count())
		inst.queue_free()


func _dump_runtime_char(player: Node, tag: String) -> void:
	var stack: Array[Node] = [player]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh != null and (String(mi.name).contains("Winter") or String(mi.name).contains("winter") or String(mi.name).contains("Hair") or String(mi.name).contains("hair")):
				print(tag, " MESH ", mi.name, " vis=", mi.visible, " surf=", mi.mesh.get_surface_count(), " aabb=", mi.get_aabb())
				for s in mi.mesh.get_surface_count():
					var mat := mi.get_active_material(s)
					print(tag, "  mat", s, " ", mat)
					if mat is ShaderMaterial:
						var sm := mat as ShaderMaterial
						var alb: Variant = sm.get_shader_parameter("albedo_texture")
						print(tag, "   albedo=", alb.resource_path if alb is Texture2D else alb, " clear=", sm.get_shader_parameter("skate_clear"))
					elif mat is BaseMaterial3D:
						var bm := mat as BaseMaterial3D
						print(tag, "   albedo=", bm.albedo_texture.resource_path if bm.albedo_texture else "none", " cull=", bm.cull_mode)
		for c in n.get_children():
			stack.append(c)
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel != null:
		var hips := skel.find_bone("hips")
		var head := skel.find_bone("head")
		var foot := skel.find_bone("foot_l")
		print(tag, " HIPS_Y ", skel.get_bone_pose_position(hips).y if hips >= 0 else -1)
		if head >= 0:
			print(tag, " HEAD ", skel.global_transform * skel.get_bone_global_pose(head).origin)
		if foot >= 0:
			print(tag, " FOOT ", skel.global_transform * skel.get_bone_global_pose(foot).origin)


func _dump_meshes(node: Node, tag: String) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			print(tag, " MI ", mi.name, " aabb=", mi.mesh.get_aabb(), " mat=", mi.get_active_material(0))
			var mat := mi.get_active_material(0)
			if mat is BaseMaterial3D:
				var bm := mat as BaseMaterial3D
				print(tag, "   albedo=", bm.albedo_texture.resource_path if bm.albedo_texture else "none", " metal=", bm.metallic, " rough=", bm.roughness)
			elif mat is ShaderMaterial:
				var sm := mat as ShaderMaterial
				print(tag, "   shader=", sm.shader.resource_path if sm.shader else "none")
	for c in node.get_children():
		_dump_meshes(c, tag)


func _len(node: Node3D) -> float:
	var aabb := AABB()
	var started := false
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			var box := (n as MeshInstance3D).global_transform * (n as MeshInstance3D).mesh.get_aabb()
			if not started:
				aabb = box
				started = true
			else:
				aabb = aabb.merge(box)
		for c in n.get_children():
			stack.append(c)
	return maxf(aabb.size.x, maxf(aabb.size.y, aabb.size.z))
