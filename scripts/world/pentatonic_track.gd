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

const TRIGGER_RADIUS := 1.85
const COMBO_WINDOW_SEC := 5.0
const PER_LANTERN_COOLDOWN := 2.2
const PARTICLE_POOL_SIZE := 4
const AUDIO_POOL_SIZE := 6
const LANTERN_HOOK_HEIGHT := 1.60
const LANTERN_TOP_RING_OFFSET := 0.36
const POST_RADIAL_OFFSET := 0.34

var _walker: Node3D
var _lanterns: Array[Dictionary] = []
var _shared_mesh: Mesh
var _lantern_mat: ShaderMaterial
var _post_multimesh: MultiMeshInstance3D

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
	# [lantern_xz, post_outward_dir_xz, is_promenade]
	var specs: Array = [
		# 0..4: Promenade east lakeside margin — post tucked right against balustrade snowdrift (x=9.59), lantern hangs at x=9.25
		[Vector2(9.25, -11.5), Vector2(1.0, 0.0), true],
		[Vector2(9.25, -19.5), Vector2(1.0, 0.0), true],
		[Vector2(9.25, -27.0), Vector2(1.0, 0.0), true],
		[Vector2(9.25, -39.5), Vector2(1.0, 0.0), true],
		[Vector2(9.25, -47.5), Vector2(1.0, 0.0), true],
		# 5..15: Open Kunming Lake sweeping arc — clears LakeShoalPad #3 at (26.2,-44.0, r=2.65) cleanly!
		[Vector2(17.0, -63.0), Vector2(0.85, -0.52), false],
		[Vector2(20.8, -59.0), Vector2(0.88, -0.47), false],
		[Vector2(24.5, -54.2), Vector2(0.90, -0.43), false],
		[Vector2(28.0, -49.2), Vector2(0.92, -0.39), false],
		[Vector2(30.4, -43.8), Vector2(1.0, -0.05), false],
		[Vector2(30.5, -37.5), Vector2(0.98, 0.18), false],
		[Vector2(29.2, -31.2), Vector2(0.92, 0.39), false],
		[Vector2(26.6, -25.5), Vector2(0.84, 0.54), false],
		[Vector2(23.0, -20.5), Vector2(0.75, 0.66), false],
		[Vector2(18.8, -16.5), Vector2(0.68, 0.73), false],
		[Vector2(14.8, -13.5), Vector2(0.62, 0.78), false],
		# 16..19: Open-ice stair lead-in curving smoothly off TerraceIceStairs (x=5, z=-70.5) clear of granite seawall
		[Vector2(6.4, -72.8), Vector2(-0.45, -0.89), false],
		[Vector2(10.4, -74.2), Vector2(0.15, -0.99), false],
		[Vector2(14.8, -72.2), Vector2(0.65, -0.76), false],
		[Vector2(17.8, -67.8), Vector2(0.86, -0.51), false],
	]

	var post_xforms: Array[Transform3D] = []
	var prefab := ResourceLoader.load(PREFAB_PATH) as PackedScene if ResourceLoader.exists(PREFAB_PATH) else null

	for i in range(specs.size()):
		var sp: Array = specs[i]
		var xz: Vector2 = sp[0]
		var out_dir: Vector2 = (sp[1] as Vector2).normalized()
		var is_prom := bool(sp[2])
		var gy := 0.0 if is_prom else IceSurface.surface_height_at(xz.x, xz.y, -1.194)
		var hook_pos := Vector3(xz.x, gy + LANTERN_HOOK_HEIGHT, xz.y)

		# Curved wooden post sits outward along out_dir; local +X of post mesh points from hook toward shaft
		var post_yaw := atan2(-out_dir.y, out_dir.x)
		post_xforms.append(Transform3D(Basis(Vector3.UP, post_yaw), Vector3(xz.x, gy, xz.y)))

		# Pivot holder sits RIGHT at the brass hook tip so lantern hangs & pendulum-swings realistically
		var holder: Node3D = prefab.instantiate() as Node3D if prefab != null else Node3D.new()
		holder.name = "IceLantern_%02d" % i
		holder.position = hook_pos
		holder.rotation.y = post_yaw
		add_child(holder)

		if holder.has_method("configure_shared"):
			holder.call("configure_shared", _shared_mesh, _lantern_mat, float(i) * 0.72)
			var vis := holder.get_node_or_null("Visual") as Node3D
			if vis != null:
				vis.position.y = -LANTERN_TOP_RING_OFFSET
		else:
			var body := MeshInstance3D.new()
			body.mesh = _shared_mesh
			body.material_override = _lantern_mat
			body.position.y = -LANTERN_TOP_RING_OFFSET
			body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			holder.add_child(body)

		var area := Area3D.new()
		area.collision_layer = 0
		area.collision_mask = 1
		area.monitorable = false
		var cs := CollisionShape3D.new()
		var shp := SphereShape3D.new()
		shp.radius = TRIGGER_RADIUS
		cs.shape = shp
		cs.position.y = -LANTERN_TOP_RING_OFFSET
		area.add_child(cs)
		holder.add_child(area)
		var idx_cap := i
		area.body_entered.connect(func(b: Node) -> void:
			if b == _walker:
				_trigger_lantern(idx_cap)
		)

		_lanterns.append({
			"node": holder,
			"ground_y": gy,
			"base_yaw": post_yaw,
			"phase": float(i) * 0.72,
			"flash": 0.0,
			"sway_impulse": 0.0,
			"cooldown": 0.0,
		})

	_build_lantern_stands_multimesh(post_xforms)


func _build_lantern_stands_multimesh(xforms: Array[Transform3D]) -> void:
	if _post_multimesh != null and is_instance_valid(_post_multimesh):
		_post_multimesh.queue_free()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _build_lantern_post_mesh()
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
	_post_multimesh = MultiMeshInstance3D.new()
	_post_multimesh.name = "PentatonicLanternStands_MM"
	_post_multimesh.multimesh = mm
	_post_multimesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(_post_multimesh)


func _build_lantern_post_mesh() -> ArrayMesh:
	var am := ArrayMesh.new()

	var wood_mat := StandardMaterial3D.new()
	wood_mat.albedo_color = Color(0.24, 0.075, 0.06)
	wood_mat.roughness = 0.62

	var stone_mat := StandardMaterial3D.new()
	stone_mat.albedo_color = Color(0.68, 0.67, 0.65)
	stone_mat.roughness = 0.84

	var gold_mat := StandardMaterial3D.new()
	gold_mat.albedo_color = Color(0.88, 0.70, 0.28)
	gold_mat.metallic = 0.88
	gold_mat.roughness = 0.28

	var snow_mat: Material = LakesideBuilder.mat_snow_thick()

	# Surface 0: Tapered wooden pole (at x=POST_RADIAL_OFFSET) + curved swan-neck bracket arm reaching x=0
	var st_wood := SurfaceTool.new()
	st_wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ox := POST_RADIAL_OFFSET
	_append_cyl_between(st_wood, Vector3(ox, 0.10, 0.0), Vector3(ox, 1.90, 0.0), 0.036, 0.025, 8)
	var arm_pts := [
		Vector3(ox, 1.84, 0.0),
		Vector3(ox * 0.78, 1.92, 0.0),
		Vector3(ox * 0.42, 1.88, 0.0),
		Vector3(0.08, 1.78, 0.0),
		Vector3(-0.02, 1.72, 0.0),
	]
	for ai in range(arm_pts.size() - 1):
		var r0 := lerpf(0.024, 0.016, float(ai) / float(arm_pts.size() - 1))
		var r1 := lerpf(0.024, 0.016, float(ai + 1) / float(arm_pts.size() - 1))
		_append_cyl_between(st_wood, arm_pts[ai], arm_pts[ai + 1], r0, r1, 6)
	# Small curved knee brace for authentic carpentry silhouette
	_append_cyl_between(st_wood, Vector3(ox, 1.56, 0.0), Vector3(ox * 0.56, 1.86, 0.0), 0.015, 0.013, 6)
	st_wood.generate_normals()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, st_wood.commit_to_arrays())
	am.surface_set_material(0, wood_mat)

	# Surface 1: Grounded carved octagonal stone plinth buried -0.28m into snow/ice
	var st_stone := SurfaceTool.new()
	st_stone.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_cyl_between(st_stone, Vector3(ox, -0.28, 0.0), Vector3(ox, 0.14, 0.0), 0.145, 0.105, 8)
	_append_cyl_between(st_stone, Vector3(ox, 0.14, 0.0), Vector3(ox, 0.21, 0.0), 0.112, 0.060, 8)
	st_stone.generate_normals()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, st_stone.commit_to_arrays())
	am.surface_set_material(1, stone_mat)

	# Surface 2: Gilded brass cap finial, hook collar, and vertical suspension hook rod meeting y=LANTERN_HOOK_HEIGHT
	var st_gold := SurfaceTool.new()
	st_gold.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_cyl_between(st_gold, Vector3(ox, 1.90, 0.0), Vector3(ox, 2.00, 0.0), 0.032, 0.008, 8)
	_append_cyl_between(st_gold, Vector3(-0.02, 1.72, 0.0), Vector3(-0.07, 1.73, 0.0), 0.020, 0.007, 6)
	_append_cyl_between(st_gold, Vector3(0.0, 1.74, 0.0), Vector3(0.0, LANTERN_HOOK_HEIGHT - 0.02, 0.0), 0.008, 0.008, 6)
	st_gold.generate_normals()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, st_gold.commit_to_arrays())
	am.surface_set_material(2, gold_mat)

	# Surface 3: Soft snow-mound collar hugging base + thin dusting atop arm
	var st_snow := SurfaceTool.new()
	st_snow.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_cyl_between(st_snow, Vector3(ox, -0.04, 0.0), Vector3(ox, 0.09, 0.0), 0.25, 0.125, 8)
	_append_cyl_between(st_snow, Vector3(ox, 1.88, 0.0), Vector3(ox * 0.42, 1.91, 0.0), 0.020, 0.014, 6)
	st_snow.generate_normals()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, st_snow.commit_to_arrays())
	am.surface_set_material(3, snow_mat)

	return am


func _append_cyl_between(
	st: SurfaceTool,
	p0: Vector3,
	p1: Vector3,
	r0: float,
	r1: float,
	segs: int
) -> void:
	var axis := p1 - p0
	var length := axis.length()
	if length < 0.0001:
		return
	var dir := axis / length
	var ref := Vector3.FORWARD if absf(dir.z) < 0.9 else Vector3.RIGHT
	var u := dir.cross(ref).normalized()
	var v := dir.cross(u).normalized()
	for i in range(segs):
		var a0 := float(i) / float(segs) * TAU
		var a1 := float(i + 1) / float(segs) * TAU
		var c0 := cos(a0); var s0 := sin(a0)
		var c1 := cos(a1); var s1 := sin(a1)
		var b0 := p0 + (u * c0 + v * s0) * r0
		var b1 := p0 + (u * c1 + v * s1) * r0
		var t1 := p1 + (u * c1 + v * s1) * r1
		var t0 := p1 + (u * c0 + v * s0) * r1
		st.add_vertex(b0); st.add_vertex(b1); st.add_vertex(t1)
		st.add_vertex(b0); st.add_vertex(t1); st.add_vertex(t0)
	# Caps
	for i in range(segs):
		var a0 := float(i) / float(segs) * TAU
		var a1 := float(i + 1) / float(segs) * TAU
		var b0 := p0 + (u * cos(a0) + v * sin(a0)) * r0
		var b1 := p0 + (u * cos(a1) + v * sin(a1)) * r0
		var t0 := p1 + (u * cos(a0) + v * sin(a0)) * r1
		var t1 := p1 + (u * cos(a1) + v * sin(a1)) * r1
		st.add_vertex(p0); st.add_vertex(b1); st.add_vertex(b0)
		st.add_vertex(p1); st.add_vertex(t0); st.add_vertex(t1)


func _process(delta: float) -> void:
	_clock += delta
	for entry in _lanterns:
		var holder: Node3D = entry["node"]
		var phase := float(entry["phase"])
		var base_yaw := float(entry["base_yaw"])
		var imp := float(entry.get("sway_impulse", 0.0))
		if imp > 0.001:
			imp = maxf(0.0, imp - delta * 1.4)
			entry["sway_impulse"] = imp
		var swing_z := sin(_clock * 1.45 + phase) * 0.065 + sin(_clock * 5.2 + phase) * imp * 0.14
		var swing_x := cos(_clock * 1.15 + phase) * 0.035 + cos(_clock * 4.4 + phase) * imp * 0.08
		holder.rotation = Vector3(swing_x, base_yaw, swing_z)

		var flash := float(entry["flash"])
		if flash > 0.001:
			flash = maxf(0.0, flash - delta * 1.9)
			entry["flash"] = flash
			if holder.has_method("set_trigger_flash"):
				holder.call("set_trigger_flash", flash)
			holder.scale = Vector3.ONE * (1.0 + flash * 0.14)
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
		var lp := (_lanterns[i]["node"] as Node3D).global_position + Vector3(0.0, -LANTERN_TOP_RING_OFFSET, 0.0)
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
	entry["sway_impulse"] = 1.0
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
	burst.global_position = holder.global_position + Vector3(0.0, -LANTERN_TOP_RING_OFFSET, 0.0)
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


func get_lantern_positions() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for e in _lanterns:
		out.append((e["node"] as Node3D).global_position + Vector3(0.0, -LANTERN_TOP_RING_OFFSET, 0.0))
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
