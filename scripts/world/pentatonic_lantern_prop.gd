class_name PentatonicLanternProp
extends Node3D
## Reusable 3D Pentatonic Hexagonal Ice-Palace Lantern prefab (PentatonicLantern.glb).
## Shares 1 cached Mesh and 1 ShaderMaterial across all 20 track lanterns via instance shader params.

var _mesh_instances: Array[MeshInstance3D] = []
var _phase: float = 0.0


func configure_shared(shared_mesh: Mesh, shared_mat: Material, phase_offset: float) -> void:
	_phase = phase_offset
	var holder := get_node_or_null("Visual") as Node3D
	if holder == null:
		holder = Node3D.new()
		holder.name = "Visual"
		add_child(holder)
	for c in holder.get_children():
		c.queue_free()
	_mesh_instances.clear()

	if shared_mesh != null:
		var mi := MeshInstance3D.new()
		mi.name = "LanternBody"
		mi.mesh = shared_mesh
		mi.material_override = shared_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.set_instance_shader_parameter("phase_offset", _phase)
		mi.set_instance_shader_parameter("trigger_flash", 0.0)
		holder.add_child(mi)
		_mesh_instances.append(mi)


func set_trigger_flash(val: float) -> void:
	var v := clampf(val, 0.0, 1.0)
	for mi in _mesh_instances:
		if is_instance_valid(mi):
			mi.set_instance_shader_parameter("trigger_flash", v)
