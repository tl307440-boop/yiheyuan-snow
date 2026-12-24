extends SceneTree
## Forward+ capture: robe deck window, Mixamo kickflip, grind contact, ice/snow split.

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
	var flock := main.find_child("LakeFlock", true, false)
	if flock != null:
		flock.set("capture_frozen", true)
	var qa := Camera3D.new()
	qa.fov = 40.0
	main.add_child(qa)

	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _j in range(40):
		_hold_glide(player, skate)
		await physics_frame
		await process_frame
	_dump(player, skate, "GLIDE")
	await _shot_player(qa, player, Vector3(-1.55, 0.62, -1.85), Vector3(0.0, 0.28, 0.0), "skate_opt74_glide")
	await _shot_player(qa, player, Vector3(0.62, 1.58, 0.78), Vector3(0.04, 0.14, 0.02), "skate_opt74_lookdown")
	await _shot_player(qa, player, Vector3(-2.15, 1.28, -2.20), Vector3(0.0, 0.82, 0.0), "skate_opt74_body")
	if player.get_camera() != null:
		player.get_camera().current = true
	await _save("skate_opt74_game")
	qa.current = true

	if skate != null:
		skate.mode = SkateStateModule.Mode.GLIDE
		skate.call("_do_ollie")
		for _e in range(8):
			player.global_position.x = 5.0
			player.global_position.z = -74.2
			await physics_frame
			await process_frame
		skate.set("_air_used_trick", false)
		skate.call("_begin_trick")
		skate.set("_trick_name", "kickflip")
	for _f in range(18):
		_hold_kickflip(player, skate)
		await physics_frame
		await process_frame
	print("KICK CLIP ", player.motion.get("_mixamo_clip") if player.motion else "", " Y ", player.global_position.y)
	_dump_pose(player, "KICK")
	await _shot_player(qa, player, Vector3(-1.35, 0.72, -1.15), Vector3(0.02, 0.38, 0.0), "skate_opt74_kickflip")
	await _shot_player(qa, player, Vector3(1.25, 0.62, 1.20), Vector3(0.0, 0.34, 0.0), "skate_opt74_kickflip_front")

	if skate != null:
		skate.mode = SkateStateModule.Mode.GRIND
		skate.set("_grind_a", Vector3(9.52, -1.2, -9.5))
		skate.set("_grind_b", Vector3(9.52, -1.2, -49.8))
		skate.set("_grind_top", -0.616)
		skate.set("_grind_dir", Vector3(0.0, 0.0, -1.0))
	for _g in range(20):
		if skate != null:
			skate.mode = SkateStateModule.Mode.GRIND
			player.global_position = Vector3(9.52, float(skate.call("get_grind_ride_y")), -30.4)
			player.velocity = Vector3(0.0, 0.0, -2.8)
		await physics_frame
		await process_frame
	_dump_grind(player, skate)
	await _cam_look(qa, Vector3(8.15, -0.28, -29.35), Vector3(9.52, -0.62, -30.40))
	await _save("skate_opt74_grind")
	await _cam_look(qa, player.global_position + Vector3(-0.42, 0.38, 0.22), player.global_position + Vector3(0.0, -0.02, 0.0))
	await _save("skate_opt74_grind_close")
	await _cam_look(qa, player.global_position + Vector3(-0.08, 0.72, 0.18), player.global_position + Vector3(0.0, -0.04, 0.0))
	await _save("skate_opt74_grind_top")

	player.global_position = Vector3(5.0, -1.12, -74.2)
	if skate != null:
		skate.mode = SkateStateModule.Mode.GLIDE
	await _cam_look(qa, Vector3(3.4, -0.42, -72.6), Vector3(5.0, -1.18, -74.4))
	await _save("skate_opt74_bare_ice")
	await _cam_look(qa, Vector3(6.4, -0.35, -62.5), Vector3(8.6, -1.05, -66.5))
	await _save("skate_opt74_shore_snow")
	await _cam_look(qa, Vector3(4.1, -0.48, -72.4), Vector3(8.7, -1.12, -69.6))
	await _save("skate_opt74_zone_split")
	var bird := Vector3(5.0, -1.05, -75.6)
	if flock != null and flock.has_method("nearest_grounded_bird"):
		var found: Vector3 = flock.call("nearest_grounded_bird", Vector3(5.0, -1.2, -74.2))
		if found.is_finite():
			bird = found + Vector3(0.0, 0.12, 0.0)
	await _cam_look(qa, bird + Vector3(0.55, 0.22, 0.62), bird)
	await _save("skate_opt74_pigeon")

	print("skate_opt74_CAPTURE_DONE")
	quit(0)


func _hold_glide(player: WalkerController, skate: SkateStateModule) -> void:
	if skate != null and skate.owns_movement():
		skate.mode = SkateStateModule.Mode.GLIDE
	player.global_position.x = 5.0
	player.global_position.z = -74.2
	player.velocity.x = 0.0
	player.velocity.z = -0.4


func _hold_kickflip(player: WalkerController, skate: SkateStateModule) -> void:
	if skate != null:
		skate.mode = SkateStateModule.Mode.TRICK
		skate.set("_trick_name", "kickflip")
		skate.set("_trick_t", 0.38)
		skate.set("_trick_dur", 0.72)
	player.global_position = Vector3(5.0, -0.58, -74.2)
	player.velocity = Vector3.ZERO


func _dump(player: WalkerController, skate: SkateStateModule, tag: String) -> void:
	print(tag, " CLIP ", player.motion.get("_mixamo_clip") if player.motion else "", " SRC ", player.motion.get("_src_ready") if player.motion else false)
	print(tag, " BOARD ", player.find_child("StreetSkateboard", true, false) != null)
	var root := player.get_node_or_null("CharacterRoot") as Node3D
	if root != null:
		print(tag, " ROOT_Y ", root.position.y)
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	if mi != null:
		var mat := mi.get_surface_override_material(0)
		if mat is ShaderMaterial:
			print(tag, " CLEAR ", (mat as ShaderMaterial).get_shader_parameter("skate_clear"), " ORIGIN ", (mat as ShaderMaterial).get_shader_parameter("skate_origin"))


func _dump_pose(player: WalkerController, tag: String) -> void:
	var dst := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if dst == null:
		return
	for bone in ["hips", "foot_l", "foot_r", "upper_arm_l", "upper_arm_r"]:
		var i := dst.find_bone(bone)
		if i >= 0:
			print(tag, " ", bone, " ", dst.global_transform * dst.get_bone_global_pose(i).origin)


func _dump_grind(player: WalkerController, skate: SkateStateModule) -> void:
	var board := player.find_child("StreetSkateboard", true, false) as Node3D
	var wheel_bottom := 99.0
	if board != null:
		var stack: Array = [board]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
				var mi := n as MeshInstance3D
				var nm := String(mi.name).to_lower()
				if nm.contains("wheel") and not nm.contains("fittings"):
					var aabb := mi.global_transform * mi.get_aabb()
					wheel_bottom = minf(wheel_bottom, aabb.position.y)
			for c in n.get_children():
				stack.append(c)
	print("GRIND WHEEL_BOTTOM ", wheel_bottom, " RIDE ", skate.call("get_grind_ride_y") if skate else -1, " GAP_CREST ", wheel_bottom + 0.616, " GAP_GROOVE ", wheel_bottom + 0.644)


func _shot_player(cam: Camera3D, player: Node3D, offset: Vector3, look: Vector3, shot_name: String) -> void:
	await _cam_look(cam, player.global_position + offset, player.global_position + look)
	await _save(shot_name)


func _cam_look(cam: Camera3D, from: Vector3, at: Vector3) -> void:
	cam.global_position = from
	cam.look_at(at, Vector3.UP)
	cam.current = true
	for _i in range(8):
		await process_frame


func _save(shot_name: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_viewport().get_texture().get_image()
	if img == null:
		print("SAVE_FAIL ", shot_name)
		return
	var path := _out_dir.path_join(shot_name + ".png")
	img.save_png(path)
	print("SAVED ", path, " ", img.get_width(), "x", img.get_height())
