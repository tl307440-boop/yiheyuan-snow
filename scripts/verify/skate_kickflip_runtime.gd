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
	var player := get_first_node_in_group("player_walker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.global_position = Vector3(5.0, -1.12, -74.5)
	player.set_movement_enabled(true)
	for _i in range(6):
		await physics_frame
		await process_frame
	skate.walk_tick_query()
	skate.try_mount()
	for _j in range(12):
		await physics_frame
		await process_frame
	skate.call("_do_ollie")
	await physics_frame
	skate.set("_air_used_trick", false)
	skate.call("_begin_trick")
	skate.set("_trick_name", "kickflip")
	for n in range(6):
		await physics_frame
		_dump(player, skate, "PHYS_%d" % n)
		await process_frame
		_dump(player, skate, "PROC_%d" % n)
	quit(0)


func _dump(player: WalkerController, skate: SkateStateModule, tag: String) -> void:
	var src_player: AnimationPlayer = player.motion.get("_src_player")
	var src_skel: Skeleton3D = player.motion.get("_src_skel")
	var lfoot := src_skel.get_bone_global_pose(src_skel.find_bone("LeftFoot")).origin
	print(tag, " src=", src_player.current_animation, " pos=", src_player.current_animation_position, " LFoot=", lfoot, " t=", skate.get("_trick_t"))
