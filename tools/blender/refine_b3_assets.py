"""Blender 4.3.2 refinement pipeline for Batch B3:
  - ImperialStreetLamp : height=4.2m, -0.35m buried foot, 8k..12k tris, <=1024 PBR, imperial_street_lamp_meta.json
  - Paifang            : span_x=13.2m, -0.8m buried foot, 20k..28k tris, <=2048 PBR, paifang_meta.json
  - BronzeOx           : len_max=3.4m, -0.35m buried foot, 14k..20k tris, <=2048 PBR, bronze_ox_meta.json

Usage:
  D:\\blender\\blender.exe --background --python D:\\godot\\颐和园\\tools\\blender\\refine_b3_assets.py -- --asset=<Name> --in=<decoded.glb> [--yaw-deg=<deg>]
"""

import json
import math
import os
import subprocess
import sys
import bpy
import bmesh
from mathutils import Matrix, Vector

SCRATCH = r"C:\Users\fuyuhao\.gemini\antigravity\brain\a084ad64-821e-46a9-84a8-1f6881101dbd\scratch"
REFINED_DIR = os.path.join(SCRATCH, "refined")
CHECK_DIR = os.path.join(SCRATCH, "blender_checks")

SPECS = {
    "ImperialStreetLamp": {
        "tri_min": 5000, "tri_max": 12000, "tri_target": 8500,
        "max_tex": 1024, "target_h": 4.20, "foot_depth": 0.35,
        "meta_file": "imperial_street_lamp_meta.json",
    },
    "Paifang": {
        "tri_min": 18000, "tri_max": 28000, "tri_target": 23000,
        "max_tex": 2048, "target_span_x": 13.2, "foot_depth": 0.80,
        "meta_file": "paifang_meta.json",
    },
    "BronzeOx": {
        "tri_min": 12000, "tri_max": 20000, "tri_target": 16000,
        "max_tex": 2048, "target_len": 3.40, "foot_depth": 0.35,
        "meta_file": "bronze_ox_meta.json",
    },
}


def parse_args() -> dict:
    argv = sys.argv
    argv = argv[argv.index("--") + 1 :] if "--" in argv else []
    out = {"asset": "", "in": "", "yaw_deg": None}
    for a in argv:
        if a.startswith("--asset="):
            out["asset"] = a.split("=", 1)[1].strip()
        elif a.startswith("--in="):
            out["in"] = a.split("=", 1)[1].strip()
        elif a.startswith("--yaw-deg="):
            out["yaw_deg"] = float(a.split("=", 1)[1].strip())
    return out


def clear_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def remove_stray_objects() -> None:
    for obj in list(bpy.data.objects):
        if obj.type == "MESH" and obj.name.lower().startswith("icosphere"):
            m = obj.data
            bpy.data.objects.remove(obj, do_unlink=True)
            if m and m.users == 0:
                bpy.data.meshes.remove(m)


def join_and_bake(name: str) -> bpy.types.Object:
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for m in meshes:
        m.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    world = obj.matrix_world.copy()
    obj.parent = None
    obj.location = (0.0, 0.0, 0.0)
    obj.rotation_euler = (0.0, 0.0, 0.0)
    obj.scale = (1.0, 1.0, 1.0)
    for v in obj.data.vertices:
        v.co = world @ v.co
    obj.data.update()
    obj.name = name
    obj.data.name = f"{name}Mesh"
    return obj


def count_tris(obj: bpy.types.Object) -> int:
    return sum(max(0, len(p.vertices) - 2) for p in obj.data.polygons)


def cap_textures(max_dim: int) -> list[str]:
    info = []
    for img in bpy.data.images:
        w, h = img.size[0], img.size[1]
        if w <= 0 or h <= 0:
            continue
        if max(w, h) > max_dim:
            sc = float(max_dim) / float(max(w, h))
            nw, nh = max(4, int(round(w * sc))), max(4, int(round(h * sc)))
            img.scale(nw, nh)
            img.pack()
            info.append(f"{img.name}:{w}x{h}->{nw}x{nh}")
        else:
            info.append(f"{img.name}:{w}x{h}")
    return info


def staged_decimate(obj: bpy.types.Object, tri_min: int, tri_max: int, tri_target: int) -> int:
    cur = count_tris(obj)
    if cur <= tri_max:
        return cur
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    stages = [tri_target * 6, tri_target * 2, tri_target]
    for tgt in stages:
        cur = count_tris(obj)
        if cur <= tgt:
            continue
        mod = obj.modifiers.new(name="B3Dec", type="DECIMATE")
        mod.decimate_type = "COLLAPSE"
        mod.ratio = max(0.05, min(0.99, float(tgt) / float(cur)))
        mod.use_collapse_triangulate = True
        mod.delimit = {"UV"}
        bpy.ops.object.modifier_apply(modifier=mod.name)
    cur = count_tris(obj)
    if cur > tri_max:
        mod = obj.modifiers.new(name="B3DecFinal", type="DECIMATE")
        mod.decimate_type = "COLLAPSE"
        mod.ratio = max(0.05, min(0.99, float(tri_target) / float(cur)))
        mod.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=mod.name)
    return count_tris(obj)


def apply_weighted_normals(obj: bpy.types.Object, sharp_deg: float = 42.0) -> None:
    mesh = obj.data
    if len(mesh.polygons) > 0:
        mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bm.edges.ensure_lookup_table()
    thr = math.radians(sharp_deg)
    for e in bm.edges:
        e.smooth = (len(e.link_faces) == 2 and e.calc_face_angle(0.0) < thr)
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    wn = obj.modifiers.new(name="B3WN", type="WEIGHTED_NORMAL")
    wn.mode = "FACE_AREA"
    wn.weight = 50
    wn.keep_sharp = True
    bpy.ops.object.modifier_apply(modifier=wn.name)
    mesh.update()


def rotate_z(obj: bpy.types.Object, deg: float) -> None:
    if abs(deg) < 1e-4:
        return
    m = Matrix.Rotation(math.radians(deg), 4, "Z")
    for v in obj.data.vertices:
        v.co = m @ v.co
    obj.data.update()


def center_and_ground(obj: bpy.types.Object) -> tuple[float, float, float]:
    pts = [v.co for v in obj.data.vertices]
    mn_x, mx_x = min(p.x for p in pts), max(p.x for p in pts)
    mn_y, mx_y = min(p.y for p in pts), max(p.y for p in pts)
    mn_z, mx_z = min(p.z for p in pts), max(p.z for p in pts)
    cx, cy = 0.5 * (mn_x + mx_x), 0.5 * (mn_y + mx_y)
    for v in obj.data.vertices:
        v.co.x -= cx
        v.co.y -= cy
        v.co.z -= mn_z
    obj.data.update()
    return (mx_x - mn_x), (mx_y - mn_y), (mx_z - mn_z)


def scale_uniform(obj: bpy.types.Object, sc: float) -> None:
    for v in obj.data.vertices:
        v.co *= sc
    obj.data.update()


def add_buried_foot(obj: bpy.types.Object, depth: float, shrink: float = 0.85, name_mat: str = "B3_FootStone") -> None:
    pts = [v.co for v in obj.data.vertices if v.co.z <= 0.25]
    if not pts:
        return
    xs = sorted(p.x for p in pts)
    ys = sorted(p.y for p in pts)
    k = max(0, int(len(xs) * 0.08))
    mn_x, mx_x = xs[k] * shrink, xs[-1 - k] * shrink
    mn_y, mx_y = ys[k] * shrink, ys[-1 - k] * shrink
    bm = bmesh.new()
    res = bmesh.ops.create_cube(bm, size=1.0)
    for v in res["verts"]:
        v.co.x = mn_x if v.co.x < 0 else mx_x
        v.co.y = mn_y if v.co.y < 0 else mx_y
        v.co.z = -depth if v.co.z < 0 else 0.08
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    fm = bpy.data.meshes.new("B3FootMesh")
    bm.to_mesh(fm)
    bm.free()
    fm.uv_layers.new(name="UVMap")
    mat = bpy.data.materials.new(name=name_mat)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (0.68, 0.70, 0.73, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.88
    fm.materials.append(mat)
    fo = bpy.data.objects.new(f"{obj.name}_Foot", fm)
    bpy.context.collection.objects.link(fo)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    fo.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.join()
    obj.data.update()


def render_4view(asset_name: str, obj: bpy.types.Object) -> str:
    os.makedirs(CHECK_DIR, exist_ok=True)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE_NEXT"
    scene.render.resolution_x = 640
    scene.render.resolution_y = 640
    scene.view_settings.view_transform = "AgX"

    world = bpy.data.worlds.new("B3CheckWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = (0.76, 0.81, 0.88, 1.0)
    bg.inputs["Strength"].default_value = 0.95

    for energy, rot in [(3.0, (52.0, 10.0, -30.0)), (1.3, (65.0, 0.0, 145.0))]:
        sun = bpy.data.lights.new("Sun", type="SUN")
        sun.energy = energy
        so = bpy.data.objects.new("Sun", sun)
        scene.collection.objects.link(so)
        so.rotation_euler = tuple(math.radians(a) for a in rot)

    pts = [v.co for v in obj.data.vertices]
    mn = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    mx = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    ctr = (mn + mx) * 0.5
    span = max(mx.x - mn.x, mx.y - mn.y, mx.z - mn.z)
    dist = max(span * 1.48, 1.0)

    cam_d = bpy.data.cameras.new("CheckCam")
    cam_d.lens = 45.0
    cam_d.clip_start = 0.05
    cam_d.clip_end = 1000.0
    cam_o = bpy.data.objects.new("CheckCam", cam_d)
    scene.collection.objects.link(cam_o)
    scene.camera = cam_o

    angles = [
        ("front", Vector((0.0, -dist, span * 0.14))),
        ("hero", Vector((dist * 0.68, -dist * 0.72, span * 0.24))),
        ("side", Vector((dist, 0.0, span * 0.14))),
        ("back", Vector((0.0, dist, span * 0.14))),
    ]
    files = []
    for tag, off in angles:
        cam_o.location = ctr + off
        cam_o.rotation_euler = (ctr - cam_o.location).to_track_quat("-Z", "Y").to_euler()
        p = os.path.join(CHECK_DIR, f"{asset_name}_b3_{tag}.png")
        scene.render.filepath = p
        bpy.ops.render.render(write_still=True)
        files.append(p)

    out_sheet = os.path.join(CHECK_DIR, f"{asset_name}_b3_check.png")
    subprocess.run([
        "ffmpeg", "-y", "-hide_banner", "-loglevel", "error",
        "-i", files[0], "-i", files[1], "-i", files[2], "-i", files[3],
        "-filter_complex", "[0:v][1:v][2:v][3:v]xstack=inputs=4:layout=0_0|w0_0|0_h0|w0_h0[v]",
        "-map", "[v]", out_sheet,
    ], check=True)
    return out_sheet


def main() -> None:
    args = parse_args()
    name = args["asset"]
    spec = SPECS[name]
    os.makedirs(REFINED_DIR, exist_ok=True)
    clear_scene()
    bpy.ops.import_scene.gltf(filepath=args["in"])
    remove_stray_objects()
    obj = join_and_bake(name)
    raw_tris = count_tris(obj)
    tex_info = cap_textures(spec["max_tex"])

    if args["yaw_deg"] is not None:
        rotate_z(obj, args["yaw_deg"])
    sx, sy, sz = center_and_ground(obj)

    meta = {"asset": name, "raw_tris": raw_tris}
    if name == "ImperialStreetLamp":
        scale_uniform(obj, spec["target_h"] / max(0.01, sz))
        staged_decimate(obj, spec["tri_min"], spec["tri_max"], spec["tri_target"])
        # Locate lantern head center in top 32% of lamp height
        head_pts = [v.co for v in obj.data.vertices if v.co.z >= spec["target_h"] * 0.68 and v.co.z <= spec["target_h"] * 0.90]
        if head_pts:
            meta["lantern_head_y"] = round(sum(p.z for p in head_pts) / len(head_pts), 3)
            meta["lantern_head_r"] = round(max(math.hypot(p.x, p.y) for p in head_pts), 3)
        else:
            meta["lantern_head_y"] = round(spec["target_h"] * 0.80, 3)
            meta["lantern_head_r"] = 0.30
        add_buried_foot(obj, spec["foot_depth"], shrink=0.80)

    elif name == "Paifang":
        if args["yaw_deg"] is None and sy > sx * 1.15:
            rotate_z(obj, 90.0)
            sx, sy, sz = center_and_ground(obj)
        scale_uniform(obj, spec["target_span_x"] / max(0.01, sx))
        staged_decimate(obj, spec["tri_min"], spec["tri_max"], spec["tri_target"])
        # Paifang uses pillar footings on left/right — embed gently so snow never leaves gap under bases
        pts_b = [v.co for v in obj.data.vertices if v.co.z <= 0.25]
        meta["opening_half_w"] = 2.40
        meta["pillar_x_span"] = round(max(abs(p.x) for p in pts_b), 3) if pts_b else 5.8
        for v in obj.data.vertices:
            v.co.z -= 0.14
        obj.data.update()

    elif name == "BronzeOx":
        if args["yaw_deg"] is None and sx > sy * 1.15:
            rotate_z(obj, 90.0)
            sx, sy, sz = center_and_ground(obj)
        scale_uniform(obj, spec["target_len"] / max(0.01, max(sx, sy)))
        staged_decimate(obj, spec["tri_min"], spec["tri_max"], spec["tri_target"])
        add_buried_foot(obj, spec["foot_depth"], shrink=0.90)

    apply_weighted_normals(obj, sharp_deg=42.0)
    obj.data.validate(verbose=False)

    pts = [v.co for v in obj.data.vertices]
    bx = round(max(p.x for p in pts) - min(p.x for p in pts), 3)
    by = round(max(p.y for p in pts) - min(p.y for p in pts), 3)
    bz = round(max(p.z for p in pts) - min(p.z for p in pts), 3)
    meta["final_tris"] = count_tris(obj)
    meta["span_xyz_blender"] = [bx, by, bz]
    meta["span_xyz_godot"] = [bx, bz, by]
    meta["z_range_blender"] = [round(min(p.z for p in pts), 3), round(max(p.z for p in pts), 3)]
    meta["textures"] = tex_info

    out_glb = os.path.join(REFINED_DIR, f"{name}.glb")
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.export_scene.gltf(
        filepath=out_glb,
        export_format="GLB",
        use_selection=True,
        export_apply=False,
        export_texcoords=True,
        export_normals=True,
        export_tangents=True,
        export_materials="EXPORT",
        export_image_format="AUTO",
        export_animations=False,
    )
    meta["bytes"] = os.path.getsize(out_glb)
    meta["out_glb"] = out_glb
    meta_out = os.path.join(REFINED_DIR, spec["meta_file"])
    with open(meta_out, "w", encoding="utf-8") as f:
        json.dump(meta, f, indent=2, ensure_ascii=False)
    sheet = render_4view(name, obj)
    print(f"REFINE_B3_OK {name} | {json.dumps(meta, ensure_ascii=False)}")
    print(f"CHECK_SHEET {sheet}")


if __name__ == "__main__":
    main()
