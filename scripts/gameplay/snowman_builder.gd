class_name SnowmanBuilder
extends Node3D
## 湖岸堆雪人控制器 (V2.4).
## Placed at (7.2, 0.0, -44.0) on the lakeside snowy promenade.
## Within 2.6m, shows HUD prompt `[E] 滚雪球 · 堆雪人 (X/5)`.
## Each press of E reveals the next stage of `snowman_kit.glb`
## (`Stage1_Base` -> `Stage2_Torso` -> `Stage3_Head` -> `Stage4_Arms` -> `Stage5_ScarfHat`),
## with elastic bounce tween, snow-burst GPUParticles3D, `snow_pack.wav` SFX,
## and persistent save in `user://yiheyuan_snowman.json`.

signal stage_changed(stage: int, max_stage: int)
signal snowman_prompt_changed(visible: bool, prompt_text: String)

const SAVE_PATH := "user://yiheyuan_snowman.json"
var progress_path := SAVE_PATH
const GLB_PATH := "res://assets/models/props/snowman_kit.glb"
const SNOWFLAKE_TEX_PATH := "res://assets/textures/environment/snowflake_soft.png"
const STAGE_NAMES: Array[String] = [
	"Stage1_Base",
	"Stage2_Torso",
	"Stage3_Head",
	"Stage4_Arms",
	"Stage5_ScarfHat",
]
const MAX_STAGE := 5

@export var walker_path: NodePath
@export var trigger_radius: float = 2.6
@export var target_height: float = 1.55

var current_stage: int = 0

var _walker: Node3D
var _kit_root: Node3D
var _stage_nodes: Array[Node3D] = []
var _stage_base_scales: Array[Vector3] = []
var _burst_particles: GPUParticles3D
var _collider_shape: CollisionShape3D
var _using_placeholder: bool = false
var _near_spot: bool = false
var _prompt_visible: bool = false
var _prompt_text: String = ""


func _ready() -> void:
	add_to_group("snowman_builder")
	_build_visual_kit()
	_build_snow_burst_particles()
	_setup_collider()
	_load_progress()
	_apply_stage_visibility(false)
	call_deferred("_resolve_walker")


func bind_walker(walker: Node3D) -> void:
	_walker = walker


func get_stage() -> int:
	return current_stage


func is_complete() -> bool:
	return current_stage >= MAX_STAGE


func is_near_spot() -> bool:
	return _near_spot


func has_loaded_glb() -> bool:
	return not _using_placeholder


func set_stage(stage: int, persist: bool = true, animate: bool = false) -> void:
	var clamped := clampi(stage, 0, MAX_STAGE)
	var prev := current_stage
	current_stage = clamped
	if _using_placeholder and _glb_exists():
		_build_visual_kit()
	_apply_stage_visibility(animate and clamped > prev, clamped - 1)
	if persist:
		_save_progress()
	_update_prompt_state(true)
	stage_changed.emit(current_stage, MAX_STAGE)


func advance_stage() -> bool:
	if current_stage >= MAX_STAGE:
		return false
	if _using_placeholder and _glb_exists():
		_build_visual_kit()
	current_stage += 1
	_apply_stage_visibility(true, current_stage - 1)
	_trigger_snow_burst()
	_play_snow_pack_sfx()
	_save_progress()
	_update_prompt_state(true)
	stage_changed.emit(current_stage, MAX_STAGE)
	return true


func reset_snowman(persist: bool = true) -> void:
	set_stage(0, persist, false)


func _unhandled_input(event: InputEvent) -> void:
	if not _near_spot or current_stage >= MAX_STAGE:
		return
	if _is_blocked_by_other_mode():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if (event as InputEventKey).keycode == KEY_E:
			if advance_stage():
				get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if _walker == null:
		_resolve_walker()
	if _walker == null:
		return

	var d := Vector2(
		_walker.global_position.x - global_position.x,
		_walker.global_position.z - global_position.z
	).length()
	_near_spot = d <= trigger_radius
	_update_prompt_state(false)


func _update_prompt_state(force_emit: bool) -> void:
	var blocked := _is_blocked_by_other_mode()
	var should_show := _near_spot and not blocked and current_stage < MAX_STAGE
	var txt := "[E] 滚雪球 · 堆雪人 (%d/%d)" % [current_stage, MAX_STAGE] if should_show else ""
	if force_emit or should_show != _prompt_visible or txt != _prompt_text:
		_prompt_visible = should_show
		_prompt_text = txt
		snowman_prompt_changed.emit(_prompt_visible, _prompt_text)


func _is_blocked_by_other_mode() -> bool:
	var photo := get_tree().get_first_node_in_group("photo_mode")
	if photo != null and "is_active" in photo and bool(photo.get("is_active")):
		return true
	var bench := get_tree().get_first_node_in_group("bench_sit")
	if bench != null:
		if bench.has_method("is_seated") and bool(bench.call("is_seated")):
			return true
		if bench.has_method("is_near_bench") and bool(bench.call("is_near_bench")):
			return true
	var journal := get_tree().get_first_node_in_group("photo_journal")
	if journal != null and journal.has_method("is_open") and bool(journal.call("is_open")):
		return true
	return false


func _glb_exists() -> bool:
	if ResourceLoader.exists(GLB_PATH):
		return true
	return FileAccess.file_exists(ProjectSettings.globalize_path(GLB_PATH))


func _build_visual_kit() -> void:
	if _kit_root != null and is_instance_valid(_kit_root):
		_kit_root.queue_free()
	_stage_nodes.clear()
	_stage_base_scales.clear()

	var loaded_scene: Node3D = null
	if ResourceLoader.exists(GLB_PATH):
		var res := ResourceLoader.load(GLB_PATH)
		if res is PackedScene:
			loaded_scene = (res as PackedScene).instantiate() as Node3D
	elif FileAccess.file_exists(ProjectSettings.globalize_path(GLB_PATH)):
		var gltf := GLTFDocument.new()
		var state := GLTFState.new()
		if gltf.append_from_file(ProjectSettings.globalize_path(GLB_PATH), state) == OK:
			loaded_scene = gltf.generate_scene(state) as Node3D

	if loaded_scene != null:
		_using_placeholder = false
		_kit_root = loaded_scene
		_kit_root.name = "SnowmanKitRoot"
		add_child(_kit_root)
		_normalize_kit_bounds(_kit_root)
		_collect_stage_nodes(_kit_root)
		if _stage_nodes.size() < MAX_STAGE:
			_kit_root.queue_free()
			_build_placeholder_kit()
	else:
		_build_placeholder_kit()


func _normalize_kit_bounds(kit: Node3D) -> void:
	var aabb := _measure_aabb(kit, Transform3D.IDENTITY)
	if aabb.size.y > 0.05:
		var sc := target_height / aabb.size.y
		kit.scale = Vector3.ONE * sc
		var scaled := _measure_aabb(kit, Transform3D.IDENTITY)
		var center_xz := scaled.position + scaled.size * 0.5
		kit.position = Vector3(-center_xz.x, -scaled.position.y, -center_xz.z)


func _measure_aabb(node: Node, acc: Transform3D) -> AABB:
	var cur := acc
	if node is Node3D and node != _kit_root:
		cur = acc * (node as Node3D).transform
	elif node == _kit_root:
		cur = Transform3D(Basis.from_scale(node.scale), Vector3.ZERO)

	var combined := AABB()
	var has_box := false
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			combined = cur * mi.mesh.get_aabb()
			has_box = true

	for child in node.get_children():
		var cb := _measure_aabb(child, cur)
		if cb.size.length_squared() > 0.00001:
			if not has_box:
				combined = cb
				has_box = true
			else:
				combined = combined.merge(cb)
	return combined if has_box else AABB()


func _collect_stage_nodes(kit: Node3D) -> void:
	_stage_nodes.clear()
	_stage_base_scales.clear()
	for stage_name in STAGE_NAMES:
		var found := _find_node_ci(kit, stage_name)
		if found is Node3D:
			var n3 := found as Node3D
			_stage_nodes.append(n3)
			_stage_base_scales.append(n3.scale)


func _find_node_ci(root_node: Node, target_name: String) -> Node:
	var low_target := target_name.to_lower()
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if String(n.name).to_lower() == low_target:
			return n
		for child in n.get_children():
			stack.append(child)
	return null


func _build_placeholder_kit() -> void:
	_using_placeholder = true
	_kit_root = Node3D.new()
	_kit_root.name = "PlaceholderSnowmanKit"
	add_child(_kit_root)

	var snow_mat := StandardMaterial3D.new()
	snow_mat.albedo_color = Color(0.93, 0.95, 0.99)
	snow_mat.roughness = 0.86

	var coal_mat := StandardMaterial3D.new()
	coal_mat.albedo_color = Color(0.08, 0.08, 0.10)
	coal_mat.roughness = 0.72

	var carrot_mat := StandardMaterial3D.new()
	carrot_mat.albedo_color = Color(0.92, 0.42, 0.12)
	carrot_mat.roughness = 0.65

	var twig_mat := StandardMaterial3D.new()
	twig_mat.albedo_color = Color(0.28, 0.20, 0.14)
	twig_mat.roughness = 0.90

	var red_knit_mat := StandardMaterial3D.new()
	red_knit_mat.albedo_color = Color(0.76, 0.14, 0.14)
	red_knit_mat.roughness = 0.88

	# Stage 1: Base
	var s1 := Node3D.new()
	s1.name = "Stage1_Base"
	var b_mesh := MeshInstance3D.new()
	var b_sph := SphereMesh.new()
	b_sph.radius = 0.42
	b_sph.height = 0.74
	b_mesh.mesh = b_sph
	b_mesh.position = Vector3(0.0, 0.34, 0.0)
	b_mesh.material_override = snow_mat
	s1.add_child(b_mesh)
	_kit_root.add_child(s1)

	# Stage 2: Torso + buttons
	var s2 := Node3D.new()
	s2.name = "Stage2_Torso"
	var t_mesh := MeshInstance3D.new()
	var t_sph := SphereMesh.new()
	t_sph.radius = 0.31
	t_sph.height = 0.56
	t_mesh.mesh = t_sph
	t_mesh.position = Vector3(0.0, 0.84, 0.0)
	t_mesh.material_override = snow_mat
	s2.add_child(t_mesh)
	for by in [0.74, 0.85, 0.96]:
		var btn := MeshInstance3D.new()
		var bs := SphereMesh.new()
		bs.radius = 0.026
		bs.height = 0.052
		btn.mesh = bs
		btn.position = Vector3(0.0, by, 0.29)
		btn.material_override = coal_mat
		s2.add_child(btn)
	_kit_root.add_child(s2)

	# Stage 3: Head + carrot nose + eyes
	var s3 := Node3D.new()
	s3.name = "Stage3_Head"
	var h_mesh := MeshInstance3D.new()
	var h_sph := SphereMesh.new()
	h_sph.radius = 0.22
	h_sph.height = 0.41
	h_mesh.mesh = h_sph
	h_mesh.position = Vector3(0.0, 1.24, 0.0)
	h_mesh.material_override = snow_mat
	s3.add_child(h_mesh)
	var nose := MeshInstance3D.new()
	var n_cone := CylinderMesh.new()
	n_cone.top_radius = 0.004
	n_cone.bottom_radius = 0.028
	n_cone.height = 0.14
	nose.mesh = n_cone
	nose.position = Vector3(0.0, 1.24, 0.26)
	nose.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	nose.material_override = carrot_mat
	s3.add_child(nose)
	for ex in [-0.075, 0.075]:
		var eye := MeshInstance3D.new()
		var es := SphereMesh.new()
		es.radius = 0.022
		es.height = 0.044
		eye.mesh = es
		eye.position = Vector3(ex, 1.30, 0.19)
		eye.material_override = coal_mat
		s3.add_child(eye)
	_kit_root.add_child(s3)

	# Stage 4: Arms
	var s4 := Node3D.new()
	s4.name = "Stage4_Arms"
	for side in [-1.0, 1.0]:
		var arm := MeshInstance3D.new()
		var ac := CylinderMesh.new()
		ac.top_radius = 0.016
		ac.bottom_radius = 0.024
		ac.height = 0.46
		arm.mesh = ac
		arm.position = Vector3(side * 0.42, 0.94, 0.04)
		arm.rotation_degrees = Vector3(12.0, 0.0, side * -58.0)
		arm.material_override = twig_mat
		s4.add_child(arm)
	_kit_root.add_child(s4)

	# Stage 5: Red scarf & knit hat
	var s5 := Node3D.new()
	s5.name = "Stage5_ScarfHat"
	var scarf := MeshInstance3D.new()
	var sc_m := TorusMesh.new()
	sc_m.inner_radius = 0.14
	sc_m.outer_radius = 0.24
	scarf.mesh = sc_m
	scarf.position = Vector3(0.0, 1.07, 0.0)
	scarf.material_override = red_knit_mat
	s5.add_child(scarf)
	var hat := MeshInstance3D.new()
	var ht_m := CylinderMesh.new()
	ht_m.top_radius = 0.13
	ht_m.bottom_radius = 0.20
	ht_m.height = 0.20
	hat.mesh = ht_m
	hat.position = Vector3(0.0, 1.46, 0.0)
	hat.material_override = red_knit_mat
	s5.add_child(hat)
	_kit_root.add_child(s5)

	_collect_stage_nodes(_kit_root)


func _apply_stage_visibility(animate_new: bool, new_idx: int = -1) -> void:
	for i in range(_stage_nodes.size()):
		var node := _stage_nodes[i]
		var show_stage := (i < current_stage)
		node.visible = show_stage
		if animate_new and i == new_idx and show_stage:
			var target_sc := _stage_base_scales[i]
			node.scale = target_sc * 0.45
			var tw := create_tween()
			tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_property(node, "scale", target_sc, 0.36)
		elif i < _stage_base_scales.size():
			node.scale = _stage_base_scales[i]

	if _collider_shape != null:
		_collider_shape.disabled = (current_stage == 0)


func _setup_collider() -> void:
	var body := get_node_or_null("SnowmanBody") as StaticBody3D
	if body == null:
		body = StaticBody3D.new()
		body.name = "SnowmanBody"
		add_child(body)
	body.set_meta("surface_type", "snow")
	_collider_shape = body.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if _collider_shape == null:
		_collider_shape = CollisionShape3D.new()
		_collider_shape.name = "CollisionShape3D"
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.52
		cyl.height = 1.55
		_collider_shape.shape = cyl
		_collider_shape.position = Vector3(0.0, 0.775, 0.0)
		body.add_child(_collider_shape)
	_collider_shape.disabled = (current_stage == 0)


func _build_snow_burst_particles() -> void:
	_burst_particles = GPUParticles3D.new()
	_burst_particles.name = "SnowBurstParticles"
	_burst_particles.one_shot = true
	_burst_particles.explosiveness = 0.92
	_burst_particles.emitting = false
	_burst_particles.amount = 40
	_burst_particles.lifetime = 0.78
	_burst_particles.position = Vector3(0.0, 0.85, 0.0)

	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 0.0),
		Color(1.0, 1.0, 1.0, 0.82),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	var ramp := GradientTexture1D.new()
	ramp.gradient = grad

	var proc := ParticleProcessMaterial.new()
	proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	proc.emission_sphere_radius = 0.34
	proc.direction = Vector3(0.0, 1.0, 0.0)
	proc.spread = 85.0
	proc.initial_velocity_min = 0.95
	proc.initial_velocity_max = 2.35
	proc.gravity = Vector3(0.0, -4.2, 0.0)
	proc.scale_min = 0.28
	proc.scale_max = 0.65
	proc.color_ramp = ramp
	_burst_particles.process_material = proc

	var quad := QuadMesh.new()
	quad.size = Vector2(0.14, 0.14)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(0.95, 0.97, 1.0, 0.72)
	if ResourceLoader.exists(SNOWFLAKE_TEX_PATH):
		mat.albedo_texture = ResourceLoader.load(SNOWFLAKE_TEX_PATH) as Texture2D
	quad.material = mat
	_burst_particles.draw_pass_1 = quad
	add_child(_burst_particles)


func _trigger_snow_burst() -> void:
	if _burst_particles == null:
		return
	var burst_y := clampf(0.32 * float(current_stage), 0.35, 1.35)
	_burst_particles.position.y = burst_y
	_burst_particles.restart()
	_burst_particles.emitting = true


func _play_snow_pack_sfx() -> void:
	var soundscape := get_tree().get_first_node_in_group("soundscape_manager")
	if soundscape != null and soundscape.has_method("play_snow_pack"):
		soundscape.call("play_snow_pack")


func _resolve_walker() -> void:
	if _walker != null:
		return
	if not walker_path.is_empty():
		_walker = get_node_or_null(walker_path) as Node3D
	if _walker == null:
		_walker = get_tree().get_first_node_in_group("player_walker") as Node3D


func _load_progress() -> void:
	if not FileAccess.file_exists(progress_path):
		current_stage = 0
		return
	var raw := FileAccess.get_file_as_string(progress_path)
	var parsed: Variant = JSON.parse_string(raw)
	if parsed is Dictionary:
		current_stage = clampi(int(parsed.get("stage", 0)), 0, MAX_STAGE)


func _save_progress() -> void:
	var f := FileAccess.open(progress_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"stage": current_stage}))
		f.close()
