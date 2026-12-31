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
var _skate_ref: Node = null
var _skate_combo_panel: PanelContainer
var _skate_combo_tricks_label: Label
var _skate_combo_score_label: Label
var _skate_balance_ctrl: Control
var _skate_flow_pill: PanelContainer
var _skate_flow_label: Label
var _skate_flow_bar: Control
var _skate_balance_active: bool = false
var _skate_balance_kind: String = ""
var _skate_balance_value: float = 0.0
var _skate_banner_timer: float = 0.0
var _skate_banner_mode: String = "" # "", "land", "stumble"
var _skate_banner_text: String = ""
var _skate_is_riding: bool = false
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
	_build_skate_hud()
	if _shutter_flash != null:
		_shutter_flash.color = Color(1.0, 1.0, 1.0, 0.0)
		_shutter_flash.visible = false
	call_deferred("_auto_wire_systems")


func _process(delta: float) -> void:
	if not _walk_prompt_dismissed and not _bench_prompt_active and not _snowman_prompt_active and _hud_visible and _walk_prompt_capsule != null and _walk_prompt_capsule.visible:
		_pulse_time += delta
		var breath := 0.84 + 0.14 * sin(_pulse_time * 2.1)
		_walk_prompt_capsule.modulate.a = breath
	_update_skate_hud(delta)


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
	_skate_ref = skate
	if skate.has_signal("skate_prompt_changed") and not skate.is_connected("skate_prompt_changed", set_skate_prompt):
		skate.connect("skate_prompt_changed", set_skate_prompt)
	if skate.has_signal("ribbon_toast_requested") and not skate.is_connected("ribbon_toast_requested", show_corner_toast):
		skate.connect("ribbon_toast_requested", show_corner_toast)
	if skate.has_signal("combo_changed") and not skate.is_connected("combo_changed", _on_skate_combo_changed):
		skate.connect("combo_changed", _on_skate_combo_changed)
	if skate.has_signal("combo_landed") and not skate.is_connected("combo_landed", _on_skate_combo_landed):
		skate.connect("combo_landed", _on_skate_combo_landed)
	if skate.has_signal("combo_stumbled") and not skate.is_connected("combo_stumbled", _on_skate_combo_stumbled):
		skate.connect("combo_stumbled", _on_skate_combo_stumbled)
	if skate.has_signal("balance_changed") and not skate.is_connected("balance_changed", _on_skate_balance_changed):
		skate.connect("balance_changed", _on_skate_balance_changed)
	if skate.has_signal("skate_mounted") and not skate.is_connected("skate_mounted", _on_skate_mounted):
		skate.connect("skate_mounted", _on_skate_mounted)
	if skate.has_signal("skate_dismounted") and not skate.is_connected("skate_dismounted", _on_skate_dismounted):
		skate.connect("skate_dismounted", _on_skate_dismounted)
	if skate.has_signal("flow_ready_changed") and not skate.is_connected("flow_ready_changed", _on_skate_flow_ready_changed):
		skate.connect("flow_ready_changed", _on_skate_flow_ready_changed)
	if skate.has_method("is_skating"):
		_skate_is_riding = bool(skate.call("is_skating"))
	_refresh_skate_combo_display()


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


func show_gap_toast(gap_name: String, points: int) -> void:
	show_corner_toast("飞跃 · %s  +%d" % [gap_name, points], Color(1.0, 0.88, 0.56), 1.45)


func get_skate_hud_state() -> Dictionary:
	var flow_ready := false
	if _skate_ref != null and is_instance_valid(_skate_ref) and _skate_ref.has_method("get_combo_tracker"):
		var ct: Variant = _skate_ref.call("get_combo_tracker")
		if ct != null:
			flow_ready = bool(ct.get("flow_ready"))
	return {
		"combo_visible": _skate_combo_panel != null and _skate_combo_panel.visible and _skate_combo_panel.modulate.a > 0.05,
		"combo_tricks_text": _skate_combo_tricks_label.text if _skate_combo_tricks_label != null else "",
		"combo_score_text": _skate_combo_score_label.text if _skate_combo_score_label != null else "",
		"balance_active": _skate_balance_active and _skate_balance_ctrl != null and _skate_balance_ctrl.visible,
		"balance_kind": _skate_balance_kind,
		"balance_value": _skate_balance_value,
		"flow_visible": _skate_flow_pill != null and _skate_flow_pill.visible and _skate_flow_pill.modulate.a > 0.05,
		"flow_text": _skate_flow_label.text if _skate_flow_label != null else "",
		"flow_ready": flow_ready,
	}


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


func _build_skate_hud() -> void:
	if _hud_root == null:
		return
	# 1. Frosted combo capsule centered cleanly ABOVE _bench_prompt_capsule
	_skate_combo_panel = PanelContainer.new()
	_skate_combo_panel.name = "SkateComboPanel"
	_skate_combo_panel.layout_mode = 1
	_skate_combo_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_skate_combo_panel.offset_left = 0.0
	_skate_combo_panel.offset_right = 0.0
	_skate_combo_panel.offset_top = -74.0
	_skate_combo_panel.offset_bottom = -74.0
	_skate_combo_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_skate_combo_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_skate_combo_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skate_combo_panel.add_theme_stylebox_override("panel", _make_frosted_style(16, 7, 0.56, 12))
	_skate_combo_panel.modulate.a = 0.0
	_skate_combo_panel.visible = false
	_hud_root.add_child(_skate_combo_panel)

	var combo_box := VBoxContainer.new()
	combo_box.add_theme_constant_override("separation", 2)
	combo_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skate_combo_panel.add_child(combo_box)

	_skate_combo_tricks_label = Label.new()
	_skate_combo_tricks_label.name = "ComboTricksLabel"
	_skate_combo_tricks_label.add_theme_font_override("font", _sys_font)
	_skate_combo_tricks_label.add_theme_font_size_override("font_size", 12)
	_skate_combo_tricks_label.add_theme_color_override("font_color", Color(0.92, 0.96, 1.0, 0.95))
	_skate_combo_tricks_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_skate_combo_tricks_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	combo_box.add_child(_skate_combo_tricks_label)

	_skate_combo_score_label = Label.new()
	_skate_combo_score_label.name = "ComboScoreLabel"
	_skate_combo_score_label.add_theme_font_override("font", _sys_font)
	_skate_combo_score_label.add_theme_font_size_override("font_size", 17)
	_skate_combo_score_label.add_theme_color_override("font_color", Color(1.0, 0.87, 0.56, 0.98))
	_skate_combo_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_skate_combo_score_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	combo_box.add_child(_skate_combo_score_label)

	# 2. Delicate frosted balance gauge (horizontal for grind, vertical for press)
	_skate_balance_ctrl = Control.new()
	_skate_balance_ctrl.name = "SkateBalanceControl"
	_skate_balance_ctrl.layout_mode = 1
	_skate_balance_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	_skate_balance_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skate_balance_ctrl.visible = false
	_skate_balance_ctrl.draw.connect(_draw_skate_balance)
	_hud_root.add_child(_skate_balance_ctrl)

	# 3. Top-right frosted score & flow meter pill (only visible while skating)
	_skate_flow_pill = PanelContainer.new()
	_skate_flow_pill.name = "SkateFlowPill"
	_skate_flow_pill.layout_mode = 1
	_skate_flow_pill.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_skate_flow_pill.offset_left = -20.0
	_skate_flow_pill.offset_right = -20.0
	_skate_flow_pill.offset_top = 56.0
	_skate_flow_pill.offset_bottom = 56.0
	_skate_flow_pill.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_skate_flow_pill.grow_vertical = Control.GROW_DIRECTION_END
	_skate_flow_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skate_flow_pill.add_theme_stylebox_override("panel", _make_frosted_style(12, 6, 0.50, 10))
	_skate_flow_pill.modulate.a = 0.0
	_skate_flow_pill.visible = false
	_hud_root.add_child(_skate_flow_pill)

	var flow_box := VBoxContainer.new()
	flow_box.add_theme_constant_override("separation", 4)
	flow_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skate_flow_pill.add_child(flow_box)

	_skate_flow_label = Label.new()
	_skate_flow_label.name = "SkateFlowLabel"
	_skate_flow_label.add_theme_font_override("font", _sys_font)
	_skate_flow_label.add_theme_font_size_override("font_size", 11)
	_skate_flow_label.add_theme_color_override("font_color", Color(0.92, 0.96, 1.0, 0.95))
	_skate_flow_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_skate_flow_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skate_flow_label.text = "总分 0  ·  最佳 0"
	flow_box.add_child(_skate_flow_label)

	_skate_flow_bar = Control.new()
	_skate_flow_bar.name = "SkateFlowBar"
	_skate_flow_bar.custom_minimum_size = Vector2(148.0, 5.0)
	_skate_flow_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skate_flow_bar.draw.connect(_draw_skate_flow_bar)
	flow_box.add_child(_skate_flow_bar)


func _on_skate_mounted(_from_runup: bool) -> void:
	_skate_is_riding = true
	_refresh_skate_combo_display()


func _on_skate_dismounted() -> void:
	_skate_is_riding = false
	_skate_balance_active = false
	_skate_balance_kind = ""
	_skate_balance_value = 0.0
	_skate_banner_timer = 0.0
	_skate_banner_mode = ""
	if _skate_balance_ctrl != null:
		_skate_balance_ctrl.visible = false
	if _skate_combo_panel != null:
		_skate_combo_panel.modulate.a = 0.0
		_skate_combo_panel.visible = false
	if _skate_flow_pill != null:
		_skate_flow_pill.modulate.a = 0.0
		_skate_flow_pill.visible = false


func _on_skate_combo_changed() -> void:
	_refresh_skate_combo_display()


func _on_skate_combo_landed(points: int, _trick_count: int) -> void:
	var best_hit := false
	if _skate_ref != null and is_instance_valid(_skate_ref) and _skate_ref.has_method("get_combo_tracker"):
		var ct: Variant = _skate_ref.call("get_combo_tracker")
		if ct != null:
			best_hit = (points >= int(ct.get("best_combo")) and points > 0)
	_skate_banner_mode = "land"
	_skate_banner_timer = 1.35
	var suffix := "新纪录" if best_hit else "行云流水"
	_skate_banner_text = "+%s  ·  %s" % [SkateComboTracker.format_points(points), suffix]
	_refresh_skate_combo_display()


func _on_skate_combo_stumbled(_lost_points: int, _reason: String) -> void:
	_skate_banner_mode = "stumble"
	_skate_banner_timer = 0.95
	_skate_banner_text = "失衡踉跄"
	_refresh_skate_combo_display()


func _on_skate_balance_changed(kind: String, value: float, active: bool) -> void:
	_skate_balance_active = active and _skate_is_riding
	_skate_balance_kind = kind if _skate_balance_active else ""
	_skate_balance_value = clampf(value, -1.0, 1.0)
	if _skate_balance_ctrl != null:
		_skate_balance_ctrl.visible = _skate_balance_active
		if _skate_balance_active:
			_skate_balance_ctrl.queue_redraw()


func _on_skate_flow_ready_changed(ready: bool) -> void:
	if ready and _skate_is_riding:
		show_corner_toast("流光满溢 · A→D + 翻板释放特技", Color(1.0, 0.88, 0.56), 1.65)
	_refresh_skate_combo_display()


func _refresh_skate_combo_display() -> void:
	if _skate_combo_panel == null or _skate_flow_pill == null:
		return
	var in_combo := false
	var tricks_str := ""
	var base_sum := 0
	var mult := 0
	var total := 0
	var best := 0
	var flow_ready := false
	if _skate_ref != null and is_instance_valid(_skate_ref) and _skate_ref.has_method("get_combo_tracker"):
		var ct: Variant = _skate_ref.call("get_combo_tracker")
		if ct != null:
			in_combo = bool(ct.get("in_combo"))
			tricks_str = String(ct.call("combo_text"))
			base_sum = int(ct.call("base_sum"))
			mult = int(ct.call("multiplier"))
			total = int(ct.get("total_score"))
			best = int(ct.get("best_combo"))
			flow_ready = bool(ct.get("flow_ready"))
	if in_combo and _skate_banner_mode != "":
		_skate_banner_timer = 0.0
		_skate_banner_mode = ""

	if in_combo and _skate_is_riding:
		_skate_combo_tricks_label.visible = true
		var parts := tricks_str.split(" + ", false)
		if parts.size() > 6:
			var tail_parts := parts.slice(parts.size() - 6, parts.size())
			tricks_str = "… + " + " + ".join(tail_parts)
		_skate_combo_tricks_label.text = tricks_str
		_skate_combo_score_label.text = "%s  ×  %d" % [SkateComboTracker.format_points(base_sum), mult]
		_skate_combo_score_label.add_theme_color_override("font_color", Color(1.0, 0.87, 0.56, 0.98))
		_skate_combo_panel.visible = true
	elif _skate_banner_timer > 0.0 and _skate_is_riding:
		_skate_combo_tricks_label.visible = false
		_skate_combo_score_label.text = _skate_banner_text
		var col := Color(0.97, 0.62, 0.60, 0.96) if _skate_banner_mode == "stumble" else Color(1.0, 0.90, 0.60, 0.98)
		_skate_combo_score_label.add_theme_color_override("font_color", col)
		_skate_combo_panel.visible = true

	if flow_ready:
		_skate_flow_label.text = "流光满溢 · A→D+翻板"
		_skate_flow_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.56, 0.98))
	else:
		_skate_flow_label.text = "总分 %s  ·  最佳 %s" % [SkateComboTracker.format_points(total), SkateComboTracker.format_points(best)]
		_skate_flow_label.add_theme_color_override("font_color", Color(0.92, 0.96, 1.0, 0.94))


func _update_skate_hud(delta: float) -> void:
	if _skate_combo_panel == null or _skate_flow_pill == null:
		return
	var riding_now := _skate_is_riding
	if _skate_ref != null and is_instance_valid(_skate_ref) and _skate_ref.has_method("is_skating"):
		riding_now = bool(_skate_ref.call("is_skating"))
		if riding_now != _skate_is_riding:
			_skate_is_riding = riding_now
			if not riding_now:
				_on_skate_dismounted()
				return

	var in_combo := false
	if _skate_ref != null and is_instance_valid(_skate_ref) and _skate_ref.has_method("get_combo_tracker"):
		var ct: Variant = _skate_ref.call("get_combo_tracker")
		if ct != null:
			in_combo = bool(ct.get("in_combo"))

	if _skate_banner_timer > 0.0:
		_skate_banner_timer = maxf(0.0, _skate_banner_timer - delta)
		if _skate_banner_timer <= 0.0:
			_skate_banner_mode = ""

	var want_combo := riding_now and (in_combo or _skate_banner_timer > 0.0)
	var target_ca := 1.0 if want_combo else 0.0
	if want_combo and not _skate_combo_panel.visible:
		_skate_combo_panel.visible = true
	_skate_combo_panel.modulate.a = lerpf(_skate_combo_panel.modulate.a, target_ca, 1.0 - exp(-14.0 * delta))
	if not want_combo and _skate_combo_panel.modulate.a < 0.02:
		_skate_combo_panel.modulate.a = 0.0
		_skate_combo_panel.visible = false

	var target_fa := 1.0 if riding_now else 0.0
	if riding_now and not _skate_flow_pill.visible:
		_skate_flow_pill.visible = true
	_skate_flow_pill.modulate.a = lerpf(_skate_flow_pill.modulate.a, target_fa, 1.0 - exp(-10.0 * delta))
	if not riding_now and _skate_flow_pill.modulate.a < 0.02:
		_skate_flow_pill.modulate.a = 0.0
		_skate_flow_pill.visible = false
	elif _skate_flow_pill.visible and _skate_flow_bar != null:
		_skate_flow_bar.queue_redraw()

	if _skate_balance_ctrl != null and _skate_balance_ctrl.visible:
		var still_bal := false
		if _skate_ref != null and is_instance_valid(_skate_ref):
			still_bal = (bool(_skate_ref.call("is_grinding")) if _skate_ref.has_method("is_grinding") else false) or (bool(_skate_ref.call("is_pressing")) if _skate_ref.has_method("is_pressing") else false)
		if not still_bal or not riding_now:
			_skate_balance_active = false
			_skate_balance_kind = ""
			_skate_balance_ctrl.visible = false
		else:
			_skate_balance_ctrl.queue_redraw()


func _draw_skate_balance() -> void:
	if not _skate_balance_active or _skate_balance_ctrl == null:
		return
	var sz := _skate_balance_ctrl.size
	var v := clampf(_skate_balance_value, -1.0, 1.0)
	if _skate_balance_kind == "grind":
		var bw := 196.0
		var bh := 10.0
		var bx := (sz.x - bw) * 0.5
		var by := sz.y - 146.0
		_skate_balance_ctrl.draw_rect(Rect2(bx - 1.0, by - 1.0, bw + 2.0, bh + 2.0), Color(1.0, 1.0, 1.0, 0.24), false, 1.0)
		_skate_balance_ctrl.draw_rect(Rect2(bx, by, bw, bh), Color(0.055, 0.072, 0.102, 0.62))
		_skate_balance_ctrl.draw_rect(Rect2(bx, by, bw * 0.14, bh), Color(0.96, 0.72, 0.42, 0.42))
		_skate_balance_ctrl.draw_rect(Rect2(bx + bw * 0.86, by, bw * 0.14, bh), Color(0.96, 0.72, 0.42, 0.42))
		_skate_balance_ctrl.draw_rect(Rect2(bx + bw * 0.32, by, bw * 0.36, bh), Color(0.62, 0.90, 0.88, 0.36))
		var px := bx + (v * 0.5 + 0.5) * bw
		_skate_balance_ctrl.draw_circle(Vector2(px, by + bh * 0.5), 6.0, Color(0.96, 0.99, 1.0, 0.98))
		_skate_balance_ctrl.draw_circle(Vector2(px, by + bh * 0.5), 3.0, Color(1.0, 0.88, 0.58, 0.95))
	elif _skate_balance_kind == "press":
		var bw := 10.0
		var bh := 124.0
		var bx := sz.x * 0.5 + 150.0
		var by := sz.y * 0.5 - 62.0
		_skate_balance_ctrl.draw_rect(Rect2(bx - 1.0, by - 1.0, bw + 2.0, bh + 2.0), Color(1.0, 1.0, 1.0, 0.24), false, 1.0)
		_skate_balance_ctrl.draw_rect(Rect2(bx, by, bw, bh), Color(0.055, 0.072, 0.102, 0.62))
		_skate_balance_ctrl.draw_rect(Rect2(bx, by, bw, bh * 0.14), Color(0.96, 0.72, 0.42, 0.42))
		_skate_balance_ctrl.draw_rect(Rect2(bx, by + bh * 0.86, bw, bh * 0.14), Color(0.96, 0.72, 0.42, 0.42))
		_skate_balance_ctrl.draw_rect(Rect2(bx, by + bh * 0.32, bw, bh * 0.36), Color(0.62, 0.90, 0.88, 0.36))
		var py := by + (0.5 - v * 0.5) * bh
		_skate_balance_ctrl.draw_circle(Vector2(bx + bw * 0.5, py), 6.0, Color(0.96, 0.99, 1.0, 0.98))
		_skate_balance_ctrl.draw_circle(Vector2(bx + bw * 0.5, py), 3.0, Color(1.0, 0.88, 0.58, 0.95))


func _draw_skate_flow_bar() -> void:
	if _skate_flow_bar == null:
		return
	var sz := _skate_flow_bar.size
	var f := 0.0
	var ready := false
	if _skate_ref != null and is_instance_valid(_skate_ref) and _skate_ref.has_method("get_combo_tracker"):
		var ct: Variant = _skate_ref.call("get_combo_tracker")
		if ct != null:
			f = clampf(float(ct.get("flow_meter")) / 100.0, 0.0, 1.0)
			ready = bool(ct.get("flow_ready"))
	_skate_flow_bar.draw_rect(Rect2(Vector2.ZERO, sz), Color(1.0, 1.0, 1.0, 0.16))
	var fill_col := Color(0.62, 0.85, 1.0, 0.90).lerp(Color(1.0, 0.86, 0.48, 0.98), f)
	if ready:
		var pulse := 0.5 + 0.5 * sin(float(Time.get_ticks_msec()) * 0.008)
		fill_col = Color(1.0, 0.86, 0.48, 0.98).lerp(Color(1.0, 0.98, 0.88, 1.0), pulse * 0.65)
	if f > 0.001:
		_skate_flow_bar.draw_rect(Rect2(Vector2.ZERO, Vector2(sz.x * f, sz.y)), fill_col)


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
		_hint_label.text = "摄影(C) | 视角(V) | 滑板(R) | 手账(J) | 时间(1/2/3) | 音乐(P)"

	if _walk_prompt_capsule != null:
		_walk_prompt_capsule.add_theme_stylebox_override("panel", _make_frosted_style(14, 6, 0.46, 16))
	if _walk_prompt_label != null:
		_walk_prompt_label.add_theme_font_override("font", _sys_font)
		_walk_prompt_label.add_theme_font_size_override("font_size", 12)
		_walk_prompt_label.add_theme_color_override("font_color", Color(0.96, 0.97, 1.0, 0.92))
		_walk_prompt_label.text = "[ W ] 踏雪前行"
