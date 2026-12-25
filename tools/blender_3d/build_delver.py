#!/usr/bin/env python3
"""
Upgraded Sculpted Volumetric 3D Delver (v2) in Blender 5.3:
- Anatomical lofted V-ridge cuirass, flared kettle-visor helm with face-guard
  & bronze rim, layered overlapping curved shoulder pauldrons, sculpted folded
  tattered ochre cloak, tapered greaves & armored sabatons, wrought-iron caged
  amber hip lantern, and detailed carved stone + forged pick Monolith Hammer.
- Full rigged humanoid skeleton with 6 glTF animations:
  Idle, Run, AttackCleave, CastSlam, Hit, Death.

Run:
    blender --background --python tools/blender_3d/build_delver.py
"""

import math
import os
import sys
import bpy
from mathutils import Vector

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
ROOT_DIR = os.path.dirname(os.path.dirname(SCRIPT_DIR))
sys.path.insert(0, SCRIPT_DIR)

from common import (
    reset_scene,
    load_pbr_material,
    make_beveled_box,
    make_sphere,
    make_tapered_limb,
    make_lofted_profile,
    make_curved_tube,
    make_draped_cloak,
    bind_mesh_to_bone,
    add_pose_action,
    export_glb,
)


def build_armature() -> bpy.types.Object:
    arm_data = bpy.data.armatures.new("DelverRig")
    arm_obj = bpy.data.objects.new("DelverRig", arm_data)
    bpy.context.collection.objects.link(arm_obj)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")

    eb = arm_data.edit_bones

    def add_bone(name, head, tail, parent=None):
        b = eb.new(name)
        b.head = Vector(head)
        b.tail = Vector(tail)
        if parent:
            b.parent = eb[parent]
        return b

    add_bone("root", (0.0, 0.0, 0.0), (0.0, 0.0, 0.25))
    add_bone("pelvis", (0.0, 0.0, 0.94), (0.0, 0.0, 1.08), "root")
    add_bone("torso", (0.0, 0.0, 1.08), (0.0, 0.0, 1.58), "pelvis")
    add_bone("head", (0.0, 0.0, 1.60), (0.0, 0.0, 1.94), "torso")

    add_bone("cloak", (0.0, 0.16, 1.50), (0.0, 0.34, 0.56), "torso")
    add_bone("lantern", (-0.30, 0.04, 0.96), (-0.34, 0.04, 0.64), "pelvis")

    add_bone("upper_arm_l", (-0.33, 0.0, 1.48), (-0.43, -0.05, 1.15), "torso")
    add_bone("forearm_l", (-0.43, -0.05, 1.15), (-0.36, -0.25, 0.90), "upper_arm_l")

    add_bone("upper_arm_r", (0.33, 0.0, 1.48), (0.43, -0.05, 1.15), "torso")
    add_bone("forearm_r", (0.43, -0.05, 1.15), (0.34, -0.30, 0.94), "upper_arm_r")
    add_bone("weapon", (0.34, -0.30, 0.94), (0.34, -0.74, 1.42), "forearm_r")

    add_bone("thigh_l", (-0.15, 0.0, 0.92), (-0.17, -0.02, 0.49), "pelvis")
    add_bone("shin_l", (-0.17, -0.02, 0.49), (-0.17, 0.0, 0.06), "thigh_l")

    add_bone("thigh_r", (0.15, 0.0, 0.92), (0.17, -0.02, 0.49), "pelvis")
    add_bone("shin_r", (0.17, -0.02, 0.49), (0.17, 0.0, 0.06), "thigh_r")

    bpy.ops.object.mode_set(mode="OBJECT")
    return arm_obj


def add_part(obj, loc=(0, 0, 0), rot_deg=(0, 0, 0), arm_obj=None, bone_name=None):
    obj.location = Vector(loc)
    obj.rotation_euler = (math.radians(rot_deg[0]), math.radians(rot_deg[1]), math.radians(rot_deg[2]))
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    obj.select_set(False)
    if arm_obj and bone_name:
        bind_mesh_to_bone(obj, arm_obj, bone_name)
    return obj


def build_delver() -> None:
    reset_scene()
    tex_dir = os.path.join(ROOT_DIR, "game", "assets", "textures")

    mat_plate = load_pbr_material(
        "DelverPlate", tex_dir, stem="delver_plate",
        base_color=(0.76, 0.72, 0.67, 1.0), metallic=0.76, roughness=0.38, uv_scale=2.2,
    )
    mat_trim = load_pbr_material(
        "DelverBronzeTrim", tex_dir, stem="delver_plate",
        base_color=(0.82, 0.60, 0.34, 1.0), metallic=0.84, roughness=0.32, uv_scale=2.5,
    )
    mat_leather = load_pbr_material(
        "DelverLeather", tex_dir, stem="stone_pillar",
        base_color=(0.30, 0.20, 0.13, 1.0), metallic=0.05, roughness=0.76, uv_scale=2.4,
    )
    mat_cloth = load_pbr_material(
        "DelverMantle", tex_dir, stem="stone_pillar",
        base_color=(0.44, 0.34, 0.21, 1.0), metallic=0.02, roughness=0.90, uv_scale=1.8,
    )
    mat_dark = load_pbr_material(
        "DelverChainmail", tex_dir, stem="delver_plate",
        base_color=(0.14, 0.14, 0.16, 1.0), metallic=0.45, roughness=0.68, uv_scale=4.0,
    )
    mat_stone_head = load_pbr_material(
        "MonolithHammerHead", tex_dir, stem="stone_pillar",
        base_color=(0.72, 0.69, 0.63, 1.0), metallic=0.12, roughness=0.72, uv_scale=2.2,
    )
    mat_lantern_glow = load_pbr_material(
        "LanternAmberCore", tex_dir,
        base_color=(1.0, 0.80, 0.38, 1.0), metallic=0.0, roughness=0.15,
        emission_color=(1.0, 0.64, 0.18, 1.0), emission_strength=7.5,
    )

    arm = build_armature()

    # --- ANATOMICAL LOFTED CUIRASS WITH V-RIDGE & WAIST TAPER ---
    cuirass = make_lofted_profile("Cuirass", [
        (1.04, 0.19, 0.14, 0.00, 0.01),
        (1.16, 0.22, 0.16, -0.01, 0.03),
        (1.32, 0.27, 0.19, -0.02, 0.05),
        (1.46, 0.28, 0.18, -0.01, 0.04),
        (1.56, 0.21, 0.15, 0.00, 0.01),
    ], segments=18, mat=mat_plate, uv_scale=2.2)
    add_part(cuirass, arm_obj=arm, bone_name="torso")

    # Bronze chest chevron trim & riveted gorget collar
    gorget = make_lofted_profile("Gorget", [
        (1.50, 0.23, 0.19, -0.01, 0.02),
        (1.56, 0.19, 0.16, -0.01, 0.01),
        (1.62, 0.15, 0.14, 0.00, 0.00),
    ], segments=18, mat=mat_trim, uv_scale=2.5)
    add_part(gorget, arm_obj=arm, bone_name="torso")

    # Shoulder leather straps crossing chest
    for sgn in (-1.0, 1.0):
        strap = make_beveled_box(f"ChestStrap_{sgn}", (0.055, 0.37, 0.34), bevel=0.01, mat=mat_leather)
        add_part(strap, (sgn * 0.15, -0.01, 1.38), (0, -sgn * 14, 0), arm, "torso")

    # --- BELT, LAYERED TASSETS & TATTERED TABARD ---
    belt = make_lofted_profile("Belt", [
        (0.93, 0.22, 0.165, 0.0, 0.01),
        (1.05, 0.225, 0.17, 0.0, 0.01),
    ], segments=18, mat=mat_leather, uv_scale=2.8)
    add_part(belt, arm_obj=arm, bone_name="pelvis")

    buckle = make_beveled_box("BeltBuckle", (0.10, 0.06, 0.10), bevel=0.015, mat=mat_trim)
    add_part(buckle, (0.0, -0.17, 0.99), (0, 0, 0), arm, "pelvis")

    # Segmented layered tasset plates on each hip
    for sgn, side in ((-1.0, "L"), (1.0, "R")):
        for tier in range(3):
            tz = 0.89 - tier * 0.095
            plate = make_beveled_box(f"Tasset_{side}_{tier}", (0.17 - tier * 0.01, 0.22, 0.085), bevel=0.014, mat=mat_plate if tier != 1 else mat_trim)
            add_part(plate, (sgn * (0.17 + tier * 0.015), -0.03, tz), (6, sgn * 16, 0), arm, "pelvis")

    tabard = make_draped_cloak("FrontTabard", 0.16, 0.22, 0.42, thickness=0.02, mat=mat_cloth)
    add_part(tabard, (0.0, -0.22, 0.96), (12, 0, 180), arm, "pelvis")

    # --- SCULPTED KETTLE-VISOR HELM ---
    helm_crown = make_lofted_profile("HelmCrown", [
        (1.68, 0.155, 0.175, 0.0, 0.01),
        (1.78, 0.165, 0.185, 0.0, 0.015),
        (1.88, 0.125, 0.140, 0.0, 0.015),
        (1.94, 0.045, 0.055, 0.0, 0.005),
    ], segments=20, mat=mat_plate, uv_scale=2.5)
    add_part(helm_crown, arm_obj=arm, bone_name="head")

    # Iconic broad sloped kettle-hat brim
    helm_brim = make_lofted_profile("HelmBrim", [
        (1.69, 0.25, 0.27, -0.01, 0.01),
        (1.72, 0.24, 0.26, -0.01, 0.01),
        (1.75, 0.16, 0.18, 0.00, 0.00),
    ], segments=22, mat=mat_trim, uv_scale=2.5)
    add_part(helm_brim, arm_obj=arm, bone_name="head")

    # Angled medieval visor face-guard with recessed dark visor slit
    face_guard = make_lofted_profile("FaceGuard", [
        (1.57, 0.11, 0.12, -0.04, 0.045),
        (1.65, 0.13, 0.13, -0.03, 0.048),
        (1.70, 0.135, 0.135, -0.02, 0.03),
    ], segments=16, mat=mat_plate, uv_scale=2.5)
    add_part(face_guard, arm_obj=arm, bone_name="head")

    visor_slit = make_beveled_box("VisorSlit", (0.17, 0.10, 0.032), bevel=0.004, mat=mat_dark)
    add_part(visor_slit, (0.0, -0.145, 1.70), (0, 0, 0), arm, "head")

    crest = make_beveled_box("HelmCrest", (0.036, 0.28, 0.055), bevel=0.01, mat=mat_trim)
    add_part(crest, (0.0, 0.0, 1.92), (0, 0, 0), arm, "head")

    # --- FOLDED TATTERED OCHRE CLOAK ---
    cloak = make_draped_cloak("MantleCloak", 0.56, 0.80, 1.06, thickness=0.028, mat=mat_cloth)
    add_part(cloak, (0.0, 0.12, 1.54), (4, 0, 0), arm, "cloak")

    # --- WROUGHT-IRON CAGED GLOWING HIP LANTERN ---
    lx, ly, lz = -0.32, 0.05, 0.72
    l_core = make_lofted_profile("LanternCore", [
        (lz - 0.07, 0.048, 0.048),
        (lz + 0.01, 0.068, 0.068),
        (lz + 0.09, 0.058, 0.058),
    ], segments=10, mat=mat_lantern_glow)
    add_part(l_core, (lx, ly, 0.0), arm_obj=arm, bone_name="lantern")

    l_cap = make_lofted_profile("LanternCap", [
        (lz + 0.09, 0.095, 0.095),
        (lz + 0.16, 0.035, 0.035),
        (lz + 0.20, 0.020, 0.020),
    ], segments=8, mat=mat_trim)
    add_part(l_cap, (lx, ly, 0.0), arm_obj=arm, bone_name="lantern")

    l_base = make_lofted_profile("LanternBase", [
        (lz - 0.12, 0.055, 0.055),
        (lz - 0.07, 0.088, 0.088),
    ], segments=8, mat=mat_trim)
    add_part(l_base, (lx, ly, 0.0), arm_obj=arm, bone_name="lantern")

    # 4 vertical wrought-iron lantern cage struts
    for ci in range(4):
        ca = ci * math.pi * 0.5 + math.pi * 0.25
        sx = lx + math.cos(ca) * 0.078
        sy = ly + math.sin(ca) * 0.078
        strut = make_tapered_limb(f"LanternStrut_{ci}", 0.18, 0.011, 0.011, segments=6, mat=mat_dark)
        add_part(strut, (sx, sy, lz - 0.08), arm_obj=arm, bone_name="lantern")

    # --- LAYERED CURVED PAULDRONS, VAMBRACES & GAUNTLETS ---
    for side, sgn in (("l", -1.0), ("r", 1.0)):
        # 3 overlapping scalloped pauldron lames!
        for lame in range(3):
            p_dome = make_sphere(
                f"Pauldron_{side}_{lame}",
                0.155 - lame * 0.012,
                (1.18, 1.05, 0.62),
                mat=mat_plate if lame != 1 else mat_trim,
            )
            add_part(
                p_dome,
                (sgn * (0.34 + lame * 0.045), 0.0, 1.50 - lame * 0.075),
                (0, sgn * (18 + lame * 14), 0),
                arm,
                f"upper_arm_{side}",
            )

        uarm = make_lofted_profile(f"UpperArm_{side}", [
            (0.0, 0.082, 0.085),
            (0.16, 0.095, 0.095),
            (0.32, 0.105, 0.102),
        ], segments=12, mat=mat_dark)
        add_part(uarm, (sgn * 0.39, -0.02, 1.15), (6, -sgn * 14, 0), arm, f"upper_arm_{side}")

        elbow = make_sphere(f"Couter_{side}", 0.095, (1.0, 1.1, 0.9), mat=mat_trim)
        add_part(elbow, (sgn * 0.42, -0.04, 1.15), arm_obj=arm, bone_name=f"forearm_{side}")

        vambrace = make_lofted_profile(f"Vambrace_{side}", [
            (0.0, 0.072, 0.075, 0.0, 0.015),
            (0.16, 0.085, 0.088, 0.0, 0.018),
            (0.30, 0.098, 0.096, 0.0, 0.012),
        ], segments=12, mat=mat_plate)
        add_part(vambrace, (sgn * 0.37, -0.22, 0.92), (-42, sgn * 10, 0), arm, f"forearm_{side}")

        gauntlet = make_beveled_box(f"Gauntlet_{side}", (0.12, 0.14, 0.11), bevel=0.025, mat=mat_trim)
        add_part(gauntlet, (sgn * 0.35, -0.28, 0.91), (0, 0, 0), arm, f"forearm_{side}")

    # --- DETAILED CARVED MONOLITH PICK-HAMMER (MATCHES STUDIO CONCEPT!) ---
    haft = make_lofted_profile("HammerHaft", [
        (0.0, 0.042, 0.042),
        (0.14, 0.032, 0.032),
        (0.75, 0.035, 0.035),
        (1.35, 0.040, 0.040),
        (1.52, 0.048, 0.048),
    ], segments=10, mat=mat_leather, uv_scale=3.0)
    add_part(haft, (0.34, -0.05, 0.56), (45, 0, 0), arm, "weapon")

    pommel = make_sphere("HammerPommel", 0.062, (1.0, 1.0, 1.2), mat=mat_trim)
    add_part(pommel, (0.34, -0.02, 0.54), arm_obj=arm, bone_name="weapon")

    # Carved monolith stone hammer block + flared striking face
    h_block = make_beveled_box("HammerCore", (0.21, 0.26, 0.25), bevel=0.028, mat=mat_stone_head, uv_scale=2.2)
    add_part(h_block, (0.34, -0.94, 1.44), (45, 0, 0), arm, "weapon")

    h_face = make_beveled_box("HammerStrikeFace", (0.25, 0.14, 0.29), bevel=0.032, mat=mat_stone_head, uv_scale=2.2)
    add_part(h_face, (0.34, -1.08, 1.32), (45, 0, 0), arm, "weapon")

    # Crossed forged iron binding straps + top spike finial
    for ang in (-35, 35):
        strap = make_beveled_box(f"HammerStrap_{ang}", (0.23, 0.045, 0.28), bevel=0.008, mat=mat_plate)
        add_part(strap, (0.34, -0.94, 1.44), (45 + ang, 0, 0), arm, "weapon")

    finial = make_tapered_limb("HammerFinial", 0.18, 0.038, 0.006, segments=6, mat=mat_plate)
    add_part(finial, (0.34, -1.03, 1.53), (45, 0, 0), arm, "weapon")

    # Swept curved forged excavation pick blade!
    pick = make_curved_tube(
        "CurvedPickBlade",
        [
            (0.34, -0.84, 1.52),
            (0.34, -0.70, 1.60),
            (0.34, -0.54, 1.60),
            (0.34, -0.40, 1.50),
        ],
        [0.068, 0.052, 0.032, 0.008],
        segments=6,
        mat=mat_plate,
    )
    add_part(pick, arm_obj=arm, bone_name="weapon")

    # --- ANATOMICAL CUISSES, POLEYN KNEES, GREAVES & SABATONS ---
    for side, sgn in (("l", -1.0), ("r", 1.0)):
        cuisse = make_lofted_profile(f"Cuisse_{side}", [
            (0.49, 0.095, 0.105, 0.0, 0.015),
            (0.70, 0.115, 0.125, 0.0, 0.020),
            (0.90, 0.125, 0.130, 0.0, 0.012),
        ], segments=14, mat=mat_dark)
        add_part(cuisse, (sgn * 0.165, -0.01, 0.0), arm_obj=arm, bone_name=f"thigh_{side}")

        knee = make_sphere(f"Poleyn_{side}", 0.11, (0.95, 1.15, 0.92), mat=mat_trim)
        add_part(knee, (sgn * 0.165, -0.055, 0.50), arm_obj=arm, bone_name=f"shin_{side}")

        greave = make_lofted_profile(f"Greave_{side}", [
            (0.08, 0.082, 0.092, 0.0, 0.02),
            (0.28, 0.105, 0.115, 0.0, 0.026),
            (0.48, 0.102, 0.110, 0.0, 0.022),
        ], segments=14, mat=mat_plate)
        add_part(greave, (sgn * 0.165, 0.0, 0.0), arm_obj=arm, bone_name=f"shin_{side}")

        sabaton = make_lofted_profile(f"Sabaton_{side}", [
            (0.00, 0.085, 0.155, -0.04, 0.02),
            (0.06, 0.082, 0.145, -0.03, 0.02),
            (0.11, 0.072, 0.095, 0.00, 0.01),
        ], segments=12, mat=mat_plate)
        add_part(sabaton, (sgn * 0.165, 0.0, 0.0), arm_obj=arm, bone_name=f"shin_{side}")

    # --- SKELETAL ANIMATION CLIPS (24 FPS) ---
    add_pose_action(arm, "Idle", 40, {
        1:  {"torso": {"rot": (4, 0, 0)}, "upper_arm_r": {"rot": (-8, 0, 4)}, "upper_arm_l": {"rot": (4, 0, -4)}, "lantern": {"rot": (0, 5, 0)}, "cloak": {"rot": (3, 0, 0)}},
        20: {"torso": {"rot": (8, 0, 0)}, "upper_arm_r": {"rot": (-4, 0, 6)}, "upper_arm_l": {"rot": (8, 0, -6)}, "lantern": {"rot": (0, -6, 0)}, "cloak": {"rot": (7, 0, 0)}},
        40: {"torso": {"rot": (4, 0, 0)}, "upper_arm_r": {"rot": (-8, 0, 4)}, "upper_arm_l": {"rot": (4, 0, -4)}, "lantern": {"rot": (0, 5, 0)}, "cloak": {"rot": (3, 0, 0)}},
    })

    add_pose_action(arm, "Run", 20, {
        1:  {"pelvis": {"loc": (0, 0, -0.04)}, "torso": {"rot": (16, 0, -8)}, "thigh_l": {"rot": (-36, 0, 0)}, "shin_l": {"rot": (18, 0, 0)}, "thigh_r": {"rot": (32, 0, 0)}, "shin_r": {"rot": (24, 0, 0)}, "upper_arm_l": {"rot": (26, 0, -6)}, "upper_arm_r": {"rot": (-22, 0, 8)}, "lantern": {"rot": (12, -12, 0)}, "cloak": {"rot": (24, 0, 0)}},
        6:  {"pelvis": {"loc": (0, 0, 0.04)},  "torso": {"rot": (14, 0, 0)},  "thigh_l": {"rot": (-4, 0, 0)},  "shin_l": {"rot": (8, 0, 0)},  "thigh_r": {"rot": (4, 0, 0)},  "shin_r": {"rot": (38, 0, 0)}, "upper_arm_l": {"rot": (0, 0, -6)},  "upper_arm_r": {"rot": (-8, 0, 6)},  "lantern": {"rot": (8, 0, 0)},   "cloak": {"rot": (18, 0, 0)}},
        11: {"pelvis": {"loc": (0, 0, -0.04)}, "torso": {"rot": (16, 0, 8)},  "thigh_l": {"rot": (32, 0, 0)},  "shin_l": {"rot": (24, 0, 0)}, "thigh_r": {"rot": (-36, 0, 0)}, "shin_r": {"rot": (18, 0, 0)}, "upper_arm_l": {"rot": (-26, 0, -6)}, "upper_arm_r": {"rot": (14, 0, 8)}, "lantern": {"rot": (12, 12, 0)},  "cloak": {"rot": (26, 0, 0)}},
        16: {"pelvis": {"loc": (0, 0, 0.04)},  "torso": {"rot": (14, 0, 0)},  "thigh_l": {"rot": (4, 0, 0)},   "shin_l": {"rot": (38, 0, 0)}, "thigh_r": {"rot": (-4, 0, 0)},  "shin_r": {"rot": (8, 0, 0)},  "upper_arm_l": {"rot": (0, 0, -6)},  "upper_arm_r": {"rot": (-8, 0, 6)},  "lantern": {"rot": (8, 0, 0)},   "cloak": {"rot": (18, 0, 0)}},
        20: {"pelvis": {"loc": (0, 0, -0.04)}, "torso": {"rot": (16, 0, -8)}, "thigh_l": {"rot": (-36, 0, 0)}, "shin_l": {"rot": (18, 0, 0)}, "thigh_r": {"rot": (32, 0, 0)}, "shin_r": {"rot": (24, 0, 0)}, "upper_arm_l": {"rot": (26, 0, -6)}, "upper_arm_r": {"rot": (-22, 0, 8)}, "lantern": {"rot": (12, -12, 0)}, "cloak": {"rot": (24, 0, 0)}},
    })

    add_pose_action(arm, "AttackCleave", 16, {
        1:  {"torso": {"rot": (6, 0, 0)},    "upper_arm_r": {"rot": (-10, 0, 8)},  "weapon": {"rot": (0, 0, 0)}},
        5:  {"torso": {"rot": (-6, 0, -36)}, "upper_arm_r": {"rot": (-82, -24, 26)}, "forearm_r": {"rot": (-28, 0, 0)}, "weapon": {"rot": (-24, 0, -25)}, "upper_arm_l": {"rot": (-24, 0, 18)}, "lantern": {"rot": (0, -24, 0)}, "cloak": {"rot": (8, 0, -18)}},
        9:  {"torso": {"rot": (24, 0, 46)},  "upper_arm_r": {"rot": (38, 28, -44)},  "forearm_r": {"rot": (16, 0, 0)},  "weapon": {"rot": (54, 0, 34)},   "upper_arm_l": {"rot": (30, 0, -22)}, "lantern": {"rot": (12, 30, 0)}, "cloak": {"rot": (28, 0, 24)}},
        13: {"torso": {"rot": (16, 0, 26)},  "upper_arm_r": {"rot": (18, 12, -22)},  "forearm_r": {"rot": (8, 0, 0)},   "weapon": {"rot": (26, 0, 16)}},
        16: {"torso": {"rot": (6, 0, 0)},    "upper_arm_r": {"rot": (-10, 0, 8)},  "forearm_r": {"rot": (0, 0, 0)},   "weapon": {"rot": (0, 0, 0)},     "upper_arm_l": {"rot": (4, 0, -4)},   "lantern": {"rot": (0, 5, 0)},   "cloak": {"rot": (3, 0, 0)}},
    })

    add_pose_action(arm, "CastSlam", 22, {
        1:  {"pelvis": {"loc": (0, 0, 0)},     "torso": {"rot": (4, 0, 0)},   "upper_arm_r": {"rot": (-10, 0, 6)},  "upper_arm_l": {"rot": (4, 0, -4)},   "weapon": {"rot": (0, 0, 0)}},
        8:  {"pelvis": {"loc": (0, 0, 0.14)},  "torso": {"rot": (-18, 0, 0)}, "upper_arm_r": {"rot": (-140, 0, -14)}, "upper_arm_l": {"rot": (-130, 0, 16)}, "weapon": {"rot": (-36, 0, 0)}, "cloak": {"rot": (-16, 0, 0)}},
        13: {"pelvis": {"loc": (0, 0, -0.18)}, "torso": {"rot": (42, 0, 0)},  "upper_arm_r": {"rot": (34, 0, -8)},  "upper_arm_l": {"rot": (26, 0, 8)},   "weapon": {"rot": (70, 0, 0)},  "thigh_l": {"rot": (-28, 0, 0)}, "thigh_r": {"rot": (-28, 0, 0)}, "cloak": {"rot": (36, 0, 0)}},
        18: {"pelvis": {"loc": (0, 0, -0.08)}, "torso": {"rot": (22, 0, 0)},  "upper_arm_r": {"rot": (12, 0, -4)},  "upper_arm_l": {"rot": (10, 0, 4)},   "weapon": {"rot": (28, 0, 0)}},
        22: {"pelvis": {"loc": (0, 0, 0)},     "torso": {"rot": (4, 0, 0)},   "upper_arm_r": {"rot": (-10, 0, 6)},  "upper_arm_l": {"rot": (4, 0, -4)},   "weapon": {"rot": (0, 0, 0)},   "thigh_l": {"rot": (0, 0, 0)},   "thigh_r": {"rot": (0, 0, 0)},   "cloak": {"rot": (3, 0, 0)}},
    })

    add_pose_action(arm, "Hit", 10, {
        1:  {"torso": {"rot": (4, 0, 0)},    "head": {"rot": (0, 0, 0)}},
        4:  {"torso": {"rot": (-22, 0, 12)}, "head": {"rot": (-18, 0, -10)}, "upper_arm_l": {"rot": (-28, 0, -18)}, "upper_arm_r": {"rot": (-24, 0, 18)}},
        10: {"torso": {"rot": (4, 0, 0)},    "head": {"rot": (0, 0, 0)},     "upper_arm_l": {"rot": (4, 0, -4)},     "upper_arm_r": {"rot": (-8, 0, 4)}},
    })

    add_pose_action(arm, "Death", 24, {
        1:  {"pelvis": {"loc": (0, 0, 0)},        "torso": {"rot": (4, 0, 0)}},
        10: {"pelvis": {"loc": (0, 0, -0.35)},    "torso": {"rot": (26, 0, 14)}, "thigh_l": {"rot": (-56, 0, 0)}, "shin_l": {"rot": (78, 0, 0)}, "thigh_r": {"rot": (-42, 0, 0)}, "shin_r": {"rot": (64, 0, 0)}},
        24: {"pelvis": {"loc": (0, 0.25, -0.78)}, "torso": {"rot": (82, 16, 22)}, "head": {"rot": (24, 0, 0)}, "upper_arm_r": {"rot": (48, 0, 38)}, "upper_arm_l": {"rot": (40, 0, -42)}},
    })

    out_path = os.path.join(ROOT_DIR, "game", "assets", "models", "delver.glb")
    export_glb(out_path)


if __name__ == "__main__":
    build_delver()
