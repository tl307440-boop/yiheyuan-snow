extends MultiMeshInstance3D
## Winter lake pigeons on frozen Kunming Lake. They walk and peck, then lift off
## together when the skater (or a fast walker) comes near.

const COMPANIES := 3
const EACH := 5
const PIGEON_GLB := "res://assets/models/creatures/city_pigeon.glb"
const BIRD_SHADER := "res://assets/shaders/lake_bird.gdshader"
const TARGET_LENGTH := 0.44
const ICE_Y := -1.20
const SPOTS := [
	Vector3(-14.5, ICE_Y, -78.5),
	Vector3(-8.2, ICE_Y, -83.0),
	Vector3(5.0, ICE_Y, -75.6),
	Vector3(11.5, ICE_Y, -88.0),
	Vector3(-18.0, ICE_Y, -90.5),
	Vector3(1.2, ICE_Y, -96.0),
	Vector3(18.0, ICE_Y, -72.5),
	Vector3(2.6, ICE_Y, -73.4),
]

var birds: Array = []
var at := PackedInt32Array()
var capture_frozen := false
var _rng := RandomNumberGenerator.new()
var _was := Vector3.INF
var _mesh_scale := 0.20
var _foot_lift := 0.16
var _face_flip := PI


func _ready() -> void:
	_rng.seed = 23
	name = "LakeFlock"
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = _load_pigeon_mesh()
	multimesh.instance_count = COMPANIES * EACH
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	var first := [2, 0, 6]
	for c in COMPANIES:
		at.append(first[c])
		for i in EACH:
			var a := _rng.randf() * TAU
			var p: Vector3 = SPOTS[first[c]] + Vector3(cos(a), 0.0, sin(a)) * _rng.randf_range(0.25, 1.15)
			birds.append({
				"c": c, "p": p, "dir": _rng.randf() * TAU, "t": -1.0,
				"from": p, "to": p, "secs": 1.0, "wait": _rng.randf() * 2.4,
				"walk": 0.0, "go": -1.0, "phase": _rng.randf() * TAU
			})
	_show()


func _process(dt: float) -> void:
	var player := get_tree().get_first_node_in_group("player_walker") as Node3D
	var he := player.global_position if player != null else Vector3.INF
	_step(minf(dt, 0.1), he)


func nearest_grounded_bird(from: Vector3) -> Vector3:
	var best := Vector3.INF
	var best_d := INF
	for bird in birds:
		if float(bird.t) >= 0.0 or float(bird.go) >= 0.0:
			continue
		var p: Vector3 = bird.p
		var d := Vector2(p.x - from.x, p.z - from.z).length()
		if d < best_d:
			best_d = d
			best = p
	return best


func _step(dt: float, he: Vector3) -> void:
	if capture_frozen:
		_show()
		return
	var speed := 0.0
	if he.is_finite() and _was.is_finite() and dt > 0.0:
		var jumped := he.distance_to(_was)
		if jumped < 0.85:
			speed = minf(jumped / dt, 8.0)
	_was = he
	var alarmed: Array[int] = []
	for b in birds:
		var bird: Dictionary = b
		if he.is_finite() and float(bird.t) < 0.0 and float(bird.go) < 0.0:
			var dist := Vector2(he.x - bird.p.x, he.z - bird.p.z).length()
			if dist < 3.6 + 0.34 * speed and not alarmed.has(int(bird.c)):
				alarmed.append(int(bird.c))
	for c in alarmed:
		_alarm(c, he)

	for i in range(birds.size()):
		var bird: Dictionary = birds[i]
		if float(bird.go) >= 0.0:
			bird.go = float(bird.go) - dt
			if float(bird.go) < 0.0:
				bird.t = 0.0
		elif float(bird.t) >= 0.0:
			bird.t = float(bird.t) + dt
			if float(bird.t) >= float(bird.secs):
				bird.p = bird.to
				bird.t = -1.0
				bird.wait = _rng.randf_range(0.6, 2.2)
			else:
				var u := float(bird.t) / float(bird.secs)
				var q: Vector3 = (bird.from as Vector3).lerp(bird.to as Vector3, u)
				q.y = lerpf((bird.from as Vector3).y, (bird.to as Vector3).y, u) + sin(u * PI) * 3.4
				bird.p = q
				var ahead: Vector3 = (bird.to as Vector3) - (bird.from as Vector3)
				if ahead.length() > 0.04:
					bird.dir = atan2(ahead.x, ahead.z)
		else:
			bird.wait = float(bird.wait) - dt
			if float(bird.wait) < 0.0:
				bird.wait = _rng.randf_range(0.5, 2.8)
				bird.walk = _rng.randf_range(0.25, 0.85)
				bird.dir = float(bird.dir) + _rng.randf_range(-1.2, 1.2)
			if float(bird.walk) > 0.0:
				bird.walk = float(bird.walk) - dt
				var np: Vector3 = bird.p
				np += Vector3(sin(float(bird.dir)), 0.0, cos(float(bird.dir))) * 0.32 * dt
				np.y = ICE_Y
				bird.p = np
		birds[i] = bird
	_show()


func _alarm(c: int, he: Vector3) -> void:
	var dest := _pick_spot(c, he)
	if dest < 0:
		return
	at[c] = dest
	var delay := 0.0
	for i in range(birds.size()):
		var bird: Dictionary = birds[i]
		if int(bird.c) != c or float(bird.t) >= 0.0:
			continue
		bird.from = bird.p
		bird.to = SPOTS[dest] + Vector3(_rng.randf_range(-1.1, 1.1), 0.0, _rng.randf_range(-1.1, 1.1))
		bird.secs = _rng.randf_range(1.35, 2.15)
		bird.go = delay
		delay += 0.05
		birds[i] = bird


func _pick_spot(c: int, he: Vector3) -> int:
	var best := -1
	var far := -1.0
	for k in range(SPOTS.size()):
		if at.has(k):
			continue
		var d := 8.0
		if he.is_finite():
			d = (SPOTS[k] as Vector3).distance_to(he)
		if d > far:
			far = d
			best = k
	return best if best >= 0 else (c + 2) % SPOTS.size()


func _show() -> void:
	if multimesh == null:
		return
	for i in range(birds.size()):
		var bird: Dictionary = birds[i]
		var flying := 1.0 if float(bird.t) >= 0.0 or float(bird.go) >= 0.0 else 0.0
		var basis := Basis(Vector3.UP, float(bird.dir) + _face_flip)
		basis = basis.scaled(Vector3.ONE * _mesh_scale)
		if flying > 0.5:
			basis = basis.rotated(basis.x.normalized(), deg_to_rad(-16.0))
		var pos: Vector3 = bird.p
		pos.y += _foot_lift
		multimesh.set_instance_transform(i, Transform3D(basis, pos))
		var tint := 0.86 + 0.22 * fmod(float(bird.phase) * 0.37, 1.0)
		multimesh.set_instance_custom_data(i, Color(float(bird.phase), flying, tint, 1.0))


func _load_pigeon_mesh() -> Mesh:
	if not ResourceLoader.exists(PIGEON_GLB):
		return _fallback_bird_mesh()
	var packed := load(PIGEON_GLB) as PackedScene
	if packed == null:
		return _fallback_bird_mesh()
	var inst := packed.instantiate()
	var mi := inst.find_child("Mesh", true, false) as MeshInstance3D
	if mi == null:
		mi = _find_mesh(inst)
	if mi == null or mi.mesh == null:
		inst.free()
		return _fallback_bird_mesh()
	var mesh := _prepare_pigeon_mesh(mi.mesh)
	var aabb := mesh.get_aabb()
	var longest := maxf(aabb.size.x, maxf(aabb.size.y, aabb.size.z))
	_mesh_scale = TARGET_LENGTH / maxf(longest, 0.001)
	_foot_lift = -aabb.position.y * _mesh_scale
	mesh.surface_set_material(0, _bird_material(mi.get_active_material(0)))
	inst.free()
	return mesh


func _prepare_pigeon_mesh(src: Mesh) -> ArrayMesh:
	# Keep authored sculpt normals. Regenerating them flattened the pigeon into clay.
	var arrays: Array = src.surface_get_arrays(0)
	var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
	var tans: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT] if arrays[Mesh.ARRAY_TANGENT] != null else PackedFloat32Array()
	if not norms.is_empty() and not tans.is_empty():
		return src.duplicate() as ArrayMesh
	var st := SurfaceTool.new()
	st.create_from(src, 0)
	if norms.is_empty():
		st.generate_normals()
	st.generate_tangents()
	var mesh := st.commit()
	if mesh == null:
		return src.duplicate() as ArrayMesh
	return mesh


func _bird_material(src: Material) -> Material:
	var shader := load(BIRD_SHADER) as Shader
	var sm := ShaderMaterial.new()
	if shader != null:
		sm.shader = shader
	var albedo: Texture2D = null
	var normal: Texture2D = null
	var rough: Texture2D = null
	if src is BaseMaterial3D:
		var bm := src as BaseMaterial3D
		albedo = bm.albedo_texture
		normal = bm.normal_texture
		rough = bm.roughness_texture
		if rough == null:
			rough = bm.metallic_texture
		bm.metallic = 0.0
		bm.roughness = maxf(bm.roughness, 0.68)
		bm.metallic_specular = 0.22
	# Prefer gutter-filled plumage so UV seams stop bleeding pink/black clay.
	if ResourceLoader.exists("res://assets/models/creatures/city_pigeon_diffuse_gutter.png"):
		albedo = load("res://assets/models/creatures/city_pigeon_diffuse_gutter.png") as Texture2D
	elif ResourceLoader.exists("res://assets/models/creatures/city_pigeon_diffuse.jpg"):
		albedo = load("res://assets/models/creatures/city_pigeon_diffuse.jpg") as Texture2D
	if ResourceLoader.exists("res://assets/models/creatures/city_pigeon_normal_gutter.png"):
		normal = load("res://assets/models/creatures/city_pigeon_normal_gutter.png") as Texture2D
	elif ResourceLoader.exists("res://assets/models/creatures/city_pigeon_normal.jpg"):
		normal = load("res://assets/models/creatures/city_pigeon_normal.jpg") as Texture2D
	if rough == null and ResourceLoader.exists("res://assets/models/creatures/city_pigeon_orm.jpg"):
		rough = load("res://assets/models/creatures/city_pigeon_orm.jpg") as Texture2D
	if shader == null:
		var fallback := StandardMaterial3D.new()
		fallback.albedo_texture = albedo
		fallback.normal_enabled = normal != null
		fallback.normal_texture = normal
		fallback.roughness_texture = rough
		fallback.roughness = 0.88
		fallback.metallic = 0.0
		fallback.metallic_specular = 0.18
		fallback.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		return fallback
	if albedo != null:
		sm.set_shader_parameter("albedo_texture", albedo)
	if normal != null:
		sm.set_shader_parameter("normal_texture", normal)
	if rough != null:
		sm.set_shader_parameter("roughness_texture", rough)
	sm.set_shader_parameter("roughness_val", 0.78)
	sm.set_shader_parameter("metallic_val", 0.0)
	sm.set_shader_parameter("albedo_boost", 1.02)
	material_override = sm
	return sm


func _find_mesh(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		return node as MeshInstance3D
	for child in node.get_children():
		var found := _find_mesh(child)
		if found != null:
			return found
	return null


func _fallback_bird_mesh() -> ArrayMesh:
	push_warning("LakeFlock: city_pigeon.glb failed to load; using last-resort mesh")
	# Last-resort silhouette if the CC0 pigeon fails to import. Still uses bark PBR.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_ellipsoid(st, Vector3(0.0, 0.08, 0.0), Vector3(0.07, 0.055, 0.13), 8, 6)
	_ellipsoid(st, Vector3(0.0, 0.13, -0.11), Vector3(0.04, 0.038, 0.045), 7, 5)
	st.generate_normals()
	var mesh := st.commit()
	var mat := StandardMaterial3D.new()
	if ResourceLoader.exists("res://assets/textures/pbr/bark/bark_diff.jpg"):
		mat.albedo_texture = load("res://assets/textures/pbr/bark/bark_diff.jpg") as Texture2D
		mat.albedo_color = Color(0.55, 0.58, 0.62)
	if ResourceLoader.exists("res://assets/textures/pbr/bark/bark_nor_gl.png"):
		mat.normal_enabled = true
		mat.normal_texture = load("res://assets/textures/pbr/bark/bark_nor_gl.png") as Texture2D
	mat.roughness = 0.78
	mesh.surface_set_material(0, mat)
	return mesh


func _ellipsoid(st: SurfaceTool, c: Vector3, r: Vector3, seg: int, rings: int) -> void:
	for y in range(rings):
		var v0 := float(y) / float(rings)
		var v1 := float(y + 1) / float(rings)
		var a0 := lerpf(-PI * 0.5, PI * 0.5, v0)
		var a1 := lerpf(-PI * 0.5, PI * 0.5, v1)
		for x in range(seg):
			var u0 := float(x) / float(seg) * TAU
			var u1 := float(x + 1) / float(seg) * TAU
			var p00 := c + Vector3(cos(a0) * cos(u0) * r.x, sin(a0) * r.y, cos(a0) * sin(u0) * r.z)
			var p10 := c + Vector3(cos(a0) * cos(u1) * r.x, sin(a0) * r.y, cos(a0) * sin(u1) * r.z)
			var p01 := c + Vector3(cos(a1) * cos(u0) * r.x, sin(a1) * r.y, cos(a1) * sin(u0) * r.z)
			var p11 := c + Vector3(cos(a1) * cos(u1) * r.x, sin(a1) * r.y, cos(a1) * sin(u1) * r.z)
			st.add_vertex(p00)
			st.add_vertex(p11)
			st.add_vertex(p01)
			st.add_vertex(p00)
			st.add_vertex(p10)
			st.add_vertex(p11)
