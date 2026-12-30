class_name PentatonicTrack
extends Node3D
## P2 Module 1: Pentatonic Ice-Lantern Track (五声音阶冰灯滑道).
## Upgraded to real 3D PentatonicLantern.glb prefab (PentatonicLanternProp) with carved
## frosted glass emission panels that breathe subtly and flash on pass-through.
##
## Performance / caching:
## - 1 shared lantern mesh + 1 shared ShaderMaterial (per-instance uniforms)
## - Zero OmniLight3D nodes on track lanterns (crisp AgX HDR bloom only)
## - Pooled 4 GPUParticles3D bursts + pooled 6 AudioStreamPlayer nodes

signal lantern_triggered(index: int, note_name: String, combo_count: int, harmonic_played: bool)

const MODEL_RES_PATH := "res://TripoModels/PentatonicLantern/PentatonicLantern.glb"
const META_RES_PATH := "res://TripoModels/PentatonicLantern/pentatoniclantern_meta.json"
const PREFAB_PATH := "res://scenes/props/pentatonic_lantern.tscn"
const SHADER_PATH := "res://assets/shaders/ice_lantern_glow.gdshader"
const AUDIO_DIR := "res://assets/audio/p2/"
const IceSurface := preload("res://scripts/world/ice_surface_query.gd")

const NOTE_NAMES: Array[String] = ["C", "D", "E", "G", "A"]
const NOTE_FILES: Array[String] = [
	"penta_0_C5.wav",
	"penta_1_D5.wav",
	"penta_2_E5.wav",
	"penta_3_G5.wav",
	"penta_4_A5.wav",
]
const HARMONIC_FILE := "penta_5_C6_harmonic.wav"

const TRIGGER_RADIUS := 1.65
const COMBO_WINDOW_SEC := 5.0
const PER_LANTERN_COOLDOWN := 2.2
const PARTICLE_POOL_SIZE := 4
const AUDIO_POOL_SIZE := 6

var _walker: Node3D
var _lanterns: Array[Dictionary] = []
var _shared_mesh: Mesh
var _lantern_mat: ShaderMaterial

var _note_streams: Array[AudioStream] = []
var _harmonic_stream: AudioStream
var _audio_pool: Array[AudioStreamPlayer] = []
var _audio_cursor: int = 0

var _burst_pool: Array[GPUParticles3D] = []
var _burst_cursor: int = 0

var _note_index: int = 0
var _combo_count: int = 0
var _last_trigger_time: float = -99.0
var _clock: float = 0.0
var _triggered_total: int = 0
var _harmonic_count: int = 0
var _last_note_name: String = ""
var _note_history: Array[String] = []


func _ready() -> void:
	name = "PentatonicTrack"
	add_to_group("pentatonic_track")
	_build_shared_assets()
	_load_audio_assets()
	_build_pools()
	_spawn_track_lanterns()


func bind_walker(walker: Node) -> void:
	if walker is Node3D:
		_walker = walker as Node3D


func _build_shared_assets() -> void:
	_lantern_mat = ShaderMaterial.new()
	if ResourceLoader.exists(SHADER_PATH):
		_lantern_mat.shader = load(SHADER_PATH) as Shader

	var loaded := _extract_mesh_and_mat(MODEL_RES_PATH)
	if loaded["mesh"] != null:
		_shared_mesh = loaded["mesh"] as Mesh
		var src_mat := loaded["mat"] as StandardMaterial3D
		var meta := _load_meta()
		_lantern_mat.set_shader_parameter("has_pbr_tex", src_mat != null and src_mat.albedo_texture != null)
		_lantern_mat.set_shader_parameter("body_y_min", float(meta.get("body_y_min", -0.17)))
		_lantern_mat.set_shader_parameter("body_y_max", float(meta.get("body_y_max", 0.16)))
		_lantern_mat.set_shader_parameter("emission_energy", 1.55)
		if src_mat != null:
			if src_mat.albedo_texture != null:
				_lantern_mat.set_shader_parameter("albedo_texture", src_mat.albedo_texture)
			if src_mat.normal_texture != null:
				_lantern_mat.set_shader_parameter("normal_texture", src_mat.normal_texture)
			if src_mat.roughness_texture != null:
				_lantern_mat.set_shader_parameter("orm_texture", src_mat.roughness_texture)
	else:
		var fb := CylinderMesh.new()
		fb.top_radius = 0.19
		fb.bottom_radius = 0.17
		fb.height = 0.44
		fb.radial_segments = 6
		_shared_mesh = fb
		_lantern_mat.set_shader_parameter("has_pbr_tex", false)


func _load_audio_assets() -> void:
	_note_streams.clear()
	for fn in NOTE_FILES:
		_note_streams.append(_load_wav_disk_first(AUDIO_DIR + fn))
	_harmonic_stream = _load_wav_disk_first(AUDIO_DIR + HARMONIC_FILE)


func _load_wav_disk_first(res_path: String) -> AudioStream:
	var abs_p := ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(abs_p):
		return AudioStreamWAV.load_from_file(abs_p)
	if ResourceLoader.exists(res_path):
		return ResourceLoader.load(res_path) as AudioStream
	return null


func _build_pools() -> void:
	for i in range(AUDIO_POOL_SIZE):
		var asp := AudioStreamPlayer.new()
		asp.name = "PentaAudio_%d" % i
		asp.bus = "Master"
		add_child(asp)
		_audio_pool.append(asp)

	var quad := QuadMesh.new()
	quad.size = Vector2(0.08, 0.08)
	var qmat := StandardMaterial3D.new()
	qmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qmat.vertex_color_use_as_albedo = true
	var gtex := GradientTexture2D.new()
	gtex.fill = GradientTexture2D.FILL_RADIAL
	gtex.fill_from = Vector2(0.5, 0.5)
	gtex.fill_to = Vector2(1.0, 0.5)
	gtex.gradient = Gradient.new()
	gtex.gradient.colors = PackedColorArray([Color(1.0, 0.96, 0.86, 1.0), Color(0.65, 0.90, 1.0, 0.0)])
	qmat.albedo_texture = gtex
	quad.material = qmat

	for i in range(PARTICLE_POOL_SIZE):
		var p := GPUParticles3D.new()
		p.name = "LanternBurst_%d" % i
		p.top_level = true
		p.amount = 28
		p.lifetime = 0.55
		p.one_shot = true
		p.emitting = false
		p.explosiveness = 0.88
		p.local_coords = false
		var proc := ParticleProcessMaterial.new()
		proc.direction = Vector3.UP
		proc.spread = 180.0
		proc.initial_velocity_min = 1.2
		proc.initial_velocity_max = 3.2
		proc.gravity = Vector3(0.0, -2.4, 0.0)
		proc.scale_min = 0.7
		proc.scale_max = 1.35
		p.process_material = proc
		p.draw_pass_1 = quad
		add_child(p)
		_burst_pool.append(p)


func _spawn_track_lanterns() -> void:
	var waypoints: Array[Vector3] = []
	for xz in [Vector2(6.0, -10.0), Vector2(6.0, -17.0), Vector2(6.2, -24.0), Vector2(6.5, -35.0), Vector2(5.2, -49.0)]:
		waypoints.append(Vector3(xz.x, 1.25, xz.y))
	for xz in [
		Vector2(15.5, -62.5), Vector2(19.0, -58.5), Vector2(22.5, -54.0), Vector2(25.5, -49.0),
		Vector2(27.8, -43.5), Vector2(28.8, -37.5), Vector2(28.2, -31.5), Vector2(26.2, -25.8),
		Vector2(22.8, -20.8), Vector2(18.6, -16.8), Vector2(14.5, -13.5),
	]:
		var gy := IceSurface.surface_height_at(xz.x, xz.y, -1.194)
		waypoints.append(Vector3(xz.x, gy + 1.25, xz.y))
	for xz in [Vector2(5.0, -70.5), Vector2(8.5, -72.0), Vector2(12.5, -67.5), Vector2(14.0, -64.5)]:
		var gy := IceSurface.surface_height_at(xz.x, xz.y, -1.194)
		waypoints.append(Vector3(xz.x, gy + 1.25, xz.y))

	var prefab := ResourceLoader.load(PREFAB_PATH) as PackedScene if ResourceLoader.exists(PREFAB_PATH) else null
	for i in range(waypoints.size()):
		var pos := waypoints[i]
		var holder: Node3D = prefab.instantiate() as Node3D if prefab != null else Node3D.new()
		holder.name = "IceLantern_%02d" % i
		holder.position = pos
		add_child(holder)

		if holder.has_method("configure_shared"):
			holder.call("configure_shared", _shared_mesh, _lantern_mat, float(i) * 0.72)
		else:
			var body := MeshInstance3D.new()
			body.mesh = _shared_mesh
			body.material_override = _lantern_mat
			body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			holder.add_child(body)

		var area := Area3D.new()
		area.collision_layer = 0
		area.collision_mask = 1
		area.monitorable = false
		var cs := CollisionShape3D.new()
		var sp := SphereShape3D.new()
		sp.radius = TRIGGER_RADIUS
		cs.shape = sp
		area.add_child(cs)
		holder.add_child(area)
		var idx_cap := i
		area.body_entered.connect(func(b: Node) -> void:
			if b == _walker:
				_trigger_lantern(idx_cap)
		)

		_lanterns.append({
			"node": holder,
			"base_y": pos.y,
			"phase": float(i) * 0.72,
			"flash": 0.0,
			"cooldown": 0.0,
		})


func _process(delta: float) -> void:
	_clock += delta
	for entry in _lanterns:
		var holder: Node3D = entry["node"]
		var base_y := float(entry["base_y"])
		var phase := float(entry["phase"])
		holder.position.y = base_y + sin(_clock * 1.9 + phase) * 0.10
		holder.rotation.y += delta * 0.35

		var flash := float(entry["flash"])
		if flash > 0.001:
			flash = maxf(0.0, flash - delta * 1.9)
			entry["flash"] = flash
			if holder.has_method("set_trigger_flash"):
				holder.call("set_trigger_flash", flash)
			holder.scale = Vector3.ONE * (1.0 + flash * 0.24)
		elif holder.scale != Vector3.ONE:
			holder.scale = Vector3.ONE

		var cd := float(entry["cooldown"])
		if cd > 0.0:
			entry["cooldown"] = maxf(0.0, cd - delta)


func _physics_process(_delta: float) -> void:
	if _walker == null or not is_instance_valid(_walker):
		return
	var wp := _walker.global_position + Vector3(0.0, 0.9, 0.0)
	var r2 := TRIGGER_RADIUS * TRIGGER_RADIUS
	for i in range(_lanterns.size()):
		if float(_lanterns[i]["cooldown"]) > 0.0:
			continue
		var lp := (_lanterns[i]["node"] as Node3D).global_position
		if wp.distance_squared_to(lp) <= r2:
			_trigger_lantern(i)


func _trigger_lantern(idx: int) -> void:
	if idx < 0 or idx >= _lanterns.size():
		return
	var entry: Dictionary = _lanterns[idx]
	if float(entry["cooldown"]) > 0.0:
		return
	entry["cooldown"] = PER_LANTERN_COOLDOWN
	entry["flash"] = 1.0
	var holder: Node3D = entry["node"]
	if holder.has_method("set_trigger_flash"):
		holder.call("set_trigger_flash", 1.0)

	var note_idx := _note_index
	var note_name := NOTE_NAMES[note_idx]
	_note_index = (_note_index + 1) % NOTE_NAMES.size()

	var play_harmonic := false
	if _clock - _last_trigger_time <= COMBO_WINDOW_SEC:
		_combo_count += 1
		play_harmonic = true
	else:
		_combo_count = 1
	_last_trigger_time = _clock
	_triggered_total += 1
	_last_note_name = note_name
	_note_history.append(note_name)

	_play_stream(_note_streams[note_idx] if note_idx < _note_streams.size() else null, 1.0, -5.0)
	if play_harmonic and _harmonic_stream != null:
		_harmonic_count += 1
		var harm_pitch := clampf(1.0 + float(mini(_combo_count, 8) - 1) * 0.025, 1.0, 1.18)
		_play_stream(_harmonic_stream, harm_pitch, -9.5)

	var burst := _burst_pool[_burst_cursor]
	_burst_cursor = (_burst_cursor + 1) % _burst_pool.size()
	burst.global_position = holder.global_position
	burst.restart()
	burst.emitting = true

	lantern_triggered.emit(idx, note_name, _combo_count, play_harmonic)


func _play_stream(stream: AudioStream, pitch: float, db: float) -> void:
	if stream == null or _audio_pool.is_empty():
		return
	var asp := _audio_pool[_audio_cursor]
	_audio_cursor = (_audio_cursor + 1) % _audio_pool.size()
	asp.stream = stream
	asp.pitch_scale = pitch
	asp.volume_db = db
	asp.play()


func _load_meta() -> Dictionary:
	var abs_p := ProjectSettings.globalize_path(META_RES_PATH)
	if not FileAccess.file_exists(abs_p):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(abs_p))
	return parsed if parsed is Dictionary else {}


func _extract_mesh_and_mat(res_path: String) -> Dictionary:
	var root_n: Node = null
	var abs_p := ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(abs_p):
		var doc := GLTFDocument.new()
		var st := GLTFState.new()
		if doc.append_from_file(abs_p, st) == OK:
			root_n = doc.generate_scene(st)
	if root_n == null and ResourceLoader.exists(res_path):
		var pk := ResourceLoader.load(res_path) as PackedScene
		if pk != null:
			root_n = pk.instantiate()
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


func get_lantern_positions() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for e in _lanterns:
		out.append((e["node"] as Node3D).global_position)
	return out


func get_debug_stats() -> Dictionary:
	return {
		"lantern_count": _lanterns.size(),
		"triggered_total": _triggered_total,
		"combo_count": _combo_count,
		"harmonic_count": _harmonic_count,
		"last_note_name": _last_note_name,
		"note_history": _note_history.duplicate(),
	}


func reset_stats() -> void:
	_note_index = 0
	_combo_count = 0
	_last_trigger_time = -99.0
	_triggered_total = 0
	_harmonic_count = 0
	_last_note_name = ""
	_note_history.clear()
	for e in _lanterns:
		e["cooldown"] = 0.0
		e["flash"] = 0.0
		var h: Node3D = e["node"]
		if h.has_method("set_trigger_flash"):
			h.call("set_trigger_flash", 0.0)
