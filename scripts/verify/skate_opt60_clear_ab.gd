extends SceneTree

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(22):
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
	for _j in range(12):
		await physics_frame
		await process_frame
	skate.walk_tick_query()
	skate.try_mount()
	for _k in range(28):
		player.global_position.x = 5.0
		player.global_position.z = -74.2
		await physics_frame
		await process_frame
	var qa := Camera3D.new()
	qa.fov = 40.0
	main.add_child(qa)
	var model := player.find_child("WinterWalker", true, false)
	var host := model.get_parent() if model != null else player
	host.set_meta("debug_lock_clear", 0.0)
	player.set_meta("debug_lock_clear", 0.0)
	if player.get("_character_model") != null:
		(player.get("_character_model") as Node).set_meta("debug_lock_clear", 0.0)
	for _a in range(16):
		player.global_position.x = 5.0
		player.global_position.z = -74.2
		await process_frame
	qa.global_position = player.global_position + Vector3(2.15, 0.92, 2.25)
	qa.look_at(player.global_position + Vector3(0.02, 0.28, 0.0), Vector3.UP)
	qa.current = true
	for _b in range(12):
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("D:/godot/颐和园/screenshots/realism/skate_opt60_clear0.png")
	print("CLEAR0_DONE")
	quit(0)
