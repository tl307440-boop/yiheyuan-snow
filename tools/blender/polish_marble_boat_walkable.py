"""Surgical headless Blender 4.3 polish on TripoModels/MarbleBoat/MarbleBoat.glb:
1. Strips stray duplicate SeventeenArchBridge_V2 scene/object/mesh from MarbleBoat.glb.
2. Carves crisp boarding doorway on starboard-stern rail (+X > 2.25, godot_y in [2.04, 3.45], godot_z in [5.25, 7.95]).
3. Flattens jagged Tripo ribbed deck vertices inside open stern & bow decks down to godot_y = 1.96
   so the flat Hanbaiyu paving slab at y_local = 2.02 sits crisp and clean with zero poking ribs.
4. Clears low broken rail shards intruding inside the narrow port/starboard covered gallery passage.
5. Preserves ALL embedded 2K PBR textures and updates marble_boat_meta.json.

Usage:
  D:\\blender\\blender.exe --background --python D:\\godot\\颐和园\\tools\\blender\\polish_marble_boat_walkable.py
"""

import json
import os
import bpy
import bmesh
from mathutils import Vector

GLB_PATH = r"D:\godot\颐和园\TripoModels\MarbleBoat\MarbleBoat.glb"
META_PATH = r"D:\godot\颐和园\TripoModels\MarbleBoat\marble_boat_meta.json"
BACKUP_PATH = r"C:\Users\fuyuhao\.gemini\antigravity\brain\a084ad64-821e-46a9-84a8-1f6881101dbd\scratch\refined\MarbleBoat_pre_walkable.glb"


def blender_to_godot(v: Vector) -> Vector:
    # Standard glTF Y-up export from Blender Z-up: (bx, by, bz) -> (bx, bz, -by)
    return Vector((v.x, v.z, -v.y))


def godot_to_blender_y(gy: float) -> float:
    return gy


def main() -> None:
    os.makedirs(os.path.dirname(BACKUP_PATH), exist_ok=True)
    if not os.path.exists(BACKUP_PATH):
        import shutil
        shutil.copy2(GLB_PATH, BACKUP_PATH)
        print(f"Backed up original GLB to {BACKUP_PATH}")

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=BACKUP_PATH)

    # 1. Remove stray SeventeenArchBridge / unrelated objects so only MarbleBoat exports
    removed_objs = []
    for obj in list(bpy.data.objects):
        low = obj.name.lower()
        if "bridge" in low or "seventeen" in low:
            removed_objs.append(obj.name)
            bpy.data.objects.remove(obj, do_unlink=True)
    for m in list(bpy.data.meshes):
        if m.users == 0:
            bpy.data.meshes.remove(m)
    print("Removed stray objects:", removed_objs)

    hull = None
    glass = None
    for obj in bpy.data.objects:
        if obj.type == "MESH":
            low = obj.name.lower()
            if "glass" in low:
                glass = obj
            elif "hull" in low or "marbleboat" in low:
                hull = obj
    if hull is None:
        raise RuntimeError("MarbleBoat_HullAndCabin mesh not found!")

    print(f"Editing hull={hull.name}, glass={glass.name if glass else None}")
    bpy.ops.object.select_all(action="DESELECT")
    hull.select_set(True)
    bpy.context.view_layer.objects.active = hull

    bm = bmesh.new()
    bm.from_mesh(hull.data)
    bm.verts.ensure_lookup_table()
    bm.faces.ensure_lookup_table()

    # Transform helpers (object world matrix should be identity, handle safely anyway)
    mw = hull.matrix_world
    mw_inv = mw.inverted()

    door_deleted = 0
    shard_deleted = 0
    to_del = []

    for f in bm.faces:
        wc = mw @ f.calc_center_median()
        g = blender_to_godot(wc)
        # 2. Carve starboard-stern boarding doorway rail (clear open access from PierBoatBoardingSteps!)
        if g.x > 2.00 and 1.98 <= g.y <= 3.60 and 5.05 <= g.z <= 8.20:
            to_del.append(f)
            door_deleted += 1
            continue
        # 4. Clear small broken rail shards protruding INSIDE the port/starboard side gallery corridor
        #    while preserving outer structural columns (|gx| >= 2.90 or gy >= 3.25) and cabin walls (|gx| <= 2.02)
        if 2.08 <= abs(g.x) <= 2.86 and 2.05 <= g.y <= 3.10 and -4.55 <= g.z <= 4.70:
            # Skip large vertical column faces; remove mostly small jagged rail fragments
            area = f.calc_area()
            n_g = blender_to_godot((mw.to_3x3() @ f.normal).normalized())
            if abs(n_g.y) < 0.72 and area < 0.35:
                # Only remove if well inside walkway clearance away from main column bays
                near_col = any(abs(g.z - cz) < 0.35 for cz in (-4.2, -1.5, 1.5, 4.2))
                if not near_col:
                    to_del.append(f)
                    shard_deleted += 1

    if to_del:
        bmesh.ops.delete(bm, geom=list(set(to_del)), context="FACES")

    bm.verts.ensure_lookup_table()
    flattened_stern = 0
    flattened_bow = 0
    flattened_gallery = 0
    for v in bm.verts:
        wv = mw @ v.co
        g = blender_to_godot(wv)
        # 3. Flatten jagged Tripo ribbed deck surfaces in open stern & bow decks below y_local = 2.02
        if abs(g.x) < 3.05 and 4.90 <= g.z <= 8.45 and 1.96 < g.y <= 2.50:
            # Preserve outer perimeter gunwale rim (|gx| > 2.82 or gz > 8.18)
            if not (abs(g.x) > 2.82 or g.z > 8.18):
                new_b = Vector((g.x, -g.z, 1.96))
                v.co = mw_inv @ new_b
                flattened_stern += 1
        elif abs(g.x) < 2.65 and -8.25 <= g.z <= -4.75 and 1.96 < g.y <= 2.50:
            if not (abs(g.x) > 2.45 or g.z < -7.95):
                new_b = Vector((g.x, -g.z, 1.96))
                v.co = mw_inv @ new_b
                flattened_bow += 1
        elif 2.02 <= abs(g.x) <= 3.12 and -4.90 <= g.z <= 4.90 and 1.98 < g.y <= 2.22:
            new_b = Vector((g.x, -g.z, 1.96))
            v.co = mw_inv @ new_b
            flattened_gallery += 1

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces) if False else None
    bm.normal_update()
    bm.to_mesh(hull.data)
    bm.free()
    hull.data.update()

    # Keep export clean: select only MarbleBoatRoot/hull/glass
    bpy.ops.object.select_all(action="DESELECT")
    for obj in bpy.data.objects:
        if obj.name in ("MarbleBoatRoot", hull.name) or (glass is not None and obj.name == glass.name):
            obj.select_set(True)

    final_tris = sum(max(0, len(p.vertices) - 2) for p in hull.data.polygons)
    print(f"Door faces deleted={door_deleted}, gallery shards deleted={shard_deleted}")
    print(f"Flattened verts: stern={flattened_stern}, bow={flattened_bow}, gallery={flattened_gallery}")
    print(f"Final hull tris={final_tris}")
    print("Remaining scenes:", [s.name for s in bpy.data.scenes], "objects:", [o.name for o in bpy.data.objects])

    # Export single clean GLB with embedded textures & normals
    bpy.ops.export_scene.gltf(
        filepath=GLB_PATH,
        export_format="GLB",
        use_selection=True,
        export_apply=False,
        export_yup=True,
        export_normals=True,
        export_materials="EXPORT",
        export_image_format="AUTO",
    )

    # Verify exported size & update metadata
    meta = {}
    if os.path.exists(META_PATH):
        with open(META_PATH, "r", encoding="utf-8") as fh:
            meta = json.load(fh)
    meta["version"] = "v3_walkable_stern_doorway"
    meta["deck_y_local"] = 2.02
    meta["boarding_entry_local"] = [3.35, 2.02, 6.60]
    meta["hull_tris"] = final_tris
    meta["final_tris"] = final_tris + (sum(max(0, len(p.vertices) - 2) for p in glass.data.polygons) if glass else 0)
    meta["bytes"] = os.path.getsize(GLB_PATH)
    meta["walkable_polish"] = {
        "door_faces_deleted": door_deleted,
        "gallery_shards_deleted": shard_deleted,
        "flattened_stern_verts": flattened_stern,
        "flattened_bow_verts": flattened_bow,
        "flattened_gallery_verts": flattened_gallery,
        "stray_objects_removed": removed_objs,
    }
    with open(META_PATH, "w", encoding="utf-8") as fh:
        json.dump(meta, fh, indent=2, ensure_ascii=False)
    print(f"Exported clean MarbleBoat.glb ({meta['bytes']} bytes) and updated meta.")


if __name__ == "__main__":
    main()
