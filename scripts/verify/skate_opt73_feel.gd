extends SceneTree
## Coast speed on bare ice vs packed shore snow.

const MAIN_SCENE_PATH := "res://scenes/main.tscn"
const IceSurface := preload("res://scripts/world/ice_surface_query.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load(MAIN_SCENE_PATH) as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(28):
		await process_frame
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	player.set_movement_enabled(true)
	var ice_left := await _coast(player, skate, Vector3(5.0, -1.12, -74.2), 0.85)
	var snow_left := await _coast(player, skate, Vector3(8.2, -1.12, -70.2), 0.85)
	print("FEEL_ICE_MASK ", IceSurface.snow_mask_at(5.0, -74.2), " SPEED_LEFT ", ice_left, " DRAG ", skate.ice_drag if skate else -1)
	print("FEEL_SNOW_MASK ", IceSurface.snow_mask_at(8.2, -70.2), " SPEED_LEFT ", snow_left, " SNOW_LIVE ", skate.snow_mask if skate else -1, " DRAG ", skate.snow_drag if skate else -1)
	print("FEEL_RATIO ", ice_left / maxf(snow_left, 0.001))
	if ice_left < 3.2:
		push_error("bare ice coast died too fast")
	if snow_left > ice_left * 0.42:
		push_error("packed snow did not slow the board enough")
	if snow_left < 0.35:
		push_error("packed snow drag is so high the board cannot crawl")
	print("FEEL73_DONE")
	quit(0)


func _coast(player: WalkerController, skate: SkateStateModule, pos: Vector3, seconds: float) -> float:
	player.global_position = pos
	player.velocity = Vector3.ZERO
	if skate != null:
		skate.walk_tick_query()
		if not skate.is_skating():
			skate.try_mount()
	for _i in range(8):
		await physics_frame
		await process_frame
	if skate != null:
		skate.mode = SkateStateModule.Mode.GLIDE
	player.velocity = Vector3(0.0, 0.0, -5.2)
	var frames := int(round(seconds * 60.0))
	for j in range(frames):
		if skate != null:
			skate.mode = SkateStateModule.Mode.GLIDE
		player.global_position.x = pos.x
		player.global_position.z = pos.z
		await physics_frame
		await process_frame
		if j == 0 or j == frames - 1:
			var hit := ""
			if player.get_slide_collision_count() > 0:
				var col := player.get_slide_collision(0)
				if col != null and col.get_collider() is Node:
					hit = String((col.get_collider() as Node).name)
			print("COAST ", pos, " f=", j, " mode=", skate.mode if skate else -1, " ice=", skate.on_ice if skate else false, " snow=", skate.snow_mask if skate else -1, " vel=", player.velocity, " hits=", player.get_slide_collision_count(), " hit=", hit, " stroll=", player.stroll_speed)
	return Vector2(player.velocity.x, player.velocity.z).length()
