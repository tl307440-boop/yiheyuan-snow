extends SceneTree


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://assets/models/props/street_skateboard.glb") as PackedScene
	var inst := packed.instantiate() as Node3D
	root.add_child(inst)
	_dump(inst, 0)
	print("ROOT_AABB ", _world_aabb(inst))
	quit(0)


func _dump(n: Node, depth: int) -> void:
	var pad := "  ".repeat(depth)
	if n is Node3D:
		var n3 := n as Node3D
		print(pad, n.name, " pos=", n3.position, " scale=", n3.scale, " rot=", n3.rotation_degrees)
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		print(pad, "  mesh_aabb=", mi.mesh.get_aabb() if mi.mesh else "none")
	for c in n.get_children():
		_dump(c, depth + 1)


func _world_aabb(root_n: Node3D) -> AABB:
	var acc := AABB()
	var first := true
	var stack: Array = [root_n]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
			var mi := node as MeshInstance3D
			var world := mi.global_transform * mi.mesh.get_aabb()
			if first:
				acc = world
				first = false
			else:
				acc = acc.merge(world)
		for c in node.get_children():
			stack.append(c)
	return acc
