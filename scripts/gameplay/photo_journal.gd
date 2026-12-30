class_name PhotoJournal
extends CanvasLayer
## 初雪摄影手账 (J 键) (V2.3).
## Tracks 6 signature Summer Palace snow postcard spots, listens to PhotoModeController's
## `photo_captured(abs_path, cam_pos, cam_forward, time_label, weather_label)`,
## shows a frosted toast on collection, persists to `user://yiheyuan_journal.json`,
## and displays a 2x3 frosted postcard album + large lightbox preview on J.

signal journal_toggled(is_open: bool)
signal postcard_unlocked(spot_id: String, title: String, unlocked_count: int, total_count: int)

var journal_path := "user://yiheyuan_journal.json"

const SPOTS: Array[Dictionary] = [
	{
		"id": "corridor_dusk",
		"title": "长廊暮雪",
		"hint": "立于彩绘长廊之内，远眺雪廊延伸",
		"vantage": Vector3(0.0, 1.65, -24.0),
		"subject": Vector3(0.0, 1.8, -42.0),
	},
	{
		"id": "lakeside_willow",
		"title": "柳岸踏雪",
		"hint": "漫步昆明湖岸雪道，取景垂柳残雪",
		"vantage": Vector3(6.8, 1.65, -28.0),
		"subject": Vector3(9.5, 2.4, -34.0),
	},
	{
		"id": "night_foxiangge",
		"title": "雪夜佛香阁",
		"hint": "雪夜亮灯时望向万寿山与佛香阁金辉",
		"vantage": Vector3(11.0, 2.0, -56.0),
		"subject": Vector3(185.0, 22.0, -320.0),
	},
	{
		"id": "marble_boat",
		"title": "清晏冰舫",
		"hint": "登西侧观舫石矶，摄冰封清晏舫全景",
		"vantage": Vector3(-16.0, 1.65, -63.0),
		"subject": Vector3(-22.0, 3.0, -76.5),
	},
	{
		"id": "bridge_lions",
		"title": "十七孔桥狮影",
		"hint": "南行至十七孔桥引桥，拍摄望柱石狮",
		"vantage": Vector3(6.5, 1.65, 15.0),
		"subject": Vector3(9.5, 1.8, 25.0),
	},
	{
		"id": "snowman_first",
		"title": "雪人初成",
		"hint": "在湖岸堆起冬日雪人，留念初雪之约",
		"vantage": Vector3(5.6, 1.5, -44.0),
		"subject": Vector3(7.2, 0.85, -44.0),
	},
]

@export var photo_mode_path: NodePath
@export var walker_path: NodePath

var _photo_mode: Node
var _walker: Node
var _history: Array = []
var _echo := preload("res://scripts/gameplay/winter_memory.gd").new()
var _entries: Dictionary = {} # spot_id -> {image_path, time_label, weather_label, captured_at}
var _tex_cache: Dictionary = {} # image_path -> ImageTexture

var _sys_font: SystemFont
var _is_open: bool = false
var _modal_root: Control
var _header_title: Label
var _card_widgets: Dictionary = {} # spot_id -> {thumb, status_lbl, btn}
var _lightbox_root: Control
var _lightbox_tex: TextureRect
var _lightbox_title: Label
var _lightbox_meta: Label

var _toast_panel: PanelContainer
var _toast_label: Label
var _toast_tween: Tween
var _was_mouse_captured: bool = false


func _ready() -> void:
	add_to_group("photo_journal")
	_echo.name = "WinterMemory"
	add_child(_echo)
	_echo.clear()
	_build_ui()
	_load_journal()
	_refresh_album_cards()
	call_deferred("_auto_wire")


func bind_systems(photo_mode: Node, walker: Node = null) -> void:
	if photo_mode != null:
		_photo_mode = photo_mode
		if _photo_mode.has_signal("photo_captured") and not _photo_mode.is_connected("photo_captured", _on_photo_captured):
			_photo_mode.connect("photo_captured", _on_photo_captured)
		if _photo_mode.has_signal("photo_mode_changed") and not _photo_mode.is_connected("photo_mode_changed", _on_photo_mode_changed):
			_photo_mode.connect("photo_mode_changed", _on_photo_mode_changed)
	if walker != null:
		_walker = walker


func is_open() -> bool:
	return _is_open


func get_unlocked_count() -> int:
	return _entries.size()


func get_total_count() -> int:
	return SPOTS.size()


func get_entries() -> Dictionary:
	return _entries.duplicate(true)


func toggle_journal() -> void:
	set_open(not _is_open)


func set_open(open_state: bool) -> void:
	if _is_open == open_state:
		return
	_is_open = open_state

	if _is_open:
		_was_mouse_captured = (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_set_walker_movement(false)
		_refresh_album_cards()
		_close_lightbox()
		_modal_root.visible = true
	else:
		_close_lightbox()
		_modal_root.visible = false
		var bench := get_tree().get_first_node_in_group("bench_sit")
		var seated := bench != null and bench.has_method("is_seated") and bool(bench.call("is_seated"))
		var photo_active := _photo_mode != null and "is_active" in _photo_mode and bool(_photo_mode.get("is_active"))
		if not seated and not photo_active:
			_set_walker_movement(true)
		if _was_mouse_captured and not photo_active:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	journal_toggled.emit(_is_open)


func record_photo(
	abs_path: String,
	cam_pos: Vector3,
	cam_forward: Vector3,
	time_label: String,
	weather_label: String
) -> String:
	var spot := _match_best_spot(cam_pos, cam_forward, time_label, weather_label)
	var spot_id := String(spot["id"])
	var title := String(spot["title"])

	var dt := Time.get_datetime_dict_from_system()
	var stamp := "%04d-%02d-%02d %02d:%02d" % [
		int(dt["year"]), int(dt["month"]), int(dt["day"]),
		int(dt["hour"]), int(dt["minute"])
	]

	_entries[spot_id] = {
		"title": title,
		"image_path": abs_path,
		"time_label": time_label,
		"weather_label": weather_label,
		"captured_at": stamp,
	}
	var snapshot: Dictionary = _entries[spot_id].duplicate()
	snapshot["spot"] = spot_id
	if _walker is WalkerController and _walker.motion:
		snapshot["pose"] = _walker.motion.last_pose
	_history.append(snapshot)
	if _history.size() > 48:
		_history.pop_front()
	_tex_cache.erase(abs_path)
	_save_journal()
	_refresh_album_cards()

	var count := _entries.size()
	_show_toast("已收录至初雪手账：%s (%d/%d)" % [title, count, SPOTS.size()])
	postcard_unlocked.emit(spot_id, title, count, SPOTS.size())
	return spot_id


func clear_journal(persist: bool = true) -> void:
	_entries.clear()
	_history.clear()
	_echo.clear()
	_tex_cache.clear()
	if persist:
		_save_journal()
	_refresh_album_cards()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var kc := (event as InputEventKey).keycode
		if kc == KEY_G and not _is_open and _walker:
			var photo_active := _photo_mode != null and "is_active" in _photo_mode and bool(_photo_mode.get("is_active"))
			var skate_node := _walker.get_node_or_null("SkateStateModule")
			if not photo_active and skate_node != null and skate_node.has_method("is_on_ice_for_ribbon") and bool(skate_node.call("is_on_ice_for_ribbon")):
				return
			if not _echo.remember(_walker, _history):
				_show_toast("昨日之我 · 先拍下自己，再移开一两步，按 G 重逢")
			get_viewport().set_input_as_handled()
		elif kc == KEY_J:
			var photo_active := _photo_mode != null and "is_active" in _photo_mode and bool(_photo_mode.get("is_active"))
			if not photo_active:
				toggle_journal()
				get_viewport().set_input_as_handled()
		elif kc == KEY_ESCAPE and _is_open:
			if _lightbox_root != null and _lightbox_root.visible:
				_close_lightbox()
			else:
				set_open(false)
			get_viewport().set_input_as_handled()


func _on_photo_captured(
	abs_path: String,
	cam_pos: Vector3,
	cam_forward: Vector3,
	time_label: String,
	weather_label: String
) -> void:
	record_photo(abs_path, cam_pos, cam_forward, time_label, weather_label)


func _on_photo_mode_changed(active: bool) -> void:
	if active:
		if _is_open:
			set_open(false)
		if _toast_panel != null:
			_toast_panel.visible = false


func _match_best_spot(
	cam_pos: Vector3,
	cam_forward: Vector3,
	time_label: String,
	weather_label: String
) -> Dictionary:
	var fwd := cam_forward.normalized() if cam_forward.length_squared() > 0.001 else Vector3.FORWARD
	var snowman_stage := 0
	var snowman := get_tree().get_first_node_in_group("snowman_builder")
	if snowman != null and snowman.has_method("get_stage"):
		snowman_stage = int(snowman.call("get_stage"))

	var best_spot: Dictionary = SPOTS[0]
	var best_score := -INF

	for spot in SPOTS:
		var sid := String(spot["id"])
		var vantage: Vector3 = spot["vantage"]
		var subject: Vector3 = spot["subject"]

		var d_vantage := cam_pos.distance_to(vantage)
		var d_subject := cam_pos.distance_to(subject)
		var to_subj := (subject - cam_pos)
		var align := fwd.dot(to_subj.normalized()) if to_subj.length_squared() > 0.01 else 0.0

		var score := maxf(0.0, 22.0 - d_vantage * 0.45) + maxf(0.0, align) * 16.0

		match sid:
			"corridor_dusk":
				if absf(cam_pos.x) <= 2.8 and cam_pos.z >= -58.0 and cam_pos.z <= 6.0:
					score += 24.0
				if time_label.begins_with("16:"):
					score += 6.0
			"lakeside_willow":
				if cam_pos.x >= 2.2 and cam_pos.x <= 16.0 and cam_pos.z >= -54.0 and cam_pos.z <= -8.0:
					score += 18.0
				if d_subject < 20.0 and align > 0.45:
					score += 14.0
			"night_foxiangge":
				if align > 0.68:
					score += 24.0
				if time_label.begins_with("19:") or weather_label.contains("雪夜"):
					score += 26.0
			"marble_boat":
				if cam_pos.x <= -3.5 and cam_pos.z <= -48.0:
					score += 28.0
				if d_subject < 32.0 and align > 0.45:
					score += 20.0
			"bridge_lions":
				if cam_pos.z >= 2.5:
					score += 32.0
				if d_subject < 35.0 and align > 0.40:
					score += 16.0
			"snowman_first":
				if d_subject <= 8.5 and align > 0.38:
					score += 26.0 + (16.0 if snowman_stage >= 1 else -10.0)
				elif snowman_stage == 0:
					score -= 18.0

		if score > best_score:
			best_score = score
			best_spot = spot

	return best_spot


func _auto_wire() -> void:
	if _photo_mode == null:
		if not photo_mode_path.is_empty():
			_photo_mode = get_node_or_null(photo_mode_path)
		if _photo_mode == null:
			_photo_mode = get_tree().get_first_node_in_group("photo_mode")
	if _walker == null:
		if not walker_path.is_empty():
			_walker = get_node_or_null(walker_path)
		if _walker == null:
			_walker = get_tree().get_first_node_in_group("player_walker")
	bind_systems(_photo_mode, _walker)


func _set_walker_movement(enabled: bool) -> void:
	if _walker == null:
		_walker = get_tree().get_first_node_in_group("player_walker")
	if _walker != null and _walker.has_method("set_movement_enabled"):
		_walker.call("set_movement_enabled", enabled)


func _show_toast(msg: String) -> void:
	if _toast_panel == null or _toast_label == null:
		return
	var photo_active := _photo_mode != null and "is_active" in _photo_mode and bool(_photo_mode.get("is_active"))
	if photo_active:
		return
	_toast_label.text = msg
	_toast_panel.visible = true
	_toast_panel.modulate.a = 0.0
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_toast_tween.tween_property(_toast_panel, "modulate:a", 1.0, 0.25)
	_toast_tween.tween_interval(3.0)
	_toast_tween.tween_property(_toast_panel, "modulate:a", 0.0, 0.45)
	_toast_tween.tween_callback(func() -> void:
		if _toast_panel != null:
			_toast_panel.visible = false
	)


func _load_thumbnail_texture(path: String) -> Texture2D:
	if path.is_empty():
		return null
	if _tex_cache.has(path):
		return _tex_cache[path] as Texture2D
	var abs_p := ProjectSettings.globalize_path(path) if path.begins_with("res://") else path
	if not FileAccess.file_exists(abs_p):
		return null
	var img := Image.load_from_file(abs_p)
	if img == null or img.is_empty():
		return null
	var tex := ImageTexture.create_from_image(img)
	_tex_cache[path] = tex
	return tex


func _refresh_album_cards() -> void:
	if _header_title != null:
		_header_title.text = "初雪摄影手账  ·  颐和园 (%d/%d)" % [_entries.size(), SPOTS.size()]

	for spot in SPOTS:
		var sid := String(spot["id"])
		if not _card_widgets.has(sid):
			continue
		var w: Dictionary = _card_widgets[sid]
		var thumb := w["thumb"] as TextureRect
		var status_lbl := w["status_lbl"] as Label
		var btn := w["btn"] as Button
		var badge := w["badge"] as Label

		if _entries.has(sid):
			var entry: Dictionary = _entries[sid]
			var tex := _load_thumbnail_texture(String(entry.get("image_path", "")))
			thumb.texture = tex
			thumb.modulate = Color(1.0, 1.0, 1.0, 1.0)
			badge.text = "已收录"
			badge.add_theme_color_override("font_color", Color(0.95, 0.85, 0.62, 0.96))
			status_lbl.text = "%s %s  ·  点击放大" % [
				String(entry.get("time_label", "")),
				String(entry.get("weather_label", ""))
			]
			btn.disabled = false
		else:
			thumb.texture = null
			thumb.modulate = Color(0.14, 0.17, 0.23, 0.85)
			badge.text = "未收录"
			badge.add_theme_color_override("font_color", Color(0.68, 0.74, 0.82, 0.65))
			status_lbl.text = String(spot["hint"])
			btn.disabled = true


func _open_lightbox(spot_id: String) -> void:
	if not _entries.has(spot_id) or _lightbox_root == null:
		return
	var entry: Dictionary = _entries[spot_id]
	var tex := _load_thumbnail_texture(String(entry.get("image_path", "")))
	_lightbox_tex.texture = tex
	_lightbox_title.text = String(entry.get("title", spot_id))
	_lightbox_meta.text = "%s %s  ·  摄于 %s" % [
		String(entry.get("time_label", "")),
		String(entry.get("weather_label", "")),
		String(entry.get("captured_at", ""))
	]
	_lightbox_root.visible = true


func _close_lightbox() -> void:
	if _lightbox_root != null:
		_lightbox_root.visible = false


func _make_frosted_box(bg: Color, border_a: float, radius: int, pad_x: int, pad_y: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = Color(1.0, 1.0, 1.0, border_a)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	return sb


func _build_ui() -> void:
	layer = 15
	_sys_font = SystemFont.new()
	_sys_font.font_names = PackedStringArray(["Microsoft YaHei", "PingFang SC", "Noto Sans CJK SC", "SimHei"])
	_sys_font.antialiasing = TextServer.FONT_ANTIALIASING_LCD

	# 1. Frosted Toast at Top Center
	_toast_panel = PanelContainer.new()
	_toast_panel.name = "JournalToast"
	_toast_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast_panel.offset_top = 20.0
	_toast_panel.offset_bottom = 20.0
	_toast_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.add_theme_stylebox_override("panel", _make_frosted_box(Color(0.055, 0.075, 0.11, 0.72), 0.22, 16, 16, 7))
	_toast_panel.visible = false
	add_child(_toast_panel)

	_toast_label = Label.new()
	_toast_label.add_theme_font_override("font", _sys_font)
	_toast_label.add_theme_font_size_override("font_size", 13)
	_toast_label.add_theme_color_override("font_color", Color(0.97, 0.93, 0.80, 0.98))
	_toast_panel.add_child(_toast_label)

	# 2. Modal Album Overlay (hidden by default)
	_modal_root = Control.new()
	_modal_root.name = "JournalModal"
	_modal_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_root.visible = false
	add_child(_modal_root)

	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.02, 0.03, 0.05, 0.62)
	_modal_root.add_child(backdrop)

	var center_box := PanelContainer.new()
	center_box.name = "AlbumPanel"
	center_box.set_anchors_preset(Control.PRESET_CENTER)
	center_box.custom_minimum_size = Vector2(880, 540)
	center_box.offset_left = -440.0
	center_box.offset_right = 440.0
	center_box.offset_top = -270.0
	center_box.offset_bottom = 270.0
	var main_sb := _make_frosted_box(Color(0.06, 0.08, 0.12, 0.84), 0.18, 14, 24, 20)
	main_sb.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
	main_sb.shadow_size = 16
	center_box.add_theme_stylebox_override("panel", main_sb)
	_modal_root.add_child(center_box)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	center_box.add_child(vbox)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	vbox.add_child(header)

	_header_title = Label.new()
	_header_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header_title.add_theme_font_override("font", _sys_font)
	_header_title.add_theme_font_size_override("font_size", 18)
	_header_title.add_theme_color_override("font_color", Color(0.96, 0.97, 0.99, 0.96))
	header.add_child(_header_title)

	var close_btn := Button.new()
	close_btn.name = "CloseJournalButton"
	close_btn.text = "关闭 (J / Esc)"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.add_theme_font_override("font", _sys_font)
	close_btn.add_theme_font_size_override("font_size", 12)
	close_btn.add_theme_stylebox_override("normal", _make_frosted_box(Color(1, 1, 1, 0.08), 0.18, 6, 12, 5))
	close_btn.add_theme_stylebox_override("hover", _make_frosted_box(Color(1, 1, 1, 0.16), 0.30, 6, 12, 5))
	close_btn.pressed.connect(func() -> void: set_open(false))
	header.add_child(close_btn)

	# 2x3 Grid of Postcards
	var grid := GridContainer.new()
	grid.name = "PostcardGrid"
	grid.columns = 3
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	vbox.add_child(grid)

	for spot in SPOTS:
		var sid := String(spot["id"])
		var title := String(spot["title"])

		var card_panel := PanelContainer.new()
		card_panel.name = "Card_" + sid
		card_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		card_panel.add_theme_stylebox_override("panel", _make_frosted_box(Color(0.09, 0.115, 0.165, 0.72), 0.15, 9, 10, 10))
		grid.add_child(card_panel)

		var card_btn := Button.new()
		card_btn.name = "CardButton_" + sid
		card_btn.focus_mode = Control.FOCUS_NONE
		card_btn.flat = true
		card_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		card_btn.set_anchors_preset(Control.PRESET_FULL_RECT)
		card_btn.pressed.connect(func() -> void: _open_lightbox(sid))
		card_panel.add_child(card_btn)

		var card_vbox := VBoxContainer.new()
		card_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card_vbox.add_theme_constant_override("separation", 6)
		card_panel.add_child(card_vbox)

		var thumb_bg := Panel.new()
		thumb_bg.size_flags_vertical = Control.SIZE_EXPAND_FILL
		thumb_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		thumb_bg.add_theme_stylebox_override("panel", _make_frosted_box(Color(0.04, 0.055, 0.085, 0.90), 0.08, 6, 0, 0))
		card_vbox.add_child(thumb_bg)

		var thumb := TextureRect.new()
		thumb.set_anchors_preset(Control.PRESET_FULL_RECT)
		thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		thumb_bg.add_child(thumb)

		var title_row := HBoxContainer.new()
		title_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card_vbox.add_child(title_row)

		var title_lbl := Label.new()
		title_lbl.text = title
		title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title_lbl.add_theme_font_override("font", _sys_font)
		title_lbl.add_theme_font_size_override("font_size", 14)
		title_lbl.add_theme_color_override("font_color", Color(0.95, 0.96, 0.98, 0.95))
		title_row.add_child(title_lbl)

		var badge := Label.new()
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.add_theme_font_override("font", _sys_font)
		badge.add_theme_font_size_override("font_size", 11)
		title_row.add_child(badge)

		var status_lbl := Label.new()
		status_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		status_lbl.add_theme_font_override("font", _sys_font)
		status_lbl.add_theme_font_size_override("font_size", 11)
		status_lbl.add_theme_color_override("font_color", Color(0.76, 0.82, 0.90, 0.82))
		status_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		card_vbox.add_child(status_lbl)

		_card_widgets[sid] = {
			"thumb": thumb,
			"status_lbl": status_lbl,
			"btn": card_btn,
			"badge": badge,
		}

	# 3. Lightbox Large Preview Overlay
	_lightbox_root = Control.new()
	_lightbox_root.name = "LightboxOverlay"
	_lightbox_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_lightbox_root.visible = false
	_modal_root.add_child(_lightbox_root)

	var lb_bg := ColorRect.new()
	lb_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	lb_bg.color = Color(0.015, 0.02, 0.035, 0.85)
	_lightbox_root.add_child(lb_bg)

	var lb_panel := PanelContainer.new()
	lb_panel.set_anchors_preset(Control.PRESET_CENTER)
	lb_panel.custom_minimum_size = Vector2(960, 580)
	lb_panel.offset_left = -480.0
	lb_panel.offset_right = 480.0
	lb_panel.offset_top = -290.0
	lb_panel.offset_bottom = 290.0
	lb_panel.add_theme_stylebox_override("panel", _make_frosted_box(Color(0.06, 0.08, 0.12, 0.92), 0.22, 12, 18, 16))
	_lightbox_root.add_child(lb_panel)

	var lb_vbox := VBoxContainer.new()
	lb_vbox.add_theme_constant_override("separation", 10)
	lb_panel.add_child(lb_vbox)

	_lightbox_tex = TextureRect.new()
	_lightbox_tex.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_lightbox_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_lightbox_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	lb_vbox.add_child(_lightbox_tex)

	var lb_footer := HBoxContainer.new()
	lb_footer.add_theme_constant_override("separation", 12)
	lb_vbox.add_child(lb_footer)

	_lightbox_title = Label.new()
	_lightbox_title.add_theme_font_override("font", _sys_font)
	_lightbox_title.add_theme_font_size_override("font_size", 16)
	_lightbox_title.add_theme_color_override("font_color", Color(0.96, 0.94, 0.86, 0.96))
	lb_footer.add_child(_lightbox_title)

	_lightbox_meta = Label.new()
	_lightbox_meta.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lightbox_meta.add_theme_font_override("font", _sys_font)
	_lightbox_meta.add_theme_font_size_override("font_size", 12)
	_lightbox_meta.add_theme_color_override("font_color", Color(0.75, 0.81, 0.89, 0.85))
	lb_footer.add_child(_lightbox_meta)

	var back_btn := Button.new()
	back_btn.name = "LightboxBackButton"
	back_btn.text = "返回手账"
	back_btn.focus_mode = Control.FOCUS_NONE
	back_btn.add_theme_font_override("font", _sys_font)
	back_btn.add_theme_font_size_override("font_size", 12)
	back_btn.add_theme_stylebox_override("normal", _make_frosted_box(Color(1, 1, 1, 0.08), 0.18, 6, 12, 5))
	back_btn.add_theme_stylebox_override("hover", _make_frosted_box(Color(1, 1, 1, 0.18), 0.30, 6, 12, 5))
	back_btn.pressed.connect(_close_lightbox)
	lb_footer.add_child(back_btn)


func _load_journal() -> void:
	_entries.clear()
	_history.clear()
	if not FileAccess.file_exists(journal_path):
		return
	var raw := FileAccess.get_file_as_string(journal_path)
	var parsed: Variant = JSON.parse_string(raw)
	if parsed is Dictionary and parsed.has("entries") and parsed["entries"] is Dictionary:
		_entries = (parsed["entries"] as Dictionary).duplicate(true)
		if parsed.get("history") is Array:
			_history = parsed.history.slice(-48)
		else:
			_history = _entries.values().duplicate(true)


func _save_journal() -> void:
	var f := FileAccess.open(journal_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"entries": _entries, "history": _history}))
		f.close()
