extends SceneTree
## Probe whether shore snow squares come from SDFGI / SSAO.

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
	var player := main.get_node_or_null("PlayerWalker") as Node3D
	if player != null:
		player.visible = false
	var cam := Camera3D.new()
	cam.fov = 38.0
	main.add_child(cam)
	cam.global_position = Vector3(5.85, -0.42, -21.8)
	cam.look_at(Vector3(8.55, -1.14, -18.9), Vector3.UP)
	cam.current = true
	for _j in range(16):
		await process_frame
	await _save("skate_opt27_gi_base")

	var env := _find_env(main)
	if env != null:
		env.sdfgi_enabled = false
		for _a in range(12):
			await process_frame
		await _save("skate_opt27_gi_nosdfgi")
		env.ssao_enabled = false
		env.ssil_enabled = false
		for _b in range(12):
			await process_frame
		await _save("skate_opt27_gi_noss")
		env.sdfgi_enabled = true
		env.ssao_enabled = true
		env.ssil_enabled = true
		env.ssr_enabled = false
		for _c in range(12):
			await process_frame
		await _save("skate_opt27_gi_nossr")
	print("SKATE_OPT27_GI_PROBE_DONE")
	quit(0)


func _find_env(main: Node) -> Environment:
	var we := main.find_child("WorldEnvironment", true, false) as WorldEnvironment
	if we != null:
		return we.environment
	return null


func _save(shot: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(_out_dir.path_join("%s.png" % shot))
	print("CAPTURED ", shot)
