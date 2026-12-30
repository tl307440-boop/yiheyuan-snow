"""Blender 4.3.2 refinement pipeline for Batch B1 (Longevity Hill Core Architecture):
  - WisdomSea           : span_x ~26.0m, -2.2m foot, 18k..25k tris, <=2048 PBR, wisdom_sea_meta.json
  - HillsidePavilion    : span_x ~10.6m, -1.5m foot, 6.5k..10k tris, <=1024 PBR, hillside_pavilion_meta.json
  - ChevronGatePavilion : span_x ~22.0m, -1.8m foot, 7.5k..11k tris, <=1024 PBR, chevron_gate_pavilion_meta.json
  - XumizuoBastion      : top deck_z = 30.5m (span_x ~48-52m), -2.8m foot, 20k..30k tris, <=2048 PBR, xumizuo_bastion_meta.json
  - TaihuCliff          : height ~8.5m, -0.8m foot, 4.5k..6.5k tris, <=1024 PBR, smooth, asymmetric

NOTE: Outputs GLB and *_meta.json to scratch/refined/ ONLY (never pre-creates TripoModels/<Name>/),
so send_to_tripo_bridge.py imports directly into the canonical folder with zero *_1 suffix copies.

Usage:
  D:\\blender\\blender.exe --background --python D:\\godot\\颐和园\\tools\\blender\\refine_b1_assets.py -- --asset=WisdomSea --in=<decoded.glb> [--yaw-deg=<deg>]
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
    "WisdomSea": {
        "tri_min": 18000,
        "tri_max": 25000,
        "tri_target": 22000,
        "max_tex": 2048,
        "target_span_x": 22.0,
        "z_fit": 0.86,
        "foot_depth": 2.2,
        "meta_file": "wisdom_sea_meta.json",
    },
    "HillsidePavilion": {
        "tri_min": 6500,
        "tri_max": 10000,
        "tri_target": 8500,
        "max_tex": 1024,
        "target_span_x": 10.6,
        "foot_depth": 1.5,
        "meta_file": "hillside_pavilion_meta.json",
    },
    "ChevronGatePavilion": {
        "tri_min": 7500,
        "tri_max": 11000,
        "tri_target": 9200,
        "max_tex": 1024,
        "target_span_x": 22.0,
        "foot_depth": 1.8,
        "meta_file": "chevron_gate_pavilion_meta.json",
    },
    "XumizuoBastion": {
        "tri_min": 20000,
        "tri_max": 30000,
        "tri_target": 26000,
        "max_tex": 2048,
        "target_deck_z": 30.5,
        "foot_depth": 2.8,
        "meta_file": "xumizuo_bastion_meta.json",
    },
    "TaihuCliff": {
        "tri_min": 4500,
        "tri_max": 6500,
        "tri_target": 5500,
        "max_tex": 1024,
        "target_h": 8.5,
        "foot_depth": 0.8,
        "meta_file": "taihu_cliff_meta.json",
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


def join_and_bake_meshes() -> bpy.types.Object:
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    if not meshes:
        raise RuntimeError("No meshes found in imported GLB")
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
            nw = max(4, int(round(w * sc)))
            nh = max(4, int(round(h * sc)))
            img.scale(nw, nh)
            img.pack()
            info.append(f"{img.name}:{w}x{h}->{nw}x{nh}")
        else:
            info.append(f"{img.name}:{w}x{h}")
    return info


def decimate_to_range(obj: bpy.types.Object, tri_min: int, tri_max: int, tri_target: int) -> int:
    cur = count_tris(obj)
    if tri_min <= cur <= tri_max:
        return cur
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    if cur > tri_max:
        ratio = max(0.05, min(0.99, float(tri_target) / float(cur)))
        mod = obj.modifiers.new(name="B1Decimate", type="DECIMATE")
        mod.decimate_type = "COLLAPSE"
        mod.ratio = ratio
        mod.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=mod.name)
        cur = count_tris(obj)
        if cur > tri_max:
            mod2 = obj.modifiers.new(name="B1Decimate2", type="DECIMATE")
            mod2.decimate_type = "COLLAPSE"
            mod2.ratio = max(0.10, float(tri_target) / float(cur))
            mod2.use_collapse_triangulate = True
            bpy.ops.object.modifier_apply(modifier=mod2.name)
            cur = count_tris(obj)
    elif cur < tri_min:
        mod = obj.modifiers.new(name="B1Subsurf", type="SUBSURF")
        mod.levels = 1
        mod.subdivision_type = "SIMPLE"
        bpy.ops.object.modifier_apply(modifier=mod.name)
        cur = count_tris(obj)
        if cur > tri_max:
            modd = obj.modifiers.new(name="B1DecimateFit", type="DECIMATE")
            modd.decimate_type = "COLLAPSE"
            modd.ratio = float(tri_target) / float(cur)
            modd.use_collapse_triangulate = True
            bpy.ops.object.modifier_apply(modifier=modd.name)
            cur = count_tris(obj)
    return cur


def rotate_z(obj: bpy.types.Object, deg: float) -> None:
    if abs(deg) < 1e-4:
        return
    m = Matrix.Rotation(math.radians(deg), 4, "Z")
    for v in obj.data.vertices:
        v.co = m @ v.co
    obj.data.update()


def center_and_ground(obj: bpy.types.Object) -> tuple[float, float, float]:
    pts = [v.co for v in obj.data.vertices]
    min_x, max_x = min(p.x for p in pts), max(p.x for p in pts)
    min_y, max_y = min(p.y for p in pts), max(p.y for p in pts)
    min_z, max_z = min(p.z for p in pts), max(p.z for p in pts)
    cx = 0.5 * (min_x + max_x)
    cy = 0.5 * (min_y + max_y)
    for v in obj.data.vertices:
        v.co.x -= cx
        v.co.y -= cy
        v.co.z -= min_z
    obj.data.update()
    return (max_x - min_x), (max_y - min_y), (max_z - min_z)


def scale_uniform(obj: bpy.types.Object, sc: float) -> None:
    for v in obj.data.vertices:
        v.co *= sc
    obj.data.update()


def _get_or_make_mat(name: str, rgba: tuple, roughness: float = 0.72, metallic: float = 0.0) -> bpy.types.Material:
    mat = bpy.data.materials.get(name)
    if mat is None:
        mat = bpy.data.materials.new(name=name)
        mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf is not None:
        bsdf.inputs["Base Color"].default_value = rgba
        bsdf.inputs["Roughness"].default_value = roughness
        bsdf.inputs["Metallic"].default_value = metallic
    return mat


def _join_temp_bm(obj: bpy.types.Object, bm: bmesh.types.BMesh, mat: bpy.types.Material, part_name: str) -> None:
    bm.normal_update()
    mesh = bpy.data.meshes.new(part_name + "_Mesh")
    bm.to_mesh(mesh)
    bm.free()
    # Assign simple box UVs so Godot snow_accumulate.gdshader samples cleanly without NaNs
    if not mesh.uv_layers:
        mesh.uv_layers.new(name="UVMap")
    uv_data = mesh.uv_layers.active.data
    verts = mesh.vertices
    for poly in mesh.polygons:
        n = poly.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for li in poly.loop_indices:
            co = verts[mesh.loops[li].vertex_index].co
            if az >= ax and az >= ay:
                uv_data[li].uv = (co.x * 0.2, co.y * 0.2)
            elif ax >= ay and ax >= az:
                uv_data[li].uv = (co.y * 0.2, co.z * 0.2)
            else:
                uv_data[li].uv = (co.x * 0.2, co.z * 0.2)
    mesh.materials.append(mat)
    part_obj = bpy.data.objects.new(part_name, mesh)
    bpy.context.collection.objects.link(part_obj)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    part_obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.join()
    obj.data.update()


def _add_box_to_bm(bm: bmesh.types.BMesh, mn_x: float, mx_x: float, mn_y: float, mx_y: float, mn_z: float, mx_z: float) -> None:
    c = [
        bm.verts.new(Vector((mn_x, mn_y, mn_z))),
        bm.verts.new(Vector((mx_x, mn_y, mn_z))),
        bm.verts.new(Vector((mx_x, mx_y, mn_z))),
        bm.verts.new(Vector((mn_x, mx_y, mn_z))),
        bm.verts.new(Vector((mn_x, mn_y, mx_z))),
        bm.verts.new(Vector((mx_x, mn_y, mx_z))),
        bm.verts.new(Vector((mx_x, mx_y, mx_z))),
        bm.verts.new(Vector((mn_x, mx_y, mx_z))),
    ]
    bm.faces.new((c[0], c[1], c[5], c[4]))  # -Y front
    bm.faces.new((c[2], c[3], c[7], c[6]))  # +Y back
    bm.faces.new((c[1], c[2], c[6], c[5]))  # +X right
    bm.faces.new((c[3], c[0], c[4], c[7]))  # -X left
    bm.faces.new((c[4], c[5], c[6], c[7]))  # +Z top
    bm.faces.new((c[3], c[2], c[1], c[0]))  # -Z bottom


def _seal_wisdom_sea_gaps(obj: bpy.types.Object) -> None:
    """Surgically close Tripo Nexus-v2.0 missing upper frieze wall & concave yellow top roof slopes."""
    pts = [v.co for v in obj.data.vertices if v.co.z >= 0.0]
    h_max = max(p.z for p in pts)

    # 1. Measure EXACT asymmetric outer wall bounds in the open frieze gap band [38%..43% H]
    #    (Handles center shift from protruding front marble stairs with zero overshoot!)
    gap_pts = [p for p in pts if 0.37 * h_max <= p.z <= 0.43 * h_max]
    if len(gap_pts) >= 8:
        gxs = sorted(p.x for p in gap_pts)
        gys = sorted(p.y for p in gap_pts)
        lo_k = int(len(gxs) * 0.02)
        hi_k = max(lo_k, int(len(gxs) * 0.98) - 1)
        wx_min, wx_max = gxs[lo_k] * 0.97, gxs[hi_k] * 0.97
        wy_min, wy_max = gys[lo_k] * 0.97, gys[hi_k] * 0.97
    else:
        wx_min, wx_max, wy_min, wy_max = -8.4, 8.4, -4.9, 7.1

    # Deep imperial jade-teal frieze band flush inside corner pillars [34.8%..55% H]
    mat_frieze = _get_or_make_mat("B1_WisdomFriezeTeal", (0.14, 0.27, 0.20, 1.0), roughness=0.66)
    bm_f = bmesh.new()
    _add_box_to_bm(bm_f, wx_min, wx_max, wy_min, wy_max, 0.348 * h_max, 0.55 * h_max)
    _join_temp_bm(obj, bm_f, mat_frieze, "WisdomSea_FriezeSeal")

    # Recessed dark vermilion/mahogany interior backstop behind the 3 arched portals
    mat_door = _get_or_make_mat("B1_WisdomDoorDark", (0.20, 0.06, 0.05, 1.0), roughness=0.72)
    bm_d = bmesh.new()
    _add_box_to_bm(bm_d, wx_min * 0.88, wx_max * 0.88, wy_min * 0.62, wy_max * 0.88, 0.10 * h_max, 0.355 * h_max)
    _join_temp_bm(obj, bm_d, mat_door, "WisdomSea_DoorSeal")

    # 2. Measure upper story eave span [72%..80% H] and ridge [~90% H]
    up_pts = [p for p in pts if 0.72 * h_max <= p.z <= 0.80 * h_max]
    up_ax = sorted(abs(p.x) for p in up_pts)
    up_ay = sorted(abs(p.y) for p in up_pts)
    up_hx = up_ax[int(len(up_ax) * 0.94)] if up_ax else 8.8
    up_hy = up_ay[int(len(up_ay) * 0.94)] if up_ay else 7.2
    z_eave = 0.768 * h_max
    z_ridge = 0.896 * h_max

    mat_roof = _get_or_make_mat("B1_WisdomRoofGold", (0.72, 0.50, 0.18, 1.0), roughness=0.44)
    bm_r = bmesh.new()
    _add_box_to_bm(bm_r, -up_hx * 0.72, up_hx * 0.72, wy_min * 0.72, wy_max * 0.72, 0.74 * h_max, z_eave + 0.35)

    # Concave imperial gable roof slopes seated cleanly INSIDE the upturned green eaves & dragon ridges
    n_rings = 6
    n_cols = 14
    x_span = up_hx * 0.86
    y_eave = up_hy * 0.78
    y_ridge = 0.22
    y_ctr = 0.5 * (wy_min + wy_max) * 0.35
    for side in (-1.0, 1.0):
        grid = []
        for r in range(n_rings + 1):
            t = float(r) / float(n_rings)
            y_val = y_ctr + side * (y_eave * (1.0 - t) + y_ridge * t)
            z_base = z_eave + (z_ridge - z_eave) * (t ** 1.48) + 0.24 * ((1.0 - t) ** 2.6)
            row = []
            for c in range(n_cols + 1):
                u = float(c) / float(n_cols)
                x_val = -x_span + 2.0 * x_span * u
                rib = 0.12 * math.sin(u * math.pi * n_cols * 2.0) * (1.0 - t * 0.30)
                row.append(bm_r.verts.new(Vector((x_val, y_val, z_base + rib))))
            grid.append(row)
        for r in range(n_rings):
            for c in range(n_cols):
                v00, v10, v11, v01 = grid[r][c], grid[r][c + 1], grid[r + 1][c + 1], grid[r + 1][c]
                if side < 0:
                    f = bm_r.faces.new((v00, v10, v11, v01))
                else:
                    f = bm_r.faces.new((v10, v00, v01, v11))
                f.smooth = True

    for sx in (-1.0, 1.0):
        xv = sx * (x_span * 0.90)
        a0 = bm_r.verts.new(Vector((xv, y_ctr - y_eave * 0.80, z_eave)))
        a1 = bm_r.verts.new(Vector((xv, y_ctr + y_eave * 0.80, z_eave)))
        ap = bm_r.verts.new(Vector((xv, y_ctr, z_ridge - 0.15)))
        if sx > 0:
            bm_r.faces.new((a0, a1, ap))
        else:
            bm_r.faces.new((a1, a0, ap))

    _add_box_to_bm(bm_r, -x_span * 0.92, x_span * 0.92, y_ctr - 0.34, y_ctr + 0.34, z_ridge - 0.18, z_ridge + 0.42)
    _join_temp_bm(obj, bm_r, mat_roof, "WisdomSea_RoofSeal")
    print(f"WISDOM_SEA_SEALED wx=[{wx_min:.2f},{wx_max:.2f}] wy=[{wy_min:.2f},{wy_max:.2f}] y_ctr={y_ctr:.2f}")


def extrude_box_foot(obj: bpy.types.Object, foot_depth: float, flat_tol: float, shrink: float = 0.86) -> None:
    """Flatten lowest rim to Z=0 and attach a tucked carved-limestone skirt strictly inside core plinth."""
    if foot_depth <= 0.0:
        return
    verts = obj.data.vertices
    min_z = min(v.co.z for v in verts)
    max_z = max(v.co.z for v in verts)
    h = max(0.1, max_z - min_z)
    for v in verts:
        if v.co.z - min_z <= flat_tol:
            v.co.z = 0.0
    obj.data.update()

    # Sample footprint from core plinth band (4%..14% H) with tight inner percentiles (ignore protruding stairs!)
    core_pts = [v.co for v in obj.data.vertices if 0.04 * h <= v.co.z <= 0.14 * h]
    if len(core_pts) < 12:
        core_pts = [v.co for v in obj.data.vertices if v.co.z <= max(flat_tol * 4.0, 0.28)]
    if not core_pts:
        return

    xs = sorted(p.x for p in core_pts)
    ys = sorted(p.y for p in core_pts)
    k = max(0, int(len(xs) * 0.12))
    mn_x, mx_x = xs[k] * shrink, xs[-1 - k] * shrink
    mn_y, mx_y = ys[k] * shrink, ys[-1 - k] * shrink
    z_top = 0.10
    z_bot = -foot_depth

    mat_foot = _get_or_make_mat("B1_FootLimestone", (0.74, 0.72, 0.69, 1.0), roughness=0.86)
    bm = bmesh.new()
    t0 = bm.verts.new(Vector((mn_x, mn_y, z_top)))
    t1 = bm.verts.new(Vector((mx_x, mn_y, z_top)))
    t2 = bm.verts.new(Vector((mx_x, mx_y, z_top)))
    t3 = bm.verts.new(Vector((mn_x, mx_y, z_top)))
    b0 = bm.verts.new(Vector((mn_x, mn_y, z_bot)))
    b1 = bm.verts.new(Vector((mx_x, mn_y, z_bot)))
    b2 = bm.verts.new(Vector((mx_x, mx_y, z_bot)))
    b3 = bm.verts.new(Vector((mn_x, mx_y, z_bot)))
    bc = bm.verts.new(Vector((0.5 * (mn_x + mx_x), 0.5 * (mn_y + mx_y), z_bot)))

    bm.faces.new((t0, b0, b1, t1))
    bm.faces.new((t1, b1, b2, t2))
    bm.faces.new((t2, b2, b3, t3))
    bm.faces.new((t3, b3, b0, t0))
    bm.faces.new((b1, b0, bc))
    bm.faces.new((b2, b1, bc))
    bm.faces.new((b3, b2, bc))
    bm.faces.new((b0, b3, bc))

    _join_temp_bm(obj, bm, mat_foot, f"{obj.name}_LimestoneFoot")


def measure_xumizuo_deck_z(obj: bpy.types.Object) -> float:
    """Estimate top flat stone deck height inside the upper marble parapet balustrade."""
    pts = [v.co for v in obj.data.vertices if v.co.z >= 0.0]
    max_z = max(p.z for p in pts)
    min_z = min(p.z for p in pts)
    h = max_z - min_z
    # Take inner core region (avoiding outer parapet posts at rim)
    xs = [abs(p.x) for p in pts]
    ys = [abs(p.y) for p in pts]
    core_x = max(xs) * 0.55
    core_y = max(ys) * 0.45
    # Histogram top-half Z inside inner rectangle: flat stone platform creates a massive spike!
    cands = [p.z for p in pts if abs(p.x) <= core_x and abs(p.y) <= core_y and p.z >= min_z + 0.55 * h]
    if not cands:
        return max_z * 0.84
    n_bins = 48
    lo = min(cands)
    hi = max(cands)
    span = max(0.01, hi - lo)
    bins = [0] * n_bins
    for z in cands:
        bi = min(n_bins - 1, int((z - lo) / span * n_bins))
        bins[bi] += 1
    best_i = max(range(n_bins), key=lambda i: bins[i])
    deck_z = lo + (best_i + 0.5) / float(n_bins) * span
    print(f"XUMIZUO_DECK_DETECT raw_deck_z={deck_z:.3f} raw_max_z={max_z:.3f} ratio={deck_z/max_z:.3f} hits={bins[best_i]}")
    return deck_z


def measure_eaves_rect(obj: bpy.types.Object, windows: list[tuple[float, float]]) -> list[dict]:
    pts = [v.co for v in obj.data.vertices if v.co.z >= 0.0]
    max_z = max(p.z for p in pts)
    n_s = 64
    dz = max_z / float(n_s)
    rx = [0.0] * n_s
    ry = [0.0] * n_s
    for p in pts:
        si = min(n_s - 1, max(0, int(p.z / dz)))
        rx[si] = max(rx[si], abs(p.x))
        ry[si] = max(ry[si], abs(p.y))
    out = []
    for f0, f1 in windows:
        i0 = max(0, int(f0 * n_s))
        i1 = min(n_s - 1, int(f1 * n_s))
        bi = max(range(i0, i1 + 1), key=lambda i: rx[i] + ry[i])
        out.append({
            "y": round((bi + 0.5) * dz - 0.35, 3),
            "half_x": round(rx[bi] * 0.88, 3),
            "half_y": round(ry[bi] * 0.88, 3),
        })
    return out


def render_4view_check(asset_name: str, obj: bpy.types.Object) -> str:
    os.makedirs(CHECK_DIR, exist_ok=True)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE_NEXT"
    scene.render.resolution_x = 640
    scene.render.resolution_y = 640
    scene.view_settings.view_transform = "AgX"

    world = bpy.data.worlds.new("B1CheckWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = (0.78, 0.83, 0.89, 1.0)
    bg.inputs["Strength"].default_value = 0.95

    sun = bpy.data.lights.new("KeySun", type="SUN")
    sun.energy = 3.0
    so = bpy.data.objects.new("KeySun", sun)
    scene.collection.objects.link(so)
    so.rotation_euler = (math.radians(52.0), math.radians(10.0), math.radians(-30.0))

    fill = bpy.data.lights.new("FillSun", type="SUN")
    fill.energy = 1.4
    fo = bpy.data.objects.new("FillSun", fill)
    scene.collection.objects.link(fo)
    fo.rotation_euler = (math.radians(65.0), 0.0, math.radians(145.0))

    pts = [v.co for v in obj.data.vertices]
    mn = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    mx = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    ctr = (mn + mx) * 0.5
    span = max(mx.x - mn.x, mx.y - mn.y, mx.z - mn.z)
    dist = max(span * 1.55, 1.0)

    cam_d = bpy.data.cameras.new("CheckCam")
    cam_d.lens = 45.0
    cam_d.clip_start = 0.05
    cam_d.clip_end = 600.0
    cam_o = bpy.data.objects.new("CheckCam", cam_d)
    scene.collection.objects.link(cam_o)
    scene.camera = cam_o

    # Tile order: Front (-Y), 3/4 Front-Right, Side (+X), Back (+Y)
    angles = [
        ("front", Vector((0.0, -dist, span * 0.10))),
        ("hero", Vector((dist * 0.68, -dist * 0.72, span * 0.24))),
        ("side", Vector((dist, 0.0, span * 0.10))),
        ("back", Vector((0.0, dist, span * 0.10))),
    ]
    files = []
    for tag, off in angles:
        cam_o.location = ctr + off
        cam_o.rotation_euler = (ctr - cam_o.location).to_track_quat("-Z", "Y").to_euler()
        p = os.path.join(CHECK_DIR, f"{asset_name}_{tag}.png")
        scene.render.filepath = p
        bpy.ops.render.render(write_still=True)
        files.append(p)

    out_sheet = os.path.join(CHECK_DIR, f"{asset_name}_check.png")
    cmd = [
        "ffmpeg", "-y", "-hide_banner", "-loglevel", "error",
        "-i", files[0], "-i", files[1], "-i", files[2], "-i", files[3],
        "-filter_complex", "[0:v][1:v][2:v][3:v]xstack=inputs=4:layout=0_0|w0_0|0_h0|w0_h0[v]",
        "-map", "[v]", out_sheet,
    ]
    subprocess.run(cmd, check=True)
    return out_sheet


def main() -> None:
    args = parse_args()
    name = args["asset"]
    in_glb = args["in"]
    if name not in SPECS:
        raise ValueError(f"Unknown asset {name}")
    if not os.path.isfile(in_glb):
        raise FileNotFoundError(in_glb)

    spec = SPECS[name]
    os.makedirs(REFINED_DIR, exist_ok=True)
    clear_scene()
    bpy.ops.import_scene.gltf(filepath=in_glb)
    remove_stray_objects()
    obj = join_and_bake_meshes()
    obj.name = name
    obj.data.name = f"{name}Mesh"

    meta = {"asset": name, "raw_tris": count_tris(obj)}
    tex_info = cap_textures(spec["max_tex"])

    if args["yaw_deg"] is not None:
        rotate_z(obj, args["yaw_deg"])
        meta["yaw_applied_deg"] = args["yaw_deg"]

    span_x, span_y, span_z = center_and_ground(obj)

    if name == "WisdomSea":
        if args["yaw_deg"] is None:
            rotate_z(obj, -90.0)
            span_x, span_y, span_z = center_and_ground(obj)
            meta["yaw_applied_deg"] = -90.0
        sc_xy = spec["target_span_x"] / max(0.01, span_x)
        sc_z = sc_xy * spec["z_fit"]
        for v in obj.data.vertices:
            v.co.x *= sc_xy
            v.co.y *= sc_xy
            v.co.z *= sc_z
        obj.data.update()
        _seal_wisdom_sea_gaps(obj)
        decimate_to_range(obj, spec["tri_min"], spec["tri_max"], spec["tri_target"])
        extrude_box_foot(obj, spec["foot_depth"], flat_tol=0.22, shrink=0.86)
        eaves = measure_eaves_rect(obj, [(0.42, 0.62), (0.68, 0.86)])
        meta["eave1"] = eaves[0]
        meta["eave2"] = eaves[1]

    elif name == "HillsidePavilion":
        scale_uniform(obj, spec["target_span_x"] / max(0.01, max(span_x, span_y)))
        decimate_to_range(obj, spec["tri_min"], spec["tri_max"], spec["tri_target"])
        extrude_box_foot(obj, spec["foot_depth"], flat_tol=0.14, shrink=0.84)
        eaves = measure_eaves_rect(obj, [(0.44, 0.64), (0.66, 0.84)])
        meta["eave1"] = eaves[0]
        meta["eave2"] = eaves[1]

    elif name == "ChevronGatePavilion":
        if args["yaw_deg"] is None and span_y > span_x * 1.12:
            rotate_z(obj, 90.0)
            span_x, span_y, span_z = center_and_ground(obj)
            meta["yaw_applied_deg"] = 90.0
        scale_uniform(obj, spec["target_span_x"] / max(0.01, span_x))
        decimate_to_range(obj, spec["tri_min"], spec["tri_max"], spec["tri_target"])
        extrude_box_foot(obj, spec["foot_depth"], flat_tol=0.16, shrink=0.94)
        eaves = measure_eaves_rect(obj, [(0.62, 0.84)])
        meta["eave"] = eaves[0]

    elif name == "XumizuoBastion":
        if args["yaw_deg"] is None and span_y > span_x * 1.12:
            rotate_z(obj, 90.0)
            span_x, span_y, span_z = center_and_ground(obj)
            meta["yaw_applied_deg"] = 90.0
        raw_deck = measure_xumizuo_deck_z(obj)
        z_sc = spec["target_deck_z"] / max(0.01, raw_deck)
        raw_w_after_z = span_x * z_sc
        target_w = max(48.0, min(58.0, raw_w_after_z))
        xy_sc = target_w / max(0.01, span_x)
        if abs(xy_sc / z_sc - 1.0) > 0.18:
            xy_sc = z_sc * (1.18 if xy_sc > z_sc else 0.82)
        for v in obj.data.vertices:
            v.co.x *= xy_sc
            v.co.y *= xy_sc
            v.co.z *= z_sc
        obj.data.update()
        decimate_to_range(obj, spec["tri_min"], spec["tri_max"], spec["tri_target"])
        extrude_box_foot(obj, spec["foot_depth"], flat_tol=0.28, shrink=0.94)
        final_deck = measure_xumizuo_deck_z(obj)
        meta["deck_y"] = round(final_deck, 3)
        meta["cornice_y"] = round(final_deck - 0.9, 3)
        meta["scale_xy_z"] = [round(xy_sc, 3), round(z_sc, 3)]

    elif name == "TaihuCliff":
        scale_uniform(obj, spec["target_h"] / max(0.01, span_z))
        decimate_to_range(obj, spec["tri_min"], spec["tri_max"], spec["tri_target"])
        extrude_box_foot(obj, spec["foot_depth"], flat_tol=0.14, shrink=0.88)
        if len(obj.data.polygons) > 0:
            obj.data.polygons.foreach_set("use_smooth", [True] * len(obj.data.polygons))

    pts = [v.co for v in obj.data.vertices]
    meta["final_tris"] = count_tris(obj)
    meta["span_xyz_blender"] = [
        round(max(p.x for p in pts) - min(p.x for p in pts), 3),
        round(max(p.y for p in pts) - min(p.y for p in pts), 3),
        round(max(p.z for p in pts) - min(p.z for p in pts), 3),
    ]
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

    # Write meta.json into scratch/refined ONLY so Bridge won't auto-suffix TripoModels/<Name>_1
    meta_out = os.path.join(REFINED_DIR, spec["meta_file"])
    with open(meta_out, "w", encoding="utf-8") as f:
        json.dump(meta, f, indent=2, ensure_ascii=False)
    meta["meta_out"] = meta_out

    sheet = render_4view_check(name, obj)
    print(f"REFINE_B1_OK {name} | {json.dumps(meta, ensure_ascii=False)}")
    print(f"CHECK_SHEET {sheet}")


if __name__ == "__main__":
    main()
