class_name SnowTrailPainter
extends Node
## Texel-snapped Ping-Pong SubViewport snow groove & berm trail painter (M3).
## Follows the rider across a 36m x 36m, 1024x1024 RG buffer using exact integer texelFetch
## shifting so old grooves remain locked in world coordinates with zero resampling blur.
## Updates strictly on-demand (UPDATE_ONCE) when the board moves >= 4 cm on snow.

const STAMP_SHADER_PATH := "res://assets/shaders/snow_trail_stamp.gdshader"
const WORLD_SIZE := 36.0
const TEX_RES := 1024
const TEXEL_WORLD := WORLD_SIZE / float(TEX_RES) # 0.03515625 m/px
const MIN_STAMP_DIST := 0.055

var _stamp_shader: Shader
var _vps: Array[SubViewport] = []
var _rects: Array[ColorRect] = []
var _mats: Array[ShaderMaterial] = []
var _read_idx: int = 0

var _initialized: bool = false
var _snap_ix: int = 0
var _snap_iz: int = 0
var _has_prev_board: bool = false
var _prev_board_xz: Vector2 = Vector2.ZERO
var _has_pending: bool = false
var _pending_xz: Vector2 = Vector2.ZERO
var _pending_slip: float = 0.0
var _pending_edging: float = 0.0
var _pending_braking: bool = false
var _stamp_count: int = 0
var _pending_clear: bool = false


func _ready() -> void:
	name = "SnowTrailPainter"
	_setup_viewports()
	RenderingServer.global_shader_parameter_set("snow_trail_size", WORLD_SIZE)
	RenderingServer.global_shader_parameter_set("snow_trail_active", 0.0)


func _setup_viewports() -> void:
	if ResourceLoader.exists(STAMP_SHADER_PATH):
		_stamp_shader = load(STAMP_SHADER_PATH) as Shader
	for i in range(2):
		var vp := SubViewport.new()
		vp.name = "SnowTrailVP_%s" % ("A" if i == 0 else "B")
		vp.size = Vector2i(TEX_RES, TEX_RES)
		vp.transparent_bg = false
		vp.use_hdr_2d = false
		vp.disable_3d = true
		vp.render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED

		var rect := ColorRect.new()
		rect.name = "StampRect"
		rect.position = Vector2.ZERO
		rect.size = Vector2(TEX_RES, TEX_RES)
		rect.color = Color(0.0, 0.0, 0.0, 1.0)
		var mat := ShaderMaterial.new()
		if _stamp_shader != null:
			mat.shader = _stamp_shader
		mat.set_shader_parameter("shift_px", Vector2i.ZERO)
		mat.set_shader_parameter("has_stamp", 0.0)
		rect.material = mat
		vp.add_child(rect)
		add_child(vp)

		_vps.append(vp)
		_rects.append(rect)
		_mats.append(mat)

	# Prime blank base buffers once
	for i in range(2):
		_mats[i].set_shader_parameter("has_stamp", 0.0)
		_mats[i].set_shader_parameter("shift_px", Vector2i(TEX_RES * 2, TEX_RES * 2))
		_vps[i].render_target_update_mode = SubViewport.UPDATE_ONCE


func reset_stroke() -> void:
	_has_prev_board = false
	_has_pending = false
	_pending_slip = 0.0
	_pending_edging = 0.0
	_pending_braking = false


func clear_trails() -> void:
	_stamp_count = 0
	_has_prev_board = false
	_has_pending = false
	_pending_slip = 0.0
	_pending_edging = 0.0
	_pending_braking = false
	_pending_clear = true
	for i in range(2):
		_mats[i].set_shader_parameter("has_stamp", 0.0)
		_mats[i].set_shader_parameter("shift_px", Vector2i(TEX_RES * 2, TEX_RES * 2))
		_vps[i].render_target_update_mode = SubViewport.UPDATE_ONCE
	RenderingServer.global_shader_parameter_set("snow_trail_active", 0.0)


func update_skate_stamp(
	active: bool,
	grounded_on_snow: bool,
	world_pos: Vector3,
	lateral_slip: float,
	edging: float,
	braking: bool
) -> void:
	if _vps.size() < 2:
		return
	var cur_xz := Vector2(world_pos.x, world_pos.z)
	if not active or not grounded_on_snow:
		_has_prev_board = false
		_has_pending = false
		return

	if not _initialized or _pending_clear:
		_snap_ix = int(floor(cur_xz.x / TEXEL_WORLD))
		_snap_iz = int(floor(cur_xz.y / TEXEL_WORLD))
		_initialized = true
		_pending_clear = false
		_bind_globals()

	if not _has_prev_board:
		_prev_board_xz = cur_xz
		_has_prev_board = true
		_has_pending = false
		return

	if cur_xz.distance_to(_prev_board_xz) < MIN_STAMP_DIST:
		return

	if not _has_pending or absf(lateral_slip) > absf(_pending_slip):
		_pending_slip = lateral_slip
	_pending_edging = maxf(_pending_edging, edging)
	_pending_braking = _pending_braking or braking
	_pending_xz = cur_xz
	_has_pending = true


func _process(_delta: float) -> void:
	if not _has_pending or _vps.size() < 2:
		return
	_has_pending = false
	var cur_xz := _pending_xz
	var lateral_slip := _pending_slip
	var edging := _pending_edging
	var braking := _pending_braking
	_pending_slip = 0.0
	_pending_edging = 0.0
	_pending_braking = false

	if not _has_prev_board or cur_xz.distance_to(_prev_board_xz) < MIN_STAMP_DIST:
		return

	var new_ix := int(floor(cur_xz.x / TEXEL_WORLD))
	var new_iz := int(floor(cur_xz.y / TEXEL_WORLD))
	var shift_px := Vector2i(new_ix - _snap_ix, new_iz - _snap_iz)
	_snap_ix = new_ix
	_snap_iz = new_iz
	var origin := Vector2(_snap_ix, _snap_iz) * TEXEL_WORLD

	var uv0 := (_prev_board_xz - origin) / WORLD_SIZE + Vector2(0.5, 0.5)
	var uv1 := (cur_xz - origin) / WORLD_SIZE + Vector2(0.5, 0.5)

	var write_idx := 1 - _read_idx
	var mat := _mats[write_idx]
	mat.set_shader_parameter("prev_tex", _vps[_read_idx].get_texture())
	mat.set_shader_parameter("shift_px", shift_px)
	mat.set_shader_parameter("has_stamp", 1.0)
	mat.set_shader_parameter("stamp_p0", uv0)
	mat.set_shader_parameter("stamp_p1", uv1)

	var extra_w := clampf(absf(lateral_slip) * 0.045 + (0.10 if braking else 0.0), 0.0, 0.14)
	var half_w_uv := (0.145 + extra_w * 0.5) / WORLD_SIZE
	var berm_w_uv := (0.17 + extra_w * 0.65) / WORLD_SIZE
	var depth := clampf(0.76 + edging * 0.18 + (0.18 if braking else 0.0), 0.55, 1.0)
	var slip_bias := clampf(lateral_slip * 0.35, -0.35, 0.35)
	mat.set_shader_parameter("board_half_w_uv", half_w_uv)
	mat.set_shader_parameter("berm_w_uv", berm_w_uv)
	mat.set_shader_parameter("groove_depth", depth)
	mat.set_shader_parameter("berm_gain_l", clampf(0.68 + maxf(-slip_bias, 0.0) + (0.25 if braking else 0.0), 0.35, 1.0))
	mat.set_shader_parameter("berm_gain_r", clampf(0.68 + maxf(slip_bias, 0.0) + (0.25 if braking else 0.0), 0.35, 1.0))

	_vps[write_idx].render_target_update_mode = SubViewport.UPDATE_ONCE
	_read_idx = write_idx
	_prev_board_xz = cur_xz
	_stamp_count += 1
	_bind_globals()


func _bind_globals() -> void:
	if _vps.is_empty():
		return
	var origin := get_snapped_origin()
	RenderingServer.global_shader_parameter_set("snow_trail_tex", _vps[_read_idx].get_texture())
	RenderingServer.global_shader_parameter_set("snow_trail_origin", origin)
	RenderingServer.global_shader_parameter_set("snow_trail_size", WORLD_SIZE)
	RenderingServer.global_shader_parameter_set("snow_trail_active", 1.0 if _initialized else 0.0)


func get_snapped_origin() -> Vector2:
	return Vector2(_snap_ix, _snap_iz) * TEXEL_WORLD


func get_texel_world() -> float:
	return TEXEL_WORLD


func get_stamp_count() -> int:
	return _stamp_count


func get_active_texture() -> Texture2D:
	if _vps.is_empty():
		return null
	return _vps[_read_idx].get_texture()


func get_world_uv(world_x: float, world_z: float) -> Vector2:
	return (Vector2(world_x, world_z) - get_snapped_origin()) / WORLD_SIZE + Vector2(0.5, 0.5)
