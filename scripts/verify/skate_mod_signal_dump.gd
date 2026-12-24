extends SceneTree

var _hits := 0
var _last_hips := Vector3.ZERO
var _player: WalkerController


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	for _i in range(8):
		await process_frame
	_player = get_first_node_in_group("player_walker") as WalkerController
	var skate := _player.get_node("SkateStateModule") as SkateStateModule
	if _player.motion != null:
		_player.motion.modification_processed.connect(_on_mod)
		print("MOD_INSIDE_TREE ", _player.motion.is_inside_tree(), " parent=", _player.motion.get_parent().name)
	_player.global_position = Vector3(5.0, -1.12, -74.2)
	_player.set_third_person(true)
	for _j in range(8):
		await process_frame
	skate.walk_tick_query()
	skate.try_mount()
	for _k in range(16):
		await process_frame
	print("MOD_HITS ", _hits, " last_hips=", _last_hips)
	if _player.motion != null:
		print("POSE ", _player.motion.skate_pose)
		# Force apply and read immediately
		_player.motion._refresh_skate_pose()
		_player.motion._apply_skate_bones()
		var skel := _player.find_child("Skeleton3D", true, false) as Skeleton3D
		print("AFTER_MANUAL_APPLY hips=", skel.get_bone_pose_position(skel.find_bone("hips")), " thigh=", skel.get_bone_pose_rotation(skel.find_bone("thigh_l")))
	quit(0)


func _on_mod() -> void:
	_hits += 1
	var skel := _player.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel != null:
		_last_hips = skel.get_bone_pose_position(skel.find_bone("hips"))
		if _hits <= 3 or _hits == 16:
			print("MOD_HIT ", _hits, " hips=", _last_hips, " thigh=", skel.get_bone_pose_rotation(skel.find_bone("thigh_l")), " skating=", _player.motion.skate_pose.get("skating", false))
