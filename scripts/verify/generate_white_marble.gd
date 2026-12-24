extends SceneTree
## Bake seamless 汉白玉 PBR maps: pale stone, sparse cool veins, fine grain.


func _init() -> void:
	var size := 1024
	var height := Image.create(size, size, false, Image.FORMAT_RF)
	var albedo := Image.create(size, size, false, Image.FORMAT_RGB8)
	var rough := Image.create(size, size, false, Image.FORMAT_RGB8)
	var vein_n := FastNoiseLite.new()
	vein_n.seed = 23
	vein_n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	vein_n.frequency = 0.0075
	vein_n.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	vein_n.fractal_octaves = 3
	var warp_n := FastNoiseLite.new()
	warp_n.seed = 61
	warp_n.frequency = 0.006
	var grain_n := FastNoiseLite.new()
	grain_n.seed = 4
	grain_n.frequency = 0.18
	for y in size:
		for x in size:
			var wx := float(x) + warp_n.get_noise_2d(float(x), float(y)) * 54.0
			var wy := float(y) + warp_n.get_noise_2d(float(x) + 120.0, float(y) - 70.0) * 54.0
			var ridge := vein_n.get_noise_2d(wx, wy)
			var vein := pow(clampf((ridge - 0.42) / 0.38, 0.0, 1.0), 1.6)
			var g := grain_n.get_noise_2d(float(x), float(y)) * 0.5 + 0.5
			var h := 0.56 + g * 0.04 - vein * 0.10
			height.set_pixel(x, y, Color(h, 0.0, 0.0))
			var stone := Color(0.93, 0.93, 0.91).lerp(Color(0.70, 0.74, 0.78), vein * 0.55)
			stone = stone.lerp(Color(0.88, 0.89, 0.87), g * 0.08)
			albedo.set_pixel(x, y, stone)
			var r := clampf(0.34 + vein * 0.12 + (g - 0.5) * 0.05, 0.22, 0.58)
			rough.set_pixel(x, y, Color(r, r, r))
	var normal := Image.create(size, size, false, Image.FORMAT_RGB8)
	for y in size:
		for x in size:
			var xl := height.get_pixel((x - 1 + size) % size, y).r
			var xr := height.get_pixel((x + 1) % size, y).r
			var yu := height.get_pixel(x, (y - 1 + size) % size).r
			var yd := height.get_pixel(x, (y + 1) % size).r
			var n := Vector3((xl - xr) * 4.2, (yu - yd) * 4.2, 1.0).normalized()
			normal.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5))
	var dir := "res://assets/textures/pbr/marble"
	albedo.save_jpg(dir.path_join("marble_diff.jpg"), 0.93)
	normal.save_jpg(dir.path_join("marble_nor_gl.jpg"), 0.93)
	rough.save_jpg(dir.path_join("marble_rough.jpg"), 0.93)
	print("WHITE_MARBLE_WRITTEN")
	quit(0)
