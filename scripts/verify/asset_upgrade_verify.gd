extends SceneTree
## Forward+ (1600x900) Asset Upgrade profiler & visual verification harness.
## Modes:
##   --mode=baseline : captures baseline 16:25 & 19:41 Longevity Hill panoramas + frame time / VRAM / draw calls
##   --mode=after    : inspects all 8 new GLB specs, samples perf delta, and captures 6 hero close-up / panorama shots

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
const IceSurface := preload("res://scripts/world/ice_surface_query.gd")

var _mode: String = "baseline"
var _out_dir: String = "D:/godot/颐和园/screenshots/asset_upgrade"
var _main_scene: Node = null
var _cam: Camera3D = null


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--mode="):
			_mode = arg.substr("--mode=".length()).strip_edges().to_lower()
		elif arg.begins_with("--out-dir="):
			_out_dir = arg.substr("--out-dir=".length()).strip_edges().trim_prefix("\"").trim_suffix("\"")
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_out_dir)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	var packed := ResourceLoader.load(MAIN_SCENE_PATH) as PackedScene
	if packed == null:
		push_error("Cannot load %s" % MAIN_SCENE_PATH)
		quit(1)
		return
	_main_scene = packed.instantiate()
	root.add_child(_main_scene)
	current_scene = _main_scene
	await _step_frames(12)

	var hud := _main_scene.get_node_or_null("MinimalHUD")
	if hud is CanvasLayer:
		(hud as CanvasLayer).visible = false

	var atmo := _main_scene.get_node_or_null("AtmosphereRig")
	var player := _main_scene.get_node_or_null("PlayerWalker")
	if player != null and player.has_method("set_movement_enabled"):
		player.call("set_movement_enabled", false)
		player.set_process_unhandled_input(false)

	_cam = Camera3D.new()
	_cam.name = "AssetUpgradeVerifyCam"
	_cam.fov = 46.0
	_cam.near = 0.08
	_cam.far = 1400.0
	_main_scene.add_child(_cam)
	_cam.current = true

	var eye_pano := Vector3(8.0, 1.67, -62.5)
	var look_pano := Vector3(175.0, 22.0, -320.0)

	# --- 16:25 暮雪 panorama + perf sample ---
	if atmo != null and atmo.has_method("set_preset"):
		atmo.call("set_preset", 0, true)
	_aim_cam(eye_pano, look_pano, 46.0)
	var stats_dusk := await _sample_perf(30, 60)
	print("PERF_%s_1625 avg_ms=%.2f fps=%.1f vram_mb=%.1f draw_calls=%d prims=%d" % [
		_mode.to_upper(), stats_dusk["avg_ms"], stats_dusk["fps"],
		stats_dusk["vram_mb"], int(stats_dusk["draw_calls"]), int(stats_dusk["prims"])
	])
	if _mode == "baseline":
		await _save("baseline_1625_hill_panorama")
	elif _mode == "b1":
		await _save("01_b1_1625_hill_panorama")
	elif _mode == "b2":
		await _save("01_b2_1625_hill_panorama")
	elif _mode == "b2_v2":
		pass
	elif _mode == "b3":
		pass
	else:
		await _save("01_upgrade_1625_hill_panorama")

	# --- 19:41 雪夜 panorama + perf sample ---
	if atmo != null and atmo.has_method("set_preset"):
		atmo.call("set_preset", 2, true)
	_aim_cam(eye_pano, look_pano, 46.0)
	var stats_night := await _sample_perf(30, 60)
	print("PERF_%s_1941 avg_ms=%.2f fps=%.1f vram_mb=%.1f draw_calls=%d prims=%d" % [
		_mode.to_upper(), stats_night["avg_ms"], stats_night["fps"],
		stats_night["vram_mb"], int(stats_night["draw_calls"]), int(stats_night["prims"])
	])
	if _mode == "baseline":
		await _save("baseline_1941_hill_panorama")
		print("ASSET_UPGRADE_BASELINE_DONE")
		quit(0)
		return
	elif _mode == "b1":
		await _save("02_b1_1941_hill_night")
		await _run_b1_shots(atmo)
		print("ASSET_UPGRADE_B1_DONE")
		quit(0)
		return
	elif _mode == "b2":
		await _save("02_b2_1941_hill_night")
		await _run_b2_shots(atmo)
		print("ASSET_UPGRADE_B2_DONE")
		quit(0)
		return
	elif _mode == "b2_v2":
		await _run_b2_v2_shots(atmo)
		print("ASSET_UPGRADE_B2_V2_DONE")
		quit(0)
		return
	elif _mode == "b3":
		await _run_b3_shots(atmo)
		print("ASSET_UPGRADE_B3_DONE")
		quit(0)
		return
	else:
		await _save("02_upgrade_1941_hill_night")

	# --- After-mode extra hero close-ups & live asset spec verification ---
	_print_scene_asset_specs()

	var hill := _main_scene.get_node_or_null("LongevityHill") as Node3D
	var fx_root := hill.get_node_or_null("FoxianggeRoot/FoxianggeTower") as Node3D if hill != null else null
	if fx_root != null:
		var fx_world := fx_root.global_position
		var hill_fwd := (hill.global_basis * Vector3(0.0, 0.0, 1.0)).normalized()
		var hill_right := (hill.global_basis * Vector3(1.0, 0.0, 0.0)).normalized()
		if atmo != null and atmo.has_method("set_preset"):
			atmo.call("set_preset", 0, true)
		_aim_cam(fx_world + hill_fwd * 68.0 + hill_right * 22.0 + Vector3(0.0, 26.0, 0.0), fx_world + Vector3(0.0, 22.0, 0.0), 42.0)
		await _save("03_upgrade_foxiangge_closeup")

	# Switch to 19:41 snowy night for glowing interactive props
	if atmo != null and atmo.has_method("set_preset"):
		atmo.call("set_preset", 2, true)

	# Shot 04: SkyLantern 3D close-up floating over Kunming Lake toward Foxiangge
	var spawner := get_first_node_in_group("sky_lantern_spawner")
	var shot4_pos := Vector3(16.0, 2.15, -42.0)
	if spawner != null:
		if spawner.has_method("spawn_lake_celebration_wave"):
			spawner.call("spawn_lake_celebration_wave", 5)
		spawner.set_process(false)
		var slot_node := spawner.get_node_or_null("SkyLantern_00") as Node3D
		if slot_node != null:
			slot_node.visible = true
			slot_node.global_position = shot4_pos
			slot_node.rotation = Vector3(0.03, 0.35, -0.02)
			slot_node.scale = Vector3.ONE * 1.15
			var sl_light := slot_node.get_node_or_null("SkyLanternLight") as OmniLight3D
			if sl_light != null:
				sl_light.visible = true
			var sl_body := slot_node.get_node_or_null("SkyLanternBody") as MeshInstance3D
			if sl_body != null:
				sl_body.set_instance_shader_parameter("fade_alpha", 1.0)
	_aim_cam(shot4_pos + Vector3(-0.76, 0.20, 1.18), shot4_pos + Vector3(0.0, 0.26, 0.0), 40.0)
	await _save("04_upgrade_skylantern_closeup")
	if spawner != null:
		spawner.set_process(true)

	# Shot 05: PentatonicLantern 3D close-up (lit idle vs triggered burst)
	var track := get_first_node_in_group("pentatonic_track")
	if track != null and track.has_method("get_lantern_positions"):
		var lps: Array = track.call("get_lantern_positions")
		if lps.size() > 7:
			var lp: Vector3 = lps[6]
			if track.has_method("_trigger_lantern"):
				track.call("_trigger_lantern", 6)
			await _step_frames(3)
			_aim_cam(lp + Vector3(-1.15, 0.16, 1.48), lp + Vector3(0.0, 0.0, 0.0), 38.0)
			await _save("05_upgrade_pentatonic_closeup")

	# Shot 06: LandmarkLampStand side-by-side comparison (unlit snow-dusted vs lit warm golden)
	var tour := get_first_node_in_group("tour_lighting_manager")
	var real_l3 := tour.get_node_or_null("LandmarkStand_3_lake_bridge_head") as Node3D if tour != null else null
	if real_l3 != null:
		real_l3.visible = false
	var ice_y := IceSurface.surface_height_at(24.0, -44.0, -1.194)
	var base_pt := Vector3(24.0, ice_y, -44.0)
	var stand_scene_path := "res://scenes/props/landmark_lamp_stand.tscn"
	if ResourceLoader.exists(stand_scene_path):
		var st_packed := ResourceLoader.load(stand_scene_path) as PackedScene
		if st_packed != null:
			var cmp_root := Node3D.new()
			cmp_root.name = "LandmarkCompareTemp"
			_main_scene.add_child(cmp_root)
			var left_s := st_packed.instantiate() as Node3D
			left_s.position = base_pt + Vector3(-1.05, 0.0, 0.0)
			cmp_root.add_child(left_s)
			var right_s := st_packed.instantiate() as Node3D
			right_s.position = base_pt + Vector3(1.05, 0.0, 0.0)
			cmp_root.add_child(right_s)
			await _step_frames(3)
			if left_s.has_method("set_lit"):
				left_s.call("set_lit", false, 0.0)
			if right_s.has_method("set_lit"):
				right_s.call("set_lit", true, 0.0)
			await _step_frames(6)
			_aim_cam(base_pt + Vector3(0.0, 1.48, 3.85), base_pt + Vector3(0.0, 1.15, 0.0), 42.0)
			await _save("06_upgrade_landmark_compare")
			cmp_root.queue_free()
	if real_l3 != null:
		real_l3.visible = true

	print("ASSET_UPGRADE_AFTER_DONE")
	quit(0)


func _sample_perf(warmup: int, frames: int) -> Dictionary:
	await _step_frames(warmup)
	var t0 := Time.get_ticks_usec()
	var dc_acc := 0
	var pr_acc := 0
	for _i in range(frames):
		await process_frame
		dc_acc += int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		pr_acc += int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	var dt_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	var avg_ms := dt_ms / float(maxi(frames, 1))
	var vram_mb := float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)) / 1048576.0
	return {
		"avg_ms": avg_ms,
		"fps": 1000.0 / maxf(avg_ms, 0.001),
		"vram_mb": vram_mb,
		"draw_calls": dc_acc / maxi(frames, 1),
		"prims": pr_acc / maxi(frames, 1),
	}


func _run_b3_shots(atmo: Node) -> void:
	# Shot 01: Paifang + ImperialStreetLamps flanking Promenade -> BridgeApproach (16:25 dusk)
	if atmo != null and atmo.has_method("set_preset"):
		atmo.call("set_preset", 0, true)
	_aim_cam(Vector3(14.5, 4.2, -9.5), Vector3(6.25, 3.1, 4.2), 50.0)
	await _save("01_b3_1625_paifang_lamps")

	# Shot 02: Same Paifang + street lamps at 19:41 snowy night
	if atmo != null and atmo.has_method("set_preset"):
		atmo.call("set_preset", 2, true)
	_aim_cam(Vector3(14.5, 4.2, -9.5), Vector3(6.25, 3.1, 4.2), 50.0)
	await _save("02_b3_1941_paifang_lamps_night")

	# Shot 03: BronzeOx gazing across Kunming Lake toward Seventeen-Arch Bridge (16:25)
	if atmo != null and atmo.has_method("set_preset"):
		atmo.call("set_preset", 0, true)
	_aim_cam(Vector3(14.5, 2.2, -60.5), Vector3(10.65, 1.35, -64.0), 48.0)
	await _save("03_b3_bronze_ox_closeup")

	# Shot 04: BronzeOx framing Seventeen-Arch Bridge in background (19:41)
	if atmo != null and atmo.has_method("set_preset"):
		atmo.call("set_preset", 2, true)
	_aim_cam(Vector3(7.1, 2.25, -60.6), Vector3(15.2, 1.55, -70.0), 50.0)
	await _save("04_b3_bronze_ox_bridge_night")

	# Shot 05: Verify BoatRideController moored -> cruise state live
	var pier := _main_scene.get_node_or_null("MarbleBoatPier")
	var ride := pier.find_child("BoatRideController", true, false) if pier != null else null
	var boat := pier.find_child("QingyanfangMarbleBoat", true, false) as Node3D if pier != null else null
	if ride != null and boat != null:
		var p_dock := boat.global_position
		ride.call("set_cruising", true)
		await _step_frames(18)
		var p_cruise := boat.global_position
		print("BOAT_CRUISE_OK moved_m=%.2f cruising=%s" % [p_dock.distance_to(p_cruise), str(ride.call("is_cruising"))])
		ride.call("set_cruising", false)


func _run_b2_v2_shots(atmo: Node) -> void:
	var lake := _main_scene.get_node_or_null("KunmingLake")
	var bridge := lake.get_node_or_null("SeventeenArchBridge") as Node3D if lake != null else null
	var pier := _main_scene.get_node_or_null("MarbleBoatPier")
	var boat := pier.find_child("QingyanfangMarbleBoat", true, false) as Node3D if pier != null else null

	# Telemetry readout
	var bcol := bridge.get_node_or_null("BridgeDeckWalkableCollider") if bridge != null else null
	var bcollars := bridge.get_node_or_null("BridgePierIceCollars") as MultiMeshInstance3D if bridge != null else null
	print("BRIDGE_WALKABLE_SHAPES=%d BRIDGE_PIER_COLLARS=%d" % [
		bcol.get_child_count() if bcol != null else 0,
		bcollars.multimesh.instance_count if (bcollars != null and bcollars.multimesh != null) else 0,
	])
	var lamp_cnt := 0
	var boat_nodes: Array[String] = []
	if pier != null:
		var gen := pier.get_node_or_null("GeneratedMarbleBoatPier")
		if gen != null:
			for c in gen.get_children():
				if c.name.begins_with("PierLampStand"):
					lamp_cnt += 1
	if boat != null:
		var stack: Array[Node] = [boat]
		while not stack.is_empty():
			var cur: Node = stack.pop_back()
			if cur is MeshInstance3D:
				boat_nodes.append(String(cur.name))
			for ch in cur.get_children():
				stack.append(ch)
	print("PIER_LAMP_STANDS=%d BOAT_NODES=%s" % [lamp_cnt, str(boat_nodes)])

	# Shot 01: 19:41 exact framing of User Image 1 (full 17-Arch Bridge + Longevity Hill)
	if atmo != null and atmo.has_method("set_preset"):
		atmo.call("set_preset", 2, true)
	_aim_cam(Vector3(36.0, 12.5, -92.0), Vector3(148.0, 9.0, -210.0), 48.0)
	await _save("01_v2_1941_bridge_panorama")

	# Shot 03: 19:41 bridge central piers & ice-contact snow/slush collars
	if bridge != null:
		var bp := bridge.global_position
		var b_fwd := (bridge.global_basis * Vector3(0.0, 0.0, 1.0)).normalized()
		var b_right := (bridge.global_basis * Vector3(1.0, 0.0, 0.0)).normalized()
		_aim_cam(bp + b_fwd * 40.0 + b_right * 10.0 + Vector3(0.0, 4.2, 0.0), bp + b_right * 6.0 + Vector3(0.0, 2.2, 0.0), 46.0)
		await _save("03_v2_1941_bridge_piers_night")

		# Shot 02: 16:25 daylight close-up of central 3-5 arches & mirrored bridge crest
		if atmo != null and atmo.has_method("set_preset"):
			atmo.call("set_preset", 0, true)
		_aim_cam(bp + b_fwd * 52.0 + Vector3(0.0, 11.0, 0.0), bp + Vector3(0.0, 5.2, 0.0), 44.0)
		await _save("02_v2_1625_bridge_midspan")

	if boat != null:
		var bw := boat.global_position
		# Shot 04: 16:25 daylight Marble Boat matching User Image 2 (pier overlooking starboard side)
		if atmo != null and atmo.has_method("set_preset"):
			atmo.call("set_preset", 0, true)
		_aim_cam(Vector3(-23.0, 7.6, -61.0), bw + Vector3(0.0, 3.6, 0.2), 48.0)
		await _save("04_v2_1625_boat_closeup")

		# Shot 05: 19:41 snowy night exact User Image 2 angle ("外冷内暖" deep-blue exterior + warm cabin!)
		if atmo != null and atmo.has_method("set_preset"):
			atmo.call("set_preset", 2, true)
		_aim_cam(Vector3(-23.0, 7.6, -61.0), bw + Vector3(0.0, 3.6, 0.2), 48.0)
		await _save("05_v2_1941_boat_night_closeup")

		# Shot 06: Eye-level shot from pier boarding doorway across new Hanbaiyu steps to boat deck
		if atmo != null and atmo.has_method("set_preset"):
			atmo.call("set_preset", 0, true)
		_aim_cam(Vector3(-25.8, 2.2, -68.2), Vector3(-21.2, 0.7, -75.8), 52.0)
		await _save("06_v2_boat_boarding_steps_view")


func _run_b2_shots(atmo: Node) -> void:
	var hill := _main_scene.get_node_or_null("LongevityHill") as Node3D
	if hill == null:
		return
	var hill_w := hill.global_position
	var hill_fwd := (hill.global_basis * Vector3(0.0, 0.0, 1.0)).normalized()
	var hill_right := (hill.global_basis * Vector3(1.0, 0.0, 0.0)).normalized()

	for np in [
		"PaiyunRoot/PaiyunHallNode",
		"PaiyunRoot/PaiyunSideHall_0",
		"PaiyunRoot/ChevronGatePavilionNode",
		"PedestalRoot/XumizuoBastionNode",
		"FoxianggeRoot/FoxianggeTower",
		"WisdomSeaRoot/WisdomSeaNode",
		"WaterfrontRoot/WfCenterGatehouse",
	]:
		var nd := hill.get_node_or_null(np)
		if nd != null:
			print("B2_NODE %s tris=%d aabb_h=%.2f" % [np, _count_node_tris(nd), _measure_node_height(nd)])
	for mmp in ["WaterfrontRoot/WaterfrontCorridor_MM", "PaiyunRoot/PaiyunRedWalls_MM"]:
		var mmi := hill.get_node_or_null(mmp) as MultiMeshInstance3D
		if mmi != null and mmi.multimesh != null and mmi.multimesh.mesh != null:
			print("B2_MM %s instances=%d tris_per_inst=%d" % [
				mmi.name, mmi.multimesh.instance_count, _count_mesh_tris(mmi.multimesh.mesh)
			])

	# Shot 03: High-altitude aerial overview replicating User Image 3 (19:41 night)
	if atmo != null and atmo.has_method("set_preset"):
		atmo.call("set_preset", 2, true)
	_aim_cam(hill_w + hill_fwd * 172.0 + hill_right * 18.0 + Vector3(0.0, 108.0, 0.0), hill_w + Vector3(0.0, 22.0, 0.0), 50.0)
	await _save("03_b2_1941_aerial_overview")

	# Shot 04: Waterfront corridor + 17-Arch Bridge + Islet KuoruPavilion + ice crease check (19:41 night, User Images 1 & 2)
	_aim_cam(Vector3(16.0, 22.0, -78.0), Vector3(164.0, 18.0, -280.0), 52.0)
	await _save("04_b2_waterfront_bridge_night")

	# Switch to 16:25 dusk snow for daylight close-ups
	if atmo != null and atmo.has_method("set_preset"):
		atmo.call("set_preset", 0, true)

	# Shot 05: Paiyun courtyard close-up (PaiyunHall + side halls + RedWallModule + ChevronGate + Xumizuo)
	_aim_cam(hill_w + hill_fwd * 116.0 + hill_right * 22.0 + Vector3(0.0, 28.0, 0.0), hill_w + hill_fwd * 24.0 + Vector3(0.0, 18.0, 0.0), 46.0)
	await _save("05_b2_paiyun_courtyard_detail")

	# Shot 06: Waterfront corridor bay close-up + shoreline Taihu end grounding
	_aim_cam(hill_w + hill_fwd * 92.0 - hill_right * 74.0 + Vector3(0.0, 9.0, 0.0), hill_w + hill_fwd * 62.0 - hill_right * 84.0 + Vector3(0.0, 3.0, 0.0), 46.0)
	await _save("06_b2_waterfront_corridor_closeup")

	# Shot 07: MarbleBoat moored close-up
	var pier := _main_scene.get_node_or_null("MarbleBoatPier")
	var boat := pier.find_child("QingyanfangMarbleBoat", true, false) as Node3D if pier != null else null
	if boat != null:
		var bw := boat.global_position
		_aim_cam(bw + Vector3(16.0, 6.2, 18.0), bw + Vector3(0.0, 3.2, 0.0), 44.0)
		await _save("07_b2_marble_boat_closeup")


func _run_b1_shots(atmo: Node) -> void:
	var hill := _main_scene.get_node_or_null("LongevityHill") as Node3D
	if hill == null:
		return
	var hill_fwd := (hill.global_basis * Vector3(0.0, 0.0, 1.0)).normalized()
	var hill_right := (hill.global_basis * Vector3(1.0, 0.0, 0.0)).normalized()

	var node_paths := [
		"FoxianggeRoot/FoxianggeTower",
		"WisdomSeaRoot/WisdomSeaNode",
		"WisdomSeaRoot/HillsidePavilion_0",
		"PaiyunRoot/ChevronGatePavilionNode",
		"PedestalRoot/XumizuoBastionNode",
	]
	for np in node_paths:
		var nd := hill.get_node_or_null(np)
		if nd != null:
			print("B1_NODE %s tris=%d aabb_h=%.2f" % [np, _count_node_tris(nd), _measure_node_height(nd)])
	var cliffs := hill.get_node_or_null("WisdomSeaRoot/HillsideTaihuCliffs_MM") as MultiMeshInstance3D
	if cliffs != null and cliffs.multimesh != null and cliffs.multimesh.mesh != null:
		print("B1_MM %s instances=%d tris_per_inst=%d" % [
			cliffs.name, cliffs.multimesh.instance_count, _count_mesh_tris(cliffs.multimesh.mesh)
		])

	if atmo != null and atmo.has_method("set_preset"):
		atmo.call("set_preset", 0, true)

	# Shot 03: Exact same camera angle as 03_upgrade_foxiangge_closeup.png!
	var fx_root := hill.get_node_or_null("FoxianggeRoot/FoxianggeTower") as Node3D
	if fx_root != null:
		var fx_world := fx_root.global_position
		_aim_cam(fx_world + hill_fwd * 68.0 + hill_right * 22.0 + Vector3(0.0, 26.0, 0.0), fx_world + Vector3(0.0, 22.0, 0.0), 42.0)
		await _save("03_b1_foxiangge_wisdom_closeup")

	# Shot 04: Front view of Xumizuo /\ stairs + ChevronGate below + full Foxiangge crest
	var xm_node := hill.get_node_or_null("PedestalRoot/XumizuoBastionNode") as Node3D
	if xm_node != null:
		var xm_w := xm_node.global_position
		_aim_cam(xm_w + hill_fwd * 102.0 + hill_right * 14.0 + Vector3(0.0, 20.0, 0.0), xm_w + Vector3(0.0, 22.0, 0.0), 46.0)
		await _save("04_b1_xumizuo_chevron_front")

	# Shot 05: Hillside Pavilion + Taihu Cliff rockery directly beneath WisdomSea
	var ws_node := hill.get_node_or_null("WisdomSeaRoot/WisdomSeaNode") as Node3D
	if ws_node != null:
		var ws_w := ws_node.global_position
		_aim_cam(ws_w + hill_fwd * 58.0 + hill_right * 24.0 + Vector3(0.0, -8.0, 0.0), ws_w + Vector3(2.0, -2.0, 0.0), 45.0)
		await _save("05_b1_pavilion_cliff_detail")


func _print_scene_asset_specs() -> void:
	var hill := _main_scene.get_node_or_null("LongevityHill")
	if hill != null:
		var pine_root := hill.get_node_or_null("PineForestRoot")
		if pine_root != null:
			for c in pine_root.get_children():
				if c is MultiMeshInstance3D:
					var mmi := c as MultiMeshInstance3D
					if mmi.multimesh != null and mmi.multimesh.mesh != null:
						print("FLORA_MM name=%s instances=%d tris_per_inst=%d" % [
							mmi.name, mmi.multimesh.instance_count, _count_mesh_tris(mmi.multimesh.mesh)
						])
		var fx := hill.get_node_or_null("FoxianggeRoot/FoxianggeTower")
		if fx != null:
			print("FOXIANGGE_NODE tris=%d aabb_h=%.2f" % [_count_node_tris(fx), _measure_node_height(fx)])


func _count_node_tris(n: Node) -> int:
	var total := 0
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		total += _count_mesh_tris((n as MeshInstance3D).mesh)
	for c in n.get_children():
		total += _count_node_tris(c)
	return total


func _count_mesh_tris(m: Mesh) -> int:
	var total := 0
	for s in range(m.get_surface_count()):
		var arr := m.surface_get_arrays(s)
		if arr.size() > Mesh.ARRAY_INDEX and arr[Mesh.ARRAY_INDEX] is PackedInt32Array:
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			if idx.size() > 0:
				total += idx.size() / 3
				continue
		if arr.size() > Mesh.ARRAY_VERTEX and arr[Mesh.ARRAY_VERTEX] is PackedVector3Array:
			total += (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return total


func _measure_node_height(n: Node) -> float:
	var mn := INF
	var mx := -INF
	var stack: Array[Node] = [n]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D and (cur as MeshInstance3D).mesh != null:
			var a := (cur as MeshInstance3D).mesh.get_aabb()
			var p := (cur as MeshInstance3D).global_position
			mn = minf(mn, p.y + a.position.y)
			mx = maxf(mx, p.y + a.end.y)
		for ch in cur.get_children():
			stack.append(ch)
	return (mx - mn) if mx > mn else 0.0


func _step_frames(n: int) -> void:
	for _i in range(n):
		await physics_frame
	for _i in range(2):
		await process_frame


func _aim_cam(pos: Vector3, look_at_pt: Vector3, fov_deg: float) -> void:
	if _cam == null:
		return
	_cam.fov = fov_deg
	_cam.global_transform = Transform3D(Basis.IDENTITY, pos).looking_at(look_at_pt, Vector3.UP)
	_cam.current = true


func _save(shot_name: String) -> void:
	if _cam != null:
		_cam.current = true
	for _i in range(16):
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img != null and not img.is_empty():
		var p := _out_dir.path_join("%s.png" % shot_name)
		img.save_png(p)
		print("UPGRADE_CAPTURED %s (%dx%d)" % [p, img.get_width(), img.get_height()])
