extends SceneTree
## Inspect imported CC0/Mixamo skate GLB skeletons and clip names.


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var folder := "res://assets/animations/mixamo"
	var dir := DirAccess.open(folder)
	if dir == null:
		print("NO_FOLDER")
		quit(1)
		return
	dir.list_dir_begin()
	var fname := dir.get_next()
	while fname != "":
		if fname.to_lower().ends_with(".glb"):
			_dump("%s/%s" % [folder, fname])
		fname = dir.get_next()
	dir.list_dir_end()
	quit(0)


func _dump(path: String) -> void:
	print("FILE ", path, " exists=", ResourceLoader.exists(path))
	if not ResourceLoader.exists(path):
		var gltf := GLTFDocument.new()
		var state := GLTFState.new()
		var err := gltf.append_from_file(ProjectSettings.globalize_path(path), state)
		print("  RAW_LOAD ", err)
		if err != OK:
			return
		var inst := gltf.generate_scene(state)
		_print_scene(inst)
		inst.free()
		return
	var packed := load(path) as PackedScene
	if packed == null:
		print("  PACKED_NULL")
		return
	var scene := packed.instantiate()
	_print_scene(scene)
	scene.free()


func _print_scene(inst: Node) -> void:
	var skel := inst.find_child("Skeleton3D", true, false) as Skeleton3D
	var anim := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if skel != null:
		print("  BONES ", skel.get_bone_count())
		var names: PackedStringArray = PackedStringArray()
		for i in mini(skel.get_bone_count(), 24):
			names.append(skel.get_bone_name(i))
		print("  BONE_NAMES ", ",".join(names))
	else:
		print("  NO_SKELETON")
	if anim != null:
		print("  CLIPS ", ",".join(anim.get_animation_list()))
		for clip_name in anim.get_animation_list():
			var clip := anim.get_animation(clip_name)
			print("  CLIP ", clip_name, " len=", clip.length, " tracks=", clip.get_track_count())
			if clip.get_track_count() > 0:
				print("  TRACK0 ", clip.track_get_path(0), " type=", clip.track_get_type(0))
	else:
		print("  NO_ANIM")
	_print_tree(inst, 0)


func _print_tree(n: Node, depth: int) -> void:
	if depth > 3:
		return
	print("  NODE ", "  ".repeat(depth), n.name, " ", n.get_class())
	for c in n.get_children():
		_print_tree(c, depth + 1)
