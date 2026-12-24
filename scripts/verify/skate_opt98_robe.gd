extends SceneTree
## Frozen-player robe A/B: walk mesh vs skate mesh, clear 0 vs 1.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
var _out_dir := ProjectSettings.globalize_path("res://screenshots/realism")
var _player: WalkerController
var _skate: SkateStateModule
var _qa: Camera3D
var _tp: Camera3D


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
	_tp = _player.get_node_or_null("ThirdPersonRig/SpringArm3D/ThirdPersonCamera") as Camera3D
	_qa = Camera3D.new()
	_qa.fov = 34.0
	main.add_child(_qa)
	_freeze()
	_player.set_third_person(true)
	for _w in range(10):
		await physics_frame
		await process_frame
		_freeze()
	_player.set_movement_enabled(true)
	_skate.walk_tick_query()
	_skate.try_mount()
	for _j in range(24):
		_hold()
		await physics_frame
		await process_frame
	_dump_weights()

	var walk := _player.find_child("WinterWalker", true, false) as MeshInstance3D
	var skate_mi := _player.find_child("WinterWalkerSkate", true, false) as MeshInstance3D
	var model := _player.get("_character_model") as Node3D

	# Current skate mesh + clear 1
	await _shot("skate_opt98_robe_skate_clear1")

	if model != null:
		model.set_meta("debug_lock_clear", 0.0)
	for _a in range(8):
		_hold()
		await process_frame
	await _shot("skate_opt98_robe_skate_clear0")

	if model != null:
		model.set_meta("debug_lock_clear", 1.0)
	if walk != null:
		walk.visible = true
	if skate_mi != null:
		skate_mi.visible = false
	for _b in range(8):
		_hold()
		await process_frame
	await _shot("skate_opt98_robe_walk_clear1")

	if model != null:
		model.set_meta("debug_lock_clear", 0.0)
	for _c in range(8):
		_hold()
		await process_frame
	await _shot("skate_opt98_robe_walk_clear0")
	print("skate_opt98_ROBE_DONE")
	quit(0)


func _dump_weights() -> void:
	var walk := _player.find_child("WinterWalker", true, false) as MeshInstance3D
	var skate_mi := _player.find_child("WinterWalkerSkate", true, false) as MeshInstance3D
	_weight_report(walk, "WALK")
	_weight_report(skate_mi, "SKATE")


func _weight_report(mi: MeshInstance3D, tag: String) -> void:
	if mi == null or mi.mesh == null or mi.skin == null:
		print(tag, " NO")
		return
	var arrays: Array = mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones = arrays[Mesh.ARRAY_BONES]
	var weights = arrays[Mesh.ARRAY_WEIGHTS]
	var cloth := 0
	var mixed := 0
	var hips_only := 0
	var stride := 4
	var cloth_ids := {}
	for i in mi.skin.get_bind_count():
		var nm := String(mi.skin.get_bind_name(i))
		if ["hem_l", "hem_r", "train", "ribbon_l", "ribbon_r", "silk_l", "silk_r"].has(nm):
			cloth_ids[i] = nm
	for vi in verts.size():
		if verts[vi].y > 1.05 or verts[vi].y < 0.02:
			continue
		var cloth_w := 0.0
		var hips_w := 0.0
		var other := 0.0
		for k in stride:
			var idx := vi * stride + k
			if idx >= bones.size():
				break
			var b := int(bones[idx])
			var w := float(weights[idx])
			if w < 0.001:
				continue
			if cloth_ids.has(b):
				cloth_w += w
			elif String(mi.skin.get_bind_name(b)) == "hips":
				hips_w += w
			else:
				other += w
		if cloth_w > 0.12:
			cloth += 1
			if other > 0.08:
				mixed += 1
			if hips_w > 0.5 and cloth_w > 0.3:
				hips_only += 1
	print(tag, " cloth_verts=", cloth, " mixed_body=", mixed, " hips_hem=", hips_only)


func _freeze() -> void:
	_player.global_position = Vector3(5.0, -1.12, -74.2)
	_player.velocity = Vector3.ZERO
	_player.set_movement_enabled(false)


func _hold() -> void:
	_player.global_position.x = 5.0
	_player.global_position.z = -74.2
	_player.velocity = Vector3.ZERO
	if _skate != null:
		_skate.mode = SkateStateModule.Mode.GLIDE


func _shot(shot: String) -> void:
	_hold()
	if _player.get_camera() != null:
		_player.get_camera().current = false
	if _tp != null:
		_tp.current = false
	var origin := _player.global_position
	_qa.global_position = origin + Vector3(-2.15, 1.18, -2.25)
	_qa.look_at(origin + Vector3(0.0, 0.62, 0.0), Vector3.UP)
	_qa.current = true
	for _i in range(8):
		_hold()
		if _tp != null:
			_tp.current = false
		_qa.current = true
		await process_frame
	await process_frame
	await process_frame
	print("SHOT_BEGIN ", shot)
	root.get_viewport().get_texture().get_image().save_png(_out_dir.path_join("%s.png" % shot))
	print("CAPTURED ", shot, " player=", _player.global_position)


func _hide_ui(node: Node) -> void:
	if node is CanvasLayer:
		(node as CanvasLayer).visible = false
	elif node is Control:
		(node as Control).visible = false
	for child in node.get_children():
		_hide_ui(child)
