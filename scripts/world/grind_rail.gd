@tool
class_name GrindRail
extends Path3D
## Reusable Hanbaiyu (white marble) rail track for straight and curved snowskate grinds.
## Uses Curve3D tangent sampling and an aligned Area3D envelope so airborne riders
## glide smoothly onto the rail crest with magnetic assist.

@export var rail_id: String = ""
@export var magnet_radius: float = 0.88
@export var snap_radius: float = 0.42
@export var min_grind_speed: float = 3.4
@export var open_side_world: Vector3 = Vector3(1.0, 0.0, 0.0)
@export var trigger_radius: float = 0.52

var _trigger_area: Area3D = null


func _ready() -> void:
	if not is_in_group("grind_rails"):
		add_to_group("grind_rails")
	if not is_in_group("ice_grind_rail"):
		add_to_group("ice_grind_rail")
	if _trigger_area == null or not is_instance_valid(_trigger_area):
		rebuild_trigger_area()


func rebuild_trigger_area() -> void:
	_trigger_area = get_node_or_null("GrindTriggerArea") as Area3D
	if _trigger_area == null:
		_trigger_area = Area3D.new()
		_trigger_area.name = "GrindTriggerArea"
		add_child(_trigger_area)
	_trigger_area.collision_layer = 16
	_trigger_area.collision_mask = 0
	_trigger_area.monitoring = false
	_trigger_area.monitorable = true

	for child in _trigger_area.get_children():
		_trigger_area.remove_child(child)
		child.queue_free()

	if curve == null or curve.get_point_count() < 2:
		return
	curve.bake_interval = 0.15
	var total_len := curve.get_baked_length()
	if total_len < 0.15:
		return

	var seg_count := maxi(1, int(ceil(total_len / 2.4)))
	for i in range(seg_count):
		var d0 := total_len * (float(i) / float(seg_count))
		var d1 := total_len * (float(i + 1) / float(seg_count))
		var p0 := curve.sample_baked(d0)
		var p1 := curve.sample_baked(d1)
		var delta := p1 - p0
		var seg_len := delta.length()
		if seg_len < 0.05:
			continue
		var mid := (p0 + p1) * 0.5
		var dir := delta / seg_len
		var up_ref := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.95 else Vector3.FORWARD
		var cs := CollisionShape3D.new()
		cs.name = "TriggerSeg_%02d" % i
		var box := BoxShape3D.new()
		box.size = Vector3(trigger_radius * 2.0, 0.72, seg_len + 0.16)
		cs.shape = box
		var basis := Transform3D(Basis.IDENTITY, mid).looking_at(mid + dir, up_ref).basis
		cs.transform = Transform3D(basis, mid)
		_trigger_area.add_child(cs)


static func create_from_points(
	world_points: PackedVector3Array,
	id: String,
	open_side: Vector3,
	mag_radius: float = 0.88,
	min_spd: float = 3.4
) -> GrindRail:
	var script_res := preload("res://scripts/world/grind_rail.gd")
	var rail := script_res.new() as GrindRail
	rail.name = id if not id.is_empty() else "GrindRail"
	rail.rail_id = id
	var h_open := Vector3(open_side.x, 0.0, open_side.z)
	rail.open_side_world = h_open.normalized() if h_open.length_squared() > 0.0001 else Vector3(1.0, 0.0, 0.0)
	rail.magnet_radius = mag_radius
	rail.min_grind_speed = min_spd

	var c := Curve3D.new()
	c.bake_interval = 0.15
	var n := world_points.size()
	for i in range(n):
		var p := world_points[i]
		var in_h := Vector3.ZERO
		var out_h := Vector3.ZERO
		if n >= 3:
			var p_prev := world_points[maxi(0, i - 1)]
			var p_next := world_points[mini(n - 1, i + 1)]
			var tan_h := p_next - p_prev
			if i == 0:
				in_h = Vector3.ZERO
				out_h = (p_next - p) * 0.25
			elif i == n - 1:
				in_h = -(p - p_prev) * 0.25
				out_h = Vector3.ZERO
			else:
				in_h = -tan_h * 0.22
				out_h = tan_h * 0.22
		c.add_point(p, in_h, out_h)
	rail.curve = c
	rail.rebuild_trigger_area()
	return rail


func get_rail_length() -> float:
	if curve == null:
		return 0.0
	return curve.get_baked_length()


func query_closest(world_pos: Vector3) -> Dictionary:
	if curve == null or curve.get_point_count() < 2:
		return {}
	var baked_len := curve.get_baked_length()
	if baked_len < 0.05:
		return {}
	var local_p := to_local(world_pos)
	var off := clampf(curve.get_closest_offset(local_p), 0.0, baked_len)
	var pt_world := to_global(curve.sample_baked(off))
	var off0 := clampf(off - 0.12, 0.0, baked_len)
	var off1 := clampf(off + 0.12, 0.0, baked_len)
	var tan_local := curve.sample_baked(off1) - curve.sample_baked(off0)
	var tan_world := global_basis * tan_local
	if tan_world.length_squared() < 0.00001:
		tan_world = Vector3.FORWARD
	else:
		tan_world = tan_world.normalized()
	return {
		"point": pt_world,
		"tangent": tan_world,
		"offset": off,
		"length": baked_len,
		"horiz_dist": Vector2(world_pos.x - pt_world.x, world_pos.z - pt_world.z).length(),
		"dy": world_pos.y - pt_world.y,
	}


func sample_at_offset(offset: float) -> Dictionary:
	if curve == null or curve.get_point_count() < 2:
		return {}
	var baked_len := curve.get_baked_length()
	if baked_len < 0.05:
		return {}
	var off := clampf(offset, 0.0, baked_len)
	var pt_world := to_global(curve.sample_baked(off))
	var off0 := clampf(off - 0.12, 0.0, baked_len)
	var off1 := clampf(off + 0.12, 0.0, baked_len)
	var tan_local := curve.sample_baked(off1) - curve.sample_baked(off0)
	var tan_world := global_basis * tan_local
	if tan_world.length_squared() < 0.00001:
		tan_world = Vector3.FORWARD
	else:
		tan_world = tan_world.normalized()
	return {
		"point": pt_world,
		"tangent": tan_world,
		"offset": off,
		"length": baked_len,
		"at_end": offset <= 0.04 or offset >= baked_len - 0.04,
	}
