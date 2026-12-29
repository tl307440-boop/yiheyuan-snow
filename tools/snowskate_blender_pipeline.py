"""
Snowskate Blender 4.3.2 Asset & Preview Pipeline
- Cleans decoded Tripo GLB (removes stray Icosphere, verifies orientation)
- Normalizes to length 0.820m (+Y Blender / -Z Godot), width 0.220m (X), proportional Z thickness/rocker
- Bakes Origin (0, 0, 0) strictly at top-center surface of the deck (nose forward +Y_blender / -Z_godot)
- Exports D:/godot/颐和园/TripoModels/Snowskate/Snowskate.glb with 4K PBR textures intact
- Renders snowskate_turnaround.png (top, hero 3/4, pure side, grooved bottom)
- Renders snowskate_scale_check.png (side-by-side & standing-on-deck comparison with 1.58m LolitaPlayer.glb)
- Saves D:/godot/颐和园/tools/snowskate_preview.blend in MATERIAL viewport shading for live user inspection
"""

import math
import os
import subprocess
import bpy
from mathutils import Matrix, Vector

INPUT_GLB = r"D:\godot\颐和园\assets\models\props\raw_snowskate\Snowskate_decoded.glb"
OUTPUT_GLB = r"D:\godot\颐和园\TripoModels\Snowskate\Snowskate.glb"
LOLITA_GLB = r"D:\godot\颐和园\TripoModels\LolitaPlayer\LolitaPlayer.glb"
RENDER_DIR = r"C:\Users\fuyuhao\.gemini\antigravity\brain\a084ad64-821e-46a9-84a8-1f6881101dbd\scratch\snowskate_renders"
PREVIEW_BLEND = r"D:\godot\颐和园\tools\snowskate_preview.blend"

TARGET_LENGTH_Y = 0.820
TARGET_WIDTH_X = 0.220

# Flip switches in case visual inspection shows top/bottom or nose/tail reversed
FLIP_UPSIDE_DOWN = False
FLIP_YAW_180 = False


def clear_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def remove_stray_objects() -> None:
    for obj in list(bpy.data.objects):
        if obj.type == "MESH" and obj.name.lower().startswith("icosphere"):
            mesh_data = obj.data
            bpy.data.objects.remove(obj, do_unlink=True)
            if mesh_data and mesh_data.users == 0:
                bpy.data.meshes.remove(mesh_data)


def normalize_snowskate(obj) -> dict:
    # Bake current object world transform into vertices cleanly
    world_mat = obj.matrix_world.copy()
    obj.parent = None
    obj.location = (0.0, 0.0, 0.0)
    obj.rotation_euler = (0.0, 0.0, 0.0)
    obj.scale = (1.0, 1.0, 1.0)

    verts = obj.data.vertices
    for v in verts:
        v.co = world_mat @ v.co

    if FLIP_UPSIDE_DOWN:
        rot_flip = Matrix.Rotation(math.pi, 4, "Y")
        for v in verts:
            v.co = rot_flip @ v.co
    if FLIP_YAW_180:
        rot_yaw = Matrix.Rotation(math.pi, 4, "Z")
        for v in verts:
            v.co = rot_yaw @ v.co

    pts = [v.co for v in verts]
    raw_span_x = max(0.001, max(p.x for p in pts) - min(p.x for p in pts))
    raw_span_y = max(0.001, max(p.y for p in pts) - min(p.y for p in pts))

    sx = TARGET_WIDTH_X / raw_span_x
    sy = TARGET_LENGTH_Y / raw_span_y
    sz = sy  # preserve deck thickness & rocker aspect cleanly along length

    scale_m = Matrix.Diagonal((sx, sy, sz, 1.0))
    for v in verts:
        v.co = scale_m @ v.co

    pts = [v.co for v in verts]
    mid_x = 0.5 * (min(p.x for p in pts) + max(p.x for p in pts))
    mid_y = 0.5 * (min(p.y for p in pts) + max(p.y for p in pts))

    # Center X/Y first, then locate deck top-center Z at (0, 0)
    for v in verts:
        v.co.x -= mid_x
        v.co.y -= mid_y

    pts = [v.co for v in verts]
    center_samples = [p for p in pts if abs(p.x) < 0.035 and abs(p.y) < 0.045]
    if not center_samples:
        center_samples = [p for p in pts if abs(p.y) < 0.08]
    z_top_center = max(p.z for p in center_samples)
    z_bottom_center = min(p.z for p in center_samples)

    for v in verts:
        v.co.z -= z_top_center
    obj.data.update()

    # Check both ends (+Y nose vs -Y tail) curvature & thickness after Origin baking
    final_pts = [v.co for v in verts]
    min_x, max_x = min(p.x for p in final_pts), max(p.x for p in final_pts)
    min_y, max_y = min(p.y for p in final_pts), max(p.y for p in final_pts)
    min_z, max_z = min(p.z for p in final_pts), max(p.z for p in final_pts)

    stats = {
        "verts": len(verts),
        "polys": len(obj.data.polygons),
        "span_x": round(max_x - min_x, 4),
        "span_y": round(max_y - min_y, 4),
        "span_z": round(max_z - min_z, 4),
        "min_z": round(min_z, 4),
        "max_z": round(max_z, 4),
        "deck_bottom_z": round(z_bottom_center - z_top_center, 4),
        "z_top_center": 0.0,
        "center_thickness": round(z_top_center - z_bottom_center, 4),
    }
    return stats


def polish_materials(obj) -> None:
    for idx, mat in enumerate(obj.data.materials):
        if mat:
            mat.name = "Snowskate_PBR_Mat" if idx == 0 else f"Snowskate_PBR_Mat_{idx}"


def export_game_glb(board_obj) -> None:
    os.makedirs(os.path.dirname(OUTPUT_GLB), exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    board_obj.select_set(True)
    bpy.context.view_layer.objects.active = board_obj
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
        export_animations=False,
    )
    print("EXPORTED_GLB:", OUTPUT_GLB, "bytes=", os.path.getsize(OUTPUT_GLB))


def aim_camera(cam_obj, cam_pos, target, lens=50.0) -> None:
    cam_obj.data.lens = lens
    cam_obj.location = Vector(cam_pos)
    direction = Vector(target) - Vector(cam_pos)
    cam_obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()


def add_area(scene, name, loc, target, energy, size, color=(1.0, 1.0, 1.0)):
    ldata = bpy.data.lights.new(name=name, type="AREA")
    ldata.energy = energy
    ldata.size = size
    ldata.color = color
    lobj = bpy.data.objects.new(name, ldata)
    scene.collection.objects.link(lobj)
    lobj.location = Vector(loc)
    direction = Vector(target) - Vector(loc)
    lobj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    return lobj


def setup_studio(board_stats: dict) -> tuple:
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE_NEXT"
    scene.render.resolution_percentage = 100
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Base Contrast"
    scene.view_settings.exposure = 0.10

    world = bpy.data.worlds.new("StudioWorld")
    scene.world = world
    world.use_nodes = True
    wt = world.node_tree
    wt.nodes.clear()
    bg = wt.nodes.new("ShaderNodeBackground")
    bg.inputs["Color"].default_value = (0.80, 0.84, 0.90, 1.0)
    bg.inputs["Strength"].default_value = 0.90
    out_w = wt.nodes.new("ShaderNodeOutputWorld")
    wt.links.new(bg.outputs["Background"], out_w.inputs["Surface"])

    # Floor top sits cleanly at World Z = 0.0
    bpy.ops.mesh.primitive_cylinder_add(vertices=64, radius=2.4, depth=0.02, location=(0.0, 0.0, -0.01))
    floor = bpy.context.active_object
    floor.name = "StudioFloor"
    fmat = bpy.data.materials.new("StudioFloorMat")
    fmat.use_nodes = True
    fbsdf = fmat.node_tree.nodes.get("Principled BSDF")
    fbsdf.inputs["Base Color"].default_value = (0.88, 0.91, 0.95, 1.0)
    fbsdf.inputs["Roughness"].default_value = 0.90
    floor.data.materials.append(fmat)

    key = add_area(scene, "KeyLight", (1.6, 1.8, 2.2), (0.0, 0.0, 0.15), 110.0, 2.0, (1.0, 0.97, 0.94))
    fill = add_area(scene, "FillLight", (-1.8, 1.4, 1.4), (0.0, 0.0, 0.15), 65.0, 2.5, (0.90, 0.94, 1.0))
    rim = add_area(scene, "RimLight", (0.2, -2.0, 1.8), (0.0, 0.0, 0.20), 80.0, 1.8, (0.95, 0.97, 1.0))
    under = add_area(scene, "UnderLight", (0.95, -0.35, -0.75), (0.0, 0.0, 0.0), 65.0, 1.2, (0.98, 0.98, 1.0))
    under.hide_render = True
    under.hide_viewport = True

    cam_data = bpy.data.cameras.new("StudioCam")
    cam_data.lens = 50.0
    cam_obj = bpy.data.objects.new("StudioCam", cam_data)
    scene.collection.objects.link(cam_obj)
    scene.camera = cam_obj

    return scene, cam_obj, floor, {"key": key, "fill": fill, "rim": rim, "under": under}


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


def import_lolita_actor(scene):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=LOLITA_GLB)
    remove_stray_objects()
    added = [o for o in bpy.data.objects if o not in before]
    arm = next(o for o in added if o.type == "ARMATURE")
    arm.name = "LolitaArmature"

    # Set Idle frame 0 if present so she stands naturally
    idle_act = next((a for a in bpy.data.actions if "idle" in a.name.lower()), None)
    if arm.animation_data:
        for tr in arm.animation_data.nla_tracks:
            tr.mute = True
        if idle_act:
            arm.animation_data.action = idle_act
            scene.frame_set(int(round(idle_act.frame_range[0])))
    bpy.context.view_layer.update()
    return arm


def set_viewport_material_mode() -> None:
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type == "VIEW_3D":
                for space in area.spaces:
                    if space.type == "VIEW_3D":
                        space.shading.type = "MATERIAL"
                        space.shading.use_scene_lights = True
                        space.shading.use_scene_world = False


def main() -> None:
    os.makedirs(RENDER_DIR, exist_ok=True)
    clear_scene()
    bpy.ops.import_scene.gltf(filepath=INPUT_GLB)
    remove_stray_objects()

    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    if len(meshes) != 1:
        raise RuntimeError(f"Expected 1 mesh in Snowskate_decoded.glb, found {len(meshes)}: {[m.name for m in meshes]}")
    board = meshes[0]
    board.name = "Snowskate"
    board.data.name = "SnowskateMesh"

    stats = normalize_snowskate(board)
    polish_materials(board)
    print("SNOWSKATE_NORMALIZED_STATS:", stats)

    # Export game-ready GLB before adding studio rig / Lolita
    export_game_glb(board)

    scene, cam, floor, lights = setup_studio(stats)
    # Rest the board cleanly on the Z=0 StudioFloor for studio previews
    z_lift = -stats["min_z"]
    board.location = (0.0, 0.0, z_lift)
    bpy.context.view_layer.update()

    # 1. Turnaround 2x2 (1600x1600)
    turn_files = []

    # Tile 1: Top deck view (+Z looking down; -Z Godot nose points to top of frame)
    aim_camera(cam, (0.0, -0.02, 1.38), (0.0, 0.0, z_lift), lens=50.0)
    p = os.path.join(RENDER_DIR, "turn_top.png")
    render_to(scene, p, 800, 800)
    turn_files.append(p)

    # Tile 2: 3/4 Hero angle showing camber, concave & cloud graphics
    aim_camera(cam, (0.68, 0.72, 0.42), (0.0, 0.0, z_lift), lens=50.0)
    p = os.path.join(RENDER_DIR, "turn_hero.png")
    render_to(scene, p, 800, 800)
    turn_files.append(p)

    # Tile 3: Pure side profile proving wheelless twin-tip rocker (framed with generous tip margin)
    aim_camera(cam, (1.52, 0.0, 0.048), (0.0, 0.0, 0.032), lens=48.0)
    p = os.path.join(RENDER_DIR, "turn_side.png")
    render_to(scene, p, 800, 800)
    turn_files.append(p)

    # Tile 4: Grooved bottom view (-Z looking up)
    floor.hide_render = True
    lights["under"].hide_render = False
    aim_camera(cam, (0.16, -0.02, -1.28), (0.0, 0.0, z_lift), lens=50.0)
    p = os.path.join(RENDER_DIR, "turn_bottom.png")
    render_to(scene, p, 800, 800)
    turn_files.append(p)

    lights["under"].hide_render = True
    floor.hide_render = False
    ffmpeg_grid(turn_files, os.path.join(RENDER_DIR, "snowskate_turnaround.png"), 2, 2)

    # 2. Scale Comparison with 1.58m LolitaPlayer (1600x900 2x1)
    lolita_arm = import_lolita_actor(scene)

    # Re-aim studio lights gently for full character framing
    lights["key"].location = (1.8, 2.2, 2.3)
    lights["key"].data.energy = 145.0
    lights["fill"].location = (-2.0, 1.8, 1.6)
    lights["fill"].data.energy = 80.0
    lights["rim"].location = (0.2, -2.2, 2.0)
    lights["rim"].data.energy = 95.0

    scale_files = []

    # Left: Side-by-side comparison on studio floor
    board.location = (-0.28, 0.0, z_lift)
    board.rotation_euler = (0.0, 0.0, math.radians(18.0))
    lolita_arm.location = (0.34, 0.0, 0.0)
    lolita_arm.rotation_euler = (0.0, 0.0, 0.0)
    bpy.context.view_layer.update()
    aim_camera(cam, (0.10, 2.65, 0.90), (0.05, 0.0, 0.72), lens=48.0)
    p = os.path.join(RENDER_DIR, "scale_beside.png")
    render_to(scene, p, 800, 900)
    scale_files.append(p)

    # Right: Closer view standing centered on the deck top surface (Origin z=0 -> world z=z_lift)
    board.location = (0.0, 0.0, z_lift)
    board.rotation_euler = (0.0, 0.0, 0.0)
    lolita_arm.location = (0.0, 0.0, z_lift)
    lolita_arm.rotation_euler = (0.0, 0.0, math.radians(-78.0))
    bpy.context.view_layer.update()
    aim_camera(cam, (1.28, 0.92, 0.56), (0.0, 0.0, 0.42), lens=50.0)
    p = os.path.join(RENDER_DIR, "scale_standing.png")
    render_to(scene, p, 800, 900)
    scale_files.append(p)

    ffmpeg_grid(scale_files, os.path.join(RENDER_DIR, "snowskate_scale_check.png"), 2, 1)

    # 3. Clean layout for headed user inspection in Blender GUI
    board.location = (0.0, 0.0, z_lift)
    board.rotation_euler = (0.0, 0.0, 0.0)
    lolita_arm.location = (0.58, 0.0, 0.0)
    lolita_arm.rotation_euler = (0.0, 0.0, 0.0)
    bpy.context.view_layer.update()
    set_viewport_material_mode()
    bpy.ops.wm.save_as_mainfile(filepath=PREVIEW_BLEND)
    print("SAVED_PREVIEW_BLEND:", PREVIEW_BLEND)
    print("SNOWSKATE_PIPELINE_DONE")


if __name__ == "__main__":
    main()
