extends SceneTree
## A/B robe: skate_clear 0 vs 1, plus grind 90-degree candidate dump.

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
	for _i in range(32):
		await process_frame
	_hide_ui(main)
	var atmo := main.get_node_or_null("AtmosphereRig")
	if atmo != null and atmo.has_method("set_preset"):
		atmo.call("set_preset", 0, true)
	_player = main.get_node_or_null("PlayerWalker") as WalkerController
	_skate = _player.get_node_or_null("SkateStateModule") as SkateStateModule
	_qa = Camera3D.new()
	_qa.fov = 36.0
	main.add_child(_qa)
	print("AB_READY player=", _player != null, " skate=", _skate != null)
	_player.global_position = Vector3(5.0, -1.12, -74.2)
	_player.set_third_person(true)
	_player.set_movement_enabled(true)
	for _w in range(12):
		await physics_frame
		await process_frame
	_skate.walk_tick_query()
	_skate.try_mount()
	for _j in range(28):
		_skate.mode = SkateStateModule.Mode.GLIDE
		_player.global_position.x = 5.0
		_player.global_position.z = -74.2
		await physics_frame
		await process_frame

	var model := _player.get("_character_model") as Node3D
	print("AB_MODEL ", model != null)
	if model != null:
		model.set_meta("debug_lock_clear", 0.0)
	for _a in range(8):
		await process_frame
	await _shot(Vector3(-2.25, 1.22, -2.35), Vector3(0.0, 0.58, 0.0), "skate_opt98_clear0")
	await _shot(Vector3(-1.05, 0.38, -1.12), Vector3(0.02, 0.16, 0.0), "skate_opt98_clear0_feet")

	if model != null:
		model.set_meta("debug_lock_clear", 1.0)
	for _b in range(8):
		await process_frame
	await _shot(Vector3(-2.25, 1.22, -2.35), Vector3(0.0, 0.58, 0.0), "skate_opt98_clear1")
	await _shot(Vector3(-1.05, 0.38, -1.12), Vector3(0.02, 0.16, 0.0), "skate_opt98_clear1_feet")
	print("skate_opt98_AB_DONE")
	quit(0)


func _shot(offset: Vector3, look_off: Vector3, shot: String) -> void:
	_skate.mode = SkateStateModule.Mode.GLIDE
	_player.global_position.x = 5.0
	_player.global_position.z = -74.2
	var origin := _player.global_position
	_qa.global_position = origin + offset
	_qa.look_at(origin + look_off, Vector3.UP)
	_qa.current = true
	for _i in range(8):
		_skate.mode = SkateStateModule.Mode.GLIDE
		_player.global_position.x = 5.0
		_player.global_position.z = -74.2
		await process_frame
	await process_frame
	await process_frame
	root.get_viewport().get_texture().get_image().save_png(_out_dir.path_join("%s.png" % shot))
	print("CAPTURED ", shot)


func _hide_ui(node: Node) -> void:
	if node is CanvasLayer:
		(node as CanvasLayer).visible = false
	for child in node.get_children():
		_hide_ui(child)
