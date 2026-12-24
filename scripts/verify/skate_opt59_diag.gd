extends SceneTree
## Dump pigeon candidates, Mixamo source motion, robe mesh facts.

const PATHS := [
	"res://assets/models/creatures/city_pigeon.glb",
	"res://assets/models/creatures/_candidates/city_pigeon_redownload.glb",
	"res://assets/models/creatures/_candidates/innerscene_urban_pigeon.glb",
]


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for path in PATHS:
		_dump_glb(String(path))
	for clip in ["skate_idle", "skate_kickflip", "skate_ollie", "skate_grind"]:
		_dump_mixamo("res://assets/animations/mixamo/%s.glb" % clip)
	quit(0)


func _dump_glb(path: String) -> void:
	print("==== ", path, " exists=", ResourceLoader.exists(path))
	if not ResourceLoader.exists(path):
		return
	var packed := load(path) as PackedScene
	if packed == null:
		print("LOAD_FAIL")
		return
	var inst := packed.instantiate()
	_walk(inst, Transform3D.IDENTITY, 0)
	inst.free()


func _walk(node: Node, xf: Transform3D, depth: int) -> void:
	if node is Node3D:
		xf = xf * (node as Node3D).transform
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var mesh := mi.mesh
		print("MESH ", mi.name, " surfaces=", mesh.get_surface_count() if mesh else 0)
		if mesh != null:
			var aabb := xf * mesh.get_aabb()
			print("  AABB pos=", aabb.position, " size=", aabb.size)
			for s in mesh.get_surface_count():
				var arrays: Array = mesh.surface_get_arrays(s)
				var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
				var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
				var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
				print("  SURF ", s, " verts=", verts.size(), " idx=", idx.size(), " n=", norms.size(), " uv=", uvs.size())
				var mat := mi.get_active_material(s)
				print("  MAT ", mat)
				if mat is BaseMaterial3D:
					var bm := mat as BaseMaterial3D
					print("    albedo=", bm.albedo_texture, " nmap=", bm.normal_texture, " metal=", bm.metallic, " rough=", bm.roughness)
	for child in node.get_children():
		_walk(child, xf, depth + 1)


func _dump_mixamo(path: String) -> void:
	print("==== MIXAMO ", path)
	if not ResourceLoader.exists(path):
		print("MISSING")
		return
	var packed := load(path) as PackedScene
	var inst := packed.instantiate()
	get_root().add_child(inst)
	var player := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var skel := inst.find_child("Skeleton3D", true, false) as Skeleton3D
	if player == null or skel == null:
		print("NO_PLAYER_OR_SKEL")
		inst.queue_free()
		return
	print("ANIMS ", player.get_animation_list())
	print("BONES ", skel.get_bone_count())
	if skel.get_bone_count() > 0:
		print("BONE0 ", skel.get_bone_name(0), " BONE1 ", skel.get_bone_name(1) if skel.get_bone_count() > 1 else "")
	for anim_name in player.get_animation_list():
		var anim := player.get_animation(anim_name)
		print(" CLIP ", anim_name, " len=", anim.length, " tracks=", anim.get_track_count())
		var moving := 0
		for t in anim.get_track_count():
			if anim.track_get_key_count(t) > 1:
				moving += 1
		print("  MOVING_TRACKS ", moving, " / ", anim.get_track_count())
		if anim.get_track_count() > 0:
			print("  TRACK0 ", anim.track_get_path(0), " keys=", anim.track_get_key_count(0))
			print("  TRACK1 ", anim.track_get_path(mini(1, anim.get_track_count() - 1)), " keys=", anim.track_get_key_count(mini(1, anim.get_track_count() - 1)))
		player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		player.play(anim_name)
		var samples := [0.0, 0.25, 0.5, 0.75, 0.98]
		for u in samples:
			player.seek(float(u) * anim.length, true)
			player.advance(0.0)
			skel.force_update_all_bone_transforms()
			var parts: PackedStringArray = PackedStringArray()
			for bone in ["Hips", "LeftFoot", "RightFoot", "LeftHand", "RightHand", "LeftArm", "Spine1"]:
				var i := skel.find_bone(bone)
				if i < 0:
					i = skel.find_bone("mixamorig:" + bone)
				if i >= 0:
					var p := skel.get_bone_global_pose(i).origin
					parts.append("%s=(%.2f,%.2f,%.2f)" % [bone, p.x, p.y, p.z])
			print("  t=", u, " ", " ".join(parts))
	inst.free()
