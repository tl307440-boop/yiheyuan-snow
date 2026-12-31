class_name TourLightingManager
extends Node3D
## P2 Module 2: 5-Landmark Tour Lighting Quest & 19:41 Longevity Hill Climax Cutscene.
## - Starts cleanly in 16:25 暮雪 (0/5 lit).
## - 5 iconic lantern stands along the promenade, stone lion pillar, pavilion, ice lake,
##   and viewing terrace auto-light on pass-through (r<=2.6m) or manual [F] (r<=3.8m, grounded).
## - Lighting the 5th triggers a skippable 6s panoramic camera sweep to 19:41 snow night,
##   sweeping LongevityHill's 6 bottom-to-top tiers (waterfront -> Paiyun -> Foxiangge spire)
##   and launching a wave of celebratory sky lanterns across Kunming Lake.

signal landmark_lit(index: int, title: String, lit_count: int, total: int)
signal tour_progress_changed(lit_mask: Array, lit_count: int)
signal climax_started()
signal climax_finished(skipped: bool)

const AUDIO_DIR := "res://assets/audio/p2/"
const STAND_PREFAB_PATH := "res://scenes/props/landmark_lamp_stand.tscn"
const IceSurface := preload("res://scripts/world/ice_surface_query.gd")
const WorldGrounding := preload("res://scripts/world/world_grounding.gd")

const AUTO_LIGHT_RADIUS := 2.6
const MANUAL_LIGHT_RADIUS := 3.8
const CLIMAX_DURATION := 6.0
const NIGHT_HOURS := 19.6833 # 19:41 雪夜亮灯

var _atmo: AtmosphereController
var _hill: Node
var _walker: WalkerController
var _bench: BenchSitController
var _photo: PhotoModeController
var _lantern_spawner: Node
var _hud: MinimalHUD

var _stand_mesh: CylinderMesh
var _silk_mesh: CylinderMesh
var _cap_mesh: CylinderMesh
var _wood_mat: StandardMaterial3D
var _gold_mat: StandardMaterial3D

var _landmarks: Array[Dictionary] = []
var _lit_count: int = 0
var _cutscene_active: bool = false
var _cutscene_elapsed: float = 0.0
var _cutscene_cam: Camera3D
var _cutscene_tween: Tween
var _wave_spawned: bool = false

var _chord_stream: AudioStream
var _finale_stream: AudioStream
var _sfx_player: AudioStreamPlayer


func _ready() -> void:
	name = "TourLightingManager"
	add_to_group("tour_lighting_manager")
	_build_shared_assets()
	_load_audio()
	_build_landmarks()


func bind_systems(
	atmo: Node,
	hill: Node,
	walker: Node,
	bench: Node,
	photo: Node,
	lanterns: Node,
	hud: Node
) -> void:
	_atmo = atmo as AtmosphereController
	_hill = hill
	_walker = walker as WalkerController
	_bench = bench as BenchSitController
	_photo = photo as PhotoModeController
	_lantern_spawner = lanterns
	_hud = hud as MinimalHUD
	_emit_progress()


func _build_shared_assets() -> void:
	_stand_mesh = CylinderMesh.new()
	_stand_mesh.top_radius = 0.045
	_stand_mesh.bottom_radius = 0.075
	_stand_mesh.height = 1.65
	_stand_mesh.radial_segments = 8

	_silk_mesh = CylinderMesh.new()
	_silk_mesh.top_radius = 0.22
	_silk_mesh.bottom_radius = 0.20
	_silk_mesh.height = 0.44
	_silk_mesh.radial_segments = 6

	_cap_mesh = CylinderMesh.new()
	_cap_mesh.top_radius = 0.04
	_cap_mesh.bottom_radius = 0.28
	_cap_mesh.height = 0.14
	_cap_mesh.radial_segments = 6

	_wood_mat = StandardMaterial3D.new()
	_wood_mat.albedo_color = Color(0.32, 0.08, 0.07)
	_wood_mat.roughness = 0.65

	_gold_mat = StandardMaterial3D.new()
	_gold_mat.albedo_color = Color(0.90, 0.72, 0.30)
	_gold_mat.metallic = 0.85
	_gold_mat.roughness = 0.28


func _load_audio() -> void:
	_sfx_player = AudioStreamPlayer.new()
	_sfx_player.name = "TourChimePlayer"
	_sfx_player.bus = "Master"
	add_child(_sfx_player)
	_chord_stream = _load_wav_disk_first(AUDIO_DIR + "landmark_chord.wav")
	_finale_stream = _load_wav_disk_first(AUDIO_DIR + "finale_swell.wav")


func _load_wav_disk_first(res_path: String) -> AudioStream:
	var abs_p := ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(abs_p):
		return AudioStreamWAV.load_from_file(abs_p)
	if ResourceLoader.exists(res_path):
		return ResourceLoader.load(res_path) as AudioStream
	return null


func _build_landmarks() -> void:
	var ice_y := IceSurface.surface_height_at(26.2, -44.0, -1.194)
	var shoal_top_above_ice := 0.36
	var shoal_y := ice_y + shoal_top_above_ice
	WorldGrounding.build_grounded_stone_shoal_pad(self, Vector2(26.2, -44.0), ice_y, 2.65, shoal_top_above_ice, 4401)

	var specs := [
		["corridor_entrance", "长廊入口", Vector3(9.42, 0.0, 1.4), AUTO_LIGHT_RADIUS, 0.08],
		["stone_lion_pillar", "石狮望柱", Vector3(9.42, 0.0, -29.5), AUTO_LIGHT_RADIUS, 0.08],
		["lakeside_pavilion", "湖畔亭子", Vector3(3.32, 0.0, -52.15), AUTO_LIGHT_RADIUS, 0.08],
		["lake_bridge_head", "冰湖石矶 · 十七孔桥望台", Vector3(26.2, shoal_y, -44.0), 3.6, 0.06],
		["foxiangge_terrace", "远眺万寿山观景台", Vector3(7.35, 0.0, -66.85), AUTO_LIGHT_RADIUS, 0.08],
	]

	var stand_prefab := ResourceLoader.load(STAND_PREFAB_PATH) as PackedScene if ResourceLoader.exists(STAND_PREFAB_PATH) else null
	for i in range(specs.size()):
		var sp: Array = specs[i]
		var trig_r := float(sp[3])
		var embed := float(sp[4])
		var holder: Node3D
		if stand_prefab != null:
			holder = stand_prefab.instantiate() as Node3D
			if "ground_embed" in holder:
				holder.set("ground_embed", embed)
			if "add_snow_collar" in holder:
				holder.set("add_snow_collar", true)
		else:
			holder = Node3D.new()
		holder.name = "LandmarkStand_%d_%s" % [i, String(sp[0])]
		holder.position = sp[2]
		add_child(holder)

		var area := Area3D.new()
		area.collision_layer = 0
		area.collision_mask = 1
		area.monitorable = false
		var cs := CollisionShape3D.new()
		var sph := SphereShape3D.new()
		sph.radius = trig_r
		cs.shape = sph
		cs.position = Vector3(0.0, 1.0, 0.0)
		area.add_child(cs)
		holder.add_child(area)
		var idx_cap := i
		area.body_entered.connect(func(b: Node) -> void:
			if b == _walker:
				light_landmark(idx_cap)
		)

		_landmarks.append({
			"id": String(sp[0]),
			"title": String(sp[1]),
			"pos": sp[2],
			"trigger_radius": trig_r,
			"node": holder,
			"lit": false,
		})


func _input(event: InputEvent) -> void:
	if _cutscene_active and _cutscene_elapsed >= 0.25:
		if event is InputEventKey and event.pressed and not event.echo:
			skip_cutscene()
			get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if _cutscene_active or _is_photo_mode_active() or _is_seated() or _is_skating_air():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var k := event as InputEventKey
		if k.keycode == KEY_F or k.physical_keycode == KEY_F:
			if try_light_nearest_landmark():
				get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _cutscene_active:
		_cutscene_elapsed += delta
		return
	if _walker == null or _is_photo_mode_active():
		return
	var wp := _walker.global_position
	for i in range(_landmarks.size()):
		if bool(_landmarks[i]["lit"]):
			continue
		var lp: Vector3 = _landmarks[i]["pos"]
		var tr := float(_landmarks[i].get("trigger_radius", AUTO_LIGHT_RADIUS))
		if Vector2(wp.x - lp.x, wp.z - lp.z).length_squared() <= tr * tr and absf(wp.y - lp.y) < 2.6:
			light_landmark(i)


func try_light_nearest_landmark() -> bool:
	if _walker == null or _cutscene_active or _is_photo_mode_active() or _is_seated() or _is_skating_air():
		return false
	var wp := _walker.global_position
	var best_idx := -1
	var best_d := MANUAL_LIGHT_RADIUS
	for i in range(_landmarks.size()):
		if bool(_landmarks[i]["lit"]):
			continue
		var lp: Vector3 = _landmarks[i]["pos"]
		var d := Vector2(wp.x - lp.x, wp.z - lp.z).length()
		if d <= best_d:
			best_d = d
			best_idx = i
	if best_idx >= 0:
		return light_landmark(best_idx)
	return false


func light_landmark(index: int, trigger_climax_if_final: bool = true) -> bool:
	if index < 0 or index >= _landmarks.size():
		return false
	var entry: Dictionary = _landmarks[index]
	if bool(entry["lit"]):
		return false

	entry["lit"] = true
	_lit_count += 1

	var holder: Node3D = entry["node"]
	if holder != null and holder.has_method("set_lit"):
		holder.call("set_lit", true, 0.85)

	if _chord_stream != null and _sfx_player != null:
		_sfx_player.stream = _chord_stream
		_sfx_player.volume_db = -5.5
		_sfx_player.pitch_scale = 0.96 + float(_lit_count - 1) * 0.03
		_sfx_player.play()

	var title := String(entry["title"])
	landmark_lit.emit(index, title, _lit_count, _landmarks.size())
	_emit_progress()

	if _hud != null and _lit_count < _landmarks.size():
		_hud.show_corner_toast("已点亮 · %s  (%d/%d)" % [title, _lit_count, _landmarks.size()], Color(1.0, 0.86, 0.52), 1.8)

	if trigger_climax_if_final and _lit_count >= _landmarks.size():
		_start_climax_cutscene()
	return true


func _start_climax_cutscene() -> void:
	if _cutscene_active:
		return
	_cutscene_active = true
	_cutscene_elapsed = 0.0
	_wave_spawned = false
	climax_started.emit()

	if _finale_stream != null and _sfx_player != null:
		_sfx_player.stream = _finale_stream
		_sfx_player.volume_db = -4.0
		_sfx_player.pitch_scale = 1.0
		_sfx_player.play()

	if _walker != null:
		_walker.set_movement_enabled(false)

	_cutscene_cam = Camera3D.new()
	_cutscene_cam.name = "TourClimaxCamera"
	_cutscene_cam.fov = 46.0
	_cutscene_cam.near = 0.1
	_cutscene_cam.far = 1200.0
	add_child(_cutscene_cam)
	_cutscene_cam.current = true

	var start_hours := _atmo.current_time_hours if _atmo != null else 16.4167
	if _hill != null and _hill.has_method("set_tiered_illumination_override"):
		_hill.call("set_tiered_illumination_override", true, 0.0)

	var p0 := Vector3(5.0, 4.8, -56.0)
	var p1 := Vector3(13.5, 9.2, -74.0)
	var look0 := Vector3(155.0, 14.0, -280.0)
	var look1 := Vector3(182.0, 22.0, -320.0)

	if _cutscene_tween != null and _cutscene_tween.is_valid():
		_cutscene_tween.kill()
	_cutscene_tween = create_tween()
	_cutscene_tween.tween_method(func(u: float) -> void:
		var s := smoothstep(0.0, 1.0, u)
		if _cutscene_cam != null and is_instance_valid(_cutscene_cam):
			var pos := p0.lerp(p1, s)
			var target := look0.lerp(look1, s)
			_cutscene_cam.global_position = pos
			_cutscene_cam.look_at(target, Vector3.UP)
		if _atmo != null:
			_atmo.set_time_hours(lerpf(start_hours, NIGHT_HOURS, smoothstep(0.0, 0.72, u)), true)
		if _hill != null and _hill.has_method("set_tiered_illumination_override"):
			_hill.call("set_tiered_illumination_override", true, clampf((u - 0.08) / 0.86, 0.0, 1.0))
		if not _wave_spawned and u >= 0.23:
			_wave_spawned = true
			if _lantern_spawner != null and _lantern_spawner.has_method("spawn_lake_celebration_wave"):
				_lantern_spawner.call("spawn_lake_celebration_wave", 8)
	, 0.0, 1.0, CLIMAX_DURATION)
	_cutscene_tween.tween_callback(func() -> void:
		_finish_cutscene(false)
	)


func skip_cutscene() -> void:
	if not _cutscene_active:
		return
	if _cutscene_tween != null and _cutscene_tween.is_valid():
		_cutscene_tween.kill()
	_cutscene_tween = null
	if not _wave_spawned and _lantern_spawner != null and _lantern_spawner.has_method("spawn_lake_celebration_wave"):
		_wave_spawned = true
		_lantern_spawner.call("spawn_lake_celebration_wave", 8)
	_finish_cutscene(true)


func _finish_cutscene(skipped: bool) -> void:
	_cutscene_active = false
	if _atmo != null:
		_atmo.set_preset(2, true)
	if _hill != null and _hill.has_method("set_tiered_illumination_override"):
		_hill.call("set_tiered_illumination_override", false, 1.0)
		_hill.call("set_night_lighting", 1.0)
	if _cutscene_cam != null and is_instance_valid(_cutscene_cam):
		_cutscene_cam.queue_free()
		_cutscene_cam = null
	if _walker != null:
		if not _is_photo_mode_active():
			_walker.activate_walker_camera()
			_walker.set_movement_enabled(true)
	if _hud != null:
		_hud.show_corner_toast("雪夜已点亮 · 按 1 / 2 / 3 自由切换时刻", Color(1.0, 0.88, 0.56), 2.8)
	climax_finished.emit(skipped)


func _emit_progress() -> void:
	var mask: Array[bool] = []
	for e in _landmarks:
		mask.append(bool(e["lit"]))
	tour_progress_changed.emit(mask, _lit_count)


func is_cutscene_active() -> bool:
	return _cutscene_active


func get_lit_count() -> int:
	return _lit_count


func get_landmark_positions() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for e in _landmarks:
		out.append(e["pos"] as Vector3)
	return out


func get_debug_stats() -> Dictionary:
	return {
		"total": _landmarks.size(),
		"lit_count": _lit_count,
		"cutscene_active": _cutscene_active,
		"cutscene_elapsed": _cutscene_elapsed,
		"wave_spawned": _wave_spawned,
	}


func _is_photo_mode_active() -> bool:
	return _photo != null and "is_active" in _photo and bool(_photo.get("is_active"))


func _is_seated() -> bool:
	return _bench != null and _bench.has_method("is_seated") and bool(_bench.call("is_seated"))


func _is_skating_air() -> bool:
	return _walker != null and _walker.is_skating_air()
