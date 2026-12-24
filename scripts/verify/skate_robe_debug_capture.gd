extends SceneTree

var _out := "D:/godot/颐和园/screenshots/realism/skate_robe_debug.png"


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
	for _k in range(30):
		await physics_frame
		await process_frame
	player.set_look_angles(deg_to_rad(18.0), deg_to_rad(-18.0))
	_dump_meshes(player)
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	print("OVERRIDE0 ", mi.get_surface_override_material(0))
	print("ACTIVE0 ", mi.get_active_material(0))
	print("MAT_OVERRIDE ", mi.material_override)
	print("VISIBLE ", mi.visible)
	var mat := mi.get_active_material(0)
	if mat is ShaderMaterial:
		(mat as ShaderMaterial).set_shader_parameter("skate_clear", 1.0)
		print("FORCED_CLEAR ", (mat as ShaderMaterial).get_shader_parameter("skate_clear"))
		print("SHADER_CODE_HEAD ", (mat as ShaderMaterial).shader.code.substr(0, 80))
	for _a in range(12):
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(_out)
	print("CAPTURED ", _out)
	quit(0)


func _dump_meshes(n: Node) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		var mat := mi.get_active_material(0)
		var path := ""
		var clear := "n/a"
		if mat is ShaderMaterial and (mat as ShaderMaterial).shader != null:
			path = String((mat as ShaderMaterial).shader.resource_path)
			var p: Variant = (mat as ShaderMaterial).get_shader_parameter("skate_clear")
			if p != null:
				clear = str(p)
		print("MESH ", mi.get_path(), " vis=", mi.visible, " shader=", path, " clear=", clear, " override=", mi.get_surface_override_material(0) != null)
	for c in n.get_children():
		_dump_meshes(c)
