extends SceneTree
## Runtime facts for robe clearance, Mixamo pose, rails, and ice/snow masks.

const IceQ := preload("res://scripts/world/ice_surface_query.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(12):
		await process_frame
		await physics_frame

	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	if player == null:
		print("DIAG_FAIL no player")
		quit(1)
		return
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.velocity = Vector3.ZERO
	player.set_third_person(true)
	player.set_movement_enabled(false)
	if skate != null:
		skate.walk_tick_query()
		skate.try_mount()
	for _j in range(24):
		await physics_frame
		await process_frame

	var board := player.find_child("StreetSkateboard", true, false)
	var fallback := player.find_child("FallbackDeck", true, false)
	print("BOARD_GLB ", board != null, " FALLBACK ", fallback != null)
	var mesh := player.find_child("WinterWalker", true, false) as MeshInstance3D
	print("MESH ", mesh != null, " VISIBLE ", mesh.visible if mesh else false)
	if mesh != null and mesh.mesh != null:
		print("MESH_AABB ", mesh.mesh.get_aabb(), " XFORM ", mesh.global_transform)
		print("MESH_SCALE ", mesh.global_transform.basis.get_scale())
		var mat := mesh.get_surface_override_material(0)
		if mat is ShaderMaterial:
			var sm := mat as ShaderMaterial
			print("CLEAR ", sm.get_shader_parameter("skate_clear"))
			print("ORIGIN ", sm.get_shader_parameter("skate_origin"))
			print("AXIS ", sm.get_shader_parameter("skate_axis"))
			print("FOOT_L ", sm.get_shader_parameter("skate_foot_l"))
			print("FOOT_R ", sm.get_shader_parameter("skate_foot_r"))
	var root_n := player.get_node_or_null("CharacterRoot") as Node3D
	if root_n != null:
		print("CHAR_ROOT rot=", root_n.rotation, " pos=", root_n.position)
	if player.motion != null:
		print("SRC ", player.motion.get("_src_ready"), " CLIP ", player.motion.get("_mixamo_clip"))
	var IcePlay := main.find_child("IcePlayground", true, false)
	var flock := IcePlay.get_node_or_null("LakeFlock") as MultiMeshInstance3D if IcePlay != null else null
	if flock != null and flock.multimesh != null and flock.multimesh.mesh != null:
		print("PIGEON_AABB ", flock.multimesh.mesh.get_aabb())
	var rail := main.find_child("EastIceCoping", true, false) as Node3D
	if rail != null:
		var body := rail.get_node_or_null("CopingBody") as MeshInstance3D
		if body != null and body.mesh != null:
			print("COPING_AABB ", body.mesh.get_aabb())
		print("GROOVE_L ", rail.get_node_or_null("GrindGroove_L") != null)

	print("MASK_RIDER ", IceQ.snow_mask_at(player.global_position.x, player.global_position.z))
	print("MASK_BARE_CAM ", IceQ.snow_mask_at(5.1, -78.6))
	print("MASK_SHORE_CAM ", IceQ.snow_mask_at(8.72, -18.5))
	print("MASK_ZONE ", IceQ.snow_mask_at(6.6, -20.4))
	print("DRAG ice=", skate.ice_drag if skate else -1, " snow=", skate.snow_drag if skate else -1, " mask=", skate.snow_mask if skate else -1)
	print("DIAG_DONE")
	quit(0)
