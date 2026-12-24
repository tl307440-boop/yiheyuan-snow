extends SceneTree

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var packed := load("res://assets/models/characters/winter_performer.glb") as PackedScene
	var inst := packed.instantiate()
	root.add_child(inst)
	var mi := inst.find_child("WinterWalker", true, false) as MeshInstance3D
	var verts: PackedVector3Array = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var boot := 0
	var boot_wide := 0
	var shown := 0
	for v in verts:
		if v.y < 0.12:
			boot += 1
			var r := Vector2(v.x, v.z).length()
			if r > 0.16:
				boot_wide += 1
			if shown < 8:
				print("BOOT ", v, " r=", r)
				shown += 1
	print("boot_verts ", boot, " boot_wide ", boot_wide)
	quit(0)
