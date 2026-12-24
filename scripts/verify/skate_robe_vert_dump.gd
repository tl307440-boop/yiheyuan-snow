extends SceneTree

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var packed := load("res://assets/models/characters/winter_performer.glb") as PackedScene
	var inst := packed.instantiate()
	root.add_child(inst)
	var mi := inst.find_child("WinterWalker", true, false) as MeshInstance3D
	var mesh := mi.mesh
	print("AABB ", mi.get_aabb(), " surfaces ", mesh.get_surface_count())
	var arr: Array = mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ys := []
	var low := 0
	var mid := 0
	var min_y := 999.0
	var max_y := -999.0
	var max_r := 0.0
	var low_wide := 0
	for v in verts:
		min_y = minf(min_y, v.y)
		max_y = maxf(max_y, v.y)
		var r := Vector2(v.x, v.z).length()
		max_r = maxf(max_r, r)
		if v.y < 0.45:
			low += 1
			if r > 0.18:
				low_wide += 1
		elif v.y < 0.90:
			mid += 1
	print("verts ", verts.size(), " y ", min_y, "..", max_y, " max_r ", max_r)
	print("low<0.45 ", low, " low_wide ", low_wide, " mid ", mid)
	# sample some lowest wide verts
	var shown := 0
	for v in verts:
		var r := Vector2(v.x, v.z).length()
		if v.y < 0.25 and r > 0.22:
			print("WIDE ", v, " r=", r)
			shown += 1
			if shown >= 12:
				break
	quit(0)
