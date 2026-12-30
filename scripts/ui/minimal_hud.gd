class_name MinimalHUD
extends CanvasLayer
## Minimalist frosted-glass HUD for Yiheyuan Snow (V1), strictly matching
## docs/refs/05.jpeg aesthetic:
##  - Top-left frosted capsule:    颐和园 · 昆明湖畔 | 16:25 暮雪
##  - Bottom-left music player:    scenes/ui/music_player.tscn
##  - Bottom-center walk prompt:   [ W ] 踏雪前行 (fades out after 2s walking)
##  - Bottom-right compact hint:   摄影模式 (C)  |  时间 (1/2/3)  |  音乐 (P)
## All elements fade out completely when Photo Mode (C) activates.

@export var atmosphere_path: NodePath
@export var walker_path: NodePath
@export var photo_mode_path: NodePath
@export var bench_sit_path: NodePath
@export var walk_prompt_dismiss_seconds: float = 2.0

@onready var _hud_root: Control = $HUDRoot
@onready var _top_capsule: PanelContainer = $HUDRoot/TopLeftCapsule
@onready var _location_label: Label = $HUDRoot/TopLeftCapsule/LocationLabel
@onready var _bottom_right_capsule: PanelContainer = $HUDRoot/BottomRightHint
@onready var _hint_label: Label = $HUDRoot/BottomRightHint/HintLabel
@onready var _walk_prompt_capsule: PanelContainer = $HUDRoot/WalkPromptCapsule
@onready var _walk_prompt_label: Label = $HUDRoot/WalkPromptCapsule/WalkPromptLabel
@onready var _music_player: AmbientMusicPlayer = $HUDRoot/MusicPlayer
@onready var _shutter_flash: ColorRect = $ShutterFlash

var _sys_font: SystemFont
var _bench_prompt_capsule: PanelContainer
var _bench_prompt_label: Label
var _bench_prompt_active: bool = false
var _bench_prompt_text: String = ""
var _snowman_prompt_active: bool = false
var _snowman_prompt_text: String = ""
var _skate_prompt_active: bool = false
var _skate_prompt_text: String = ""
var _bench_prompt_tween: Tween
var _corner_toast_panel: PanelContainer
var _corner_toast_label: Label
var _corner_toast_tween: Tween
var _tour_bar: HBoxContainer
var _tour_dots: Array[Panel] = []
var _tour_lit_count: int = 0
var _hud_visible: bool = true
var _hud_tween: Tween
var _walk_prompt_dismissed: bool = false
var _walk_fade_tween: Tween
var _flash_tween: Tween
var _pulse_time: float = 0.0


func _ready() -> void:
	add_to_group("minimal_hud")
	_apply_frosted_aesthetic()
	_build_bench_prompt_capsule()
	_build_corner_toast()
	_build_tour_lantern_bar()
	if _shutter_flash != null:
		_shutter_flash.color = Color(1.0, 1.0, 1.0, 0.0)
		_shutter_flash.visible = false
	call_deferred("_auto_wire_systems")


func _process(delta: float) -> void:
	if not _walk_prompt_dismissed and not _bench_prompt_active and not _snowman_prompt_active and _hud_visible and _walk_prompt_capsule != null and _walk_prompt_capsule.visible:
		_pulse_time += delta
		var breath := 0.84 + 0.14 * sin(_pulse_time * 2.1)
		_walk_prompt_capsule.modulate.a = breath


func bind_systems(atmo: Node, walker: Node, photo_mode: Node, bench_sit: Node = null, snowman: Node = null) -> void:
	if atmo != null:
		if atmo.has_signal("preset_changed") and not atmo.is_connected("preset_changed", _on_preset_changed):
			atmo.connect("preset_changed", _on_preset_changed)
		if atmo.has_method("get_display_summary"):
			var info: Dictionary = atmo.call("get_display_summary")
			_on_preset_changed(
				String(info.get("time_label", "16:25")),
				String(info.get("weather_label", "暮雪")),
				int(info.get("preset_index", 0))
			)

	if walker != null:
		if walker.has_signal("walk_time_changed") and not walker.is_connected("walk_time_changed", _on_walk_time_changed):
			walker.connect("walk_time_changed", _on_walk_time_changed)

	if photo_mode != null:
		if photo_mode.has_signal("photo_mode_changed") and not photo_mode.is_connected("photo_mode_changed", _on_photo_mode_changed):
			photo_mode.connect("photo_mode_changed", _on_photo_mode_changed)

	if bench_sit != null:
		bind_bench_sit(bench_sit)
	if snowman != null:
		bind_snowman(snowman)
	var walker_node := walker
	if walker_node != null:
		var skate := walker_node.get_node_or_null("SkateStateModule")
		if skate != null:
			bind_skate(skate)


func bind_bench_sit(bench_sit: Node) -> void:
	if bench_sit == null:
		return
	if bench_sit.has_signal("bench_prompt_changed") and not bench_sit.is_connected("bench_prompt_changed", set_bench_prompt):
		bench_sit.connect("bench_prompt_changed", set_bench_prompt)


func bind_snowman(snowman: Node) -> void:
	if snowman == null:
		return
	if snowman.has_signal("snowman_prompt_changed") and not snowman.is_connected("snowman_prompt_changed", set_snowman_prompt):
		snowman.connect("snowman_prompt_changed", set_snowman_prompt)


func set_bench_prompt(prompt_visible: bool, text: String = "") -> void:
	_bench_prompt_active = prompt_visible and not text.is_empty()
	_bench_prompt_text = text if _bench_prompt_active else ""
	_refresh_center_action_prompt()


func set_snowman_prompt(prompt_visible: bool, text: String = "") -> void:
	_snowman_prompt_active = prompt_visible and not text.is_empty()
	_snowman_prompt_text = text if _snowman_prompt_active else ""
	_refresh_center_action_prompt()


func bind_skate(skate: Node) -> void:
	if skate == null:
		return
	if skate.has_signal("skate_prompt_changed") and not skate.is_connected("skate_prompt_changed", set_skate_prompt):
		skate.connect("skate_prompt_changed", set_skate_prompt)
	if skate.has_signal("ribbon_toast_requested") and not skate.is_connected("ribbon_toast_requested", show_corner_toast):
		skate.connect("ribbon_toast_requested", show_corner_toast)


func show_corner_toast(text: String, accent: Color = Color(0.92, 0.96, 1.0), duration: float = 1.0) -> void:
	if _corner_toast_panel == null or _corner_toast_label == null:
		return
	if _corner_toast_tween != null and _corner_toast_tween.is_valid():
		_corner_toast_tween.kill()
	_corner_toast_label.text = text
	_corner_toast_label.add_theme_color_override("font_color", accent)
	_corner_toast_panel.visible = true
	_corner_toast_panel.modulate.a = 0.0
	_corner_toast_tween = create_tween()
	_corner_toast_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_corner_toast_tween.tween_property(_corner_toast_panel, "modulate:a", 1.0, 0.14)
	_corner_toast_tween.tween_interval(maxf(0.4, duration))
	_corner_toast_tween.tween_property(_corner_toast_panel, "modulate:a", 0.0, 0.34)
	_corner_toast_tween.tween_callback(func() -> void:
		if _corner_toast_panel != null:
			_corner_toast_panel.visible = false
	)


func get_corner_toast_text() -> String:
	return _corner_toast_label.text if _corner_toast_label != null else ""


func bind_tour_lighting(tour: Node) -> void:
	if tour == null:
		return
	if tour.has_signal("tour_progress_changed") and not tour.is_connected("tour_progress_changed", set_tour_progress):
		tour.connect("tour_progress_changed", set_tour_progress)


func set_tour_progress(lit_mask: Array, lit_count: int) -> void:
	_tour_lit_count = lit_count
	for i in range(_tour_dots.size()):
		var dot := _tour_dots[i]
		var is_lit := i < lit_mask.size() and bool(lit_mask[i])
		var st := StyleBoxFlat.new()
		st.set_corner_radius_all(6)
		st.set_border_width_all(1)
		if is_lit:
			st.bg_color = Color(1.0, 0.78, 0.34, 0.96)
			st.border_color = Color(1.0, 0.94, 0.72, 0.95)
			st.shadow_color = Color(1.0, 0.70, 0.25, 0.55)
			st.shadow_size = 5
		else:
			st.bg_color = Color(0.28, 0.34, 0.44, 0.45)
			st.border_color = Color(0.85, 0.90, 0.98, 0.32)
		dot.add_theme_stylebox_override("panel", st)


func get_tour_lit_ui_count() -> int:
	return _tour_lit_count


func set_skate_prompt(prompt_visible: bool, text: String = "") -> void:
	_skate_prompt_active = prompt_visible and not text.is_empty()
	_skate_prompt_text = text if _skate_prompt_active else ""
	_refresh_center_action_prompt()


func _refresh_center_action_prompt() -> void:
	if _bench_prompt_capsule == null or _bench_prompt_label == null:
		return

	if _bench_prompt_tween != null and _bench_prompt_tween.is_valid():
		_bench_prompt_tween.kill()

	var show_action := _bench_prompt_active or _snowman_prompt_active or _skate_prompt_active
	var action_text := _bench_prompt_text if _bench_prompt_active else (_snowman_prompt_text if _snowman_prompt_active else _skate_prompt_text)

	if show_action:
		_bench_prompt_label.text = action_text
		_bench_prompt_capsule.visible = true
		if _walk_prompt_capsule != null and not _walk_prompt_dismissed:
			_walk_prompt_capsule.visible = false
		_bench_prompt_tween = create_tween()
		_bench_prompt_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_bench_prompt_tween.tween_property(_bench_prompt_capsule, "modulate:a", 1.0, 0.22)
	else:
		_bench_prompt_tween = create_tween()
		_bench_prompt_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		_bench_prompt_tween.tween_property(_bench_prompt_capsule, "modulate:a", 0.0, 0.20)
		_bench_prompt_tween.tween_callback(func() -> void:
			if not (_bench_prompt_active or _snowman_prompt_active or _skate_prompt_active) and _bench_prompt_capsule != null:
				_bench_prompt_capsule.visible = false
			if not (_bench_prompt_active or _snowman_prompt_active or _skate_prompt_active) and not _walk_prompt_dismissed and _walk_prompt_capsule != null:
				_walk_prompt_capsule.visible = true
		)


func update_time_display(time_label: String, weather_label: String) -> void:
	if _location_label != null:
		_location_label.text = "颐和园 · 昆明湖畔  |  %s %s" % [time_label, weather_label]


func set_hud_visible(hud_visible: bool, instant: bool = false) -> void:
	_hud_visible = hud_visible
	if _hud_root == null:
		return

	if _hud_tween != null and _hud_tween.is_valid():
		_hud_tween.kill()

	var target_alpha := 1.0 if hud_visible else 0.0
	if _music_player != null:
		_music_player.set_hud_visible(hud_visible, instant)

	if instant:
		_hud_root.modulate.a = target_alpha
		_hud_root.visible = hud_visible
		return

	if hud_visible:
		_hud_root.visible = true
	_hud_tween = create_tween()
	_hud_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_hud_tween.tween_property(_hud_root, "modulate:a", target_alpha, 0.28)
	if not hud_visible:
		_hud_tween.tween_callback(func() -> void:
			if not _hud_visible and _hud_root != null:
				_hud_root.visible = false
		)


func is_hud_visible() -> bool:
	return _hud_visible and _hud_root != null and _hud_root.visible and _hud_root.modulate.a > 0.01


func get_music_player() -> AmbientMusicPlayer:
	return _music_player


func trigger_shutter_flash() -> void:
	if _shutter_flash == null:
		return
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_shutter_flash.visible = true
	_shutter_flash.color = Color(1.0, 1.0, 1.0, 0.48)
	_flash_tween = create_tween()
	_flash_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_flash_tween.tween_property(_shutter_flash, "color:a", 0.0, 0.24)
	_flash_tween.tween_callback(func() -> void:
		if _shutter_flash != null:
			_shutter_flash.visible = false
	)


func _on_preset_changed(time_label: String, weather_label: String, _preset_index: int) -> void:
	update_time_display(time_label, weather_label)


func _on_walk_time_changed(total_walk_time: float) -> void:
	if _walk_prompt_dismissed:
		return
	if total_walk_time >= walk_prompt_dismiss_seconds:
		_dismiss_walk_prompt()


func _on_photo_mode_changed(active: bool) -> void:
	set_hud_visible(not active, false)


func _dismiss_walk_prompt() -> void:
	_walk_prompt_dismissed = true
	if _walk_prompt_capsule == null:
		return
	if _walk_fade_tween != null and _walk_fade_tween.is_valid():
		_walk_fade_tween.kill()
	_walk_fade_tween = create_tween()
	_walk_fade_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_walk_fade_tween.tween_property(_walk_prompt_capsule, "modulate:a", 0.0, 0.85)
	_walk_fade_tween.tween_callback(func() -> void:
		if _walk_prompt_capsule != null:
			_walk_prompt_capsule.visible = false
	)


func _auto_wire_systems() -> void:
	var atmo: Node = get_node_or_null(atmosphere_path) if not atmosphere_path.is_empty() else null
	if atmo == null:
		atmo = get_tree().get_first_node_in_group("atmosphere_controller")

	var walker: Node = get_node_or_null(walker_path) if not walker_path.is_empty() else null
	if walker == null:
		walker = get_tree().get_first_node_in_group("player_walker")

	var photo: Node = get_node_or_null(photo_mode_path) if not photo_mode_path.is_empty() else null
	if photo == null:
		photo = get_tree().get_first_node_in_group("photo_mode")

	var bench: Node = get_node_or_null(bench_sit_path) if not bench_sit_path.is_empty() else null
	if bench == null:
		bench = get_tree().get_first_node_in_group("bench_sit")

	var snowman: Node = get_tree().get_first_node_in_group("snowman_builder")

	bind_systems(atmo, walker, photo, bench, snowman)


func _build_bench_prompt_capsule() -> void:
	if _hud_root == null:
		return
	_bench_prompt_capsule = PanelContainer.new()
	_bench_prompt_capsule.name = "BenchPromptCapsule"
	_bench_prompt_capsule.layout_mode = 1
	_bench_prompt_capsule.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_bench_prompt_capsule.offset_left = 0.0
	_bench_prompt_capsule.offset_right = 0.0
	_bench_prompt_capsule.offset_top = -30.0
	_bench_prompt_capsule.offset_bottom = -30.0
	_bench_prompt_capsule.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_bench_prompt_capsule.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_bench_prompt_capsule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bench_prompt_capsule.add_theme_stylebox_override("panel", _make_frosted_style(14, 6, 0.56, 16))
	_bench_prompt_capsule.modulate.a = 0.0
	_bench_prompt_capsule.visible = false
	_hud_root.add_child(_bench_prompt_capsule)

	_bench_prompt_label = Label.new()
	_bench_prompt_label.name = "BenchPromptLabel"
	_bench_prompt_label.add_theme_font_override("font", _sys_font)
	_bench_prompt_label.add_theme_font_size_override("font_size", 12)
	_bench_prompt_label.add_theme_color_override("font_color", Color(0.97, 0.94, 0.86, 0.96))
	_bench_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bench_prompt_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_bench_prompt_capsule.add_child(_bench_prompt_label)


func _build_corner_toast() -> void:
	if _hud_root == null:
		return
	_corner_toast_panel = PanelContainer.new()
	_corner_toast_panel.name = "RibbonCornerToast"
	_corner_toast_panel.layout_mode = 1
	_corner_toast_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_corner_toast_panel.offset_left = -20.0
	_corner_toast_panel.offset_right = -20.0
	_corner_toast_panel.offset_top = 18.0
	_corner_toast_panel.offset_bottom = 18.0
	_corner_toast_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_corner_toast_panel.grow_vertical = Control.GROW_DIRECTION_END
	_corner_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_corner_toast_panel.add_theme_stylebox_override("panel", _make_frosted_style(14, 6, 0.58, 12))
	_corner_toast_panel.modulate.a = 0.0
	_corner_toast_panel.visible = false
	_hud_root.add_child(_corner_toast_panel)

	_corner_toast_label = Label.new()
	_corner_toast_label.name = "RibbonCornerToastLabel"
	_corner_toast_label.add_theme_font_override("font", _sys_font)
	_corner_toast_label.add_theme_font_size_override("font_size", 12)
	_corner_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_corner_toast_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_corner_toast_panel.add_child(_corner_toast_label)


func _build_tour_lantern_bar() -> void:
	if _hud_root == null:
		return
	var wrap := PanelContainer.new()
	wrap.name = "TourLanternBar"
	wrap.layout_mode = 1
	wrap.position = Vector2(20.0, 56.0)
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_theme_stylebox_override("panel", _make_frosted_style(10, 5, 0.46, 10))
	_hud_root.add_child(wrap)

	_tour_bar = HBoxContainer.new()
	_tour_bar.add_theme_constant_override("separation", 7)
	wrap.add_child(_tour_bar)

	_tour_dots.clear()
	for i in range(5):
		var dot := Panel.new()
		dot.name = "LanternDot_%d" % i
		dot.custom_minimum_size = Vector2(10.0, 10.0)
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_tour_bar.add_child(dot)
		_tour_dots.append(dot)
	set_tour_progress([false, false, false, false, false], 0)


func _make_frosted_style(pad_x: int, pad_y: int, bg_alpha: float = 0.54, radius: int = 7) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.055, 0.072, 0.102, bg_alpha)
	style.border_color = Color(1.0, 1.0, 1.0, 0.17)
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.24)
	style.shadow_size = 7
	style.shadow_offset = Vector2(0, 2)
	style.content_margin_left = pad_x
	style.content_margin_right = pad_x
	style.content_margin_top = pad_y
	style.content_margin_bottom = pad_y
	return style


func _apply_frosted_aesthetic() -> void:
	_sys_font = SystemFont.new()
	_sys_font.font_names = PackedStringArray(["Microsoft YaHei", "PingFang SC", "Noto Sans CJK SC", "SimHei"])
	_sys_font.antialiasing = TextServer.FONT_ANTIALIASING_LCD

	if _top_capsule != null:
		_top_capsule.add_theme_stylebox_override("panel", _make_frosted_style(13, 6, 0.52, 7))
	if _location_label != null:
		_location_label.add_theme_font_override("font", _sys_font)
		_location_label.add_theme_font_size_override("font_size", 13)
		_location_label.add_theme_color_override("font_color", Color(0.96, 0.97, 0.99, 0.95))
		_location_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.35))
		_location_label.add_theme_constant_override("shadow_offset_x", 0)
		_location_label.add_theme_constant_override("shadow_offset_y", 1)
		_location_label.text = "颐和园 · 昆明湖畔  |  16:25 暮雪"

	if _bottom_right_capsule != null:
		_bottom_right_capsule.add_theme_stylebox_override("panel", _make_frosted_style(12, 6, 0.52, 7))
	if _hint_label != null:
		_hint_label.add_theme_font_override("font", _sys_font)
		_hint_label.add_theme_font_size_override("font_size", 11)
		_hint_label.add_theme_color_override("font_color", Color(0.94, 0.96, 0.99, 0.92))
		_hint_label.text = "摄影 (C) | 视角 (V) | 冰板 (E) | 跳跃/打磨 (Space) | 手账 (J) | 时间 (1/2/3) | 音乐 (P)"

	if _walk_prompt_capsule != null:
		_walk_prompt_capsule.add_theme_stylebox_override("panel", _make_frosted_style(14, 6, 0.46, 16))
	if _walk_prompt_label != null:
		_walk_prompt_label.add_theme_font_override("font", _sys_font)
		_walk_prompt_label.add_theme_font_size_override("font_size", 12)
		_walk_prompt_label.add_theme_color_override("font_color", Color(0.96, 0.97, 1.0, 0.92))
		_walk_prompt_label.text = "[ W ] 踏雪前行"
