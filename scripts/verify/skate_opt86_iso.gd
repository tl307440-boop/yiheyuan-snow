extends SceneTree
## Isolate robe shred: skip bones / clear / identity retarget.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
var _out_dir := ProjectSettings.globalize_path("res://screenshots/realism")
var _player: WalkerController
var _skate: SkateStateModule
var _qa: Camera3D


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_out_dir)
	var packed := load(MAIN_SCENE_PATH) as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(28):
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
	_player.set_movement_enabled(true)
	if _skate != null:
		_skate.walk_tick_query()
		_skate.try_mount()

	await _case("skip_clear0", true, 0.0, false)
	await _case("skip_clear1", true, 1.0, false)
	await _case("ident_clear0", false, 0.0, true)
	await _case("ident_clear1", false, 1.0, true)
	await _case("full_clear0", false, 0.0, false)
	await _case("full_clear1", false, 1.0, false)
	print("skate_opt86_ISO_DONE")
	quit(0)


func _case(tag: String, skip_bones: bool, clear: float, identity: bool) -> void:
	if _player.motion != null:
		_player.motion.debug_skip_skate_bones = skip_bones
		_player.motion.debug_identity_retarget = identity
	if _player._character_model != null:
		_player._character_model.set_meta("debug_lock_clear", clear)
	if _skate != null:
		_skate.mode = SkateStateModule.Mode.GLIDE
	for _i in range(20):
		_hold()
		await physics_frame
		await process_frame
		_hold()
	var rig := _player.find_child("Skeleton3D", true, false) as Skeleton3D
	if rig != null:
		var thigh := rig.find_bone("thigh_l")
		print(tag, " THIGH ", rig.get_bone_pose_rotation(thigh).get_euler() if thigh >= 0 else Vector3.ZERO, " CLIP ", _player.motion._mixamo_clip if _player.motion else "")
	var origin := _player.global_position
	_qa.global_position = origin + Vector3(-2.15, 1.18, -2.25)
	_qa.look_at(origin + Vector3(0.0, 0.55, 0.0), Vector3.UP)
	_qa.current = true
	for _j in range(6):
		_hold()
		await physics_frame
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(_out_dir.path_join("skate_opt86_iso_%s.png" % tag))
	print("CAPTURED ", tag)


func _hold() -> void:
	if _skate != null and _skate.owns_movement():
		_skate.mode = SkateStateModule.Mode.GLIDE
	_player.global_position.x = 5.0
	_player.global_position.z = -74.2
	_player.velocity = Vector3(0.0, 0.0, -0.4)


func _hide_ui(node: Node) -> void:
	if node is CanvasLayer:
		(node as CanvasLayer).visible = false
	for child in node.get_children():
		_hide_ui(child)
