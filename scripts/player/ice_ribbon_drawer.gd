class_name IceRibbonDrawer
extends Node
## Incremental O(1) cached dynamic ArrayMesh ribbon drawer for Kunming Lake ice (M3).
## - Press [G] on ice to cycle: OFF -> ICE_BLUE -> WARM_GOLD -> OFF (minimal corner toast).
## - Press [X] on ice (outside Photo Mode!) to clear all ribbons.
##   When Photo Mode (C) is active, [X] stays exclusively assigned to DoF blur.
## - Performance design:
##   1) Control-point heights are sampled from IceSurfaceQuery ONCE per added point and
##      interpolated along Catmull-Rom sub-steps (eliminates 8*N redundant FBM calls).
##   2) Strokes split into ~9m chunks (MAX_CTRL_PER_CHUNK=32). Finalized chunks freeze
##      permanently on GPU with bit-identical boundary tangents across chunk handoffs.
##   3) Active chunks append finalized segments into cached Packed*Arrays incrementally
##      and reuse a single ArrayMesh, flushing GPU uploads at most once per rendered frame.

signal ribbon_toast_requested(text: String, accent: Color)

enum DrawMode { OFF = 0, ICE_BLUE = 1, WARM_GOLD = 2 }

const RIBBON_SHADER_PATH := "res://assets/shaders/ice_glow_ribbon.gdshader"
const IceSurface := preload("res://scripts/world/ice_surface_query.gd")

const MIN_POINT_DIST := 0.28
const MAX_CTRL_PER_CHUNK := 32
const SUB_STEPS := 4
const RIBBON_HALF_WIDTH := 0.145
const HEIGHT_OFFSET := 0.015
const LAKE_BASE_Y := -1.194

const COLOR_ICE_BLUE := Color(0.38, 0.86, 1.0, 0.94)
const COLOR_WARM_GOLD := Color(1.0, 0.78, 0.32, 0.96)

var draw_mode: int = DrawMode.OFF
var _ribbon_root: Node3D
var _mat_blue: ShaderMaterial
var _mat_gold: ShaderMaterial
var _shader: Shader

var _strokes: Array[Dictionary] = []
var _active_stroke_idx: int = -1

# Runtime perf counters for verification & diagnostics
var _last_step_us: int = 0
var _max_step_us: int = 0
var _height_queries_total: int = 0


func _ready() -> void:
	name = "IceRibbonDrawer"
	if ResourceLoader.exists(RIBBON_SHADER_PATH):
		_shader = load(RIBBON_SHADER_PATH) as Shader
	_mat_blue = _make_ribbon_mat(1.65)
	_mat_gold = _make_ribbon_mat(1.80)

	_ribbon_root = Node3D.new()
	_ribbon_root.name = "IceGlowRibbons"
	_ribbon_root.top_level = true
	add_child(_ribbon_root)


func _process(_delta: float) -> void:
	for i in range(_strokes.size()):
		var st: Dictionary = _strokes[i]
		if bool(st.get("dirty", false)):
			_flush_chunk_mesh(st)


func _make_ribbon_mat(hdr: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	if _shader != null:
		m.shader = _shader
	m.set_shader_parameter("hdr_boost", hdr)
	m.set_shader_parameter("shimmer_speed", 0.85)
	return m


func cycle_mode(emit_toast: bool = true) -> int:
	draw_mode = (draw_mode + 1) % 3
	break_stroke()
	if emit_toast:
		match draw_mode:
			DrawMode.ICE_BLUE:
				ribbon_toast_requested.emit("冰面滑绘 · 冰蓝", COLOR_ICE_BLUE)
			DrawMode.WARM_GOLD:
				ribbon_toast_requested.emit("冰面滑绘 · 暖金", COLOR_WARM_GOLD)
			_:
				ribbon_toast_requested.emit("冰面滑绘 · 关闭", Color(0.86, 0.90, 0.96))
	return draw_mode


func set_mode(new_mode: int, emit_toast: bool = false) -> void:
	draw_mode = clampi(new_mode, 0, 2)
	break_stroke()
	if emit_toast:
		match draw_mode:
			DrawMode.ICE_BLUE:
				ribbon_toast_requested.emit("冰面滑绘 · 冰蓝", COLOR_ICE_BLUE)
			DrawMode.WARM_GOLD:
				ribbon_toast_requested.emit("冰面滑绘 · 暖金", COLOR_WARM_GOLD)
			_:
				ribbon_toast_requested.emit("冰面滑绘 · 关闭", Color(0.86, 0.90, 0.96))


func clear_all(emit_toast: bool = true) -> void:
	break_stroke()
	for s in _strokes:
		var mi := s.get("mesh_inst") as MeshInstance3D
		if mi != null and is_instance_valid(mi):
			mi.queue_free()
	_strokes.clear()
	if emit_toast:
		ribbon_toast_requested.emit("冰面画作已清空", Color(0.95, 0.95, 0.98))


func break_stroke() -> void:
	if _active_stroke_idx >= 0 and _active_stroke_idx < _strokes.size():
		var st: Dictionary = _strokes[_active_stroke_idx]
		st["frozen"] = true
		if bool(st.get("dirty", false)):
			_flush_chunk_mesh(st)
	_active_stroke_idx = -1


func handle_unhandled_input(event: InputEvent, can_draw_here: bool, photo_active: bool) -> bool:
	# Strictly yield [G]/[X] when Photo Mode is active so [X] keeps DoF control untouched!
	if photo_active or not can_draw_here:
		return false
	if event is InputEventKey and event.pressed and not event.echo:
		var key := event as InputEventKey
		if key.keycode == KEY_G or key.physical_keycode == KEY_G:
			cycle_mode(true)
			return true
		if key.keycode == KEY_X or key.physical_keycode == KEY_X:
			clear_all(true)
			return true
	return false


func update_draw(active: bool, on_ice_grounded: bool, world_pos: Vector3) -> void:
	if not active or not on_ice_grounded or draw_mode == DrawMode.OFF:
		break_stroke()
		return

	var pt := Vector2(world_pos.x, world_pos.z)
	if _active_stroke_idx < 0:
		var h0 := _sample_height_cached(pt)
		_start_chunk(pt, h0, pt, h0, 0.0, false)
		return

	var st: Dictionary = _strokes[_active_stroke_idx]
	var pts: Array = st["points"]
	var last_pt: Vector2 = pts[pts.size() - 1]
	if pt.distance_to(last_pt) < MIN_POINT_DIST:
		return

	var t0_us := Time.get_ticks_usec()
	var h_new := _sample_height_cached(pt)

	if pts.size() >= MAX_CTRL_PER_CHUNK:
		# Seamless chunk handoff: seal old chunk using `pt` for exact boundary miter normal,
		# then seed new chunk with previous control point so spline tangent matches 100%.
		var prev_pt: Vector2 = pts[pts.size() - 2]
		var hs: PackedFloat32Array = st["heights"]
		var prev_h: float = hs[hs.size() - 2]
		var last_h: float = hs[hs.size() - 1]
		var handoff_arc := float(st["last_arc_len"]) + last_pt.distance_to(pt) * 0.0
		st["tail_out_pt"] = pt
		st["has_tail_out"] = true
		_advance_finalized_segments(st)
		st["frozen"] = true
		st["dirty"] = true
		handoff_arc = _compute_chunk_end_arc(st)

		_start_chunk(last_pt, last_h, prev_pt, prev_h, handoff_arc, true)
		st = _strokes[_active_stroke_idx]
		pts = st["points"]

	pts.append(pt)
	var heights: PackedFloat32Array = st["heights"]
	heights.append(h_new)
	st["heights"] = heights
	_advance_finalized_segments(st)
	st["dirty"] = true

	var elapsed_us := Time.get_ticks_usec() - t0_us
	_last_step_us = elapsed_us
	if elapsed_us > _max_step_us:
		_max_step_us = elapsed_us


func _sample_height_cached(pt: Vector2) -> float:
	_height_queries_total += 1
	return IceSurface.surface_height_at(pt.x, pt.y, LAKE_BASE_Y) + HEIGHT_OFFSET


func _start_chunk(
	first_pt: Vector2,
	first_h: float,
	lead_in_pt: Vector2,
	lead_in_h: float,
	start_arc_len: float,
	has_lead_in: bool
) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "IceRibbon_%03d" % _strokes.size()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_begin = 0.0
	mi.visibility_range_end = 0.0
	mi.extra_cull_margin = 500.0
	mi.material_override = _mat_gold if draw_mode == DrawMode.WARM_GOLD else _mat_blue
	mi.mesh = ArrayMesh.new()
	_ribbon_root.add_child(mi)

	var pts: Array[Vector2] = []
	var heights := PackedFloat32Array()
	var start_seg := 0
	if has_lead_in:
		pts.append(lead_in_pt)
		heights.append(lead_in_h)
		start_seg = 1
	pts.append(first_pt)
	heights.append(first_h)

	_strokes.append({
		"mode": draw_mode,
		"color": COLOR_WARM_GOLD if draw_mode == DrawMode.WARM_GOLD else COLOR_ICE_BLUE,
		"points": pts,
		"heights": heights,
		"next_seg": start_seg,
		"dense_pts": [] as Array[Vector2],
		"dense_h": PackedFloat32Array(),
		"dense_arc": PackedFloat32Array(),
		"last_arc_len": start_arc_len,
		"frozen_dense_count": 0,
		"frozen_verts": PackedVector3Array(),
		"frozen_uvs": PackedVector2Array(),
		"frozen_cols": PackedColorArray(),
		"frozen_indices": PackedInt32Array(),
		"has_tail_out": false,
		"tail_out_pt": Vector2.ZERO,
		"mesh_inst": mi,
		"verts": 0,
		"dirty": false,
		"frozen": false,
	})
	_active_stroke_idx = _strokes.size() - 1


func _advance_finalized_segments(st: Dictionary) -> void:
	var ctrl: Array = st["points"]
	var hs: PackedFloat32Array = st["heights"]
	var n := ctrl.size()
	if n < 3:
		return

	var d_pts: Array = st["dense_pts"]
	var d_h: PackedFloat32Array = st["dense_h"]
	var d_arc: PackedFloat32Array = st["dense_arc"]
	var next_seg := int(st["next_seg"])
	var max_final_seg := n - 3 if not bool(st["has_tail_out"]) else n - 2
	var arc := float(st["last_arc_len"])

	while next_seg <= max_final_seg:
		var p0: Vector2 = ctrl[maxi(next_seg - 1, 0)]
		var p1: Vector2 = ctrl[next_seg]
		var p2: Vector2 = ctrl[next_seg + 1]
		var p3: Vector2 = ctrl[next_seg + 2] if (next_seg + 2 < n) else (st["tail_out_pt"] as Vector2)
		var h1: float = hs[next_seg]
		var h2: float = hs[next_seg + 1]
		for s in range(SUB_STEPS):
			var t := float(s) / float(SUB_STEPS)
			var sample_pt := _catmull_rom_pt(p0, p1, p2, p3, t)
			var sample_h := lerpf(h1, h2, t)
			if not d_pts.is_empty():
				arc += sample_pt.distance_to(d_pts[d_pts.size() - 1] as Vector2)
			d_pts.append(sample_pt)
			d_h.append(sample_h)
			d_arc.append(arc)
		next_seg += 1

	st["next_seg"] = next_seg
	st["dense_pts"] = d_pts
	st["dense_h"] = d_h
	st["dense_arc"] = d_arc
	st["last_arc_len"] = arc

	# Permanently commit dense vertices whose prev/next neighbors are immutable (O(1) append)
	var frozen_cnt := int(st["frozen_dense_count"])
	var can_freeze_to := maxi(0, d_pts.size() - 1)
	if can_freeze_to <= frozen_cnt:
		return

	var col: Color = st["color"]
	var f_verts: PackedVector3Array = st["frozen_verts"]
	var f_uvs: PackedVector2Array = st["frozen_uvs"]
	var f_cols: PackedColorArray = st["frozen_cols"]
	var f_idx: PackedInt32Array = st["frozen_indices"]

	for j in range(frozen_cnt, can_freeze_to):
		var prev_p: Vector2 = d_pts[maxi(j - 1, 0)]
		var p: Vector2 = d_pts[j]
		var next_p: Vector2 = d_pts[j + 1]
		_append_ribbon_pair(f_verts, f_uvs, f_cols, f_idx, prev_p, p, next_p, d_h[j], d_arc[j], col, j == 0)

	st["frozen_dense_count"] = can_freeze_to
	st["frozen_verts"] = f_verts
	st["frozen_uvs"] = f_uvs
	st["frozen_cols"] = f_cols
	st["frozen_indices"] = f_idx


func _compute_chunk_end_arc(st: Dictionary) -> float:
	var ctrl: Array = st["points"]
	var d_pts: Array = st["dense_pts"]
	var arc := float(st["last_arc_len"])
	if ctrl.is_empty():
		return arc
	var last_p: Vector2 = ctrl[ctrl.size() - 1]
	if not d_pts.is_empty():
		arc += last_p.distance_to(d_pts[d_pts.size() - 1] as Vector2)
	return arc


func _flush_chunk_mesh(st: Dictionary) -> void:
	st["dirty"] = false
	var ctrl: Array = st["points"]
	var hs: PackedFloat32Array = st["heights"]
	var n := ctrl.size()
	if n < 2:
		return

	var col: Color = st["color"]
	var verts: PackedVector3Array = (st["frozen_verts"] as PackedVector3Array).duplicate()
	var uvs: PackedVector2Array = (st["frozen_uvs"] as PackedVector2Array).duplicate()
	var cols: PackedColorArray = (st["frozen_cols"] as PackedColorArray).duplicate()
	var indices: PackedInt32Array = (st["frozen_indices"] as PackedInt32Array).duplicate()

	var d_pts: Array = st["dense_pts"]
	var d_h: PackedFloat32Array = st["dense_h"]
	var d_arc: PackedFloat32Array = st["dense_arc"]
	var frozen_cnt := int(st["frozen_dense_count"])

	# Build only the tiny live tail (typically 1-2 segments = 5-9 points, O(1))
	var tail_pts: Array[Vector2] = []
	var tail_h := PackedFloat32Array()
	var tail_arc := PackedFloat32Array()
	var prev_anchor: Vector2 = d_pts[frozen_cnt - 1] if frozen_cnt > 0 else (ctrl[0] as Vector2)
	var arc := float(d_arc[frozen_cnt - 1]) if frozen_cnt > 0 else float(st["last_arc_len"])

	for j in range(frozen_cnt, d_pts.size()):
		var tp: Vector2 = d_pts[j]
		if not tail_pts.is_empty():
			arc = float(d_arc[j])
		else:
			arc = float(d_arc[j])
		tail_pts.append(tp)
		tail_h.append(d_h[j])
		tail_arc.append(arc)

	var next_seg := int(st["next_seg"])
	while next_seg < n - 1:
		var p0: Vector2 = ctrl[maxi(next_seg - 1, 0)]
		var p1: Vector2 = ctrl[next_seg]
		var p2: Vector2 = ctrl[next_seg + 1]
		var p3: Vector2 = ctrl[next_seg + 2] if (next_seg + 2 < n) else (st["tail_out_pt"] as Vector2 if bool(st["has_tail_out"]) else p2)
		var h1: float = hs[next_seg]
		var h2: float = hs[next_seg + 1]
		for s in range(SUB_STEPS):
			var t := float(s) / float(SUB_STEPS)
			var sample_pt := _catmull_rom_pt(p0, p1, p2, p3, t)
			var sample_h := lerpf(h1, h2, t)
			var ref_p := tail_pts[tail_pts.size() - 1] if not tail_pts.is_empty() else prev_anchor
			if not tail_pts.is_empty() or frozen_cnt > 0:
				arc += sample_pt.distance_to(ref_p)
			tail_pts.append(sample_pt)
			tail_h.append(sample_h)
			tail_arc.append(arc)
		next_seg += 1

	var end_pt: Vector2 = ctrl[n - 1]
	var end_h: float = hs[n - 1]
	var ref_end := tail_pts[tail_pts.size() - 1] if not tail_pts.is_empty() else prev_anchor
	arc += end_pt.distance_to(ref_end)
	tail_pts.append(end_pt)
	tail_h.append(end_h)
	tail_arc.append(arc)

	var has_tail_out := bool(st["has_tail_out"])
	var tail_out_pt: Vector2 = st["tail_out_pt"]
	for k in range(tail_pts.size()):
		var prev_p := prev_anchor if (k == 0 and frozen_cnt > 0) else tail_pts[maxi(k - 1, 0)]
		var cur_p := tail_pts[k]
		var next_p := tail_pts[k + 1] if (k < tail_pts.size() - 1) else (tail_out_pt if has_tail_out else cur_p)
		var is_first_pair := (frozen_cnt == 0 and k == 0)
		_append_ribbon_pair(verts, uvs, cols, indices, prev_p, cur_p, next_p, tail_h[k], tail_arc[k], col, is_first_pair)

	if verts.size() < 4 or indices.is_empty():
		return

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = indices

	var mi := st["mesh_inst"] as MeshInstance3D
	if mi != null and is_instance_valid(mi):
		var am := mi.mesh as ArrayMesh
		if am == null:
			am = ArrayMesh.new()
			mi.mesh = am
		else:
			am.clear_surfaces()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	st["verts"] = verts.size()


func _append_ribbon_pair(
	verts: PackedVector3Array,
	uvs: PackedVector2Array,
	cols: PackedColorArray,
	indices: PackedInt32Array,
	prev_p: Vector2,
	p: Vector2,
	next_p: Vector2,
	y_center: float,
	arc_m: float,
	col: Color,
	is_first: bool
) -> void:
	var has_prev := p.distance_squared_to(prev_p) > 1e-8
	var has_next := next_p.distance_squared_to(p) > 1e-8
	var d0 := (p - prev_p).normalized() if has_prev else ((next_p - p).normalized() if has_next else Vector2(0.0, -1.0))
	var d1 := (next_p - p).normalized() if has_next else d0
	var tan2 := d0 + d1
	tan2 = tan2.normalized() if tan2.length_squared() > 1e-6 else d0
	var right2 := Vector2(-tan2.y, tan2.x)

	var seg_r := Vector2(-d0.y, d0.x)
	var dot_m := maxf(absf(right2.dot(seg_r)), 0.69)
	var half_w := RIBBON_HALF_WIDTH * clampf(1.0 / dot_m, 0.75, 1.42)

	var pl := p - right2 * half_w
	var pr := p + right2 * half_w
	var pair_base := verts.size()
	verts.append(Vector3(pl.x, y_center, pl.y))
	verts.append(Vector3(pr.x, y_center, pr.y))
	uvs.append(Vector2(0.0, arc_m))
	uvs.append(Vector2(1.0, arc_m))
	cols.append(col)
	cols.append(col)

	if not is_first and pair_base >= 2:
		var b := pair_base - 2
		indices.append(b)
		indices.append(b + 2)
		indices.append(b + 1)
		indices.append(b + 1)
		indices.append(b + 2)
		indices.append(b + 3)


func _catmull_rom_pt(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * (
		(2.0 * p1)
		+ (-p0 + p2) * t
		+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
		+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
	)


func get_draw_mode() -> int:
	return draw_mode


func get_draw_mode_name() -> String:
	match draw_mode:
		DrawMode.ICE_BLUE:
			return "ice_blue"
		DrawMode.WARM_GOLD:
			return "warm_gold"
		_:
			return "off"


func get_stroke_count() -> int:
	var c := 0
	for s in _strokes:
		if int(s.get("verts", 0)) > 0:
			c += 1
	return c


func get_total_vertex_count() -> int:
	var c := 0
	for s in _strokes:
		c += int(s.get("verts", 0))
	return c


func get_perf_stats() -> Dictionary:
	var frozen_cnt := 0
	for s in _strokes:
		if bool(s.get("frozen", false)):
			frozen_cnt += 1
	return {
		"last_step_us": _last_step_us,
		"max_step_us": _max_step_us,
		"height_queries": _height_queries_total,
		"chunks": _strokes.size(),
		"frozen_chunks": frozen_cnt,
		"verts": get_total_vertex_count(),
	}
