extends SceneTree
## Terrain3D API probe: print property defaults for distant-hills pilot configuration.

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var t := Terrain3D.new()
	root.add_child(t)
	for p in ["collision_mode", "vertex_spacing", "mesh_lods", "mesh_size", "region_size",
			"tessellation_level", "cull_margin", "free_editor_textures", "cast_shadows",
			"collision_layer", "collision_mask", "render_layers", "clipmap_target", "light_target"]:
		print("T3D.", p, " = ", t.get(p))
	var m := Terrain3DMaterial.new()
	for p in ["world_background", "auto_shader_enabled", "dual_scaling_enabled", "macro_variation_enabled",
			"projection_enabled", "displacement_scale", "shader_override_enabled",
			"texture_filtering", "max_regions", "show_checkered", "show_contours"]:
		var found := false
		for prop in m.get_property_list():
			if prop["name"] == p:
				found = true
				break
		if found:
			print("MAT.", p, " = ", m.get(p))
		else:
			print("MAT.", p, " = <absent>")
	print("DATA region_count=", t.data.get_region_count())
	print("REGION_SIZE hint=", _prop_hint(t, "region_size"))
	print("COLLISION hint=", _prop_hint(t, "collision_mode"))
	t.queue_free()
	quit(0)

func _prop_hint(obj: Object, prop: String) -> String:
	for p in obj.get_property_list():
		if p["name"] == prop:
			return str(p.get("hint_string", ""))
	return "<absent>"