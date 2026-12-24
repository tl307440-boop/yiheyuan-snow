extends SceneTree

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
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
	if player != null:
		player.visible = false
	var qa := Camera3D.new()
	qa.fov = 46.0
	main.add_child(qa)
	var lake := main.find_child("LakeSurface", true, false) as MeshInstance3D
	var detail := main.find_child("PlayIceDetail", true, false) as MeshInstance3D
	qa.global_position = Vector3(3.4, -0.48, -75.2)
	qa.look_at(Vector3(5.1, -1.18, -78.6), Vector3.UP)
	qa.current = true
	for _a in range(12):
		qa.current = true
		await process_frame
	await _save("skate_opt43_ice_both")
	if lake != null:
		lake.visible = false
	for _b in range(8):
		await process_frame
	await _save("skate_opt43_ice_detail_only")
	if lake != null:
		lake.visible = true
	if detail != null:
		detail.visible = false
	for _c in range(8):
		await process_frame
	await _save("skate_opt43_ice_lake_only")
	print("ICE_AB_DONE")
	quit(0)


func _save(shot: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	var path := ProjectSettings.globalize_path("res://screenshots/realism").path_join("%s.png" % shot)
	img.save_png(path)
	print("CAPTURED ", path)
