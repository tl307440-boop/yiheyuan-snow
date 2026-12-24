extends SceneTree
## A/B Forward+ shots: walk, skate with shader clear, skate without vertex deform.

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
	player.set_look_angles(deg_to_rad(18.0), deg_to_rad(-18.0))
	for _w in range(20):
		await physics_frame
		await process_frame
	await _save("skate_ab_walk")

	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _j in range(28):
		await physics_frame
		await process_frame
	player.set_look_angles(deg_to_rad(18.0), deg_to_rad(-18.0))
	await _save("skate_ab_clear_on")

	_set_clear(player, 0.0)
	for _k in range(8):
		await process_frame
	await _save("skate_ab_clear_off")

	_restore_standard(player)
	for _m in range(8):
		await process_frame
	await _save("skate_ab_stdmat")

	print("SKATE_AB_CAPTURE_DONE")
	quit(0)


func _set_clear(player: WalkerController, clear: float) -> void:
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	if mi == null or mi.mesh == null:
		return
	for s in mi.mesh.get_surface_count():
		var mat := mi.get_surface_override_material(s)
		if mat is ShaderMaterial:
			(mat as ShaderMaterial).set_shader_parameter("skate_clear", clear)


func _restore_standard(player: WalkerController) -> void:
	var stack: Array[Node] = [player]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if String(mi.name).contains("Winter") and mi.mesh != null:
				for s in mi.mesh.get_surface_count():
					mi.set_surface_override_material(s, null)
		for child in n.get_children():
			stack.append(child)


func _save(shot: String) -> void:
	for _i in range(10):
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(_out_dir.path_join("%s.png" % shot))
	print("CAPTURED ", shot)
