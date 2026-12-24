extends SceneTree

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	for _i in range(8):
		await process_frame
	var player := get_first_node_in_group("player_walker") as WalkerController
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	print("MI ", mi)
	if mi != null:
		print(" override0 ", mi.get_surface_override_material(0))
		print(" material_override ", mi.material_override)
		print(" mesh_mat0 ", mi.mesh.surface_get_material(0) if mi.mesh else null)
		print(" skin ", mi.skin)
		print(" skeleton ", mi.get_skeleton_path())
		var arrays: Array = mi.mesh.surface_get_arrays(0)
		print(" has_custom0 ", arrays[Mesh.ARRAY_CUSTOM0] != null)
		print(" format ", mi.mesh.surface_get_format(0))
	var shader := load("res://assets/shaders/winter_performer.gdshader") as Shader
	print("SHADER ", shader, " code_len=", shader.code.length() if shader else 0)
	var skel := player.find_child("Skeleton3D", true, false) as Skeleton3D
	var anim := player.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if player.motion != null and player.motion.tree != null:
		player.motion.tree.active = false
	if anim != null:
		anim.play("SkateIdle")
		anim.advance(0.0)
		await process_frame
		print("CLIP_IDLE hips=", skel.get_bone_pose_position(skel.find_bone("hips")), " thigh=", skel.get_bone_pose_rotation(skel.find_bone("thigh_l")))
		anim.play("SkateKickflip")
		anim.advance(0.32)
		await process_frame
		print("CLIP_KICK hips=", skel.get_bone_pose_position(skel.find_bone("hips")), " thigh=", skel.get_bone_pose_rotation(skel.find_bone("thigh_l")), " foot=", skel.get_bone_pose_rotation(skel.find_bone("foot_l")))
	quit(0)
