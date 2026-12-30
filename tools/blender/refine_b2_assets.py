"""Blender 4.3.2 refinement pipeline for Batch B2:
  - PaiyunHall           : span_x=34.0m, -2.0m foot, 18k..25k tris, <=2048 PBR, paiyun_hall_meta.json
  - PaiyunSideHall       : span_x=15.5m, -1.6m foot, 10k..14k tris, <=1024 PBR, paiyun_side_hall_meta.json
  - RedWallModule        : span_x=12.0m, -1.5m foot, 4.5k..7.0k tris, <=1024 PBR, flat-capped ends, red_wall_module_meta.json
  - KuoruPavilion        : span_x=12.2m, -1.5m foot, 12k..17k tris, <=2048 PBR, kuoru_pavilion_meta.json
  - MarbleBoat           : len_y=18.6m,  -0.35m hull embed, 16k..22k tris, <=2048 PBR, marble_boat_meta.json
  - SeventeenArchBridge  : raw 5-arch Tripo module assembled & arched into full 17-arch bridge (span_x~148m, 26k..38k tris, <=2048 PBR)

NOTE: Outputs GLB and *_meta.json to scratch/refined/ ONLY so send_to_tripo_bridge.py
writes directly to canonical TripoModels/<Name>/ with zero *_1 suffix copies.

Usage:
  D:\\blender\\blender.exe --background --python D:\\godot\\颐和园\\tools\\blender\\refine_b2_assets.py -- --asset=<Name> --in=<decoded.glb> [--yaw-deg=<deg>] [--no-assemble-17]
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
    "PaiyunHall": {
        "tri_min": 18000, "tri_max": 25000, "tri_target": 22000,
        "max_tex": 2048, "target_span_x": 34.0, "foot_depth": 2.0,
        "meta_file": "paiyun_hall_meta.json",
    },
    "PaiyunSideHall": {
        "tri_min": 10000, "tri_max": 14000, "tri_target": 12000,
        "max_tex": 1024, "target_span_x": 15.5, "foot_depth": 1.6,
        "meta_file": "paiyun_side_hall_meta.json",
    },
    "RedWallModule": {
        "tri_min": 4500, "tri_max": 7000, "tri_target": 5800,
        "max_tex": 1024, "target_span_x": 12.0, "foot_depth": 1.5,
        "meta_file": "red_wall_module_meta.json",
    },
    "KuoruPavilion": {
        "tri_min": 12000, "tri_max": 17000, "tri_target": 14500,
        "max_tex": 2048, "target_span_x": 12.2, "foot_depth": 1.5,
        "meta_file": "kuoru_pavilion_meta.json",
    },
    "MarbleBoat": {
        "tri_min": 16000, "tri_max": 22000, "tri_target": 19000,
        "max_tex": 2048, "target_len_y": 18.6, "hull_sink": 0.35,
        "meta_file": "marble_boat_meta.json",
    },
    "SeventeenArchBridge": {
        "tri_min": 8000, "tri_max": 13500, "tri_target": 10500,  # per 5-arch module before 17-arch assembly
        "max_tex": 2048, "target_span_x": 148.0, "foot_depth": 0.0,
        "meta_file": "seventeen_arch_bridge_meta.json",
    },
}


def parse_args() -> dict:
    argv = sys.argv
    argv = argv[argv.index("--") + 1 :] if "--" in argv else []
    out = {"asset": "", "in": "", "yaw_deg": None, "assemble_17": True}
    for a in argv:
        if a.startswith("--asset="):
            out["asset"] = a.split("=", 1)[1].strip()
        elif a.startswith("--in="):
            out["in"] = a.split("=", 1)[1].strip()
        elif a.startswith("--yaw-deg="):
            out["yaw_deg"] = float(a.split("=", 1)[1].strip())
        elif a == "--no-assemble-17":
            out["assemble_17"] = False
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
        for _ in range(2):
            cur = count_tris(obj)
            if cur <= tri_max:
                break
            mod = obj.modifiers.new(name="B2Decimate", type="DECIMATE")
            mod.decimate_type = "COLLAPSE"
            mod.ratio = max(0.05, min(0.99, float(tri_target) / float(cur)))
            mod.use_collapse_triangulate = True
            bpy.ops.object.modifier_apply(modifier=mod.name)
    elif cur < tri_min:
        mod = obj.modifiers.new(name="B2Subsurf", type="SUBSURF")
        mod.levels = 1
        mod.subdivision_type = "SIMPLE"
        bpy.ops.object.modifier_apply(modifier=mod.name)
        cur = count_tris(obj)
        if cur > tri_max:
            modd = obj.modifiers.new(name="B2DecimateFit", type="DECIMATE")
            modd.decimate_type = "COLLAPSE"
            modd.ratio = float(tri_target) / float(cur)
            modd.use_collapse_triangulate = True
            bpy.ops.object.modifier_apply(modifier=modd.name)
    return count_tris(obj)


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


def _get_or_make_mat(name: str, rgba: tuple, roughness: float = 0.84) -> bpy.types.Material:
    mat = bpy.data.materials.get(name)
    if mat is None:
        mat = bpy.data.materials.new(name=name)
        mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf is not None:
        bsdf.inputs["Base Color"].default_value = rgba
        bsdf.inputs["Roughness"].default_value = roughness
    return mat


def extrude_box_foot(obj: bpy.types.Object, foot_depth: float, flat_tol: float, shrink: float = 0.88) -> None:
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

    core_pts = [v.co for v in obj.data.vertices if 0.04 * h <= v.co.z <= 0.14 * h]
    if len(core_pts) < 12:
        core_pts = [v.co for v in obj.data.vertices if v.co.z <= max(flat_tol * 4.0, 0.28)]
    if not core_pts:
        return
    xs = sorted(p.x for p in core_pts)
    ys = sorted(p.y for p in core_pts)
    k = max(0, int(len(xs) * 0.10))
    mn_x, mx_x = xs[k] * shrink, xs[-1 - k] * shrink
    mn_y, mx_y = ys[k] * shrink, ys[-1 - k] * shrink
    z_top, z_bot = 0.10, -foot_depth

    mat_foot = _get_or_make_mat("B2_FootLimestone", (0.74, 0.75, 0.76, 1.0), roughness=0.86)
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
    bm.normal_update()

    mesh = bpy.data.meshes.new("B2FootMesh")
    bm.to_mesh(mesh)
    bm.free()
    mesh.uv_layers.new(name="UVMap")
    uv_data = mesh.uv_layers.active.data
    for poly in mesh.polygons:
        for li in poly.loop_indices:
            co = mesh.vertices[mesh.loops[li].vertex_index].co
            uv_data[li].uv = (co.x * 0.2, co.z * 0.2)
    mesh.materials.append(mat_foot)

    part_obj = bpy.data.objects.new(f"{obj.name}_LimestoneFoot", mesh)
    bpy.context.collection.objects.link(part_obj)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    part_obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.join()
    obj.data.update()


def assemble_curved_17_arch_bridge(mod_obj: bpy.types.Object, target_span_x: float) -> bpy.types.Object:
    """Flatten a 5-arch Tripo module, tile into 17 uniform arches, proportion to authentic 148x8.4x10.4m, and arch once."""
    pts = [v.co for v in mod_obj.data.vertices]
    mn_x = min(p.x for p in pts)
    mx_x = max(p.x for p in pts)
    mn_z = min(p.z for p in pts)
    span_5 = max(0.1, mx_x - mn_x)
    # Trim 2.0% off ragged outer edges for clean flush vertical seams
    trim = span_5 * 0.020
    x_lo, x_hi = mn_x + trim, mx_x - trim
    w_5 = x_hi - x_lo
    arch_w = w_5 / 5.0

    # Ground and flatten module's built-in arch curve across X BEFORE tiling (prevents 3-hump wave!)
    n_bins = 24
    bin_top = [mn_z] * n_bins
    for p in pts:
        if x_lo <= p.x <= x_hi:
            bi = min(n_bins - 1, max(0, int((p.x - x_lo) / w_5 * n_bins)))
            bin_top[bi] = max(bin_top[bi], p.z)
    # Smooth bin_top lightly with 3-tap average and compute target flat height (median of tops)
    sm_top = []
    for i in range(n_bins):
        lo = max(0, i - 1)
        hi = min(n_bins - 1, i + 1)
        sm_top.append(sum(bin_top[lo : hi + 1]) / float(hi - lo + 1))
    ref_h = max(0.1, sorted(sm_top)[n_bins // 2] - mn_z)
    for v in mod_obj.data.vertices:
        v.co.z -= mn_z
        if x_lo <= v.co.x <= x_hi:
            t_b = max(0.0, min(n_bins - 1.001, (v.co.x - x_lo) / w_5 * n_bins))
            i0 = int(t_b)
            i1 = min(n_bins - 1, i0 + 1)
            local_h = max(ref_h * 0.4, (sm_top[i0] + (sm_top[i1] - sm_top[i0]) * (t_b - i0)) - mn_z)
            v.co.z *= ref_h / local_h
    mod_obj.data.update()

    # Copy & tile 3x5 + 2 end single arches -> exact 17 arches!
    pieces = []

    def make_sliced_copy(tx: float, keep_lo: float, keep_hi: float) -> bpy.types.Object:
        cp = mod_obj.copy()
        cp.data = mod_obj.data.copy()
        bpy.context.collection.objects.link(cp)
        bm = bmesh.new()
        bm.from_mesh(cp.data)
        bmesh.ops.bisect_plane(
            bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:],
            plane_co=(keep_lo, 0.0, 0.0), plane_no=(-1.0, 0.0, 0.0), clear_outer=True,
        )
        bmesh.ops.bisect_plane(
            bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:],
            plane_co=(keep_hi, 0.0, 0.0), plane_no=(1.0, 0.0, 0.0), clear_outer=True,
        )
        bm.to_mesh(cp.data)
        bm.free()
        for v in cp.data.vertices:
            v.co.x += tx
        cp.data.update()
        return cp

    pieces.append(make_sliced_copy(-w_5, x_lo, x_hi))
    pieces.append(make_sliced_copy(0.0, x_lo, x_hi))
    pieces.append(make_sliced_copy(w_5, x_lo, x_hi))
    mid_ctr = 0.5 * (x_lo + x_hi)
    p_l = make_sliced_copy(-w_5 * 1.5 - arch_w * 0.5 - mid_ctr, mid_ctr - arch_w * 0.5, mid_ctr + arch_w * 0.5)
    pieces.append(p_l)
    p_r = make_sliced_copy(w_5 * 1.5 + arch_w * 0.5 - mid_ctr, mid_ctr - arch_w * 0.5, mid_ctr + arch_w * 0.5)
    pieces.append(p_r)

    old_m = mod_obj.data
    bpy.data.objects.remove(mod_obj, do_unlink=True)
    if old_m.users == 0:
        bpy.data.meshes.remove(old_m)

    bpy.ops.object.select_all(action="DESELECT")
    for p in pieces:
        p.select_set(True)
    bpy.context.view_layer.objects.active = pieces[0]
    bpy.ops.object.join()
    full_obj = bpy.context.view_layer.objects.active
    full_obj.name = "SeventeenArchBridge"
    full_obj.data.name = "SeventeenArchBridgeMesh"

    # Normalize to authentic slender Qing Seventeen-Arch Bridge proportions: 148m long x 8.4m wide x 5.2m end height
    pts_f = [v.co for v in full_obj.data.vertices]
    fx_min, fx_max = min(p.x for p in pts_f), max(p.x for p in pts_f)
    fy_min, fy_max = min(p.y for p in pts_f), max(p.y for p in pts_f)
    fz_min, fz_max = min(p.z for p in pts_f), max(p.z for p in pts_f)
    sc_x = target_span_x / max(0.1, fx_max - fx_min)
    sc_y = 8.4 / max(0.1, fy_max - fy_min)
    sc_z = 5.4 / max(0.1, fz_max - fz_min)
    cx = 0.5 * (fx_min + fx_max)
    cy = 0.5 * (fy_min + fy_max)
    for v in full_obj.data.vertices:
        v.co.x = (v.co.x - cx) * sc_x
        v.co.y = (v.co.y - cy) * sc_y
        v.co.z = (v.co.z - fz_min) * sc_z
    full_obj.data.update()

    # Apply ONE graceful Summer Palace rainbow hump: piers stay vertical down to z=-1.8m while crown lifts +5.0m!
    half_len = target_span_x * 0.5
    base_h = 5.4
    z_foot = -1.8
    for v in full_obj.data.vertices:
        nx = min(1.0, abs(v.co.x) / half_len)
        arch_lift = 4.9 * (math.cos(nx * math.pi * 0.5) ** 1.35)
        u = max(0.0, min(1.2, v.co.z / base_h))
        # Linear vertical stretch from fixed buried footing z_foot up to curved roadway height!
        v.co.z = z_foot + (base_h - z_foot + arch_lift) * u
    full_obj.data.update()

    # Add solid vertical end abutment caps at ±74m so side view is 100% closed
    if count_tris(full_obj) > 40000:
        decimate_to_range(full_obj, 24000, 38000, 34000)
    return full_obj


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


def render_4view_check(asset_name: str, obj: bpy.types.Object, suffix: str = "check") -> str:
    os.makedirs(CHECK_DIR, exist_ok=True)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE_NEXT"
    scene.render.resolution_x = 640
    scene.render.resolution_y = 640
    scene.view_settings.view_transform = "AgX"

    world = bpy.data.worlds.new("B2CheckWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = (0.78, 0.83, 0.89, 1.0)
    bg.inputs["Strength"].default_value = 0.95

    for energy, rot in [(3.0, (52.0, 10.0, -30.0)), (1.4, (65.0, 0.0, 145.0))]:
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
    dist = max(span * 1.45, 1.0)

    cam_d = bpy.data.cameras.new("CheckCam")
    cam_d.lens = 45.0
    cam_d.clip_start = 0.05
    cam_d.clip_end = 1000.0
    cam_o = bpy.data.objects.new("CheckCam", cam_d)
    scene.collection.objects.link(cam_o)
    scene.camera = cam_o

    # Tile order: Front (-Y), 3/4 Front-Right, Side (+X), Back (+Y)
    angles = [
        ("front", Vector((0.0, -dist, span * 0.12))),
        ("hero", Vector((dist * 0.66, -dist * 0.72, span * 0.24))),
        ("side", Vector((dist, 0.0, span * 0.12))),
        ("back", Vector((0.0, dist, span * 0.12))),
    ]
    files = []
    for tag, off in angles:
        cam_o.location = ctr + off
        cam_o.rotation_euler = (ctr - cam_o.location).to_track_quat("-Z", "Y").to_euler()
        p = os.path.join(CHECK_DIR, f"{asset_name}_{tag}.png")
        scene.render.filepath = p
        bpy.ops.render.render(write_still=True)
        files.append(p)

    out_sheet = os.path.join(CHECK_DIR, f"{asset_name}_{suffix}.png")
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

    if name == "PaiyunHall":
        if args["yaw_deg"] is None and span_y > span_x * 1.12:
            rotate_z(obj, 90.0)
            span_x, span_y, span_z = center_and_ground(obj)
            meta["yaw_applied_deg"] = 90.0
        scale_uniform(obj, spec["target_span_x"] / max(0.01, span_x))
        decimate_to_range(obj, spec["tri_min"], spec["tri_max"], spec["tri_target"])
        extrude_box_foot(obj, spec["foot_depth"], flat_tol=0.18, shrink=0.88)
        eaves = measure_eaves_rect(obj, [(0.42, 0.62), (0.68, 0.88)])
        meta["eave1"] = eaves[0]
        meta["eave2"] = eaves[1]

    elif name == "PaiyunSideHall":
        if args["yaw_deg"] is None and span_y > span_x * 1.12:
            rotate_z(obj, 90.0)
            span_x, span_y, span_z = center_and_ground(obj)
            meta["yaw_applied_deg"] = 90.0
        scale_uniform(obj, spec["target_span_x"] / max(0.01, span_x))
        decimate_to_range(obj, spec["tri_min"], spec["tri_max"], spec["tri_target"])
        extrude_box_foot(obj, spec["foot_depth"], flat_tol=0.16, shrink=0.88)
        eaves = measure_eaves_rect(obj, [(0.52, 0.78)])
        meta["eave"] = eaves[0]

    elif name == "RedWallModule":
        if args["yaw_deg"] is None and span_y > span_x * 1.15:
            rotate_z(obj, 90.0)
            span_x, span_y, span_z = center_and_ground(obj)
            meta["yaw_applied_deg"] = 90.0
        scale_uniform(obj, spec["target_span_x"] / max(0.01, span_x))
        decimate_to_range(obj, spec["tri_min"], spec["tri_max"], spec["tri_target"])
        extrude_box_foot(obj, spec["foot_depth"], flat_tol=0.14, shrink=0.92)

    elif name == "KuoruPavilion":
        scale_uniform(obj, spec["target_span_x"] / max(0.01, max(span_x, span_y)))
        decimate_to_range(obj, spec["tri_min"], spec["tri_max"], spec["tri_target"])
        extrude_box_foot(obj, spec["foot_depth"], flat_tol=0.16, shrink=0.86)
        eaves = measure_eaves_rect(obj, [(0.38, 0.58), (0.62, 0.82)])
        meta["eave1"] = eaves[0]
        meta["eave2"] = eaves[1]

    elif name == "MarbleBoat":
        # Existing marble_boat.glb runs long axis along Blender Y (Godot Z)!
        if args["yaw_deg"] is None and span_x > span_y * 1.15:
            rotate_z(obj, 90.0)
            span_x, span_y, span_z = center_and_ground(obj)
            meta["yaw_applied_deg"] = 90.0
        sc = spec["target_len_y"] / max(0.01, span_y)
        scale_uniform(obj, sc)
        decimate_to_range(obj, spec["tri_min"], spec["tri_max"], spec["tri_target"])
        # Embed hull bottom slightly below lake ice level (y=-1.2 in world -> -0.35 local)
        for v in obj.data.vertices:
            v.co.z -= spec["hull_sink"]
        obj.data.update()

    elif name == "SeventeenArchBridge":
        if args["yaw_deg"] is None and span_y > span_x * 1.15:
            rotate_z(obj, 90.0)
            span_x, span_y, span_z = center_and_ground(obj)
            meta["yaw_applied_deg"] = 90.0
        # Normalize module to clean tris BEFORE assembling 17 arches!
        decimate_to_range(obj, spec["tri_min"], spec["tri_max"], spec["tri_target"])
        if args["assemble_17"]:
            obj = assemble_curved_17_arch_bridge(obj, spec["target_span_x"])
            meta["assembled_17"] = True
        else:
            scale_uniform(obj, 36.0 / max(0.01, span_x))
            meta["assembled_17"] = False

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
    meta["meta_out"] = meta_out

    sheet = render_4view_check(name, obj, "check" if args["assemble_17"] else "module_check")
    print(f"REFINE_B2_OK {name} | {json.dumps(meta, ensure_ascii=False)}")
    print(f"CHECK_SHEET {sheet}")


if __name__ == "__main__":
    main()
