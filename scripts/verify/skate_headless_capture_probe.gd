extends SceneTree
## Probe whether a headless/offscreen viewport can still save a PNG.


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	var main := packed.instantiate()
	root.add_child(main)
	current_scene = main
	for _i in range(24):
		await process_frame
	var img := root.get_viewport().get_texture().get_image()
	var path := ProjectSettings.globalize_path("res://screenshots/realism/skate_headless_probe.png")
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if img == null:
		print("PROBE_IMAGE_NULL")
		quit(2)
		return
	print("PROBE_SIZE ", img.get_width(), "x", img.get_height(), " format=", img.get_format())
	var mid := img.get_pixel(img.get_width() / 2, img.get_height() / 2)
	var acc := 0.0
	var samples := 0
	for y in range(0, img.get_height(), 40):
		for x in range(0, img.get_width(), 40):
			var c := img.get_pixel(x, y)
			acc += c.r + c.g + c.b
			samples += 1
	print("PROBE_MID ", mid, " MEAN ", acc / maxf(float(samples), 1.0))
	img.save_png(path)
	print("PROBE_SAVED ", path)
	quit(0)
