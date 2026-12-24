extends SceneTree
## Dump rider / board / robe heights during idle, glide, kickflip, grind.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
var _player: WalkerController
var _skate: SkateStateModule


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load(MAIN_SCENE_PATH) as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(32):
		await process_frame
	_player = main.get_node_or_null("PlayerWalker") as WalkerController
	_skate = _player.get_node_or_null("SkateStateModule") as SkateStateModule
	_player.global_position = Vector3(5.0, -1.12, -74.2)
	_player.set_third_person(true)
	_player.set_movement_enabled(false)
	for _w in range(18):
		await physics_frame
		await process_frame
	_dump("IDLE")

	_player.set_movement_enabled(true)
	if _skate != null:
		_skate.walk_tick_query()
		_skate.try_mount()
	for _j in range(36):
		_hold_glide()
		await physics_frame
		await process_frame
		_hold_glide()
	_dump("GLIDE")

	if _skate != null:
		_skate.mode = SkateStateModule.Mode.TRICK
		_skate.set("_trick_name", "kickflip")
		_skate.set("_trick_t", 0.36)
		_skate.set("_trick_dur", 0.72)
	_player.global_position = Vector3(5.0, -0.58, -74.2)
	for _k in range(12):
		_player.global_position = Vector3(5.0, -0.58, -74.2)
		if _skate != null:
			_skate.mode = SkateStateModule.Mode.TRICK
			_skate.set("_trick_name", "kickflip")
			_skate.set("_trick_t", 0.36)
		await physics_frame
		await process_frame
	_dump("KICK")

	if _skate != null:
		_skate.mode = SkateStateModule.Mode.GRIND
		_skate.set("_grind_a", Vector3(9.52, -1.2, -9.5))
		_skate.set("_grind_b", Vector3(9.52, -1.2, -49.8))
		_skate.set("_grind_top", -1.2 + 0.584)
		_skate.set("_grind_dir", Vector3(0.0, 0.0, -1.0))
		_player.global_position = Vector3(9.52, _skate.call("get_grind_ride_y"), -30.4)
	for _g in range(16):
		if _skate != null:
			_skate.mode = SkateStateModule.Mode.GRIND
			_player.global_position = Vector3(9.52, _skate.call("get_grind_ride_y"), -30.4)
			_player.velocity = Vector3(0.0, 0.0, -2.4)
		await physics_frame
		await process_frame
	_dump("GRIND")
	print("skate_opt92_DIAG_DONE")
	quit(0)


func _hold_glide() -> void:
	if _skate != null and _skate.owns_movement():
		_skate.mode = SkateStateModule.Mode.GLIDE
	_player.global_position.x = 5.0
	_player.global_position.z = -74.2
	_player.velocity.x = 0.0
	_player.velocity.z = -0.4


func _dump(tag: String) -> void:
	print("==== ", tag, " ====")
	print("PLAYER ", _player.global_position, " MODE ", _skate.mode if _skate else -1)
	var root := _player.get_node_or_null("CharacterRoot") as Node3D
	if root != null:
		print("ROOT pos=", root.position, " yaw=", rad_to_deg(root.rotation.y), " gpos=", root.global_position)
	var model := _player.find_child("WinterWalker", true, false) as MeshInstance3D
	if model != null:
		var aabb := model.get_aabb()
		print("WALKER vis=", model.visible, " gpos=", model.global_position, " aabb=", aabb, " scale=", model.scale)
		if model.mesh != null:
			print("WALKER surfaces=", model.mesh.get_surface_count())
		var mat := model.get_surface_override_material(0)
		if mat is ShaderMaterial:
			var sm := mat as ShaderMaterial
			print("SHADER clear=", sm.get_shader_parameter("skate_clear"), " hide=", sm.get_shader_parameter("skate_hide_cards"), " rest=", sm.get_shader_parameter("skate_rest_ready"))
	var skirt := _player.find_child("SkateSkirtShell", true, false) as MeshInstance3D
	if skirt != null:
		print("SKIRT vis=", skirt.visible, " gpos=", skirt.global_position, " aabb=", skirt.get_aabb(), " skel=", skirt.skeleton, " skin=", skirt.skin != null)
	var board := _player.find_child("StreetSkateboard", true, false) as Node3D
	if board == null:
		board = _player.find_child("BoardMesh", true, false) as Node3D
	if board != null:
		print("BOARD gpos=", board.global_position)
		if board is MeshInstance3D:
			print("BOARD aabb=", (board as MeshInstance3D).get_aabb())
		var deck := board.find_child("skateboard_mesh", true, false) as MeshInstance3D
		if deck == null:
			deck = _first_mesh(board)
		if deck != null:
			var world_aabb := _world_aabb(deck)
			print("DECK mesh=", deck.name, " world_aabb=", world_aabb, " top_y=", world_aabb.position.y + world_aabb.size.y)
	var mount := _player.find_child("SkateboardMount", true, false) as Node3D
	if mount != null:
		print("MOUNT gpos=", mount.global_position, " vis=", mount.visible, " pos=", mount.position)
	var rig := _player.find_child("Skeleton3D", true, false) as Skeleton3D
	if rig != null:
		print("SKEL gpos=", rig.global_position, " scale=", rig.global_transform.basis.get_scale())
		for bone in ["hips", "foot_l", "foot_r", "head"]:
			var i := rig.find_bone(bone)
			if i < 0:
				print("BONE missing ", bone)
				continue
			var world := rig.global_transform * rig.get_bone_global_pose(i).origin
			print("BONE ", bone, " world=", world, " rel=", world - _player.global_position)
	if _player.motion != null:
		print("CLIP ", _player.motion._mixamo_clip, " SRC ", _player.motion._src_ready)
	if _skate != null and _skate.has_method("get_board_visual_origin"):
		print("BOARD_ORIGIN ", _skate.call("get_board_visual_origin"))


func _first_mesh(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D:
		return node as MeshInstance3D
	for child in node.get_children():
		var found := _first_mesh(child)
		if found != null:
			return found
	return null


func _world_aabb(mi: MeshInstance3D) -> AABB:
	var local := mi.get_aabb()
	var xf := mi.global_transform
	var pts: Array[Vector3] = []
	for i in 8:
		pts.append(xf * local.get_endpoint(i))
	var out := AABB(pts[0], Vector3.ZERO)
	for p in pts:
		out = out.expand(p)
	return out
