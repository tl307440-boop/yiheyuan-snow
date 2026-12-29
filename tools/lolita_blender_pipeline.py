"""
LolitaPlayer Blender 4.3.2 Asset Pipeline
- Cleans decoded Tripo GLB (removes stray Icosphere, normalizes to 1.58m tall, grounded at Z=0, facing +Y_blender / -Z_godot)
- Maps and normalizes 4 actions (Idle, Walk, Run, Look_Around) into NLA tracks
- Strips forward root motion on Walk & Run for clean In-Place Godot CharacterBody3D control
- Adds conservative secondary bone chains (Hair_L_01..03, Hair_R_01..03, 8x Skirt_*, Ribbon_L_01, Ribbon_R_01)
- Exports D:/godot/颐和园/assets/models/characters/LolitaPlayer.glb
- Renders studio turnaround, face/outfit closeup, rig overlay preview, 4x4 animation contact sheet, and turntable frames
"""

import math
import os
import subprocess
import sys
import bpy
from mathutils import Euler, Matrix, Vector

INPUT_GLB = r"D:\godot\颐和园\assets\models\characters\raw_lolita\LolitaPlayer_decoded.glb"
OUTPUT_GLB = r"D:\godot\颐和园\assets\models\characters\LolitaPlayer.glb"
RENDER_DIR = r"C:\Users\fuyuhao\.gemini\antigravity\brain\a084ad64-821e-46a9-84a8-1f6881101dbd\scratch\blender_renders"

TARGET_HEIGHT = 1.58
ARM_BONE_PREFIXES = (
    "mixamorig:LeftShoulder", "mixamorig:LeftArm", "mixamorig:LeftForeArm", "mixamorig:LeftHand",
    "mixamorig:RightShoulder", "mixamorig:RightArm", "mixamorig:RightForeArm", "mixamorig:RightHand",
    "mixamorig:LeftLeg", "mixamorig:LeftFoot", "mixamorig:LeftToe",
    "mixamorig:RightLeg", "mixamorig:RightFoot", "mixamorig:RightToe",
)


def smoothstep(edge0: float, edge1: float, x: float) -> float:
    if edge0 == edge1:
        return 0.0
    t = max(0.0, min(1.0, (x - edge0) / (edge1 - edge0)))
    return t * t * (3.0 - 2.0 * t)


def clear_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def remove_stray_objects() -> None:
    for obj in list(bpy.data.objects):
        if obj.type == "MESH" and obj.name.lower().startswith("icosphere"):
            mesh_data = obj.data
            bpy.data.objects.remove(obj, do_unlink=True)
            if mesh_data and mesh_data.users == 0:
                bpy.data.meshes.remove(mesh_data)


def normalize_transform_and_ground(arm, mesh_obj) -> float:
    verts = mesh_obj.data.vertices
    zs = [v.co.z for v in verts]
    raw_min_z = min(zs)
    raw_max_z = max(zs)
    raw_h = max(0.001, raw_max_z - raw_min_z)
    scale_factor = TARGET_HEIGHT / raw_h

    # Original character faces +X in Blender (+Y is left, +Z is up).
    # Rotate +90 deg around Z so she faces +Y in Blender -> -Z forward in Godot!
    # Left becomes -X (Godot -X = character's left), Right becomes +X.
    rot_m = Matrix.Rotation(math.pi * 0.5, 4, "Z")
    scale_m = Matrix.Scale(scale_factor, 4)
    trans_m = Matrix.Translation((0.0, 0.0, -raw_min_z * scale_factor))
    xform = trans_m @ scale_m @ rot_m

    # Center X/Y symmetrically around 0 after rotation
    temp_pts = [xform @ v.co for v in verts]
    mid_x = 0.5 * (min(p.x for p in temp_pts) + max(p.x for p in temp_pts))
    mid_y = 0.5 * (min(p.y for p in temp_pts) + max(p.y for p in temp_pts))
    center_m = Matrix.Translation((-mid_x, -mid_y, 0.0))
    xform = center_m @ xform

    # Reset object transforms to Identity and apply baked transform to mesh + edit bones
    mesh_obj.location = (0.0, 0.0, 0.0)
    mesh_obj.rotation_euler = (0.0, 0.0, 0.0)
    mesh_obj.scale = (1.0, 1.0, 1.0)
    arm.location = (0.0, 0.0, 0.0)
    arm.rotation_euler = (0.0, 0.0, 0.0)
    arm.scale = (1.0, 1.0, 1.0)

    for v in verts:
        v.co = xform @ v.co
    mesh_obj.data.update()

    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for eb in arm.data.edit_bones:
        eb.transform(xform, scale=True, roll=True)
    bpy.ops.object.mode_set(mode="OBJECT")

    # Scale all pose location fcurves uniformly so vertical bounces match the 1.58m rig
    for act in bpy.data.actions:
        for fc in act.fcurves:
            if fc.data_path.endswith(".location"):
                for kp in fc.keyframe_points:
                    kp.co[1] *= scale_factor
                    kp.handle_left[1] *= scale_factor
                    kp.handle_right[1] *= scale_factor

    return scale_factor


def normalize_actions_and_nla(arm) -> dict:
    # Map imported Tripo actions -> canonical names
    mapping = {}
    for act in list(bpy.data.actions):
        low = act.name.lower()
        if "idle" in low and "Idle" not in mapping.values():
            mapping[act.name] = "Idle"
        elif "walk" in low and "Walk" not in mapping.values():
            mapping[act.name] = "Walk"
        elif "run" in low and "Run" not in mapping.values():
            mapping[act.name] = "Run"
        elif "look" in low and "Look_Around" not in mapping.values():
            mapping[act.name] = "Look_Around"

    renamed_actions = {}
    for old_name, new_name in mapping.items():
        act = bpy.data.actions[old_name]
        act.name = new_name
        act.use_fake_user = True
        renamed_actions[new_name] = act

    # Clean Hips forward drift on Walk and Run -> In-Place locomotion
    for move_name in ("Walk", "Run"):
        act = renamed_actions.get(move_name)
        if not act:
            continue
        f_start, f_end = act.frame_range
        # Snap fractional end frame on Run to a crisp loop frame
        if move_name == "Run" and abs(f_end - round(f_end)) > 0.05:
            target_end = float(math.floor(f_end))
        else:
            target_end = f_end

        for fc in act.fcurves:
            if 'pose.bones["mixamorig:Hips"].location' in fc.data_path:
                if fc.array_index == 0:
                    # Index 0 in Hips bone space is forward (+Y_blender / -Z_godot)
                    for kp in fc.keyframe_points:
                        kp.co[1] = 0.0
                        kp.handle_left[1] = 0.0
                        kp.handle_right[1] = 0.0
                elif move_name == "Run" and fc.array_index == 2:
                    # Center small lateral drift on Run around 0
                    vals = [kp.co[1] for kp in fc.keyframe_points]
                    if vals:
                        mean_z = sum(vals) / len(vals)
                        for kp in fc.keyframe_points:
                            kp.co[1] -= mean_z
                            kp.handle_left[1] -= mean_z
                            kp.handle_right[1] -= mean_z

        # Make Run start and end keyframes match cleanly for seamless loop
        if move_name == "Run":
            for fc in act.fcurves:
                v0 = fc.evaluate(f_start)
                v1 = fc.evaluate(target_end)
                # Blend last keyframe smoothly to match f_start
                for kp in fc.keyframe_points:
                    if kp.co[0] >= target_end - 0.5:
                        kp.co[1] = v0
                        kp.handle_left[1] = v0
                        kp.handle_right[1] = v0
                fc.update()

    # Clear existing NLA tracks and push all 4 actions cleanly in deterministic order
    if not arm.animation_data:
        arm.animation_data_create()
    arm.animation_data.action = None
    for tr in list(arm.animation_data.nla_tracks):
        arm.animation_data.nla_tracks.remove(tr)

    for cname in ("Idle", "Walk", "Run", "Look_Around"):
        act = renamed_actions.get(cname)
        if not act:
            continue
        track = arm.animation_data.nla_tracks.new()
        track.name = cname
        strip = track.strips.new(cname, int(round(act.frame_range[0])), act)
        strip.name = cname

    return renamed_actions


def get_dominant_bone_and_weights(mesh_obj, vg_id_to_name: dict) -> list:
    result = []
    for v in mesh_obj.data.vertices:
        wmap = {}
        top_name = ""
        top_w = -1.0
        for g in v.groups:
            bname = vg_id_to_name.get(g.group, "")
            if bname:
                wmap[bname] = g.weight
                if g.weight > top_w:
                    top_w = g.weight
                    top_name = bname
        result.append((top_name, top_w, wmap))
    return result


def has_forbidden_limb_weight(wmap: dict, threshold: float = 0.08) -> bool:
    for bname, w in wmap.items():
        if w >= threshold and any(bname.startswith(p) for p in ARM_BONE_PREFIXES):
            return True
    return False


def add_secondary_bones_and_weights(arm, mesh_obj) -> list:
    vg_id_to_name = {g.index: g.name for g in mesh_obj.vertex_groups}
    v_info = get_dominant_bone_and_weights(mesh_obj, vg_id_to_name)
    verts = mesh_obj.data.vertices

    # Measure twin-tail candidate regions in post-transform space
    # Left side is X < 0, Right side is X > 0, Behind shoulders is Y < -0.04
    tail_pts = {"L": [], "R": []}
    for i, v in enumerate(verts):
        top_b, top_w, wmap = v_info[i]
        head_w = wmap.get("mixamorig:Head", 0.0) + wmap.get("mixamorig:HeadTop_End", 0.0)
        if head_w < 0.50 or has_forbidden_limb_weight(wmap, 0.08):
            continue
        co = v.co
        if co.z < 1.32 and co.z > 0.72:
            if co.x < -0.145 and co.y < 0.02:
                tail_pts["L"].append((i, co.copy(), head_w))
            elif co.x > 0.145 and co.y < 0.02:
                tail_pts["R"].append((i, co.copy(), head_w))

    # Measure bonnet side ribbon tips near ear/bow level
    ribbon_pts = {"L": [], "R": []}
    for i, v in enumerate(verts):
        top_b, top_w, wmap = v_info[i]
        head_w = wmap.get("mixamorig:Head", 0.0)
        if head_w < 0.55 or has_forbidden_limb_weight(wmap, 0.06):
            continue
        co = v.co
        if 1.24 <= co.z <= 1.38 and -0.09 <= co.y <= 0.06:
            if -0.22 <= co.x <= -0.125:
                ribbon_pts["L"].append((i, co.copy()))
            elif 0.125 <= co.x <= 0.22:
                ribbon_pts["R"].append((i, co.copy()))

    # Measure skirt hem candidates (Hips/UpLeg weighted, outside thigh core)
    skirt_pts = []
    for i, v in enumerate(verts):
        top_b, top_w, wmap = v_info[i]
        if top_b not in ("mixamorig:LeftUpLeg", "mixamorig:RightUpLeg", "mixamorig:Hips"):
            continue
        if has_forbidden_limb_weight(wmap, 0.05):
            continue
        co = v.co
        r = math.hypot(co.x, co.y)
        if 0.45 <= co.z <= 0.80 and r > 0.175:
            skirt_pts.append((i, co.copy(), r))

    print(
        f"Secondary bone regions: Hair_L={len(tail_pts['L'])}, Hair_R={len(tail_pts['R'])}, "
        f"Ribbon_L={len(ribbon_pts['L'])}, Ribbon_R={len(ribbon_pts['R'])}, Skirt={len(skirt_pts)}"
    )

    added_bones = []
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    ebs = arm.data.edit_bones
    head_eb = ebs.get("mixamorig:Head")
    hips_eb = ebs.get("mixamorig:Hips")

    # 1. Twin-tail chains (3 bones per side)
    tail_anchors = {}
    for side in ("L", "R"):
        sx = -1.0 if side == "L" else 1.0
        pts = [p[1] for p in tail_pts[side]]
        if len(pts) >= 10:
            # Sort by Z descending to sample root -> mid -> tip centers
            pts_sorted = sorted(pts, key=lambda p: -p.z)
            n = len(pts_sorted)
            p0 = sum(pts_sorted[: max(1, n // 6)], Vector()) / max(1, n // 6)
            p1 = sum(pts_sorted[n // 3 : 2 * n // 3], Vector()) / max(1, (2 * n // 3 - n // 3))
            p2 = sum(pts_sorted[4 * n // 5 :], Vector()) / max(1, n - 4 * n // 5)
            p3 = p2 + Vector((sx * 0.02, -0.02, -0.08))
        else:
            p0 = Vector((sx * 0.17, -0.06, 1.30))
            p1 = Vector((sx * 0.24, -0.10, 1.12))
            p2 = Vector((sx * 0.30, -0.13, 0.92))
            p3 = Vector((sx * 0.32, -0.14, 0.78))

        tail_anchors[side] = (p0, p1, p2, p3)
        chain_pts = [p0, p1, p2, p3]
        prev = head_eb
        for seg in range(3):
            bname = f"Hair_{side}_0{seg + 1}"
            eb = ebs.new(bname)
            eb.head = chain_pts[seg]
            eb.tail = chain_pts[seg + 1]
            if (eb.tail - eb.head).length < 0.02:
                eb.tail = eb.head + Vector((0.0, 0.0, -0.06))
            eb.parent = prev
            eb.use_connect = (seg > 0)
            eb.use_deform = True
            prev = eb
            added_bones.append(bname)

    # 2. Bonnet ribbons (1 bone per side)
    for side in ("L", "R"):
        sx = -1.0 if side == "L" else 1.0
        pts = [p[1] for p in ribbon_pts[side]]
        if pts:
            c = sum(pts, Vector()) / len(pts)
            h_pos = Vector((c.x, c.y, max(c.z, 1.32)))
        else:
            h_pos = Vector((sx * 0.15, -0.03, 1.33))
        bname = f"Ribbon_{side}_01"
        eb = ebs.new(bname)
        eb.head = h_pos
        eb.tail = h_pos + Vector((sx * 0.02, -0.01, -0.11))
        eb.parent = head_eb
        eb.use_connect = False
        eb.use_deform = True
        added_bones.append(bname)

    # 3. 8-way Skirt hem bones (parented to Hips)
    skirt_dirs = [
        ("Skirt_F", 0.0, 1.0),
        ("Skirt_FL", -0.7071, 0.7071),
        ("Skirt_L", -1.0, 0.0),
        ("Skirt_BL", -0.7071, -0.7071),
        ("Skirt_B", 0.0, -1.0),
        ("Skirt_BR", 0.7071, -0.7071),
        ("Skirt_R", 1.0, 0.0),
        ("Skirt_FR", 0.7071, 0.7071),
    ]
    skirt_angles = {}
    for bname, dx, dy in skirt_dirs:
        eb = ebs.new(bname)
        eb.head = Vector((dx * 0.16, dy * 0.16, 0.78))
        eb.tail = Vector((dx * 0.28, dy * 0.28, 0.52))
        eb.parent = hips_eb
        eb.use_connect = False
        eb.use_deform = True
        added_bones.append(bname)
        skirt_angles[bname] = Vector((dx, dy))

    bpy.ops.object.mode_set(mode="OBJECT")

    # Create VertexGroups for new bones
    vgs = {}
    for bname in added_bones:
        vg = mesh_obj.vertex_groups.get(bname)
        if vg is None:
            vg = mesh_obj.vertex_groups.new(name=bname)
        vgs[bname] = vg

    # Assign Twin-tail weights
    for side in ("L", "R"):
        p0, p1, p2, p3 = tail_anchors[side]
        z_top = p0.z + 0.02
        z_bot = min(p3.z, min((p[1].z for p in tail_pts[side]), default=0.76))
        for idx, co, head_w in tail_pts[side]:
            t = max(0.0, min(1.0, (z_top - co.z) / max(0.05, z_top - z_bot)))
            # Gentle fade-in at the ribbon tie so root stays anchored to Head
            hair_influence = smoothstep(0.0, 0.22, t) * 0.88
            w1 = max(0.0, 1.0 - abs(t - 0.22) / 0.35)
            w2 = max(0.0, 1.0 - abs(t - 0.55) / 0.35)
            w3 = max(0.0, (t - 0.58) / 0.42)
            ws = w1 + w2 + w3
            if ws < 1e-4:
                w1, ws = 1.0, 1.0
            w1, w2, w3 = (w1 / ws) * hair_influence, (w2 / ws) * hair_influence, (w3 / ws) * hair_influence

            # Rebalance existing Head weights cleanly without touching non-head parts
            existing = {vg_id_to_name[g.group]: g.weight for g in verts[idx].groups if vg_id_to_name.get(g.group)}
            scale_old = max(0.0, 1.0 - hair_influence)
            for bname, old_w in existing.items():
                mesh_obj.vertex_groups[bname].add([idx], old_w * scale_old, "REPLACE")
            if w1 > 0.002:
                vgs[f"Hair_{side}_01"].add([idx], w1, "REPLACE")
            if w2 > 0.002:
                vgs[f"Hair_{side}_02"].add([idx], w2, "REPLACE")
            if w3 > 0.002:
                vgs[f"Hair_{side}_03"].add([idx], w3, "REPLACE")

    # Assign Bonnet Ribbon weights (conservative 0.35 max)
    for side in ("L", "R"):
        bname = f"Ribbon_{side}_01"
        tail_idx_set = {p[0] for p in tail_pts[side]}
        for idx, co in ribbon_pts[side]:
            if idx in tail_idx_set:
                continue
            rw = 0.34 * smoothstep(1.37, 1.25, co.z)
            if rw < 0.02:
                continue
            existing = {vg_id_to_name[g.group]: g.weight for g in verts[idx].groups if vg_id_to_name.get(g.group)}
            scale_old = 1.0 - rw
            for ob, ow in existing.items():
                mesh_obj.vertex_groups[ob].add([idx], ow * scale_old, "REPLACE")
            vgs[bname].add([idx], rw, "REPLACE")

    # Assign conservative 8-way Skirt weights (max 0.40 at bottom edge, 0 at waist)
    for idx, co, r in skirt_pts:
        radial_fade = smoothstep(0.175, 0.245, r)
        vert_fade = smoothstep(0.80, 0.50, co.z)
        w_skirt = 0.40 * radial_fade * vert_fade
        if w_skirt < 0.02:
            continue

        dir2 = Vector((co.x, co.y)).normalized()
        scored = sorted(
            ((bname, max(0.0, dir2.dot(vec))) for bname, vec in skirt_angles.items()),
            key=lambda item: -item[1],
        )
        top2 = [(b, s ** 1.5) for b, s in scored[:2] if s > 0.0]
        total_s = sum(s for _, s in top2)
        if total_s < 1e-4:
            continue

        existing = {vg_id_to_name[g.group]: g.weight for g in verts[idx].groups if vg_id_to_name.get(g.group)}
        scale_old = 1.0 - w_skirt
        for ob, ow in existing.items():
            mesh_obj.vertex_groups[ob].add([idx], ow * scale_old, "REPLACE")
        for bname, s in top2:
            w = w_skirt * (s / total_s)
            if w > 0.002:
                vgs[bname].add([idx], w, "REPLACE")

    # Normalize all vertex weights cleanly (max 4 influences per vertex for optimal GPU skinning)
    bpy.context.view_layer.objects.active = mesh_obj
    bpy.ops.object.vertex_group_limit_total(group_select_mode="ALL", limit=4)
    bpy.ops.object.vertex_group_normalize_all(group_select_mode="ALL", lock_active=False)

    return added_bones


def polish_materials(mesh_obj) -> None:
    for mat in mesh_obj.data.materials:
        if not mat:
            continue
        mat.name = "Lolita_PBR_Mat"
        # Keep the imported Principled BSDF + ORM texture node graph intact so glTF
        # exports all 4096x4096 Color / Normal / MetallicRoughness maps cleanly.


def export_game_glb() -> None:
    os.makedirs(os.path.dirname(OUTPUT_GLB), exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for o in bpy.data.objects:
        if o.type in ("ARMATURE", "MESH"):
            o.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=OUTPUT_GLB,
        export_format="GLB",
        use_selection=True,
        export_apply=False,
        export_texcoords=True,
        export_normals=True,
        export_tangents=True,
        export_materials="EXPORT",
        export_image_format="AUTO",
        export_animations=True,
        export_animation_mode="NLA_TRACKS",
        export_nla_strips=True,
        export_def_bones=False,
        export_optimize_animation_size=False,
    )
    print("EXPORTED_GLB:", OUTPUT_GLB, "bytes=", os.path.getsize(OUTPUT_GLB))


def setup_studio_scene() -> tuple:
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE_NEXT"
    scene.render.resolution_percentage = 100
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Base Contrast"
    scene.view_settings.exposure = 0.15

    # Soft studio world gradient
    world = bpy.data.worlds.new("StudioWorld")
    scene.world = world
    world.use_nodes = True
    wt = world.node_tree
    wt.nodes.clear()
    bg = wt.nodes.new("ShaderNodeBackground")
    bg.inputs["Color"].default_value = (0.76, 0.80, 0.86, 1.0)
    bg.inputs["Strength"].default_value = 0.85
    out_w = wt.nodes.new("ShaderNodeOutputWorld")
    wt.links.new(bg.outputs["Background"], out_w.inputs["Surface"])

    # Soft floor shadow catcher disc
    bpy.ops.mesh.primitive_cylinder_add(vertices=64, radius=1.8, depth=0.02, location=(0.0, 0.0, -0.01))
    floor = bpy.context.active_object
    floor.name = "StudioFloor"
    fmat = bpy.data.materials.new("StudioFloorMat")
    fmat.use_nodes = True
    fbsdf = fmat.node_tree.nodes.get("Principled BSDF")
    fbsdf.inputs["Base Color"].default_value = (0.85, 0.88, 0.93, 1.0)
    fbsdf.inputs["Roughness"].default_value = 0.88
    floor.data.materials.append(fmat)

    # Three-point soft studio lighting
    def add_area(name, loc, target, energy, size, color=(1.0, 1.0, 1.0)):
        ldata = bpy.data.lights.new(name=name, type="AREA")
        ldata.energy = energy
        ldata.size = size
        ldata.color = color
        lobj = bpy.data.objects.new(name, ldata)
        scene.collection.objects.link(lobj)
        lobj.location = loc
        direction = Vector(target) - Vector(loc)
        lobj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
        return lobj

    add_area("KeyLight", (1.8, 2.2, 2.3), (0.0, 0.0, 0.85), 140.0, 2.0, (1.0, 0.97, 0.94))
    add_area("FillLight", (-2.0, 1.8, 1.5), (0.0, 0.0, 0.85), 75.0, 2.6, (0.90, 0.94, 1.0))
    add_area("RimLight", (0.2, -2.2, 2.0), (0.0, 0.0, 0.95), 95.0, 1.8, (0.95, 0.97, 1.0))

    cam_data = bpy.data.cameras.new("StudioCam")
    cam_data.lens = 50.0
    cam_obj = bpy.data.objects.new("StudioCam", cam_data)
    scene.collection.objects.link(cam_obj)
    scene.camera = cam_obj
    return scene, cam_obj


def aim_camera(cam_obj, cam_pos, target, lens=50.0) -> None:
    cam_obj.data.lens = lens
    cam_obj.location = Vector(cam_pos)
    direction = Vector(target) - Vector(cam_pos)
    cam_obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()


def set_rest_pose(arm) -> None:
    if arm.animation_data:
        arm.animation_data.action = None
        for tr in arm.animation_data.nla_tracks:
            tr.mute = True
    for pb in arm.pose.bones:
        pb.location = (0.0, 0.0, 0.0)
        pb.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)
        pb.rotation_euler = (0.0, 0.0, 0.0)
        pb.scale = (1.0, 1.0, 1.0)
    bpy.context.view_layer.update()


def set_action_frame(arm, act, frame: float) -> None:
    if arm.animation_data:
        for tr in arm.animation_data.nla_tracks:
            tr.mute = True
        arm.animation_data.action = act
    bpy.context.scene.frame_set(int(round(frame)))
    bpy.context.view_layer.update()


def build_bone_visualizer_meshes(arm) -> list:
    # Build two glowing bone-preview meshes: cyan for primary Mixamo bones,
    # sakura-pink for secondary Hair/Skirt/Ribbon spring bones.
    import bmesh
    objs = []
    specs = [
        ("RigVisPrimary", (0.12, 0.80, 1.0, 1.0), lambda name: not (name.startswith("Hair_") or name.startswith("Skirt_") or name.startswith("Ribbon_"))),
        ("RigVisSecondary", (1.0, 0.36, 0.68, 1.0), lambda name: name.startswith("Hair_") or name.startswith("Skirt_") or name.startswith("Ribbon_")),
    ]
    for obj_name, col, pred in specs:
        bm = bmesh.new()
        for b in arm.data.bones:
            if not pred(b.name):
                continue
            h = b.head_local
            t = b.tail_local
            vec = t - h
            length = vec.length
            if length < 0.004:
                continue
            r = 0.011 if (b.name.startswith("Hair_") or b.name.startswith("Skirt_") or b.name.startswith("Ribbon_")) else 0.013
            if "Hand" in b.name and any(f in b.name for f in ("Index", "Middle", "Pinky", "Ring", "Thumb")):
                r = 0.0045
            rot = vec.to_track_quat("Z", "Y").to_matrix().to_4x4()
            mat = Matrix.Translation(h + vec * 0.5) @ rot
            bmesh.ops.create_cone(
                bm, cap_ends=True, cap_tris=False, segments=8,
                radius1=r, radius2=r * 0.32, depth=length, matrix=mat
            )
        mesh = bpy.data.meshes.new(obj_name + "Mesh")
        bm.to_mesh(mesh)
        bm.free()
        obj = bpy.data.objects.new(obj_name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        mat = bpy.data.materials.new(obj_name + "Mat")
        mat.use_nodes = True
        bsdf = mat.node_tree.nodes.get("Principled BSDF")
        bsdf.inputs["Base Color"].default_value = col
        bsdf.inputs["Emission Color"].default_value = col
        bsdf.inputs["Emission Strength"].default_value = 2.2
        obj.data.materials.append(mat)
        obj.hide_render = True
        objs.append(obj)
    return objs


def render_to(scene, filepath: str, w: int, h: int) -> None:
    scene.render.resolution_x = w
    scene.render.resolution_y = h
    scene.render.filepath = filepath
    bpy.ops.render.render(write_still=True)


def ffmpeg_grid(inputs: list, out_path: str, cols: int, rows: int) -> None:
    cmd = ["ffmpeg", "-y"]
    for p in inputs:
        cmd += ["-i", p]
    filter_str = "".join(f"[{i}:v]" for i in range(len(inputs))) + f"xstack=inputs={len(inputs)}:layout="
    layouts = []
    for idx in range(len(inputs)):
        c = idx % cols
        r = idx // cols
        x_expr = "0" if c == 0 else "+".join(f"w{k}" for k in range(c))
        y_expr = "0" if r == 0 else "+".join(f"h{k * cols}" for k in range(r))
        layouts.append(f"{x_expr}_{y_expr}")
    filter_str += "|".join(layouts) + "[v]"
    cmd += ["-filter_complex", filter_str, "-map", "[v]", out_path]
    subprocess.run(cmd, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def main() -> None:
    os.makedirs(RENDER_DIR, exist_ok=True)
    clear_scene()
    bpy.ops.import_scene.gltf(filepath=INPUT_GLB)
    remove_stray_objects()

    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    mesh_obj = next(o for o in bpy.data.objects if o.type == "MESH")
    mesh_obj.name = "LolitaMesh"
    arm.name = "Armature"

    scale_factor = normalize_transform_and_ground(arm, mesh_obj)
    actions = normalize_actions_and_nla(arm)
    added_bones = add_secondary_bones_and_weights(arm, mesh_obj)
    polish_materials(mesh_obj)

    print("TOTAL_BONES:", len(arm.data.bones), "ADDED_SECONDARY:", added_bones)
    print("ACTIONS:", {k: (round(v.frame_range[0], 1), round(v.frame_range[1], 1)) for k, v in actions.items()})

    rig_only = "--rig-preview-only" in sys.argv
    if not rig_only:
        # Export final game GLB cleanly BEFORE adding studio lights/camera/floor
        export_game_glb()

    # Setup Studio Renders
    scene, cam = setup_studio_scene()
    set_rest_pose(arm)

    if not rig_only:
        # 1. Turnaround 2x2 (1600x1600)
        turn_views = [
            ("turn_front.png", (0.0, 2.55, 0.85), (0.0, 0.0, 0.80)),
            ("turn_3q.png", (1.85, 1.95, 0.92), (0.0, 0.0, 0.80)),
            ("turn_side.png", (-2.55, 0.0, 0.85), (0.0, 0.0, 0.80)),
            ("turn_back.png", (0.0, -2.55, 0.85), (0.0, 0.0, 0.80)),
        ]
        turn_files = []
        for fname, pos, tgt in turn_views:
            aim_camera(cam, pos, tgt, lens=50.0)
            p = os.path.join(RENDER_DIR, fname)
            render_to(scene, p, 800, 800)
            turn_files.append(p)
        ffmpeg_grid(turn_files, os.path.join(RENDER_DIR, "lolita_turnaround.png"), 2, 2)

        # 2. Closeup (1024x1024)
        aim_camera(cam, (0.28, 1.15, 1.25), (0.0, 0.0, 1.16), lens=65.0)
        render_to(scene, os.path.join(RENDER_DIR, "lolita_closeup.png"), 1024, 1024)

    # 3. Rig Preview (front & side with dark slate backdrop + cyan Mixamo + pink secondary bones)
    rig_vis_list = build_bone_visualizer_meshes(arm)
    for rv in rig_vis_list:
        rv.hide_render = False
    bg_node = scene.world.node_tree.nodes.get("Background")
    old_bg = tuple(bg_node.inputs["Color"].default_value) if bg_node else None
    if bg_node:
        bg_node.inputs["Color"].default_value = (0.08, 0.10, 0.14, 1.0)
    floor_obj = bpy.data.objects.get("StudioFloor")
    if floor_obj:
        floor_obj.hide_render = True
    orig_mats = list(mesh_obj.data.materials)
    ghost_mat = bpy.data.materials.new("GhostMat")
    ghost_mat.use_nodes = True
    gbsdf = ghost_mat.node_tree.nodes.get("Principled BSDF")
    gbsdf.inputs["Base Color"].default_value = (0.95, 0.86, 0.92, 1.0)
    gbsdf.inputs["Alpha"].default_value = 0.22
    gbsdf.inputs["Roughness"].default_value = 0.85
    mesh_obj.data.materials[0] = ghost_mat
    rig_files = []
    for fname, pos in [("rig_front.png", (0.0, 2.55, 0.85)), ("rig_side.png", (-2.55, 0.0, 0.85))]:
        aim_camera(cam, pos, (0.0, 0.0, 0.80), lens=50.0)
        p = os.path.join(RENDER_DIR, fname)
        render_to(scene, p, 800, 900)
        rig_files.append(p)
    ffmpeg_grid(rig_files, os.path.join(RENDER_DIR, "lolita_rig_preview.png"), 2, 1)
    mesh_obj.data.materials[0] = orig_mats[0]
    for rv in rig_vis_list:
        rv.hide_render = True
    if bg_node and old_bg:
        bg_node.inputs["Color"].default_value = old_bg
    if floor_obj:
        floor_obj.hide_render = False

    if rig_only:
        print("RIG_PREVIEW_UPDATED")
        return

    # 4. Animation 4x4 Contact Sheet (Idle, Walk, Run, Look_Around)
    anim_files = []
    for aname in ("Idle", "Walk", "Run", "Look_Around"):
        act = actions.get(aname)
        if not act:
            continue
        f0, f1 = act.frame_range
        cam_pos = (0.95, 2.35, 0.92) if aname in ("Idle", "Look_Around") else (2.10, 1.55, 0.92)
        aim_camera(cam, cam_pos, (0.0, 0.0, 0.80), lens=50.0)
        for col in range(4):
            u = col / 3.0 if aname in ("Idle", "Look_Around") else col / 4.0
            f = f0 + (f1 - f0) * u
            set_action_frame(arm, act, f)
            p = os.path.join(RENDER_DIR, f"anim_{aname}_{col}.png")
            render_to(scene, p, 400, 400)
            anim_files.append(p)
    ffmpeg_grid(anim_files, os.path.join(RENDER_DIR, "lolita_anim_sheet.png"), 4, 4)

    # 5. Turntable MP4 preview (Walk cycle 360 deg over 48 frames)
    walk_act = actions.get("Walk")
    if walk_act:
        f0, f1 = walk_act.frame_range
        seq_dir = os.path.join(RENDER_DIR, "seq")
        os.makedirs(seq_dir, exist_ok=True)
        for i in range(48):
            u = (i % 24) / 24.0
            set_action_frame(arm, walk_act, f0 + (f1 - f0) * u)
            ang = (i / 48.0) * math.tau
            r = 2.55
            aim_camera(cam, (math.sin(ang) * r, math.cos(ang) * r, 0.95), (0.0, 0.0, 0.80), lens=50.0)
            render_to(scene, os.path.join(seq_dir, f"frame_{i:03d}.png"), 720, 720)
        mp4_path = os.path.join(RENDER_DIR, "lolita_preview.mp4")
        subprocess.run(
            ["ffmpeg", "-y", "-framerate", "24", "-i", os.path.join(seq_dir, "frame_%03d.png"),
             "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "20", mp4_path],
            check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
        )
        print("RENDERED_MP4:", mp4_path)

    print("BLENDER_PIPELINE_DONE")


if __name__ == "__main__":
    main()
