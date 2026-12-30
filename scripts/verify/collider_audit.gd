extends SceneTree
## Headless automated static-collider audit for walkable areas of res://scenes/main.tscn.
## Checks StaticBody3D Coverage (>= 85% XZ overlap, vertical obstacle reach) against
## columns, balustrades, stone lions, rocks/boulders, willow trunks, snowman, and pier structures.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
const AUDIT_ROOTS := ["LongCorridor", "BridgeApproach", "LakesidePromenade", "MarbleBoatPier", "SnowmanSpot", "TourLightingManager"]

const OBSTACLE_TOKENS := [
	"column", "lion", "balustrade", "rail", "bench", "rock", "boulder",
	"taihu", "willow", "trunk", "snowman", "marbleboat", "boat", "pillar", "post", "wall", "parapet", "landmarklampstand"
]
const IGNORE_TOKENS := [
	"shadowprox", "veil", "leaf", "leaves", "foliage", "canopy", "roof", "tile", "eave",
	"icicle", "lantern", "frieze", "beam", "rafter", "ceiling", "coffered", "finial",
	"lattice", "fretwork", "drift", "floor", "deck", "snow", "slab", "stair", "embankment",
	"pier", "lake", "water", "arch", "vault"
]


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

	# Ensure snowman stage >= 1 for static collider audit
	var sm := scene.get_node_or_null("SnowmanSpot")
	if sm != null and sm.has_method("set_stage") and sm.has_method("get_stage") and int(sm.call("get_stage")) == 0:
		sm.call("set_stage", 5, false, false)
		await physics_frame

	var colliders: Array[AABB] = []
	_collect_colliders(scene, colliders)
	print("AUDIT_STATIC_COLLIDERS_TOTAL=%d" % colliders.size())

	var visuals: Array[Dictionary] = []
	for rname in AUDIT_ROOTS:
		var node := scene.get_node_or_null(rname)
		if node != null:
			_collect_obstacle_visuals(node, visuals)

	var ok_cnt := 0
	var under_cnt := 0
	var miss_cnt := 0
	for vis in visuals:
		var aabb: AABB = vis["aabb"]
		var label: String = vis["name"]
		var res := _measure_coverage(aabb, colliders)
		var cov: float = res["cov"]
		if cov >= 0.85:
			ok_cnt += 1
		elif cov > 0.0:
			under_cnt += 1
			print("UNDERSIZED %.2f | %s | pos=(%.2f, %.2f, %.2f) size=(%.2f, %.2f, %.2f) best_col_size=(%.2f, %.2f, %.2f)" % [
				cov, label, aabb.position.x + aabb.size.x * 0.5, aabb.position.y, aabb.position.z + aabb.size.z * 0.5,
				aabb.size.x, aabb.size.y, aabb.size.z,
				float(res["bw"]), float(res["bh"]), float(res["bd"])
			])
		else:
			miss_cnt += 1
			print("MISSING 0.00 | %s | pos=(%.2f, %.2f, %.2f) size=(%.2f, %.2f, %.2f)" % [
				label, aabb.position.x + aabb.size.x * 0.5, aabb.position.y, aabb.position.z + aabb.size.z * 0.5,
				aabb.size.x, aabb.size.y, aabb.size.z
			])

	print("COLLIDER_AUDIT_SUMMARY OK=%d UNDERSIZED=%d MISSING=%d TOTAL=%d" % [ok_cnt, under_cnt, miss_cnt, visuals.size()])
	quit(0 if (under_cnt == 0 and miss_cnt == 0) else 1)


func _collect_colliders(node: Node, out: Array[AABB]) -> void:
	if node is StaticBody3D:
		var sb := node as StaticBody3D
		if (sb.collision_layer & 1) != 0:
			for child in sb.get_children():
				if child is CollisionShape3D:
					var cs := child as CollisionShape3D
					if not cs.disabled and cs.shape != null:
						var local_aabb := _shape_local_aabb(cs.shape)
						var world_aabb := _transform_aabb(cs.global_transform, local_aabb)
						# Keep colliders that rise above ground/floor slabs (>= 0.20m vertical span)
						if world_aabb.size.y >= 0.12:
							out.append(world_aabb)
	for c in node.get_children():
		_collect_colliders(c, out)


func _shape_local_aabb(sh: Shape3D) -> AABB:
	if sh is BoxShape3D:
		var s := (sh as BoxShape3D).size
		return AABB(-s * 0.5, s)
	if sh is SphereShape3D:
		var r := (sh as SphereShape3D).radius
		return AABB(Vector3(-r, -r, -r), Vector3(r, r, r) * 2.0)
	if sh is CylinderShape3D:
		var cy := sh as CylinderShape3D
		return AABB(Vector3(-cy.radius, -cy.height * 0.5, -cy.radius), Vector3(cy.radius * 2.0, cy.height, cy.radius * 2.0))
	if sh is CapsuleShape3D:
		var cp := sh as CapsuleShape3D
		return AABB(Vector3(-cp.radius, -cp.height * 0.5, -cp.radius), Vector3(cp.radius * 2.0, cp.height, cp.radius * 2.0))
	var dbg := sh.get_debug_mesh()
	if dbg != null:
		return dbg.get_aabb()
	return AABB()


func _transform_aabb(xf: Transform3D, aabb: AABB) -> AABB:
	var corners := [
		Vector3(aabb.position.x, aabb.position.y, aabb.position.z),
		Vector3(aabb.end.x, aabb.position.y, aabb.position.z),
		Vector3(aabb.position.x, aabb.end.y, aabb.position.z),
		Vector3(aabb.end.x, aabb.end.y, aabb.position.z),
		Vector3(aabb.position.x, aabb.position.y, aabb.end.z),
		Vector3(aabb.end.x, aabb.position.y, aabb.end.z),
		Vector3(aabb.position.x, aabb.end.y, aabb.end.z),
		Vector3(aabb.end.x, aabb.end.y, aabb.end.z),
	]
	var mn := Vector3(INF, INF, INF)
	var mx := Vector3(-INF, -INF, -INF)
	for p: Vector3 in corners:
		var wp: Vector3 = xf * p
		mn = mn.min(wp)
		mx = mx.max(wp)
	return AABB(mn, mx - mn)


func _is_obstacle_name(node_path: String) -> bool:
	var low := node_path.to_lower()
	for ig in IGNORE_TOKENS:
		if low.contains(ig) and not (low.contains("balustrade") or low.contains("bridgestonelion") or low.contains("scannedrocks") or low.contains("bench") or low.contains("rail") or low.contains("landmarklampstand")):
			return false
	if low.contains("shadowprox") or low.contains("willowveil"):
		return false
	for tok in OBSTACLE_TOKENS:
		if low.contains(tok):
			return true
	return false


func _collect_obstacle_visuals(node: Node, out: Array[Dictionary]) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.visible and mi.mesh != null:
			var nname := String(mi.name)
			var pname := String(mi.get_parent().name) if mi.get_parent() != null else ""
			var tag := "%s/%s" % [pname, nname]
			if _is_obstacle_name(tag):
				var wa := _transform_aabb(mi.global_transform, mi.mesh.get_aabb())
				if tag.to_lower().contains("willow") or tag.to_lower().contains("wintertree"):
					wa = _mesh_slice_aabb(mi, 0.15, 1.75)
				elif tag.to_lower().contains("landmarklampstand"):
					wa = _mesh_slice_aabb(mi, 0.05, 1.55)
				# Only audit player-height obstacles (base <= 1.8m, extends >= 0.28m above y=0 or base)
				if wa.size.length_squared() > 0.001 and wa.position.y <= 1.8 and wa.end.y >= 0.25 and wa.size.x < 40.0 and wa.size.z < 40.0:
					out.append({"name": tag, "aabb": wa})
	elif node is MultiMeshInstance3D:
		var mmi := node as MultiMeshInstance3D
		if mmi.visible and mmi.multimesh != null and mmi.multimesh.mesh != null:
			var nname := String(mmi.name)
			if _is_obstacle_name(nname):
				var local_a := mmi.multimesh.mesh.get_aabb()
				for i in range(mmi.multimesh.instance_count):
					var xf := mmi.global_transform * mmi.multimesh.get_instance_transform(i)
					var wa := _transform_aabb(xf, local_a)
					if wa.position.y <= 1.8 and wa.end.y >= 0.25:
						out.append({"name": "%s#%02d" % [nname, i], "aabb": wa})
	for c in node.get_children():
		_collect_obstacle_visuals(c, out)


func _mesh_slice_aabb(mi: MeshInstance3D, y_min: float, y_max: float) -> AABB:
	var m := mi.mesh
	if m == null:
		return AABB()
	var xf := mi.global_transform
	var mn := Vector3(INF, INF, INF)
	var mx := Vector3(-INF, -INF, -INF)
	var count := 0
	for s in range(m.get_surface_count()):
		var arr := m.surface_get_arrays(s)
		if arr.size() <= Mesh.ARRAY_VERTEX:
			continue
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		for v: Vector3 in verts:
			var w: Vector3 = xf * v
			if w.y >= y_min and w.y <= y_max:
				mn = mn.min(w)
				mx = mx.max(w)
				count += 1
	if count == 0:
		return AABB()
	return AABB(mn, mx - mn)


func _measure_coverage(vis: AABB, colliders: Array[AABB]) -> Dictionary:
	# Sample 5x5 XZ grid over obstacle footprint intersecting walkable player slice [vis.y + 0.12 .. vis.y + 1.55]
	var y_lo := maxf(vis.position.y + 0.12, 0.16)
	var y_hi := minf(vis.end.y - 0.05, vis.position.y + 1.55)
	if y_hi <= y_lo:
		y_hi = y_lo + 0.15
	var hits := 0
	var total := 25
	var bw := 0.0
	var bh := 0.0
	var bd := 0.0
	for ix in range(5):
		var tx := (float(ix) + 0.5) / 5.0
		var px := lerpf(vis.position.x, vis.end.x, tx)
		for iz in range(5):
			var tz := (float(iz) + 0.5) / 5.0
			var pz := lerpf(vis.position.z, vis.end.z, tz)
			var covered := false
			for col in colliders:
				if px >= col.position.x - 0.04 and px <= col.end.x + 0.04 and pz >= col.position.z - 0.04 and pz <= col.end.z + 0.04:
					if col.end.y >= y_lo and col.position.y <= y_hi:
						covered = true
						bw = maxf(bw, col.size.x)
						bh = maxf(bh, col.size.y)
						bd = maxf(bd, col.size.z)
						break
			if covered:
				hits += 1
	return {"cov": float(hits) / float(total), "bw": bw, "bh": bh, "bd": bd}
