extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(20):
		await process_frame
		await physics_frame
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.set_third_person(true)
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_movement_enabled(false)
	for _w in range(8):
		await physics_frame
	player.set_movement_enabled(true)
	skate.walk_tick_query()
	print("PRE mount mode=", skate.mode, " on_ice=", skate.on_ice)
	skate.try_mount()
	_dump(player, skate, "AFTER_MOUNT")
	for _j in range(28):
		player.velocity = Vector3.ZERO
		skate.mode = SkateStateModule.Mode.GLIDE
		player.global_position.x = 5.0
		player.global_position.z = -74.2
		await physics_frame
		await process_frame
	_dump(player, skate, "AFTER_HOLD")
	var smi := player.find_child("WinterWalkerSkate", true, false) as MeshInstance3D
	var root_n := player.get_node_or_null("CharacterRoot") as Node3D
	print("CHAR_Y ", root_n.position.y if root_n else -1, " SKATE_GPOS ", smi.global_position if smi else Vector3.ZERO)
	print("board_vis_dump_DONE")
	quit(0)


func _dump(player: WalkerController, skate: SkateStateModule, tag: String) -> void:
	var mount := player.find_child("SkateboardMount", true, false) as Node3D
	var board := player.find_child("StreetSkateboard", true, false) as Node3D
	print(tag, " mode=", skate.mode, " on_ice=", skate.on_ice, " skating=", skate.is_skating())
	print(tag, " mount=", mount != null, " vis=", mount.visible if mount else false, " tree=", mount.is_visible_in_tree() if mount else false)
	print(tag, " board=", board != null, " vis=", board.visible if board else false, " tree=", board.is_visible_in_tree() if board else false)
	if board != null:
		print(tag, " board_parent=", board.get_parent().name, " parent_vis=", (board.get_parent() as Node3D).visible if board.get_parent() is Node3D else false)
		var deck := board.find_child("skateboard_mesh", true, false) as MeshInstance3D
		if deck != null:
			print(tag, " deck vis=", deck.visible, " tree=", deck.is_visible_in_tree(), " layers=", deck.layers, " gpos=", deck.global_position)
