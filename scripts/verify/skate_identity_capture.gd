extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(12):
		await process_frame
	var hud := main.get_node_or_null("MinimalHUD")
	if hud is CanvasLayer:
		(hud as CanvasLayer).visible = false
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	skate.walk_tick_query()
	skate.try_mount()
	player.motion.set("debug_identity_retarget", true)
	for _j in range(24):
		await physics_frame
		await process_frame
	player.set_look_angles(deg_to_rad(88.0), deg_to_rad(-8.0))
	for _a in range(10):
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("D:/godot/颐和园/screenshots/realism/skate_ab12_identity.png")
	print("IDENTITY_DONE cached=", player.motion.get("_retarget_cached"))
	quit(0)
