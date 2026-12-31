class_name SkyLanternSpawner
extends Node3D
## P2 Module 3: Pooled Sky-Lantern Spawner (孔明灯对象池, MAX_POOL = 20).
## Upgraded to real 3D cloud-patterned rice-paper SkyLantern.glb + sky_lantern_paper.gdshader.
## Performance & caching:
##   * Strict 20-lantern object pool (recycles oldest when full or upon reaching height/age limit)
##   * 1 shared SkyLantern mesh + 1 shared ShaderMaterial (instance uniforms drive fade & flicker)
##   * Zero shadows; at most 2 closest low-altitude player lanterns enable unshadowed OmniLight3D

signal lantern_released(from_player: bool, active_count: int)

const MAX_POOL := 20
const MAX_ACTIVE_OMNIS := 2
const MAX_ALTITUDE_GAIN := 42.0
const MAX_AGE_SEC := 36.0
const CRADLE_TIME_SEC := 0.55
const FOX_DIR := Vector3(0.55, 0.0, -0.83)
const RELEASE_AUDIO := "res://assets/audio/p2/lantern_release.wav"
const MODEL_RES_PATH := "res://TripoModels/SkyLantern/SkyLantern.glb"
const PAPER_SHADER_PATH := "res://assets/shaders/sky_lantern_paper.gdshader"
const PREFAB_PATH := "res://scenes/props/sky_lantern.tscn"

var _atmo: AtmosphereController
var _walker: WalkerController
var _bench: BenchSitController
var _photo: PhotoModeController
var _tour: Node

var _body_mesh: Mesh
var _paper_mat: ShaderMaterial
var _flame_mesh: SphereMesh
var _flame_mat: StandardMaterial3D
var _pool: Array[Dictionary] = []
var _spawn_seq: int = 0
var _total_spawned: int = 0
var _recycled_count: int = 0
var _release_cooldown: float = 0.0
var _rng := RandomNumberGenerator.new()

var _release_stream: AudioStream
var _sfx_player: AudioStreamPlayer


func _ready() -> void:
	name = "SkyLanternSpawner"
	add_to_group("sky_lantern_spawner")
	_rng.randomize()
	_build_shared_assets()
	_build_pool()
	_load_audio()


func bind_systems(atmo: Node, walker: Node, bench: Node, photo: Node, tour: Node) -> void:
	_atmo = atmo as AtmosphereController
	_walker = walker as WalkerController
	_bench = bench as BenchSitController
	_photo = photo as PhotoModeController
	_tour = tour


func _build_shared_assets() -> void:
	var loaded := _extract_mesh_and_mat(MODEL_RES_PATH)
	if loaded["mesh"] != null:
		_body_mesh = loaded["mesh"] as Mesh
		var src_mat := loaded["mat"] as StandardMaterial3D
		var sh := load(PAPER_SHADER_PATH) as Shader if ResourceLoader.exists(PAPER_SHADER_PATH) else null
		if sh != null:
			_paper_mat = ShaderMaterial.new()
			_paper_mat.shader = sh
			_paper_mat.set_shader_parameter("lantern_height", maxf(0.2, _body_mesh.get_aabb().size.y))
			_paper_mat.set_shader_parameter("emission_base", 1.55)
			if src_mat != null:
				if src_mat.albedo_texture != null:
					_paper_mat.set_shader_parameter("albedo_texture", src_mat.albedo_texture)
				if src_mat.normal_texture != null:
					_paper_mat.set_shader_parameter("normal_texture", src_mat.normal_texture)
	else:
		# Graceful fallback if GLB is temporarily absent
		var fb := CylinderMesh.new()
		fb.top_radius = 0.14
		fb.bottom_radius = 0.10
		fb.height = 0.34
		fb.radial_segments = 10
		_body_mesh = fb

	_flame_mesh = SphereMesh.new()
	_flame_mesh.radius = 0.026
	_flame_mesh.height = 0.052
	_flame_mat = StandardMaterial3D.new()
	_flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flame_mat.albedo_color = Color(1.0, 0.88, 0.50, 1.0)


func _load_audio() -> void:
	_sfx_player = AudioStreamPlayer.new()
	_sfx_player.name = "SkyLanternAudio"
	_sfx_player.bus = "Master"
	add_child(_sfx_player)
	var abs_p := ProjectSettings.globalize_path(RELEASE_AUDIO)
	if FileAccess.file_exists(abs_p):
		_release_stream = AudioStreamWAV.load_from_file(abs_p)
	elif ResourceLoader.exists(RELEASE_AUDIO):
		_release_stream = ResourceLoader.load(RELEASE_AUDIO) as AudioStream


func _build_pool() -> void:
	var prefab: PackedScene = ResourceLoader.load(PREFAB_PATH) as PackedScene if ResourceLoader.exists(PREFAB_PATH) else null
	for i in range(MAX_POOL):
		var root_n: Node3D = prefab.instantiate() as Node3D if prefab != null else Node3D.new()
		root_n.name = "SkyLantern_%02d" % i
		root_n.visible = false
		add_child(root_n)

		var body := MeshInstance3D.new()
		body.name = "SkyLanternBody"
		body.mesh = _body_mesh
		if _paper_mat != null:
			body.material_override = _paper_mat
		else:
			var fb_mat := StandardMaterial3D.new()
			fb_mat.albedo_color = Color(1.0, 0.78, 0.44)
			fb_mat.emission_enabled = true
			fb_mat.emission = Color(1.0, 0.66, 0.24)
			fb_mat.emission_energy_multiplier = 2.0
			body.material_override = fb_mat
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.set_instance_shader_parameter("fade_alpha", 1.0)
		body.set_instance_shader_parameter("flicker_phase", _rng.randf_range(0.0, TAU))
		root_n.add_child(body)

		var flame := MeshInstance3D.new()
		flame.name = "FlameCore"
		flame.mesh = _flame_mesh
		flame.position = Vector3(0.0, 0.05, 0.0)
		flame.material_override = _flame_mat
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root_n.add_child(flame)

		var omni := OmniLight3D.new()
		omni.name = "SkyLanternLight"
		omni.position = Vector3(0.0, 0.14, 0.0)
		omni.light_color = Color(1.0, 0.72, 0.34)
		omni.light_energy = 1.65
		omni.omni_range = 6.8
		omni.omni_attenuation = 1.3
		omni.shadow_enabled = false
		omni.visible = false
		root_n.add_child(omni)

		_pool.append({
			"node": root_n,
			"body": body,
			"flame": flame,
			"omni": omni,
			"active": false,
			"from_player": false,
			"age": 0.0,
			"base_y": 0.0,
			"rise_speed": 1.15,
			"phase": _rng.randf_range(0.0, TAU),
			"seq": 0,
			"cradle_left": 0.0,
		})


func _unhandled_input(event: InputEvent) -> void:
	if _is_photo_mode_active() or _is_cutscene_active():
		return
	if _bench == null or not _bench.is_seated():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var k := event as InputEventKey
		if k.keycode == KEY_F or k.physical_keycode == KEY_F:
			if release_from_player():
				get_viewport().set_input_as_handled()


func release_from_player() -> bool:
	if _walker == null or _release_cooldown > 0.0:
		return false
	_release_cooldown = 1.15
	var spawn_pos := _walker.global_position + Vector3(0.0, 1.05, 0.0)
	if _walker.lolita_motion != null:
		_walker.lolita_motion.trigger_lantern_release()
		spawn_pos = _walker.lolita_motion.get_palm_release_world_pos()

	if _release_stream != null and _sfx_player != null:
		_sfx_player.stream = _release_stream
		_sfx_player.pitch_scale = _rng.randf_range(0.95, 1.05)
		_sfx_player.volume_db = -6.0
		_sfx_player.play()

	_spawn_at(spawn_pos, true, CRADLE_TIME_SEC, 1.25)
	lantern_released.emit(true, _count_active())
	return true


func spawn_lake_celebration_wave(count: int = 8) -> void:
	var n := mini(count, MAX_POOL)
	for _i in range(n):
		var px := _rng.randf_range(26.0, 96.0)
		var pz := _rng.randf_range(-165.0, -76.0)
		var py := _rng.randf_range(1.4, 8.5)
		_spawn_at(Vector3(px, py, pz), false, 0.0, _rng.randf_range(1.1, 1.9))


func _spawn_at(world_pos: Vector3, from_player: bool, cradle_sec: float, rise_spd: float) -> void:
	var slot_idx := _acquire_slot()
	if slot_idx < 0:
		return
	var slot: Dictionary = _pool[slot_idx]
	if bool(slot["active"]):
		_recycled_count += 1

	_spawn_seq += 1
	_total_spawned += 1
	slot["active"] = true
	slot["from_player"] = from_player
	slot["age"] = 0.0
	slot["base_y"] = world_pos.y
	slot["rise_speed"] = rise_spd
	slot["phase"] = _rng.randf_range(0.0, TAU)
	slot["seq"] = _spawn_seq
	slot["cradle_left"] = cradle_sec

	var n: Node3D = slot["node"]
	n.global_position = world_pos
	n.rotation = Vector3.ZERO
	n.scale = Vector3.ONE * (1.0 if from_player else _rng.randf_range(1.20, 1.75))
	n.visible = true

	var body: MeshInstance3D = slot["body"]
	body.set_instance_shader_parameter("fade_alpha", 1.0)
	body.set_instance_shader_parameter("flicker_phase", float(slot["phase"]))
	(slot["flame"] as MeshInstance3D).visible = true
	_refresh_omni_budget()


func _acquire_slot() -> int:
	for i in range(_pool.size()):
		if not bool(_pool[i]["active"]):
			return i
	var oldest_idx := 0
	var oldest_seq := int(_pool[0]["seq"])
	for i in range(1, _pool.size()):
		var sq := int(_pool[i]["seq"])
		if sq < oldest_seq:
			oldest_seq = sq
			oldest_idx = i
	return oldest_idx


func _process(delta: float) -> void:
	if _release_cooldown > 0.0:
		_release_cooldown = maxf(0.0, _release_cooldown - delta)

	var wind: Vector3 = _atmo.lake_wind if _atmo != null else Vector3(0.42, 0.0, 0.16)
	var drift_dir := (wind * 0.55 + FOX_DIR * 1.45)

	for i in range(_pool.size()):
		var slot: Dictionary = _pool[i]
		if not bool(slot["active"]):
			continue

		var age := float(slot["age"]) + delta
		slot["age"] = age
		var n: Node3D = slot["node"]
		var cradle := float(slot["cradle_left"])

		if cradle > 0.0:
			cradle = maxf(0.0, cradle - delta)
			slot["cradle_left"] = cradle
			if bool(slot["from_player"]) and _walker != null and _walker.lolita_motion != null:
				n.global_position = n.global_position.lerp(_walker.lolita_motion.get_palm_release_world_pos(), 1.0 - exp(-12.0 * delta))
		else:
			var rise := float(slot["rise_speed"])
			var ph := float(slot["phase"])
			var sway_x := sin(age * 1.3 + ph) * 0.36
			var sway_z := cos(age * 1.05 + ph) * 0.28
			n.global_position += Vector3(drift_dir.x + sway_x, rise, drift_dir.z + sway_z) * delta
			n.rotation.z = sin(age * 1.5 + ph) * 0.08
			n.rotation.x = cos(age * 1.2 + ph) * 0.06

		var alt := n.global_position.y - float(slot["base_y"])
		var fade_out := clampf(minf((MAX_AGE_SEC - age) / 2.5, (MAX_ALTITUDE_GAIN - alt) / 4.5), 0.0, 1.0)
		if age >= MAX_AGE_SEC or alt >= MAX_ALTITUDE_GAIN:
			slot["active"] = false
			n.visible = false
			(slot["omni"] as OmniLight3D).visible = false
			_recycled_count += 1
			continue

		(slot["body"] as MeshInstance3D).set_instance_shader_parameter("fade_alpha", fade_out)
		(slot["flame"] as MeshInstance3D).visible = fade_out > 0.25

	_refresh_omni_budget()


func _refresh_omni_budget() -> void:
	var cands: Array[Dictionary] = []
	for i in range(_pool.size()):
		var slot: Dictionary = _pool[i]
		if not bool(slot["active"]):
			(slot["omni"] as OmniLight3D).visible = false
			continue
		var n: Node3D = slot["node"]
		var alt := n.global_position.y - float(slot["base_y"])
		if bool(slot["from_player"]) and alt < 10.0:
			cands.append({"slot": slot, "seq": int(slot["seq"])})
		else:
			(slot["omni"] as OmniLight3D).visible = false

	cands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["seq"]) > int(b["seq"])
	)
	for j in range(cands.size()):
		var slot: Dictionary = cands[j]["slot"]
		var omni: OmniLight3D = slot["omni"]
		omni.visible = (j < MAX_ACTIVE_OMNIS)


func _extract_mesh_and_mat(res_path: String) -> Dictionary:
	var root_n: Node = null
	if ResourceLoader.exists(res_path):
		var pk := ResourceLoader.load(res_path) as PackedScene
		if pk != null:
			root_n = pk.instantiate()
	if root_n == null:
		var abs_p := ProjectSettings.globalize_path(res_path)
		if FileAccess.file_exists(abs_p):
			var doc := GLTFDocument.new()
			var st := GLTFState.new()
			if doc.append_from_file(abs_p, st) == OK:
				root_n = doc.generate_scene(st)
	var out := {"mesh": null, "mat": null}
	if root_n != null:
		var stack: Array[Node] = [root_n]
		while not stack.is_empty():
			var cur: Node = stack.pop_back()
			if cur is MeshInstance3D and (cur as MeshInstance3D).mesh != null:
				var mi := cur as MeshInstance3D
				out["mesh"] = mi.mesh
				out["mat"] = mi.get_active_material(0)
				break
			for ch in cur.get_children():
				stack.append(ch)
		root_n.free()
	return out


func _count_active() -> int:
	var c := 0
	for s in _pool:
		if bool(s["active"]):
			c += 1
	return c


func get_pool_stats() -> Dictionary:
	var active_cnt := 0
	var omni_cnt := 0
	var any_sh := false
	for s in _pool:
		if bool(s["active"]):
			active_cnt += 1
		var o: OmniLight3D = s["omni"]
		if o.visible:
			omni_cnt += 1
		if o.shadow_enabled:
			any_sh = true
	return {
		"pool_size": _pool.size(),
		"active_count": active_cnt,
		"total_spawned": _total_spawned,
		"recycled_count": _recycled_count,
		"active_omni_lights": omni_cnt,
		"any_shadow_enabled": any_sh,
	}


func _is_photo_mode_active() -> bool:
	return _photo != null and "is_active" in _photo and bool(_photo.get("is_active"))


func _is_cutscene_active() -> bool:
	return _tour != null and _tour.has_method("is_cutscene_active") and bool(_tour.call("is_cutscene_active"))
