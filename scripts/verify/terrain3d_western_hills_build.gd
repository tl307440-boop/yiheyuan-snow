extends SceneTree
## Route-A pilot data builder for the distant Western Hills (Terrain3D).
##
## Generates a procedural 32-bit EXR heightmap shaped as a West/NW mountain arc
## around Kunming Lake, imports it via Terrain3DData.import_images(), and saves
## the region data + Terrain3DAssets + Terrain3DMaterial resources for
## scenes/world/distant_western_hills.tscn.
##
## Usage (headless is fine, no rendering needed):
##   Godot_v4.7.2-stable_win64_console.exe --path "D:\godot\颐和园" --headless
##     --script res://scripts/verify/terrain3d_western_hills_build.gd
##
## Strict pilot constraints: collision disabled, no tessellation/displacement,
## matte distant material, NO snow micro-sparkle.

const DATA_DIR := "res://assets/terrain3d/distant_western_hills"
const EXR_PATH := "res://assets/terrain3d/distant_western_hills/heightmap_western_arc.exr"
const PACK_DIR := "res://assets/textures/pbr/terrain3d_packed"
const ASSETS_PATH := DATA_DIR + "/western_hills_assets.tres"
const MATERIAL_PATH := DATA_DIR + "/western_hills_material.tres"
const OVERRIDE_SHADER_PATH := "res://assets/shaders/distant_hills_terrain.gdshader"

# Terrain layout in Terrain3D LOCAL space (node transform maps it into the world).
# Region size 256 texels * 6.0 m spacing = 1536 m per region; a 2x2 block covers
# local [-1536, +1536]^2. World mapping: local (0,0) -> world (110, -140) (lake
# center used by the existing horizon rings), node y = -1.2 (lake surface level).
const VERTEX_SPACING := 6.0
const REGION_SIZE := 256
const IMG_SIZE := 512 # 2x2 regions of 256 texels
const LOCAL_SPAN := 1536.0 # half-extent covered by the 2x2 block
const WORLD_CENTER := Vector2(110.0, -140.0)
const NODE_Y := -1.2

# Ridge arc parameters (local polar coords around lake center).
# Azimuth convention matches kunming_lake.gd rings: dir = (sin a, -cos a),
# a = 0 -> world -Z (behind Longevity Hill), a = -90deg -> world -X (West).
const R_INNER := 600.0
const R_OUTER := 1080.0
const H_MIN := 42.0
const H_MAX := 132.0
const BASE_H := -7.0 # below lake surface (-1.2) so no floating bottom edges


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DATA_DIR))

	# --- 1. Procedural heightmap (32-bit float EXR, real-world meters) ---
	var img := Image.create(IMG_SIZE, IMG_SIZE, false, Image.FORMAT_RF)
	var min_h := 1e9
	var max_h := -1e9
	for py in range(IMG_SIZE):
		for px in range(IMG_SIZE):
			# Texel (px,py) -> local XZ. Image row 0 = local -Z (north).
			var lx := (float(px) + 0.5) * VERTEX_SPACING - LOCAL_SPAN
			var lz := (float(py) + 0.5) * VERTEX_SPACING - LOCAL_SPAN
			var h := _sample_arc_height(lx, lz)
			img.set_pixel(px, py, Color(h, 0.0, 0.0, 1.0))
			min_h = minf(min_h, h)
			max_h = maxf(max_h, h)
	var err := img.save_exr(ProjectSettings.globalize_path(EXR_PATH), true)
	print("BUILD heightmap saved err=", err, " min=", min_h, " max=", max_h)

	# --- 2. Import into Terrain3D data ---
	var terrain := Terrain3D.new()
	terrain.region_size = REGION_SIZE
	terrain.vertex_spacing = VERTEX_SPACING
	terrain.collision_mode = 0 # Disabled — zero physics bodies/shapes
	terrain.mesh_lods = 5
	terrain.mesh_size = 48
	terrain.tessellation_level = 0
	terrain.cast_shadows = RenderingServer.SHADOW_CASTING_SETTING_OFF
	terrain.free_editor_textures = false # builder-only; runtime scene uses saved assets
	root.add_child(terrain)

	var loaded := Image.load_from_file(ProjectSettings.globalize_path(EXR_PATH))
	if loaded == null:
		push_error("BUILD cannot reload EXR")
		quit(1)
		return
	var images: Array[Image] = [null, null, null]
	images[Terrain3DRegion.TYPE_HEIGHT] = loaded
	# Top-left corner of the image in local meters.
	terrain.data.import_images(images, Vector3(-LOCAL_SPAN, 0.0, -LOCAL_SPAN), 0.0, 1.0)
	terrain.data.calc_height_range(true)
	var region_count := terrain.data.get_region_count()
	print("BUILD regions=", region_count)
	if region_count < 3:
		push_error("BUILD expected >=3 regions, got %d" % region_count)
		quit(2)
		return

	# --- 3. Texture assets: snow / forest / rock (packed channel maps on disk) ---
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(PACK_DIR))
	_pack_set_to_disk("snow",
		"res://assets/textures/pbr/snow/snow_diff.jpg",
		"res://assets/textures/pbr/snow/snow_nor_gl.png",
		"res://assets/textures/pbr/snow/snow_rough.png")
	_pack_set_to_disk("forest",
		"res://assets/textures/pbr/forest_ground/forest_ground_diff_2k.jpg",
		"res://assets/textures/pbr/forest_ground/forest_ground_nor_gl_2k.jpg",
		"res://assets/textures/pbr/forest_ground/forest_ground_rough_2k.jpg")
	_pack_set_to_disk("rock",
		"res://assets/textures/pbr/rock_cliff/rock_cliff_diff_2k.jpg",
		"res://assets/textures/pbr/rock_cliff/rock_cliff_nor_gl_2k.jpg",
		"res://assets/textures/pbr/rock_cliff/rock_cliff_rough_2k.jpg")
	print("BUILD packed textures written to ", PACK_DIR)

	# --- 4. Matte distant material with custom override shader ---
	var mat := Terrain3DMaterial.new()
	mat.world_background = 0 # NONE — no infinite skirt, region blend fades edges
	mat.auto_shader_enabled = true
	mat.set_shader_param(&"auto_base_texture", 1) # treeline base
	mat.set_shader_param(&"auto_overlay_texture", 2) # rock on steep slopes
	mat.set_shader_param(&"auto_slope", 1.6)
	mat.set_shader_param(&"auto_height_reduction", 0.06)
	mat.set_shader_param(&"region_blend", 0.35)
	mat.set_shader_param(&"ground_level", BASE_H)
	mat.set_shader_param(&"blend_sharpness", 0.35)
	mat.dual_scaling_enabled = false
	mat.macro_variation_enabled = false
	mat.projection_enabled = false
	mat.displacement_scale = 0.0
	mat.shader_override_enabled = true
	mat.shader_override = load(OVERRIDE_SHADER_PATH) as Shader
	mat.texture_filtering = 1 # linear mipmap (no nearest, no aggressive aniso shimmer)
	err = ResourceSaver.save(mat, MATERIAL_PATH)
	print("BUILD material saved err=", err)

	terrain.data.save_directory(DATA_DIR)
	print("BUILD data directory saved")

	# --- 5. Sanity: heights sampled back through the runtime API ---
	for probe in [Vector3(-800.0, 0.0, 0.0), Vector3(-600.0, 0.0, -600.0), Vector3(0.0, 0.0, -800.0)]:
		print("BUILD probe ", probe, " h=", terrain.data.get_height(probe))
	print("BUILD_DONE regions=", region_count, " spacing=", VERTEX_SPACING,
		" verts_per_region=", REGION_SIZE * REGION_SIZE)
	terrain.queue_free()
	await process_frame
	quit(0)


func _pack_set_to_disk(set_name: String, albedo_path: String, normal_path: String,
		rough_path: String) -> void:
	var alb := _pack_albedo_height(albedo_path)
	var nrm := _pack_normal_rough(normal_path, rough_path)
	var alb_img := alb.get_image()
	var nrm_img := nrm.get_image()
	var e1 := alb_img.save_png(ProjectSettings.globalize_path(
		PACK_DIR + "/" + set_name + "_albedo_height.png"))
	var e2 := nrm_img.save_png(ProjectSettings.globalize_path(
		PACK_DIR + "/" + set_name + "_normal_rough.png"))
	print("BUILD pack ", set_name, " err=", e1, "/", e2)


func _load_image(path: String) -> Image:
	var tex := load(path) as Texture2D
	if tex == null:
		push_error("BUILD missing texture " + path)
		return Image.create(8, 8, false, Image.FORMAT_RGBA8)
	var im := tex.get_image()
	if im.is_compressed():
		im.decompress()
	im.convert(Image.FORMAT_RGBA8)
	return im


func _pack_albedo_height(albedo_path: String) -> ImageTexture:
	# RGB albedo + A height (luminance). Same size for all sets: 1024.
	var src := _load_image(albedo_path)
	if src.get_width() != 1024:
		src.resize(1024, 1024, Image.INTERPOLATE_LANCZOS)
	var out := Image.create(1024, 1024, false, Image.FORMAT_RGBA8)
	for y in range(1024):
		for x in range(1024):
			var c := src.get_pixel(x, y)
			var lum := clampf(c.r * 0.299 + c.g * 0.587 + c.b * 0.114, 0.0, 1.0)
			out.set_pixel(x, y, Color(c.r, c.g, c.b, lum))
	out.generate_mipmaps()
	return ImageTexture.create_from_image(out)


func _pack_normal_rough(normal_path: String, rough_path: String) -> ImageTexture:
	# RGB OpenGL normal + A roughness. No AO packed (ao_strength=0).
	var nrm := _load_image(normal_path)
	var rgh := _load_image(rough_path)
	if nrm.get_width() != 1024:
		nrm.resize(1024, 1024, Image.INTERPOLATE_LANCZOS)
	if rgh.get_width() != 1024:
		rgh.resize(1024, 1024, Image.INTERPOLATE_LANCZOS)
	var out := Image.create(1024, 1024, false, Image.FORMAT_RGBA8)
	for y in range(1024):
		for x in range(1024):
			var n := nrm.get_pixel(x, y)
			var r := rgh.get_pixel(x, y).r
			out.set_pixel(x, y, Color(n.r, n.g, n.b, r))
	out.generate_mipmaps()
	return ImageTexture.create_from_image(out)


func _sample_arc_height(lx: float, lz: float) -> float:
	var r := Vector2(lx, lz).length()
	if r < R_INNER - 90.0 or r > R_OUTER + 60.0:
		return BASE_H
	var ang := atan2(lx, -lz) # matches ring convention: 0 -> -Z, -PI/2 -> -X
	var deg := rad_to_deg(ang)

	# Azimuth envelope: tall West/NW arc (-150..-8 deg), graceful saddle behind
	# Longevity Hill (8..58 deg) so Foxiangge's spire keeps cutting the sky,
	# modest East shoulder (60..140 deg), low damp elsewhere.
	var west := exp(-pow((deg + 62.0) / 58.0, 2.0))
	var northwest := 0.55 * exp(-pow((deg + 128.0) / 34.0, 2.0))
	var east := 0.34 * exp(-pow((deg - 92.0) / 40.0, 2.0))
	var saddle_dist := absf(deg - 33.0)
	var saddle := 0.16 + 0.84 * _smoothstep(10.0, 30.0, saddle_dist)
	var env := clampf((0.10 + 1.05 * west + northwest + east) * saddle, 0.06, 1.18)

	# Deterministic layered harmonic ridge silhouette (no RNG -> reproducible).
	var n := (
		0.46 * sin(ang * 5.0 + 1.7)
		+ 0.27 * sin(ang * 11.0 - 2.3)
		+ 0.17 * cos(ang * 19.0 + 0.9)
		+ 0.10 * sin(ang * 31.0 + 3.1)
	)
	var ridge_t := clampf(0.5 + 0.5 * n, 0.0, 1.0)
	var peak_h := lerpf(H_MIN, H_MAX, ridge_t) * env

	# Radial cross-section: below-lake base -> rise -> crest -> back slope below lake.
	var t_in := _smoothstep(R_INNER - 90.0, R_INNER + 130.0, r)
	var t_out := _smoothstep(R_OUTER + 60.0, R_OUTER - 260.0, r)
	var radial := t_in * t_out
	var crest_bias := 1.0 - 0.42 * absf((r - lerpf(R_INNER, R_OUTER, 0.52)) / ((R_OUTER - R_INNER) * 0.5))
	var slope_var := 1.0 + 0.10 * sin(ang * 17.0 + r * 0.013)
	var h := maxf(BASE_H, peak_h * clampf(crest_bias, 0.30, 1.0) * slope_var) * radial
	h = lerpf(BASE_H, h, radial)

	# Gentle large-scale undulation so slopes are not conical.
	h += radial * (3.2 * sin(lx * 0.011 + lz * 0.007) + 2.1 * cos(lx * 0.005 - lz * 0.013))
	return maxf(BASE_H, h)


func _smoothstep(edge0: float, edge1: float, x: float) -> float:
	var t := clampf((x - edge0) / (edge1 - edge0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)