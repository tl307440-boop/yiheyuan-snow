extends SceneTree
## Dump performer mesh/skin/animation facts in corridor and on ice.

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
	for _i in range(18):
		await process_frame
	var hud := main.get_node_or_null("MinimalHUD")
	if hud is CanvasLayer:
		(hud as CanvasLayer).visible = false
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	player.set_third_person(true)
	player.set_movement_enabled(false)
	var qa := Camera3D.new()
	qa.fov = 40.0
	main.add_child(qa)

	_dump_char(player, "SPAWN")
	await _cam_look(qa, player.global_position + Vector3(1.8, 1.15, 1.6), player.global_position + Vector3(0.0, 0.9, 0.0))
	await _save("skate_opt28_char_spawn")

	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	if mi != null:
		var shader_mat := mi.get_surface_override_material(0)
		print("OVERRIDE ", shader_mat)
		mi.set_surface_override_material(0, null)
		for _k in range(8):
			await process_frame
		await _save("skate_opt28_char_noshader")
		if shader_mat != null:
			mi.set_surface_override_material(0, shader_mat)

	player.global_position = Vector3(5.0, -1.12, -74.2)
	for _j in range(12):
		await physics_frame
		await process_frame
	_dump_char(player, "ICEWALK")
	await _cam_look(qa, player.global_position + Vector3(1.8, 0.85, 1.6), player.global_position + Vector3(0.0, 0.7, 0.0))
	await _save("skate_opt28_char_icewalk")
	print("CHAR_DUMP_DONE")
	quit(0)


func _dump_char(player: Node, tag: String) -> void:
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	print(tag, " MI ", mi != null, " SKEL ", skel != null)
	if mi != null:
		print(tag, " MESH ", mi.mesh, " SKIN ", mi.skin != null, " SKELETON_PATH ", mi.skeleton)
		print(tag, " AABB ", mi.get_aabb(), " VIS ", mi.visible, " GLOBAL ", mi.global_transform.origin)
		print(tag, " SURF ", mi.mesh.get_surface_count() if mi.mesh else -1)
		var mat := mi.get_active_material(0)
		print(tag, " MAT ", mat)
	if skel != null:
		print(tag, " BONES ", skel.get_bone_count())
		var names: PackedStringArray = PackedStringArray()
		for i in mini(skel.get_bone_count(), 12):
			names.append(skel.get_bone_name(i))
		print(tag, " BONE0 ", names)
		var hips := skel.find_bone("hips")
		var head := skel.find_bone("head")
		if hips >= 0:
			print(tag, " HIPS_G ", skel.global_transform * skel.get_bone_global_pose(hips).origin)
		if head >= 0:
			print(tag, " HEAD_G ", skel.global_transform * skel.get_bone_global_pose(head).origin)
	var anim := player.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if anim != null:
		print(tag, " ANIM ", anim.current_animation, " PLAYING ", anim.is_playing())


func _cam_look(cam: Camera3D, from: Vector3, to: Vector3) -> void:
	cam.global_position = from
	cam.look_at(to, Vector3.UP)
	cam.current = true
	for _i in range(10):
		cam.current = true
		await process_frame


func _save(shot: String) -> void:
	print("CAPTURING ", shot)
	for _i in range(8):
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(_out_dir.path_join("%s.png" % shot))
	print("CAPTURED ", shot)
