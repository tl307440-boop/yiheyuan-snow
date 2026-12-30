"""Frame Blender 3D viewports in Material Preview when opening bridge_and_boat_v2.blend for inspection."""
import bpy

def _frame():
    sc = bpy.data.scenes.get("MarbleBoat_V2") or bpy.context.scene
    bpy.context.window.scene = sc
    for win in bpy.context.window_manager.windows:
        for area in win.screen.areas:
            if area.type == "VIEW_3D":
                for sp in area.spaces:
                    if sp.type == "VIEW_3D":
                        sp.shading.type = "MATERIAL"
                        sp.clip_end = 1500.0
                for region in area.regions:
                    if region.type == "WINDOW":
                        try:
                            with bpy.context.temp_override(window=win, area=area, region=region):
                                bpy.ops.view3d.view_all(center=False)
                        except Exception:
                            pass
    return None

bpy.app.timers.register(_frame, first_interval=0.6)
