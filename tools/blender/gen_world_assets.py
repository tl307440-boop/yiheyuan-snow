"""Headless Blender 4.3.2 asset generator for Summer Palace Snow (V2.2b-V2.4).
Generates 3 smooth-shaded, UV-mapped glTF 2.0 (.glb) assets (Y-up, grounded y=0):
  1. assets/models/foliage/weeping_willow.glb (~12K-24K tris, ~7.0m tall)
  2. assets/models/landmarks/marble_boat.glb  (~20K-38K tris, ~18m x 5.2m x 9.5m)
  3. assets/models/props/snowman_kit.glb      (~5K-10K tris, ~1.55m tall, 5 Stage* objects)

Run:
  D:\\Blender\\blender.exe --background --python D:\\godot\\颐和园\\tools\\blender\\gen_world_assets.py
"""

import math
import os
import random
import bpy
import bmesh
from mathutils import Euler, Matrix, Vector


PROJECT_ROOT = r"D:\godot\颐和园"
OUT_WILLOW = os.path.join(PROJECT_ROOT, "assets", "models", "foliage", "weeping_willow.glb")
OUT_BOAT = os.path.join(PROJECT_ROOT, "assets", "models", "landmarks", "marble_boat.glb")
OUT_SNOWMAN = os.path.join(PROJECT_ROOT, "assets", "models", "props", "snowman_kit.glb")


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_material(name: str, rgba, roughness: float = 0.75, metallic: float = 0.0, alpha_mode: str = "OPAQUE"):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf is not None:
        bsdf.inputs["Base Color"].default_value = rgba
        bsdf.inputs["Roughness"].default_value = roughness
        bsdf.inputs["Metallic"].default_value = metallic
    if alpha_mode != "OPAQUE":
        mat.blend_method = "CLIP" if hasattr(mat, "blend_method") else "OPAQUE"
    return mat


def finalize_mesh_obj(name: str, bm: bmesh.types.BMesh, mat, smooth: bool = True, auto_box_uv: bool = True, uv_scale: float = 0.5):
    mesh = bpy.data.meshes.new(name + "_Mesh")
    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()

    if len(mesh.polygons) > 0:
        mesh.polygons.foreach_set("use_smooth", [smooth] * len(mesh.polygons))

    if auto_box_uv and len(mesh.loops) > 0:
        if not mesh.uv_layers:
            mesh.uv_layers.new(name="UVMap")
        uv_layer = mesh.uv_layers.active.data
        verts = mesh.vertices
        for poly in mesh.polygons:
            n = poly.normal
            ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
            for li in poly.loop_indices:
                co = verts[mesh.loops[li].vertex_index].co
                if az >= ax and az >= ay:
                    uv_layer[li].uv = (co.x * uv_scale, co.y * uv_scale)
                elif ax >= ay and ax >= az:
                    uv_layer[li].uv = (co.y * uv_scale, co.z * uv_scale)
                else:
                    uv_layer[li].uv = (co.x * uv_scale, co.z * uv_scale)

    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    if isinstance(mat, list):
        for m in mat:
            obj.data.materials.append(m)
    elif mat is not None:
        obj.data.materials.append(mat)
    return obj


def assign_mat_index(bm: bmesh.types.BMesh, mat_idx: int, start_face_idx: int = 0):
    bm.faces.ensure_lookup_table()
    for i in range(start_face_idx, len(bm.faces)):
        bm.faces[i].material_index = mat_idx


def add_box(bm: bmesh.types.BMesh, center: Vector, size: Vector, mat_idx: int = 0, rot_euler=(0.0, 0.0, 0.0)):
    start_f = len(bm.faces)
    mat_r = Euler(rot_euler, "XYZ").to_matrix().to_4x4()
    mat_s = Matrix.Diagonal((size.x, size.y, size.z, 1.0))
    mat_t = Matrix.Translation(center)
    bmesh.ops.create_cube(bm, size=1.0, matrix=mat_t @ mat_r @ mat_s)
    assign_mat_index(bm, mat_idx, start_f)


def add_cylinder(bm: bmesh.types.BMesh, p0: Vector, p1: Vector, r0: float, r1: float, segs: int = 12, mat_idx: int = 0, cap_ends: bool = True):
    start_f = len(bm.faces)
    vec = p1 - p0
    length = vec.length
    if length < 1e-5:
        return
    z_axis = vec.normalized()
    up_ref = Vector((0.0, 1.0, 0.0)) if abs(z_axis.y) < 0.95 else Vector((1.0, 0.0, 0.0))
    x_axis = up_ref.cross(z_axis).normalized()
    y_axis = z_axis.cross(x_axis).normalized()

    ring0 = []
    ring1 = []
    for i in range(segs):
        a = (i / segs) * math.tau
        ca, sa = math.cos(a), math.sin(a)
        n = x_axis * ca + y_axis * sa
        ring0.append(bm.verts.new(p0 + n * r0))
        ring1.append(bm.verts.new(p1 + n * r1))

    for i in range(segs):
        ni = (i + 1) % segs
        bm.faces.new((ring0[i], ring0[ni], ring1[ni], ring1[i]))

    if cap_ends:
        bm.faces.new(tuple(reversed(ring0)))
        bm.faces.new(tuple(ring1))

    assign_mat_index(bm, mat_idx, start_f)


def add_uv_sphere(bm: bmesh.types.BMesh, center: Vector, radii: Vector, u_seg: int = 24, v_seg: int = 16, mat_idx: int = 0, noise_fn=None):
    start_f = len(bm.faces)
    mat_s = Matrix.Diagonal((radii.x, radii.y, radii.z, 1.0))
    res = bmesh.ops.create_uvsphere(bm, u_segments=u_seg, v_segments=v_seg, radius=1.0, matrix=mat_s)
    if noise_fn is not None:
        for v in res["verts"]:
            v.co += noise_fn(v.co)
    for v in res["verts"]:
        v.co += center
    assign_mat_index(bm, mat_idx, start_f)


def add_extruded_tube(bm: bmesh.types.BMesh, pts: list, radii: list, segs: int, uv_layer, mat_idx: int = 0, v_repeat: float = 1.0, bark_furrows: bool = False):
    """Creates a smooth organic tube along 3D points with explicit bark UVs (u around, v along length)."""
    if len(pts) < 2:
        return
    start_f = len(bm.faces)
    rings = []
    cum_len = [0.0]
    for i in range(1, len(pts)):
        cum_len.append(cum_len[-1] + (pts[i] - pts[i - 1]).length)
    total_len = max(cum_len[-1], 0.01)

    prev_x = None
    for idx, p in enumerate(pts):
        if idx == 0:
            tangent = (pts[1] - pts[0]).normalized()
        elif idx == len(pts) - 1:
            tangent = (pts[-1] - pts[-2]).normalized()
        else:
            tangent = (pts[idx + 1] - pts[idx - 1]).normalized()

        if prev_x is None:
            ref = Vector((0.0, 1.0, 0.0)) if abs(tangent.y) < 0.92 else Vector((1.0, 0.0, 0.0))
            x_axis = ref.cross(tangent).normalized()
        else:
            # Parallel transport frame to prevent twisting
            x_axis = (prev_x - tangent * prev_x.dot(tangent))
            if x_axis.length < 1e-4:
                x_axis = Vector((0.0, 1.0, 0.0)).cross(tangent).normalized()
            else:
                x_axis.normalize()
        y_axis = tangent.cross(x_axis).normalized()
        prev_x = x_axis

        r = radii[idx]
        ring = []
        for s in range(segs + 1):
            u = s / segs
            ang = u * math.tau
            rad_mod = 1.0
            if bark_furrows and r > 0.08:
                rad_mod += 0.075 * math.sin(ang * 5.0 + idx * 0.45) + 0.04 * math.cos(ang * 9.0 - idx * 0.3)
            ca, sa = math.cos(ang), math.sin(ang)
            vpos = p + (x_axis * ca + y_axis * sa) * (r * rad_mod)
            v_vert = bm.verts.new(vpos) if s < segs else ring[0][0]
            ring.append((v_vert, u))
        rings.append((ring, cum_len[idx] / total_len * v_repeat))

    for i in range(len(rings) - 1):
        r0, v0 = rings[i]
        r1, v1 = rings[i + 1]
        for s in range(segs):
            vert00, u0 = r0[s]
            vert01, u1 = r0[s + 1]
            vert11, _ = r1[s + 1]
            vert10, _ = r1[s]
            face = bm.faces.new((vert00, vert01, vert11, vert10))
            face.material_index = mat_idx
            uvs = [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]
            for loop, uv in zip(face.loops, uvs):
                loop[uv_layer].uv = uv

    # Cap tip cleanly
    tip_ring, v_tip = rings[-1]
    tip_verts = [tip_ring[s][0] for s in range(segs)]
    cap = bm.faces.new(tuple(tip_verts))
    cap.material_index = mat_idx
    for loop in cap.loops:
        loop[uv_layer].uv = (0.5, v_tip)
    assign_mat_index(bm, mat_idx, start_f)


def ground_and_export(objs: list, out_path: str):
    """Shifts all root objects so combined world min_z/min_y in Blender Z-up rests at Z=0 (Y=0 in glTF)."""
    min_z = 1e9
    for obj in objs:
        if obj.type != "MESH":
            continue
        for v in obj.data.vertices:
            wz = (obj.matrix_world @ v.co).z
            if wz < min_z:
                min_z = wz
    if min_z < 1e8 and abs(min_z) > 1e-4:
        for obj in objs:
            obj.location.z -= min_z

    bpy.ops.object.select_all(action="DESELECT")
    for obj in objs:
        obj.select_set(True)

    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
    )
    tri_total = 0
    for obj in objs:
        if obj.type == "MESH":
            for p in obj.data.polygons:
                tri_total += max(1, len(p.vertices) - 2)
    print(f"EXPORTED {out_path} | objects={len(objs)} | approx_tris={tri_total}")


# =============================================================================
# 1. WEEPING WILLOW (~12K-24K tris, height ~7.0m, leans +X over frozen lake)
# =============================================================================

def eval_cubic_bezier(p0: Vector, p1: Vector, p2: Vector, p3: Vector, t: float) -> Vector:
    u = 1.0 - t
    return (u * u * u) * p0 + (3.0 * u * u * t) * p1 + (3.0 * u * t * t) * p2 + (t * t * t) * p3


def build_weeping_willow():
    reset_scene()
    rng = random.Random(202604)

    mat_bark = make_material("WillowBark", (0.32, 0.28, 0.24, 1.0), roughness=0.88)
    mat_veil = make_material("WillowVeil", (0.48, 0.45, 0.40, 1.0), roughness=0.76)

    bm_bark = bmesh.new()
    uv_bark = bm_bark.loops.layers.uv.new("UVMap")

    # Note: Blender Z-up -> glTF Y-up swaps (X, Y, Z) -> (X, Z, -Y).
    # Keep trunk leaning toward +X (out over Kunming Lake) and gently splayed in Y.
    trunk_pts = [
        Vector((0.00, 0.00, 0.00)),
        Vector((0.16, 0.04, 0.65)),
        Vector((0.46, 0.10, 1.38)),
        Vector((0.88, 0.06, 2.15)),
        Vector((1.34, -0.05, 2.92)),
        Vector((1.72, -0.10, 3.65)),
        Vector((1.96, -0.06, 4.30)),
    ]
    trunk_r = [0.44, 0.34, 0.28, 0.24, 0.20, 0.16, 0.11]
    add_extruded_tube(bm_bark, trunk_pts, trunk_r, 14, uv_bark, 0, v_repeat=4.0, bark_furrows=True)

    # Flared root buttresses grounding cleanly into snow bank
    for r_i in range(5):
        ang = r_i / 5.0 * math.tau + 0.3
        root_pts = [
            Vector((math.cos(ang) * 0.18, math.sin(ang) * 0.18, 0.55)),
            Vector((math.cos(ang) * 0.40, math.sin(ang) * 0.36, 0.18)),
            Vector((math.cos(ang) * 0.58, math.sin(ang) * 0.52, 0.00)),
        ]
        add_extruded_tube(bm_bark, root_pts, [0.16, 0.11, 0.04], 8, uv_bark, 0, v_repeat=1.2, bark_furrows=True)

    # Multi-tier primary & secondary arching boughs (reaching ~7.0m peak height and wide lakeward sweep)
    bough_specs = [
        # (start_pt, ctrl1, ctrl2, end_pt, r_start, r_end, strand_count)
        (Vector((1.88, -0.06, 4.18)), Vector((2.60, 0.20, 6.20)), Vector((3.55, 0.35, 6.95)), Vector((4.25, 0.42, 5.20)), 0.12, 0.025, 16),
        (Vector((1.75, -0.10, 3.82)), Vector((2.25, -1.10, 6.10)), Vector((2.95, -2.15, 6.65)), Vector((3.55, -2.85, 4.95)), 0.11, 0.024, 15),
        (Vector((1.50, -0.08, 3.30)), Vector((1.75, 1.35, 5.65)), Vector((2.05, 2.45, 6.10)), Vector((2.40, 3.20, 4.55)), 0.11, 0.022, 15),
        (Vector((1.22, 0.02, 2.78)), Vector((0.40, 1.25, 5.20)), Vector((-0.65, 2.15, 5.65)), Vector((-1.40, 2.70, 4.15)), 0.10, 0.022, 14),
        (Vector((1.10, 0.04, 2.58)), Vector((0.15, -1.15, 4.95)), Vector((-0.85, -2.05, 5.30)), Vector((-1.55, -2.65, 3.85)), 0.10, 0.022, 14),
        (Vector((1.65, -0.08, 3.60)), Vector((2.85, -0.25, 5.15)), Vector((3.95, -0.55, 5.10)), Vector((4.75, -0.75, 3.70)), 0.09, 0.020, 14),
        (Vector((1.88, -0.05, 4.15)), Vector((1.70, 0.10, 6.45)), Vector((1.35, 0.25, 7.15)), Vector((0.95, 0.35, 5.85)), 0.10, 0.022, 14),
        (Vector((0.88, 0.06, 2.25)), Vector((1.65, 1.45, 3.95)), Vector((2.55, 2.25, 4.20)), Vector((3.15, 2.65, 3.05)), 0.08, 0.018, 12),
    ]

    anchor_points = []
    for p0, p1, p2, p3, rs, re, n_strands in bough_specs:
        pts = [eval_cubic_bezier(p0, p1, p2, p3, k / 10.0) for k in range(11)]
        rads = [rs * (1.0 - (k / 10.0)) + re * (k / 10.0) for k in range(11)]
        add_extruded_tube(bm_bark, pts, rads, 9, uv_bark, 0, v_repeat=2.8, bark_furrows=True)

        # Spawn 2 arched secondary twigs per main bough
        for sub_t, side_sign in [(0.42, 1.0), (0.68, -1.0)]:
            sp0 = eval_cubic_bezier(p0, p1, p2, p3, sub_t)
            lateral = Vector((- (p3.y - p0.y), p3.x - p0.x, 0.0)).normalized() * side_sign
            sp1 = sp0 + lateral * 0.65 + Vector((0.18, 0.0, 0.72))
            sp2 = sp0 + lateral * 1.15 + Vector((0.28, 0.0, 0.48))
            sp3 = sp0 + lateral * 1.35 + Vector((0.32, 0.0, -0.45))
            s_pts = [eval_cubic_bezier(sp0, sp1, sp2, sp3, k / 6.0) for k in range(7)]
            s_rads = [0.042 * (1.0 - k / 6.0) + 0.012 * (k / 6.0) for k in range(7)]
            add_extruded_tube(bm_bark, s_pts, s_rads, 6, uv_bark, 0, v_repeat=1.5, bark_furrows=False)
            for k in range(1, 7):
                anchor_points.append(s_pts[k])

        for k in range(2, 11):
            anchor_points.append(pts[k])
        for _ in range(max(0, n_strands - 9)):
            t_pick = rng.uniform(0.32, 0.98)
            anchor_points.append(eval_cubic_bezier(p0, p1, p2, p3, t_pick))

    obj_bark = finalize_mesh_obj("WillowTrunk", bm_bark, mat_bark, smooth=True, auto_box_uv=False)

    # Airy drooping willow whip strands (`WillowVeil`): UV.y = 0 at top bough anchor -> 1 at hanging tip!
    bm_veil = bmesh.new()
    uv_veil = bm_veil.loops.layers.uv.new("UVMap")

    # ~185 slender hanging twig ribbons (3 vertical segments x crossed 2 planes or slender ribbon = ~1.1K..2.2K tris?
    # Let's make 420 slender 4-segment crossed/tapered winter willow whip strands -> ~6,700 tris on WillowVeil, ~14,000 tris total!)
    strand_segs = 5
    for idx, base_anchor in enumerate(anchor_points):
        for sub in range(3):
            ox = rng.uniform(-0.18, 0.18)
            oy = rng.uniform(-0.18, 0.18)
            top = base_anchor + Vector((ox, oy, 0.0))
            if top.z < 1.8:
                continue
            drop_len = min(top.z - 0.55, rng.uniform(1.35, 3.05))
            if drop_len < 0.75:
                continue
            drift_x = rng.uniform(0.06, 0.32)
            drift_y = rng.uniform(-0.14, 0.14)
            w_top = 0.015
            w_bot = 0.005

            # Two orthogonal slender ribbons per twig strand so it never turns edge-on from any angle
            for angle_off in [rng.uniform(0.0, math.pi), rng.uniform(0.0, math.pi) + math.pi * 0.5]:
                dir_w = Vector((math.cos(angle_off), math.sin(angle_off), 0.0))
                prev_l = None
                prev_r = None
                prev_v = 0.0
                for s in range(strand_segs + 1):
                    v = s / strand_segs
                    # Gentle natural weeping curve (flares slightly outward near top, hangs plumb below)
                    curve = math.sin(v * math.pi * 0.5)
                    pos = top + Vector((drift_x * curve, drift_y * curve, -drop_len * v))
                    hw = (w_top * (1.0 - v) + w_bot * v) * 0.5
                    vl = bm_veil.verts.new(pos - dir_w * hw)
                    vr = bm_veil.verts.new(pos + dir_w * hw)
                    if prev_l is not None:
                        face = bm_veil.faces.new((prev_l, prev_r, vr, vl))
                        face.material_index = 0
                        for loop, uv in zip(face.loops, [(0.0, prev_v), (1.0, prev_v), (1.0, v), (0.0, v)]):
                            loop[uv_veil].uv = uv
                    prev_l, prev_r, prev_v = vl, vr, v

    obj_veil = finalize_mesh_obj("WillowVeil", bm_veil, mat_veil, smooth=True, auto_box_uv=False)
    ground_and_export([obj_bark, obj_veil], OUT_WILLOW)


# =============================================================================
# 2. MARBLE BOAT (清晏舫) (~20K-38K tris, ~18m x 5.2m x 9.5m, matching 03.jpeg)
# =============================================================================

def add_curved_xieshan_roof(bm: bmesh.types.BMesh, center: Vector, length_y: float, width_x: float, height_z: float, mat_roof: int, mat_ridge: int):
    """Builds a smooth concave Chinese hip-and-gable roof with upturned eaves & snow-catching ridge."""
    hl = length_y * 0.5
    hw = width_x * 0.5
    ridge_hl = max(hl - hw * 0.48, hl * 0.45)

    rings = 6
    segs_around = 28
    # Build swept roof shell from outer eave perimeter to ridge line
    ring_verts = []
    for r in range(rings + 1):
        t = r / rings
        cur_hl = hl * (1.0 - t) + ridge_hl * t
        cur_hw = hw * (1.0 - t) + 0.10 * t
        # Authentic concave Chinese roof curve + upturned eaves at t=0
        z_base = center.z + height_z * (t ** 1.55) + 0.24 * ((1.0 - t) ** 3.0)
        row = []
        for s in range(segs_around):
            ang = (s / segs_around) * math.tau
            ca, sa = math.cos(ang), math.sin(ang)
            # Superellipse rounded-rectangular plan for crisp hipped roof corners
            px = math.copysign(abs(ca) ** 0.35, ca) * cur_hw
            py = math.copysign(abs(sa) ** 0.35, sa) * cur_hl
            # Upturned flying corner flare at corners
            corner_flare = (abs(ca * sa) ** 0.8) * 0.26 * ((1.0 - t) ** 2.0)
            row.append(bm.verts.new(Vector((center.x + px, center.y + py, z_base + corner_flare))))
        ring_verts.append(row)

    start_f = len(bm.faces)
    for r in range(rings):
        row0 = ring_verts[r]
        row1 = ring_verts[r + 1]
        for s in range(segs_around):
            ns = (s + 1) % segs_around
            bm.faces.new((row0[s], row0[ns], row1[ns], row1[s]))
    assign_mat_index(bm, mat_roof, start_f)

    # Top ridge cap + upturned ridge end finials
    add_box(bm, Vector((center.x, center.y, center.z + height_z + 0.16)), Vector((0.36, ridge_hl * 2.05, 0.34)), mat_ridge)
    for sy in [-1.0, 1.0]:
        add_box(bm, Vector((center.x, center.y + sy * (ridge_hl + 0.12), center.z + height_z + 0.42)), Vector((0.38, 0.42, 0.48)), mat_ridge)

    # Corrugated cylindrical tile ribs running down both roof slopes for crisp silhouette & shadow relief
    n_ribs = max(10, int(length_y * 1.4))
    for i in range(n_ribs):
        ry = center.y - ridge_hl * 0.94 + (i / max(1, n_ribs - 1)) * (ridge_hl * 1.88)
        for sx in [-1.0, 1.0]:
            p_top = Vector((center.x + sx * 0.16, ry, center.z + height_z + 0.04))
            p_bot = Vector((center.x + sx * (hw * 0.98), ry, center.z + 0.18))
            add_cylinder(bm, p_top, p_bot, 0.065, 0.075, 6, mat_roof, cap_ends=True)


def add_boat_scroll_prow(bm: bmesh.types.BMesh, end_y: float, y_sign: float, half_w: float, base_z: float, mat_stone: int):
    """Builds the iconic sweeping Qing marble prow/stern volute scrolls & dragon relief crest."""
    # Curved raised bulwark flanking both port and starboard corners
    for sx in [-1.0, 1.0]:
        pts = []
        rads = []
        for k in range(10):
            t = k / 9.0
            py = end_y + y_sign * (0.35 + 1.55 * math.sin(t * math.pi * 0.48))
            pz = base_z + 0.45 + 1.65 * (t ** 1.3)
            px = sx * (half_w * (0.94 - 0.14 * t))
            pts.append(Vector((px, py, pz)))
            rads.append(0.32 - 0.08 * t)
        # Sculpted spiral scroll volute curling inward at top corner
        tip = pts[-1]
        for s_k in range(10):
            ang = s_k / 9.0 * math.tau * 0.88
            sr = 0.44 * (1.0 - s_k / 13.0)
            p = tip + Vector((0.0, y_sign * (math.sin(ang) * sr - 0.15), math.cos(ang) * sr + 0.28))
            add_box(bm, p, Vector((0.46, 0.28, 0.28)), mat_stone)
        for k in range(len(pts) - 1):
            add_cylinder(bm, pts[k], pts[k + 1], rads[k], rads[k + 1], 10, mat_stone, cap_ends=True)

    # Central curved prow/stern transom panel + sculpted dragon-cloud medallion + cutwater buttress
    add_box(bm, Vector((0.0, end_y + y_sign * 0.95, base_z + 0.85)), Vector((half_w * 1.62, 0.52, 1.55)), mat_stone, rot_euler=(y_sign * -0.35, 0.0, 0.0))
    add_cylinder(bm, Vector((0.0, end_y + y_sign * 1.15, base_z + 1.15)), Vector((0.0, end_y + y_sign * 1.48, base_z + 1.25)), 0.72, 0.55, 16, mat_stone)
    add_box(bm, Vector((0.0, end_y + y_sign * 1.55, base_z + 0.35)), Vector((0.42, 0.95, 1.35)), mat_stone)


def add_paddlewheel(bm: bmesh.types.BMesh, center: Vector, x_sign: float, mat_stone: int):
    """Builds the iconic Qing-European carved circular side stone paddlewheel & boarding steps."""
    # Outer circular carved stone drum + stepped bevel ring
    p_in = center + Vector((-x_sign * 0.18, 0.0, 0.0))
    p_out = center + Vector((x_sign * 0.26, 0.0, 0.0))
    add_cylinder(bm, p_in, p_out, 1.18, 1.12, 24, mat_stone)
    add_cylinder(bm, p_out, p_out + Vector((x_sign * 0.14, 0.0, 0.0)), 0.88, 0.84, 20, mat_stone)
    add_cylinder(bm, p_out, p_out + Vector((x_sign * 0.24, 0.0, 0.0)), 0.32, 0.24, 16, mat_stone)

    # 12 radial carved stone paddles / spokes
    for i in range(12):
        ang = i / 12.0 * math.tau
        dy = math.cos(ang) * 0.70
        dz = math.sin(ang) * 0.70
        add_box(bm, p_out + Vector((x_sign * 0.04, dy, dz)), Vector((0.20, 0.95, 0.12)), mat_stone, rot_euler=(ang, 0.0, 0.0))

    # Carved arched wheel-box splash hood + short side boarding stairs
    add_box(bm, center + Vector((x_sign * 0.06, -1.35, -0.25)), Vector((0.55, 0.65, 0.95)), mat_stone)
    add_box(bm, center + Vector((x_sign * 0.06, -1.78, -0.45)), Vector((0.55, 0.45, 0.55)), mat_stone)


def add_boat_arch_opening(bm: bmesh.types.BMesh, center: Vector, span_len: float, thickness: float, along_y: bool, arch_h: float, mat_stone: int, mat_fret: int):
    """Builds a true carved semicircular arch spandrel + decorative openwork fanlight rib."""
    segs = 10
    r_in = span_len * 0.42
    r_out = span_len * 0.49
    for s in range(segs):
        a0 = (s / segs) * math.pi
        a1 = ((s + 1) / segs) * math.pi
        am = (a0 + a1) * 0.5
        seg_w = (a1 - a0) * r_out * 1.12
        off = math.cos(am) * ((r_in + r_out) * 0.5)
        dz = math.sin(am) * arch_h
        if along_y:
            pos = center + Vector((0.0, off, dz))
            add_box(bm, pos, Vector((thickness, seg_w, 0.14)), mat_stone, rot_euler=(am - math.pi * 0.5, 0.0, 0.0))
            if s % 2 == 0:
                add_cylinder(bm, center + Vector((0.0, off * 0.86, dz * 0.86)), center + Vector((0.0, 0.0, 0.06)), 0.022, 0.018, 6, mat_fret)
        else:
            pos = center + Vector((off, 0.0, dz))
            add_box(bm, pos, Vector((seg_w, thickness, 0.14)), mat_stone, rot_euler=(0.0, -(am - math.pi * 0.5), 0.0))
            if s % 2 == 0:
                add_cylinder(bm, center + Vector((off * 0.86, 0.0, dz * 0.86)), center + Vector((0.0, 0.0, 0.06)), 0.022, 0.018, 6, mat_fret)


def build_marble_boat():
    reset_scene()

    # Materials (slot names allow Godot AssetCatalog & marble_boat_pier.gd to match WarmWindows cleanly)
    mat_stone = make_material("HullStone", (0.78, 0.75, 0.70, 1.0), roughness=0.78)
    mat_wood = make_material("PavilionWood", (0.34, 0.18, 0.14, 1.0), roughness=0.68)
    mat_roof = make_material("PavilionRoofs", (0.24, 0.27, 0.32, 1.0), roughness=0.62)
    mat_win = make_material("WarmWindows", (0.28, 0.22, 0.16, 1.0), roughness=0.35)

    bm = bmesh.new()
    # Material indices: 0=HullStone, 1=PavilionWood, 2=PavilionRoofs, 3=WarmWindows
    # Dimensions in Blender Z-up: length along Y = 18.0m (-9.0..+9.0), width X = 5.2m (-2.6..+2.6), height Z = ~9.5m

    # --- 1. CARVED ASHLAR STONE HULL (z = 0.0 .. 2.35m) ---
    hull_slices = 18
    hull_y_min, hull_y_max = -7.4, 7.4
    ring_verts = []
    for i in range(hull_slices + 1):
        t = i / hull_slices
        py = hull_y_min + (hull_y_max - hull_y_min) * t
        # Taper cleanly toward bow (+Y) and stern (-Y) while staying wide amidships
        end_dist = abs(t - 0.5) * 2.0
        taper = 1.0 - 0.36 * (end_dist ** 2.6)
        sheer_z = 2.25 + 0.36 * (end_dist ** 2.4)
        hw_bot = 1.75 * taper
        hw_mid = 2.38 * taper
        hw_top = 2.58 * taper
        ring = [
            bm.verts.new(Vector((-hw_bot, py, 0.0))),
            bm.verts.new(Vector((hw_bot, py, 0.0))),
            bm.verts.new(Vector((hw_mid, py, 1.05))),
            bm.verts.new(Vector((hw_top, py, sheer_z))),
            bm.verts.new(Vector((-hw_top, py, sheer_z))),
            bm.verts.new(Vector((-hw_mid, py, 1.05))),
        ]
        ring_verts.append(ring)

    start_f = len(bm.faces)
    for i in range(hull_slices):
        r0 = ring_verts[i]
        r1 = ring_verts[i + 1]
        for s in range(6):
            ns = (s + 1) % 6
            bm.faces.new((r0[s], r0[ns], r1[ns], r1[s]))
    bm.faces.new(tuple(reversed(ring_verts[0])))
    bm.faces.new(tuple(ring_verts[-1]))
    assign_mat_index(bm, 0, start_f)

    # Stone gunwale belt molding & block rib pilasters along hull sides
    for sx in [-1.0, 1.0]:
        add_box(bm, Vector((sx * 2.54, 0.0, 2.18)), Vector((0.26, 13.8, 0.28)), 0)
        for bi in range(11):
            by = -6.2 + bi * 1.24
            t_b = abs(by) / 7.4
            taper_b = 1.0 - 0.36 * (t_b ** 2.6)
            add_box(bm, Vector((sx * 2.48 * taper_b, by, 1.45)), Vector((0.18, 0.24, 1.35)), 0)

    # Iconic Bow (+Y) & Stern (-Y) Scroll Volutes
    add_boat_scroll_prow(bm, 7.2, 1.0, 2.25, 0.65, 0)
    add_boat_scroll_prow(bm, -7.2, -1.0, 2.25, 0.65, 0)

    # Twin Circular Side Paddlewheels amidships (matching 03.jpeg)
    add_paddlewheel(bm, Vector((2.58, -1.25, 1.15)), 1.0, 0)
    add_paddlewheel(bm, Vector((-2.58, -1.25, 1.15)), -1.0, 0)

    # Foredeck open balustrade framing bow view
    for sx in [-1.0, 1.0]:
        add_box(bm, Vector((sx * 2.02, 5.95, 2.75)), Vector((0.18, 2.25, 0.65)), 0)
        for py in [5.0, 6.0, 6.95]:
            add_box(bm, Vector((sx * 2.02, py, 2.90)), Vector((0.24, 0.24, 0.95)), 0)

    # --- 2. LOWER PAVILION STORY (z = 2.25 .. 5.20m) ---
    # Inner glowing window core (WarmWindows slot = 3)
    add_box(bm, Vector((0.0, -0.85, 3.68)), Vector((3.82, 10.6, 2.65)), 3)

    # Lower exterior arched stone colonnade (6 bays along Y = -6.2 .. +4.8)
    col_ys = [-6.2, -4.3, -2.4, -0.5, 1.4, 3.3, 4.9]
    for cy in col_ys:
        for sx in [-1.0, 1.0]:
            add_cylinder(bm, Vector((sx * 2.22, cy, 2.25)), Vector((sx * 2.22, cy, 5.05)), 0.16, 0.14, 12, 0)
            add_box(bm, Vector((sx * 2.22, cy, 2.38)), Vector((0.40, 0.40, 0.24)), 0)
            add_box(bm, Vector((sx * 2.22, cy, 4.92)), Vector((0.38, 0.38, 0.22)), 0)
            # Carved window frame mullions & true semicircular arch spandrels
            if cy < 4.5:
                next_y = col_ys[col_ys.index(cy) + 1]
                mid_y = (cy + next_y) * 0.5
                span = next_y - cy
                add_box(bm, Vector((sx * 2.16, mid_y, 2.68)), Vector((0.24, span - 0.12, 0.85)), 0)
                add_box(bm, Vector((sx * 2.16, mid_y, 4.84)), Vector((0.24, span - 0.12, 0.36)), 0)
                add_boat_arch_opening(bm, Vector((sx * 2.14, mid_y, 4.18)), span - 0.18, 0.18, True, 0.52, 0, 1)
                add_box(bm, Vector((sx * 2.04, mid_y, 3.72)), Vector((0.10, 0.08, 1.45)), 1)
                add_box(bm, Vector((sx * 2.04, mid_y, 3.85)), Vector((0.10, span - 0.32, 0.08)), 1)

    # Bow facade arched portal & twin side windows
    add_box(bm, Vector((0.0, 4.90, 4.84)), Vector((4.40, 0.30, 0.36)), 0)
    add_boat_arch_opening(bm, Vector((0.0, 4.90, 4.12)), 1.55, 0.22, False, 0.58, 0, 1)
    add_box(bm, Vector((-1.45, 4.90, 2.68)), Vector((1.35, 0.24, 0.85)), 0)
    add_box(bm, Vector((1.45, 4.90, 2.68)), Vector((1.35, 0.24, 0.85)), 0)

    # Second-floor cornice floor slab & ornate turned marble balcony balustrade (matching 03.jpeg)
    add_box(bm, Vector((0.0, -0.75, 5.18)), Vector((4.95, 11.9, 0.36)), 0)
    for sx in [-1.0, 1.0]:
        # Top handrail & bottom curb
        add_box(bm, Vector((sx * 2.34, -0.75, 6.10)), Vector((0.18, 11.6, 0.12)), 0)
        add_box(bm, Vector((sx * 2.34, -0.75, 5.42)), Vector((0.20, 11.6, 0.14)), 0)
        for bi in range(28):
            by = -6.3 + bi * 0.42
            add_cylinder(bm, Vector((sx * 2.34, by, 5.48)), Vector((sx * 2.34, by, 6.06)), 0.055, 0.042, 8, 0)
        for cy in col_ys:
            add_box(bm, Vector((sx * 2.34, cy, 5.82)), Vector((0.24, 0.24, 0.92)), 0)
    add_box(bm, Vector((0.0, 5.05, 6.10)), Vector((4.78, 0.18, 0.12)), 0)
    add_box(bm, Vector((0.0, 5.05, 5.42)), Vector((4.78, 0.20, 0.14)), 0)
    for bi in range(11):
        bx = -2.0 + bi * 0.40
        add_cylinder(bm, Vector((bx, 5.05, 5.48)), Vector((bx, 5.05, 6.06)), 0.055, 0.042, 8, 0)

    # --- 3. UPPER PAVILION STORY (z = 5.20 .. 7.80m) ---
    add_box(bm, Vector((0.0, -1.75, 6.45)), Vector((3.56, 8.6, 2.35)), 3)

    # Upper arched colonnade columns & tall open bow gallery porch (matching 03.jpeg)
    for cy in col_ys:
        for sx in [-1.0, 1.0]:
            add_cylinder(bm, Vector((sx * 2.12, cy, 5.34)), Vector((sx * 2.12, cy, 7.72)), 0.14, 0.12, 12, 0)
            if cy < 3.0:
                next_y = col_ys[col_ys.index(cy) + 1]
                mid_y = (cy + next_y) * 0.5
                span = next_y - cy
                add_box(bm, Vector((sx * 2.06, mid_y, 7.52)), Vector((0.22, span - 0.10, 0.36)), 0)
                add_boat_arch_opening(bm, Vector((sx * 2.06, mid_y, 6.88)), span - 0.18, 0.16, True, 0.48, 0, 1)
                add_box(bm, Vector((sx * 1.96, mid_y, 6.42)), Vector((0.10, 0.08, 1.40)), 1)
                add_box(bm, Vector((sx * 1.96, mid_y, 6.55)), Vector((0.10, span - 0.30, 0.08)), 1)

    # Iconic open bow upper porch arch & decorative painted circular fretwork fanlight (matching 03.jpeg!)
    add_box(bm, Vector((0.0, 4.90, 7.55)), Vector((4.45, 0.32, 0.44)), 0)
    add_boat_arch_opening(bm, Vector((0.0, 4.90, 6.72)), 3.85, 0.22, False, 0.72, 0, 1)
    for sx in [-1.0, 1.0]:
        add_box(bm, Vector((sx * 2.12, 4.10, 7.55)), Vector((0.28, 1.75, 0.44)), 0)
        add_boat_arch_opening(bm, Vector((sx * 2.12, 4.10, 6.72)), 1.55, 0.20, True, 0.68, 0, 1)

    # Upper balustrade parapet cresting above roof eaves (European-Qing parapet detail from 03.jpeg)
    add_box(bm, Vector((0.0, -0.75, 7.82)), Vector((4.88, 11.7, 0.28)), 0)
    for sx in [-1.0, 1.0]:
        add_box(bm, Vector((sx * 2.34, -0.75, 8.36)), Vector((0.18, 11.6, 0.12)), 0)
        for bi in range(28):
            by = -6.3 + bi * 0.42
            add_cylinder(bm, Vector((sx * 2.34, by, 7.96)), Vector((sx * 2.34, by, 8.32)), 0.052, 0.040, 6, 0)
    add_box(bm, Vector((0.0, 5.05, 8.36)), Vector((4.78, 0.18, 0.12)), 0)
    for bi in range(11):
        bx = -2.0 + bi * 0.40
        add_cylinder(bm, Vector((bx, 5.05, 7.96)), Vector((bx, 5.05, 8.32)), 0.052, 0.040, 6, 0)

    # --- 4. DOUBLE-TIER CURVED GREY TILE ROOFS (z = 7.85 .. 9.55m) ---
    add_curved_xieshan_roof(bm, Vector((0.0, -2.05, 7.90)), 8.8, 4.6, 1.58, mat_roof=2, mat_ridge=0)
    add_curved_xieshan_roof(bm, Vector((0.0, 3.65, 7.90)), 3.2, 4.4, 1.38, mat_roof=2, mat_ridge=0)

    obj_boat = finalize_mesh_obj(
        "MarbleBoat", bm, [mat_stone, mat_wood, mat_roof, mat_win],
        smooth=True, auto_box_uv=True, uv_scale=0.35
    )
    es = obj_boat.modifiers.new(name="EdgeSplit", type="EDGE_SPLIT")
    es.split_angle = math.radians(42.0)
    ground_and_export([obj_boat], OUT_BOAT)


# =============================================================================
# 3. SNOWMAN KIT (~5K-10K tris, ~1.55m tall, 5 exact Stage* child mesh objects)
# =============================================================================

def add_snow_deform_fn(seed: int, amp: float = 0.022):
    def _fn(co: Vector) -> Vector:
        n = (
            math.sin(co.x * 9.0 + seed) * math.cos(co.y * 8.0 - seed * 0.7) * 0.6
            + math.sin(co.z * 11.0 + co.x * 7.0) * 0.4
        )
        return co.normalized() * (n * amp) if co.length > 1e-4 else Vector()
    return _fn


def build_snowman_kit():
    reset_scene()

    mat_snow = make_material("SnowWhite", (0.93, 0.95, 0.99, 1.0), roughness=0.86)
    mat_coal = make_material("CoalBlack", (0.08, 0.08, 0.09, 1.0), roughness=0.72)
    mat_carrot = make_material("CarrotOrange", (0.90, 0.38, 0.08, 1.0), roughness=0.62)
    mat_twig = make_material("TwigBark", (0.28, 0.21, 0.16, 1.0), roughness=0.88)
    mat_scarf = make_material("ScarfCrimson", (0.68, 0.11, 0.13, 1.0), roughness=0.82)
    mat_trim = make_material("BeanieCream", (0.90, 0.88, 0.82, 1.0), roughness=0.86)

    # Note: Blender Z-up, front face toward -Y (which maps to +Z in Godot) OR +Y?
    # Wait: in Blender export_yup=True: Blender +X -> Godot +X, Blender +Z -> Godot +Y, Blender -Y -> Godot +Z!
    # So putting face features at Blender -Y makes the snowman face +Z in Godot naturally!

    # --- Stage1_Base: snow sphere + ground drift rim (height ~0..0.76m) ---
    bm1 = bmesh.new()
    add_uv_sphere(bm1, Vector((0.0, 0.0, 0.38)), Vector((0.44, 0.44, 0.38)), u_seg=24, v_seg=16, mat_idx=0, noise_fn=add_snow_deform_fn(1, 0.018))
    add_uv_sphere(bm1, Vector((0.0, 0.0, 0.08)), Vector((0.52, 0.52, 0.10)), u_seg=22, v_seg=10, mat_idx=0, noise_fn=add_snow_deform_fn(2, 0.015))
    obj1 = finalize_mesh_obj("Stage1_Base", bm1, [mat_snow], smooth=True, auto_box_uv=True, uv_scale=1.2)

    # --- Stage2_Torso: middle snow sphere + 3 coal buttons ---
    bm2 = bmesh.new()
    torso_c = Vector((0.0, 0.0, 0.88))
    add_uv_sphere(bm2, torso_c, Vector((0.33, 0.33, 0.30)), u_seg=24, v_seg=16, mat_idx=0, noise_fn=add_snow_deform_fn(3, 0.015))
    for bz, by_off in [(0.98, -0.31), (0.87, -0.325), (0.76, -0.30)]:
        add_uv_sphere(bm2, Vector((0.0, by_off, bz)), Vector((0.032, 0.025, 0.032)), u_seg=12, v_seg=8, mat_idx=1)
    obj2 = finalize_mesh_obj("Stage2_Torso", bm2, [mat_snow, mat_coal], smooth=True, auto_box_uv=True, uv_scale=1.4)

    # --- Stage3_Head: head snow sphere + coal eyes + coal smile + orange carrot nose ---
    bm3 = bmesh.new()
    head_c = Vector((0.0, 0.0, 1.30))
    add_uv_sphere(bm3, head_c, Vector((0.235, 0.235, 0.225)), u_seg=24, v_seg=16, mat_idx=0, noise_fn=add_snow_deform_fn(4, 0.010))
    # Coal eyes
    for sx in [-1.0, 1.0]:
        add_uv_sphere(bm3, Vector((sx * 0.078, -0.215, 1.36)), Vector((0.024, 0.020, 0.024)), u_seg=12, v_seg=8, mat_idx=1)
    # Curved 5-pebble coal smile
    for mi in range(5):
        mt = (mi - 2) / 2.0
        mx = mt * 0.095
        mz = 1.215 + 0.024 * (mt * mt)
        my = -math.sqrt(max(0.05, 0.23 * 0.23 - mx * mx)) + 0.006
        add_uv_sphere(bm3, Vector((mx, my, mz)), Vector((0.014, 0.014, 0.014)), u_seg=10, v_seg=6, mat_idx=1)
    # Tapered carrot nose pointing toward Blender -Y (Godot +Z)
    add_cylinder(bm3, Vector((0.0, -0.21, 1.29)), Vector((0.0, -0.37, 1.28)), 0.030, 0.006, 12, mat_idx=2, cap_ends=True)
    obj3 = finalize_mesh_obj("Stage3_Head", bm3, [mat_snow, mat_coal, mat_carrot], smooth=True, auto_box_uv=True, uv_scale=1.6)

    # --- Stage4_Arms: forked natural pine twig arms ---
    bm4 = bmesh.new()
    for sx in [-1.0, 1.0]:
        p_sh = Vector((sx * 0.28, -0.02, 0.96))
        p_el = Vector((sx * 0.48, -0.05, 1.02))
        p_wr = Vector((sx * 0.68, -0.10, 1.14))
        add_cylinder(bm4, p_sh, p_el, 0.026, 0.020, 8, mat_idx=0)
        add_cylinder(bm4, p_el, p_wr, 0.020, 0.014, 8, mat_idx=0)
        # 3 forked twig fingers
        add_cylinder(bm4, p_wr, p_wr + Vector((sx * 0.11, -0.03, 0.09)), 0.012, 0.005, 6, mat_idx=0)
        add_cylinder(bm4, p_wr, p_wr + Vector((sx * 0.13, -0.02, 0.01)), 0.011, 0.004, 6, mat_idx=0)
        add_cylinder(bm4, p_wr, p_wr + Vector((sx * 0.09, 0.04, -0.06)), 0.010, 0.004, 6, mat_idx=0)
    obj4 = finalize_mesh_obj("Stage4_Arms", bm4, [mat_twig], smooth=True, auto_box_uv=True, uv_scale=2.0)

    # --- Stage5_ScarfHat: knitted crimson neck scarf with hanging tail + knit beanie & pom-pom ---
    bm5 = bmesh.new()
    # Knitted neck scarf ring (18-segment torus around neck y=1.12m)
    neck_z = 1.12
    ring_r = 0.225
    tube_r = 0.052
    u_segs, v_segs = 22, 10
    torus_verts = []
    for u_i in range(u_segs):
        ua = u_i / u_segs * math.tau
        cu, su = math.cos(ua), math.sin(ua)
        ring = []
        for v_i in range(v_segs):
            va = v_i / v_segs * math.tau
            cv, sv = math.cos(va), math.sin(va)
            rad = ring_r + tube_r * cv
            ring.append(bm5.verts.new(Vector((cu * rad, su * rad, neck_z + tube_r * sv * 0.85))))
        torus_verts.append(ring)
    start_f = len(bm5.faces)
    for u_i in range(u_segs):
        nu = (u_i + 1) % u_segs
        for v_i in range(v_segs):
            nv = (v_i + 1) % v_segs
            bm5.faces.new((torus_verts[u_i][v_i], torus_verts[nu][v_i], torus_verts[nu][nv], torus_verts[u_i][nv]))
    assign_mat_index(bm5, 0, start_f)

    # Draped crimson scarf tail hanging down chest (-Y front)
    add_box(bm5, Vector((0.09, -0.255, 0.96)), Vector((0.095, 0.038, 0.30)), 0, rot_euler=(0.14, 0.0, -0.10))
    add_box(bm5, Vector((0.09, -0.275, 0.80)), Vector((0.095, 0.030, 0.04)), 1, rot_euler=(0.14, 0.0, -0.10))

    # Knitted crimson beanie cap with cream ribbed cuff & fluffy white pom-pom (top ~1.55m)
    beanie_c = Vector((0.0, 0.02, 1.44))
    # Cream ribbed cuff torus
    cuff_r, cuff_tr = 0.215, 0.036
    cuff_verts = []
    for u_i in range(u_segs):
        ua = u_i / u_segs * math.tau
        cu, su = math.cos(ua), math.sin(ua)
        ring = []
        for v_i in range(v_segs):
            va = v_i / v_segs * math.tau
            rad = cuff_r + cuff_tr * math.cos(va)
            ring.append(bm5.verts.new(beanie_c + Vector((cu * rad, su * rad, cuff_tr * math.sin(va)))))
        cuff_verts.append(ring)
    start_f = len(bm5.faces)
    for u_i in range(u_segs):
        nu = (u_i + 1) % u_segs
        for v_i in range(v_segs):
            nv = (v_i + 1) % v_segs
            bm5.faces.new((cuff_verts[u_i][v_i], cuff_verts[nu][v_i], cuff_verts[nu][nv], cuff_verts[u_i][nv]))
    assign_mat_index(bm5, 1, start_f)

    # Crimson beanie dome + fluffy pom-pom
    add_uv_sphere(bm5, beanie_c + Vector((0.0, 0.0, 0.05)), Vector((0.205, 0.205, 0.165)), u_seg=20, v_seg=12, mat_idx=0)
    add_uv_sphere(bm5, beanie_c + Vector((0.0, 0.0, 0.21)), Vector((0.062, 0.062, 0.060)), u_seg=14, v_seg=10, mat_idx=1, noise_fn=add_snow_deform_fn(9, 0.008))

    obj5 = finalize_mesh_obj("Stage5_ScarfHat", bm5, [mat_scarf, mat_trim], smooth=True, auto_box_uv=True, uv_scale=2.2)
    ground_and_export([obj1, obj2, obj3, obj4, obj5], OUT_SNOWMAN)


if __name__ == "__main__":
    build_weeping_willow()
    build_marble_boat()
    build_snowman_kit()
    print("ALL_WORLD_GLB_EXPORTS_OK")
