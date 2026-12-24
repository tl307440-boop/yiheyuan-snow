extends SceneTree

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
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _j in range(24):
		await physics_frame
		await process_frame
	player.set_movement_enabled(false)
	var model := player.find_child("winter_performer", true, false) as Node3D
	if model != null:
		model.visible = false
	var cam := Camera3D.new()
	cam.fov = 42.0
	cam.current = true
	main.add_child(cam)
	var board := skate.get_board_visual_origin()
	cam.global_position = board + Vector3(0.55, 0.28, 0.72)
	cam.look_at(board + Vector3(0.0, -0.02, 0.0), Vector3.UP)
	for _k in range(16):
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(_out_dir.path_join("skate_opt7_board_only.png"))
	print("CAPTURED board_only")
	if model != null:
		model.visible = true
	player.set_look_angles(deg_to_rad(18.0), deg_to_rad(-22.0))
	for _m in range(12):
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(_out_dir.path_join("skate_opt7_3p_b.png"))
	print("CAPTURED 3p_b")
	quit(0)
