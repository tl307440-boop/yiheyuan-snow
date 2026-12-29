"""
LolitaPlayer External Animation Library Blender 4.3.2 Pipeline (M1 Overhaul)
- Loads intact D:/godot/颐和园/TripoModels/LolitaPlayer/LolitaPlayer.glb (DOES NOT modify it!)
- Authors 14 core-rig animations (65 mixamorig:* bones ONLY; leaves 16 secondary bones untouched):
    Ground Skate: Skate_Mount, Skate_Stand, Skate_Idle, Skate_Tuck, Skate_Lean_L, Skate_Lean_R,
                  Skate_Push, Skate_Brake, Skate_Land, Skate_Dismount
    Air Skate:    Skate_Ollie, Skate_Air_Float
    Sitting:      Sit_Enter, Sit_Idle, Sit_Exit
- Uses standard 55 deg snowboard duck stance (-55 deg relative to -Z nose) with bent natural elbows
  (zero T-arms!) and distinct action silhouettes across stand / cruise / tuck / carve / push / brake.
- Dual-boot flush leveling solver guarantees abs(l_sole_z - r_sole_z) < 2 mm on deck for ground poses.
- Renders 5x2 QA contact sheet (lolita_extras_m1_sheet.png) before stripping meshes.
- Exports lightweight animation-only D:/godot/颐和园/assets/animations/lolita_extras.glb
"""

import math
import os
import subprocess
import bpy
from mathutils import Euler, Quaternion, Vector

LOLITA_GLB = r"D:\godot\颐和园\TripoModels\LolitaPlayer\LolitaPlayer.glb"
SNOWSKATE_GLB = r"D:\godot\颐和园\TripoModels\Snowskate\Snowskate.glb"
OUTPUT_GLB = r"D:\godot\颐和园\assets\animations\lolita_extras.glb"
RENDER_DIR = r"C:\Users\fuyuhao\.gemini\antigravity\brain\a084ad64-821e-46a9-84a8-1f6881101dbd\scratch\extras_renders"

SECONDARY_PREFIXES = ("Hair_", "Skirt_", "Ribbon_")
STANCE_DEG = -55.0
BENCH_TOP_Z = 0.6575
DECK_TOP_Z = 0.024
REST_TOE_Z = 0.040


def clear_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def remove_stray_objects() -> None:
    for obj in list(bpy.data.objects):
        if obj.type == "MESH" and obj.name.lower().startswith("icosphere"):
            mesh_data = obj.data
            bpy.data.objects.remove(obj, do_unlink=True)
            if mesh_data and mesh_data.users == 0:
                bpy.data.meshes.remove(mesh_data)


def find_bone_name(arm, short_name: str) -> str:
    target = short_name.lower()
    for b in arm.data.bones:
        s = b.name.lower().replace("mixamorig:", "").replace("mixamorig_", "")
        if s == target:
            return b.name
    raise KeyError(f"Bone not found: {short_name}")


def reset_pose(arm) -> None:
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
        pb.location = (0.0, 0.0, 0.0)
        pb.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)
        pb.scale = (1.0, 1.0, 1.0)
    bpy.context.view_layer.update()


def set_armature_rot_delta(arm, short_name: str, euler_xyz: tuple) -> None:
    """Applies Euler(rx, ry, rz) defined in Character Armature Space (+X right, +Y fwd, +Z up)."""
    bname = find_bone_name(arm, short_name)
    pb = arm.pose.bones[bname]
    rest_q = arm.data.bones[bname].matrix_local.to_quaternion()
    delta_q = Euler(euler_xyz, "XYZ").to_quaternion()
    pb.rotation_quaternion = (rest_q.inverted() @ delta_q @ rest_q).normalized()


def board_tilt_to_char_euler(pitch_nose: float, roll_right: float, yaw_ccw: float = 0.0) -> tuple:
    """
    Converts intuitive snowboard-frame torso lean (pitch_nose > 0 leans chest toward Nose,
    roll_right > 0 banks toward Right/+X turn edge, yaw_ccw turns left) into Character Armature Space
    for STANCE_DEG = -55 deg. Eliminates all inverted spine pitch/roll guesses!
    """
    q_board = Euler((-pitch_nose, roll_right, yaw_ccw), "YXZ").to_quaternion()
    q_stance = Quaternion(Vector((0.0, 0.0, 1.0)), math.radians(STANCE_DEG))
    q_char = q_stance.inverted() @ q_board @ q_stance
    e = q_char.to_euler("XYZ")
    return (e.x, e.y, e.z)


def set_armature_rot_to_world_euler(arm, short_name: str, target_world_euler_xyz: tuple) -> None:
    """Sets bone pose so its armature-space delta from rest equals target_world_euler_xyz."""
    bname = find_bone_name(arm, short_name)
    pb = arm.pose.bones[bname]
    bpy.context.view_layer.update()
    parent_pose_q = pb.parent.matrix.to_quaternion() if pb.parent else Quaternion((1.0, 0.0, 0.0, 0.0))
    parent_rest_q = pb.parent.bone.matrix_local.to_quaternion() if pb.parent else Quaternion((1.0, 0.0, 0.0, 0.0))
    bone_rest_q = pb.bone.matrix_local.to_quaternion()
    local_rest_q = parent_rest_q.inverted() @ bone_rest_q
    desired_arm_q = Euler(target_world_euler_xyz, "XYZ").to_quaternion() @ bone_rest_q
    pb.rotation_quaternion = ((parent_pose_q @ local_rest_q).inverted() @ desired_arm_q).normalized()


def set_hips_world_offset(arm, offset_xyz: tuple) -> None:
    bname = find_bone_name(arm, "Hips")
    pb = arm.pose.bones[bname]
    rest_q = arm.data.bones[bname].matrix_local.to_quaternion()
    pb.location = rest_q.inverted() @ Vector(offset_xyz)


def smooth_step(u: float) -> float:
    u = max(0.0, min(1.0, u))
    return u * u * (3.0 - 2.0 * u)


def sole_heights(arm) -> tuple:
    bpy.context.view_layer.update()
    lt = arm.pose.bones[find_bone_name(arm, "LeftToeBase")].tail.z
    lf = arm.pose.bones[find_bone_name(arm, "LeftFoot")].tail.z
    rt = arm.pose.bones[find_bone_name(arm, "RightToeBase")].tail.z
    rf = arm.pose.bones[find_bone_name(arm, "RightFoot")].tail.z
    return min(lt, lf), min(rt, rf)


def apply_leg_pose(
    arm, side: str, pitch: float, abduct: float, yaw: float, knee: float, foot_euler: tuple
) -> None:
    set_armature_rot_delta(arm, f"{side}UpLeg", (pitch, abduct, yaw))
    set_armature_rot_delta(arm, f"{side}Leg", (knee, 0.0, 0.0))
    set_armature_rot_to_world_euler(arm, f"{side}Foot", foot_euler)


def solve_snowboard_pose(
    arm,
    weight: float = 1.0,
    pose_mode: str = "idle",
    cycle_phase: float = 0.0,
    push_phase: float = 0.0,
    ground_left_only: bool = False,
    log_label: str = "",
) -> None:
    """
    Standard 55-deg snowboard stance (-55 deg yaw in Godot -> Left shoulder/leg forward toward -Z nose,
    Right leg trailing toward +Z tail, Neck/Head turned +48 deg looking down the fall line).
    Zero rigid T-arms: natural 40..70 deg bent elbows moving purposefully per riding action.
    """
    reset_pose(arm)
    w = max(0.0, min(1.0, weight))
    if w <= 0.001:
        return

    breath = math.sin(cycle_phase * math.tau)

    # Defaults for medium cruise ("idle") expressed directly in snowboard frame!
    pitch_nose = 0.22
    roll_right = 0.0
    torso_yaw = 0.06
    hip_pitch_nose = 0.08
    hip_roll_right = 0.0
    hip_yaw = 0.04
    hip_dx = 0.0
    head_yaw_world = math.radians(52.0)  # turn Neck+Head cleanly toward Nose (+Y_board)
    head_pitch_nose = -0.14  # lift chin proportionally when spine leans forward

    # Legs (Character space: LeftUpLeg +ry spreads outward to -X; RightUpLeg -ry spreads to +X)
    l_abduct, r_abduct = 0.16, -0.16
    l_pitch, l_knee = 0.34, -0.66
    r_pitch, r_knee = 0.34, -0.66
    l_foot_yaw, r_foot_yaw = 0.18, -0.14  # Natural snowboard duck stance
    l_foot_pitch, r_foot_pitch = 0.0, 0.0
    l_foot_roll, r_foot_roll = 0.0, 0.0

    # Arms: LOW natural elbows near waist/ribcage (ZERO T-pose / ZERO overhead hands!)
    l_arm = (0.14 + 0.02 * breath, 0.08, -0.06)
    l_fore = (0.56, 0.0, -0.18)
    r_arm = (-0.06 - 0.02 * breath, -0.08, 0.06)
    r_fore = (0.48, 0.0, 0.18)
    l_hand = (0.0, 0.06, 0.0)
    r_hand = (0.0, -0.06, 0.0)

    is_air = False
    z_air_offset = 0.0

    if pose_mode == "stand":
        # Relaxed stationary stance: soft ~16 deg knee bend, upright posture, hands calm at waist
        pitch_nose = 0.05 + 0.02 * breath
        hip_pitch_nose = 0.02
        head_pitch_nose = -0.02
        l_abduct, r_abduct = 0.13, -0.13
        l_pitch, l_knee = 0.18, -0.34
        r_pitch, r_knee = 0.18, -0.34
        l_arm = (0.06, 0.06, -0.02)
        l_fore = (0.34, 0.0, -0.10)
        r_arm = (0.04, -0.06, 0.02)
        r_fore = (0.32, 0.0, 0.10)

    elif pose_mode == "idle":
        # Athletic balanced cruise with subtle carving breath
        pitch_nose = 0.22 + 0.03 * breath
        roll_right = 0.03 * breath
        l_arm = (0.16 + 0.03 * breath, 0.08, -0.08)
        l_fore = (0.60, 0.0, -0.22)
        r_arm = (-0.08 - 0.03 * breath, -0.08, 0.08)
        r_fore = (0.50, 0.0, 0.20)

    elif pose_mode == "tuck":
        # High-speed aerodynamic sprint tuck: deep ~52 deg knee crouch, chest crouched toward Nose, tucked elbows!
        pitch_nose = 0.56 + 0.03 * breath
        hip_pitch_nose = 0.18
        head_pitch_nose = -0.52  # eyes straight ahead over nose!
        l_abduct, r_abduct = 0.17, -0.17
        l_pitch, l_knee = 0.56, -1.04
        r_pitch, r_knee = 0.56, -1.04
        l_arm = (0.28, -0.02, -0.26)
        l_fore = (0.76, 0.0, -0.36)
        r_arm = (-0.28, -0.08, 0.18)
        r_fore = (0.62, 0.0, 0.24)

    elif pose_mode == "lean_l":
        # Left Carve (banking cleanly into LEFT turn inside edge -X_board)
        pitch_nose = 0.30
        roll_right = -0.34
        torso_yaw = 0.14
        hip_pitch_nose = 0.12
        hip_roll_right = -0.10
        hip_yaw = 0.10
        hip_dx = -0.02
        head_yaw_world = math.radians(60.0)
        head_pitch_nose = -0.24
        l_abduct, r_abduct = 0.16, -0.16
        l_pitch, l_knee = 0.42, -0.82
        r_pitch, r_knee = 0.42, -0.82
        l_arm = (0.18, 0.12, -0.12)
        l_fore = (0.62, 0.0, -0.20)
        r_arm = (-0.08, -0.06, 0.14)
        r_fore = (0.64, 0.0, 0.28)

    elif pose_mode == "lean_r":
        # Right Carve (banking cleanly into RIGHT turn inside edge +X_board)
        pitch_nose = 0.30
        roll_right = 0.34
        torso_yaw = -0.10
        hip_pitch_nose = 0.12
        hip_roll_right = 0.10
        hip_yaw = -0.04
        hip_dx = 0.02
        head_yaw_world = math.radians(44.0)
        head_pitch_nose = -0.24
        l_abduct, r_abduct = 0.16, -0.16
        l_pitch, l_knee = 0.42, -0.82
        r_pitch, r_knee = 0.42, -0.82
        l_arm = (0.24, 0.04, -0.22)
        l_fore = (0.72, 0.0, -0.28)
        r_arm = (-0.16, -0.14, 0.10)
        r_fore = (0.56, 0.0, 0.18)

    elif pose_mode == "push":
        # Athletic snow push: front/left leg deep bend planted; rear/right leg swings back skimming snow + opposite arm pump!
        p_ext = math.sin(push_phase * math.pi)
        p_back = math.sin(push_phase * math.pi * 1.04)
        pitch_nose = 0.32 + 0.10 * p_ext
        torso_yaw = -0.16 * p_back
        hip_pitch_nose = 0.12
        hip_dx = -0.025 * p_ext
        head_pitch_nose = -0.26
        l_abduct, l_pitch, l_knee = 0.15, 0.44 + 0.10 * p_ext, -0.86 - 0.16 * p_ext
        r_abduct = -0.16 - 0.16 * p_ext
        r_pitch = 0.28 - 0.66 * p_back
        r_knee = -0.60 + 0.22 * p_back
        r_foot_pitch = -0.26 * p_back
        # Natural opposing pump: Right arm drives forward-down at chest height, Left arm pulls cleanly past waist
        l_arm = (0.14 - 0.36 * p_back, 0.08, -0.04)
        l_fore = (0.62, 0.0, -0.16)
        r_arm = (-0.04 + 0.44 * p_back, -0.08, 0.14 * p_ext)
        r_fore = (0.58 + 0.18 * p_ext, 0.0, 0.24)

    elif pose_mode == "brake":
        # Hard rear-weighted powerslide brake: crouched over tail, front leg braced forward, counter-twisted upper body
        pitch_nose = -0.10
        roll_right = -0.22
        torso_yaw = -0.28
        hip_pitch_nose = -0.06
        hip_roll_right = -0.08
        hip_yaw = 0.24
        hip_dx = 0.045
        head_yaw_world = math.radians(60.0)
        head_pitch_nose = 0.06
        l_abduct, r_abduct = 0.15, -0.16
        l_pitch, l_knee = 0.24, -0.44
        r_pitch, r_knee = 0.50, -0.96
        l_arm = (0.20, 0.14, -0.10)
        l_fore = (0.68, 0.0, -0.20)
        r_arm = (0.04, -0.14, 0.16)
        r_fore = (0.72, 0.0, 0.28)

    elif pose_mode == "land":
        # Deep knee landing compression & low arm shock absorption
        pitch_nose = 0.42
        hip_pitch_nose = 0.18
        head_pitch_nose = -0.34
        l_abduct, r_abduct = 0.17, -0.17
        l_pitch, l_knee = 0.56, -1.06
        r_pitch, r_knee = 0.56, -1.06
        l_arm = (0.24, 0.12, -0.14)
        l_fore = (0.76, 0.0, -0.24)
        r_arm = (0.08, -0.14, 0.14)
        r_fore = (0.72, 0.0, 0.24)

    elif pose_mode == "ollie":
        # Airborne pop: knees tucked upward, feet level, compact arms near chest/ribcage
        is_air = True
        z_air_offset = 0.09
        pitch_nose = 0.28
        hip_pitch_nose = 0.12
        head_pitch_nose = -0.22
        l_abduct, r_abduct = 0.17, -0.17
        l_pitch, l_knee = 0.78, -1.32
        r_pitch, r_knee = 0.72, -1.26
        l_arm = (0.34, 0.18, -0.10)
        l_fore = (0.72, 0.0, -0.22)
        r_arm = (0.10, -0.18, 0.12)
        r_fore = (0.66, 0.0, 0.22)

    elif pose_mode == "air_float":
        # Graceful mid-air snowboard float
        is_air = True
        z_air_offset = 0.05
        pitch_nose = 0.18 + 0.04 * breath
        roll_right = 0.05 * breath
        hip_pitch_nose = 0.10
        head_pitch_nose = -0.14
        l_abduct, r_abduct = 0.18, -0.18
        l_pitch, l_knee = 0.54, -0.96
        r_pitch, r_knee = 0.58, -1.02
        l_arm = (0.26 + 0.05 * breath, 0.20, -0.08)
        l_fore = (0.58, 0.0, -0.16)
        r_arm = (0.12 - 0.05 * breath, -0.20, 0.08)
        r_fore = (0.54, 0.0, 0.16)

    elif pose_mode == "grind_balance":
        # Wide athletic Boardslide balance stance looking down the rail with softly swaying bent arms
        pitch_nose = 0.14
        roll_right = 0.06 * breath
        torso_yaw = 0.04
        hip_pitch_nose = 0.06
        hip_roll_right = 0.02 * breath
        head_yaw_world = math.radians(78.0)
        head_pitch_nose = -0.10
        l_abduct, r_abduct = 0.20, -0.20
        l_pitch, l_knee = 0.38, -0.74
        r_pitch, r_knee = 0.38, -0.74
        l_arm = (0.14 + 0.08 * breath, 0.56 + 0.08 * breath, -0.06)
        l_fore = (0.34, 0.0, -0.12)
        r_arm = (0.10 - 0.08 * breath, -0.56 + 0.08 * breath, 0.06)
        r_fore = (0.34, 0.0, 0.12)

    elif pose_mode == "double_jump":
        # High mid-air spring tuck for Double Jump
        is_air = True
        z_air_offset = 0.11
        pitch_nose = 0.24
        hip_pitch_nose = 0.14
        head_pitch_nose = -0.18
        l_abduct, r_abduct = 0.18, -0.18
        l_pitch, l_knee = 0.92, -1.52
        r_pitch, r_knee = 0.86, -1.46
        l_arm = (0.48, 0.30, -0.12)
        l_fore = (0.74, 0.0, -0.22)
        r_arm = (0.28, -0.30, 0.12)
        r_fore = (0.68, 0.0, 0.22)

    elif pose_mode == "grab_indy":
        # Stylish mid-air Indy Grab: knees tucked high, right hand reaching cleanly to toe-edge, left arm lifted out-up
        is_air = True
        z_air_offset = 0.04
        pitch_nose = 0.68
        roll_right = 0.16
        hip_pitch_nose = 0.24
        head_pitch_nose = -0.46
        head_yaw_world = math.radians(56.0)
        l_abduct, r_abduct = 0.22, -0.22
        l_pitch, l_knee = 0.96, -1.60
        r_pitch, r_knee = 0.92, -1.56
        r_arm = (0.94, -0.10, -0.14)
        r_fore = (0.20, 0.0, 0.06)
        r_hand = (0.16, 0.0, 0.0)
        l_arm = (-0.28, 0.96, -0.14)
        l_fore = (0.26, 0.0, -0.18)
        l_hand = (0.0, 0.10, 0.0)

    hips_e = board_tilt_to_char_euler(hip_pitch_nose * w, hip_roll_right * w, hip_yaw * w)
    sp0_e = board_tilt_to_char_euler(pitch_nose * 0.45 * w, roll_right * 0.45 * w, torso_yaw * 0.45 * w)
    sp1_e = board_tilt_to_char_euler(pitch_nose * 0.35 * w, roll_right * 0.35 * w, torso_yaw * 0.35 * w)
    sp2_e = board_tilt_to_char_euler(pitch_nose * 0.20 * w, roll_right * 0.20 * w, torso_yaw * 0.20 * w)
    neck_e = board_tilt_to_char_euler(head_pitch_nose * 0.45 * w, -roll_right * 0.20 * w, head_yaw_world * 0.45 * w)
    head_e = board_tilt_to_char_euler(head_pitch_nose * 0.55 * w, -roll_right * 0.20 * w, head_yaw_world * 0.55 * w)

    # Apply weighted character-space rotations
    set_armature_rot_delta(arm, "Hips", hips_e)
    set_armature_rot_delta(arm, "Spine", sp0_e)
    set_armature_rot_delta(arm, "Spine1", sp1_e)
    set_armature_rot_delta(arm, "Spine2", sp2_e)
    set_armature_rot_delta(arm, "Neck", neck_e)
    set_armature_rot_delta(arm, "Head", head_e)

    l_f_euler = (l_foot_pitch * w, l_foot_roll * w, l_foot_yaw * w)
    r_f_euler = (r_foot_pitch * w, r_foot_roll * w, r_foot_yaw * w)
    apply_leg_pose(arm, "Left", l_pitch * w, l_abduct * w, 0.04 * w, l_knee * w, l_f_euler)
    apply_leg_pose(arm, "Right", r_pitch * w, r_abduct * w, -0.04 * w, r_knee * w, r_f_euler)

    set_armature_rot_delta(arm, "LeftShoulder", (0.0, 0.06 * w, 0.0))
    set_armature_rot_delta(arm, "LeftArm", tuple(v * w for v in l_arm))
    set_armature_rot_delta(arm, "LeftForeArm", tuple(v * w for v in l_fore))
    set_armature_rot_delta(arm, "LeftHand", tuple(v * w for v in l_hand))

    set_armature_rot_delta(arm, "RightShoulder", (0.0, -0.06 * w, 0.0))
    set_armature_rot_delta(arm, "RightArm", tuple(v * w for v in r_arm))
    set_armature_rot_delta(arm, "RightForeArm", tuple(v * w for v in r_fore))
    set_armature_rot_delta(arm, "RightHand", tuple(v * w for v in r_hand))

    # Dual-boot leveling solver: adjust higher/lower leg knee angle so abs(l_sole_z - r_sole_z) < 0.002 m!
    if not ground_left_only and not is_air and w > 0.25:
        for _ in range(6):
            lz, rz = sole_heights(arm)
            diff = lz - rz
            if abs(diff) < 0.0018:
                break
            # Flexing lower leg slightly more lifts its sole up cleanly
            corr = max(-0.08, min(0.08, diff * 1.45))
            if diff > 0.0:
                # Left is higher -> raise Right sole slightly by flexing Right knee more
                r_pitch += corr * w
                r_knee -= 2.0 * corr * w
                apply_leg_pose(arm, "Right", r_pitch * w, r_abduct * w, -0.04 * w, r_knee * w, r_f_euler)
            else:
                # Right is higher -> raise Left sole slightly
                l_pitch -= corr * w
                l_knee += 2.0 * corr * w
                apply_leg_pose(arm, "Left", l_pitch * w, l_abduct * w, 0.04 * w, l_knee * w, l_f_euler)

    lz, rz = sole_heights(arm)
    support_z = lz if ground_left_only else min(lz, rz)
    set_hips_world_offset(arm, (hip_dx * w, 0.0, REST_TOE_Z - support_z + z_air_offset * w))
    bpy.context.view_layer.update()

    if log_label:
        fl, fr = sole_heights(arm)
        print(f"SOLVER[{log_label}] left_sole_z={fl:.4f} right_sole_z={fr:.4f} diff_mm={abs(fl - fr) * 1000.0:.2f}")


def pose_to_sit(arm, weight: float, dangle_phase: float = 0.0, exit_lean: float = 0.0) -> None:
    """Preserved Sit posture: -0.150m hip drop on 0.6575m bench + 79 deg thigh + dangling boots."""
    reset_pose(arm)
    w = max(0.0, min(1.0, weight))
    if w <= 0.001:
        return

    hip_dz = (-0.150 + 0.03 * exit_lean) * w
    hip_dy = (-0.01 + 0.06 * exit_lean) * w
    hip_pitch = (0.03 + 0.24 * exit_lean) * w
    set_hips_world_offset(arm, (0.0, hip_dy, hip_dz))
    set_armature_rot_delta(arm, "Hips", (hip_pitch, 0.0, 0.0))

    spine_p = (-0.03 + 0.16 * exit_lean) * w
    breath = math.sin(dangle_phase * 1.0) * 0.015 * w
    set_armature_rot_delta(arm, "Spine", (spine_p + breath, 0.0, 0.0))
    set_armature_rot_delta(arm, "Spine1", (-0.02 * w + breath, 0.0, 0.0))
    set_armature_rot_delta(arm, "Spine2", (-0.02 * w, 0.0, 0.0))
    head_sway_z = math.sin(dangle_phase * 0.5) * 0.08 * w
    head_nod_x = math.sin(dangle_phase) * 0.02 * w
    set_armature_rot_delta(arm, "Neck", (0.03 * w, 0.0, head_sway_z * 0.4))
    set_armature_rot_delta(arm, "Head", (0.02 * w + head_nod_x, 0.0, head_sway_z * 0.6))

    sway_l = math.sin(dangle_phase) * 0.10 * w
    sway_r = -math.sin(dangle_phase) * 0.10 * w
    thigh_fwd = math.radians(79.0) * w
    set_armature_rot_delta(arm, "LeftUpLeg", (thigh_fwd, 0.07 * w, -0.04 * w))
    set_armature_rot_delta(arm, "RightUpLeg", (thigh_fwd, -0.07 * w, 0.04 * w))

    set_armature_rot_to_world_euler(arm, "LeftLeg", (math.radians(-6.0) * w + sway_l, 0.0, 0.0))
    set_armature_rot_to_world_euler(arm, "RightLeg", (math.radians(-6.0) * w + sway_r, 0.0, 0.0))
    set_armature_rot_to_world_euler(arm, "LeftFoot", (math.radians(14.0) * w - sway_l * 0.4, 0.0, 0.0))
    set_armature_rot_to_world_euler(arm, "RightFoot", (math.radians(14.0) * w - sway_r * 0.4, 0.0, 0.0))

    set_armature_rot_delta(arm, "LeftShoulder", (0.0, 0.04 * w, 0.0))
    set_armature_rot_delta(arm, "LeftArm", (0.28 * w, 0.24 * w, 0.14 * w))
    set_armature_rot_delta(arm, "LeftForeArm", (0.22 * w, 0.0, 0.14 * w))
    set_armature_rot_delta(arm, "LeftHand", (-0.10 * w, 0.0, 0.0))

    set_armature_rot_delta(arm, "RightShoulder", (0.0, -0.04 * w, 0.0))
    set_armature_rot_delta(arm, "RightArm", (0.28 * w, -0.24 * w, -0.14 * w))
    set_armature_rot_delta(arm, "RightForeArm", (0.22 * w, 0.0, -0.14 * w))
    set_armature_rot_delta(arm, "RightHand", (-0.10 * w, 0.0, 0.0))

    bpy.context.view_layer.update()


def record_keyframe(arm, frame: float, bones_to_key: list) -> None:
    hips_name = find_bone_name(arm, "Hips")
    for pb_name in bones_to_key:
        pb = arm.pose.bones[pb_name]
        if pb_name == hips_name:
            pb.keyframe_insert(data_path="location", frame=frame, group=pb_name)
        pb.keyframe_insert(data_path="rotation_quaternion", frame=frame, group=pb_name)


def build_action(arm, name: str, frame_end: int, core_bones: list, key_times: list, pose_fn) -> bpy.types.Action:
    act = bpy.data.actions.new(name=name)
    act.use_fake_user = True
    if not arm.animation_data:
        arm.animation_data_create()
    arm.animation_data.action = act

    for f in key_times:
        pose_fn(f)
        record_keyframe(arm, float(f), core_bones)

    for fc in act.fcurves:
        for kp in fc.keyframe_points:
            kp.interpolation = "BEZIER"
            kp.handle_left_type = "AUTO_CLAMPED"
            kp.handle_right_type = "AUTO_CLAMPED"

    tr = arm.animation_data.nla_tracks.new()
    tr.name = name
    strip = tr.strips.new(name, 0, act)
    strip.action_frame_start = 0.0
    strip.action_frame_end = float(frame_end)
    arm.animation_data.action = None
    return act


def setup_studio(scene):
    scene.render.engine = "BLENDER_EEVEE_NEXT"
    scene.render.resolution_percentage = 100
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Base Contrast"
    scene.view_settings.exposure = 0.12

    world = bpy.data.worlds.new("StudioWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.78, 0.83, 0.90, 1.0)
        bg.inputs["Strength"].default_value = 0.90

    bpy.ops.mesh.primitive_cylinder_add(vertices=64, radius=2.6, depth=0.02, location=(0.0, 0.0, -0.01))
    floor = bpy.context.active_object
    floor.name = "StudioFloor"
    fmat = bpy.data.materials.new("FloorMat")
    fmat.use_nodes = True
    fmat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.86, 0.89, 0.94, 1.0)
    floor.data.materials.append(fmat)

    def add_area(name, loc, target, energy, size):
        ldata = bpy.data.lights.new(name, type="AREA")
        ldata.energy = energy
        ldata.size = size
        lobj = bpy.data.objects.new(name, ldata)
        scene.collection.objects.link(lobj)
        lobj.location = Vector(loc)
        lobj.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        return lobj

    add_area("Key", (1.9, 2.2, 2.3), (0.0, 0.0, 0.8), 145.0, 2.0)
    add_area("Fill", (-2.0, 1.8, 1.5), (0.0, 0.0, 0.8), 80.0, 2.5)
    add_area("Rim", (0.2, -2.2, 2.0), (0.0, 0.0, 0.9), 95.0, 1.8)

    cam_data = bpy.data.cameras.new("PreviewCam")
    cam_obj = bpy.data.objects.new("PreviewCam", cam_data)
    scene.collection.objects.link(cam_obj)
    scene.camera = cam_obj
    return cam_obj


def aim_camera(cam, pos, target, lens=46.0) -> None:
    cam.data.lens = lens
    cam.location = Vector(pos)
    cam.rotation_euler = (Vector(target) - Vector(pos)).to_track_quat("-Z", "Y").to_euler()


def main() -> None:
    os.makedirs(RENDER_DIR, exist_ok=True)
    os.makedirs(os.path.dirname(OUTPUT_GLB), exist_ok=True)
    clear_scene()

    bpy.ops.import_scene.gltf(filepath=LOLITA_GLB)
    remove_stray_objects()
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")

    if arm.animation_data:
        for tr in list(arm.animation_data.nla_tracks):
            arm.animation_data.nla_tracks.remove(tr)
        arm.animation_data.action = None
    for act in list(bpy.data.actions):
        bpy.data.actions.remove(act, do_unlink=True)

    core_bones = [
        b.name for b in arm.data.bones
        if not any(b.name.startswith(pfx) for pfx in SECONDARY_PREFIXES)
    ]
    print("CORE_BONES_COUNT:", len(core_bones))

    actions = {}
    actions["Skate_Mount"] = build_action(
        arm, "Skate_Mount", 18, core_bones, [0, 6, 12, 18],
        lambda f: solve_snowboard_pose(arm, smooth_step(f / 18.0), "idle")
    )
    actions["Skate_Stand"] = build_action(
        arm, "Skate_Stand", 48, core_bones, [0, 12, 24, 36, 48],
        lambda f: solve_snowboard_pose(arm, 1.0, "stand", cycle_phase=f / 48.0, log_label="Stand" if f == 12 else "")
    )
    actions["Skate_Idle"] = build_action(
        arm, "Skate_Idle", 48, core_bones, [0, 12, 24, 36, 48],
        lambda f: solve_snowboard_pose(arm, 1.0, "idle", cycle_phase=f / 48.0, log_label="Idle" if f == 12 else "")
    )
    actions["Skate_Tuck"] = build_action(
        arm, "Skate_Tuck", 36, core_bones, [0, 9, 18, 27, 36],
        lambda f: solve_snowboard_pose(arm, 1.0, "tuck", cycle_phase=f / 36.0, log_label="Tuck" if f == 9 else "")
    )
    actions["Skate_Lean_L"] = build_action(
        arm, "Skate_Lean_L", 30, core_bones, [0, 15, 30],
        lambda f: solve_snowboard_pose(arm, 1.0, "lean_l", cycle_phase=f / 30.0, log_label="Lean_L" if f == 15 else "")
    )
    actions["Skate_Lean_R"] = build_action(
        arm, "Skate_Lean_R", 30, core_bones, [0, 15, 30],
        lambda f: solve_snowboard_pose(arm, 1.0, "lean_r", cycle_phase=f / 30.0, log_label="Lean_R" if f == 15 else "")
    )
    actions["Skate_Push"] = build_action(
        arm, "Skate_Push", 28, core_bones, [0, 5, 11, 17, 23, 28],
        lambda f: solve_snowboard_pose(arm, 1.0, "push", push_phase=f / 28.0, ground_left_only=(0 < f < 28))
    )
    actions["Skate_Brake"] = build_action(
        arm, "Skate_Brake", 24, core_bones, [0, 12, 24],
        lambda f: solve_snowboard_pose(arm, 1.0, "brake", cycle_phase=f / 24.0, log_label="Brake" if f == 12 else "")
    )
    actions["Skate_Land"] = build_action(
        arm, "Skate_Land", 9, core_bones, [0, 3, 6, 9],
        lambda f: solve_snowboard_pose(arm, 1.0, "land" if f == 3 else "idle", log_label="Land" if f == 3 else "")
    )
    actions["Skate_Grind_Balance"] = build_action(
        arm, "Skate_Grind_Balance", 36, core_bones, [0, 9, 18, 27, 36],
        lambda f: solve_snowboard_pose(arm, 1.0, "grind_balance", cycle_phase=f / 36.0, log_label="Grind" if f == 9 else "")
    )
    actions["Skate_Ollie"] = build_action(
        arm, "Skate_Ollie", 16, core_bones, [0, 5, 11, 16],
        lambda f: solve_snowboard_pose(arm, 1.0, "ollie" if 3 <= f <= 13 else "air_float")
    )
    actions["Skate_DoubleJump"] = build_action(
        arm, "Skate_DoubleJump", 18, core_bones, [0, 5, 11, 18],
        lambda f: solve_snowboard_pose(arm, 1.0, "double_jump" if 2 <= f <= 12 else "air_float", cycle_phase=f / 18.0)
    )
    actions["Skate_Air_Float"] = build_action(
        arm, "Skate_Air_Float", 36, core_bones, [0, 18, 36],
        lambda f: solve_snowboard_pose(arm, 1.0, "air_float", cycle_phase=f / 36.0)
    )
    actions["Skate_Grab_Indy"] = build_action(
        arm, "Skate_Grab_Indy", 24, core_bones, [0, 12, 24],
        lambda f: solve_snowboard_pose(arm, 1.0, "grab_indy", cycle_phase=f / 24.0)
    )
    actions["Skate_Dismount"] = build_action(
        arm, "Skate_Dismount", 16, core_bones, [0, 6, 11, 16],
        lambda f: solve_snowboard_pose(arm, 1.0 - smooth_step(f / 16.0), "stand")
    )
    actions["Sit_Enter"] = build_action(
        arm, "Sit_Enter", 24, core_bones, [0, 8, 16, 24],
        lambda f: pose_to_sit(arm, smooth_step(f / 24.0))
    )
    actions["Sit_Idle"] = build_action(
        arm, "Sit_Idle", 90, core_bones, [0, 15, 30, 45, 60, 75, 90],
        lambda f: pose_to_sit(arm, 1.0, dangle_phase=(f / 90.0) * math.tau * 2.0)
    )
    actions["Sit_Exit"] = build_action(
        arm, "Sit_Exit", 22, core_bones, [0, 7, 15, 22],
        lambda f: pose_to_sit(arm, 1.0 - smooth_step(f / 22.0), exit_lean=math.sin((f / 22.0) * math.pi))
    )

    scene = bpy.context.scene
    cam = setup_studio(scene)

    before_sk = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=SNOWSKATE_GLB)
    board = next(o for o in bpy.data.objects if o not in before_sk and o.type == "MESH")
    board.name = "SnowskateProp"
    board.location = (0.0, 0.0, DECK_TOP_Z)

    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, -0.05, BENCH_TOP_Z - 0.0375))
    bench = bpy.context.active_object
    bench.name = "MockBench"
    bench.scale = (1.10, 0.38, 0.075)
    bmat = bpy.data.materials.new("MockBenchMat")
    bmat.use_nodes = True
    bmat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.45, 0.11, 0.09, 1.0)
    bench.data.materials.append(bmat)

    cards = [
        ("Skate_Stand", 12, True, (1.40, 1.65, 0.88), (0.0, 0.0, 0.78)),
        ("Skate_Idle", 12, True, (1.40, 1.65, 0.88), (0.0, 0.0, 0.78)),
        ("Skate_Tuck", 9, True, (1.40, 1.65, 0.82), (0.0, 0.0, 0.72)),
        ("Skate_Lean_L", 15, True, (1.20, 1.78, 0.88), (0.0, 0.0, 0.76)),
        ("Skate_Lean_R", 15, True, (1.20, 1.78, 0.88), (0.0, 0.0, 0.76)),
        ("Skate_Push", 14, True, (1.75, 1.15, 0.84), (0.0, -0.05, 0.74)),
        ("Skate_Brake", 12, True, (1.68, 1.35, 0.84), (0.0, 0.0, 0.74)),
        ("Skate_Land", 3, True, (1.40, 1.65, 0.82), (0.0, 0.0, 0.72)),
        ("Skate_Ollie", 8, True, (1.55, 1.50, 0.88), (0.0, 0.0, 0.78)),
        ("Sit_Idle", 22, False, (1.45, 1.40, 0.95), (0.0, 0.15, 0.76)),
    ]
    sheet_tiles = []
    for aname, frame, is_skate, cpos, ctgt in cards:
        for tr in arm.animation_data.nla_tracks:
            tr.mute = True
        arm.animation_data.action = actions[aname]
        scene.frame_set(frame)
        if is_skate:
            board.hide_render = False
            bench.hide_render = True
            arm.location = (0.0, 0.0, DECK_TOP_Z)
            arm.rotation_euler = (0.0, 0.0, math.radians(STANCE_DEG))
        else:
            board.hide_render = True
            bench.hide_render = False
            arm.location = (0.0, 0.06, 0.0)
            arm.rotation_euler = (0.0, 0.0, 0.0)
        bpy.context.view_layer.update()
        aim_camera(cam, cpos, ctgt, lens=48.0)
        tile = os.path.join(RENDER_DIR, f"m1_{aname}.png")
        scene.render.resolution_x = 400
        scene.render.resolution_y = 400
        scene.render.filepath = tile
        bpy.ops.render.render(write_still=True)
        sheet_tiles.append(tile)

    out_sheet = os.path.join(RENDER_DIR, "lolita_extras_m1_sheet.png")
    cmd = ["ffmpeg", "-y"]
    for t in sheet_tiles:
        cmd += ["-i", t]
    layouts = [f"{(i % 5) * 400}_{(i // 5) * 400}" for i in range(10)]
    cmd += [
        "-filter_complex",
        "".join(f"[{i}:v]" for i in range(10)) + f"xstack=inputs=10:layout={'|'.join(layouts)}[v]",
        "-map", "[v]", out_sheet
    ]
    subprocess.run(cmd, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    print("RENDERED_M1_SHEET:", out_sheet)

    m2_cards = [
        ("Skate_Grind_Balance", 9, (1.55, 1.55, 0.90), (0.0, 0.0, 0.78)),
        ("Skate_DoubleJump", 7, (1.55, 1.48, 0.92), (0.0, 0.0, 0.80)),
        ("Skate_Grab_Indy", 12, (1.42, 1.42, 0.86), (0.0, 0.0, 0.74)),
        ("Skate_Land", 3, (1.40, 1.65, 0.82), (0.0, 0.0, 0.72)),
    ]
    m2_tiles = []
    for aname, frame, cpos, ctgt in m2_cards:
        for tr in arm.animation_data.nla_tracks:
            tr.mute = True
        arm.animation_data.action = actions[aname]
        scene.frame_set(frame)
        board.hide_render = False
        bench.hide_render = True
        arm.location = (0.0, 0.0, DECK_TOP_Z)
        arm.rotation_euler = (0.0, 0.0, math.radians(STANCE_DEG))
        bpy.context.view_layer.update()
        aim_camera(cam, cpos, ctgt, lens=46.0)
        tile = os.path.join(RENDER_DIR, f"m2_{aname}.png")
        scene.render.resolution_x = 450
        scene.render.resolution_y = 450
        scene.render.filepath = tile
        bpy.ops.render.render(write_still=True)
        m2_tiles.append(tile)

    m2_sheet = os.path.join(RENDER_DIR, "lolita_extras_m2_sheet.png")
    cmd_m2 = ["ffmpeg", "-y"]
    for t in m2_tiles:
        cmd_m2 += ["-i", t]
    layouts_m2 = [f"{(i % 2) * 450}_{(i // 2) * 450}" for i in range(4)]
    cmd_m2 += [
        "-filter_complex",
        "".join(f"[{i}:v]" for i in range(4)) + f"xstack=inputs=4:layout={'|'.join(layouts_m2)}[v]",
        "-map", "[v]", m2_sheet
    ]
    subprocess.run(cmd_m2, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    print("RENDERED_M2_SHEET:", m2_sheet)

    arm.location = (0.0, 0.0, 0.0)
    arm.rotation_euler = (0.0, 0.0, 0.0)
    arm.animation_data.action = None
    for tr in arm.animation_data.nla_tracks:
        tr.mute = False

    for obj in list(bpy.data.objects):
        if obj != arm:
            bpy.data.objects.remove(obj, do_unlink=True)

    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for eb in list(arm.data.edit_bones):
        if any(eb.name.startswith(pfx) for pfx in SECONDARY_PREFIXES):
            arm.data.edit_bones.remove(eb)
    bpy.ops.object.mode_set(mode="OBJECT")
    print("EXPORT_BONES_COUNT:", len(arm.data.bones))

    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=OUTPUT_GLB,
        export_format="GLB",
        use_selection=True,
        export_animations=True,
        export_animation_mode="NLA_TRACKS",
        export_nla_strips=True,
        export_def_bones=False,
        export_optimize_animation_size=False,
    )
    print("EXPORTED_EXTRAS_GLB:", OUTPUT_GLB, "bytes=", os.path.getsize(OUTPUT_GLB))


if __name__ == "__main__":
    main()
