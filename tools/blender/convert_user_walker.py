"""Headless Blender 4.3.2 pipeline converting the user's 1.96M-face OBJ into a
game-ready, rigged, PBR-textured, animated glTF 2.0 character (winter_walker.glb).

Pipeline:
1. Imports 97b8fd4b985686dd0d6bb34796112bf4.obj (from raw_user_model/.gdignore).
2. Rotates 180 deg around Z so Front (-Y) faces +Y in Blender (-Z forward in Godot).
3. Grounds bottom strictly to z = 0.0, centers spine/head at (0, 0), scales height to 1.75m.
4. Welds UV-seam duplicate vertices (bmesh remove_doubles) preserving UVs + recalculates normals.
5. Splits head/face (z > 1.47) from body so Decimate preserves high facial fidelity (~6.5K tris head +
   ~19.5K tris body = ~26K total tris) without tearing delicate facial features.
6. Downscales and embeds all 4 PBR maps (Base Color 1536px sRGB, Metallic/Roughness/Normal 1024px)
   with double-sided silk cloth support (use_backface_culling = False).
7. Rigs an 18-bone humanoid Armature (Skeleton3D) with smooth zone-masked cloth/hair weights and
   two looping NLA animations: Idle (2.40s) and Walk (0.95s).
8. Exports D:\godot\颐和园\assets\models\characters\winter_walker.glb.

Run via:
    D:\Blender\blender.exe --background --python D:\godot\颐和园\tools\blender\convert_user_walker.py
"""

import math
import os
import statistics
import tempfile
import bpy
import bmesh
from mathutils import Euler, Vector

RAW_DIR = r"D:\godot\颐和园\assets\models\characters\raw_user_model"
OBJ_PATH = os.path.join(RAW_DIR, "97b8fd4b985686dd0d6bb34796112bf4.obj")
OUT_GLB = r"D:\godot\颐和园\assets\models\characters\winter_walker.glb"
DIAG_DIR = r"C:\Users\fuyuhao\.gemini\antigravity\brain\e173e93a-bb00-4927-9e42-c401ab898723\scratch\user_model_final"

TARGET_HEIGHT = 1.75
HEAD_SPLIT_Z = 1.47
HEAD_TARGET_TRIS = 6500
BODY_TARGET_TRIS = 19500
FPS = 40  # Exact integer frames: 96 frames = 2.40s Idle, 38 frames = 0.95s Walk


def smoothstep(edge0, edge1, x):
    if edge1 <= edge0:
        return 1.0 if x >= edge1 else 0.0
    t = max(0.0, min(1.0, (x - edge0) / (edge1 - edge0)))
    return t * t * (3.0 - 2.0 * t)


def resize_texture_temp(src_path, max_dim, tmp_dir, out_name):
    img = bpy.data.images.load(src_path)
    w, h = img.size[0], img.size[1]
    if max(w, h) > max_dim:
        scale = max_dim / float(max(w, h))
        nw = max(64, int(round(w * scale)))
        nh = max(64, int(round(h * scale)))
        img.scale(nw, nh)
    dst_path = os.path.join(tmp_dir, out_name)
    img.filepath_raw = dst_path
    img.file_format = "JPEG"
    bpy.context.scene.render.image_settings.file_format = "JPEG"
    bpy.context.scene.render.image_settings.quality = 88
    img.save()
    bpy.data.images.remove(img)
    return dst_path


def decimate_piece(obj, target_tris):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    cur_polys = max(1, len(obj.data.polygons))
    ratio = min(1.0, float(target_tris) / float(cur_polys))
    if ratio < 0.995:
        dec = obj.modifiers.new(name="DecimateCollapse", type="DECIMATE")
        dec.decimate_type = "COLLAPSE"
        dec.ratio = ratio
        dec.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=dec.name)
    bpy.ops.object.shade_smooth()


def compute_zone_weights(co):
    x, y, z = co.x, co.y, co.z
    w = {}

    def add_w(bone, amt):
        if amt > 1e-5:
            w[bone] = w.get(bone, 0.0) + amt

    # 1. Head, crown & trailing hair locks (z > 1.46 OR rear hair plume z > 0.98, y < -0.10, |x| < 0.30)
    is_rear_hair = (z > 0.98 and y < -0.095 and abs(x) < 0.30)
    if z > 1.46 or is_rear_hair:
        if z >= 1.52:
            # Face & hair bun
            hair_tip_blend = smoothstep(-0.08, -0.26, y) * smoothstep(1.62, 1.48, z)
            add_w("head", 1.0 - hair_tip_blend * 0.45)
            add_w("neck", hair_tip_blend * 0.25)
            add_w("chest", hair_tip_blend * 0.20)
        elif z >= 1.42:
            # Neck transition
            t_head = smoothstep(1.42, 1.53, z)
            add_w("head", t_head * 0.85)
            add_w("neck", 0.55)
            add_w("chest", (1.0 - t_head) * 0.60)
        else:
            # Trailing lower hair tips sway softly with chest/spine rather than arms
            t_upper = smoothstep(1.00, 1.42, z)
            add_w("head", t_upper * 0.35)
            add_w("neck", t_upper * 0.20)
            add_w("chest", 0.45 + 0.30 * t_upper)
            add_w("spine", (1.0 - t_upper) * 0.40)

    # 2. Arms & wide flowing silk sleeves (outside central torso width |x| > 0.135, z in [0.46, 1.46])
    elif z >= 0.48 and abs(x) > 0.135 and not (z < 0.86 and abs(x) < 0.22):
        sname = "l" if x < 0.0 else "r"
        # Smooth blend from torso/hips into sleeve so sleeve drape near waist stays anchored cleanly
        sleeve_lat = smoothstep(0.135, 0.24, abs(x))
        # Along arm from shoulder (z~1.37) -> elbow (1.15) -> hand (0.94) -> trailing cuff (0.50)
        w_sh = smoothstep(1.22, 1.40, z)
        w_el = smoothstep(0.98, 1.18, z) * (1.0 - smoothstep(1.18, 1.38, z))
        w_hd = 1.0 - smoothstep(0.95, 1.15, z)

        arm_w = {}
        arm_w[f"upper_arm_{sname}"] = w_sh * 0.65 + w_el * 0.55
        arm_w[f"lower_arm_{sname}"] = w_el * 0.45 + w_hd * 0.65
        arm_w[f"hand_{sname}"] = w_hd * 0.35
        arm_w["chest"] = w_sh * 0.35

        # Blend lower trailing sleeve ribbons smoothly toward spine/hips near waist level
        low_anchor = smoothstep(0.82, 0.52, z) * 0.35
        torso_bone = "chest" if z > 1.16 else ("spine" if z > 0.94 else "hips")
        torso_amt = (1.0 - sleeve_lat) + low_anchor

        for b, amt in arm_w.items():
            add_w(b, amt * (1.0 - torso_amt))
        add_w(torso_bone, torso_amt)

    # 3. Central Torso (z in [0.90, 1.46])
    elif z >= 0.90:
        if z >= 1.18:
            t_ch = smoothstep(1.16, 1.28, z)
            add_w("chest", t_ch)
            add_w("spine", 1.0 - t_ch)
        else:
            t_sp = smoothstep(0.90, 1.08, z)
            add_w("spine", t_sp)
            add_w("hips", 1.0 - t_sp)

    # 4. Lower Dress, Flowing Skirt Train & Stepping Legs (z < 0.90)
    else:
        # Smooth, cliff-free gradient weights; topological Laplacian smoothing handles skirt continuity
        outer_flare = smoothstep(0.24, 0.44, abs(x)) * 0.72
        hip_top_hold = smoothstep(0.68, 0.90, z)
        hip_total = min(0.86, max(outer_flare, hip_top_hold))

        leg_total = 1.0 - hip_total
        add_w("hips", hip_total)

        # Constant smooth midline cross-fade across left/right legs & skirt (no vertical jump)
        mid_soft = 0.085
        w_r = smoothstep(-mid_soft, mid_soft, x)
        w_l = 1.0 - w_r

        # Vertical chain along thigh (0.90->0.48), shin (0.48->0.10), foot (<0.10)
        if z >= 0.46:
            t_th = smoothstep(0.42, 0.54, z)
            add_w("thigh_l", leg_total * w_l * t_th)
            add_w("shin_l", leg_total * w_l * (1.0 - t_th))
            add_w("thigh_r", leg_total * w_r * t_th)
            add_w("shin_r", leg_total * w_r * (1.0 - t_th))
        elif z >= 0.11:
            t_sh = smoothstep(0.08, 0.16, z)
            add_w("shin_l", leg_total * w_l * t_sh)
            add_w("foot_l", leg_total * w_l * (1.0 - t_sh))
            add_w("shin_r", leg_total * w_r * t_sh)
            add_w("foot_r", leg_total * w_r * (1.0 - t_sh))
        else:
            add_w("foot_l", leg_total * w_l)
            add_w("foot_r", leg_total * w_r)

    # Normalize strictly to 1.0
    total = sum(w.values())
    if total <= 1e-6:
        return {"hips": 1.0}
    return {b: amt / total for b, amt in w.items()}


def run_conversion():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.wm.obj_import(filepath=OBJ_PATH)
    objs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    obj = objs[0]
    raw_tris = len(obj.data.polygons)

    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    # Orient Front (-Y) -> +Y in Blender so glTF Y-up export faces -Z forward in Godot!
    obj.rotation_euler = (0.0, 0.0, math.pi)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    verts = obj.data.vertices
    min_z = min(v.co.z for v in verts)
    max_z = max(v.co.z for v in verts)
    scale_f = TARGET_HEIGHT / max(0.001, max_z - min_z)

    # Robust core centering using head & feet medians (unaffected by billowing rear sleeves/hair)
    head_pts = [v.co for v in verts if (v.co.z - min_z) * scale_f > 1.54]
    foot_pts = [v.co for v in verts if (v.co.z - min_z) * scale_f < 0.14]
    cx = statistics.median([p.x for p in head_pts])
    cy = statistics.median([p.y for p in foot_pts])

    for v in verts:
        v.co.x = (v.co.x - cx) * scale_f
        v.co.y = (v.co.y - cy) * scale_f
        v.co.z = (v.co.z - min_z) * scale_f
    obj.data.update()

    # Weld UV-seam split duplicate vertices while preserving loop UVs, then fix face winding
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.00015)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(obj.data)
    bm.free()
    welded_tris = len(obj.data.polygons)

    # Separate head/crown (z > HEAD_SPLIT_Z) cleanly so Decimate keeps high facial triangle density
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_mode(type="FACE")
    bpy.ops.mesh.select_all(action="DESELECT")
    bpy.ops.object.mode_set(mode="OBJECT")

    for p in obj.data.polygons:
        if p.center.z > HEAD_SPLIT_Z:
            p.select = True

    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.separate(type="SELECTED")
    bpy.ops.object.mode_set(mode="OBJECT")

    pieces = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    pieces.sort(key=lambda o: max((v.co.z for v in o.data.vertices), default=0.0))
    body_obj = pieces[0]
    head_obj = pieces[-1]

    print(f"Split pieces: body_raw={len(body_obj.data.polygons)}, head_raw={len(head_obj.data.polygons)}")
    decimate_piece(body_obj, BODY_TARGET_TRIS)
    decimate_piece(head_obj, HEAD_TARGET_TRIS)

    # Re-join into one clean cohesive mesh & weld only the exact cut seam ring
    bpy.ops.object.select_all(action="DESELECT")
    body_obj.select_set(True)
    head_obj.select_set(True)
    bpy.context.view_layer.objects.active = body_obj
    bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    obj.name = "WinterWalker"
    obj.data.name = "WinterWalkerMesh"

    bm2 = bmesh.new()
    bm2.from_mesh(obj.data)
    seam_verts = [v for v in bm2.verts if abs(v.co.z - HEAD_SPLIT_Z) < 0.015]
    if seam_verts:
        bmesh.ops.remove_doubles(bm2, verts=seam_verts, dist=0.0005)
    bmesh.ops.recalc_face_normals(bm2, faces=bm2.faces)
    bm2.to_mesh(obj.data)
    bm2.free()

    bpy.ops.object.shade_smooth()
    final_tris = sum(max(1, len(p.vertices) - 2) for p in obj.data.polygons)
    print(f"DECIMATE_STATS raw_tris={raw_tris} welded_tris={welded_tris} final_tris={final_tris}")

    # ------------------------------------------------------------------
    # Downscale & bind all 4 PBR maps cleanly (double-sided for silk sleeves)
    # ------------------------------------------------------------------
    tmp_dir = tempfile.mkdtemp(prefix="yiheyuan_walker_tex_")
    tex_col_path = resize_texture_temp(os.path.join(RAW_DIR, "texture_pbr_20260108.jpeg"), 1536, tmp_dir, "walker_col.jpg")
    tex_met_path = resize_texture_temp(os.path.join(RAW_DIR, "texture_pbr_20260108_metallic.jpeg"), 1024, tmp_dir, "walker_met.jpg")
    tex_rgh_path = resize_texture_temp(os.path.join(RAW_DIR, "texture_pbr_20260108_roughness.jpeg"), 1024, tmp_dir, "walker_rgh.jpg")
    tex_nor_path = resize_texture_temp(os.path.join(RAW_DIR, "texture_pbr_20260108_normal.jpeg"), 1024, tmp_dir, "walker_nor.jpg")

    mat = obj.data.materials[0] if obj.data.materials else bpy.data.materials.new("WinterWalkerMat")
    if not obj.data.materials:
        obj.data.materials.append(mat)
    mat.name = "WinterWalkerMat"
    mat.use_nodes = True
    mat.use_backface_culling = False  # Exports doubleSided=true for flowing silk sleeves/hair!

    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    def load_tex_node(fpath, colorspace):
        im = bpy.data.images.load(fpath)
        im.colorspace_settings.name = colorspace
        n = nt.nodes.new("ShaderNodeTexImage")
        n.image = im
        return n

    n_col = load_tex_node(tex_col_path, "sRGB")
    n_met = load_tex_node(tex_met_path, "Non-Color")
    n_rgh = load_tex_node(tex_rgh_path, "Non-Color")
    n_nor = load_tex_node(tex_nor_path, "Non-Color")
    nmap = nt.nodes.new("ShaderNodeNormalMap")
    nmap.inputs["Strength"].default_value = 0.65

    nt.links.new(n_col.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(n_met.outputs["Color"], bsdf.inputs["Metallic"])
    nt.links.new(n_rgh.outputs["Color"], bsdf.inputs["Roughness"])
    nt.links.new(n_nor.outputs["Color"], nmap.inputs["Color"])
    nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])

    # ------------------------------------------------------------------
    # Build 18-bone Humanoid Armature + Smooth Zone-Masked Weights
    # ------------------------------------------------------------------
    arm_data = bpy.data.armatures.new("WinterWalkerArmature")
    arm_obj = bpy.data.objects.new("Armature", arm_data)
    bpy.context.collection.objects.link(arm_obj)

    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_data.edit_bones

    bone_defs = [
        ("hips",        (0.0, 0.00, 0.90),   (0.0, 0.00, 1.02),   None,          False),
        ("spine",       (0.0, 0.00, 1.02),   (0.0, 0.00, 1.18),   "hips",        True),
        ("chest",       (0.0, 0.00, 1.18),   (0.0, 0.00, 1.41),   "spine",       True),
        ("neck",        (0.0, 0.00, 1.41),   (0.0, 0.01, 1.50),   "chest",       True),
        ("head",        (0.0, 0.01, 1.50),   (0.0, 0.02, 1.72),   "neck",        True),

        ("upper_arm_l", (-0.145, -0.01, 1.365), (-0.215, 0.005, 1.15), "chest",      False),
        ("lower_arm_l", (-0.215, 0.005, 1.15),  (-0.245, 0.035, 0.94), "upper_arm_l",True),
        ("hand_l",      (-0.245, 0.035, 0.94),  (-0.260, 0.055, 0.83), "lower_arm_l",True),

        ("upper_arm_r", (0.145, -0.01, 1.365),  (0.215, 0.005, 1.15),  "chest",      False),
        ("lower_arm_r", (0.215, 0.005, 1.15),   (0.245, 0.035, 0.94),  "upper_arm_r",True),
        ("hand_r",      (0.245, 0.035, 0.94),   (0.260, 0.055, 0.83),  "lower_arm_r",True),

        ("thigh_l",     (-0.085, 0.01, 0.88),   (-0.085, 0.035, 0.48), "hips",       False),
        ("shin_l",      (-0.085, 0.035, 0.48),  (-0.075, 0.025, 0.10), "thigh_l",    True),
        ("foot_l",      (-0.075, 0.025, 0.10),  (-0.075, 0.145, 0.02), "shin_l",     True),

        ("thigh_r",     (0.085, 0.01, 0.88),    (0.085, 0.035, 0.48),  "hips",       False),
        ("shin_r",      (0.085, 0.035, 0.48),   (0.075, 0.025, 0.10),  "thigh_r",    True),
        ("foot_r",      (0.075, 0.025, 0.10),   (0.075, 0.145, 0.02),  "shin_r",     True),
    ]

    bmap = {}
    for bname, hd, tl, par_name, conn in bone_defs:
        b = eb.new(bname)
        b.head = Vector(hd)
        b.tail = Vector(tl)
        b.use_deform = True
        if par_name is not None:
            b.parent = bmap[par_name]
            b.use_connect = conn
        bmap[bname] = b

    bpy.ops.object.mode_set(mode="OBJECT")

    obj.parent = arm_obj
    mod = obj.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm_obj

    vgroups = {bname: obj.vertex_groups.new(name=bname) for bname, _, _, _, _ in bone_defs}
    verts_list = obj.data.vertices
    n_verts = len(verts_list)
    vert_z = [v.co.z for v in verts_list]
    vert_weights = [compute_zone_weights(v.co) for v in verts_list]

    adj = [[] for _ in range(n_verts)]
    for e in obj.data.edges:
        v0, v1 = e.vertices[0], e.vertices[1]
        adj[v0].append(v1)
        adj[v1].append(v0)

    # 8 iterations of topological Laplacian weight smoothing on z < 0.90 to eliminate skirt hem spikes
    for _ in range(8):
        next_weights = list(vert_weights)
        for idx in range(n_verts):
            if vert_z[idx] >= 0.90 or not adj[idx]:
                continue
            nbrs = adj[idx]
            inv_n = 1.0 / len(nbrs)
            accum = {}
            for bname, wval in vert_weights[idx].items():
                accum[bname] = wval * 0.5
            for nb in nbrs:
                for bname, wval in vert_weights[nb].items():
                    accum[bname] = accum.get(bname, 0.0) + wval * 0.5 * inv_n
            tot = sum(accum.values())
            if tot > 1e-6:
                next_weights[idx] = {b: w / tot for b, w in accum.items()}
        vert_weights = next_weights

    # Keep top 4 influences per vertex (matches GPU/glTF skinning limit cleanly) & renormalize
    for idx, wdict in enumerate(vert_weights):
        items = sorted(((b, w) for b, w in wdict.items() if w > 1e-5), key=lambda kv: -kv[1])[:4]
        tot = sum(w for _, w in items)
        if tot <= 1e-6:
            vgroups["hips"].add([idx], 1.0, "REPLACE")
        else:
            for bname, weight in items:
                vgroups[bname].add([idx], weight / tot, "REPLACE")

    # ------------------------------------------------------------------
    # Author 2 Graceful Looping NLA Animations: Idle (2.40s) & Walk (0.95s)
    # ------------------------------------------------------------------
    bpy.context.scene.render.fps = FPS
    arm_obj.animation_data_create()

    def key_bone(bname, rot_deg, loc, fr):
        pb = arm_obj.pose.bones[bname]
        pb.rotation_mode = "XYZ"
        pb.rotation_euler = Euler((math.radians(rot_deg[0]), math.radians(rot_deg[1]), math.radians(rot_deg[2])), "XYZ")
        pb.location = Vector(loc)
        pb.keyframe_insert(data_path="rotation_euler", frame=fr)
        if loc != (0.0, 0.0, 0.0) or bname == "hips":
            pb.keyframe_insert(data_path="location", frame=fr)

    # 1. Idle (gentle xianxia poised breathing)
    idle_act = bpy.data.actions.new(name="Idle")
    arm_obj.animation_data.action = idle_act
    idle_frames = 96
    for i in range(25):
        fr = int(round((i / 24.0) * idle_frames))
        t = (i / 24.0) * math.tau
        br = math.sin(t)
        sw = math.sin(t * 0.5)
        key_bone("hips", (0.0, sw * 0.6, 0.0), (sw * 0.004, -0.032 + br * 0.003, 0.0), fr)
        key_bone("spine", (br * 1.0, 0.0, 0.0), (0, 0, 0), fr)
        key_bone("chest", (br * 1.4, 0.0, 0.0), (0, 0, 0), fr)
        key_bone("neck", (-br * 0.6, 0.0, 0.0), (0, 0, 0), fr)
        key_bone("head", (-br * 0.8, sw * 1.2, 0.0), (0, 0, 0), fr)
        key_bone("upper_arm_l", (br * 1.0, 0.0, 2.0 + br * 0.8), (0, 0, 0), fr)
        key_bone("lower_arm_l", (3.0 + br * 1.5, 0.0, 0.0), (0, 0, 0), fr)
        key_bone("upper_arm_r", (br * 1.0, 0.0, -2.0 - br * 0.8), (0, 0, 0), fr)
        key_bone("lower_arm_r", (3.0 + br * 1.5, 0.0, 0.0), (0, 0, 0), fr)
        for s in ["l", "r"]:
            key_bone(f"thigh_{s}", (0.0, 0.0, 0.0), (0, 0, 0), fr)
            key_bone(f"shin_{s}", (0.0, 0.0, 0.0), (0, 0, 0), fr)
            key_bone(f"foot_{s}", (0.0, 0.0, 0.0), (0, 0, 0), fr)

    # 2. Walk (natural winter stroll: Y_local hip dip keeps stance shoe grounded; clear swing-phase knee lift)
    walk_act = bpy.data.actions.new(name="Walk")
    arm_obj.animation_data.action = walk_act
    walk_frames = 38
    for i in range(20):
        fr = int(round((i / 19.0) * walk_frames))
        ph = (i / 19.0) * math.tau
        # Bones pointing +Z_world have +Y_local = vertical UP! Lower pelvis -0.036 at mid-stance down to -0.068 at splay
        bob_y = -0.036 - 0.032 * (1.0 - abs(math.cos(ph)))
        pelvis_yaw = math.sin(ph) * 4.5
        pelvis_roll = math.sin(ph) * 2.2
        key_bone("hips", (1.4, pelvis_yaw, pelvis_roll), (0.0, bob_y, 0.0), fr)
        key_bone("spine", (1.6, -pelvis_yaw * 0.50, -pelvis_roll * 0.45), (0, 0, 0), fr)
        key_bone("chest", (1.4 + math.cos(ph * 2.0) * 0.8, -pelvis_yaw * 0.75, -pelvis_roll * 0.55), (0, 0, 0), fr)
        key_bone("neck", (-1.4, 0.0, 0.0), (0, 0, 0), fr)
        key_bone("head", (-1.6, pelvis_yaw * 0.30, 0.0), (0, 0, 0), fr)

        for sname, s_ph in [("l", ph), ("r", ph + math.pi)]:
            sw = math.sin(s_ph)
            thigh_x = sw * 18.0
            swing_lift = max(0.0, math.cos(s_ph + 0.45))
            stance_cushion = max(0.0, -math.cos(s_ph - 0.5)) * 4.0
            knee_bend = 4.0 + swing_lift * 34.0 + max(0.0, -sw) * 6.0 + stance_cushion
            foot_pitch = sw * 15.0 + swing_lift * 12.0 - max(0.0, -sw) * 5.0
            key_bone(f"thigh_{sname}", (thigh_x, 0.0, 0.0), (0, 0, 0), fr)
            key_bone(f"shin_{sname}", (-knee_bend, 0.0, 0.0), (0, 0, 0), fr)
            key_bone(f"foot_{sname}", (foot_pitch, 0.0, 0.0), (0, 0, 0), fr)

        arm_l = -math.sin(ph) * 15.0
        arm_r = math.sin(ph) * 15.0
        key_bone("upper_arm_l", (arm_l, 0.0, 3.0), (0, 0, 0), fr)
        key_bone("lower_arm_l", (7.0 + max(0.0, arm_l) * 0.55, 0.0, 0.0), (0, 0, 0), fr)
        key_bone("hand_l", (0.0, 0.0, 0.0), (0, 0, 0), fr)
        key_bone("upper_arm_r", (arm_r, 0.0, -3.0), (0, 0, 0), fr)
        key_bone("lower_arm_r", (7.0 + max(0.0, arm_r) * 0.55, 0.0, 0.0), (0, 0, 0), fr)
        key_bone("hand_r", (0.0, 0.0, 0.0), (0, 0, 0), fr)

    arm_obj.animation_data.action = None

    arm_obj.animation_data.action = None
    for act, end_fr in [(idle_act, idle_frames), (walk_act, walk_frames)]:
        track = arm_obj.animation_data.nla_tracks.new()
        track.name = act.name
        strip = track.strips.new(act.name, 0, act)
        strip.action_frame_start = 0
        strip.action_frame_end = end_fr

    # Reset pose to rest & export GLB
    for pb in arm_obj.pose.bones:
        pb.location = Vector((0.0, 0.0, 0.0))
        pb.rotation_euler = Euler((0.0, 0.0, 0.0), "XYZ")

    # Export clean static Mixamo-ready FBX inside .gdignore'd RAW_DIR
    mixamo_fbx = os.path.join(RAW_DIR, "winter_walker_for_mixamo.fbx")
    tmp_meshes = []
    for o in list(bpy.data.objects):
        if o.type == "MESH":
            mc = o.copy()
            mc.data = o.data.copy()
            mc.parent = None
            mc.matrix_world = o.matrix_world.copy()
            mc.modifiers.clear()
            mc.vertex_groups.clear()
            bpy.context.scene.collection.objects.link(mc)
            tmp_meshes.append(mc)
    bpy.ops.object.select_all(action="DESELECT")
    for mc in tmp_meshes:
        mc.select_set(True)
    if tmp_meshes:
        bpy.context.view_layer.objects.active = tmp_meshes[0]
        bpy.ops.export_scene.fbx(
            filepath=mixamo_fbx,
            use_selection=True,
            object_types={"MESH"},
            axis_forward="-Z",
            axis_up="Y",
            apply_scale_options="FBX_SCALE_ALL",
            path_mode="COPY",
            embed_textures=True,
        )
    for mc in tmp_meshes:
        data_ref = mc.data
        bpy.data.objects.remove(mc, do_unlink=True)
        bpy.data.meshes.remove(data_ref, do_unlink=True)

    os.makedirs(os.path.dirname(OUT_GLB), exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=OUT_GLB,
        export_format="GLB",
        use_selection=False,
        export_yup=True,
        export_apply=False,
        export_animations=True,
        export_animation_mode="NLA_TRACKS",
        export_def_bones=True,
        export_skins=True,
        export_materials="EXPORT",
        export_image_format="JPEG",
        export_jpeg_quality=88,
    )
    glb_mb = os.path.getsize(OUT_GLB) / (1024.0 * 1024.0)
    print(f"EXPORTED {OUT_GLB} ({glb_mb:.2f} MB)")

    # Diagnostic front/back/side renders (saved to brain scratch, never assets/)
    os.makedirs(DIAG_DIR, exist_ok=True)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE_NEXT"
    scene.render.resolution_x = 640
    scene.render.resolution_y = 640
    world = bpy.data.worlds.new("DiagW")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.42, 0.48, 0.56, 1.0)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 1.2
    scene.world = world
    ld = bpy.data.lights.new("Sun", type="SUN")
    ld.energy = 2.8
    lo = bpy.data.objects.new("Sun", ld)
    lo.rotation_euler = (-0.6, 0.2, 0.3)
    scene.collection.objects.link(lo)
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    scene.collection.objects.link(cam)
    scene.camera = cam

    for lbl, cpos, tgt in [
        ("final_front", Vector((0, 2.75, 1.02)), Vector((0, 0, 0.92))),
        ("final_back", Vector((0, -2.75, 1.02)), Vector((0, 0, 0.92))),
        ("final_face", Vector((0, 1.05, 1.56)), Vector((0, 0, 1.56))),
        ("final_side", Vector((2.75, 0, 1.02)), Vector((0, 0, 0.92))),
    ]:
        cam.location = cpos
        cam.rotation_euler = (tgt - cpos).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.join(DIAG_DIR, f"{lbl}.png")
        bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    run_conversion()
