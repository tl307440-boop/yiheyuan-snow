extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://assets/models/props/street_skateboard.glb") as PackedScene
	var inst := packed.instantiate() as Node3D
	root.add_child(inst)
	inst.scale = Vector3.ONE * 1.08
	_dump(inst, Transform3D.IDENTITY)
	quit(0)


func _dump(node: Node, acc: Transform3D) -> void:
	var xf := acc
	if node is Node3D:
		xf = acc * (node as Node3D).transform
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			var aabb := xf * mi.mesh.get_aabb()
			print("MESH ", mi.name, " aabb=", aabb, " ymin=", aabb.position.y, " ymax=", aabb.position.y + aabb.size.y)
	for child in node.get_children():
		_dump(child, xf)
