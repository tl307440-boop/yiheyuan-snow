extends SceneTree

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var packed := load("res://assets/models/characters/winter_performer.glb") as PackedScene
	var inst := packed.instantiate()
	root.add_child(inst)
	var ap := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var skel := inst.find_child("Skeleton3D", true, false) as Skeleton3D
	print("AP path ", ap.get_path())
	print("SKEL path ", skel.get_path())
	print("path_to skel ", ap.get_path_to(skel))
	print("root node ", ap.root_node, " resolved ", ap.get_node(ap.root_node))
	var anim := ap.get_animation("Idle")
	print("Idle tracks ", anim.get_track_count())
	for i in mini(anim.get_track_count(), 8):
		print("  ", anim.track_get_type(i), " ", anim.track_get_path(i))
	quit(0)
