extends SceneTree
## Runtime facts for robe, Mixamo, ice mesh density, grind, snow zones.

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(20):
		await process_frame
		await physics_frame

	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	if player == null:
		print("NO_PLAYER")
		quit(1)
		return

	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	if mi != null and mi.mesh != null:
		print("CHAR_SURFACES ", mi.mesh.get_surface_count())
		print("CHAR_AABB ", mi.mesh.get_aabb())
		for s in mi.mesh.get_surface_count():
			var arr: Array = mi.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
			var bones: Variant = arr[Mesh.ARRAY_BONES]
			print("CHAR_SURF ", s, " VERTS ", verts.size(), " UVS ", uvs.size() if uvs != null else 0, " BONES ", bones != null)
			var src := mi.mesh.surface_get_material(s)
			if src is BaseMaterial3D:
				var bm := src as BaseMaterial3D
				print("CHAR_SRC_MAT ", bm.resource_name, " ALBEDO_TEX ", bm.albedo_texture.resource_path if bm.albedo_texture else "none", " CULL ", bm.cull_mode)
			var ov := mi.get_surface_override_material(s)
			if ov is ShaderMaterial:
				var sm := ov as ShaderMaterial
				var albedo: Variant = sm.get_shader_parameter("albedo_texture")
				print("CHAR_SHADER_ALBEDO ", albedo.resource_path if albedo is Texture2D else str(albedo))
				print("CHAR_CLEAR ", sm.get_shader_parameter("skate_clear"))

	print("SRC_READY ", player.motion.get("_src_ready") if player.motion else false)
	if player.motion != null:
		var src_player: AnimationPlayer = player.motion.get("_src_player")
		if src_player != null:
			print("SRC_CLIPS ", src_player.get_animation_list())
		var src_skel: Skeleton3D = player.motion.get("_src_skel")
		if src_skel != null:
			print("SRC_BONES ", src_skel.get_bone_count(), " LeftFoot ", src_skel.find_bone("LeftFoot"), " Hips ", src_skel.find_bone("Hips"))

	var lake := main.find_child("LakeSurface", true, false) as MeshInstance3D
	if lake != null and lake.mesh != null:
		var larr: Array = lake.mesh.surface_get_arrays(0)
		print("LAKE_VERTS ", (larr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), " AABB ", lake.mesh.get_aabb(), " POS ", lake.global_position)
		if lake.mesh is PlaneMesh:
			var pm := lake.mesh as PlaneMesh
			print("LAKE_SUB ", pm.subdivide_width, "x", pm.subdivide_depth, " SIZE ", pm.size)
	var detail := main.find_child("PlayIceDetail", true, false) as MeshInstance3D
	print("PLAY_ICE_NODE ", detail != null)
	if detail != null and detail.mesh != null:
		var darr: Array = detail.mesh.surface_get_arrays(0)
		print("DETAIL_VERTS ", (darr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), " AABB ", detail.mesh.get_aabb(), " POS ", detail.global_position)
		if detail.mesh is PlaneMesh:
			var dpm := detail.mesh as PlaneMesh
			print("DETAIL_SUB ", dpm.subdivide_width, "x", dpm.subdivide_depth, " SIZE ", dpm.size)
		if lake != null and lake.get_active_material(0) is ShaderMaterial:
			print("PLAY_HOLE ", (lake.get_active_material(0) as ShaderMaterial).get_shader_parameter("play_hole"))

	var IceQ = load("res://scripts/world/ice_surface_query.gd")
	print("MASK ice5,-76 ", IceQ.snow_mask_at(5.0, -76.0))
	print("MASK shore8.55,-18.9 ", IceQ.snow_mask_at(8.55, -18.9))
	print("MASK split6.4,-22.4 ", IceQ.snow_mask_at(6.4, -22.4))
	print("MASK open-8,-90 ", IceQ.snow_mask_at(-8.0, -90.0))

	var board := player.find_child("StreetSkateboard", true, false)
	print("BOARD ", board != null, " FALLBACK ", player.find_child("FallbackDeck", true, false) != null)
	var flock := main.find_child("LakeFlock", true, false) as MultiMeshInstance3D
	if flock != null and flock.multimesh != null and flock.multimesh.mesh != null:
		print("PIGEON_AABB ", flock.multimesh.mesh.get_aabb(), " SURF ", flock.multimesh.mesh.get_surface_count())

	var rail := main.find_child("EastIceCoping", true, false) as Node3D
	print("RAIL ", rail != null, " POS ", rail.global_position if rail else Vector3.ZERO)
	if rail != null:
		var coping := rail.find_child("CopingBody", true, false) as MeshInstance3D
		if coping != null and coping.mesh != null:
			print("COPING_AABB ", coping.mesh.get_aabb())

	print("SKATE_OPT44_DIAG_DONE")
	quit(0)
