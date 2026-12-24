extends SceneTree
## --fixed-fps 30 --script res://scripts/verify/winter_performance.gd -- --out-dir=...
var scene: YiheyuanMain
var w: WalkerController
var photo: PhotoModeController
var out := ""
var failed := 0


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out-dir="):
			out = arg.trim_prefix("--out-dir=")
	call_deferred("run")


func expect(ok: bool, label: String) -> void:
	print("OK " if ok else "FAIL ", label)
	if not ok:
		failed += 1


func wait_frames(n: int) -> void:
	for i in n:
		await process_frame


func shoot(tag: String) -> void:
	if DisplayServer.get_name() != "headless" and not out.is_empty():
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		expect(image.save_png(out.path_join(tag + ".png")) == OK, tag)


func place(pos: Vector3, yaw: float, lens: Vector3, target: Vector3, fov := 44.0) -> void:
	w.global_position = pos
	w.set_look_angles(yaw, 0)
	w.force_refresh_surface()
	photo.set_camera_pose(lens, target, fov)


func run() -> void:
	if not out.is_empty():
		DirAccess.make_dir_recursive_absolute(out)
	scene = load("res://scenes/main.tscn").instantiate()
	var j := scene.get_node("PhotoJournal") as PhotoJournal
	j.journal_path = "user://performance_test_%d.json" % Time.get_ticks_usec()
	scene.get_node("SnowmanSpot").progress_path = j.journal_path + ".snow"
	root.add_child(scene)
	current_scene = scene
	w = scene.player_walker
	photo = scene.photo_mode
	await wait_frames(8)
	w.set_third_person(true)
	expect(w.motion != null and w.motion.rig.get_bone_count() == 26, "26 joints")
	expect(w.motion.tree.active and w.motion.tree.tree_root.get_blend_point_count() == 3, "idle walk run")
	w.motion.update_motion(.016, 3.6, 0)
	expect(w.motion.tree.get("parameters/blend_position") > 3.5, "brisk motion")
	photo.set_photo_mode(true, true)
	scene.atmosphere.set_preset(1, true)
	place(Vector3(0, 0, -10), -PI/2, Vector3(3, 1, -8), Vector3(0, 1, -10))
	await wait_frames(15)
	expect(w.is_sheltered, "under roof")
	place(Vector3(3.6, 0, -10), -PI/2, Vector3(5.55, 1.25, -7.9), Vector3(3.6, .96, -10), 45)
	await wait_frames(32)
	expect(not w.is_sheltered and w.motion.gust_age < 1.5, "crosswind")
	expect(w.motion.spring_angles.locks_tip.length() > .01, "spring motion")
	await shoot("wind")
	scene.atmosphere.set_preset(2)
	await wait_frames(48)
	expect(w.motion.glance_age < 2, "night glance")
	await shoot("glance")
	place(Vector3(-16, -.48, -72.84), PI / 2, Vector3(-17.75, .76, -74.93), Vector3(-16, .42, -72.84), 47)
	await wait_frames(90)
	print("feet ", w.motion.smoothed_floor)
	expect(w.motion.stair > .7 and not w.is_sheltered, "pier treads")
	expect(absf(absf(w.motion.smoothed_floor.x - w.motion.smoothed_floor.y) - .24) < .01, "adjacent treads")
	await shoot("stairs")
	photo.set_photo_mode(false, true)
	w.global_position = Vector3(.8, 0, -6)
	w.set_look_angles(0, 0)
	w.force_refresh_surface()
	expect(scene.bench_sit.sit_at_nearest_bench(), "sit by lake")
	await wait_frames(50)
	expect(w.is_third_person and w.seat_weight > .98, "third person seat")
	photo.set_photo_mode(true, true)
	await wait_frames(8)
	await shoot("seat")
	photo.set_photo_mode(false, true)
	scene.bench_sit.stand_up()
	await wait_frames(30)
	expect(w.is_movement_enabled and w.seat_weight < .01, "stand control restored")
	photo.set_photo_mode(true, true)
	scene.atmosphere.set_preset(2, true)
	var here := Vector3(6.40, 0, -43.9)
	place(here, 1.57, Vector3(5.5, 1.18, -41.4), Vector3(6.78, .93, -44))
	scene.snowman_spot.set_stage(5, false)
	await wait_frames(15)
	expect(w.motion.hat_age > 5, "no greeting when facing away")
	w.set_look_angles(-1.45, 0)
	await wait_frames(33)
	expect(w.motion.hat_age < 1.6 and w.motion.hat_reach > .9, "snowman greeting")
	await shoot("hat")
	await wait_frames(52)
	await shoot("snowman")
	expect(w.motion.last_pose.get("bones", {}).size() == 26, "snapshot")
	if DisplayServer.get_name() != "headless" and not out.is_empty():
		expect(not (await photo.capture_screenshot(out.path_join("memory_source.png"))).is_empty(), "shutter")
	else:
		j.record_photo("", here, Vector3.FORWARD, "19:41", "冬雪")
	j._load_journal()
	expect(j._history.size() == 1 and j._entries.size() == 1, "journal disk roundtrip")
	place(Vector3(8.15, 0, -44), 1.57, Vector3(6.2, 1.18, -40.3), Vector3(7.23, .98, -44), 37)
	var key := InputEventKey.new()
	key.keycode = KEY_G
	key.pressed = true
	Input.parse_input_event(key)
	await wait_frames(2)
	expect(is_instance_valid(j._echo.double), "G reunion")
	key = key.duplicate()
	key.pressed = false
	Input.parse_input_event(key)
	await wait_frames(75)
	await shoot("reunion")
	j._echo.clear()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(j.journal_path))
	photo.set_photo_mode(false, true)
	w.set_third_person(false)
	expect(not w.is_character_mesh_visible(), "first person restored")
	print("WINTER TEST failures=", failed)
	scene._stop_all_audio_players(scene)
	var drain_until := Time.get_ticks_msec() + 130
	while Time.get_ticks_msec() < drain_until:
		OS.delay_msec(8)
		await process_frame
	scene.queue_free()
	await wait_frames(5)
	quit(1 if failed else 0)
