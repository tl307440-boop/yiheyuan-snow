"""Blender 4.3.2 asset refinement pipeline for Summer Palace Snow upgrade:
- Foxiangge         : align front marble stairs -> Blender -Y (Godot +Z facing lake), scale to
                      ~27m octagonal plinth / ~48m total height, flatten + extrude base foot -0.40m,
                      repair/add straight vertical golden finial spire rod, decimate to 20k..35k tris,
                      cap textures <= 2048, measure y1/y2/y3 & r1/r2/r3 -> foxiangge_meta.json
- SkyLantern        : height 0.48m, origin at bottom mouth center (Z_min=0), decimate 1.5k..3k tris,
                      cap textures <= 1024
- PentatonicLantern : total height 0.72m, origin at body chamber center (Z=0), decimate 2k..4k tris,
                      cap textures <= 1024
- LandmarkLampStand : total height 2.35m, bottom at Z=0 + foot anchor extruded to -0.15m,
                      decimate 5k..8k tris, cap textures <= 2048, measure chamber_y & chamber_r ->
                      landmark_lamp_meta.json

Usage:
  D:\\blender\\blender.exe --background --python D:\\godot\\颐和园\\tools\\blender\\refine_tripo_assets.py -- --asset=Foxiangge --in=<raw.glb>
Optional for Foxiangge manual yaw override if visual inspection detects rotation:
  --yaw-deg=<deg>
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
PROJECT_TRIPO_DIR = r"D:\godot\颐和园\TripoModels"

SPECS = {
    "Foxiangge": {
        "tri_min": 20000,
        "tri_max": 35000,
        "tri_target": 28000,
        "max_tex": 2048,
        "target_h": 48.0,
        "foot_depth": 0.40,
    },
    "SkyLantern": {
        "tri_min": 1500,
        "tri_max": 3000,
        "tri_target": 2250,
        "max_tex": 1024,
        "target_h": 0.48,
        "foot_depth": 0.0,
    },
    "PentatonicLantern": {
        "tri_min": 2000,
        "tri_max": 4000,
        "tri_target": 3000,
        "max_tex": 1024,
        "target_h": 0.72,
        "foot_depth": 0.0,
    },
    "LandmarkLampStand": {
        "tri_min": 5000,
        "tri_max": 8000,
        "tri_target": 6500,
        "max_tex": 2048,
        "target_h": 2.35,
        "foot_depth": 0.15,
    },
}


def parse_args() -> dict:
    argv = sys.argv
    if "--" in argv:
        argv = argv[argv.index("--") + 1 :]
    else:
        argv = []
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
    if cur <= tri_max and cur >= tri_min:
        return cur
    if cur > tri_max:
        ratio = max(0.02, min(0.99, float(tri_target) / float(cur)))
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        mod = obj.modifiers.new(name="AutoDecimate", type="DECIMATE")
        mod.decimate_type = "COLLAPSE"
        mod.ratio = ratio
        mod.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=mod.name)
        cur = count_tris(obj)
        # Fine second nudge if still outside band
        if cur > tri_max:
            ratio2 = max(0.10, float(tri_target) / float(cur))
            mod2 = obj.modifiers.new(name="AutoDecimate2", type="DECIMATE")
            mod2.decimate_type = "COLLAPSE"
            mod2.ratio = ratio2
            mod2.use_collapse_triangulate = True
            bpy.ops.object.modifier_apply(modifier=mod2.name)
            cur = count_tris(obj)
    elif cur < tri_min:
        # Subdivide slightly if below floor so silhouette stays rich
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        mod = obj.modifiers.new(name="SubSurf", type="SUBSURF")
        mod.levels = 1
        mod.subdivision_type = "SIMPLE"
        bpy.ops.object.modifier_apply(modifier=mod.name)
        cur = count_tris(obj)
        if cur > tri_max:
            ratio = float(tri_target) / float(cur)
            modd = obj.modifiers.new(name="DecimateFit", type="DECIMATE")
            modd.decimate_type = "COLLAPSE"
            modd.ratio = ratio
            modd.use_collapse_triangulate = True
            bpy.ops.object.modifier_apply(modifier=modd.name)
            cur = count_tris(obj)
    return cur


def detect_front_stair_angle(obj: bpy.types.Object) -> float:
    """Estimate the azimuth (rad) pointing toward the protruding marble stair wing on Foxiangge base."""
    pts = [v.co for v in obj.data.vertices]
    min_z = min(p.z for p in pts)
    max_z = max(p.z for p in pts)
    h = max_z - min_z
    # Use core upper tower centroid as true octagonal axis (avoids stair bias!)
    core_pts = [p for p in pts if (min_z + 0.35 * h) <= p.z <= (min_z + 0.85 * h)]
    cx = sum(p.x for p in core_pts) / max(1, len(core_pts))
    cy = sum(p.y for p in core_pts) / max(1, len(core_pts))

    # Measure max radial reach across 36 azimuth sectors in the lower stair band [0% .. 14% H]
    band = [p for p in pts if p.z <= min_z + 0.14 * h]
    n_bins = 36
    bins = [0.0] * n_bins
    for p in band:
        dx = p.x - cx
        dy = p.y - cy
        r = math.hypot(dx, dy)
        ang = math.atan2(dy, dx) % math.tau
        bi = int(ang / math.tau * n_bins) % n_bins
        if r > bins[bi]:
            bins[bi] = r
    avg_r = sum(bins) / float(n_bins)
    # Smoothed peak angle (3-bin window)
    best_i = 0
    best_v = -1.0
    for i in range(n_bins):
        v = bins[(i - 1) % n_bins] + 2.0 * bins[i] + bins[(i + 1) % n_bins]
        if v > best_v:
            best_v = v
            best_i = i
    peak_ang = (best_i + 0.5) / float(n_bins) * math.tau
    print(f"STAIR_DETECT peak_deg={math.degrees(peak_ang):.1f} peak_r={bins[best_i]:.3f} avg_r={avg_r:.3f}")
    return peak_ang


def center_and_scale_axis(obj: bpy.types.Object, target_h: float, use_core_center: bool = False) -> tuple[float, float]:
    pts = [v.co for v in obj.data.vertices]
    min_z = min(p.z for p in pts)
    max_z = max(p.z for p in pts)
    raw_h = max(0.001, max_z - min_z)
    if use_core_center:
        core_pts = [p for p in pts if (min_z + 0.30 * raw_h) <= p.z <= (min_z + 0.85 * raw_h)]
        cx = sum(p.x for p in core_pts) / max(1, len(core_pts))
        cy = sum(p.y for p in core_pts) / max(1, len(core_pts))
    else:
        cx = 0.5 * (min(p.x for p in pts) + max(p.x for p in pts))
        cy = 0.5 * (min(p.y for p in pts) + max(p.y for p in pts))

    sc = target_h / raw_h
    for v in obj.data.vertices:
        v.co.x = (v.co.x - cx) * sc
        v.co.y = (v.co.y - cy) * sc
        v.co.z = (v.co.z - min_z) * sc
    obj.data.update()
    return sc, raw_h


def flatten_and_extrude_foot(obj: bpy.types.Object, foot_depth: float, flat_tol: float) -> None:
    """Flatten lowest base ring to Z=0 and append a solid inward-beveled skirt anchor down to -foot_depth."""
    if foot_depth <= 0.0:
        return
    verts = obj.data.vertices
    min_z = min(v.co.z for v in verts)
    for v in verts:
        if v.co.z - min_z <= flat_tol:
            v.co.z = 0.0
    obj.data.update()

    # Create a clean solid octagonal/hexagonal anchor plinth matching lower footprint radius
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    base_pts = [v.co for v in bm.verts if v.co.z <= flat_tol * 2.5]
    if base_pts:
        # Compute percentile-safe radial ring per 16 angular sectors
        sectors = 16
        radii = [0.0] * sectors
        for p in base_pts:
            ang = math.atan2(p.y, p.x) % math.tau
            si = int(ang / math.tau * sectors) % sectors
            r = math.hypot(p.x, p.y)
            if r > radii[si]:
                radii[si] = r
        med = sorted(radii)[sectors // 2]
        top_ring = []
        bot_ring = []
        for si in range(sectors):
            ang = (si + 0.5) / float(sectors) * math.tau
            # Keep anchor slightly tucked (92% of outer stair/plinth) so it never flares beyond carved base
            r = min(radii[si], med * 1.02) * 0.94
            top_ring.append(bm.verts.new(Vector((math.cos(ang) * r, math.sin(ang) * r, 0.08))))
            bot_ring.append(bm.verts.new(Vector((math.cos(ang) * r, math.sin(ang) * r, -foot_depth))))
        for si in range(sectors):
            sn = (si + 1) % sectors
            bm.faces.new((top_ring[si], bot_ring[si], bot_ring[sn], top_ring[sn]))
        # Fan-triangulate bottom cap so glTF exporter computes tangents cleanly without n-gon abort
        center_bot = bm.verts.new(Vector((0.0, 0.0, -foot_depth)))
        for si in range(sectors):
            sn = (si + 1) % sectors
            bm.faces.new((bot_ring[sn], bot_ring[si], center_bot))
        bm.normal_update()
        bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()


def add_foxiangge_lightning_rod(obj: bpy.types.Object) -> float:
    """Attach a crisp straight gilded finial tip + slender vertical lightning rod centered at (0,0,max_z)."""
    pts = [v.co for v in obj.data.vertices]
    max_z = max(p.z for p in pts)
    top_band = [p for p in pts if p.z >= max_z - 1.2]
    # Center rod strictly over tower axis (0,0) with slight overlap into the golden baoding dome
    rod_base_z = max_z - 0.55
    rod_tip_z = max_z + 2.35

    gold_mat = bpy.data.materials.new(name="Foxiangge_GoldenFinial")
    gold_mat.use_nodes = True
    bsdf = gold_mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (0.94, 0.76, 0.28, 1.0)
    bsdf.inputs["Metallic"].default_value = 0.92
    bsdf.inputs["Roughness"].default_value = 0.22

    # Build small standalone finial mesh and join cleanly into Foxiangge object
    bm = bmesh.new()
    segs = 10
    profile = [
        (rod_base_z, 0.34),
        (max_z + 0.12, 0.22),
        (max_z + 0.42, 0.30),
        (max_z + 0.72, 0.10),
        (rod_tip_z - 0.10, 0.045),
        (rod_tip_z, 0.015),
    ]
    rings = []
    for z, r in profile:
        ring = [bm.verts.new(Vector((math.cos(i / segs * math.tau) * r, math.sin(i / segs * math.tau) * r, z))) for i in range(segs)]
        rings.append(ring)
    for ri in range(len(rings) - 1):
        for i in range(segs):
            inext = (i + 1) % segs
            f = bm.faces.new((rings[ri][i], rings[ri][inext], rings[ri + 1][inext], rings[ri + 1][i]))
            f.smooth = True
    tip_v = bm.verts.new(Vector((0.0, 0.0, rod_tip_z + 0.02)))
    for i in range(segs):
        inext = (i + 1) % segs
        bm.faces.new((rings[-1][i], rings[-1][inext], tip_v))
    bm.normal_update()
    fmesh = bpy.data.meshes.new("GoldenSpireRod_Mesh")
    bm.to_mesh(fmesh)
    bm.free()
    fmesh.materials.append(gold_mat)
    rod_obj = bpy.data.objects.new("GoldenSpireRod", fmesh)
    bpy.context.collection.objects.link(rod_obj)

    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    rod_obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.join()
    obj.data.update()
    print(f"ADDED_FINIAL_ROD base_z={rod_base_z:.2f} tip_z={rod_tip_z:.2f} top_band_n={len(top_band)}")
    return rod_tip_z


def measure_foxiangge_eaves(obj: bpy.types.Object) -> dict:
    """Measure the 3 principal upturned octagonal roof eave bottoms (local Godot Y) & radii."""
    pts = [v.co for v in obj.data.vertices if v.co.z >= 0.0]
    max_z = max(p.z for p in pts)
    n_slices = 64
    dz = max_z / float(n_slices)
    max_r = [0.0] * n_slices
    for p in pts:
        si = min(n_slices - 1, max(0, int(p.z / dz)))
        r = math.hypot(p.x, p.y)
        if r > max_r[si]:
            max_r[si] = r

    # 3 distinct elevation windows corresponding to Story 1, Story 2, Story 3 eaves
    windows = [
        (0.24, 0.44),
        (0.46, 0.64),
        (0.66, 0.84),
    ]
    eaves = []
    for f0, f1 in windows:
        i0 = max(0, int(f0 * n_slices))
        i1 = min(n_slices - 1, int(f1 * n_slices))
        bi = i0
        br = -1.0
        for i in range(i0, i1 + 1):
            if max_r[i] > br:
                br = max_r[i]
                bi = i
        y_eave = (bi + 0.5) * dz - 0.55  # underside soffit directly beneath outer upturned edge
        eaves.append((round(y_eave, 3), round(br * 0.80, 3), round(br, 3)))

    # Measure octagonal base plinth radius (excluding stair peak)
    base_pts = [p for p in pts if 0.5 <= p.z <= 2.5]
    sec = 16
    s_max = [0.0] * sec
    for p in base_pts:
        si = int((math.atan2(p.y, p.x) % math.tau) / math.tau * sec) % sec
        s_max[si] = max(s_max[si], math.hypot(p.x, p.y))
    plinth_r = sorted(s_max)[sec // 2]

    return {
        "y1": eaves[0][0], "r1": eaves[0][1], "eave_outer_r1": eaves[0][2],
        "y2": eaves[1][0], "r2": eaves[1][1], "eave_outer_r2": eaves[1][2],
        "y3": eaves[2][0], "r3": eaves[2][1], "eave_outer_r3": eaves[2][2],
        "plinth_radius": round(plinth_r, 3),
        "plinth_diameter": round(plinth_r * 2.0, 3),
        "total_height": round(max_z, 3),
    }


def render_4view_check(asset_name: str, obj: bpy.types.Object) -> str:
    os.makedirs(CHECK_DIR, exist_ok=True)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE_NEXT"
    scene.render.resolution_x = 640
    scene.render.resolution_y = 640
    scene.view_settings.view_transform = "AgX"

    world = bpy.data.worlds.new("CheckWorld")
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
    dist = max(span * 1.65, 0.9)

    cam_d = bpy.data.cameras.new("CheckCam")
    cam_d.lens = 45.0
    cam_d.clip_start = 0.02
    cam_d.clip_end = 500.0
    cam_o = bpy.data.objects.new("CheckCam", cam_d)
    scene.collection.objects.link(cam_o)
    scene.camera = cam_o

    # Tile order: Front (-Y), 3/4 Front-Right, Side (+X), Back (+Y)
    angles = [
        ("front", Vector((0.0, -dist, span * 0.06))),
        ("hero", Vector((dist * 0.68, -dist * 0.72, span * 0.18))),
        ("side", Vector((dist, 0.0, span * 0.06))),
        ("back", Vector((0.0, dist, span * 0.06))),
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
        raise ValueError(f"Unknown asset {name}; expected one of {list(SPECS.keys())}")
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

    if name == "Foxiangge":
        # Rotate front stairs -> Blender -Y (Godot +Z facing Kunming Lake)
        if args["yaw_deg"] is not None:
            rot_z = math.radians(args["yaw_deg"])
        else:
            peak_ang = detect_front_stair_angle(obj)
            rot_z = -math.pi * 0.5 - peak_ang
        rot_m = Matrix.Rotation(rot_z, 4, "Z")
        for v in obj.data.vertices:
            v.co = rot_m @ v.co
        obj.data.update()
        center_and_scale_axis(obj, spec["target_h"], use_core_center=True)
        # Fit octagonal marble plinth cleanly atop Xumizuo bastion (46.5x25.5m) while keeping tall silhouette
        pre_m = measure_foxiangge_eaves(obj)
        xy_fit = 31.0 / max(1.0, float(pre_m["plinth_diameter"]))
        z_fit = min(1.0, xy_fit * 1.15)
        for v in obj.data.vertices:
            v.co.x *= xy_fit
            v.co.y *= xy_fit
            v.co.z *= z_fit
        obj.data.update()
        decimate_to_range(obj, spec["tri_min"], spec["tri_max"] - 300, spec["tri_target"])
        flatten_and_extrude_foot(obj, spec["foot_depth"], flat_tol=0.18)
        add_foxiangge_lightning_rod(obj)
        meta.update(measure_foxiangge_eaves(obj))
        meta["yaw_applied_deg"] = round(math.degrees(rot_z), 2)
    elif name == "SkyLantern":
        # Auto-level tilted lantern body so bottom mouth normal aligns strictly with +Z upright
        pts0 = [v.co.copy() for v in obj.data.vertices]
        z0 = min(p.z for p in pts0)
        z1 = max(p.z for p in pts0)
        h0 = max(0.001, z1 - z0)
        lo_band = [p for p in pts0 if p.z <= z0 + 0.14 * h0]
        hi_band = [p for p in pts0 if p.z >= z0 + 0.78 * h0]
        lo_c = sum(lo_band, Vector()) / max(1, len(lo_band))
        hi_c = sum(hi_band, Vector()) / max(1, len(hi_band))
        axis = (hi_c - lo_c)
        if axis.length > 0.001:
            axis.normalize()
            q = axis.rotation_difference(Vector((0.0, 0.0, 1.0)))
            rot_m = q.to_matrix().to_4x4()
            for v in obj.data.vertices:
                v.co = rot_m @ v.co
            obj.data.update()
        center_and_scale_axis(obj, spec["target_h"], use_core_center=False)
        decimate_to_range(obj, spec["tri_min"], spec["tri_max"], spec["tri_target"])
        # Ensure silky smooth shading & flat mouth at Z=0
        if len(obj.data.polygons) > 0:
            obj.data.polygons.foreach_set("use_smooth", [True] * len(obj.data.polygons))
        mn_z = min(v.co.z for v in obj.data.vertices)
        for v in obj.data.vertices:
            v.co.z -= mn_z
        obj.data.update()
    elif name == "PentatonicLantern":
        center_and_scale_axis(obj, spec["target_h"], use_core_center=False)
        decimate_to_range(obj, spec["tri_min"], spec["tri_max"], spec["tri_target"])
        # Place origin at body center (shifted slightly down from mid to avoid high hanging ring pull)
        zs = [v.co.z for v in obj.data.vertices]
        z_mid = 0.5 * (min(zs) + max(zs))
        for v in obj.data.vertices:
            v.co.z -= z_mid
        obj.data.update()
        meta["body_y_min"] = round(min(v.co.z for v in obj.data.vertices) * 0.45, 3)
        meta["body_y_max"] = round(max(v.co.z for v in obj.data.vertices) * 0.45, 3)
    elif name == "LandmarkLampStand":
        center_and_scale_axis(obj, spec["target_h"], use_core_center=True)
        decimate_to_range(obj, spec["tri_min"], spec["tri_max"], spec["tri_target"])
        flatten_and_extrude_foot(obj, spec["foot_depth"], flat_tol=0.05)
        # Estimate glowing chamber center (around 58-72% of total height)
        pts = [v.co for v in obj.data.vertices if v.co.z >= 0.0]
        h_max = max(p.z for p in pts)
        ch_pts = [p for p in pts if 0.56 * h_max <= p.z <= 0.72 * h_max]
        ch_r = sum(math.hypot(p.x, p.y) for p in ch_pts) / max(1, len(ch_pts))
        base_pts = [p for p in pts if p.z <= 0.16 * h_max]
        base_r = max((math.hypot(p.x, p.y) for p in base_pts), default=0.34)
        meta.update({
            "chamber_y": round(h_max * 0.635, 3),
            "chamber_radius": round(max(0.08, ch_r * 0.58), 3),
            "base_radius": round(base_r, 3),
            "total_height": round(h_max, 3),
        })

    # Clean final metrics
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

    # Write sidecar meta.json into TripoModels/<Name>/
    tripo_folder = os.path.join(PROJECT_TRIPO_DIR, name)
    os.makedirs(tripo_folder, exist_ok=True)
    meta_file = os.path.join(tripo_folder, f"{name.lower()}_meta.json")
    if name == "LandmarkLampStand":
        meta_file = os.path.join(tripo_folder, "landmark_lamp_meta.json")
    with open(meta_file, "w", encoding="utf-8") as f:
        json.dump(meta, f, indent=2, ensure_ascii=False)

    sheet = render_4view_check(name, obj)
    print(f"REFINE_OK {name} | {json.dumps(meta, ensure_ascii=False)}")
    print(f"CHECK_SHEET {sheet}")


if __name__ == "__main__":
    main()
