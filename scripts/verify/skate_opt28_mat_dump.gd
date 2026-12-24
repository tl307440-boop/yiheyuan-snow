extends SceneTree

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	for _i in range(12):
		await process_frame
	var player := main.get_node_or_null("PlayerWalker")
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	var over := mi.get_surface_override_material(0)
	var active := mi.get_active_material(0)
	var mesh_mat := mi.mesh.surface_get_material(0)
	print("OVERRIDE ", over)
	print("ACTIVE ", active)
	print("MESH_MAT ", mesh_mat)
	if mesh_mat is BaseMaterial3D:
		var bm := mesh_mat as BaseMaterial3D
		print("MESH_ALBEDO ", bm.albedo_texture.resource_path if bm.albedo_texture else "none")
		print("MESH_NOR ", bm.normal_texture.resource_path if bm.normal_texture else "none")
	if over is ShaderMaterial:
		var sm := over as ShaderMaterial
		var alb: Variant = sm.get_shader_parameter("albedo_texture")
		var nor: Variant = sm.get_shader_parameter("normal_texture")
		print("SH_ALBEDO ", alb.resource_path if alb is Texture2D else alb)
		print("SH_NOR ", nor.resource_path if nor is Texture2D else nor)
	var glb := load("res://assets/models/characters/winter_performer.glb") as PackedScene
	var inst := glb.instantiate()
	var gmi := inst.find_child("WinterWalker", true, false) as MeshInstance3D
	if gmi == null:
		gmi = _find_mesh(inst)
	print("GLB_MI ", gmi.name if gmi else "none")
	if gmi != null:
		var gm := gmi.get_active_material(0)
		print("GLB_MAT ", gm)
		if gm is BaseMaterial3D:
			var gb := gm as BaseMaterial3D
			print("GLB_ALBEDO ", gb.albedo_texture.resource_path if gb.albedo_texture else "none")
			print("GLB_COLOR ", gb.albedo_color)
	inst.free()

	var inner := load("res://assets/models/creatures/_candidates/innerscene_urban_pigeon.glb") as PackedScene
	if inner != null:
		var b := inner.instantiate()
		var bmi := _find_mesh(b)
		print("INNER ", bmi.name if bmi else "none", " AABB ", bmi.mesh.get_aabb() if bmi else AABB())
		if bmi != null:
			var bm2 := bmi.get_active_material(0)
			print("INNER_MAT ", bm2)
			if bm2 is BaseMaterial3D:
				var ib := bm2 as BaseMaterial3D
				print("INNER_ALBEDO ", ib.albedo_texture.resource_path if ib.albedo_texture else "none", " METAL ", ib.metallic)
		b.free()
	quit(0)


func _find_mesh(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		return node as MeshInstance3D
	for child in node.get_children():
		var found := _find_mesh(child)
		if found != null:
			return found
	return null
