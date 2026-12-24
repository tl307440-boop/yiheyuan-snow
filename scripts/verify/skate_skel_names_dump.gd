extends SceneTree


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://assets/models/characters/winter_performer.glb") as PackedScene
	var inst := packed.instantiate()
	root.add_child(inst)
	var skel := inst.find_child("Skeleton3D", true, false) as Skeleton3D
	print("PERFORMER_BONES ", skel.get_bone_count())
	for i in skel.get_bone_count():
		print("P ", i, " ", skel.get_bone_name(i), " parent=", skel.get_bone_parent(i), " rest=", skel.get_bone_rest(i).origin)

	var src_packed := load("res://assets/animations/mixamo/skate_idle.glb") as PackedScene
	var src := src_packed.instantiate()
	root.add_child(src)
	var src_skel := src.find_child("Skeleton3D", true, false) as Skeleton3D
	print("SRC_BONES ", src_skel.get_bone_count())
	for i in src_skel.get_bone_count():
		print("S ", i, " ", src_skel.get_bone_name(i), " parent=", src_skel.get_bone_parent(i), " rest=", src_skel.get_bone_rest(i).origin)

	var anim := src.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var clip := anim.get_animation(anim.get_animation_list()[0])
	var types := {}
	for t in clip.get_track_count():
		var ty := clip.track_get_type(t)
		types[ty] = int(types.get(ty, 0)) + 1
		if t < 8:
			print("T ", t, " type=", ty, " path=", clip.track_get_path(t), " keys=", clip.track_get_key_count(t))
	print("TRACK_TYPES ", types)
	quit(0)
