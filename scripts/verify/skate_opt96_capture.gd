extends SceneTree
## Forward+ capture after rebound skate robe, planted boots, groove grind, ice/snow, pigeon.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
var _out_dir := ProjectSettings.globalize_path("res://screenshots/realism")
var _player: WalkerController
var _skate: SkateStateModule
var _qa: Camera3D
var _hold := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_out_dir)
	var packed := load(MAIN_SCENE_PATH) as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(32):
		await process_frame
	_hide_ui(main)
	var atmo := main.get_node_or_null("AtmosphereRig")
	if atmo != null and atmo.has_method("set_preset"):
		atmo.call("set_preset", 0, true)
	_player = main.get_node_or_null("PlayerWalker") as WalkerController
	_skate = _player.get_node_or_null("SkateStateModule") as SkateStateModule
	var flock := main.find_child("LakeFlock", true, false)
	if flock != null:
		flock.set("capture_frozen", true)
	_qa = Camera3D.new()
	_qa.fov = 36.0
	main.add_child(_qa)

	_player.global_position = Vector3(5.0, -1.12, -74.2)
	_player.set_third_person(true)
	_player.set_movement_enabled(false)
	for _w in range(18):
		await physics_frame
		await process_frame
	_dump("IDLE")
	await _shot_player(Vector3(-1.72, 1.12, -1.88), Vector3(0.0, 0.92, 0.0), "skate_opt96_idle")

	_player.set_movement_enabled(true)
	if _skate != null:
		_skate.walk_tick_query()
		_skate.try_mount()
	_hold = "glide"
	for _j in range(36):
		_apply_hold()
		await physics_frame
		await process_frame
		_apply_hold()
	_dump("GLIDE")
	await _shot_player(Vector3(-2.25, 1.22, -2.35), Vector3(0.0, 0.58, 0.0), "skate_opt96_glide")
	await _shot_player(Vector3(-1.05, 0.38, -1.12), Vector3(0.02, 0.16, 0.0), "skate_opt96_feet")
	await _shot_player(Vector3(-0.42, 1.62, 0.92), Vector3(0.02, 0.14, 0.0), "skate_opt96_lookdown")
	await _shot_player(Vector3(2.25, 1.16, 2.35), Vector3(0.0, 0.58, 0.0), "skate_opt96_front")
	if _player.get_camera() != null:
		_player.get_camera().current = true
	await _save("skate_opt96_game")
	_qa.current = true

	if _skate != null:
		_skate.mode = SkateStateModule.Mode.GLIDE
		_skate.call("_do_ollie")
		for _e in range(8):
			_hold_pos()
			await physics_frame
			await process_frame
		_skate.set("_air_used_trick", false)
		_skate.call("_begin_trick")
		_skate.set("_trick_name", "kickflip")
	_hold = "kickflip"
	for _f in range(18):
		_apply_hold()
		await physics_frame
		await process_frame
		_apply_hold()
	_dump("KICK")
	await _shot_player(Vector3(-3.35, 1.18, -2.95), Vector3(0.02, 0.42, 0.0), "skate_opt96_kickflip")
	await _shot_player(Vector3(3.15, 1.12, 2.85), Vector3(0.0, 0.40, 0.0), "skate_opt96_kickflip_front")

	_hold = "grind"
	for _g in range(24):
		_apply_hold()
		await physics_frame
		await process_frame
		_apply_hold()
	_dump("GRIND")
	await _cam_look(Vector3(8.05, -0.28, -29.35), Vector3(9.52, -0.58, -30.40), "skate_opt96_grind")
	await _cam_look(Vector3(8.55, -0.48, -30.05), Vector3(9.52, -0.62, -30.40), "skate_opt96_grind_close")
	await _cam_look(Vector3(9.52, 0.18, -29.15), Vector3(9.52, -0.60, -30.55), "skate_opt96_grind_groove")
	await _cam_look(Vector3(8.55, 0.42, -29.55), Vector3(9.52, -0.58, -30.40), "skate_opt96_grind_top")
	await _cam_look(Vector3(7.55, 0.35, -28.55), Vector3(9.52, -0.05, -30.40), "skate_opt96_grind_rider")

	_hold = "glide"
	_player.global_position = Vector3(5.0, -1.12, -74.2)
	if _skate != null:
		_skate.mode = SkateStateModule.Mode.GLIDE
	for _h in range(10):
		_apply_hold()
		await physics_frame
		await process_frame
	await _cam_look(Vector3(2.6, -0.55, -76.8), Vector3(4.4, -1.16, -78.6), "skate_opt96_bare_ice")
	await _cam_look(Vector3(6.6, -0.18, -70.4), Vector3(9.4, -0.88, -68.8), "skate_opt96_shore_snow")
	await _cam_look(Vector3(4.6, -0.22, -73.4), Vector3(8.8, -0.90, -70.2), "skate_opt96_zone_split")
	var bird := Vector3(5.0, -1.05, -75.6)
	if flock != null and flock.has_method("nearest_grounded_bird"):
		var found: Vector3 = flock.call("nearest_grounded_bird", Vector3(5.0, -1.2, -74.2))
		if found.is_finite():
			bird = found + Vector3(0.0, 0.12, 0.0)
	await _cam_look(bird + Vector3(0.55, 0.22, 0.62), bird, "skate_opt96_pigeon")
	print("SNOW_ICE ", IceSurfaceQuery.snow_mask_at(5.0, -74.2), " SNOW_SHORE ", IceSurfaceQuery.snow_mask_at(8.6, -69.4), " LIVE ", _skate.snow_mask if _skate else -1)
	print("skate_opt96_CAPTURE_DONE")
	quit(0)


func _dump(tag: String) -> void:
	print("==== ", tag, " ====")
	print("BOARD_GLB ", _player.find_child("StreetSkateboard", true, false) != null, " FALLBACK ", _player.find_child("FallbackDeck", true, false) != null)
	var walk := _player.find_child("WinterWalker", true, false) as MeshInstance3D
	var skate_mi := _player.find_child("WinterWalkerSkate", true, false) as MeshInstance3D
	var shell := _player.find_child("SkateSkirtShell", true, false) as MeshInstance3D
	print("WALK_VIS ", walk.visible if walk else false, " SKATE_VIS ", skate_mi.visible if skate_mi else false, " SHELL ", shell.visible if shell else false)
	print("CLIP ", _player.motion._mixamo_clip if _player.motion else "", " SRC ", _player.motion._src_ready if _player.motion else false)
	var shown := skate_mi if skate_mi != null and skate_mi.visible else walk
	if shown != null:
		var mat := shown.get_surface_override_material(0)
		if mat is ShaderMaterial:
			print("HIDE ", (mat as ShaderMaterial).get_shader_parameter("skate_hide_cards"), " CLEAR ", (mat as ShaderMaterial).get_shader_parameter("skate_clear"), " REST ", (mat as ShaderMaterial).get_shader_parameter("skate_rest_ready"))
		if shown.mesh != null:
			var arrays: Array = shown.mesh.surface_get_arrays(0)
			print("CUSTOM0 ", arrays[Mesh.ARRAY_CUSTOM0] != null)
	var root := _player.get_node_or_null("CharacterRoot") as Node3D
	if root != null:
		print("ROOT yaw=", rad_to_deg(root.rotation.y), " y=", root.position.y)
	var rig := _player.find_child("Skeleton3D", true, false) as Skeleton3D
	if rig != null:
		for bone in ["foot_l", "foot_r", "hand_l", "hand_r"]:
			var i := rig.find_bone(bone)
			if i < 0:
				continue
			var world := rig.global_transform * rig.get_bone_global_pose(i).origin
			print("BONE ", bone, " rel_y=", world.y - _player.global_position.y)
	if _skate != null:
		print("MODE ", _skate.mode, " SNOW ", _skate.snow_mask, " GRIND_RIDE ", _skate.call("get_grind_ride_y") if _skate.has_method("get_grind_ride_y") else -1)


func _apply_hold() -> void:
	if _player == null:
		return
	if _hold == "glide":
		if _skate != null and _skate.owns_movement():
			_skate.mode = SkateStateModule.Mode.GLIDE
		_hold_pos()
		_player.velocity.x = 0.0
		_player.velocity.z = -0.4
	elif _hold == "kickflip" and _skate != null:
		_skate.mode = SkateStateModule.Mode.TRICK
		_skate.set("_trick_name", "kickflip")
		_skate.set("_trick_t", 0.36)
		_skate.set("_trick_dur", 0.72)
		_player.global_position = Vector3(5.0, -0.58, -74.2)
		_player.velocity = Vector3.ZERO
	elif _hold == "grind" and _skate != null:
		_skate.mode = SkateStateModule.Mode.GRIND
		_skate.set("_grind_a", Vector3(9.52, -1.2, -9.5))
		_skate.set("_grind_b", Vector3(9.52, -1.2, -49.8))
		_skate.set("_grind_top", -1.2 + 0.584)
		_skate.set("_grind_dir", Vector3(0.0, 0.0, -1.0))
		_player.global_position = Vector3(9.52, _skate.call("get_grind_ride_y"), -30.4)
		_player.velocity = Vector3(0.0, 0.0, -2.4)


func _hold_pos() -> void:
	_player.global_position.x = 5.0
	_player.global_position.z = -74.2


func _shot_player(offset: Vector3, look_off: Vector3, shot: String) -> void:
	var origin := _player.global_position
	await _cam_look(origin + offset, origin + look_off, shot)


func _cam_look(from: Vector3, to: Vector3, shot: String) -> void:
	_qa.global_position = from
	_qa.look_at(to, Vector3.UP)
	_qa.current = true
	for _i in range(8):
		_apply_hold()
		await process_frame
		_apply_hold()
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(_out_dir.path_join("%s.png" % shot))
	print("CAPTURED ", shot)


func _save(shot: String) -> void:
	for _i in range(6):
		_apply_hold()
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(_out_dir.path_join("%s.png" % shot))
	print("CAPTURED ", shot)


func _hide_ui(node: Node) -> void:
	if node is CanvasLayer:
		(node as CanvasLayer).visible = false
	for child in node.get_children():
		_hide_ui(child)
