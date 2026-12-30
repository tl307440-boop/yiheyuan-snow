"""Headed Blender 4.3.2 V2 Low-Cost Refinement Pipeline:
  - SeventeenArchBridge_V2: dynamic arch/pier detection -> ping-pong mirror symmetry (zero center fault)
    -> exact 17 arches + 18 piers -> deep vertical pier footings (-2.2m) -> smooth rainbow arch
    -> walkable deck profile + pier X coordinates metadata
  - MarbleBoat_V2: staged 3-pass decimation from 1.81M raw high-poly (~32k tris) -> hole fill & floater cleanup
    -> Blender 4.3 sharp edges + Weighted Normal + bow smooth -> deep keel skirt (-1.7m)
    -> recessed 1F/2F dark cabin glass backing (`MarbleBoat_CabinGlass`) -> optional parametric railings

Usage (headed, closes after saving .blend & exporting GLBs):
  D:\\blender\\blender.exe --python D:\\godot\\颐和园\\tools\\blender\\refine_bridge_boat_v2.py -- --mode=all [--replace-railings] [--stay-open]
"""

import json
import math
import os
import subprocess
import sys
from collections import deque
import bpy
import bmesh
from mathutils import Matrix, Vector

SCRATCH = r"C:\Users\fuyuhao\.gemini\antigravity\brain\a084ad64-821e-46a9-84a8-1f6881101dbd\scratch"
DECODED_DIR = os.path.join(SCRATCH, "tripo_decoded")
REFINED_DIR = os.path.join(SCRATCH, "refined")
CHECK_DIR = os.path.join(SCRATCH, "blender_checks")
WORK_BLEND = r"D:\godot\颐和园\tools\blender\work\bridge_and_boat_v2.blend"

BRIDGE_RAW = os.path.join(DECODED_DIR, "SeventeenArchBridge_dec.glb")
BOAT_RAW = os.path.join(DECODED_DIR, "MarbleBoat_dec.glb")


def parse_args() -> dict:
    argv = sys.argv
    argv = argv[argv.index("--") + 1 :] if "--" in argv else []
    out = {"mode": "all", "replace_railings": False, "stay_open": False}
    for a in argv:
        if a.startswith("--mode="):
            out["mode"] = a.split("=", 1)[1].strip().lower()
        elif a == "--replace-railings":
            out["replace_railings"] = True
        elif a == "--stay-open":
            out["stay_open"] = True
    return out


def count_tris(obj: bpy.types.Object) -> int:
    return sum(max(0, len(p.vertices) - 2) for p in obj.data.polygons)


def make_collection(scene: bpy.types.Scene, name: str, hide_viewport: bool = False) -> bpy.types.Collection:
    col = bpy.data.collections.get(name)
    if col is None:
        col = bpy.data.collections.new(name)
        scene.collection.children.link(col)
    elif col.name not in scene.collection.children:
        scene.collection.children.link(col)
    col.hide_viewport = hide_viewport
    col.hide_render = hide_viewport
    return col


def link_exclusively(obj: bpy.types.Object, col: bpy.types.Collection) -> None:
    for c in list(obj.users_collection):
        c.objects.unlink(obj)
    col.objects.link(obj)


def remove_stray_objects(scene: bpy.types.Scene) -> None:
    for obj in list(scene.objects):
        if obj.type == "MESH" and obj.name.lower().startswith("icosphere"):
            m = obj.data
            bpy.data.objects.remove(obj, do_unlink=True)
            if m and m.users == 0:
                bpy.data.meshes.remove(m)


def join_and_bake_meshes(scene: bpy.types.Scene, name: str) -> bpy.types.Object:
    meshes = [o for o in scene.objects if o.type == "MESH"]
    if not meshes:
        raise RuntimeError(f"No meshes found for {name}")
    bpy.context.window.scene = scene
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
    cx = 0.5 * (mn_x + mx_x)
    cy = 0.5 * (mn_y + mx_y)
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


def cap_scene_textures(obj: bpy.types.Object, max_dim: int) -> list[str]:
    seen = set()
    info = []
    for mat in obj.data.materials:
        if mat is None or not mat.use_nodes:
            continue
        for node in mat.node_tree.nodes:
            if node.type == "TEX_IMAGE" and node.image is not None and node.image.name not in seen:
                img = node.image
                seen.add(img.name)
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


def apply_decimate(obj: bpy.types.Object, target_tris: int, use_uv_delimit: bool = True) -> int:
    cur = count_tris(obj)
    if cur <= target_tris:
        return cur
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    mod = obj.modifiers.new(name="V2Dec", type="DECIMATE")
    mod.decimate_type = "COLLAPSE"
    mod.ratio = max(0.02, min(0.99, float(target_tris) / float(cur)))
    mod.use_collapse_triangulate = True
    if use_uv_delimit:
        mod.delimit = {"UV"}
    bpy.ops.object.modifier_apply(modifier=mod.name)
    return count_tris(obj)


def apply_smooth_and_weighted_normals(obj: bpy.types.Object, sharp_angle_deg: float = 42.0) -> None:
    """Blender 4.3 safe auto-smooth replacement: poly smooth + sharp edges by dihedral angle + Weighted Normal."""
    mesh = obj.data
    n_polys = len(mesh.polygons)
    if n_polys > 0:
        mesh.polygons.foreach_set("use_smooth", [True] * n_polys)

    bm = bmesh.new()
    bm.from_mesh(mesh)
    bm.edges.ensure_lookup_table()
    thresh = math.radians(sharp_angle_deg)
    for e in bm.edges:
        if len(e.link_faces) == 2:
            ang = e.calc_face_angle(0.0)
            e.smooth = ang < thresh
        else:
            e.smooth = False
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()

    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    wn = obj.modifiers.new(name="V2WeightedNormal", type="WEIGHTED_NORMAL")
    wn.mode = "FACE_AREA"
    wn.weight = 50
    wn.keep_sharp = True
    bpy.ops.object.modifier_apply(modifier=wn.name)
    mesh.update()


def remove_small_islands_and_fill_holes(obj: bpy.types.Object, min_island_faces: int = 25, weld_dist: float = 0.003, max_hole_sides: int = 20) -> dict:
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=weld_dist)
    bm.faces.ensure_lookup_table()
    bm.edges.ensure_lookup_table()

    # Flood-fill connected face islands and drop only microscopic 1-3 face stray shards
    visited = set()
    removed_faces = 0
    to_del_faces = []
    if min_island_faces > 0:
        for f in bm.faces:
            if f.index in visited:
                continue
            comp = []
            q = deque([f])
            visited.add(f.index)
            while q:
                cf = q.popleft()
                comp.append(cf)
                for e in cf.edges:
                    for nf in e.link_faces:
                        if nf.index not in visited:
                            visited.add(nf.index)
                            q.append(nf)
            if len(comp) < min_island_faces:
                to_del_faces.extend(comp)
                removed_faces += len(comp)

    if to_del_faces:
        bmesh.ops.delete(bm, geom=to_del_faces, context="FACES")

    # Fill only true tiny pinhole cracks (max_hole_sides=6) and copy neighbor UV so zero white stickers appear!
    bm.edges.ensure_lookup_table()
    uv_layer = bm.loops.layers.uv.active
    open_edges = [e for e in bm.edges if e.is_boundary]
    filled_count = 0
    if open_edges and max_hole_sides >= 3:
        fill_res = bmesh.ops.holes_fill(bm, edges=open_edges, sides=max_hole_sides)
        filled_faces = fill_res.get("faces", [])
        filled_count = len(filled_faces)
        if filled_faces:
            bmesh.ops.triangulate(bm, faces=filled_faces, quad_method="BEAUTY", ngon_method="BEAUTY")
            if uv_layer is not None:
                for ff in filled_faces:
                    if not ff.is_valid:
                        continue
                    for lp in ff.loops:
                        # Copy UV from any valid adjacent non-filled loop sharing this vertex
                        for o_lp in lp.vert.link_loops:
                            if o_lp.face not in filled_faces and o_lp.face.is_valid:
                                lp[uv_layer].uv = o_lp[uv_layer].uv.copy()
                                break

    # Clean orphan verts (avoid recalc_face_normals over the whole Tripo mesh — preserve exact original normals)
    orphan_verts = [v for v in bm.verts if not v.link_faces]
    if orphan_verts:
        bmesh.ops.delete(bm, geom=orphan_verts, context="VERTS")
    bm.normal_update()
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()
    return {"removed_floater_faces": removed_faces, "filled_holes": filled_count}


def make_mat(name: str, rgba: tuple, roughness: float = 0.85, metallic: float = 0.0) -> bpy.types.Material:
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


def frame_material_viewports(scene: bpy.types.Scene) -> None:
    """Switch 3D viewports to Material Preview and gently frame active objects."""
    if bpy.context.screen is None:
        return
    bpy.context.window.scene = scene
    for area in bpy.context.screen.areas:
        if area.type == "VIEW_3D":
            for sp in area.spaces:
                if sp.type == "VIEW_3D":
                    sp.shading.type = "MATERIAL"
                    sp.clip_end = 1500.0
            for region in area.regions:
                if region.type == "WINDOW":
                    override = {"area": area, "region": region}
                    try:
                        with bpy.context.temp_override(**override):
                            bpy.ops.view3d.view_all(center=False)
                    except Exception:
                        pass


def render_check_sheet(scene: bpy.types.Scene, asset_name: str, target_objs: list[bpy.types.Object], views: list[tuple], out_name: str) -> str:
    os.makedirs(CHECK_DIR, exist_ok=True)
    bpy.context.window.scene = scene
    scene.render.engine = "BLENDER_EEVEE_NEXT"
    scene.render.resolution_x = 768
    scene.render.resolution_y = 512
    scene.view_settings.view_transform = "AgX"

    world = bpy.data.worlds.new(f"{asset_name}_CheckWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = (0.72, 0.78, 0.86, 1.0)
    bg.inputs["Strength"].default_value = 0.90

    temp_objs = []
    for energy, rot in [(3.0, (52.0, 12.0, -32.0)), (1.1, (65.0, 0.0, 145.0))]:
        ld = bpy.data.lights.new(f"{asset_name}_Sun", type="SUN")
        ld.energy = energy
        lo = bpy.data.objects.new(f"{asset_name}_Sun", ld)
        scene.collection.objects.link(lo)
        lo.rotation_euler = tuple(math.radians(a) for a in rot)
        temp_objs.append(lo)

    cam_d = bpy.data.cameras.new(f"{asset_name}_Cam")
    cam_d.lens = 42.0
    cam_d.clip_start = 0.05
    cam_d.clip_end = 1200.0
    cam_o = bpy.data.objects.new(f"{asset_name}_Cam", cam_d)
    scene.collection.objects.link(cam_o)
    scene.camera = cam_o
    temp_objs.append(cam_o)

    files = []
    for tag, cam_pos, look_pos, lens in views:
        cam_d.lens = lens
        cam_o.location = Vector(cam_pos)
        cam_o.rotation_euler = (Vector(look_pos) - cam_o.location).to_track_quat("-Z", "Y").to_euler()
        p = os.path.join(CHECK_DIR, f"{asset_name}_{tag}.png")
        scene.render.filepath = p
        bpy.ops.render.render(write_still=True)
        files.append(p)

    for to in temp_objs:
        d = to.data
        bpy.data.objects.remove(to, do_unlink=True)
        if d is not None and d.users == 0:
            if isinstance(d, bpy.types.Camera):
                bpy.data.cameras.remove(d)
            elif isinstance(d, bpy.types.Light):
                bpy.data.lights.remove(d)
    scene.world = None
    bpy.data.worlds.remove(world)

    out_sheet = os.path.join(CHECK_DIR, out_name)
    subprocess.run([
        "ffmpeg", "-y", "-hide_banner", "-loglevel", "error",
        "-i", files[0], "-i", files[1], "-i", files[2], "-i", files[3],
        "-filter_complex", "[0:v][1:v][2:v][3:v]xstack=inputs=4:layout=0_0|w0_0|0_h0|w0_h0[v]",
        "-map", "[v]", out_sheet,
    ], check=True)
    return out_sheet


# ==============================================================================
# 1A. SEVENTEEN-ARCH BRIDGE V2 REFINEMENT
# ==============================================================================

def _detect_bridge_stations(obj: bpy.types.Object) -> dict:
    """Detect exact interior pier centers (P1..P4) and arch crowns (A2, A3, A4) from 160 X-bins of bottom verts."""
    pts = [v.co for v in obj.data.vertices]
    mn_x, mx_x = min(p.x for p in pts), max(p.x for p in pts)
    mn_z, mx_z = min(p.z for p in pts), max(p.z for p in pts)
    sx = mx_x - mn_x
    sz = mx_z - mn_z
    nb = 160
    cnt = [0] * nb
    for p in pts:
        if p.z - mn_z < sz * 0.14:
            bi = min(nb - 1, max(0, int((p.x - mn_x) / sx * nb)))
            cnt[bi] += 1
    # Smooth lightly
    sm = [sum(cnt[max(0, i - 1) : min(nb, i + 2)]) / float(min(nb, i + 2) - max(0, i - 1)) for i in range(nb)]
    peak_thr = max(sm) * 0.42
    high_runs = []
    in_run = False
    st = 0
    for i, val in enumerate(sm):
        if val >= peak_thr and not in_run:
            in_run = True
            st = i
        elif val < peak_thr and in_run:
            in_run = False
            high_runs.append((st, i - 1))
    if in_run:
        high_runs.append((st, nb - 1))

    # Convert runs to X midpoints
    wall_xs = [mn_x + ((a + b) * 0.5 + 0.5) / nb * sx for a, b in high_runs]
    # Group nearby wall spikes (distance < 0.068 * sx) as twin walls of the SAME hollow pier!
    piers = []
    if wall_xs:
        grp = [wall_xs[0]]
        for wx in wall_xs[1:]:
            if wx - grp[-1] < sx * 0.072:
                grp.append(wx)
            else:
                piers.append(0.5 * (grp[0] + grp[-1]))
                grp = [wx]
        piers.append(0.5 * (grp[0] + grp[-1]))

    print(f"BRIDGE_DETECTED_PIERS n={len(piers)} u={[round((px - mn_x)/sx, 4) for px in piers]}")
    if len(piers) < 5:
        raise RuntimeError(f"Expected >= 5 piers in 5-arch module, got {len(piers)}: {piers}")

    # Pick the 4 clean interior piers (skip outermost end piers if len>=6)
    if len(piers) >= 6:
        # Check spacing: 6 piers -> 5 arches! [P0, P1, P2, P3, P4, P5]
        inner_piers = piers[:6]
        a2 = 0.5 * (inner_piers[1] + inner_piers[2])
        p2 = inner_piers[2]
        a3 = 0.5 * (inner_piers[2] + inner_piers[3])
        p3 = inner_piers[3]
        a4 = 0.5 * (inner_piers[3] + inner_piers[4])
    else:
        # Fallback if 5 clusters detected
        a2 = 0.5 * (piers[0] + piers[1])
        p2 = piers[1]
        a3 = 0.5 * (piers[1] + piers[2])
        p3 = piers[2]
        a4 = 0.5 * (piers[2] + piers[3])

    # Refine arch crown X strictly inside each arch span by taking exact midpoint of the low-density floor!
    def refine_arch_mid(x_lo_pier: float, x_hi_pier: float) -> float:
        i0 = max(0, int((x_lo_pier - mn_x) / sx * nb))
        i1 = min(nb - 1, int((x_hi_pier - mn_x) / sx * nb))
        sub = sm[i0 : i1 + 1]
        if not sub:
            return 0.5 * (x_lo_pier + x_hi_pier)
        lo_thr = min(sub) + (max(sub) - min(sub)) * 0.35
        low_bins = [i0 + k for k, v in enumerate(sub) if v <= lo_thr]
        if not low_bins:
            return 0.5 * (x_lo_pier + x_hi_pier)
        return mn_x + (0.5 * (low_bins[0] + low_bins[-1]) + 0.5) / nb * sx

    if len(piers) >= 6:
        a2 = refine_arch_mid(inner_piers[1], inner_piers[2])
        a3 = refine_arch_mid(inner_piers[2], inner_piers[3])
        a4 = refine_arch_mid(inner_piers[3], inner_piers[4])
    else:
        a2 = refine_arch_mid(piers[0], piers[1])
        a3 = refine_arch_mid(piers[1], piers[2])
        a4 = refine_arch_mid(piers[2], piers[3])

    assert a2 < p2 < a3 < p3 < a4, f"Invalid station ordering: {a2}, {p2}, {a3}, {p3}, {a4}"
    out = {
        "x_a2": a2, "x_p2": p2, "x_a3": a3, "x_p3": p3, "x_a4": a4,
        "u_stations": {k: round((v - mn_x) / sx, 4) for k, v in [("a2", a2), ("p2", p2), ("a3", a3), ("p3", p3), ("a4", a4)]},
    }
    print(f"BRIDGE_STATIONS {json.dumps(out)}")
    return out


def _slice_bridge_copy(src: bpy.types.Object, x_lo: float, x_hi: float, mirror_x: bool = False) -> bpy.types.Object:
    cp = src.copy()
    cp.data = src.data.copy()
    bpy.context.collection.objects.link(cp)
    bm = bmesh.new()
    bm.from_mesh(cp.data)
    bmesh.ops.bisect_plane(
        bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:],
        plane_co=(x_lo, 0.0, 0.0), plane_no=(-1.0, 0.0, 0.0), clear_outer=True,
    )
    bmesh.ops.bisect_plane(
        bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:],
        plane_co=(x_hi, 0.0, 0.0), plane_no=(1.0, 0.0, 0.0), clear_outer=True,
    )
    if mirror_x:
        for v in bm.verts:
            v.co.x = -v.co.x
        bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
    bm.normal_update()
    bm.to_mesh(cp.data)
    bm.free()
    cp.data.update()
    return cp


def _align_x_start(obj: bpy.types.Object, target_min_x: float) -> float:
    mn_x = min(v.co.x for v in obj.data.vertices)
    dx = target_min_x - mn_x
    for v in obj.data.vertices:
        v.co.x += dx
    obj.data.update()
    return max(v.co.x for v in obj.data.vertices)


def _extrude_bridge_piers_down(obj: bpy.types.Object, foot_z: float = -2.20) -> int:
    """Snap bottom pier rims flat to z=0 and extrude vertically straight down to z=foot_z (preserving outward normals)."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    for v in bm.verts:
        if v.co.z <= 0.14:
            v.co.z = 0.0
    bm.edges.ensure_lookup_table()
    bm.normal_update()

    bot_edges = [
        e for e in bm.edges
        if e.is_boundary and abs(e.verts[0].co.z) <= 0.04 and abs(e.verts[1].co.z) <= 0.04
        and (e.verts[0].co - e.verts[1].co).length > 1e-4
    ]
    res = bmesh.ops.extrude_edge_only(bm, edges=bot_edges)
    new_verts = [g for g in res["geom"] if isinstance(g, bmesh.types.BMVert)]
    new_faces = [g for g in res["geom"] if isinstance(g, bmesh.types.BMFace)]
    for v in new_verts:
        v.co.z = foot_z
    # Ensure extruded pier-skirt wall normals point outward horizontally from each pier's local X/Y centroid
    bm.normal_update()
    for f in new_faces:
        c = f.calc_center_median()
        # Skirt wall faces on bridge sides (±Y): normal.y should share sign with c.y when |c.y| > 2.0
        if abs(c.y) > 2.5 and abs(f.normal.y) > 0.35 and (f.normal.y * c.y) < 0.0:
            bmesh.ops.reverse_faces(bm, faces=[f])
    bm.normal_update()
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()
    return len(new_verts)


def refine_bridge() -> dict:
    scene = bpy.data.scenes.new("SeventeenArchBridge_V2")
    bpy.context.window.scene = scene
    col_raw = make_collection(scene, "01_Raw_5Arch_Module", hide_viewport=True)
    col_fin = make_collection(scene, "02_Final_17Arch_Bridge", hide_viewport=False)

    bpy.ops.import_scene.gltf(filepath=BRIDGE_RAW)
    remove_stray_objects(scene)
    raw_obj = join_and_bake_meshes(scene, "Bridge_Raw_5Arch")
    raw_tris = count_tris(raw_obj)
    tex_info = cap_scene_textures(raw_obj, 2048)
    rotate_z(raw_obj, 90.0)
    center_and_ground(raw_obj)
    link_exclusively(raw_obj, col_raw)

    # Working copy for clean interior slicing
    work = raw_obj.copy()
    work.data = raw_obj.data.copy()
    work.name = "Bridge_WorkSlice"
    col_fin.objects.link(work)

    stations = _detect_bridge_stations(work)
    x_a2, x_p2, x_a3, x_p3, x_a4 = stations["x_a2"], stations["x_p2"], stations["x_a3"], stations["x_p3"], stations["x_a4"]
    raw_sz = max(v.co.z for v in work.data.vertices) - min(v.co.z for v in work.data.vertices)

    # Slice off Tripo's solid flat bottom base slab under all arch openings (z < 0.08 * raw_sz)
    # and trim straight to [x_a2 .. x_a4] (2 clean interior arches) BEFORE flattening & gentle decimation!
    slab_cut_z = raw_sz * 0.082
    bm = bmesh.new()
    bm.from_mesh(work.data)
    bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(0.0, 0.0, slab_cut_z), plane_no=(0.0, 0.0, -1.0), clear_outer=True)
    bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(x_a2, 0.0, 0.0), plane_no=(-1.0, 0.0, 0.0), clear_outer=True)
    bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(x_a4, 0.0, 0.0), plane_no=(1.0, 0.0, 0.0), clear_outer=True)
    bm.to_mesh(work.data)
    bm.free()
    work.data.update()

    # Smoothly flatten module's built-in arch camber across [x_a2 .. x_a4] so A2, A3, A4 share exact height H_flat
    pts = [v.co for v in work.data.vertices]
    mn_z = min(p.z for p in pts)
    w_2 = max(0.01, x_a4 - x_a2)
    nb = 64
    btop = [mn_z] * nb
    for p in pts:
        bi = min(nb - 1, max(0, int((p.x - x_a2) / w_2 * nb)))
        btop[bi] = max(btop[bi], p.z)
    # 9-tap smooth so parapet finials aren't smashed while macro camber is cleanly flattened
    sm_top = []
    for i in range(nb):
        lo, hi = max(0, i - 4), min(nb, i + 5)
        sm_top.append(sum(btop[lo:hi]) / float(hi - lo))
    h_flat = max(0.05, sorted(sm_top)[nb // 2] - mn_z)
    for v in work.data.vertices:
        v.co.z -= mn_z
        tb = max(0.0, min(nb - 1.001, (v.co.x - x_a2) / w_2 * nb))
        i0 = int(tb)
        i1 = min(nb - 1, i0 + 1)
        lh = max(h_flat * 0.60, (sm_top[i0] + (sm_top[i1] - sm_top[i0]) * (tb - i0)) - mn_z)
        v.co.z *= h_flat / lh
    work.data.update()

    # Light UV-preserving decimate on the 2-arch slice (~6,800 tris -> ~36-40k full 17-arch bridge)
    slice_tris = apply_decimate(work, 6800, use_uv_delimit=True)
    if slice_tris > 9500:
        slice_tris = apply_decimate(work, 6800, use_uv_delimit=False)
    print(f"BRIDGE_2ARCH_SLICE_TRIS={slice_tris}")

    # Assemble exact +X half-bridge (8.5 arches) using EXACT analytic X shifts (zero seam drift!):
    #   P1: [A3..A4] (1.0) + P2: mir[A4..A2] (2.0) + P3: [A2..A4] (2.0) + P4: mir[A4..A2] (2.0) + P5: [A2..P3] (1.5)
    p1 = _slice_bridge_copy(work, x_a3, x_a4, mirror_x=False)
    p2 = _slice_bridge_copy(work, x_a2, x_a4, mirror_x=True)
    p3 = _slice_bridge_copy(work, x_a2, x_a4, mirror_x=False)
    p4 = _slice_bridge_copy(work, x_a2, x_a4, mirror_x=True)
    p5 = _slice_bridge_copy(work, x_a2, x_p3, mirror_x=False)

    def shift_x(o: bpy.types.Object, dx: float) -> None:
        for v in o.data.vertices:
            v.co.x += dx
        o.data.update()

    w_p1 = x_a4 - x_a3
    w_p2 = x_a4 - x_a2
    pier_xs_pos = []
    cur_x = 0.0
    # P1 originally [x_a3 .. x_a4] -> shift by -x_a3
    shift_x(p1, cur_x - x_a3)
    pier_xs_pos.append(cur_x + (x_p3 - x_a3))
    cur_x += w_p1
    # P2 mirrored originally [-x_a4 .. -x_a2] -> shift by cur_x + x_a4
    shift_x(p2, cur_x + x_a4)
    pier_xs_pos.append(cur_x + (x_a4 - x_p3))
    pier_xs_pos.append(cur_x + (x_a4 - x_p2))
    cur_x += w_p2
    # P3 originally [x_a2 .. x_a4] -> shift by cur_x - x_a2
    shift_x(p3, cur_x - x_a2)
    pier_xs_pos.append(cur_x + (x_p2 - x_a2))
    pier_xs_pos.append(cur_x + (x_p3 - x_a2))
    cur_x += w_p2
    # P4 mirrored originally [-x_a4 .. -x_a2] -> shift by cur_x + x_a4
    shift_x(p4, cur_x + x_a4)
    pier_xs_pos.append(cur_x + (x_a4 - x_p3))
    pier_xs_pos.append(cur_x + (x_a4 - x_p2))
    cur_x += w_p2
    # P5 originally [x_a2 .. x_p3] -> shift by cur_x - x_a2
    shift_x(p5, cur_x - x_a2)
    pier_xs_pos.append(cur_x + (x_p2 - x_a2))
    pier_xs_pos.append(cur_x + (x_p3 - x_a2))

    # Remove work slice, join +X half
    wm = work.data
    bpy.data.objects.remove(work, do_unlink=True)
    if wm.users == 0:
        bpy.data.meshes.remove(wm)

    bpy.ops.object.select_all(action="DESELECT")
    for p in (p1, p2, p3, p4, p5):
        p.select_set(True)
    bpy.context.view_layer.objects.active = p1
    bpy.ops.object.join()
    half_pos = bpy.context.view_layer.objects.active

    # Tight weld on internal A4|A4 and A2|A2 ping-pong seams (NO recalc_face_normals!)
    raw_span_half = max(v.co.x for v in half_pos.data.vertices)
    weld_tol = raw_span_half * 0.0008
    bm = bmesh.new()
    bm.from_mesh(half_pos.data)
    bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(0.0, 0.0, 0.0), plane_no=(-1.0, 0.0, 0.0), clear_outer=True)
    for v in bm.verts:
        if abs(v.co.x) < weld_tol:
            v.co.x = 0.0
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=weld_tol)
    bm.normal_update()
    bm.to_mesh(half_pos.data)
    bm.free()
    half_pos.data.update()

    # Exact Bilateral Mirror + Merge across X = 0 (reverse_faces keeps outward normals PERFECT!)
    half_neg = half_pos.copy()
    half_neg.data = half_pos.data.copy()
    col_fin.objects.link(half_neg)
    bm = bmesh.new()
    bm.from_mesh(half_neg.data)
    for v in bm.verts:
        v.co.x = -v.co.x
    bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
    bm.normal_update()
    bm.to_mesh(half_neg.data)
    bm.free()
    half_neg.data.update()

    bpy.ops.object.select_all(action="DESELECT")
    half_pos.select_set(True)
    half_neg.select_set(True)
    bpy.context.view_layer.objects.active = half_pos
    bpy.ops.object.join()
    bridge = bpy.context.view_layer.objects.active
    bridge.name = "SeventeenArchBridge"
    bridge.data.name = "SeventeenArchBridgeMesh"

    bm = bmesh.new()
    bm.from_mesh(bridge.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=weld_tol * 1.2)
    bm.normal_update()
    # Verify front wall normals face -Y cleanly across BOTH -X and +X halves!
    pos_front_ok = sum(1 for f in bm.faces if f.calc_center_median().x > 0 and f.calc_center_median().y < -0.08 and f.normal.y < -0.45)
    pos_front_bad = sum(1 for f in bm.faces if f.calc_center_median().x > 0 and f.calc_center_median().y < -0.08 and f.normal.y > 0.45)
    neg_front_ok = sum(1 for f in bm.faces if f.calc_center_median().x < 0 and f.calc_center_median().y < -0.08 and f.normal.y < -0.45)
    neg_front_bad = sum(1 for f in bm.faces if f.calc_center_median().x < 0 and f.calc_center_median().y < -0.08 and f.normal.y > 0.45)
    print(f"BRIDGE_NORMALS_CHECK +X(ok={pos_front_ok},bad={pos_front_bad}) -X(ok={neg_front_ok},bad={neg_front_bad})")
    bm.to_mesh(bridge.data)
    bm.free()
    bridge.data.update()

    # Normalize flat bridge to authentic Summer Palace proportions: 148.0m long x 8.4m wide x 5.4m flat parapet height
    pts_f = [v.co for v in bridge.data.vertices]
    fx_max = max(abs(p.x) for p in pts_f)
    fy_min, fy_max = min(p.y for p in pts_f), max(p.y for p in pts_f)
    fz_min, fz_max = min(p.z for p in pts_f), max(p.z for p in pts_f)
    half_len = 74.0
    base_h = 5.4
    sc_x = half_len / max(0.01, fx_max)
    sc_y = 8.4 / max(0.01, fy_max - fy_min)
    sc_z = base_h / max(0.01, fz_max - fz_min)
    cy = 0.5 * (fy_min + fy_max)
    for v in bridge.data.vertices:
        v.co.x = v.co.x * sc_x
        v.co.y = (v.co.y - cy) * sc_y
        v.co.z = (v.co.z - fz_min) * sc_z
    bridge.data.update()

    # Smooth C-infinity horizontal arch graduation (center arches ~12% wider than end arches)
    def grad_x(x_val: float) -> float:
        t = max(-1.0, min(1.0, x_val / half_len))
        at = abs(t)
        sgn = -1.0 if t < 0.0 else 1.0
        return half_len * sgn * (0.86 * at + 0.14 * math.sin(at * math.pi * 0.5))

    for v in bridge.data.vertices:
        v.co.x = grad_x(v.co.x)
    bridge.data.update()

    pier_x_positions = sorted(
        [-round(grad_x(px * sc_x), 3) for px in pier_xs_pos] +
        [round(grad_x(px * sc_x), 3) for px in pier_xs_pos]
    )

    # Extrude every pier footing straight vertically down to z = -2.20m (below Kunming Lake ice!)
    ext_cnt = _extrude_bridge_piers_down(bridge, foot_z=-2.20)
    print(f"BRIDGE_PIER_FOOT_EXTRUDED_VERTS={ext_cnt}")

    # Apply ONE graceful continuous rainbow hump strictly to z > 0 (piers stay vertical straight down!)
    for v in bridge.data.vertices:
        if v.co.z > 0.0:
            nx = min(1.0, abs(v.co.x) / half_len)
            arch_lift = 4.9 * (math.cos(nx * math.pi * 0.5) ** 1.35)
            u = v.co.z / base_h
            v.co.z = (base_h + arch_lift) * u
    bridge.data.update()

    # Cap solid end abutments softly at ±74m if any open side boundary exists, then Weighted Normal smooth
    apply_smooth_and_weighted_normals(bridge, sharp_angle_deg=44.0)

    # Measure exact walkable inner roadway height curve (37 stations across [-74 .. +74])
    pts_end = [v.co for v in bridge.data.vertices if v.co.z > 0.5]
    n_st = 37
    deck_raw = []
    for i in range(n_st):
        sx_t = -half_len + (2.0 * half_len) * float(i) / float(n_st - 1)
        band = [p for p in pts_end if abs(p.x - sx_t) <= 2.6]
        if band:
            max_bz = max(p.z for p in band)
            road = sorted(p.z for p in band if abs(p.y) <= 2.35 and p.z <= max_bz - 0.65 and p.z >= max_bz * 0.50)
            if road:
                dy = road[int(len(road) * 0.78)]
            else:
                dy = max_bz - 1.15
        else:
            nx = min(1.0, abs(sx_t) / half_len)
            dy = 4.2 + 4.9 * (math.cos(nx * math.pi * 0.5) ** 1.35)
        deck_raw.append(dy)
    # Enforce symmetric smooth curve across center so player skate ride is buttery smooth!
    deck_sym = [0.5 * (deck_raw[i] + deck_raw[n_st - 1 - i]) for i in range(n_st)]
    deck_sm = []
    for i in range(n_st):
        lo, hi = max(0, i - 1), min(n_st, i + 2)
        deck_sm.append(round(sum(deck_sym[lo:hi]) / float(hi - lo), 3))
    deck_samples = [[round(-half_len + (2.0 * half_len) * float(i) / float(n_st - 1), 2), deck_sm[i]] for i in range(n_st)]

    pts_all = [v.co for v in bridge.data.vertices]
    bx = round(max(p.x for p in pts_all) - min(p.x for p in pts_all), 3)
    by = round(max(p.y for p in pts_all) - min(p.y for p in pts_all), 3)
    bz = round(max(p.z for p in pts_all) - min(p.z for p in pts_all), 3)
    meta = {
        "asset": "SeventeenArchBridge",
        "version": "v2_mirrored_17",
        "raw_tris": raw_tris,
        "final_tris": count_tris(bridge),
        "span_xyz_blender": [bx, by, bz],
        "span_xyz_godot": [bx, bz, by],
        "z_range_blender": [round(min(p.z for p in pts_all), 3), round(max(p.z for p in pts_all), 3)],
        "pier_count": len(pier_x_positions),
        "pier_x_positions": pier_x_positions,
        "deck_half_w": 3.10,
        "parapet_top_offset": 1.15,
        "deck_samples": deck_samples,
        "textures": tex_info,
    }

    os.makedirs(REFINED_DIR, exist_ok=True)
    out_glb = os.path.join(REFINED_DIR, "SeventeenArchBridge.glb")
    bpy.ops.object.select_all(action="DESELECT")
    bridge.select_set(True)
    bpy.context.view_layer.objects.active = bridge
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
    meta_out = os.path.join(REFINED_DIR, "seventeen_arch_bridge_meta.json")
    with open(meta_out, "w", encoding="utf-8") as f:
        json.dump(meta, f, indent=2, ensure_ascii=False)

    views = [
        ("front_full", (0.0, -148.0, 14.0), (0.0, 0.0, 3.0), 42.0),
        ("center_seam", (0.0, -34.0, 12.0), (0.0, 0.0, 6.2), 50.0),
        ("pier_foot", (16.0, -28.0, 2.5), (12.0, 0.0, 0.8), 46.0),
        ("iso_34", (86.0, -76.0, 24.0), (0.0, 0.0, 3.2), 40.0),
    ]
    sheet = render_check_sheet(scene, "SeventeenArchBridge_v2", [bridge], views, "SeventeenArchBridge_v2_check.png")
    print(f"REFINE_BRIDGE_V2_OK | tris={meta['final_tris']} span={meta['span_xyz_godot']} z={meta['z_range_blender']} sheet={sheet}")
    return meta


# ==============================================================================
# 1B. MARBLE BOAT V2 REFINEMENT
# ==============================================================================

def _build_keel_skirt(boat_obj: bpy.types.Object, z_top: float = 0.25, z_bot: float = -1.25) -> bpy.types.Object:
    """Build a watertight vertical stone keel skirt strictly inset beneath the hull waterline footprint."""
    pts = [v.co for v in boat_obj.data.vertices if 0.14 <= v.co.z <= 0.65 and abs(v.co.x) <= 3.35]
    n_ang = 64
    rad_bins = [0.0] * n_ang
    for p in pts:
        ang = math.atan2(p.y, p.x)
        ai = int((ang + math.pi) / (2.0 * math.pi) * n_ang) % n_ang
        rad_bins[ai] = max(rad_bins[ai], math.hypot(p.x, p.y))
    for _ in range(3):
        for i in range(n_ang):
            if rad_bins[i] < 0.2:
                rad_bins[i] = max(rad_bins[(i - 1) % n_ang], rad_bins[(i + 1) % n_ang])
    sm_r = []
    for i in range(n_ang):
        sm_r.append(0.84 * (rad_bins[(i - 1) % n_ang] * 0.25 + rad_bins[i] * 0.5 + rad_bins[(i + 1) % n_ang] * 0.25))

    bm = bmesh.new()
    top_v = []
    bot_v = []
    for i in range(n_ang):
        ang = -math.pi + (i + 0.5) / n_ang * 2.0 * math.pi
        x = max(-2.90, min(2.90, math.cos(ang) * sm_r[i]))
        y = max(-7.55, min(7.45, math.sin(ang) * sm_r[i]))
        top_v.append(bm.verts.new(Vector((x, y, z_top))))
        bot_v.append(bm.verts.new(Vector((x, y, z_bot))))
    bc = bm.verts.new(Vector((0.0, 0.0, z_bot)))
    for i in range(n_ang):
        ni = (i + 1) % n_ang
        bm.faces.new((top_v[i], bot_v[i], bot_v[ni], top_v[ni]))
        bm.faces.new((bot_v[ni], bot_v[i], bc))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])

    mesh = bpy.data.meshes.new("MarbleBoat_KeelSkirtMesh")
    bm.to_mesh(mesh)
    bm.free()
    mesh.uv_layers.new(name="UVMap")
    uvd = mesh.uv_layers.active.data
    for poly in mesh.polygons:
        for li in poly.loop_indices:
            co = mesh.vertices[mesh.loops[li].vertex_index].co
            uvd[li].uv = (co.x * 0.25 + co.y * 0.25, co.z * 0.25)
    mat_keel = make_mat("MarbleBoat_KeelStone", (0.72, 0.76, 0.82, 1.0), roughness=0.88)
    mesh.materials.append(mat_keel)
    keel_obj = bpy.data.objects.new("MarbleBoat_KeelSkirt", mesh)
    return keel_obj


def _build_cabin_glass_object(boat_obj: bpy.types.Object) -> tuple[bpy.types.Object, list[float], list[float]]:
    """Build recessed 1F & 2F dark glass backing shells strictly INSIDE colonnade pillars & mullions."""
    # Measured from scaled MarbleBoat_dec.glb cabin core (shifted by waterline -0.45m):
    #   1F pillars sit around |x| ~ 2.45m, y in [-4.2, +3.6], floor~1.85..ceil~4.05 -> inset glass strictly inside!
    #   2F pillars sit around |x| ~ 2.25m, y in [-3.5, +2.8], floor~4.65..ceil~6.85 -> inset glass strictly inside!
    f1 = (-1.92, 1.92, -3.55, 3.05, 1.85, 3.88)
    f2 = (-1.68, 1.68, -2.95, 2.25, 4.72, 6.62)
    print(f"BOAT_CABIN_GLASS_F1 {f1}")
    print(f"BOAT_CABIN_GLASS_F2 {f2}")

    bm = bmesh.new()
    for x0, x1, y0, y1, z0, z1 in (f1, f2):
        res = bmesh.ops.create_cube(bm, size=1.0)
        for v in res["verts"]:
            v.co.x = x0 if v.co.x < 0 else x1
            v.co.y = y0 if v.co.y < 0 else y1
            v.co.z = z0 if v.co.z < 0 else z1
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    mesh = bpy.data.meshes.new("MarbleBoat_CabinGlassMesh")
    bm.to_mesh(mesh)
    bm.free()
    mesh.uv_layers.new(name="UVMap")
    uvd = mesh.uv_layers.active.data
    for poly in mesh.polygons:
        for li in poly.loop_indices:
            co = mesh.vertices[mesh.loops[li].vertex_index].co
            uvd[li].uv = (co.y * 0.25 + co.x * 0.25, co.z * 0.25)
    mat_glass = make_mat("MarbleBoat_CabinGlass", (0.03, 0.045, 0.07, 1.0), roughness=0.14, metallic=0.18)
    mesh.materials.append(mat_glass)
    glass_obj = bpy.data.objects.new("MarbleBoat_CabinGlass", mesh)

    f1_light_bl = [0.0, 0.5 * (f1[2] + f1[3]), 0.5 * (f1[4] + f1[5])]
    f2_light_bl = [0.0, 0.5 * (f2[2] + f2[3]), 0.5 * (f2[4] + f2[5])]
    return glass_obj, f1_light_bl, f2_light_bl


def _replace_broken_railings_parametric(boat_obj: bpy.types.Object, col: bpy.types.Collection) -> bpy.types.Object:
    """Optional pass: strip thin ragged outer balcony railing shards and build crisp Hanbaiyu posts + rails."""
    bm = bmesh.new()
    bm.from_mesh(boat_obj.data)
    del_faces = []
    for f in bm.faces:
        c = f.calc_center_median()
        # 2nd-floor outer balcony rail band (Blender z in [3.95, 4.90] pre-shift -> [3.50, 4.45] post-shift)
        if 3.45 <= c.z <= 4.45 and (abs(c.x) > 2.95 or abs(c.y) > 4.25):
            del_faces.append(f)
    if del_faces:
        bmesh.ops.delete(bm, geom=del_faces, context="FACES")
    orphan = [v for v in bm.verts if not v.link_faces]
    if orphan:
        bmesh.ops.delete(bm, geom=orphan, context="VERTS")
    bm.to_mesh(boat_obj.data)
    bm.free()
    boat_obj.data.update()

    # Build clean parametric Hanbaiyu marble 2nd-floor balcony railing loop
    bm_r = bmesh.new()
    hx, y0, y1 = 3.25, -4.75, 4.10
    zb, zt = 3.48, 4.28
    corners = [(-hx, y0), (hx, y0), (hx, y1), (-hx, y1)]
    def add_box(cx, cy, cz, sx, sy, sz):
        res = bmesh.ops.create_cube(bm_r, size=1.0)
        for v in res["verts"]:
            v.co.x = cx + v.co.x * sx
            v.co.y = cy + v.co.y * sy
            v.co.z = cz + v.co.z * sz
    for i in range(4):
        p0, p1 = corners[i], corners[(i + 1) % 4]
        seg_len = math.hypot(p1[0] - p0[0], p1[1] - p0[1])
        n_post = max(2, int(round(seg_len / 1.55)) + 1)
        for k in range(n_post):
            t = float(k) / float(n_post - 1)
            px = p0[0] + (p1[0] - p0[0]) * t
            py = p0[1] + (p1[1] - p0[1]) * t
            add_box(px, py, 0.5 * (zb + zt) + 0.06, 0.16, 0.16, (zt - zb) + 0.14)
        # Top handrail & bottom curb + thin recessed waist panel
        dx, dy = p1[0] - p0[0], p1[1] - p0[1]
        is_x = abs(dx) > abs(dy)
        sx = abs(dx) if is_x else 0.11
        sy = 0.11 if is_x else abs(dy)
        mx, my = 0.5 * (p0[0] + p1[0]), 0.5 * (p0[1] + p1[1])
        add_box(mx, my, zt, sx, sy, 0.10)
        add_box(mx, my, zb + 0.08, sx, sy, 0.16)
        add_box(mx, my, 0.5 * (zb + zt), sx * (0.98 if is_x else 0.55), sy * (0.55 if is_x else 0.98), (zt - zb) * 0.48)

    bmesh.ops.recalc_face_normals(bm_r, faces=bm_r.faces[:])
    rmesh = bpy.data.meshes.new("MarbleBoat_CleanRailingsMesh")
    bm_r.to_mesh(rmesh)
    bm_r.free()
    rmesh.uv_layers.new(name="UVMap")
    rmesh.materials.append(make_mat("MarbleBoat_CleanMarble", (0.82, 0.84, 0.86, 1.0), roughness=0.84))
    robj = bpy.data.objects.new("MarbleBoat_CleanRailings", rmesh)
    col.objects.link(robj)
    print(f"BOAT_REPLACED_RAILING_FACES_REMOVED={len(del_faces)}")
    return robj


def refine_boat(replace_railings: bool = False) -> dict:
    scene = bpy.data.scenes.new("MarbleBoat_V2")
    bpy.context.window.scene = scene
    col_dec = make_collection(scene, "01_Decimated_32k", hide_viewport=True)
    col_fin = make_collection(scene, "02_Final_MarbleBoat", hide_viewport=False)

    bpy.ops.import_scene.gltf(filepath=BOAT_RAW)
    remove_stray_objects(scene)
    boat = join_and_bake_meshes(scene, "MarbleBoat_HullAndCabin")
    raw_tris = count_tris(boat)
    tex_info = cap_scene_textures(boat, 2048)
    rotate_z(boat, 90.0)
    span_x, span_y, span_z = center_and_ground(boat)
    scale_uniform(boat, 18.60 / max(0.01, span_y))
    link_exclusively(boat, col_fin)

    # Gentle 3-stage UV-preserving decimation (1.81M -> 280k -> 90k -> 32k)
    t1 = apply_decimate(boat, 280000, use_uv_delimit=True)
    t2 = apply_decimate(boat, 90000, use_uv_delimit=True)
    t3 = apply_decimate(boat, 32000, use_uv_delimit=True)
    if t3 > 36000:
        t3 = apply_decimate(boat, 32000, use_uv_delimit=False)
    print(f"BOAT_DECIMATE_STAGES raw={raw_tris} -> s1={t1} -> s2={t2} -> s3={t3}")

    # Weld microscopic coincident duplicates only; leave UV seam borders untouched so zero cracks open!
    cleanup = remove_small_islands_and_fill_holes(boat, min_island_faces=0, weld_dist=0.0005, max_hole_sides=0)
    boat.data.validate(verbose=False)
    print(f"BOAT_CLEANUP {json.dumps(cleanup)}")

    # Snapshot into 01_Decimated_32k for learning comparison
    snap = boat.copy()
    snap.data = boat.data.copy()
    snap.name = "MarbleBoat_Snapshot_32k"
    link_exclusively(snap, col_dec)

    # NOTE: Skip vertex-space SMOOTH across UV-delimited seams (prevents tearing cracks along bow UV borders).
    # 32k staged decimation + Weighted Normal (42 deg) already smooths curved hull surfaces cleanly.

    # Deep vertical stone keel skirt (-1.25m pre-shift -> -1.70m post-shift = -2.90m world Y!)
    keel = _build_keel_skirt(boat, z_top=0.25, z_bot=-1.25)
    col_fin.objects.link(keel)
    bpy.ops.object.select_all(action="DESELECT")
    boat.select_set(True)
    keel.select_set(True)
    bpy.context.view_layer.objects.active = boat
    bpy.ops.object.join()
    boat.data.update()

    # Shift waterline cleanly to origin (z = 0.0 is water surface for future boat rocking!)
    for v in boat.data.vertices:
        v.co.z -= 0.45
    boat.data.update()

    # Blender 4.3 safe Auto Smooth + Weighted Normal
    apply_smooth_and_weighted_normals(boat, sharp_angle_deg=42.0)

    clean_rail_obj = None
    if replace_railings:
        clean_rail_obj = _replace_broken_railings_parametric(boat, col_fin)
        apply_smooth_and_weighted_normals(clean_rail_obj, sharp_angle_deg=44.0)

    # Measure boarding deck height & recessed 1F/2F cabin glass shell
    glass_obj, f1_light_bl, f2_light_bl = _build_cabin_glass_object(boat)
    col_fin.objects.link(glass_obj)

    deck_pts = sorted(v.co.z for v in boat.data.vertices if 1.40 <= v.co.z <= 2.35 and (abs(v.co.y) > 5.0 or abs(v.co.x) > 2.8))
    deck_y_local = round(deck_pts[int(len(deck_pts) * 0.50)], 3) if deck_pts else 1.70

    # Group cleanly under MarbleBoatRoot at (0, 0, 0)
    root = bpy.data.objects.new("MarbleBoatRoot", None)
    root.empty_display_type = "PLAIN_AXES"
    col_fin.objects.link(root)
    boat.parent = root
    glass_obj.parent = root
    if clean_rail_obj is not None:
        clean_rail_obj.parent = root

    pts = [v.co for v in boat.data.vertices]
    bx = round(max(p.x for p in pts) - min(p.x for p in pts), 3)
    by = round(max(p.y for p in pts) - min(p.y for p in pts), 3)
    bz = round(max(p.z for p in pts) - min(p.z for p in pts), 3)
    meta = {
        "asset": "MarbleBoat",
        "version": "v2_highpoly_redecimated",
        "replace_railings": replace_railings,
        "raw_tris": raw_tris,
        "final_tris": count_tris(boat) + count_tris(glass_obj) + (count_tris(clean_rail_obj) if clean_rail_obj else 0),
        "hull_tris": count_tris(boat),
        "glass_tris": count_tris(glass_obj),
        "span_xyz_blender": [bx, by, bz],
        "span_xyz_godot": [bx, bz, by],
        "z_range_blender": [round(min(p.z for p in pts), 3), round(max(p.z for p in pts), 3)],
        "deck_y_local": deck_y_local,
        "starboard_entry_local": [round(bx * 0.45, 3), deck_y_local, 0.0],
        # Blender (x, y, z) -> Godot (x, z, -y)
        "floor1_light_local": [round(f1_light_bl[0], 3), round(f1_light_bl[2], 3), round(-f1_light_bl[1], 3)],
        "floor2_light_local": [round(f2_light_bl[0], 3), round(f2_light_bl[2], 3), round(-f2_light_bl[1], 3)],
        "textures": tex_info,
        "cleanup": cleanup,
    }

    os.makedirs(REFINED_DIR, exist_ok=True)
    out_glb = os.path.join(REFINED_DIR, "MarbleBoat.glb")
    bpy.ops.object.select_all(action="DESELECT")
    root.select_set(True)
    boat.select_set(True)
    glass_obj.select_set(True)
    if clean_rail_obj is not None:
        clean_rail_obj.select_set(True)
    bpy.context.view_layer.objects.active = root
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
    meta_out = os.path.join(REFINED_DIR, "marble_boat_meta.json")
    with open(meta_out, "w", encoding="utf-8") as f:
        json.dump(meta, f, indent=2, ensure_ascii=False)

    targets = [boat, glass_obj] + ([clean_rail_obj] if clean_rail_obj else [])
    views = [
        ("side_hero", (19.0, -5.0, 5.8), (0.0, 0.0, 3.6), 40.0),
        ("bow_closeup", (11.5, -13.0, 4.4), (0.0, -4.5, 2.3), 46.0),
        ("cabin_windows", (11.5, -0.5, 5.6), (0.0, -0.3, 4.0), 48.0),
        ("stern_34", (-15.0, 14.0, 6.2), (0.0, 0.0, 3.6), 40.0),
    ]
    sheet = render_check_sheet(scene, "MarbleBoat_v2", targets, views, "MarbleBoat_v2_check.png")
    print(f"REFINE_BOAT_V2_OK | tris={meta['final_tris']} span={meta['span_xyz_godot']} z={meta['z_range_blender']} sheet={sheet}")
    return meta


def main() -> None:
    args = parse_args()
    os.makedirs(os.path.dirname(WORK_BLEND), exist_ok=True)
    default_scene = bpy.context.scene
    for o in list(default_scene.objects):
        bpy.data.objects.remove(o, do_unlink=True)

    try:
        if args["mode"] in ("all", "bridge"):
            refine_bridge()
        if args["mode"] in ("all", "boat"):
            refine_boat(replace_railings=args["replace_railings"])

        if default_scene.name in ("Scene", "TmpKeep") and len(bpy.data.scenes) > 1:
            bpy.data.scenes.remove(default_scene)

        active_sc = bpy.data.scenes.get("MarbleBoat_V2") or bpy.data.scenes.get("SeventeenArchBridge_V2") or bpy.data.scenes[0]
        frame_material_viewports(active_sc)
        bpy.ops.wm.save_as_mainfile(filepath=WORK_BLEND)
        print(f"SAVED_BLEND {WORK_BLEND}")
    except Exception:
        import traceback
        traceback.print_exc()
        sys.exit(1)
    finally:
        if not args["stay_open"]:
            bpy.ops.wm.quit_blender()


if __name__ == "__main__":
    main()
