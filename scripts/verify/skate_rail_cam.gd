extends SceneTree
## Free-camera Forward+ shot of the ice-foot grind coping.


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
	var player := main.get_node_or_null("PlayerWalker") as Node3D
	if player != null:
		player.visible = false
	var cam := Camera3D.new()
	cam.current = true
	cam.fov = 55.0
	root.add_child(cam)
	cam.global_position = Vector3(7.15, -0.35, -29.4)
	cam.look_at(Vector3(9.52, -0.78, -31.2), Vector3.UP)
	for _j in range(16):
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png("D:/godot/颐和园/screenshots/realism/skate_rail_cam.png")
	print("RAIL_CAM_SAVED player_y_unused")
	var rail := main.find_child("EastIceCoping", true, false) as Node3D
	print("RAIL ", rail.global_position if rail else Vector3.INF)
	quit(0)
