extends SceneTree
## Route-A pilot performance gate: Baseline (hills hidden) vs Pilot (hills shown)
## at lake_hill panorama + a moving ice-skate view. Real Forward+ window,
## VSync disabled, identical warmup, alternating A/B blocks to cancel drift.
##
## Usage:
##   Godot_v4.7.2-stable_win64_console.exe --path "D:\godot\颐和园" --windowed
##     --resolution 1600x900 --disable-vsync --audio-driver Dummy
##     --script res://scripts/verify/terrain3d_pilot_perf.gd -- --out=<json path>

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
const WARMUP_FRAMES := 150
const SAMPLE_FRAMES := 360
const BLOCKS := 3 # A/B/A/B/A/B

var _out_path: String = "D:/godot/颐和园/screenshots/terrain3d_pilot/perf.json"
var _main: Node = null
var _hills: Node = null
var _player: Node = null


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_path = arg.substr("--out=".length()).strip_edges().trim_prefix("\"").trim_suffix("\"")
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	call_deferred("_run")


func _run() -> void:
	var packed := ResourceLoader.load(MAIN_SCENE_PATH) as PackedScene
	_main = packed.instantiate()
	root.add_child(_main)
	current_scene = _main
	for _i in range(12):
		await process_frame

	_hills = _main.get_node_or_null("DistantWesternHills")
	_player = _main.get_node_or_null("PlayerWalker")
	var hud := _main.get_node_or_null("MinimalHUD")
	if hud is CanvasLayer:
		(hud as CanvasLayer).visible = false
	if _player != null:
		_player.set_process_unhandled_input(false)
		if _player.has_method("set_movement_enabled"):
			_player.call("set_movement_enabled", false)
	var atmo := _main.get_node_or_null("AtmosphereRig")
	if atmo != null and atmo.has_method("set_preset"):
		atmo.call("set_preset", 0, true) # 16:25 heaviest light/fog mix

	var results := {}
	for view in ["lake_hill", "skate_move"]:
		results[view] = {"baseline": [], "pilot": []}
		await _place_view(view, 0.0)
		for block in range(BLOCKS):
			for mode in ["baseline", "pilot"]:
				_set_hills(mode == "pilot")
				await _place_view(view, 0.0)
				var stats := await _sample(view)
				results[view][mode].append(stats)
				print("PERF block=%d view=%s mode=%s avg=%.3f p99=%.3f cpu=%.3f dc=%.1f verts=%.0f vram=%.1f" % [
					block, view, mode, stats["avg_ms"], stats["p99_ms"], stats["cpu_ms"],
					stats["draw_calls"], stats["vertices"], stats["vram_mb"]])

	# Aggregate: median of block averages (robust to OS jitter).
	var summary := {}
	for view in results:
		summary[view] = {}
		for mode in ["baseline", "pilot"]:
			var blocks: Array = results[view][mode]
			summary[view][mode] = _aggregate(blocks)
		var b: Dictionary = summary[view]["baseline"]
		var p: Dictionary = summary[view]["pilot"]
		summary[view]["delta"] = {
			"avg_ms": p["avg_ms"] - b["avg_ms"],
			"p99_ms": p["p99_ms"] - b["p99_ms"],
			"cpu_ms": p["cpu_ms"] - b["cpu_ms"],
			"draw_calls": p["draw_calls"] - b["draw_calls"],
			"vertices": p["vertices"] - b["vertices"],
			"vram_mb": p["vram_mb"] - b["vram_mb"],
		}
	var json := JSON.stringify({"blocks": BLOCKS, "warmup": WARMUP_FRAMES,
		"samples_per_block": SAMPLE_FRAMES, "raw": results, "summary": summary}, "\t")
	var f := FileAccess.open(_out_path, FileAccess.WRITE)
	f.store_string(json)
	f.close()
	print("PERF_SUMMARY ", JSON.stringify(summary))
	print("PERF_DONE out=", _out_path)
	quit(0)


func _set_hills(enabled: bool) -> void:
	if _hills != null and _hills.has_method("set_enabled"):
		_hills.call("set_enabled", enabled)


func _place_view(view: String, t: float) -> void:
	if _player == null:
		return
	var p3 := _player as Node3D
	var feet: Vector3
	var target: Vector3
	if view == "lake_hill":
		feet = Vector3(8.0, 0.02, -62.5)
		target = Vector3(175.0, 15.0, -320.0)
	else:
		# Typical skating traverse across mid-lake ice, looking WNW toward hills.
		var x := -120.0 + t * 26.0 # ~26 m/s sweep
		feet = Vector3(x, 0.02, -150.0 + 18.0 * sin(t * 0.7))
		target = feet + Vector3(-260.0, 26.0, -60.0)
	p3.global_position = feet
	if _player is CharacterBody3D:
		(_player as CharacterBody3D).velocity = Vector3.ZERO
	var eye := feet + Vector3(0.0, 1.65, 0.0)
	var d := target - eye
	var yaw := atan2(-d.x, -d.z)
	var pitch := atan2(d.y, Vector2(d.x, d.z).length())
	if _player.has_method("set_look_angles"):
		_player.call("set_look_angles", yaw, pitch)


func _sample(view: String) -> Dictionary:
	for _i in range(WARMUP_FRAMES):
		await process_frame
	var times: Array[float] = []
	var cpu_sum := 0.0
	var dc_sum := 0.0
	var vert_sum := 0.0
	var vram_last := 0.0
	var t0 := Time.get_ticks_usec()
	var prev := t0
	for i in range(SAMPLE_FRAMES):
		await process_frame
		var now := Time.get_ticks_usec()
		times.append(float(now - prev) / 1000.0)
		prev = now
		cpu_sum += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		cpu_sum += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		dc_sum += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		vert_sum += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		vram_last = Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0
		if view == "skate_move":
			_place_view(view, float(i) / 60.0)
	times.sort()
	var n := times.size()
	var sum := 0.0
	for t in times:
		sum += t
	var p99: float = times[clampi(int(floor(float(n) * 0.99)), 0, n - 1)]
	return {
		"avg_ms": sum / float(n),
		"p99_ms": p99,
		"cpu_ms": cpu_sum / float(n),
		"draw_calls": dc_sum / float(n),
		"vertices": vert_sum / float(n),
		"vram_mb": vram_last,
	}


func _aggregate(blocks: Array) -> Dictionary:
	var keys := ["avg_ms", "p99_ms", "cpu_ms", "draw_calls", "vertices", "vram_mb"]
	var out := {}
	for k in keys:
		var vals: Array[float] = []
		for b in blocks:
			vals.append(float(b[k]))
		vals.sort()
		out[k] = vals[vals.size() / 2] # median
	return out