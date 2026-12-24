extends SceneTree
## Confirms whether ARRAY_BONES stores Skin bind indices or Skeleton3D bone indices.


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://assets/models/characters/winter_performer.glb") as PackedScene
	var inst := packed.instantiate()
	root.add_child(inst)
	var mi := inst.find_child("WinterWalker", true, false) as MeshInstance3D
	var skel := inst.find_child("Skeleton3D", true, false) as Skeleton3D
	var arr: Array = mi.mesh.surface_get_arrays(0)
	var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var uniq := {}
	var max_i := 0
	for b in bones:
		uniq[int(b)] = true
		max_i = maxi(max_i, int(b))
	print("MAX_BONE_INDEX ", max_i, " UNIQUE ", uniq.size(), " SKEL_BONES ", skel.get_bone_count(), " SKIN_BINDS ", mi.skin.get_bind_count())
	var keys: Array = uniq.keys()
	keys.sort()
	for k in keys:
		var idx := int(k)
		var bind_name := String(mi.skin.get_bind_name(idx)) if idx < mi.skin.get_bind_count() else "?"
		var bone_name := skel.get_bone_name(idx) if idx < skel.get_bone_count() else "?"
		print("IDX ", idx, " as_bind=", bind_name, " as_bone=", bone_name)
	print("AABB ", mi.mesh.get_aabb())
	quit(0)
