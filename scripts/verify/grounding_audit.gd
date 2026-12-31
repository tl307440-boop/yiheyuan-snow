extends SceneTree
## Generalized grounding & structural support audit for res://scenes/main.tscn.
## Checks that every prop in TourLightingManager, B3LandmarkProps, MarbleBoatPier (lamps),
## and PentatonicTrack (hanging lanterns) is physically grounded or supported with zero floating!

const MAIN_SCENE_PATH := "res://scenes/main.tscn"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := ResourceLoader.load(MAIN_SCENE_PATH) as PackedScene
	if packed == null:
		push_error("Cannot load main.tscn")
		quit(1)
		return
	var scene := packed.instantiate()
	root.add_child(scene)
	current_scene = scene
	for _i in range(4):
		await physics_frame
	for _i in range(3):
		await process_frame

	var space := root.get_world_3d().direct_space_state
	var ok_cnt := 0
	var float_cnt := 0
	var unsupp_cnt := 0

	# 1. Ground-resting props: TourLightingManager LandmarkStands, B3LandmarkProps, MarbleBoatPier lamps
	var prop_nodes: Array[Node3D] = []
	var tour := scene.get_node_or_null("TourLightingManager")
	if tour != null:
		for ch in tour.get_children():
			if ch is Node3D and String(ch.name).begins_with("LandmarkStand_"):
				prop_nodes.append(ch as Node3D)

	var b3 := scene.get_node_or_null("B3LandmarkProps")
	if b3 != null:
		for ch in b3.get_children():
			if ch is Node3D and (String(ch.name).begins_with("ImperialStreetLamp_") or ch.name == "B3BronzeOx" or ch.name == "B3PaifangGateway"):
				prop_nodes.append(ch as Node3D)

	var pier := scene.get_node_or_null("MarbleBoatPier")
	if pier != null:
		var gen := pier.get_node_or_null("GeneratedMarbleBoatPier")
		if gen != null:
			for ch in gen.get_children():
				if ch is Node3D and String(ch.name).begins_with("PierLampStand_"):
					prop_nodes.append(ch as Node3D)

	for node in prop_nodes:
		var exclude_rids := _collect_rids(node)
		var pos := node.global_position
		var ground_hit := _ray_down(space, Vector3(pos.x, pos.y + 3.5, pos.z), pos.y - 3.5, exclude_rids)
		if ground_hit.is_empty():
			float_cnt += 1
			print("NO_GROUND | %s | pos=%s" % [node.name, str(pos)])
			continue
		var gy := float((ground_hit["position"] as Vector3).y)
		var min_y := _subtree_min_y(node, ["snowcontactcollar", "lampchambercore", "lamppapercore", "landmarkwarmlight", "streetlamplight"])
		var gap := min_y - gy
		var extra_ok := true
		if node.name == "LandmarkStand_3_lake_bridge_head":
			var hit_col := String((ground_hit["collider"] as Node).name)
			if gy <= -1.0 or not hit_col.contains("Shoal"):
				extra_ok = false
				unsupp_cnt += 1
				print("BARE_ICE_LANDMARK | %s | ground_y=%.3f collider=%s" % [node.name, gy, hit_col])
		if gap > 0.012:
			float_cnt += 1
			print("FLOATING | %s | min_y=%.3f ground_y=%.3f gap=+%.3f" % [node.name, min_y, gy, gap])
		elif extra_ok:
			ok_cnt += 1
			print("OK_PROP | %s | min_y=%.3f ground_y=%.3f embed=%.3f" % [node.name, min_y, gy, gy - min_y])

	# 2. PentatonicTrack: verify every lantern is physically hung on a grounded wooden stand in PentatonicLanternStands_MM
	var track := scene.get_node_or_null("PentatonicTrack")
	if track == null:
		unsupp_cnt += 1
		print("MISSING_PENTATONIC_TRACK")
	else:
		var mmi := track.get_node_or_null("PentatonicLanternStands_MM") as MultiMeshInstance3D
		if mmi == null or mmi.multimesh == null or mmi.multimesh.mesh == null:
			unsupp_cnt += 1
			print("UNSUPPORTED | PentatonicTrack missing PentatonicLanternStands_MM")
		else:
			var mm := mmi.multimesh
			var post_aabb := mm.mesh.get_aabb()
			var lanterns: Array[Node3D] = []
			for ch in track.get_children():
				if ch is Node3D and String(ch.name).begins_with("IceLantern_"):
					lanterns.append(ch as Node3D)
			if lanterns.size() != mm.instance_count:
				unsupp_cnt += 1
				print("COUNT_MISMATCH | lanterns=%d posts=%d" % [lanterns.size(), mm.instance_count])
			for i in range(mini(lanterns.size(), mm.instance_count)):
				var ln := lanterns[i]
				var pxf := mmi.global_transform * mm.get_instance_transform(i)
				var post_foot_world := pxf * Vector3(0.34, post_aabb.position.y, 0.0)
				var post_hook_world := pxf * Vector3(0.0, 1.60, 0.0)
				var hit := _ray_down(space, Vector3(post_foot_world.x, pxf.origin.y + 1.5, post_foot_world.z), pxf.origin.y - 2.5, [])
				if hit.is_empty():
					float_cnt += 1
					print("NO_POST_GROUND | %s | post=%s" % [ln.name, str(pxf.origin)])
					continue
				var gy := float((hit["position"] as Vector3).y)
				var foot_gap := post_foot_world.y - gy
				var hook_dist := post_hook_world.distance_to(ln.global_position)
				if foot_gap > 0.01:
					float_cnt += 1
					print("FLOATING_POST | %s | foot_y=%.3f ground_y=%.3f gap=+%.3f" % [ln.name, post_foot_world.y, gy, foot_gap])
				elif hook_dist > 0.12:
					unsupp_cnt += 1
					print("DETACHED_HOOK | %s | hook_dist=%.3f" % [ln.name, hook_dist])
				else:
					ok_cnt += 1

	# 3. Verify Qingyanfang BoatRideController is removed
	if pier != null and pier.find_child("BoatRideController", true, false) != null:
		unsupp_cnt += 1
		print("BOAT_RIDE_STILL_PRESENT")

	print("GROUNDING_AUDIT_SUMMARY OK=%d FLOATING=%d UNSUPPORTED=%d" % [ok_cnt, float_cnt, unsupp_cnt])
	quit(0 if (float_cnt == 0 and unsupp_cnt == 0) else 1)


func _collect_rids(node: Node) -> Array[RID]:
	var rids: Array[RID] = []
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is CollisionObject3D:
			rids.append((cur as CollisionObject3D).get_rid())
		for ch in cur.get_children():
			stack.append(ch)
	return rids


func _ray_down(space: PhysicsDirectSpaceState3D, from_p: Vector3, to_y: float, exclude: Array[RID]) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from_p, Vector3(from_p.x, to_y, from_p.z))
	q.collision_mask = 1
	q.exclude = exclude
	return space.intersect_ray(q)


func _subtree_min_y(node: Node, ignore_tokens: Array[String]) -> float:
	var mn := INF
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D and (cur as MeshInstance3D).visible and (cur as MeshInstance3D).mesh != null:
			var low := String(cur.name).to_lower()
			var skip := false
			for tok in ignore_tokens:
				if low.contains(tok):
					skip = true
					break
			if not skip:
				var mi := cur as MeshInstance3D
				var aabb := mi.mesh.get_aabb()
				var xf := mi.global_transform
				for c: Vector3 in [
					Vector3(aabb.position.x, aabb.position.y, aabb.position.z),
					Vector3(aabb.end.x, aabb.position.y, aabb.position.z),
					Vector3(aabb.position.x, aabb.position.y, aabb.end.z),
					Vector3(aabb.end.x, aabb.position.y, aabb.end.z),
					Vector3(aabb.position.x, aabb.end.y, aabb.position.z),
					Vector3(aabb.end.x, aabb.end.y, aabb.position.z),
					Vector3(aabb.position.x, aabb.end.y, aabb.end.z),
					Vector3(aabb.end.x, aabb.end.y, aabb.end.z),
				]:
					var wy: float = (xf * c).y
					if wy < mn:
						mn = wy
		for ch in cur.get_children():
			stack.append(ch)
	return mn
