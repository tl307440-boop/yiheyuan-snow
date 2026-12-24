extends SceneTree
## Build a dielectric feather normal from the cleaned pigeon albedo.
## The authored GLB normal is almost flat, which made the birds read as clay.

const SRC := "res://assets/models/creatures/city_pigeon_diffuse_clean.png"
const FALLBACK := "res://assets/models/creatures/city_pigeon_diffuse.jpg"
const DST := "res://assets/models/creatures/city_pigeon_normal_feather.png"


func _initialize() -> void:
	var path := SRC if ResourceLoader.exists(SRC) else FALLBACK
	var tex := load(path) as Texture2D
	if tex == null:
		push_error("missing pigeon albedo")
		quit(1)
		return
	var img := tex.get_image()
	if img == null:
		push_error("albedo image missing")
		quit(1)
		return
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	if img.has_mipmaps():
		img.clear_mipmaps()
	var w := img.get_width()
	var h := img.get_height()
	var src := img.get_data()
	var height := PackedFloat32Array()
	height.resize(w * h)
	for y in h:
		for x in w:
			var i := (y * w + x) * 4
			var r := float(src[i]) / 255.0
			var g := float(src[i + 1]) / 255.0
			var b := float(src[i + 2]) / 255.0
			var luma := r * 0.299 + g * 0.587 + b * 0.114
			var neck := clampf((b - r) * 1.6 + (g - r) * 0.4, 0.0, 1.0)
			height[y * w + x] = luma * 0.62 + neck * 0.18
	var blur := height.duplicate()
	for y in h:
		for x in w:
			var acc := 0.0
			var n := 0
			for oy in range(-1, 2):
				var sy := clampi(y + oy, 0, h - 1)
				for ox in range(-1, 2):
					var sx := clampi(x + ox, 0, w - 1)
					acc += height[sy * w + sx]
					n += 1
			blur[y * w + x] = acc / float(n)
	var out := PackedByteArray()
	out.resize(w * h * 4)
	var strength := 6.8
	for y in h:
		for x in w:
			var xl := height[y * w + clampi(x - 1, 0, w - 1)]
			var xr := height[y * w + clampi(x + 1, 0, w - 1)]
			var yd := height[clampi(y - 1, 0, h - 1) * w + x]
			var yu := height[clampi(y + 1, 0, h - 1) * w + x]
			var fine := (height[y * w + x] - blur[y * w + x]) * 2.4
			var dx := (xl - xr) * strength + fine * 0.35
			var dy := (yd - yu) * strength + fine * 0.35
			var n := Vector3(dx, dy, 1.0).normalized()
			var o := (y * w + x) * 4
			out[o] = int(clampf(n.x * 0.5 + 0.5, 0.0, 1.0) * 255.0)
			out[o + 1] = int(clampf(n.y * 0.5 + 0.5, 0.0, 1.0) * 255.0)
			out[o + 2] = int(clampf(n.z * 0.5 + 0.5, 0.0, 1.0) * 255.0)
			out[o + 3] = 255
	var nimg := Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, out)
	var err := nimg.save_png(ProjectSettings.globalize_path(DST))
	print("PIGEON_NORMAL_FEATHER err=", err, " size=", w, "x", h)
	quit(0 if err == OK else 1)
