extends SceneTree
## Terrain3D v1.1.0 兼容性验证:真实 Forward+ 窗口加载官方 demo 并截图。
## 用法:
##   Godot_v4.8-stable_win64_console.exe --path "D:\godot\颐和园" --windowed --resolution 1600x900
##     --script res://scripts/verify/terrain3d_demo_capture.gd -- --tag=v110

const DEMO_SCENE_PATH := "res://demo/Demo.tscn"

var _out_dir: String = "D:/godot/颐和园/screenshots/terrain3d"
var _tag: String = "demo"


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out-dir="):
			_out_dir = arg.substr("--out-dir=".length()).strip_edges().trim_prefix("\"").trim_suffix("\"")
		elif arg.begins_with("--tag="):
			_tag = arg.substr("--tag=".length()).strip_edges()
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_out_dir)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	print("ENGINE_VERSION=", Engine.get_version_info().string)

	var packed := ResourceLoader.load(DEMO_SCENE_PATH) as PackedScene
	if packed == null:
		push_error("Cannot load %s" % DEMO_SCENE_PATH)
		quit(1)
		return
	var demo := packed.instantiate()
	root.add_child(demo)
	current_scene = demo
	for _i in range(16):
		await process_frame
	for _i in range(4):
		await physics_frame

	var terrain: Terrain3D = demo.find_child("Terrain3D", true, false) as Terrain3D
	if terrain == null:
		push_error("Terrain3D node missing — GDExtension failed to load?")
		quit(2)
		return
	print("TERRAIN3D_VERSION=", terrain.get_version())
	print("TERRAIN3D_REGIONS=", terrain.data.get_region_count())
	var probe := Vector3(0.0, 0.0, 0.0)
	print("TERRAIN3D_HEIGHT_AT_ORIGIN=", terrain.data.get_height(probe))

	# 用玩家相机视角直接截两张:原出生点 + 抬高俯瞰
	var player := demo.find_child("Player", true, false) as Node3D
	if player != null:
		player.set_process_unhandled_input(false)
		player.set_physics_process(false)
	await _save("demo_spawn")

	if player != null:
		var cam := player.find_child("Camera3D", true, false) as Camera3D
		if cam != null:
			cam.global_position = Vector3(223.0, 220.0, -1700.0)
			cam.look_at(Vector3(0.0, 40.0, -1850.0), Vector3.UP)
	await _save("demo_overview")

	print("TERRAIN3D_DEMO_CAPTURE_DONE tag=%s" % _tag)
	quit(0)


func _save(shot_name: String) -> void:
	for _i in range(24):
		await process_frame
	await RenderingServer.frame_post_draw
	var tex := root.get_texture()
	if tex == null:
		push_error("Viewport texture is null")
		return
	var img := tex.get_image()
	if img == null or img.is_empty():
		push_error("Captured image empty")
		return
	var path := _out_dir.path_join("%s_%s.png" % [_tag, shot_name])
	img.save_png(path)
	print("CAPTURED %s (%dx%d)" % [path, img.get_width(), img.get_height()])