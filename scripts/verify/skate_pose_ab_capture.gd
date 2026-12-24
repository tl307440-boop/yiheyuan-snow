extends SceneTree
## Isolate whether skate bone offsets destroy the performer silhouette.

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
	for _i in range(12):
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

	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	player.set_look_angles(deg_to_rad(18.0), deg_to_rad(-16.0))
	for _w in range(16):
		await physics_frame
		await process_frame

	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _j in range(20):
		await physics_frame
		await process_frame
	_dump_scales(player, "SKATE")
	await _save("skate_pose_full")

	if player.motion != null:
		player.motion.set("debug_skip_skate_bones", true)
		player.motion.set("debug_keep_tree", true)
	for _shader_only in range(16):
		await physics_frame
		await process_frame
	await _save("skate_pose_shader_only")

	if player.motion != null:
		player.motion.set("debug_skip_skate_bones", true)
		player.motion.set("debug_keep_tree", true)
	var model := player.find_child("WinterWalker", true, false)
	if model != null:
		model.set_meta("debug_lock_clear", 0.0)
	var char_model := player.get("_character_model") as Node
	if char_model != null:
		char_model.set_meta("debug_lock_clear", 0.0)
	_set_clear(player, 0.0)
	for _k in range(16):
		await physics_frame
		await process_frame
		_set_clear(player, 0.0)
	_dump_scales(player, "TREE_IDLE")
	await _save("skate_pose_tree_idle")

	if player.motion != null:
		player.motion.set("debug_keep_tree", false)
	for _n in range(16):
		await physics_frame
		await process_frame
		_set_clear(player, 0.0)
	await _save("skate_pose_manual_idle")

	var root_n := player.get_node_or_null("CharacterRoot") as Node3D
	if root_n != null:
		root_n.rotation = Vector3.ZERO
		root_n.position.y = 0.0
	for _r in range(10):
		await process_frame
	await _save("skate_pose_idle_unrotated")

	print("SKATE_POSE_AB_DONE")
	quit(0)


func _set_clear(player: WalkerController, clear: float) -> void:
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	if mi == null or mi.mesh == null:
		return
	for s in mi.mesh.get_surface_count():
		var mat := mi.get_surface_override_material(s)
		if mat is ShaderMaterial:
			(mat as ShaderMaterial).set_shader_parameter("skate_clear", clear)


func _dump_scales(player: WalkerController, tag: String) -> void:
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel == null:
		return
	for i in skel.get_bone_count():
		var sc := skel.get_bone_pose_scale(i)
		if sc.distance_to(Vector3.ONE) > 0.02:
			print(tag, " SCALE ", skel.get_bone_name(i), " ", sc)
		var o := skel.get_bone_global_pose(i).origin
		if absf(o.x) > 1.2 or o.y < -0.2 or o.y > 2.2 or absf(o.z) > 1.2:
			print(tag, " FAR ", skel.get_bone_name(i), " ", o)
	print(tag, " BONES ", skel.get_bone_count())


func _save(shot: String) -> void:
	for _i in range(10):
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(_out_dir.path_join("%s.png" % shot))
	print("CAPTURED ", shot)
