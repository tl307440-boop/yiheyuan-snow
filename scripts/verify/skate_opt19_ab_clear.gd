extends SceneTree
## A/B the robe hitch while skating, using the player camera.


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
	var atmo := main.get_node_or_null("AtmosphereRig")
	if atmo != null and atmo.has_method("set_preset"):
		atmo.call("set_preset", 0, true)
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	var flock := main.find_child("LakeFlock", true, false)
	if flock != null:
		flock.set("capture_frozen", true)

	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.velocity = Vector3.ZERO
	player.set_third_person(true)
	player.set_movement_enabled(true)
	for _w in range(10):
		await physics_frame
		await process_frame
	player.set_look_angles(deg_to_rad(28.0), deg_to_rad(-22.0))
	await _save("skate_opt19_ab_walk")

	skate.walk_tick_query()
	skate.try_mount()
	for _s in range(24):
		await physics_frame
		await process_frame
	player.set_look_angles(deg_to_rad(38.0), deg_to_rad(-36.0))
	for _a in range(10):
		await process_frame
	await _save("skate_opt19_ab_clear_on")

	var model := player.find_child("winter_performer", true, false)
	if model != null:
		model.set_meta("debug_lock_clear", 0.0)
	for _b in range(16):
		await physics_frame
		await process_frame
	await _save("skate_opt19_ab_clear_off")

	if model != null:
		model.set_meta("debug_lock_clear", 1.0)
	player.motion.debug_skip_skate_bones = true
	for _c in range(12):
		await physics_frame
		await process_frame
	await _save("skate_opt19_ab_no_skate_bones")
	player.motion.debug_skip_skate_bones = false

	var board := player.find_child("StreetSkateboard", true, false) as Node3D
	print("MOUNT_VIS ", player.get_node("SkateboardMount").visible, " BOARD ", board.global_position if board else Vector3.ZERO)
	print("SKATE_OPT19_AB_DONE")
	quit(0)


func _save(shot: String) -> void:
	print("CAPTURING ", shot)
	for _i in range(10):
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png("D:/godot/颐和园/screenshots/realism/%s.png" % shot)
	print("CAPTURED ", shot)
