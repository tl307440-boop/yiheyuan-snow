extends SceneTree
const IceSurface := preload("res://scripts/world/ice_surface_query.gd")

func _initialize() -> void:
	var snow := 0
	var total := 0
	var peak := 0.0
	for iz in range(18):
		for ix in range(16):
			var x := -18.0 + float(ix) * 2.2
			var z := -98.0 + float(iz) * 2.4
			var m := IceSurface.snow_mask_at(x, z)
			total += 1
			peak = maxf(peak, m)
			if m >= 0.50:
				snow += 1
	print("GRID snow=", snow, "/", total, " peak=", peak)
	print("ice76 ", IceSurface.snow_mask_at(5.0, -76.0), " ice78 ", IceSurface.snow_mask_at(5.1, -78.6))
	print("shore ", IceSurface.snow_mask_at(10.4, -24.0), " split ", IceSurface.snow_mask_at(6.4, -22.4), " open ", IceSurface.snow_mask_at(-8.0, -90.0))
	quit(0)
