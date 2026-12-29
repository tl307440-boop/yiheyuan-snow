@tool
extends Node3D
class_name LongCorridor

## Root controller for the Summer Palace Long Corridor (颐和园长廊).
## Manages 14 modular bays (z = +4.0..-52.0) + End Pavilion (z = -52.0..-58.0),
## subtle wind sway on hanging hexagonal palace lanterns, distance-managed OmniLight3D,
## and near-to-far staggered lantern illumination via set_lantern_intensity(level).

@export_range(0.0, 1.0) var initial_lantern_intensity: float = 0.35

var _lantern_modules: Array[CorridorBuilder] = []
var _lantern_levels: PackedFloat32Array = PackedFloat32Array()
var _lantern_starts: PackedFloat32Array = PackedFloat32Array()
var _lantern_phases: PackedFloat32Array = PackedFloat32Array()

var _target_intensity: float = 0.35
var _transition_elapsed: float = 10.0
var _transition_active: bool = false
var breeze := Vector3(.42, 0, .16)
var _time: float = 0.0

const STAGGER_SPREAD_SEC := 0.42
const RAMP_DURATION_SEC := 0.26
const HERO_FRIEZE_PATH := "res://assets/models/architecture/corridor_painted_frieze_v1.glb"
const SeatAnchorScript = preload("res://scripts/world/seat_anchor.gd")


var _batched_root: Node3D = null


func _ready() -> void:
	_collect_lantern_modules()
	_batch_static_corridor_geometry()
	_ensure_corridor_seat_anchors()
	_target_intensity = clampf(initial_lantern_intensity, 0.0, 1.0)
	_apply_immediate_intensity(_target_intensity)
	_add_hero_painted_frieze()


func _ensure_corridor_seat_anchors() -> void:
	var existing := get_node_or_null("CorridorSeatAnchors") as Node3D
	if existing != null and is_instance_valid(existing):
		return
	var root := Node3D.new()
	root.name = "CorridorSeatAnchors"
	add_child(root)
	var specs := [
		{
			"name": "CorridorSeatFront",
			"id": "corridor_front",
			"pos": Vector3(1.80, 0.0, -6.0),
			"yaw": PI * 0.5,
			"label": "长廊前段 · 远眺佛香阁",
			"look": Vector3(168.0, 22.0, -295.0),
			"orbit": Vector3(-1.35, 0.32, -1.95),
		},
		{
			"name": "CorridorSeatWillow",
			"id": "corridor_willow",
			"pos": Vector3(1.80, 0.0, -22.0),
			"yaw": PI * 0.5,
			"label": "垂柳畔 · 凭栏赏雪",
			"look": Vector3(145.0, 12.0, -215.0),
			"orbit": Vector3(-1.35, 0.32, -1.95),
		},
		{
			"name": "CorridorSeatLakeside",
			"id": "corridor_lakeside",
			"pos": Vector3(1.80, 0.0, -42.0),
			"yaw": PI * 0.5,
			"label": "水榭南轩 · 观昆明湖",
			"look": Vector3(178.0, 20.0, -310.0),
			"orbit": Vector3(-1.35, 0.32, -1.95),
		},
	]
	for spec in specs:
		var sa := SeatAnchorScript.new()
		sa.name = String(spec["name"])
		sa.seat_id = String(spec["id"])
		sa.seat_label = String(spec["label"])
		sa.prompt_text = "[E] 坐下赏雪 · 聆听《发如雪》"
		sa.seat_height = 0.6575
		sa.use_look_target_world = true
		sa.look_target_world = spec["look"]
		sa.camera_orbit_local = spec["orbit"]
		sa.is_pavilion = false
		sa.position = spec["pos"]
		sa.rotation.y = float(spec["yaw"])
		root.add_child(sa)


func _add_hero_painted_frieze() -> void:
	if not ResourceLoader.exists(HERO_FRIEZE_PATH):
		return
	var packed := load(HERO_FRIEZE_PATH) as PackedScene
	if packed == null:
		return
	var hero := packed.instantiate() as Node3D
	if hero == null:
		return
	hero.name = "HeroPaintedFrieze"
	hero.position = Vector3(0.0, 2.85, -4.0)
	add_child(hero)
	_tone_hero_frieze_materials(hero)


func _tone_hero_frieze_materials(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 40.0
		var source := mi.get_active_material(0)
		if source is StandardMaterial3D:
			var mat := (source as StandardMaterial3D).duplicate() as StandardMaterial3D
			mat.albedo_color = Color(0.58, 0.54, 0.48, 1.0)
			mat.roughness = 0.82
			mat.metallic = 0.0
			mat.metallic_specular = 0.25
			mi.material_override = mat
	for child in node.get_children():
		_tone_hero_frieze_materials(child)


func _batch_static_corridor_geometry() -> void:
	if _batched_root != null and is_instance_valid(_batched_root):
		_batched_root.queue_free()
		remove_child(_batched_root)
	_batched_root = Node3D.new()
	_batched_root.name = "BatchedCorridorMeshes"
	add_child(_batched_root)

	# Keep dynamic swaying lantern pivots untouched while merging all 14 bays + pavilion static meshes!
	var skip_nodes: Array[Node] = [_batched_root]
	for cb in _lantern_modules:
		if is_instance_valid(cb) and cb.lantern_pivot != null:
			skip_nodes.append(cb.lantern_pivot)

	CorridorBuilder.batch_subtree_meshes(
		self,
		skip_nodes,
		CorridorBuilder.CORRIDOR_NO_SHADOW_TOKENS,
		_batched_root,
		"CorridorStatic"
	)


func _collect_lantern_modules() -> void:
	_lantern_modules.clear()
	for child in get_children():
		if child is CorridorBuilder:
			var cb := child as CorridorBuilder
			# Ensure child has built its lantern before collecting
			if cb.lantern_pivot == null and cb.module_type in ["bay_lantern", "pavilion"]:
				cb.rebuild()
			if cb.lantern_pivot != null:
				_lantern_modules.append(cb)

	# Sort near-to-far along -Z (highest z first: z = -2.0 down to pavilion z = -55.0)
	_lantern_modules.sort_custom(func(a: CorridorBuilder, b: CorridorBuilder) -> bool:
		return a.position.z > b.position.z
	)

	var count := _lantern_modules.size()
	_lantern_levels.resize(count)
	_lantern_starts.resize(count)
	_lantern_phases.resize(count)
	for i in range(count):
		_lantern_levels[i] = _target_intensity
		_lantern_starts[i] = _target_intensity
		_lantern_phases[i] = float(i) * 1.17 + 0.35


## Returns all scenic Meirenkao & EndPavilion SeatAnchors (`{id, position, facing_yaw, seat_height, look_target, camera_orbit_local, label, prompt, is_pavilion}`).
func get_bench_spots() -> Array[Dictionary]:
	var spots: Array[Dictionary] = []
	if is_inside_tree():
		for node in get_tree().get_nodes_in_group("seat_anchors"):
			if node is SeatAnchor:
				spots.append((node as SeatAnchor).to_spot_dict())
	if spots.is_empty():
		var stack: Array[Node] = [self]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			if n is SeatAnchor:
				spots.append((n as SeatAnchor).to_spot_dict())
			for child in n.get_children():
				stack.append(child)
	if not spots.is_empty():
		return spots
	return [
		{
			"id": "corridor_front",
			"position": to_global(Vector3(1.80, 0.0, -6.0)),
			"facing_yaw": PI * 0.5,
			"seat_height": 0.6575,
			"look_target": Vector3(168.0, 22.0, -295.0),
			"camera_orbit_local": Vector3(-1.35, 0.32, -1.95),
			"label": "长廊前段 · 远眺佛香阁",
			"prompt": "[E] 坐下赏雪 · 聆听《发如雪》",
			"is_pavilion": false,
		},
		{
			"id": "corridor_willow",
			"position": to_global(Vector3(1.80, 0.0, -22.0)),
			"facing_yaw": PI * 0.5,
			"seat_height": 0.6575,
			"look_target": Vector3(145.0, 12.0, -215.0),
			"camera_orbit_local": Vector3(-1.35, 0.32, -1.95),
			"label": "垂柳畔 · 凭栏赏雪",
			"prompt": "[E] 坐下赏雪 · 聆听《发如雪》",
			"is_pavilion": false,
		},
		{
			"id": "corridor_lakeside",
			"position": to_global(Vector3(1.80, 0.0, -42.0)),
			"facing_yaw": PI * 0.5,
			"seat_height": 0.6575,
			"look_target": Vector3(178.0, 20.0, -310.0),
			"camera_orbit_local": Vector3(-1.35, 0.32, -1.95),
			"label": "水榭南轩 · 观昆明湖",
			"prompt": "[E] 坐下赏雪 · 聆听《发如雪》",
			"is_pavilion": false,
		},
	]


## Sets the corridor lantern brightness (0.0 = dim/daytime, 1.0 = full warm amber glow),
## smoothly staggered near-to-far along -Z.
func set_lantern_intensity(level: float) -> void:
	var clamped := clampf(level, 0.0, 1.0)
	if _lantern_modules.is_empty():
		_collect_lantern_modules()

	var delta_jump := absf(clamped - _target_intensity)
	_target_intensity = clamped

	var count := _lantern_modules.size()
	if count == 0:
		return

	# Continuous fine scrubbing (e.g. [ / ] keys): apply live spatial near-to-far progression
	if delta_jump < 0.09 and not _transition_active:
		for i in range(count):
			var frac := 0.0 if count <= 1 else float(i) / float(count - 1)
			var local_lv: float
			if clamped <= 0.02:
				local_lv = 0.0
			elif clamped >= 0.98:
				local_lv = 1.0
			else:
				local_lv = clampf((clamped * 1.32) - frac * 0.32, 0.0, 1.0)
			_lantern_levels[i] = local_lv
			_lantern_starts[i] = local_lv
			_lantern_modules[i].apply_lantern_state(local_lv, 1.0)
		return

	# Discrete preset switch (e.g. 1 -> 2 -> 3): trigger dramatic near-to-far staggered ignition wave
	for i in range(count):
		_lantern_starts[i] = _lantern_levels[i]
	_transition_elapsed = 0.0
	_transition_active = true

	# Give an immediate gentle kick on frame 0 so single-frame captures never show stale darkness
	_update_staggered_transition(0.05)


func _apply_immediate_intensity(lv: float) -> void:
	for i in range(_lantern_modules.size()):
		_lantern_levels[i] = lv
		_lantern_starts[i] = lv
		_lantern_modules[i].apply_lantern_state(lv, 1.0)


func _process(delta: float) -> void:
	if _lantern_modules.is_empty():
		return

	_time += delta

	if _transition_active:
		_update_staggered_transition(delta)

	var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
	var cam_pos := cam.global_position if cam != null else Vector3.ZERO
	var has_cam := cam != null

	for i in range(_lantern_modules.size()):
		var cb := _lantern_modules[i]
		if not is_instance_valid(cb) or cb.lantern_pivot == null:
			continue

		var phase := _lantern_phases[i]
		# Gentle natural winter lakeside breeze sway around top suspension pivot
		var sway_z := sin(_time * 1.35 + phase) * 0.042 + sin(_time * 2.55 + phase * 1.7) * 0.014
		var sway_x := cos(_time * 1.08 + phase * 0.8) * 0.024
		sway_x = (sway_x - breeze.z * .06) * breeze.length()
		sway_z = (sway_z + breeze.x * .08) * breeze.length()
		cb.lantern_pivot.rotation = Vector3(sway_x, 0.0, sway_z)

		if cb.lantern_tassel_pivot != null:
			cb.lantern_tassel_pivot.rotation = Vector3(sway_x * 0.85, 0.0, sway_z * 1.25)

		# Subtle organic warm candle shimmer when lit
		var lv := _lantern_levels[i]
		var flicker := 1.0 + (0.035 * sin(_time * 4.2 + phase * 2.3) + 0.018 * sin(_time * 9.1 + phase)) * lv

		# Distance-managed OmniLight3D culling beyond 48m while keeping glowing silk paper panels visible far away
		cb.apply_lantern_state(lv, flicker)
		if has_cam and cb.lantern_light != null:
			var dist := cam_pos.distance_to(cb.lantern_light.global_position)
			if dist > 48.0:
				cb.lantern_light.visible = false


func _update_staggered_transition(delta: float) -> void:
	_transition_elapsed += delta
	var count := _lantern_modules.size()
	var all_done := true

	for i in range(count):
		var frac := 0.0 if count <= 1 else float(i) / float(count - 1)
		var delay := frac * STAGGER_SPREAD_SEC
		var local_t := clampf((_transition_elapsed - delay) / RAMP_DURATION_SEC, 0.0, 1.0)
		var smooth_t := local_t * local_t * (3.0 - 2.0 * local_t)
		_lantern_levels[i] = lerpf(_lantern_starts[i], _target_intensity, smooth_t)
		_lantern_modules[i].apply_lantern_state(_lantern_levels[i], 1.0)
		if local_t < 1.0:
			all_done = false

	if all_done:
		_transition_active = false
