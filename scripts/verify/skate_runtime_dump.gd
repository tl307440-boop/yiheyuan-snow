extends SceneTree

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var err := change_scene_to_file("res://scenes/main.tscn")
	if err != OK:
		quit(1)
		return
	await process_frame
	await physics_frame
	await physics_frame
	var player := get_first_node_in_group("player_walker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.velocity = Vector3.ZERO
	for _i in range(8):
		await physics_frame
	skate.walk_tick_query()
	print("ON_ICE ", skate.on_ice)
	skate.try_mount()
	print("SKATING ", skate.is_skating(), " BOARD_VIS ", player.get_node("SkateboardMount").visible)
	player.set_third_person(true)
	for _j in range(24):
		await physics_frame
	var model := player.find_child("WinterWalker", true, false) as MeshInstance3D
	var clear := -1.0
	if model != null:
		var mat := model.get_surface_override_material(0)
		if mat is ShaderMaterial:
			clear = float((mat as ShaderMaterial).get_shader_parameter("skate_clear"))
	print("SKATE_CLEAR ", clear)
	print("POSE ", skate.get_pose_state())
	var mount := player.get_node("SkateboardMount") as Node3D
	print("MOUNT vis=", mount.visible, " pos=", mount.global_position, " scale=", mount.scale)
	var flock := current_scene.find_child("LakeFlock", true, false) as MultiMeshInstance3D
	if flock != null:
		print("FLOCK_SCALE ", flock.get("_mesh_scale"))
		var birds: Array = flock.get("birds")
		for i in mini(5, birds.size()):
			print("BIRD ", birds[i]["p"])
		var xf := flock.multimesh.get_instance_transform(0)
		print("INST0 ", xf.origin, " basis_x ", xf.basis.x.length())
	quit(0)
