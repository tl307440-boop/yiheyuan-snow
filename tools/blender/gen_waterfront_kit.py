"""Generate seamless parametric 3-bay Waterfront Corridor module in Blender 4.3.2.
Dimensions (Blender Z-up, front facing -Y -> Godot Y-up, front facing +Z):
  - Exact length along X: 12.0m ([-6.0, +6.0], 3 bays x 4.0m) -> seamless tiling!
  - Depth along Y: ~5.6m (colonnade Y=[-2.0, +2.0], roof overhang [-2.85, +2.85], buried foot Z=[-1.5, 0.0])
  - Height Z: -1.5m buried limestone foot up to ~5.35m curved tiled roof ridge.

Named material slots (mapped to existing project 2K PBR textures in Godot -> ~0 MB extra VRAM):
  - WF_StonePlinth
  - WF_VermilionWood
  - WF_SuzhouBeam
  - WF_RoofTiles
  - WF_LanternWood
  - WF_LanternPaper

Outputs:
  - D:\\godot\\颐和园\\assets\\models\\architecture\\WaterfrontCorridorBay.glb
  - <scratch>\\blender_checks\\WaterfrontCorridorBay_check.png
"""

import json
import math
import os
import subprocess
import bpy
import bmesh
from mathutils import Matrix, Vector

OUT_GLB = r"D:\godot\颐和园\assets\models\architecture\WaterfrontCorridorBay.glb"
CHECK_DIR = r"C:\Users\fuyuhao\.gemini\antigravity\brain\a084ad64-821e-46a9-84a8-1f6881101dbd\scratch\blender_checks"

BAY_LEN = 4.0
NUM_BAYS = 3
TOTAL_LEN = BAY_LEN * NUM_BAYS  # 12.0m
HALF_LEN = TOTAL_LEN * 0.5      # 6.0m
COL_Y_FRONT = -1.95
COL_Y_BACK = 1.95
PLINTH_TOP = 0.25
FOOT_BOT = -1.50
COL_TOP = 3.32
BEAM_TOP = 3.84
EAVE_Z = 3.98
RIDGE_Z = 5.44
ROOF_HALF_Y = 2.88


def make_mat(name: str, rgba: tuple, roughness: float = 0.72, metallic: float = 0.0) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf is not None:
        bsdf.inputs["Base Color"].default_value = rgba
        bsdf.inputs["Roughness"].default_value = roughness
        bsdf.inputs["Metallic"].default_value = metallic
    return mat


def add_box(bm: bmesh.types.BMesh, cx: float, cy: float, cz: float, sx: float, sy: float, sz: float, mat_idx: int) -> None:
    hx, hy, hz = sx * 0.5, sy * 0.5, sz * 0.5
    v = [
        bm.verts.new((cx - hx, cy - hy, cz - hz)),
        bm.verts.new((cx + hx, cy - hy, cz - hz)),
        bm.verts.new((cx + hx, cy + hy, cz - hz)),
        bm.verts.new((cx - hx, cy + hy, cz - hz)),
        bm.verts.new((cx - hx, cy - hy, cz + hz)),
        bm.verts.new((cx + hx, cy - hy, cz + hz)),
        bm.verts.new((cx + hx, cy + hy, cz + hz)),
        bm.verts.new((cx - hx, cy + hy, cz + hz)),
    ]
    faces = [
        (v[0], v[1], v[5], v[4]),  # -Y
        (v[2], v[3], v[7], v[6]),  # +Y
        (v[1], v[2], v[6], v[5]),  # +X
        (v[3], v[0], v[4], v[7]),  # -X
        (v[4], v[5], v[6], v[7]),  # +Z
        (v[3], v[2], v[1], v[0]),  # -Z
    ]
    for verts in faces:
        f = bm.faces.new(verts)
        f.material_index = mat_idx
        f.smooth = False


def add_cylinder(bm: bmesh.types.BMesh, cx: float, cy: float, z0: float, z1: float, r_bot: float, r_top: float, segs: int, mat_idx: int, smooth: bool = True) -> None:
    bot = [bm.verts.new((cx + math.cos(i / segs * math.tau) * r_bot, cy + math.sin(i / segs * math.tau) * r_bot, z0)) for i in range(segs)]
    top = [bm.verts.new((cx + math.cos(i / segs * math.tau) * r_top, cy + math.sin(i / segs * math.tau) * r_top, z1)) for i in range(segs)]
    for i in range(segs):
        j = (i + 1) % segs
        f = bm.faces.new((bot[i], bot[j], top[j], top[i]))
        f.material_index = mat_idx
        f.smooth = smooth
    # Fan-triangulate caps to avoid tangent warnings
    bc = bm.verts.new((cx, cy, z0))
    tc = bm.verts.new((cx, cy, z1))
    for i in range(segs):
        j = (i + 1) % segs
        fb = bm.faces.new((bot[j], bot[i], bc))
        fb.material_index = mat_idx
        ft = bm.faces.new((top[i], top[j], tc))
        ft.material_index = mat_idx


def add_curved_roof(bm: bmesh.types.BMesh, mat_roof: int, mat_wood: int) -> None:
    n_rings = 6
    n_cols = 18
    for side in (-1.0, 1.0):
        grid = []
        grid_under = []
        for r in range(n_rings + 1):
            t = r / n_rings
            y_val = side * (ROOF_HALF_Y * (1.0 - t) + 0.14 * t)
            # Sweeping imperial concave curve
            z_base = EAVE_Z + (RIDGE_Z - EAVE_Z) * (t ** 1.48) + 0.22 * ((1.0 - t) ** 2.4)
            row = []
            row_u = []
            for c in range(n_cols + 1):
                u = c / n_cols
                x_val = -HALF_LEN + TOTAL_LEN * u
                # Subtle repeating tile rib modulation (every 0.66m -> clean distant silhouette)
                rib = 0.045 * math.sin(u * math.tau * 18.0) * (1.0 - t * 0.18)
                row.append(bm.verts.new((x_val, y_val, z_base + rib)))
                row_u.append(bm.verts.new((x_val, y_val, z_base - 0.14)))
            grid.append(row)
            grid_under.append(row_u)
        for r in range(n_rings):
            for c in range(n_cols):
                v00, v10, v11, v01 = grid[r][c], grid[r][c + 1], grid[r + 1][c + 1], grid[r + 1][c]
                f = bm.faces.new((v00, v10, v11, v01) if side < 0 else (v10, v00, v01, v11))
                f.material_index = mat_roof
                f.smooth = True
                u00, u10, u11, u01 = grid_under[r][c], grid_under[r][c + 1], grid_under[r + 1][c + 1], grid_under[r + 1][c]
                fu = bm.faces.new((u10, u00, u01, u11) if side < 0 else (u00, u10, u11, u01))
                fu.material_index = mat_wood
                fu.smooth = False
        # Eave fascia edge lip sealing top & bottom slopes
        for c in range(n_cols):
            v0, v1 = grid[0][c], grid[0][c + 1]
            u0, u1 = grid_under[0][c], grid_under[0][c + 1]
            fe = bm.faces.new((u0, u1, v1, v0) if side < 0 else (u1, u0, v0, v1))
            fe.material_index = mat_wood
            fe.smooth = False
    # Molded ridge beam running full 12.0m
    add_box(bm, 0.0, 0.0, RIDGE_Z + 0.10, TOTAL_LEN, 0.34, 0.24, mat_roof)
    # Visible eaves rafters (椽子) protruding rhythmically beneath front & back overhangs
    n_rafters = 24
    for i in range(n_rafters):
        rx = -HALF_LEN + (i + 0.5) * (TOTAL_LEN / n_rafters)
        for side in (-1.0, 1.0):
            add_box(bm, rx, side * (ROOF_HALF_Y - 0.38), EAVE_Z - 0.12, 0.10, 0.72, 0.10, mat_wood)


def assign_clean_uvs(mesh: bpy.types.Mesh, mat_names: list[str]) -> None:
    if not mesh.uv_layers:
        mesh.uv_layers.new(name="UVMap")
    uv_data = mesh.uv_layers.active.data
    verts = mesh.vertices
    for poly in mesh.polygons:
        mname = mat_names[poly.material_index] if poly.material_index < len(mat_names) else ""
        n = poly.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for li in poly.loop_indices:
            co = verts[mesh.loops[li].vertex_index].co
            if mname == "WF_SuzhouBeam":
                # Stretch painted frieze horizontally along X with 1x repeat per 4.0m bay!
                uv_data[li].uv = ((co.x + HALF_LEN) / BAY_LEN, (co.z - COL_TOP) / max(0.1, BEAM_TOP - COL_TOP))
            elif mname == "WF_RoofTiles":
                uv_data[li].uv = ((co.x + HALF_LEN) * 0.36, co.y * 0.42)
            elif mname == "WF_StonePlinth":
                if az >= ax and az >= ay:
                    uv_data[li].uv = (co.x * 0.25, co.y * 0.25)
                elif ay >= ax:
                    uv_data[li].uv = (co.x * 0.22, co.z * 0.22)
                else:
                    uv_data[li].uv = (co.y * 0.22, co.z * 0.22)
            else:
                if az >= ax and az >= ay:
                    uv_data[li].uv = (co.x * 0.5, co.y * 0.5)
                elif ay >= ax:
                    uv_data[li].uv = (co.x * 0.5, co.z * 0.5)
                else:
                    uv_data[li].uv = (co.y * 0.5, co.z * 0.5)


def render_4view(obj: bpy.types.Object) -> str:
    os.makedirs(CHECK_DIR, exist_ok=True)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE_NEXT"
    scene.render.resolution_x = 640
    scene.render.resolution_y = 640
    scene.view_settings.view_transform = "AgX"

    world = bpy.data.worlds.new("WFCheckWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = (0.76, 0.81, 0.88, 1.0)
    bg.inputs["Strength"].default_value = 0.95

    for energy, rot in [(3.0, (50, 8, -32)), (1.3, (64, 0, 148))]:
        ld = bpy.data.lights.new("Sun", type="SUN")
        ld.energy = energy
        lo = bpy.data.objects.new("Sun", ld)
        scene.collection.objects.link(lo)
        lo.rotation_euler = tuple(math.radians(a) for a in rot)

    ctr = Vector((0.0, 0.0, 2.2))
    dist = 17.5
    cd = bpy.data.cameras.new("Cam")
    cd.lens = 45.0
    co = bpy.data.objects.new("Cam", cd)
    scene.collection.objects.link(co)
    scene.camera = co

    views = [
        ("front", Vector((0.0, -dist, 2.5))),
        ("hero", Vector((dist * 0.65, -dist * 0.72, 4.2))),
        ("side", Vector((dist, -1.0, 2.5))),
        ("back", Vector((0.0, dist, 2.8))),
    ]
    paths = []
    for tag, off in views:
        co.location = ctr + off
        co.rotation_euler = (ctr - co.location).to_track_quat("-Z", "Y").to_euler()
        p = os.path.join(CHECK_DIR, f"WaterfrontCorridorBay_{tag}.png")
        scene.render.filepath = p
        bpy.ops.render.render(write_still=True)
        paths.append(p)

    out_sheet = os.path.join(CHECK_DIR, "WaterfrontCorridorBay_check.png")
    subprocess.run([
        "ffmpeg", "-y", "-hide_banner", "-loglevel", "error",
        "-i", paths[0], "-i", paths[1], "-i", paths[2], "-i", paths[3],
        "-filter_complex", "[0:v][1:v][2:v][3:v]xstack=inputs=4:layout=0_0|w0_0|0_h0|w0_h0[v]",
        "-map", "[v]", out_sheet,
    ], check=True)
    return out_sheet


def main() -> None:
    os.makedirs(os.path.dirname(OUT_GLB), exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)

    mats = [
        make_mat("WF_StonePlinth", (0.64, 0.66, 0.68, 1.0), 0.86),
        make_mat("WF_VermilionWood", (0.42, 0.09, 0.07, 1.0), 0.56),
        make_mat("WF_SuzhouBeam", (0.14, 0.30, 0.25, 1.0), 0.52),
        make_mat("WF_RoofTiles", (0.18, 0.21, 0.25, 1.0), 0.48),
        make_mat("WF_LanternWood", (0.18, 0.08, 0.06, 1.0), 0.62),
        make_mat("WF_LanternPaper", (0.94, 0.68, 0.34, 1.0), 0.45),
    ]
    mat_names = [m.name for m in mats]
    I_STONE, I_RED, I_BEAM, I_ROOF, I_LWOOD, I_LPAPER = 0, 1, 2, 3, 4, 5

    bm = bmesh.new()

    # 1. Seamless limestone plinth + buried foot (-1.5m .. +0.25m)
    add_box(bm, 0.0, 0.0, (FOOT_BOT + PLINTH_TOP) * 0.5, TOTAL_LEN, 4.95, PLINTH_TOP - FOOT_BOT, I_STONE)
    add_box(bm, 0.0, 0.0, PLINTH_TOP + 0.03, TOTAL_LEN, 5.10, 0.08, I_STONE)

    # 2. Recessed rear imperial gallery wall with dado & upper frieze framing (faces hill)
    add_box(bm, 0.0, COL_Y_BACK + 0.36, 1.92, TOTAL_LEN, 0.38, 3.32, I_RED)
    add_box(bm, 0.0, COL_Y_BACK + 0.14, 0.68, TOTAL_LEN, 0.26, 0.86, I_STONE)

    # 3. Columns (3 bays -> boundaries at -6, -2, +2, +6; inset end columns slightly so tiled modules kiss cleanly)
    col_xs = [-5.80, -2.0, 2.0, 5.80]
    for cx in col_xs:
        for cy in (COL_Y_FRONT, COL_Y_BACK):
            # Stone drum base (柱础)
            add_cylinder(bm, cx, cy, PLINTH_TOP, PLINTH_TOP + 0.18, 0.27, 0.24, 12, I_STONE, True)
            # Smooth vermilion timber column
            add_cylinder(bm, cx, cy, PLINTH_TOP + 0.18, COL_TOP, 0.19, 0.18, 12, I_RED, True)

    # 4. Suzhou painted frieze beams (苏式彩画梁枋) & longitudinal tie beams
    for cy in (COL_Y_FRONT, COL_Y_BACK):
        add_box(bm, 0.0, cy, (COL_TOP + BEAM_TOP) * 0.5, TOTAL_LEN, 0.42, BEAM_TOP - COL_TOP, I_BEAM)
        # Decorative narrow vermilion lower architrave & upper cornice trim framing the Suzhou painting
        add_box(bm, 0.0, cy, COL_TOP + 0.04, TOTAL_LEN, 0.48, 0.10, I_RED)
        add_box(bm, 0.0, cy, BEAM_TOP - 0.04, TOTAL_LEN, 0.52, 0.10, I_RED)
        # Solid eave purlin sealing the seam between the beam top and curved roof slope (zero daylight gap!)
        add_box(bm, 0.0, cy, BEAM_TOP + 0.28, TOTAL_LEN, 0.52, 0.60, I_RED)
    # Recessed dark ceiling deck closing underside of roof so high-angle & back views are 100% solid
    add_box(bm, 0.0, 0.0, BEAM_TOP + 0.08, TOTAL_LEN, COL_Y_BACK - COL_Y_FRONT + 0.10, 0.18, I_RED)
    # Cross tie beams spanning front-to-back at each bay line
    for bx in (-6.0, -2.0, 2.0, 6.0):
        add_box(bm, bx, 0.0, COL_TOP + 0.22, 0.30, COL_Y_BACK - COL_Y_FRONT, 0.36, I_BEAM)

    # 5. Front lakeshore Meirenkao bench-railings (美人靠), openwork spandrel frets (倒挂楣子) & 3 bay hanging lanterns
    for b in range(NUM_BAYS):
        bx_c = -4.0 + b * BAY_LEN
        # Bench seat & backrest rail between columns (leave slight column clearance)
        add_box(bm, bx_c, COL_Y_FRONT + 0.04, 0.78, 3.55, 0.48, 0.08, I_RED)
        add_box(bm, bx_c, COL_Y_FRONT - 0.16, 1.18, 3.55, 0.08, 0.08, I_RED)
        add_box(bm, bx_c, COL_Y_FRONT - 0.14, 0.50, 3.55, 0.06, 0.46, I_RED)
        for st_x in (-1.2, 0.0, 1.2):
            add_box(bm, bx_c + st_x, COL_Y_FRONT - 0.14, 0.98, 0.08, 0.08, 0.42, I_RED)
        # Carved openwork spandrel band (倒挂楣子) directly under the painted beam
        add_box(bm, bx_c, COL_Y_FRONT, COL_TOP - 0.30, 3.55, 0.10, 0.07, I_RED)
        for sp_i in range(7):
            spx = bx_c - 1.50 + sp_i * 0.50
            add_box(bm, spx, COL_Y_FRONT, COL_TOP - 0.14, 0.06, 0.08, 0.30, I_RED)

        # Hanging hexagonal palace lantern centered in each 4.0m bay under the front eave
        ly = COL_Y_FRONT - 0.24
        add_cylinder(bm, bx_c, ly, COL_TOP - 0.05, COL_TOP - 0.44, 0.02, 0.02, 6, I_LWOOD, False)
        add_cylinder(bm, bx_c, ly, COL_TOP - 0.52, COL_TOP - 0.42, 0.24, 0.08, 6, I_LWOOD, False)  # top cap
        add_cylinder(bm, bx_c, ly, COL_TOP - 0.98, COL_TOP - 0.52, 0.19, 0.22, 6, I_LPAPER, True)   # glowing paper core
        add_cylinder(bm, bx_c, ly, COL_TOP - 1.08, COL_TOP - 0.98, 0.10, 0.22, 6, I_LWOOD, False) # bottom rim
        add_cylinder(bm, bx_c, ly, COL_TOP - 1.28, COL_TOP - 1.08, 0.03, 0.05, 6, I_RED, False)   # tassel

    # 6. Sweeping concave upturned tiled roof + eaves rafters + ridge beam
    add_curved_roof(bm, I_ROOF, I_RED)

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new("WaterfrontCorridorBayMesh")
    bm.to_mesh(mesh)
    bm.free()

    for m in mats:
        mesh.materials.append(m)
    assign_clean_uvs(mesh, mat_names)

    obj = bpy.data.objects.new("WaterfrontCorridorBay", mesh)
    bpy.context.collection.objects.link(obj)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj

    tris = sum(max(0, len(p.vertices) - 2) for p in mesh.polygons)
    bpy.ops.export_scene.gltf(
        filepath=OUT_GLB,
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
    sheet = render_4view(obj)
    print("WF_KIT_OK", json.dumps({
        "out_glb": OUT_GLB,
        "tris": tris,
        "bytes": os.path.getsize(OUT_GLB),
        "materials": mat_names,
        "check_sheet": sheet,
    }, ensure_ascii=False))


if __name__ == "__main__":
    main()
