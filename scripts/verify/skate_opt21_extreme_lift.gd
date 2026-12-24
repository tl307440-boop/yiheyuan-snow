extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(12):
		await process_frame
	var hud := main.get_node_or_null("MinimalHUD")
	if hud is CanvasLayer:
		(hud as CanvasLayer).visible = false
	var player := main.get_node_or_null("PlayerWalker") as WalkerController
	var skate := player.get_node_or_null("SkateStateModule") as SkateStateModule
	var flock := main.find_child("LakeFlock", true, false)
	if flock is Node3D:
		(flock as Node3D).visible = false
	player.global_position = Vector3(5.0, -1.12, -74.2)
	player.set_third_person(true)
	skate.walk_tick_query()
	skate.try_mount()
	for _j in range(20):
		await physics_frame
		await process_frame

	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode cull_disabled, unshaded;
uniform float skate_clear = 1.0;
void vertex() {
	if (skate_clear > 0.5 && VERTEX.y < 0.45) {
		VERTEX.y += 0.28;
	}
}
void fragment() {
	ALBEDO = vec3(0.72, 0.55, 0.86);
}
"""
	var sm := ShaderMaterial.new()
	sm.shader = shader
	sm.set_shader_parameter("skate_clear", 1.0)
	var mi := player.find_child("WinterWalker", true, false) as MeshInstance3D
	if mi != null and mi.mesh != null:
		for s in mi.mesh.get_surface_count():
			mi.set_surface_override_material(s, sm)

	var qa := Camera3D.new()
	qa.fov = 32.0
	main.add_child(qa)
	qa.global_position = player.global_position + Vector3(1.35, 0.72, 1.55)
	qa.look_at(player.global_position + Vector3(0.0, 0.55, 0.0), Vector3.UP)
	qa.current = true
	for _k in range(12):
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png("D:/godot/颐和园/screenshots/realism/skate_opt21_extreme_lift.png")
	print("EXTREME_LIFT_DONE")
	quit(0)
