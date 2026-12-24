extends SceneTree

var _out_dir := "D:/godot/颐和园/screenshots/realism"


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
	var skate := player.get_node("SkateStateModule") as SkateStateModule
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	player.set_movement_enabled(true)
	for _j in range(8):
		await physics_frame
	skate.walk_tick_query()
	skate.try_mount()
	for _k in range(28):
		await physics_frame
		await process_frame
	player.set_movement_enabled(false)
	player.set_look_angles(deg_to_rad(22.0), deg_to_rad(-34.0))
	var model := player.find_child("winter_performer", true, false) as Node3D
	if model != null:
		model.set_meta("debug_lock_clear", 0.0)
	for _a in range(16):
		await process_frame
	await _save("skate_opt11_robe_off")
	if model != null:
		model.set_meta("debug_lock_clear", 1.0)
	for _b in range(16):
		await process_frame
	await _save("skate_opt11_robe_on")
	player.set_look_angles(deg_to_rad(78.0), deg_to_rad(-10.0))
	for _c in range(12):
		await process_frame
	await _save("skate_opt11_robe_on_side")
	if model != null:
		model.set_meta("debug_lock_clear", 0.0)
	for _d in range(12):
		await process_frame
	await _save("skate_opt11_robe_off_side")
	print("ROBE_AB_DONE")
	quit(0)


func _save(shot: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(_out_dir.path_join("%s.png" % shot))
	print("CAPTURED ", shot)
