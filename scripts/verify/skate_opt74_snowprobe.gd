extends SceneTree
## Find skateable packed-snow points on lake ice.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
const IceSurface := preload("res://scripts/world/ice_surface_query.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load(MAIN_SCENE_PATH) as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(24):
		await process_frame
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.set_movement_enabled(true)
	var probes: Array[Vector3] = []
	for x in [-2.4, -0.8, 0.6, 2.0, 3.2, 7.4, 8.2, 8.8]:
		for z in [-70.2, -71.0, -71.8, -72.6, -73.4, -64.8, -63.6, -62.4]:
			probes.append(Vector3(x, -1.12, z))
	for x in [6.4, 7.0, 7.4]:
		for z in [-30.0, -36.0, -42.0, -48.0]:
			probes.append(Vector3(x, -1.12, z))
	for p in probes:
		var mask := IceSurface.snow_mask_at(p.x, p.z)
		print("MASK ", p.x, ",", p.z, " ", mask)
		if mask < 0.50:
			continue
		player.global_position = p
		player.velocity = Vector3(0.0, 0.0, -4.6)
		if skate != null:
			skate.walk_tick_query()
			if not skate.is_skating():
				skate.try_mount()
			skate.mode = SkateStateModule.Mode.GLIDE
		for _i in range(4):
			await physics_frame
			await process_frame
		var hits := player.get_slide_collision_count()
		var names: PackedStringArray = []
		for i in hits:
			var col := player.get_slide_collision(i)
			if col != null and col.get_collider() is Node:
				names.append(String((col.get_collider() as Node).name))
		print("  RIDE hits=", hits, " ", ",".join(names), " vel=", player.velocity, " y=", player.global_position.y, " ice=", skate.on_ice if skate else false, " snow=", skate.snow_mask if skate else -1)
	print("SNOWPROBE_DONE")
	quit(0)
