extends SceneTree
## A/B: skate_clear 0 vs 1, and identity retarget, to isolate robe shred.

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
	for _i in range(16):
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
	var flock := main.find_child("LakeFlock", true, false)
	if flock != null:
		flock.set("capture_frozen", true)
		(flock as Node3D).visible = false
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	var qa := Camera3D.new()
	qa.name = "SkateQaCam"
	qa.fov = 42.0
	main.add_child(qa)

	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.velocity = Vector3.ZERO
	player.set_third_person(true)
	player.set_movement_enabled(true)
	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _j in range(36):
		await physics_frame
		await process_frame

	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	if mi != null and mi.mesh != null:
		print("MESH_AABB ", mi.mesh.get_aabb())
		print("MI_XFORM ", mi.global_transform)
		print("SURFACES ", mi.mesh.get_surface_count())
		print("SKIN ", mi.skin != null, " SKELETON ", mi.get_skeleton_path())
		var mat := mi.get_surface_override_material(0)
		if mat is ShaderMaterial:
			print("CLEAR ", (mat as ShaderMaterial).get_shader_parameter("skate_clear"))
			print("ORIGIN ", (mat as ShaderMaterial).get_shader_parameter("skate_origin"))
			print("FOOT_L ", (mat as ShaderMaterial).get_shader_parameter("skate_foot_l"))
			print("FOOT_R ", (mat as ShaderMaterial).get_shader_parameter("skate_foot_r"))
			print("AXIS ", (mat as ShaderMaterial).get_shader_parameter("skate_axis"))
			print("BACK ", (mat as ShaderMaterial).get_shader_parameter("skate_back"))
	var model := player.find_child("winter_performer", true, false) as Node3D
	if model != null:
		print("MODEL_SCALE ", model.scale)

	player.set_movement_enabled(false)
	await _cam_look(qa, player.global_position + Vector3(1.72, 0.78, 1.88), player.global_position + Vector3(0.02, 0.42, 0.0))
	await _save("skate_opt31_ab_clear_on")

	if model != null:
		model.set_meta("debug_lock_clear", 0.0)
		model.set_meta("skate_clear", 0.0)
	for _k in range(8):
		await process_frame
	await _save("skate_opt31_ab_clear_off")

	if model != null:
		model.set_meta("debug_lock_clear", 1.0)
	if player.motion != null:
		player.motion.set("debug_identity_retarget", true)
	for _m in range(10):
		await physics_frame
		await process_frame
	await _save("skate_opt31_ab_identity")

	if player.motion != null:
		player.motion.set("debug_identity_retarget", false)
		player.motion.set("debug_skip_skate_bones", true)
	for _n in range(10):
		await physics_frame
		await process_frame
	await _save("skate_opt31_ab_skip_bones")

	print("SKATE_OPT31_AB_DONE")
	quit(0)


func _cam_look(cam: Camera3D, from: Vector3, to: Vector3) -> void:
	cam.global_position = from
	cam.look_at(to, Vector3.UP)
	cam.current = true
	for _i in range(12):
		cam.current = true
		await process_frame


func _save(shot: String) -> void:
	print("CAPTURING ", shot)
	var qa := current_scene.get_node_or_null("SkateQaCam") as Camera3D if current_scene != null else null
	for _i in range(10):
		if qa != null:
			qa.current = true
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	var path := _out_dir.path_join("%s.png" % shot)
	img.save_png(path)
	print("CAPTURED ", path)
