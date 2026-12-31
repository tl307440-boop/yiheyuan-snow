class_name B3LandmarkProps
extends Node3D
## Mounts Batch B3 hero imperial assets cleanly without modifying core corridor/bridge scenes:
##   - Paifang (四柱三间五楼) archway framing Promenade -> BridgeApproach transition (walkable bays!)
##   - BronzeOx (铜牛) guarding the Viewing Terrace corner facing Seventeen-Arch Bridge
##   - 6 ImperialStreetLamp (宫灯路灯) fixtures with warm amber 19:41 night glow linked to AtmosphereController

const GLB_LAMP := "res://TripoModels/ImperialStreetLamp/ImperialStreetLamp.glb"
const META_LAMP := "res://TripoModels/ImperialStreetLamp/imperial_street_lamp_meta.json"
const GLB_PAIFANG := "res://TripoModels/Paifang/Paifang.glb"
const META_PAIFANG := "res://TripoModels/Paifang/paifang_meta.json"
const GLB_OX := "res://TripoModels/BronzeOx/BronzeOx.glb"
const META_OX := "res://TripoModels/BronzeOx/bronze_ox_meta.json"

const SHADER_SNOW := "res://assets/shaders/snow_accumulate.gdshader"
const SNOW_DIFF := "res://assets/textures/pbr/snow/snow_diff.jpg"
const SNOW_NOR := "res://assets/textures/pbr/snow/snow_nor_gl.png"
const SNOW_RGH := "res://assets/textures/pbr/snow/snow_rough.png"
const WorldGrounding := preload("res://scripts/world/world_grounding.gd")

var _lamp_lights: Array[OmniLight3D] = []
var _lamp_core_mats: Array[StandardMaterial3D] = []
var _atmo: AtmosphereController
var _last_night: float = -1.0


func _ready() -> void:
	name = "B3LandmarkProps"
	_mount_paifang()
	_mount_bronze_ox()
	_mount_street_lamps()
	call_deferred("_sync_night")


func _process(_delta: float) -> void:
	if _atmo == null or not is_instance_valid(_atmo):
		var tree := get_tree()
		if tree != null:
			_atmo = tree.get_first_node_in_group("atmosphere_controller") as AtmosphereController
	if _atmo != null:
		var t_h := _atmo.current_time_hours
		var night_f := clampf((t_h - 17.2) / 2.2, 0.0, 1.0)
		if absf(night_f - _last_night) > 0.015:
			set_night_lighting(night_f)


func _sync_night() -> void:
	if _atmo == null:
		var tree := get_tree()
		if tree != null:
			_atmo = tree.get_first_node_in_group("atmosphere_controller") as AtmosphereController
	var night_f := clampf((_atmo.current_time_hours - 17.2) / 2.2, 0.0, 1.0) if _atmo != null else 0.0
	set_night_lighting(night_f)


func set_night_lighting(level: float) -> void:
	_last_night = clampf(level, 0.0, 1.0)
	var t := _last_night * _last_night * (3.0 - 2.0 * _last_night)
	for cm in _lamp_core_mats:
		if cm != null:
			cm.emission_enabled = t > 0.01
			cm.emission_energy_multiplier = lerpf(0.0, 3.8, t)
	for l in _lamp_lights:
		if l != null:
			l.visible = t > 0.02
			l.light_energy = 1.85 * t


func _mount_paifang() -> void:
	var model := _load_glb(GLB_PAIFANG)
	if model == null:
		return
	var holder := Node3D.new()
	holder.name = "B3PaifangGateway"
	holder.position = Vector3(6.25, 0.0, 4.05)
	var sc := 0.68
	holder.scale = Vector3.ONE * sc
	model.name = "PaifangGLB"
	_wrap_snow(model, 0.64, 0.56, 0.78, Color(0.96, 0.94, 0.92), 0.78)
	holder.add_child(model)
	add_child(holder)
	WorldGrounding.ground_prop(holder, 0.10, false)

	# 4 individual pillar colliders so all 3 arch bays remain 100% open & walkable/skateable!
	var sb := StaticBody3D.new()
	sb.name = "PaifangPillarsCollider"
	sb.collision_layer = 1
	sb.collision_mask = 0
	var pillar_xs := [-5.9, -2.25, 2.25, 5.9]
	for i in range(pillar_xs.size()):
		var cs := CollisionShape3D.new()
		cs.name = "PaifangPillarCol_%d" % i
		var box := BoxShape3D.new()
		box.size = Vector3(0.75, 5.2, 1.55)
		cs.shape = box
		cs.position = Vector3(pillar_xs[i], 2.6, 0.0)
		sb.add_child(cs)
	holder.add_child(sb)


func _mount_bronze_ox() -> void:
	var model := _load_glb(GLB_OX)
	if model == null:
		return
	var holder := Node3D.new()
	holder.name = "B3BronzeOx"
	holder.position = Vector3(10.65, 0.0, -64.0)
	# Head faces Godot -Z natively -> rotate to gaze directly toward Seventeen-Arch Bridge (140, -195)
	var to_br := Vector3(140.0, 0.0, -195.0) - holder.position
	holder.rotation.y = atan2(-to_br.x, -to_br.z)
	model.name = "BronzeOxGLB"
	_wrap_snow(model, 0.56, 0.58, 0.68, Color(1.06, 0.96, 0.80), 0.42)
	holder.add_child(model)
	add_child(holder)
	WorldGrounding.ground_prop(holder, 0.07, true, 1.15, 0.14)

	var meta := _load_meta(META_OX)
	var sp: Array = meta.get("span_xyz_godot", [1.68, 2.62, 3.40])
	var sb := StaticBody3D.new()
	sb.name = "BronzeOxCollider"
	sb.collision_layer = 1
	sb.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(float(sp[0]) + 0.14, float(sp[1]) * 0.92, float(sp[2]) + 0.14)
	cs.shape = box
	cs.position = Vector3(0.0, box.size.y * 0.5, 0.0)
	sb.add_child(cs)
	holder.add_child(sb)


func _mount_street_lamps() -> void:
	var meta := _load_meta(META_LAMP)
	var head_y := float(meta.get("lantern_head_y", 3.35))
	var lamp_sc := 0.95
	var positions := [
		# 4 promenade lamps tucked flush to Long Corridor east plinth on closed-bay piers (never blocking open bays -10/-30/-50)
		Vector3(2.62, 0.0, -4.0),
		Vector3(2.62, 0.0, -16.0),
		Vector3(2.62, 0.0, -28.0),
		Vector3(2.62, 0.0, -44.0),
		# West terrace corner flanking EndPavilion (clear of MarbleBoatPier opening z in [-56..-66])
		Vector3(-3.18, 0.0, -58.6),
		# 2 south Paifang flanking lamps neatly inside BridgeApproach balustrades (deck spans x=[2.45..10.05] at z=5.8)
		Vector3(3.05, 0.0, 5.8),
		Vector3(9.45, 0.0, 5.8),
	]
	var core_mat := StandardMaterial3D.new()
	core_mat.albedo_color = Color(1.0, 0.88, 0.62)
	core_mat.roughness = 0.35
	core_mat.emission = Color(1.0, 0.72, 0.30)
	core_mat.emission_enabled = false
	core_mat.emission_energy_multiplier = 0.0
	_lamp_core_mats.append(core_mat)

	var core_mesh := CylinderMesh.new()
	core_mesh.top_radius = 0.21
	core_mesh.bottom_radius = 0.17
	core_mesh.height = 0.44
	core_mesh.radial_segments = 6

	var src_proto := _load_glb(GLB_LAMP)
	if src_proto == null:
		return
	_wrap_snow(src_proto, 0.52, 0.58, 0.66, Color(0.96, 0.94, 0.92), 0.72)

	for i in range(positions.size()):
		var holder := Node3D.new()
		holder.name = "ImperialStreetLamp_%02d" % i
		var base_p: Vector3 = positions[i]
		holder.position = Vector3(base_p.x, WorldGrounding.sample_ground_y(Vector2(base_p.x, base_p.z), base_p.y), base_p.z)
		holder.scale = Vector3.ONE * lamp_sc
		var inst := src_proto.duplicate() as Node3D
		holder.add_child(inst)
		WorldGrounding.ground_prop(holder, 0.10, true, 0.56, 0.12)

		var core := MeshInstance3D.new()
		core.name = "LampPaperCore"
		core.mesh = core_mesh
		core.position = Vector3(0.0, head_y, 0.0)
		core.material_override = core_mat
		core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(core)

		var omni := OmniLight3D.new()
		omni.name = "StreetLampLight"
		omni.position = Vector3(0.0, head_y, 0.0)
		omni.light_color = Color(1.0, 0.74, 0.34)
		omni.light_energy = 0.0
		omni.omni_range = 11.0
		omni.omni_attenuation = 1.35
		omni.shadow_enabled = false
		omni.visible = false
		holder.add_child(omni)
		_lamp_lights.append(omni)

		var sb := StaticBody3D.new()
		sb.name = "StreetLampCol"
		sb.collision_layer = 1
		sb.collision_mask = 0
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.38
		cyl.height = 4.2
		cs.shape = cyl
		cs.position = Vector3(0.0, 2.1, 0.0)
		sb.add_child(cs)
		holder.add_child(sb)

		add_child(holder)
	src_proto.free()


func _wrap_snow(root_n: Node, max_op: float, thresh: float, amt: float, tint: Color, rough_v: float) -> void:
	if not ResourceLoader.exists(SHADER_SNOW):
		return
	var sh := load(SHADER_SNOW) as Shader
	var s_diff := load(SNOW_DIFF) as Texture2D if ResourceLoader.exists(SNOW_DIFF) else null
	var s_nor := load(SNOW_NOR) as Texture2D if ResourceLoader.exists(SNOW_NOR) else null
	var s_rgh := load(SNOW_RGH) as Texture2D if ResourceLoader.exists(SNOW_RGH) else null

	var stack: Array[Node] = [root_n]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D and (cur as MeshInstance3D).mesh != null:
			var mi := cur as MeshInstance3D
			for s in range(mi.mesh.get_surface_count()):
				var orig := mi.mesh.surface_get_material(s)
				if orig is StandardMaterial3D:
					var std := orig as StandardMaterial3D
					var sm := ShaderMaterial.new()
					sm.shader = sh
					sm.set_shader_parameter("albedo_color", std.albedo_color * tint)
					sm.set_shader_parameter("roughness_val", rough_v)
					sm.set_shader_parameter("metallic_val", 1.0 if std.roughness_texture != null else std.metallic)
					sm.set_shader_parameter("orm_packed", std.roughness_texture != null)
					sm.set_shader_parameter("snow_amount", amt)
					sm.set_shader_parameter("snow_max_opacity", max_op)
					sm.set_shader_parameter("snow_threshold", thresh)
					sm.set_shader_parameter("snow_softness", 0.22)
					sm.set_shader_parameter("glint_strength", 0.14)
					sm.set_shader_parameter("noise_scale", 0.45)
					sm.set_shader_parameter("snow_uv_scale", 0.35)
					if std.albedo_texture != null:
						sm.set_shader_parameter("albedo_texture", std.albedo_texture)
					if std.normal_texture != null:
						sm.set_shader_parameter("normal_texture", std.normal_texture)
						sm.set_shader_parameter("normal_scale", 0.85)
					if std.roughness_texture != null:
						sm.set_shader_parameter("roughness_texture", std.roughness_texture)
					if s_diff != null:
						sm.set_shader_parameter("snow_albedo_texture", s_diff)
					if s_nor != null:
						sm.set_shader_parameter("snow_normal_texture", s_nor)
					if s_rgh != null:
						sm.set_shader_parameter("snow_roughness_texture", s_rgh)
					mi.set_surface_override_material(s, sm)
		for ch in cur.get_children():
			stack.append(ch)


func _load_meta(res_path: String) -> Dictionary:
	var abs_p := ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(abs_p):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(abs_p))
		if parsed is Dictionary:
			return parsed as Dictionary
	return {}


func _load_glb(res_path: String) -> Node3D:
	if ResourceLoader.exists(res_path):
		var pk := ResourceLoader.load(res_path) as PackedScene
		if pk != null:
			return pk.instantiate() as Node3D
	var abs_p := ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(abs_p):
		var doc := GLTFDocument.new()
		var st := GLTFState.new()
		if doc.append_from_file(abs_p, st) == OK:
			var n := doc.generate_scene(st) as Node3D
			if n != null:
				return n
	return null
