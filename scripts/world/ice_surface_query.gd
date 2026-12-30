class_name IceSurfaceQuery
extends RefCounted
## CPU twin of frozen_lake.gdshader snow_mask so skate drag matches visible ice/snow.

const SNOW_COVERAGE := 0.28
const SNOW_SOFTNESS := 0.042
const DRIFT_SCALE := 0.026
const SHORE_SNOW_WIDTH := 4.6
const SHORE_SNOW_STRENGTH := 0.88


static func snow_mask_at(world_x: float, world_z: float) -> float:
	var wp := Vector2(world_x, world_z)
	var wind_dir := Vector2(0.84, 0.54).normalized()
	var wind_perp := Vector2(-wind_dir.y, wind_dir.x)
	var wind_uv := Vector2(wp.dot(wind_dir) * 0.52, wp.dot(wind_perp) * 1.45) * DRIFT_SCALE
	var drift_warp := Vector2(
		_fbm2(wind_uv * 1.35 + Vector2(2.3, 6.1)),
		_fbm2(wind_uv * 1.35 + Vector2(14.7, 3.8))
	) - Vector2(0.5, 0.5)
	var drift_macro := _fbm2(wind_uv + drift_warp * 0.72)
	var drift_fine := _fbm2(wind_uv * 3.6 + drift_warp * 0.42)
	var drift_field := drift_macro * 0.74 + drift_fine * 0.26
	var open_channel := _fbm2(wp * 0.012 + Vector2(7.1, 2.9))
	var wind_streak := _fbm2(Vector2(wp.dot(wind_dir) * 0.16, wp.dot(wind_perp) * 1.10) * 0.7 + Vector2(3.1, 8.4))
	var drift_signal := drift_field * 0.78 + wind_streak * 0.22 - (open_channel - 0.46) * 0.36
	var snow_thresh := lerpf(0.84, 0.24, SNOW_COVERAGE)
	# Keep this twin locked to frozen_lake.gdshader snow_coverage / shore band.
	var snow_mask := _smoothstep(snow_thresh - SNOW_SOFTNESS, snow_thresh + SNOW_SOFTNESS, drift_signal)
	snow_mask = _smoothstep(0.10, 0.78, snow_mask)
	snow_mask *= lerpf(0.86, 1.0, _fbm2(wp * 0.62 + Vector2(1.3, 4.8)))

	var shore_dist := _seg_dist(wp, Vector2(10.5, -52.0), Vector2(10.5, 4.0))
	shore_dist = minf(shore_dist, _seg_dist(wp, Vector2(14.0, -58.0), Vector2(14.0, -52.0)))
	shore_dist = minf(shore_dist, _seg_dist(wp, Vector2(-4.0, -68.0), Vector2(14.0, -68.0)))
	var shore_noise := _fbm2(wp * 0.24 + Vector2(4.7, 1.9))
	var shore_band := (1.0 - _smoothstep(0.35, SHORE_SNOW_WIDTH, shore_dist)) * (0.86 + 0.14 * shore_noise)
	shore_band = _smoothstep(0.04, 0.48, shore_band) * SHORE_SNOW_STRENGTH
	return clampf(maxf(snow_mask, shore_band), 0.0, 1.0)


static func is_packed_snow(world_x: float, world_z: float) -> bool:
	return snow_mask_at(world_x, world_z) >= 0.50


static func surface_height_at(world_x: float, world_z: float, base_ice_y: float = -1.194) -> float:
	var wp := Vector2(world_x, world_z)
	var mask := snow_mask_at(world_x, world_z)
	var mound := _fbm2(wp * 0.38 + Vector2(2.4, 7.1))
	var ridge := _fbm2(wp * 1.12 + Vector2(8.6, 3.3))
	return base_ice_y + mask * (0.092 + mound * 0.178 + ridge * 0.062)


static func _hash21(p: Vector2) -> float:
	p = Vector2(_fract(p.x * 123.34), _fract(p.y * 456.21))
	p += Vector2(p.dot(p + Vector2(45.32, 45.32)), p.dot(p + Vector2(45.32, 45.32)))
	return _fract(p.x * p.y)


static func _noise2(p: Vector2) -> float:
	var i := Vector2(floor(p.x), floor(p.y))
	var f := Vector2(_fract(p.x), _fract(p.y))
	var u := Vector2(f.x * f.x * (3.0 - 2.0 * f.x), f.y * f.y * (3.0 - 2.0 * f.y))
	var a := _hash21(i)
	var b := _hash21(i + Vector2(1.0, 0.0))
	var c := _hash21(i + Vector2(0.0, 1.0))
	var d := _hash21(i + Vector2(1.0, 1.0))
	return lerpf(lerpf(a, b, u.x), lerpf(c, d, u.x), u.y)


static func _fbm2(p: Vector2) -> float:
	var v := 0.0
	var amp := 0.52
	for _i in range(4):
		v += amp * _noise2(p)
		p = Vector2(0.80 * p.x + 0.60 * p.y, -0.60 * p.x + 0.80 * p.y) * 2.06 + Vector2(11.3, 7.7)
		amp *= 0.5
	return v / 0.975


static func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var pa := p - a
	var ba := b - a
	var h := clampf(pa.dot(ba) / maxf(ba.dot(ba), 0.0001), 0.0, 1.0)
	return (pa - ba * h).length()


static func _smoothstep(edge0: float, edge1: float, x: float) -> float:
	var t := clampf((x - edge0) / maxf(edge1 - edge0, 0.00001), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


static func _fract(x: float) -> float:
	return x - floor(x)
