extends SceneTree

const FRAMES := 600
var destination := ""
var world: YiheyuanMain
var actor: WalkerController
var lens: Camera3D
var memory: Dictionary


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--frames="):
			destination = argument.trim_prefix("--frames=")
	call_deferred("record")


func keyboard(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)


func position_actor(point: Vector3, yaw: float) -> void:
	actor.global_position = point
	actor.set_look_angles(yaw, 0)
	actor.velocity = Vector3.ZERO
	actor.force_refresh_surface()


func aim(eye: Vector3, subject: Vector3, degrees: float) -> void:
	lens.global_position = eye
	lens.look_at(subject)
	lens.fov = degrees
	lens.current = true


func stage(frame: int) -> void:
	if frame == 0:
		keyboard(KEY_ALT, true)
		keyboard(KEY_W, true)
	if frame == 97:
		keyboard(KEY_W, false)
		keyboard(KEY_ALT, false)
	if frame == 120:
		actor.set_movement_enabled(false)
		position_actor(Vector3(-16, -.48, -72.84), PI / 2)
	if frame == 195:
		position_actor(Vector3(.75, 0, -6), 0.0)
		world.bench_sit.sit_at_spot_index(0, true)
		world.bench_sit.dusk_to_night_cycle_sec = 13
	if frame == 300:
		world.bench_sit.stand_up(true)
		actor.set_movement_enabled(false)
		position_actor(Vector3(6.4, 0, -43.9), -1.45)
		world.atmosphere.set_preset(1, true)
		actor.set_photo_mode_active(true)
		world.snowman_spot.set_stage(5, false)
	if frame == 373:
		memory = actor.motion.last_pose.duplicate(true)
	if frame == 390:
		position_actor(Vector3(8.15, 0, -44.0), 1.57)
		world.atmosphere.set_preset(2)
	if frame == 487:
		world.photo_journal._echo.remember(actor, [{"pose": memory}])
	if frame < 120:
		var subject := actor.global_position + Vector3(0, .93, 0)
		var progress := smoothstep(0, 119, frame)
		aim(subject + Vector3(2.88, .29, 1.05 + .98 * progress), subject + Vector3(0, 0, .08), 46 - 5 * progress)
	elif frame < 195:
		var progress := smoothstep(120, 194, frame)
		aim(Vector3(-17.73 + .30 * progress, .85, -74.86), Vector3(-16.02, .46, -72.92), 51)
	elif frame < 300:
		var progress := smoothstep(195, 299, frame)
		aim(Vector3(-.41, 1.22, -4.56 - .63 * progress), Vector3(1.85, .88, -6.0), 46)
	elif frame < 390:
		var progress := smoothstep(300, 389, frame)
		aim(Vector3(5.45 + progress * .48, 1.21, -40.22), Vector3(6.72, .95, -44.0), 45)
	elif frame < 480:
		var progress := smoothstep(390, 479, frame)
		aim(Vector3(6.72 + .55 * progress, 1.43, -42.54), Vector3(8.13, 1.31, -44.0), 35)
	else:
		var progress := smoothstep(480, 599, frame)
		aim(Vector3(5.47 - .35 * progress, 1.32, -39.32 + progress * .62), Vector3(7.18, 1.12, -44.0), 50)


func record() -> void:
	if destination.is_empty() or DisplayServer.get_name() == "headless":
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(destination)
	root.content_scale_size = Vector2i(720, 1280)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	world = load("res://scenes/main.tscn").instantiate()
	world.get_node("PhotoJournal").journal_path = destination.path_join("test.json")
	world.get_node("SnowmanSpot").progress_path = destination.path_join("snow.json")
	root.add_child(world)
	current_scene = world
	actor = world.player_walker
	actor.set_third_person(true)
	world.minimal_hud.visible = false
	world.photo_journal.visible = false
	lens = Camera3D.new()
	world.add_child(lens)
	lens.near = .06
	lens.far = 1100
	lens.keep_aspect = Camera3D.KEEP_HEIGHT
	position_actor(Vector3(.21, 0, -10), -PI / 2)
	world.atmosphere.set_preset(0, true)
	aim(Vector3(3.09, 1.22, -8.95), Vector3(.21, .93, -10), 46)
	for warmup in 36:
		await process_frame
	for frame in FRAMES:
		stage(frame)
		if frame in [120, 195, 300, 390]:
			for settle in 5:
				await process_frame
				lens.current = true
		await RenderingServer.frame_post_draw
		var still := root.get_texture().get_image()
		if still.get_size() != Vector2i(720, 1280):
			push_error("Unexpected portrait size %s" % still.get_size())
			quit(4)
			return
		if frame % 60 == 0:
			print(frame, " ", still.get_size(), " ", actor.global_position, " ", actor._current_anim)
		if still.save_jpg(destination.path_join("%04d.jpg" % frame), .96) != OK:
			quit(3)
			return
		await process_frame
	world._stop_all_audio_players(world)
	await create_timer(.3).timeout
	world.queue_free()
	await process_frame
	await process_frame
	quit()
