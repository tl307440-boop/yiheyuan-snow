extends SceneTree
## Fill pigeon atlas UV gutters and bake a stronger plumage normal.


func _initialize() -> void:
	var src_diff := "res://assets/models/creatures/city_pigeon_diffuse.jpg"
	if ResourceLoader.exists("res://assets/models/creatures/city_pigeon_diffuse_clean.png"):
		src_diff = "res://assets/models/creatures/city_pigeon_diffuse_clean.png"
	var tex := load(src_diff) as Texture2D
	if tex == null:
		push_error("pigeon diffuse missing")
		quit(1)
		return
	var img := tex.get_image()
	if img == null:
		push_error("pigeon diffuse image missing")
		quit(1)
		return
	img.convert(Image.FORMAT_RGBA8)
	var w := img.get_width()
	var h := img.get_height()
	var filled: Image = img.duplicate()
	for _pass in range(20):
		var nxt: Image = filled.duplicate()
		var changed := 0
		for y in h:
			for x in w:
				if not _is_gutter(filled.get_pixel(x, y)):
					continue
				var acc := Color(0, 0, 0, 0)
				var n := 0
				for oy in range(-1, 2):
					for ox in range(-1, 2):
						if ox == 0 and oy == 0:
							continue
						var sx := clampi(x + ox, 0, w - 1)
						var sy := clampi(y + oy, 0, h - 1)
						var c := filled.get_pixel(sx, sy)
						if _is_gutter(c):
							continue
						acc += c
						n += 1
				if n > 0:
					acc /= float(n)
					acc.a = 1.0
					nxt.set_pixel(x, y, acc)
					changed += 1
		filled = nxt
		if changed == 0:
			break
	var out_diff := ProjectSettings.globalize_path("res://assets/models/creatures/city_pigeon_diffuse_feather.png")
	filled.save_png(out_diff)

	var nimg := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var l := _luma(filled.get_pixel(x, y))
			var lx := _luma(filled.get_pixel(mini(x + 1, w - 1), y)) - _luma(filled.get_pixel(maxi(x - 1, 0), y))
			var ly := _luma(filled.get_pixel(x, mini(y + 1, h - 1))) - _luma(filled.get_pixel(x, maxi(y - 1, 0)))
			var vane := sin(float(x) * 0.37 + float(y) * 0.11 + l * 8.0) * 0.08
			var nx := clampf(-lx * 3.4 + vane, -1.0, 1.0)
			var ny := clampf(-ly * 3.4, -1.0, 1.0)
			var nz := sqrt(maxf(0.05, 1.0 - nx * nx * 0.55 - ny * ny * 0.55))
			nimg.set_pixel(x, y, Color(nx * 0.5 + 0.5, ny * 0.5 + 0.5, nz * 0.5 + 0.5, 1.0))
	var out_n := ProjectSettings.globalize_path("res://assets/models/creatures/city_pigeon_normal_plumage.png")
	nimg.save_png(out_n)
	print("PIGEON_MAPS ", out_diff, " ", out_n)
	quit(0)


func _is_gutter(c: Color) -> bool:
	return c.r > 0.38 and c.r > c.g * 1.12 and c.r > c.b * 1.10 and (c.r - maxf(c.g, c.b)) > 0.06


func _luma(c: Color) -> float:
	return c.r * 0.299 + c.g * 0.587 + c.b * 0.114
