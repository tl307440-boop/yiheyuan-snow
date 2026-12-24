extends SceneTree
## Fill mint-atlas gutter pink so pigeon UVs stop bleeding clay-magenta at seams.

const SRC := "res://assets/models/creatures/city_pigeon_diffuse.jpg"
const DST := "res://assets/models/creatures/city_pigeon_diffuse_clean.png"


func _initialize() -> void:
	var tex := load(SRC) as Texture2D
	if tex == null:
		push_error("failed to load pigeon atlas")
		quit(1)
		return
	var img := tex.get_image()
	if img == null:
		push_error("pigeon atlas has no image")
		quit(1)
		return
	img.convert(Image.FORMAT_RGBA8)
	var w := img.get_width()
	var h := img.get_height()
	var filled := 0
	for radius in [2, 4, 8, 14, 22]:
		var copy := img.duplicate()
		for y in range(h):
			for x in range(w):
				var c: Color = copy.get_pixel(x, y)
				if not _is_gutter(c):
					continue
				var acc := Color(0, 0, 0, 0)
				var n := 0
				for oy in range(-radius, radius + 1, maxi(radius / 3, 1)):
					for ox in range(-radius, radius + 1, maxi(radius / 3, 1)):
						if ox == 0 and oy == 0:
							continue
						var sx := clampi(x + ox, 0, w - 1)
						var sy := clampi(y + oy, 0, h - 1)
						var s: Color = copy.get_pixel(sx, sy)
						if _is_gutter(s):
							continue
						acc += s
						n += 1
				if n > 0:
					img.set_pixel(x, y, acc / float(n))
					filled += 1
	img.save_png(ProjectSettings.globalize_path(DST))
	print("PIGEON_ATLAS_CLEAN filled=", filled, " size=", w, "x", h)
	quit(0)


func _is_gutter(c: Color) -> bool:
	return c.r > 0.52 and c.b > 0.34 and c.g < 0.68 and (c.r - c.g) > 0.12 and (c.r - c.b) > -0.04
