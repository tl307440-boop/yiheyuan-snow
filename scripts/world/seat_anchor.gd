@tool
class_name SeatAnchor
extends Marker3D
## Reusable world seat anchor for Long Corridor Meirenkao benches and End Pavilion seating.
## Registers in the `"seat_anchors"` group and preserves through LongCorridor static batching.

@export var seat_id: String = ""
@export var seat_label: String = "长廊美人靠"
@export var prompt_text: String = "[E] 坐下赏雪 · 聆听《发如雪》"
@export var seat_height: float = 0.6575
@export var use_look_target_world: bool = true
@export var look_target_world: Vector3 = Vector3(168.0, 20.0, -295.0)
@export var camera_orbit_local: Vector3 = Vector3(-1.35, 0.36, -1.85)
@export var is_pavilion: bool = false


func _ready() -> void:
	if not is_in_group("seat_anchors"):
		add_to_group("seat_anchors")


func get_facing_yaw() -> float:
	var fwd := -global_transform.basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.0001:
		return 0.0
	fwd = fwd.normalized()
	return atan2(-fwd.x, -fwd.z)


func to_spot_dict() -> Dictionary:
	var target := look_target_world
	if not use_look_target_world:
		var fwd := -global_transform.basis.z
		target = global_position + Vector3(0.0, seat_height + 0.58, 0.0) + fwd.normalized() * 60.0
	return {
		"id": seat_id if not seat_id.is_empty() else String(name),
		"position": global_position,
		"facing_yaw": get_facing_yaw(),
		"seat_height": seat_height,
		"look_target": target,
		"camera_orbit_local": camera_orbit_local,
		"label": seat_label,
		"prompt": prompt_text,
		"is_pavilion": is_pavilion,
	}
