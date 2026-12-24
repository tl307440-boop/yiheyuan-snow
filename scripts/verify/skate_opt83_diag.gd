extends SceneTree
## Live facts: GLB board/birds, Mixamo shred, grind seat, ice/snow.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
var _out_dir := ProjectSettings.globalize_path("res://screenshots/realism")
var _player: WalkerController
var _skate: SkateStateModule


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_out_dir)
	var packed := load(MAIN_SCENE_PATH) as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(28):
		await process_frame
	_hide_ui(main)
	_player = main.get_node_or_null("PlayerWalker") as WalkerController
	_skate = _player.get_node_or_null("SkateStateModule") as SkateStateModule
	_dump_assets()
	_dump_pigeon_candidates()

	_player.global_position = Vector3(5.0, -1.12, -74.2)
	_player.set_third_person(true)
	_player.set_movement_enabled(true)
	if _skate != null:
		_skate.walk_tick_query()
		_skate.try_mount()
	for _j in range(36):
		_hold_glide()
		await physics_frame
		await process_frame
		_hold_glide()

	print("CLIP ", _player.motion._mixamo_clip if _player.motion else "", " SRC ", _player.motion._src_ready if _player.motion else false)
	print("BOARD_GLB ", _player.find_child("StreetSkateboard", true, false) != null)
	print("FALLBACK ", _player.find_child("FallbackDeck", true, false) != null)
	_dump_board()
	_dump_bones("GLIDE")
	_dump_feet("GLIDE")
	_dump_cloth()

	if _player.motion != null:
		_player.motion.debug_skip_skate_bones = true
	for _k in range(16):
		_hold_glide()
		await physics_frame
		await process_frame
		_hold_glide()
	_dump_bones("SKIP")
	_dump_feet("SKIP")
	if _player.motion != null:
		_player.motion.debug_skip_skate_bones = false

	if _skate != null:
		_skate.mode = SkateStateModule.Mode.TRICK
		_skate.set("_trick_name", "kickflip")
		_skate.set("_trick_t", 0.36)
		_skate.set("_trick_dur", 0.72)
	for _f in range(12):
		_hold_kick()
		await physics_frame
		await process_frame
		_hold_kick()
	print("KICK CLIP ", _player.motion._mixamo_clip if _player.motion else "")
	_dump_bones("KICK")
	_dump_feet("KICK")
	_dump_src_motion()

	_try_grind_probe()
	print("SNOW_ICE ", IceSurfaceQuery.snow_mask_at(5.0, -74.2), " SNOW_SHORE ", IceSurfaceQuery.snow_mask_at(8.6, -69.4))
	print("OPT83_DIAG_DONE")
	quit(0)


func _dump_assets() -> void:
	print("EXISTS board ", ResourceLoader.exists("res://assets/models/props/street_skateboard.glb"))
	print("EXISTS pigeon ", ResourceLoader.exists("res://assets/models/creatures/city_pigeon.glb"))
	print("EXISTS idle ", ResourceLoader.exists("res://assets/animations/mixamo/skate_idle.glb"))
	print("EXISTS kick ", ResourceLoader.exists("res://assets/animations/mixamo/skate_kickflip.glb"))
	var flock := current_scene.find_child("LakeFlock", true, false) as MultiMeshInstance3D
	if flock != null and flock.multimesh != null and flock.multimesh.mesh != null:
		var mesh := flock.multimesh.mesh
		print("PIGEON_VERTS ", _vert_count(mesh), " AABB ", mesh.get_aabb(), " SURF ", mesh.get_surface_count())
		var mat := flock.material_override
		print("PIGEON_MAT ", mat)
		if mat is ShaderMaterial:
			var sm := mat as ShaderMaterial
			print("PIGEON_ALBEDO ", sm.get_shader_parameter("albedo_texture"))
			print("PIGEON_NORMAL ", sm.get_shader_parameter("normal_texture"))


func _dump_pigeon_candidates() -> void:
	for path in [
		"res://assets/models/creatures/city_pigeon.glb",
		"res://assets/models/creatures/_candidates/innerscene_urban_pigeon.glb",
		"res://assets/models/creatures/_candidates/carve_slate_pigeon.glb",
	]:
		if not ResourceLoader.exists(path):
			print("CAND_MISS ", path)
			continue
		var packed := load(path) as PackedScene
		if packed == null:
			print("CAND_NULL ", path)
			continue
		var inst := packed.instantiate()
		var mi := _find_mesh(inst)
		if mi == null or mi.mesh == null:
			print("CAND_NOMESH ", path)
			inst.free()
			continue
		print("CAND ", path.get_file(), " VERTS ", _vert_count(mi.mesh), " AABB ", mi.mesh.get_aabb(), " SURF ", mi.mesh.get_surface_count(), " NAME ", mi.name)
		var mat := mi.get_active_material(0)
		if mat is BaseMaterial3D:
			var bm := mat as BaseMaterial3D
			print("  ALB ", bm.albedo_texture, " NOR ", bm.normal_texture, " RGH ", bm.roughness_texture)
		inst.free()


func _dump_board() -> void:
	var board := _player.find_child("StreetSkateboard", true, false)
	if board == null:
		print("NO_STREET_BOARD")
		return
	_dump_node_meshes(board, 0)


func _dump_node_meshes(node: Node, depth: int) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var box := mi.global_transform * mi.mesh.get_aabb() if mi.mesh != null else AABB()
		print("MESH ", "  ".repeat(depth), mi.name, " AABB ", box, " MAT ", mi.get_active_material(0))
	for child in node.get_children():
		_dump_node_meshes(child, depth + 1)


func _dump_bones(tag: String) -> void:
	var skel := _player.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel == null:
		print(tag, " NO_SKEL")
		return
	for bone in ["hips", "spine", "thigh_l", "shin_l", "foot_l", "foot_r", "upper_arm_l", "hem_l", "train"]:
		var i := skel.find_bone(bone)
		if i < 0:
			continue
		print(tag, " BONE ", bone, " ROT ", skel.get_bone_pose_rotation(i), " POS ", skel.get_bone_pose_position(i))


func _dump_feet(tag: String) -> void:
	var skel := _player.find_child("Skeleton3D", true, false) as Skeleton3D
	var root_n := _player.get_node_or_null("CharacterRoot") as Node3D
	print(tag, " ROOT_Y ", root_n.position.y if root_n else -1, " ROOT_YAW ", root_n.rotation.y if root_n else -1, " PLAYER_Y ", _player.global_position.y)
	if skel == null:
		return
	var deck_top := -999.0
	var board_mi := _player.find_child("skateboard_mesh", true, false) as MeshInstance3D
	if board_mi != null and board_mi.mesh != null:
		var box: AABB = board_mi.global_transform * board_mi.mesh.get_aabb()
		deck_top = box.position.y + box.size.y
		print(tag, " DECK ", box, " TOP ", deck_top)
	for bone in ["foot_l", "foot_r", "hips", "head"]:
		var i := skel.find_bone(bone)
		if i < 0:
			continue
		var world: Vector3 = skel.global_transform * skel.get_bone_global_pose(i).origin
		print(tag, " ", bone, " W ", world, " DY ", world.y - deck_top)


func _dump_cloth() -> void:
	var mi := _player.find_child("WinterWalker", true, false) as MeshInstance3D
	if mi == null:
		print("NO_MESH")
		return
	var mat := mi.get_active_material(0)
	if mat is ShaderMaterial:
		var sm := mat as ShaderMaterial
		print("CLEAR ", sm.get_shader_parameter("skate_clear"), " READY ", sm.get_shader_parameter("skate_rest_ready"))
		print("ORIGIN ", sm.get_shader_parameter("skate_origin"), " AXIS ", sm.get_shader_parameter("skate_axis"))
		print("FOOT_L ", sm.get_shader_parameter("skate_foot_l"), " FOOT_R ", sm.get_shader_parameter("skate_foot_r"))


func _dump_src_motion() -> void:
	if _player.motion == null or _player.motion._src_skel == null:
		print("NO_SRC")
		return
	var src: Skeleton3D = _player.motion._src_skel
	print("SRC_BONES ", src.get_bone_count(), " CLIP ", _player.motion._src_player.current_animation if _player.motion._src_player else "")
	for bone in ["Hips", "LeftFoot", "RightFoot", "LeftArm", "Head"]:
		var i := src.find_bone(bone)
		if i < 0:
			i = src.find_bone("mixamorig:" + bone)
		if i < 0:
			print("SRC_MISS ", bone)
			continue
		print("SRC ", bone, " POS ", src.get_bone_global_pose(i).origin)


func _try_grind_probe() -> void:
	var rail := current_scene.find_child("EastIceCoping", true, false) as Node3D
	if rail == null:
		print("NO_RAIL")
		return
	print("RAIL_TOP ", rail.get_meta("grind_top_y"), " A ", rail.get_meta("grind_a"), " B ", rail.get_meta("grind_b"))
	if _skate != null:
		_skate.mode = SkateStateModule.Mode.GRIND
		_skate.set("_grind_a", rail.get_meta("grind_a"))
		_skate.set("_grind_b", rail.get_meta("grind_b"))
		_skate.set("_grind_top", float(rail.get_meta("grind_top_y")))
		_skate.set("_grind_dir", Vector3(0.0, 0.0, -1.0))
	var a: Vector3 = rail.get_meta("grind_a")
	var b: Vector3 = rail.get_meta("grind_b")
	var mid := a.lerp(b, 0.5)
	_player.global_position = Vector3(mid.x, float(rail.get_meta("grind_top_y")) - 0.046, mid.z)
	_player.velocity = Vector3(0.0, 0.0, -3.0)
	for _i in range(10):
		if _skate != null:
			_skate.mode = SkateStateModule.Mode.GRIND
		await physics_frame
		await process_frame
	print("GRIND_PLAYER_Y ", _player.global_position.y, " RIDE ", _skate.get_grind_ride_y() if _skate else -1)
	_dump_board()
	var truck := _player.find_child("skateboard_truck_front_mesh", true, false) as MeshInstance3D
	if truck == null:
		truck = _find_name_contains(_player, "truck")
	if truck != null and truck.mesh != null:
		var box: AABB = truck.global_transform * truck.mesh.get_aabb()
		print("TRUCK ", truck.name, " AABB ", box, " BOTTOM ", box.position.y)


func _hold_glide() -> void:
	if _skate != null and _skate.owns_movement():
		_skate.mode = SkateStateModule.Mode.GLIDE
	_player.global_position.x = 5.0
	_player.global_position.z = -74.2
	_player.velocity.x = 0.0
	_player.velocity.z = -0.4


func _hold_kick() -> void:
	if _skate != null:
		_skate.mode = SkateStateModule.Mode.TRICK
		_skate.set("_trick_name", "kickflip")
		_skate.set("_trick_t", 0.36)
		_skate.set("_trick_dur", 0.72)
	_player.global_position = Vector3(5.0, -0.58, -74.2)
	_player.velocity = Vector3.ZERO


func _find_mesh(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		return node as MeshInstance3D
	for child in node.get_children():
		var found := _find_mesh(child)
		if found != null:
			return found
	return null


func _find_name_contains(node: Node, needle: String) -> MeshInstance3D:
	if node is MeshInstance3D and String(node.name).to_lower().contains(needle):
		return node as MeshInstance3D
	for child in node.get_children():
		var found := _find_name_contains(child, needle)
		if found != null:
			return found
	return null


func _vert_count(mesh: Mesh) -> int:
	if mesh == null or mesh.get_surface_count() < 1:
		return 0
	var arrays: Array = mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	return verts.size()


func _hide_ui(node: Node) -> void:
	if node is CanvasLayer:
		(node as CanvasLayer).visible = false
	for child in node.get_children():
		_hide_ui(child)
