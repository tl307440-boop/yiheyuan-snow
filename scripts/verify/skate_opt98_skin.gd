extends SceneTree
## Compare skate-mesh skin binding, boot visibility, and frozen-player cameras.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load(MAIN_SCENE_PATH) as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(32):
		await process_frame
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.velocity = Vector3.ZERO
	player.set_third_person(true)
	player.set_movement_enabled(false)
	for _w in range(12):
		await physics_frame
		await process_frame
	player.set_movement_enabled(true)
	skate.walk_tick_query()
	skate.try_mount()
	for _j in range(24):
		skate.mode = SkateStateModule.Mode.GLIDE
		player.global_position = Vector3(5.0, player.global_position.y, -74.2)
		player.velocity = Vector3.ZERO
		await physics_frame
		await process_frame
	var walk := player.find_child("WinterWalker", true, false) as MeshInstance3D
	var skate_mi := player.find_child("WinterWalkerSkate", true, false) as MeshInstance3D
	print("WALK path=", walk.get_path() if walk else NodePath(), " skel=", walk.skeleton if walk else NodePath(), " skin=", walk.skin != null if walk else false, " vis=", walk.visible if walk else false)
	print("SKATE path=", skate_mi.get_path() if skate_mi else NodePath(), " skel=", skate_mi.skeleton if skate_mi else NodePath(), " skin=", skate_mi.skin != null if skate_mi else false, " vis=", skate_mi.visible if skate_mi else false)
	if skate_mi != null:
		var skel_node := skate_mi.get_node_or_null(skate_mi.skeleton)
		print("SKATE skel_node=", skel_node)
		print("SKATE xf=", skate_mi.global_transform)
		print("WALK xf=", walk.global_transform if walk else Transform3D.IDENTITY)
	var rig := player.find_child("Skeleton3D", true, false) as Skeleton3D
	if rig != null:
		for bone in ["foot_l", "foot_r", "shin_l", "thigh_l", "hips"]:
			var i := rig.find_bone(bone)
			var world := rig.global_transform * rig.get_bone_global_pose(i).origin
			print("BONE ", bone, " ", world)
	_sample_mesh(skate_mi, "SKATE_REST")
	_sample_mesh(walk, "WALK_REST")
	_sample_skinned(skate_mi, "SKATE_SKIN")
	_sample_skinned(walk, "WALK_SKIN")
	var mount := player.get_node_or_null("SkateboardMount") as Node3D
	print("MOUNT vis=", mount.visible if mount else false, " pos=", mount.global_position if mount else Vector3.ZERO)
	print("BOARD vis children:")
	if mount != null:
		_print_vis(mount, 0)
	print("skate_opt98_SKIN_DONE")
	quit(0)


func _sample_mesh(mi: MeshInstance3D, tag: String) -> void:
	if mi == null or mi.mesh == null:
		print(tag, " NO_MESH")
		return
	var arrays: Array = mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var low := 0
	var high := 0
	var ymin := 999.0
	var ymax := -999.0
	var bootish := 0
	for i in range(0, verts.size(), 17):
		var w := mi.global_transform * verts[i]
		ymin = minf(ymin, w.y)
		ymax = maxf(ymax, w.y)
		if w.y < -1.05:
			low += 1
		if w.y > -0.2:
			high += 1
		if w.y < -0.95 and absf(w.x - 5.0) < 0.25:
			bootish += 1
	print(tag, " samples ymin=", ymin, " ymax=", ymax, " low=", low, " high=", high, " near_boot=", bootish, " n=", verts.size())


func _sample_skinned(mi: MeshInstance3D, tag: String) -> void:
	if mi == null or mi.mesh == null:
		print(tag, " NO_MESH")
		return
	var baked := mi.bake_mesh_from_current_skeleton_pose()
	if baked == null:
		print(tag, " BAKE_FAIL")
		return
	var arrays: Array = baked.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var ymin := 999.0
	var ymax := -999.0
	var low := 0
	var bootish := 0
	var boot_ymin := 999.0
	for v in verts:
		var w := mi.global_transform * v
		ymin = minf(ymin, w.y)
		ymax = maxf(ymax, w.y)
		if w.y < -1.05:
			low += 1
		if w.y < -0.90 and absf(w.x - 5.0) < 0.28 and absf(w.z + 74.2) < 0.28:
			bootish += 1
			boot_ymin = minf(boot_ymin, w.y)
	print(tag, " ymin=", ymin, " ymax=", ymax, " low=", low, " bootish=", bootish, " boot_ymin=", boot_ymin, " n=", verts.size())


func _print_vis(node: Node, depth: int) -> void:
	if node is VisualInstance3D:
		print("  ".repeat(depth), node.name, " vis=", (node as VisualInstance3D).visible)
	for c in node.get_children():
		_print_vis(c, depth + 1)
