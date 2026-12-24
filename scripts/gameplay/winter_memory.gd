extends Node3D
## One non-interactive photographic double. Never duplicates the player or their collision.
var double: Node3D
var duration := 0.0
var walker: Node3D
var tint: StandardMaterial3D


func clear() -> void:
	if is_instance_valid(double):
		double.queue_free()
	double = null
	set_process(false)


func remember(body: Node3D, history: Array) -> bool:
	if is_instance_valid(double):
		clear()
		return true
	walker = body
	for idx in range(history.size() - 1, -1, -1):
		var pose: Dictionary = history[idx].get("pose", {})
		if not pose.has("p") or not pose.has("bones") or pose.p.size() != 3:
			continue
		var pos := Vector3(pose.p[0], pose.p[1], pose.p[2])
		var distance := body.global_position.distance_to(pos)
		if distance < .65 or distance > 8.0:
			continue
		var scene := load(body.character_glb_path) as PackedScene
		if not scene:
			return false
		double = scene.instantiate()
		add_child(double)
		double.global_position = pos
		double.global_rotation.y = pose.yaw
		var skel := double.find_child("Skeleton3D", true, false) as Skeleton3D
		if not skel:
			clear()
			return false
		for key in pose.bones:
			var i := skel.find_bone(key)
			var t: Array = pose.bones[key]
			if i >= 0 and t.size() == 7:
				skel.set_bone_pose_rotation(i, Quaternion(t[0], t[1], t[2], t[3]).normalized())
				skel.set_bone_pose_position(i, Vector3(t[4], t[5], t[6]))
		tint = StandardMaterial3D.new()
		tint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
		tint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		tint.cull_mode = BaseMaterial3D.CULL_DISABLED
		tint.albedo_color = Color(.75, .89, 1, 0)
		tint.emission_enabled = true
		tint.emission = Color(.21, .32, .46)
		for mesh: MeshInstance3D in double.find_children("*", "MeshInstance3D", true, false):
			var source := mesh.get_active_material(0) as BaseMaterial3D
			if source:
				tint.albedo_texture = source.albedo_texture
			mesh.material_override = tint
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		duration = 0.0
		set_process(true)
		return true
	return false


func _process(delta: float) -> void:
	if not is_instance_valid(double):
		return
	duration += delta
	if duration > 16 or walker.global_position.distance_to(double.global_position) > 10.0:
		clear()
		return
	tint.albedo_color.a = .68 * smoothstep(.0, 1.6, duration) * (1.0 - smoothstep(12, 16, duration))
