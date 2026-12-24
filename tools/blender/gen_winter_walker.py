"""Headless Blender 4.3.2 generator for the Summer Palace Winter Walker character.

Builds a clean, smooth-shaded, UV-mapped, Armature-rigged winter coat character
matching docs/refs/05.jpeg (height 1.75m, grounded y=0, facing Godot -Z),
with deterministic procedural vertex weights and two looping NLA animations:
- Idle (2.40s loop)
- Walk (0.95s loop)

Run via:
    D:\Blender\blender.exe --background --python D:\godot\颐和园\tools\blender\gen_winter_walker.py
"""

import math
import os
import bpy
import bmesh
from mathutils import Euler, Matrix, Vector

OUT_GLB = r"D:\godot\颐和园\assets\models\characters\winter_walker.glb"
TARGET_HEIGHT = 1.75
FPS = 40  # Exact integer frames: 96 frames = 2.40s Idle, 38 frames = 0.95s Walk


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_pbr_mat(name, base_color, roughness=0.75, metallic=0.0, coat_detail_noise=False):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*base_color, 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.35 if roughness > 0.6 else 0.55
    if coat_detail_noise:
        # Subtle procedural wool weave bump for Blender viewport / shader compatibility
        tex_coord = nt.nodes.new("ShaderNodeTexCoord")
        noise = nt.nodes.new("ShaderNodeTexNoise")
        noise.inputs["Scale"].default_value = 48.0
        noise.inputs["Detail"].default_value = 4.0
        bump = nt.nodes.new("ShaderNodeBump")
        bump.inputs["Strength"].default_value = 0.08
        nt.links.new(tex_coord.outputs["Object"], noise.inputs["Vector"])
        nt.links.new(noise.outputs["Fac"], bump.inputs["Height"])
        nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def add_lofted_tube(bm, rings, radii_xy, closed_top=False, closed_bot=False, mat_idx=0, uv_scale=(1.0, 1.0), radial_segs=20, twist_fn=None):
    """Creates a smooth elliptical/profiled lofted tube along 3D ring centers (Blender Z-up, +Y front)."""
    n_rings = len(rings)
    vert_rings = []
    uv_layer = bm.loops.layers.uv.verify()

    for r_i, center in enumerate(rings):
        rx, ry = radii_xy[r_i]
        # Compute frame tangent
        if r_i == 0:
            tan = (rings[1] - rings[0]).normalized()
        elif r_i == n_rings - 1:
            tan = (rings[-1] - rings[-2]).normalized()
        else:
            tan = (rings[r_i + 1] - rings[r_i - 1]).normalized()

        # Keep +Y front alignment consistent
        ref_right = Vector((1.0, 0.0, 0.0))
        front = tan.cross(ref_right)
        if front.length < 1e-4:
            front = Vector((0.0, 1.0, 0.0))
        front.normalize()
        right = front.cross(tan).normalized()

        ring_verts = []
        for s in range(radial_segs):
            ang = (s / radial_segs) * math.tau
            lx = math.cos(ang) * rx
            ly = math.sin(ang) * ry
            if twist_fn is not None:
                lx, ly = twist_fn(r_i, ang, lx, ly)
            pos = center + right * lx + front * ly
            v = bm.verts.new(pos)
            ring_verts.append(v)
        vert_rings.append(ring_verts)

    for r_i in range(n_rings - 1):
        v0_u = r_i / max(1, n_rings - 1) * uv_scale[1]
        v1_u = (r_i + 1) / max(1, n_rings - 1) * uv_scale[1]
        for s in range(radial_segs):
            s_next = (s + 1) % radial_segs
            u0 = (s / radial_segs) * uv_scale[0]
            u1 = ((s + 1) / radial_segs) * uv_scale[0]
            v00 = vert_rings[r_i][s]
            v01 = vert_rings[r_i][s_next]
            v11 = vert_rings[r_i + 1][s_next]
            v10 = vert_rings[r_i + 1][s]
            f = bm.faces.new((v00, v01, v11, v10))
            f.material_index = mat_idx
            f.smooth = True
            uvs = [(u0, v0_u), (u1, v0_u), (u1, v1_u), (u0, v1_u)]
            for loop, uv in zip(f.loops, uvs):
                loop[uv_layer].uv = uv

    bot_cap_v = None
    top_cap_v = None
    if closed_bot:
        bot_cap_v = bm.verts.new(rings[0])
        for s in range(radial_segs):
            s_next = (s + 1) % radial_segs
            f = bm.faces.new((bot_cap_v, vert_rings[0][s_next], vert_rings[0][s]))
            f.material_index = mat_idx
            f.smooth = True

    if closed_top:
        top_cap_v = bm.verts.new(rings[-1])
        for s in range(radial_segs):
            s_next = (s + 1) % radial_segs
            f = bm.faces.new((top_cap_v, vert_rings[-1][s], vert_rings[-1][s_next]))
            f.material_index = mat_idx
            f.smooth = True

    if bot_cap_v is not None:
        vert_rings[0].append(bot_cap_v)
    if top_cap_v is not None:
        vert_rings[-1].append(top_cap_v)

    return vert_rings


def add_uv_sphere_part(bm, center, radii, u_segs=20, v_segs=14, mat_idx=0, deform_fn=None):
    uv_layer = bm.loops.layers.uv.verify()
    grid = []
    for iv in range(v_segs + 1):
        tv = iv / v_segs
        phi = tv * math.pi  # 0 top, pi bottom
        row = []
        for iu in range(u_segs):
            tu = iu / u_segs
            theta = tu * math.tau
            nx = math.sin(phi) * math.cos(theta)
            ny = math.sin(phi) * math.sin(theta)
            nz = math.cos(phi)
            p = Vector((nx * radii[0], ny * radii[1], nz * radii[2]))
            if deform_fn is not None:
                p = deform_fn(p, nx, ny, nz)
            v = bm.verts.new(center + p)
            row.append((v, tu, tv))
        grid.append(row)

    for iv in range(v_segs):
        for iu in range(u_segs):
            iu_next = (iu + 1) % u_segs
            v00, u00, w00 = grid[iv][iu]
            v01, u01, w01 = grid[iv][iu_next]
            v11, u11, w11 = grid[iv + 1][iu_next]
            v10, u10, w10 = grid[iv + 1][iu]
            if iv == 0:
                f = bm.faces.new((v00, v10, v11))
                f.material_index = mat_idx
                f.smooth = True
            elif iv == v_segs - 1:
                f = bm.faces.new((v00, v10, v01))
                f.material_index = mat_idx
                f.smooth = True
            else:
                f = bm.faces.new((v00, v10, v11, v01))
                f.material_index = mat_idx
                f.smooth = True
            for loop in f.loops:
                loop[uv_layer].uv = (u00, w00)

    return [item[0] for row in grid for item in row]


def add_cylinder_part(bm, p0, p1, r0, r1, segs=10, mat_idx=0):
    rings = [p0, p0.lerp(p1, 0.5), p1]
    rads = [(r0, r0), ((r0 + r1) * 0.5, (r0 + r1) * 0.5), (r1, r1)]
    vrings = add_lofted_tube(bm, rings, rads, closed_top=True, closed_bot=True, mat_idx=mat_idx, radial_segs=segs)
    return [v for row in vrings for v in row]


def build_character():
    # Materials matching docs/refs/05.jpeg dark charcoal wool winter overcoat aesthetic
    mat_coat = make_pbr_mat("Mat_WoolCoat", (0.095, 0.102, 0.118), roughness=0.86, coat_detail_noise=True)
    mat_scarf = make_pbr_mat("Mat_KnitScarf", (0.20, 0.215, 0.24), roughness=0.92, coat_detail_noise=True)
    mat_trousers = make_pbr_mat("Mat_Trousers", (0.065, 0.070, 0.082), roughness=0.78)
    mat_boots = make_pbr_mat("Mat_LeatherBoots", (0.11, 0.075, 0.055), roughness=0.42)
    mat_gloves = make_pbr_mat("Mat_Gloves", (0.07, 0.065, 0.065), roughness=0.58)
    mat_skin = make_pbr_mat("Mat_Skin", (0.68, 0.53, 0.45), roughness=0.62)
    mat_hair = make_pbr_mat("Mat_Hair", (0.055, 0.052, 0.056), roughness=0.76)
    mat_button = make_pbr_mat("Mat_CoatButtons", (0.04, 0.04, 0.045), roughness=0.32, metallic=0.15)

    materials = [mat_coat, mat_scarf, mat_trousers, mat_boots, mat_gloves, mat_skin, mat_hair, mat_button]

    bm = bmesh.new()

    # Keep track of BMVert -> dict(bone -> weight) (note: BMVert.index is -1 until index_update()!)
    vert_weights = {}

    def assign_verts(verts, weights_dict):
        for v in verts:
            vert_weights[v] = dict(weights_dict)

    # ------------------------------------------------------------------
    # Coordinate frame (Blender Z-up, +Y front -> Godot Y-up, -Z front):
    # Ground: z = 0.00, Crown: z = 1.75
    # ------------------------------------------------------------------

    # 1. Tailored Charcoal Winter Overcoat (smooth shoulder slope matching 05.jpeg!)
    coat_rings = [
        Vector((0.0, 0.00, 0.60)),  # flared bottom hem
        Vector((0.0, 0.00, 0.72)),
        Vector((0.0, 0.00, 0.86)),  # hips
        Vector((0.0, 0.00, 1.00)),  # waist (slightly tailored inward)
        Vector((0.0, 0.01, 1.15)),  # mid-torso
        Vector((0.0, 0.01, 1.30)),  # chest
        Vector((0.0, 0.00, 1.40)),  # upper chest / shoulder line
        Vector((0.0, 0.00, 1.46)),  # collar base
    ]
    coat_rads = [
        (0.242, 0.192),
        (0.230, 0.178),
        (0.210, 0.158),
        (0.190, 0.140),
        (0.208, 0.148),
        (0.228, 0.155),
        (0.222, 0.128),
        (0.120, 0.108),
    ]

    def coat_deform(r_i, ang, lx, ly):
        # Back center seam pleat + subtle front button overlap + lapel ridge
        if r_i <= 3 and ly < -0.08:
            # Subtle vertical back vent crease
            ly += math.exp(-((lx / 0.03) ** 2)) * 0.012
        if r_i >= 4 and ly > 0.06:
            # Tailored chest contour
            ly += 0.010 * math.cos(lx * 6.0)
        return lx, ly

    coat_vrings = add_lofted_tube(
        bm, coat_rings, coat_rads,
        closed_top=True, closed_bot=True,
        mat_idx=0, uv_scale=(2.0, 2.0), radial_segs=38, twist_fn=coat_deform
    )
    for r_i, vring in enumerate(coat_vrings):
        z_val = coat_rings[r_i].z
        for v in vring:
            if z_val < 0.90:
                # Coat skirt blends smoothly between hips and left/right thigh so walking stride opens hem cleanly!
                leg_blend = max(0.0, (0.90 - z_val) / 0.30) * 0.58
                if v.co.x < -0.025:
                    assign_verts([v], {"hips": 1.0 - leg_blend, "thigh_l": leg_blend})
                elif v.co.x > 0.025:
                    assign_verts([v], {"hips": 1.0 - leg_blend, "thigh_r": leg_blend})
                else:
                    assign_verts([v], {"hips": 1.0 - leg_blend * 0.5, "thigh_l": leg_blend * 0.25, "thigh_r": leg_blend * 0.25})
            elif z_val < 1.12:
                assign_verts([v], {"spine": 0.72, "hips": 0.28})
            else:
                assign_verts([v], {"chest": 0.85, "spine": 0.15})

    # Raised upturned winter coat collar (left & right lapels wrapping neck)
    collar_rings = [
        Vector((0.0, -0.005, 1.43)),
        Vector((0.0, -0.010, 1.49)),
        Vector((0.0, -0.012, 1.54)),
    ]
    collar_rads = [(0.118, 0.112), (0.122, 0.116), (0.114, 0.106)]
    col_vrings = add_lofted_tube(bm, collar_rings, collar_rads, closed_top=False, closed_bot=False, mat_idx=0, radial_segs=20)
    for vring in col_vrings:
        assign_verts(vring, {"chest": 0.75, "neck": 0.25})

    # Tailored coat lapel wings & shoulder seam epilates (subtle silhouette richness)
    for sx in [-1.0, 1.0]:
        lapel_rings = [
            Vector((sx * 0.035, 0.145, 1.24)),
            Vector((sx * 0.055, 0.148, 1.35)),
            Vector((sx * 0.072, 0.118, 1.44)),
        ]
        lapel_rads = [(0.022, 0.010), (0.034, 0.012), (0.032, 0.012)]
        l_vrings = add_lofted_tube(bm, lapel_rings, lapel_rads, closed_top=True, closed_bot=True, mat_idx=0, radial_segs=14)
        for vring in l_vrings:
            assign_verts(vring, {"chest": 1.0})
    # Front coat buttons (4 subtle buttons along +Y front chest)
    for bz in [0.95, 1.08, 1.21, 1.33]:
        bverts = add_uv_sphere_part(bm, Vector((0.018, 0.155, bz)), (0.014, 0.008, 0.014), u_segs=12, v_segs=8, mat_idx=7)
        assign_verts(bverts, {"chest": 1.0} if bz > 1.12 else {"spine": 1.0})

    # 2. Knitted Charcoal-Grey Neck Scarf (collar ring + draped back tail visible in 05.jpeg!)
    scarf_ring_pts = [
        Vector((0.0, 0.00, 1.455)),
        Vector((0.0, 0.00, 1.505)),
        Vector((0.0, -0.005, 1.555)),
    ]
    scarf_rads = [(0.126, 0.122), (0.136, 0.132), (0.122, 0.118)]
    scarf_vrings = add_lofted_tube(bm, scarf_ring_pts, scarf_rads, closed_top=True, closed_bot=True, mat_idx=1, radial_segs=32)
    for vring in scarf_vrings:
        assign_verts(vring, {"chest": 0.65, "neck": 0.35})

    # Draped scarf tail hanging neatly over left back shoulder (signature silhouette in docs/refs/05.jpeg!)
    tail_rings = [
        Vector((-0.045, -0.105, 1.50)),
        Vector((-0.068, -0.145, 1.39)),
        Vector((-0.082, -0.158, 1.24)),
        Vector((-0.090, -0.162, 1.11)),
        Vector((-0.092, -0.162, 1.05)),
    ]
    tail_rads = [(0.048, 0.022), (0.055, 0.020), (0.060, 0.018), (0.058, 0.016), (0.052, 0.012)]
    tail_vrings = add_lofted_tube(bm, tail_rings, tail_rads, closed_top=True, closed_bot=True, mat_idx=1, radial_segs=20)
    for r_i, vring in enumerate(tail_vrings):
        assign_verts(vring, {"chest": 0.85, "neck": 0.15} if r_i <= 1 else {"chest": 0.90, "spine": 0.10})

    # 3. Sleeved Arms + Gloved Hands (L = -X, R = +X)
    for side_name, sx in [("l", -1.0), ("r", 1.0)]:
        # Coat sleeve upper arm -> forearm -> cuff (tapered smoothly into coat shoulder)
        arm_rings = [
            Vector((sx * 0.195, 0.00, 1.375)),  # shoulder socket tucked cleanly inside coat
            Vector((sx * 0.242, 0.00, 1.275)),
            Vector((sx * 0.268, 0.015, 1.14)),  # elbow
            Vector((sx * 0.280, 0.035, 1.00)),
            Vector((sx * 0.286, 0.050, 0.89)),  # coat cuff
        ]
        arm_rads = [(0.072, 0.076), (0.072, 0.074), (0.068, 0.070), (0.064, 0.066), (0.060, 0.062)]
        a_vrings = add_lofted_tube(bm, arm_rings, arm_rads, closed_top=True, closed_bot=True, mat_idx=0, radial_segs=24)
        u_bone = f"upper_arm_{side_name}"
        l_bone = f"lower_arm_{side_name}"
        h_bone = f"hand_{side_name}"
        for r_i, vring in enumerate(a_vrings):
            if r_i == 0:
                assign_verts(vring, {"chest": 0.45, u_bone: 0.55})
            elif r_i == 1:
                assign_verts(vring, {u_bone: 0.95, "chest": 0.05})
            elif r_i == 2:
                assign_verts(vring, {u_bone: 0.50, l_bone: 0.50})
            else:
                assign_verts(vring, {l_bone: 1.0})

        # Gloved hand + thumb silhouette emerging from coat cuff
        hand_verts = add_uv_sphere_part(bm, Vector((sx * 0.288, 0.056, 0.825)), (0.036, 0.044, 0.070), u_segs=18, v_segs=14, mat_idx=4)
        thumb_verts = add_uv_sphere_part(bm, Vector((sx * 0.262, 0.082, 0.845)), (0.015, 0.022, 0.032), u_segs=12, v_segs=8, mat_idx=4)
        assign_verts(hand_verts + thumb_verts, {h_bone: 0.88, l_bone: 0.12})

    # 4. Dark Winter Trousers & Leather Boots (L = -X, R = +X, grounded strictly z = 0.00!)
    for side_name, sx in [("l", -1.0), ("r", 1.0)]:
        leg_rings = [
            Vector((sx * 0.105, 0.00, 0.86)),  # hip joint inside coat
            Vector((sx * 0.105, 0.00, 0.66)),  # upper thigh
            Vector((sx * 0.105, 0.008, 0.46)), # knee
            Vector((sx * 0.105, 0.00, 0.26)),  # shin
            Vector((sx * 0.105, -0.005, 0.15)),# trouser cuff above boot
        ]
        leg_rads = [(0.088, 0.090), (0.082, 0.084), (0.074, 0.076), (0.068, 0.070), (0.064, 0.066)]
        l_vrings = add_lofted_tube(bm, leg_rings, leg_rads, closed_top=True, closed_bot=True, mat_idx=2, radial_segs=24)
        t_bone = f"thigh_{side_name}"
        s_bone = f"shin_{side_name}"
        f_bone = f"foot_{side_name}"
        for r_i, vring in enumerate(l_vrings):
            if r_i <= 1:
                assign_verts(vring, {t_bone: 1.0})
            elif r_i == 2:
                assign_verts(vring, {t_bone: 0.50, s_bone: 0.50})
            else:
                assign_verts(vring, {s_bone: 1.0})

        # Leather winter boot shaft (z = 0.05..0.19) + sculpted boot foot + sole strictly at z = 0.00
        boot_shaft_rings = [
            Vector((sx * 0.105, -0.002, 0.05)),
            Vector((sx * 0.105, -0.002, 0.13)),
            Vector((sx * 0.105, -0.004, 0.19)),
        ]
        boot_shaft_rads = [(0.055, 0.066), (0.054, 0.063), (0.057, 0.064)]
        bs_vrings = add_lofted_tube(bm, boot_shaft_rings, boot_shaft_rads, closed_top=True, closed_bot=True, mat_idx=3, radial_segs=22)
        for r_i, vring in enumerate(bs_vrings):
            w_f = 1.0 if r_i == 0 else (0.75 if r_i == 1 else 0.35)
            assign_verts(vring, {f_bone: w_f, s_bone: 1.0 - w_f})

        def boot_foot_deform(p, nx, ny, nz):
            # Flatten bottom sole cleanly to local z = -0.045 -> world z = 0.000
            if p.z < -0.040:
                p.z = -0.045
            return p

        foot_verts = add_uv_sphere_part(
            bm,
            Vector((sx * 0.105, 0.045, 0.045)),
            (0.056, 0.132, 0.045),
            u_segs=24, v_segs=14, mat_idx=3, deform_fn=boot_foot_deform
        )
        assign_verts(foot_verts, {f_bone: 1.0})

    # 5. Neck, Sculpted Head & Dark Winter Hair (crown strictly z = 1.75)
    neck_rings = [
        Vector((0.0, 0.00, 1.47)),
        Vector((0.0, 0.005, 1.56)),
    ]
    neck_rads = [(0.062, 0.064), (0.056, 0.058)]
    n_verts = [v for row in add_lofted_tube(bm, neck_rings, neck_rads, closed_top=True, closed_bot=True, mat_idx=5, radial_segs=20) for v in row]
    assign_verts(n_verts, {"neck": 0.85, "chest": 0.15})

    def head_deform(p, nx, ny, nz):
        # Taper jawline gently forward/down
        if nz < 0.0:
            p.x *= 0.88 + 0.12 * (1.0 + nz)
        if ny > 0.35 and nz < 0.2:
            p.y += 0.012 * (1.0 - abs(nz))
        return p

    head_verts = add_uv_sphere_part(bm, Vector((0.0, 0.012, 1.645)), (0.088, 0.098, 0.102), u_segs=28, v_segs=20, mat_idx=5, deform_fn=head_deform)
    assign_verts(head_verts, {"head": 1.0})

    # Sculpted dark winter hair cap covering crown, sides, and nape (leaves face clear on +Y)
    def hair_deform(p, nx, ny, nz):
        # Cut away front face region (ny > 0.45 and nz < 0.45) by pulling back cleanly into forehead/sideburns
        if ny > 0.35 and nz < 0.48:
            p.y *= 0.62
        # Soft hair volume tuft at crown & nape
        if nz > 0.45:
            p.z += 0.008 * math.sin(nx * 8.0 + ny * 6.0)
        return p

    hair_verts = add_uv_sphere_part(bm, Vector((0.0, -0.006, 1.652)), (0.096, 0.106, 0.102), u_segs=30, v_segs=20, mat_idx=6, deform_fn=hair_deform)
    # Clamp crown strictly <= TARGET_HEIGHT (1.75m)
    for v in hair_verts:
        if v.co.z > TARGET_HEIGHT:
            v.co.z = TARGET_HEIGHT
    assign_verts(hair_verts, {"head": 1.0})

    # Ears
    for sx in [-1.0, 1.0]:
        ear_verts = add_uv_sphere_part(bm, Vector((sx * 0.088, 0.002, 1.638)), (0.014, 0.022, 0.032), u_segs=10, v_segs=8, mat_idx=5)
        assign_verts(ear_verts, {"head": 1.0})

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.verts.index_update()
    # Assert every single vertex in the mesh has normalized positive skin weights!
    unweighted = [v.index for v in bm.verts if v not in vert_weights]
    if unweighted:
        print(f"WARNING: {len(unweighted)} unweighted verts fallback to hips")
        for v in bm.verts:
            if v not in vert_weights:
                vert_weights[v] = {"hips": 1.0}
    idx_weights = {v.index: wdict for v, wdict in vert_weights.items() if v.is_valid and v.index >= 0}

    # Create Mesh + Object
    mesh = bpy.data.meshes.new("WinterWalkerMesh")
    bm.to_mesh(mesh)
    bm.free()

    for m in materials:
        mesh.materials.append(m)

    mesh_obj = bpy.data.objects.new("WinterWalker", mesh)
    bpy.context.collection.objects.link(mesh_obj)

    # Normalize exact height to 1.75m and ground min Z strictly to 0.00
    min_z = min(v.co.z for v in mesh.vertices)
    max_z = max(v.co.z for v in mesh.vertices)
    cur_h = max(0.01, max_z - min_z)
    scale_f = TARGET_HEIGHT / cur_h
    for v in mesh.vertices:
        v.co.x *= scale_f
        v.co.y *= scale_f
        v.co.z = (v.co.z - min_z) * scale_f
    mesh.update()

    tri_count = sum(max(1, len(p.vertices) - 2) for p in mesh.polygons)
    print(f"WinterWalker mesh built: verts={len(mesh.vertices)}, tris={tri_count}, h={TARGET_HEIGHT:.3f}m")

    # ------------------------------------------------------------------
    # Build Armature (Skeleton3D)
    # ------------------------------------------------------------------
    arm_data = bpy.data.armatures.new("WinterWalkerArmature")
    arm_obj = bpy.data.objects.new("Armature", arm_data)
    bpy.context.collection.objects.link(arm_obj)

    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")

    eb = arm_data.edit_bones
    bone_defs = [
        # (name, head, tail, parent, connected)
        ("hips",        (0.0, 0.0, 0.88),     (0.0, 0.0, 1.00),     None,         False),
        ("spine",       (0.0, 0.0, 1.00),     (0.0, 0.0, 1.16),     "hips",       True),
        ("chest",       (0.0, 0.0, 1.16),     (0.0, 0.0, 1.44),     "spine",      True),
        ("neck",        (0.0, 0.0, 1.44),     (0.0, 0.0, 1.56),     "chest",      True),
        ("head",        (0.0, 0.0, 1.56),     (0.0, 0.0, 1.74),     "neck",       True),

        ("upper_arm_l", (-0.21, 0.0, 1.40),   (-0.275, 0.015, 1.14),"chest",      False),
        ("lower_arm_l", (-0.275, 0.015, 1.14),(-0.290, 0.050, 0.89), "upper_arm_l",True),
        ("hand_l",      (-0.290, 0.050, 0.89),(-0.292, 0.056, 0.78), "lower_arm_l",True),

        ("upper_arm_r", (0.21, 0.0, 1.40),    (0.275, 0.015, 1.14), "chest",      False),
        ("lower_arm_r", (0.275, 0.015, 1.14), (0.290, 0.050, 0.89), "upper_arm_r",True),
        ("hand_r",      (0.290, 0.050, 0.89), (0.292, 0.056, 0.78), "lower_arm_r",True),

        ("thigh_l",     (-0.105, 0.0, 0.86),  (-0.105, 0.008, 0.46),"hips",       False),
        ("shin_l",      (-0.105, 0.008, 0.46),(-0.105, -0.005, 0.06),"thigh_l",   True),
        ("foot_l",      (-0.105, -0.005, 0.06),(-0.105, 0.140, 0.02),"shin_l",    True),

        ("thigh_r",     (0.105, 0.0, 0.86),   (0.105, 0.008, 0.46), "hips",       False),
        ("shin_r",      (0.105, 0.008, 0.46), (0.105, -0.005, 0.06),"thigh_r",    True),
        ("foot_r",      (0.105, -0.005, 0.06),(0.105, 0.140, 0.02), "shin_r",     True),
    ]

    bones_map = {}
    for bname, hd, tl, par_name, conn in bone_defs:
        b = eb.new(bname)
        b.head = Vector(hd) * scale_f
        b.tail = Vector(tl) * scale_f
        b.use_deform = True
        if par_name is not None:
            b.parent = bones_map[par_name]
            b.use_connect = conn
        bones_map[bname] = b

    bpy.ops.object.mode_set(mode="OBJECT")

    # Parent mesh to armature + create VertexGroups with deterministic weights
    mesh_obj.parent = arm_obj
    mod = mesh_obj.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm_obj

    vgroups = {}
    for bname, _, _, _, _ in bone_defs:
        vgroups[bname] = mesh_obj.vertex_groups.new(name=bname)

    for v_idx, wdict in idx_weights.items():
        for bname, w in wdict.items():
            if w > 0.0001 and bname in vgroups:
                vgroups[bname].add([v_idx], w, "REPLACE")

    # ------------------------------------------------------------------
    # Create 2 Looping NLA Animations: Idle (2.40s) & Walk (0.95s)
    # ------------------------------------------------------------------
    bpy.context.scene.render.fps = FPS
    arm_obj.animation_data_create()

    def build_idle_action():
        act = bpy.data.actions.new(name="Idle")
        arm_obj.animation_data.action = act
        n_frames = 96  # 2.40s @ 40 fps
        steps = 24
        for i in range(steps + 1):
            fr = int(round((i / steps) * n_frames))
            t = (i / steps) * math.tau

            def key_bone(bname, rot_deg, loc=(0.0, 0.0, 0.0)):
                pb = arm_obj.pose.bones[bname]
                pb.rotation_mode = "XYZ"
                pb.rotation_euler = Euler((math.radians(rot_deg[0]), math.radians(rot_deg[1]), math.radians(rot_deg[2])), "XYZ")
                pb.location = Vector(loc)
                pb.keyframe_insert(data_path="rotation_euler", frame=fr)
                if loc != (0.0, 0.0, 0.0) or bname == "hips":
                    pb.keyframe_insert(data_path="location", frame=fr)

            breath = math.sin(t)
            sway = math.sin(t * 0.5)
            key_bone("hips", (0.0, sway * 0.8, 0.0), (sway * 0.006, 0.0, breath * 0.003))
            key_bone("spine", (breath * 1.1, 0.0, 0.0))
            key_bone("chest", (breath * 1.6, 0.0, 0.0))
            key_bone("neck", (-breath * 0.8, 0.0, 0.0))
            key_bone("head", (-breath * 1.0, sway * 1.5, 0.0))
            key_bone("upper_arm_l", (1.5 + breath * 1.2, 0.0, 4.0))
            key_bone("lower_arm_l", (8.0 + breath * 1.5, 0.0, 0.0))
            key_bone("upper_arm_r", (1.5 + breath * 1.2, 0.0, -4.0))
            key_bone("lower_arm_r", (8.0 + breath * 1.5, 0.0, 0.0))
            key_bone("thigh_l", (0.0, 0.0, 0.0))
            key_bone("shin_l", (0.0, 0.0, 0.0))
            key_bone("foot_l", (0.0, 0.0, 0.0))
            key_bone("thigh_r", (0.0, 0.0, 0.0))
            key_bone("shin_r", (0.0, 0.0, 0.0))
            key_bone("foot_r", (0.0, 0.0, 0.0))
        return act, n_frames

    def build_walk_action():
        act = bpy.data.actions.new(name="Walk")
        arm_obj.animation_data.action = act
        n_frames = 38  # 0.95s @ 40 fps
        steps = 19
        for i in range(steps + 1):
            fr = int(round((i / steps) * n_frames))
            ph = (i / steps) * math.tau  # 1 full L+R stride cycle

            def key_bone(bname, rot_deg, loc=(0.0, 0.0, 0.0)):
                pb = arm_obj.pose.bones[bname]
                pb.rotation_mode = "XYZ"
                pb.rotation_euler = Euler((math.radians(rot_deg[0]), math.radians(rot_deg[1]), math.radians(rot_deg[2])), "XYZ")
                pb.location = Vector(loc)
                pb.keyframe_insert(data_path="rotation_euler", frame=fr)
                if loc != (0.0, 0.0, 0.0) or bname == "hips":
                    pb.keyframe_insert(data_path="location", frame=fr)

            # Natural calm winter stroll (matches 2.2 m/s walk cadence without exaggerated sprint)
            # In this bone frame, +X rotation swings leg/arm forward (+Y)!
            bob = -abs(math.sin(ph)) * 0.022 + 0.011
            pelvis_yaw = math.sin(ph) * 4.5
            key_bone("hips", (2.0, math.sin(ph) * 2.0, pelvis_yaw), (0.0, 0.0, bob))
            key_bone("spine", (2.5, 0.0, -pelvis_yaw * 0.5))
            key_bone("chest", (2.0 + math.cos(ph * 2.0) * 0.8, 0.0, -pelvis_yaw * 0.8))
            key_bone("neck", (-2.0, 0.0, 0.0))
            key_bone("head", (-2.5, 0.0, pelvis_yaw * 0.3))

            # Left & Right legs opposite phase
            for sname, s_ph in [("l", ph), ("r", ph + math.pi)]:
                sw = math.sin(s_ph)
                # Forward swing bends knee cleanly; stance leg stays straight planted near y=0
                thigh_x = sw * 21.0
                knee_bend = max(0.0, -math.cos(s_ph)) * 32.0 + max(0.0, math.sin(s_ph)) * 6.0
                foot_pitch = -thigh_x * 0.35 + knee_bend * 0.45
                key_bone(f"thigh_{sname}", (thigh_x, 0.0, 0.0))
                key_bone(f"shin_{sname}", (-knee_bend, 0.0, 0.0))
                key_bone(f"foot_{sname}", (foot_pitch, 0.0, 0.0))

            # Opposite natural arm swing
            arm_l = -math.sin(ph) * 14.0
            arm_r = math.sin(ph) * 14.0
            key_bone("upper_arm_l", (arm_l, 0.0, 4.5))
            key_bone("lower_arm_l", (10.0 + max(0.0, arm_l) * 0.55, 0.0, 0.0))
            key_bone("hand_l", (0.0, 0.0, 0.0))
            key_bone("upper_arm_r", (arm_r, 0.0, -4.5))
            key_bone("lower_arm_r", (10.0 + max(0.0, arm_r) * 0.55, 0.0, 0.0))
            key_bone("hand_r", (0.0, 0.0, 0.0))

        return act, n_frames

    idle_act, idle_len = build_idle_action()
    walk_act, walk_len = build_walk_action()

    # Clear active action & push both onto dedicated NLA tracks for clean dual-animation glTF export
    arm_obj.animation_data.action = None
    for act, end_fr in [(idle_act, idle_len), (walk_act, walk_len)]:
        track = arm_obj.animation_data.nla_tracks.new()
        track.name = act.name
        strip = track.strips.new(act.name, 0, act)
        strip.action_frame_start = 0
        strip.action_frame_end = end_fr

    # Reset pose to rest before exporting
    for pb in arm_obj.pose.bones:
        pb.location = Vector((0.0, 0.0, 0.0))
        pb.rotation_euler = Euler((0.0, 0.0, 0.0), "XYZ")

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
    )
    print(f"EXPORTED {OUT_GLB} ({os.path.getsize(OUT_GLB)//1024} KB)")


if __name__ == "__main__":
    clear_scene()
    build_character()
