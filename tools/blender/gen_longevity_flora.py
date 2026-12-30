"""Blender 4.3.2 procedural Chinese Longevity Hill winter flora generator (zero Alpha cards).
Outputs 4 solid low-poly cloud-cluster GLBs (800..1,500 tris each) with vertex color `Col`
distinguishing bark/trunk vs canopy foliage so each species renders in 1 MultiMesh Draw Call:
  1. assets/models/foliage/PineAncient_LOD.glb        (平顶层云古油松)
  2. assets/models/foliage/CypressAncient_LOD.glb     (浑圆厚重古侧柏)
  3. assets/models/foliage/WinterDeciduous_LOD.glb    (苍劲无叶冬日枯枝阔叶树)
  4. assets/models/foliage/SlopeShrubCluster_LOD.glb  (山坡连片灌木团块)

Also renders a 2x2 verification sheet to scratch/blender_checks/flora_sheet.png.
Run:
  D:\\blender\\blender.exe --background --python D:\\godot\\颐和园\\tools\\blender\\gen_longevity_flora.py
"""

import math
import os
import random
import subprocess
import bpy
import bmesh
from mathutils import Euler, Matrix, Vector

OUT_DIR = r"D:\godot\颐和园\assets\models\foliage"
RENDER_DIR = r"C:\Users\fuyuhao\.gemini\antigravity\brain\a084ad64-821e-46a9-84a8-1f6881101dbd\scratch\blender_checks"

# Neutral-warm/cool vertex colors (multiplied/blended with snow_accumulate.gdshader + INSTANCE_CUSTOM)
COL_BARK_PINE = (0.20, 0.14, 0.11, 1.0)
COL_PINE_DEEP = (0.08, 0.16, 0.11, 1.0)
COL_PINE_TOP = (0.13, 0.23, 0.15, 1.0)

COL_BARK_CYPRESS = (0.18, 0.14, 0.12, 1.0)
COL_CYPRESS_DEEP = (0.07, 0.15, 0.12, 1.0)
COL_CYPRESS_TOP = (0.11, 0.21, 0.17, 1.0)

COL_DECID_TRUNK = (0.19, 0.16, 0.14, 1.0)
COL_DECID_TWIG = (0.28, 0.24, 0.21, 1.0)

COL_SHRUB_BASE = (0.09, 0.14, 0.11, 1.0)
COL_SHRUB_TOP = (0.16, 0.22, 0.16, 1.0)


def reset_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def add_tapered_tube(
    bm: bmesh.types.BMesh,
    col_layer,
    points: list[Vector],
    radii: list[float],
    segs: int,
    col_start,
    col_end,
    cap_end: bool = True,
) -> None:
    rings = []
    n_pts = len(points)
    for i, pt in enumerate(points):
        if i == 0:
            tangent = (points[1] - points[0]).normalized()
        elif i == n_pts - 1:
            tangent = (points[-1] - points[-2]).normalized()
        else:
            tangent = (points[i + 1] - points[i - 1]).normalized()
        if tangent.length_squared < 1e-6:
            tangent = Vector((0.0, 0.0, 1.0))
        ref = Vector((1.0, 0.0, 0.0)) if abs(tangent.x) < 0.8 else Vector((0.0, 1.0, 0.0))
        side_a = tangent.cross(ref).normalized()
        side_b = tangent.cross(side_a).normalized()
        r = radii[i]
        ring = []
        for s in range(segs):
            ang = (float(s) / float(segs)) * math.tau
            v_pos = pt + (side_a * math.cos(ang) + side_b * math.sin(ang)) * r
            ring.append(bm.verts.new(v_pos))
        rings.append(ring)

    for i in range(n_pts - 1):
        t0 = float(i) / max(1, n_pts - 1)
        t1 = float(i + 1) / max(1, n_pts - 1)
        c0 = tuple(col_start[k] * (1.0 - t0) + col_end[k] * t0 for k in range(4))
        c1 = tuple(col_start[k] * (1.0 - t1) + col_end[k] * t1 for k in range(4))
        r0 = rings[i]
        r1 = rings[i + 1]
        for s in range(segs):
            sn = (s + 1) % segs
            f = bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
            f.smooth = True
            for lp in f.loops:
                lp[col_layer] = c0 if (lp.vert == r0[s] or lp.vert == r0[sn]) else c1

    if cap_end and len(rings[-1]) >= 3:
        tip = bm.verts.new(points[-1] + (points[-1] - points[-2]).normalized() * radii[-1] * 0.65)
        last_r = rings[-1]
        for s in range(segs):
            sn = (s + 1) % segs
            f = bm.faces.new((last_r[s], last_r[sn], tip))
            f.smooth = True
            for lp in f.loops:
                lp[col_layer] = col_end


def add_cloud_blob(
    bm: bmesh.types.BMesh,
    col_layer,
    center: Vector,
    scale_xyz: Vector,
    rot_euler: Euler,
    subdivisions: int,
    rng: random.Random,
    col_bottom,
    col_top,
    flatten_top: float = 0.0,
    bump_amp: float = 0.14,
) -> None:
    tmp = bmesh.new()
    bmesh.ops.create_icosphere(tmp, subdivisions=subdivisions, radius=1.0)
    rot_m = rot_euler.to_matrix()
    p1 = rng.uniform(0.0, math.tau)
    p2 = rng.uniform(0.0, math.tau)
    p3 = rng.uniform(0.0, math.tau)
    vert_map = {}
    for v in tmp.verts:
        d = v.co.copy()
        n = 1.0 + bump_amp * (
            0.55 * math.sin(d.x * 3.1 + p1) * math.cos(d.y * 2.8 + p2)
            + 0.45 * math.sin(d.z * 3.4 + p3 + d.x * 1.9)
        )
        p = Vector((d.x * scale_xyz.x * n, d.y * scale_xyz.y * n, d.z * scale_xyz.z * n))
        # Subtle flat-topped Chinese pine cloud pad shaping (snow rests cleanly on broad top!)
        if flatten_top > 0.0 and d.z > 0.15:
            p.z = scale_xyz.z * (0.15 + (p.z / max(scale_xyz.z, 0.001) - 0.15) * (1.0 - flatten_top))
        if d.z < -0.25:
            p.z *= 0.80
        wp = center + (rot_m @ p)
        nv = bm.verts.new(wp)
        vert_map[v.index] = (nv, max(0.0, min(1.0, d.z * 0.5 + 0.5)))

    for f in tmp.faces:
        vs = [vert_map[v.index][0] for v in f.verts]
        try:
            nf = bm.faces.new(vs)
        except ValueError:
            continue
        nf.smooth = True
        for i, lp in enumerate(nf.loops):
            tz = vert_map[f.verts[i].index][1]
            lp[col_layer] = tuple(col_bottom[k] * (1.0 - tz) + col_top[k] * tz for k in range(4))
    tmp.free()


def make_flora_material(name: str) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    vcol = nt.nodes.new("ShaderNodeVertexColor")
    vcol.layer_name = "Col"
    nt.links.new(vcol.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.88
    bsdf.inputs["Metallic"].default_value = 0.0
    return mat


def finalize_and_export(name: str, bm: bmesh.types.BMesh, out_filename: str) -> tuple[bpy.types.Object, int]:
    mesh = bpy.data.meshes.new(name + "_Mesh")
    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()

    # Planar-ish box UV for snow shader fallback tiling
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
                uv_data[li].uv = (co.x * 0.25, co.y * 0.25)
            elif ax >= ay and ax >= az:
                uv_data[li].uv = (co.y * 0.25, co.z * 0.25)
            else:
                uv_data[li].uv = (co.x * 0.25, co.z * 0.25)

    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(make_flora_material(name + "_Mat"))

    # Triangulate copy count check
    tris = sum(max(0, len(p.vertices) - 2) for p in mesh.polygons)

    os.makedirs(OUT_DIR, exist_ok=True)
    out_path = os.path.join(OUT_DIR, out_filename)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
        export_vertex_color="ACTIVE",
        export_animations=False,
    )
    zs = [v.co.z for v in mesh.vertices]
    xs = [v.co.x for v in mesh.vertices]
    ys = [v.co.y for v in mesh.vertices]
    print(f"EXPORTED {out_filename} | tris={tris} | span_xy=({max(xs)-min(xs):.2f}x{max(ys)-min(ys):.2f}) | z=[{min(zs):.2f}, {max(zs):.2f}] | bytes={os.path.getsize(out_path)}")
    return obj, tris


def build_pine_ancient() -> tuple[bpy.types.Object, int]:
    """古油松 (Chinese Oil Pine): twisted trunk, wide spreading boughs, 6 flat layered cloud pads."""
    rng = random.Random(1001)
    bm = bmesh.new()
    col_layer = bm.loops.layers.color.new("Col")

    # Rooted trunk dipping to Z = -0.35m so hillside slopes never leave gaps
    trunk_pts = [
        Vector((0.0, 0.0, -0.35)),
        Vector((0.12, -0.06, 1.35)),
        Vector((-0.24, 0.16, 3.05)),
        Vector((0.18, 0.22, 4.75)),
        Vector((0.05, 0.02, 6.25)),
        Vector((-0.08, -0.10, 7.10)),
    ]
    trunk_r = [0.46, 0.36, 0.30, 0.23, 0.15, 0.09]
    add_tapered_tube(bm, col_layer, trunk_pts, trunk_r, 6, COL_BARK_PINE, COL_BARK_PINE, cap_end=True)

    # 4 gnarled horizontal spreading boughs
    boughs = [
        (trunk_pts[2], Vector((-2.35, -0.95, 3.85)), Vector((-3.15, -1.25, 4.15)), 0.19, 0.08),
        (trunk_pts[3], Vector((2.20, 0.85, 5.10)), Vector((3.05, 1.15, 5.35)), 0.17, 0.07),
        (trunk_pts[3], Vector((-0.65, 2.15, 5.45)), Vector((-0.85, 2.75, 5.65)), 0.15, 0.07),
        (trunk_pts[4], Vector((1.25, -1.75, 6.45)), Vector((1.65, -2.25, 6.65)), 0.13, 0.06),
    ]
    for p0, p1, p2, r0, r2 in boughs:
        mid = (p0 + p1) * 0.5 + Vector((0.0, 0.0, 0.18))
        add_tapered_tube(bm, col_layer, [p0, mid, p1, p2], [r0, r0 * 0.78, r0 * 0.58, r2], 5, COL_BARK_PINE, COL_BARK_PINE, cap_end=True)

    # 7 broad flat-topped layered cloud pads + overlapping rim sub-tufts (~1,260 tris, organic irregular pads)
    pads = [
        (Vector((-2.75, -1.10, 4.35)), Vector((2.15, 1.75, 0.68)), Euler((0.04, -0.05, 0.4))),
        (Vector((2.55, 1.00, 5.55)), Vector((2.25, 1.85, 0.72)), Euler((-0.03, 0.06, 1.2))),
        (Vector((-0.80, 2.40, 5.85)), Vector((1.95, 1.70, 0.66)), Euler((0.03, 0.03, 2.1))),
        (Vector((1.45, -1.95, 6.80)), Vector((1.85, 1.65, 0.64)), Euler((-0.05, -0.04, 0.9))),
        (Vector((-1.40, -0.15, 6.45)), Vector((1.85, 1.60, 0.62)), Euler((0.02, -0.04, 2.8))),
        (Vector((0.25, 0.35, 7.55)), Vector((2.45, 2.05, 0.76)), Euler((0.01, 0.02, 0.2))),
        (Vector((-0.20, -0.35, 7.95)), Vector((1.75, 1.48, 0.58)), Euler((-0.02, 0.01, 1.6))),
        (Vector((1.15, 1.25, 4.40)), Vector((1.65, 1.45, 0.58)), Euler((0.0, 0.0, 0.7))),
        (Vector((-3.45, -0.60, 4.18)), Vector((1.18, 0.98, 0.46)), Euler((0.06, -0.06, 1.8))),
        (Vector((3.25, 0.35, 5.38)), Vector((1.22, 1.05, 0.48)), Euler((-0.05, 0.08, 0.5))),
        (Vector((-1.15, 0.85, 7.42)), Vector((1.28, 1.10, 0.52)), Euler((0.03, -0.04, 2.3))),
        (Vector((1.35, 0.20, 7.38)), Vector((1.32, 1.06, 0.50)), Euler((-0.04, 0.03, 1.0))),
        (Vector((0.35, -1.35, 6.62)), Vector((1.15, 1.02, 0.46)), Euler((0.04, 0.02, 0.2))),
    ]
    for ctr, sc, rot in pads:
        add_cloud_blob(bm, col_layer, ctr, sc, rot, 2, rng, COL_PINE_DEEP, COL_PINE_TOP, flatten_top=0.45, bump_amp=0.22)
    return finalize_and_export("PineAncient_LOD", bm, "PineAncient_LOD.glb")


def build_cypress_ancient() -> tuple[bpy.types.Object, int]:
    """古侧柏 (Ancient Chinese Cypress): full rounded, undulating billowing dark-green crown."""
    rng = random.Random(2002)
    bm = bmesh.new()
    col_layer = bm.loops.layers.color.new("Col")

    trunk_pts = [
        Vector((0.0, 0.0, -0.35)),
        Vector((0.06, 0.04, 1.50)),
        Vector((-0.05, -0.04, 3.60)),
        Vector((0.02, 0.03, 5.80)),
    ]
    add_tapered_tube(bm, col_layer, trunk_pts, [0.44, 0.36, 0.26, 0.14], 6, COL_BARK_CYPRESS, COL_BARK_CYPRESS, cap_end=True)

    blobs = [
        (Vector((-1.15, 0.45, 3.45)), Vector((1.90, 1.80, 1.65)), Euler((0.05, -0.04, 0.2))),
        (Vector((1.20, -0.55, 3.85)), Vector((1.85, 1.75, 1.70)), Euler((-0.04, 0.06, 1.1))),
        (Vector((0.15, 1.15, 4.70)), Vector((1.80, 1.70, 1.60)), Euler((0.03, 0.02, 2.0))),
        (Vector((-0.35, -1.05, 4.95)), Vector((1.75, 1.68, 1.62)), Euler((-0.05, -0.02, 2.7))),
        (Vector((0.40, 0.15, 6.25)), Vector((2.10, 1.95, 1.85)), Euler((0.02, -0.03, 0.8))),
        (Vector((-0.65, -0.15, 6.60)), Vector((1.65, 1.58, 1.60)), Euler((-0.02, 0.04, 1.9))),
        (Vector((0.05, 0.05, 7.85)), Vector((1.55, 1.48, 1.35)), Euler((0.01, 0.01, 0.5))),
        (Vector((0.85, 0.70, 5.55)), Vector((1.35, 1.30, 1.32)), Euler((0.04, -0.03, 1.4))),
        (Vector((-0.85, -0.70, 3.15)), Vector((1.40, 1.32, 1.25)), Euler((-0.03, 0.05, 2.3))),
        (Vector((-1.65, -0.30, 4.55)), Vector((1.22, 1.15, 1.18)), Euler((0.06, -0.04, 0.7))),
        (Vector((1.55, 0.25, 4.85)), Vector((1.25, 1.18, 1.20)), Euler((-0.05, 0.03, 1.9))),
        (Vector((0.10, -1.25, 6.75)), Vector((1.20, 1.12, 1.12)), Euler((0.03, 0.05, 2.6))),
        (Vector((-0.45, 1.10, 6.95)), Vector((1.18, 1.10, 1.10)), Euler((-0.02, -0.04, 0.4))),
    ]
    for ctr, sc, rot in blobs:
        add_cloud_blob(bm, col_layer, ctr, sc, rot, 2, rng, COL_CYPRESS_DEEP, COL_CYPRESS_TOP, flatten_top=0.18, bump_amp=0.22)

    return finalize_and_export("CypressAncient_LOD", bm, "CypressAncient_LOD.glb")


def build_winter_deciduous() -> tuple[bpy.types.Object, int]:
    """冬日枯枝阔叶树: leafless gnarled gray-brown branches adding contrast among evergreens."""
    rng = random.Random(3003)
    bm = bmesh.new()
    col_layer = bm.loops.layers.color.new("Col")

    trunk = [
        Vector((0.0, 0.0, -0.35)),
        Vector((0.08, -0.05, 1.10)),
        Vector((-0.12, 0.08, 2.35)),
        Vector((0.04, 0.02, 3.30)),
    ]
    add_tapered_tube(bm, col_layer, trunk, [0.40, 0.30, 0.25, 0.20], 6, COL_DECID_TRUNK, COL_DECID_TRUNK, cap_end=False)

    # 5 crooked primary boughs -> 15 curved secondary -> 30 fine gnarled twigs (~1,150 tris)
    for i in range(5):
        az = i * (math.tau / 5.0) + rng.uniform(-0.26, 0.26)
        dir_xy = Vector((math.cos(az), math.sin(az), 0.0))
        side_xy = Vector((-math.sin(az), math.cos(az), 0.0))
        p0 = trunk[-1] + Vector((0.0, 0.0, rng.uniform(-0.28, 0.05)))
        p1 = p0 + dir_xy * rng.uniform(0.95, 1.42) + side_xy * rng.uniform(-0.32, 0.32) + Vector((0.0, 0.0, rng.uniform(0.85, 1.35)))
        p2 = p1 + dir_xy * rng.uniform(0.90, 1.35) + side_xy * rng.uniform(-0.40, 0.40) + Vector((0.0, 0.0, rng.uniform(0.85, 1.35)))
        add_tapered_tube(bm, col_layer, [p0, p1, p2], [0.16, 0.11, 0.07], 5, COL_DECID_TRUNK, COL_DECID_TWIG, cap_end=True)

        for j in range(3):
            sub_az = az + (j - 1) * rng.uniform(0.48, 0.80) + rng.uniform(-0.16, 0.16)
            s_dir = Vector((math.cos(sub_az), math.sin(sub_az), 0.0))
            sp0 = p1 if j != 1 else (p1 * 0.42 + p2 * 0.58)
            sp_mid = sp0 + s_dir * rng.uniform(0.42, 0.65) + Vector((0.0, 0.0, rng.uniform(0.40, 0.65)))
            sp1 = sp_mid + s_dir * rng.uniform(0.48, 0.72) + Vector((rng.uniform(-0.22, 0.22), rng.uniform(-0.22, 0.22), rng.uniform(0.55, 0.90)))
            add_tapered_tube(bm, col_layer, [sp0, sp_mid, sp1], [0.085, 0.058, 0.036], 5, COL_DECID_TRUNK, COL_DECID_TWIG, cap_end=True)

            for k in range(2):
                tw_az = sub_az + (k * 2 - 1) * rng.uniform(0.38, 0.72)
                t_dir = Vector((math.cos(tw_az), math.sin(tw_az), 0.0))
                tp1 = sp1 + t_dir * rng.uniform(0.58, 0.92) + Vector((0.0, 0.0, rng.uniform(0.55, 0.95)))
                add_tapered_tube(bm, col_layer, [sp1, tp1], [0.036, 0.016], 4, COL_DECID_TWIG, COL_DECID_TWIG, cap_end=True)

    return finalize_and_export("WinterDeciduous_LOD", bm, "WinterDeciduous_LOD.glb")


def build_slope_shrub_cluster() -> tuple[bpy.types.Object, int]:
    """山坡连片灌木团块: broad low overlapping cushion cluster hiding terrace/wall seams."""
    rng = random.Random(4004)
    bm = bmesh.new()
    col_layer = bm.loops.layers.color.new("Col")

    cushions = [
        (Vector((0.0, 0.0, 0.85)), Vector((2.55, 1.95, 1.45)), Euler((0.02, -0.02, 0.1))),
        (Vector((-2.65, -0.55, 0.62)), Vector((2.15, 1.75, 1.25)), Euler((-0.03, 0.03, 0.9))),
        (Vector((2.70, 0.45, 0.68)), Vector((2.20, 1.70, 1.32)), Euler((0.03, -0.03, 1.8))),
        (Vector((-1.55, 1.55, 0.72)), Vector((1.95, 1.60, 1.30)), Euler((0.04, 0.02, 2.5))),
        (Vector((1.45, -1.45, 0.58)), Vector((1.90, 1.55, 1.18)), Euler((-0.02, -0.04, 0.6))),
        (Vector((-3.85, 0.85, 0.45)), Vector((1.65, 1.40, 1.08)), Euler((0.02, 0.05, 1.4))),
        (Vector((3.85, -0.75, 0.48)), Vector((1.75, 1.45, 1.12)), Euler((-0.04, 0.02, 2.9))),
        (Vector((-0.25, -1.85, 0.52)), Vector((1.80, 1.45, 1.05)), Euler((0.01, -0.02, 2.1))),
        (Vector((0.35, 1.90, 0.55)), Vector((1.85, 1.50, 1.10)), Euler((-0.03, 0.03, 0.4))),
        (Vector((-1.15, -0.35, 1.25)), Vector((1.65, 1.45, 1.15)), Euler((0.03, 0.01, 1.1))),
        (Vector((1.10, 0.25, 1.32)), Vector((1.70, 1.50, 1.18)), Euler((-0.02, -0.03, 2.3))),
        (Vector((-4.65, -0.40, 0.36)), Vector((1.35, 1.18, 0.92)), Euler((0.04, 0.02, 0.5))),
        (Vector((4.65, 0.35, 0.40)), Vector((1.42, 1.22, 0.96)), Euler((-0.03, -0.04, 1.7))),
        (Vector((-2.35, -1.95, 0.38)), Vector((1.45, 1.20, 0.90)), Euler((0.02, -0.03, 2.6))),
        (Vector((2.40, 1.85, 0.42)), Vector((1.50, 1.24, 0.94)), Euler((-0.04, 0.02, 0.8))),
    ]
    for ctr, sc, rot in cushions:
        add_cloud_blob(bm, col_layer, ctr, sc, rot, 2, rng, COL_SHRUB_BASE, COL_SHRUB_TOP, flatten_top=0.25, bump_amp=0.22)

    return finalize_and_export("SlopeShrubCluster_LOD", bm, "SlopeShrubCluster_LOD.glb")


def render_sheet(objs: list[tuple[str, bpy.types.Object, int]]) -> None:
    os.makedirs(RENDER_DIR, exist_ok=True)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE_NEXT"
    scene.render.resolution_x = 640
    scene.render.resolution_y = 640
    scene.view_settings.view_transform = "AgX"

    world = bpy.data.worlds.new("FloraWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = (0.76, 0.82, 0.90, 1.0)
    bg.inputs["Strength"].default_value = 0.95

    sun_d = bpy.data.lights.new("Sun", type="SUN")
    sun_d.energy = 3.2
    sun_o = bpy.data.objects.new("Sun", sun_d)
    scene.collection.objects.link(sun_o)
    sun_o.rotation_euler = Euler((math.radians(52.0), math.radians(15.0), math.radians(-35.0)))

    cam_d = bpy.data.cameras.new("Cam")
    cam_d.lens = 40.0
    cam_o = bpy.data.objects.new("Cam", cam_d)
    scene.collection.objects.link(cam_o)
    scene.camera = cam_o

    tiles = []
    for label, obj, _tris in objs:
        for _, other, _ in objs:
            other.hide_render = (other != obj)
        bbox = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
        center = sum(bbox, Vector()) / 8.0
        span = max(max(p.x for p in bbox) - min(p.x for p in bbox),
                   max(p.y for p in bbox) - min(p.y for p in bbox),
                   max(p.z for p in bbox) - min(p.z for p in bbox))
        dist = max(span * 1.45, 7.5)
        cam_o.location = center + Vector((dist * 0.45, -dist * 0.88, dist * 0.36))
        cam_o.rotation_euler = (center - cam_o.location).to_track_quat("-Z", "Y").to_euler()
        p = os.path.join(RENDER_DIR, f"flora_{label}.png")
        scene.render.filepath = p
        bpy.ops.render.render(write_still=True)
        tiles.append(p)

    out_sheet = os.path.join(RENDER_DIR, "flora_sheet.png")
    cmd = [
        "ffmpeg", "-y", "-hide_banner", "-loglevel", "error",
        "-i", tiles[0], "-i", tiles[1], "-i", tiles[2], "-i", tiles[3],
        "-filter_complex", "[0:v][1:v][2:v][3:v]xstack=inputs=4:layout=0_0|w0_0|0_h0|w0_h0[v]",
        "-map", "[v]", out_sheet,
    ]
    subprocess.run(cmd, check=True)
    print("FLORA_SHEET:", out_sheet)


def main() -> None:
    reset_scene()
    results = []
    o1, t1 = build_pine_ancient()
    results.append(("pine", o1, t1))
    o2, t2 = build_cypress_ancient()
    results.append(("cypress", o2, t2))
    o3, t3 = build_winter_deciduous()
    results.append(("deciduous", o3, t3))
    o4, t4 = build_slope_shrub_cluster()
    results.append(("shrub", o4, t4))
    render_sheet(results)
    print("LONGEVITY_FLORA_DONE")


if __name__ == "__main__":
    main()
