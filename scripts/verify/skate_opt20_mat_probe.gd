extends SceneTree


func _init() -> void:
	var m := StandardMaterial3D.new()
	print("HAS_CLEARCOAT_ENABLED ", m.get("clearcoat_enabled") != null)
	print("HAS_CLEARCOAT ", m.get("clearcoat") != null)
	print("HAS_CLEARCOAT_ROUGHNESS ", m.get("clearcoat_roughness") != null)
	quit(0)
