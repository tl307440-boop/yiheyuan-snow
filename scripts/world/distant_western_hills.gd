extends Node3D
## Distant Western Hills (远景西山) — Terrain3D Route-A pilot.
##
## Pure visual backdrop: collision fully disabled (zero physics bodies/shapes),
## shadows off, matte snow/rock/treeline material with NO micro-sparkle.
## Does NOT touch Longevity Hill, the atmosphere controller, or any near/mid
## ground content. Time-of-day response comes from the shared SunLight +
## WorldEnvironment (volumetric fog / aerial perspective), not custom lighting.
##
## Data: assets/terrain3d/distant_western_hills (4 regions, 256 texels @ 6 m).
## Local origin maps to world (110, -1.2, -140) — the same lake center used by
## the existing horizon ridge rings in kunming_lake.gd.

const DATA_DIR := "res://assets/terrain3d/distant_western_hills"
const MATERIAL_PATH := DATA_DIR + "/western_hills_material.tres"
const ASSETS_PATH := DATA_DIR + "/western_hills_assets.tres"

@export var enabled: bool = true

var _terrain: Terrain3D


func _ready() -> void:
	_terrain = Terrain3D.new()
	_terrain.name = "WesternHillsTerrain3D"
	# --- hard pilot constraints ---
	_terrain.collision_mode = 0 # Disabled: no bodies, no shapes, no ray hits
	_terrain.collision_layer = 0
	_terrain.collision_mask = 0
	_terrain.cast_shadows = RenderingServer.SHADOW_CASTING_SETTING_OFF
	_terrain.vertex_spacing = 6.0 # distant-only geometry density
	_terrain.region_size = 256
	_terrain.mesh_lods = 5
	_terrain.mesh_size = 48
	_terrain.tessellation_level = 0 # no displacement tessellation
	_terrain.cull_margin = 64.0
	_terrain.free_editor_textures = true
	_terrain.data_directory = DATA_DIR
	_terrain.material = load(MATERIAL_PATH) as Terrain3DMaterial
	_terrain.assets = load(ASSETS_PATH) as Terrain3DAssets
	add_child(_terrain)
	# Re-assert AFTER entering the tree: Terrain3D re-applies collision defaults
	# on NOTIFICATION_ENTER_TREE / ready, which can clobber pre-add assignments.
	_terrain.collision_mode = 0 # Disabled
	_terrain.collision_layer = 0
	_terrain.collision_mask = 0
	_terrain.visible = enabled
	# Clipmap + light follow the player / sun once the main scene is ready.
	call_deferred("_bind_targets")


func _bind_targets() -> void:
	var main := get_parent()
	if main == null:
		return
	var player := main.get_node_or_null("PlayerWalker") as Node3D
	if player != null:
		_terrain.clipmap_target = player
	var sun := main.get_node_or_null("AtmosphereRig/SunLight") as Node3D
	if sun != null:
		_terrain.light_target = sun


func set_enabled(value: bool) -> void:
	enabled = value
	if _terrain != null:
		_terrain.visible = value