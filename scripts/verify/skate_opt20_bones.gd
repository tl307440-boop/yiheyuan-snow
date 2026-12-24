extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var src := (load("res://assets/animations/mixamo/skate_idle.glb") as PackedScene).instantiate()
	root.add_child(src)
	var skel := src.find_child("Skeleton3D", true, false) as Skeleton3D
	print("SRC_COUNT ", skel.get_bone_count())
	for i in skel.get_bone_count():
		print("SRC ", i, " ", skel.get_bone_name(i), " parent=", skel.get_bone_parent(i), " rest=", skel.get_bone_rest(i).origin)
	var ap := src.find_child("AnimationPlayer", true, false) as AnimationPlayer
	print("SRC_ANIMS ", ap.get_animation_list() if ap else [])
	if ap:
		for clip_name in ["skate_kickflip", "skate_ollie", "skate_idle"]:
			pass
		var names: PackedStringArray = ap.get_animation_list()
		if names.size() > 0:
			var clip := ap.get_animation(names[0])
			print("CLIP0 ", names[0], " tracks=", clip.get_track_count(), " len=", clip.length)
			for t in mini(clip.get_track_count(), 6):
				print("  T ", clip.track_get_path(t), " type=", clip.track_get_type(t))
	for probe in ["Hips", "LeftFoot", "LeftArm", "LeftShin", "Spine1", "Chest", "mixamorig:Hips", "mixamorig_Hips"]:
		print("FIND ", probe, " = ", skel.find_bone(probe))
	quit(0)
