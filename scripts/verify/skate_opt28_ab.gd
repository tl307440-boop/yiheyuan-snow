extends SceneTree
## A/B: walk mesh, skate bones off, skate_clear off.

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
	var flock := main.find_child("LakeFlock", true, false)
	if flock != null:
		(flock as Node3D).visible = false
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	var qa := Camera3D.new()
	qa.fov = 42.0
	main.add_child(qa)

	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(false)
	for _w in range(20):
		await physics_frame
		await process_frame
	await _cam_look(qa, player.global_position + Vector3(1.7, 0.55, 1.2), player.global_position + Vector3(0.0, 0.55, 0.0))
	await _save("skate_opt28_ab_walk")

	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _j in range(24):
		await physics_frame
		await process_frame
	await _cam_look(qa, player.global_position + Vector3(1.7, 0.50, 1.15), player.global_position + Vector3(0.0, 0.28, 0.0))
	await _save("skate_opt28_ab_skate_default")

	if player.motion != null:
		player.motion.debug_skip_skate_bones = true
	var model := player.find_child("winter_performer", true, false)
	if model != null:
		model.set_meta("debug_lock_clear", 0.0)
	for _k in range(16):
		await process_frame
	await _save("skate_opt28_ab_noshader_nobones")

	if player.motion != null:
		player.motion.debug_skip_skate_bones = false
	if model != null:
		model.set_meta("debug_lock_clear", 0.0)
	for _m in range(16):
		await process_frame
	await _save("skate_opt28_ab_bones_noshader")

	if model != null:
		model.set_meta("debug_lock_clear", 1.0)
	if player.motion != null:
		player.motion.debug_skip_skate_bones = true
	for _n in range(16):
		await process_frame
	await _save("skate_opt28_ab_shader_nobones")

	print("SKATE_OPT28_AB_DONE")
	quit(0)


func _cam_look(cam: Camera3D, from: Vector3, to: Vector3) -> void:
	cam.global_position = from
	cam.look_at(to, Vector3.UP)
	cam.current = true
	for _i in range(10):
		cam.current = true
		await process_frame


func _save(shot: String) -> void:
	print("CAPTURING ", shot)
	for _i in range(8):
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(_out_dir.path_join("%s.png" % shot))
	print("CAPTURED ", shot)
