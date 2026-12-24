extends SceneTree
## Quick Forward+ check of current skate visuals before further edits.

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
	player.velocity = Vector3.ZERO
	player.set_third_person(true)
	player.set_movement_enabled(true)
	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _j in range(30):
		await physics_frame
		await process_frame
	player.set_look_angles(deg_to_rad(18.0), deg_to_rad(-18.0))
	player.set_movement_enabled(false)
	for _k in range(16):
		await process_frame
	await _save("skate_now_3p")

	player.set_look_angles(deg_to_rad(78.0), deg_to_rad(-12.0))
	for _s in range(12):
		await process_frame
	await _save("skate_now_side")

	player.set_look_angles(deg_to_rad(24.0), deg_to_rad(-52.0))
	for _d in range(12):
		await process_frame
	await _save("skate_now_lookdown")

	player.set_look_angles(deg_to_rad(110.0), deg_to_rad(-8.0))
	for _c in range(10):
		await process_frame
	await _save("skate_now_board")

	print("SKATE_NOW_CAPTURE_DONE")
	quit(0)


func _save(shot: String) -> void:
	for _i in range(10):
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(_out_dir.path_join("%s.png" % shot))
	print("CAPTURED ", shot)
