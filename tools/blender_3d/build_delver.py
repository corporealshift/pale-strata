#!/usr/bin/env python3
"""
Builds and animates The Delver (Pale Strata hero class 1) in Blender 5.3:
- Layered weathered iron & ochre-bronze relic plate armor, kettle-visor helm,
  broad layered pauldrons, tattered mantle, heavy carved monolith pick-hammer,
  and warm glowing amber hip furnace-lantern.
- Rigged humanoid skeleton with 6 glTF-exported animations:
  Idle, Run, AttackCleave, CastSlam, Hit, Death.

Run:
    blender --background --python tools/blender_3d/build_delver.py
"""

import os
import sys
import bpy
import bmesh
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
    apply_box_uv,
    shade_smooth,
    add_bevel_and_subsurf,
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

    # Character faces -Y in Blender (+Z up -> exports cleanly to +Z/-Z forward in Godot)
    add_bone("root", (0.0, 0.0, 0.0), (0.0, 0.0, 0.25))
    add_bone("pelvis", (0.0, 0.0, 0.92), (0.0, 0.0, 1.06), "root")
    add_bone("torso", (0.0, 0.0, 1.06), (0.0, 0.0, 1.54), "pelvis")
    add_bone("head", (0.0, 0.0, 1.56), (0.0, 0.0, 1.88), "torso")

    add_bone("cloak", (0.0, 0.17, 1.46), (0.0, 0.34, 0.52), "torso")
    add_bone("lantern", (-0.28, 0.06, 0.94), (-0.34, 0.06, 0.62), "pelvis")

    # Arms
    add_bone("upper_arm_l", (-0.32, 0.0, 1.46), (-0.42, -0.04, 1.14), "torso")
    add_bone("forearm_l", (-0.42, -0.04, 1.14), (-0.36, -0.22, 0.88), "upper_arm_l")

    add_bone("upper_arm_r", (0.32, 0.0, 1.46), (0.42, -0.04, 1.14), "torso")
    add_bone("forearm_r", (0.42, -0.04, 1.14), (0.34, -0.28, 0.92), "upper_arm_r")
    add_bone("weapon", (0.34, -0.28, 0.92), (0.34, -0.70, 1.38), "forearm_r")

    # Legs
    add_bone("thigh_l", (-0.15, 0.0, 0.90), (-0.17, -0.02, 0.48), "pelvis")
    add_bone("shin_l", (-0.17, -0.02, 0.48), (-0.17, 0.0, 0.06), "thigh_l")

    add_bone("thigh_r", (0.15, 0.0, 0.90), (0.17, -0.02, 0.48), "pelvis")
    add_bone("shin_r", (0.17, -0.02, 0.48), (0.17, 0.0, 0.06), "thigh_r")

    bpy.ops.object.mode_set(mode="OBJECT")
    return arm_obj


def add_part(obj, loc, rot_deg=(0, 0, 0), arm_obj=None, bone_name=None):
    import math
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
        "DelverPlate",
        tex_dir,
        stem="delver_plate",
        base_color=(0.82, 0.78, 0.72, 1.0),
        metallic=0.72,
        roughness=0.42,
        uv_scale=2.2,
    )
    mat_trim = load_pbr_material(
        "DelverBronzeTrim",
        tex_dir,
        stem="delver_plate",
        base_color=(0.76, 0.56, 0.34, 1.0),
        metallic=0.80,
        roughness=0.35,
        uv_scale=2.5,
    )
    mat_cloth = load_pbr_material(
        "DelverMantle",
        tex_dir,
        stem="stone_pillar",
        base_color=(0.38, 0.30, 0.22, 1.0),
        metallic=0.05,
        roughness=0.88,
        uv_scale=2.0,
    )
    mat_dark = load_pbr_material(
        "DelverUnderArmor",
        tex_dir,
        base_color=(0.09, 0.09, 0.11, 1.0),
        metallic=0.25,
        roughness=0.75,
    )
    mat_wood = load_pbr_material(
        "HammerHaft",
        tex_dir,
        stem="stone_pillar",
        base_color=(0.28, 0.20, 0.13, 1.0),
        metallic=0.05,
        roughness=0.82,
        uv_scale=3.0,
    )
    mat_stone_head = load_pbr_material(
        "MonolithHammerHead",
        tex_dir,
        stem="stone_pillar",
        base_color=(0.66, 0.64, 0.60, 1.0),
        metallic=0.45,
        roughness=0.52,
        uv_scale=2.2,
    )
    mat_lantern_glow = load_pbr_material(
        "LanternAmberCore",
        tex_dir,
        base_color=(1.0, 0.78, 0.36, 1.0),
        metallic=0.0,
        roughness=0.2,
        emission_color=(1.0, 0.66, 0.22, 1.0),
        emission_strength=6.5,
    )

    arm = build_armature()

    # --- TORSO & CUIRASS ---
    cuirass = make_beveled_box("Cuirass", (0.48, 0.32, 0.46), bevel=0.055, mat=mat_plate, uv_scale=1.8)
    add_part(cuirass, (0.0, 0.0, 1.30), (0, 0, 0), arm, "torso")

    chest_ridge = make_beveled_box("ChestRidge", (0.34, 0.35, 0.26), bevel=0.04, mat=mat_trim, uv_scale=2.2)
    add_part(chest_ridge, (0.0, -0.02, 1.36), (-6, 0, 0), arm, "torso")

    gorget = make_tapered_limb("Gorget", 0.12, 0.20, 0.17, segments=14, mat=mat_trim)
    add_part(gorget, (0.0, 0.0, 1.49), (0, 0, 0), arm, "torso")

    # Pelvis belt & armored tassets/faulds
    belt = make_beveled_box("Belt", (0.44, 0.30, 0.14), bevel=0.03, mat=mat_trim)
    add_part(belt, (0.0, 0.0, 0.98), (0, 0, 0), arm, "pelvis")

    tasset_l = make_beveled_box("TassetL", (0.20, 0.28, 0.24), bevel=0.025, mat=mat_plate)
    add_part(tasset_l, (-0.18, -0.02, 0.84), (0, 12, 0), arm, "pelvis")

    tasset_r = make_beveled_box("TassetR", (0.20, 0.28, 0.24), bevel=0.025, mat=mat_plate)
    add_part(tasset_r, (0.18, -0.02, 0.84), (0, -12, 0), arm, "pelvis")

    tabard = make_beveled_box("FrontTabard", (0.18, 0.05, 0.42), bevel=0.015, mat=mat_cloth)
    add_part(tabard, (0.0, -0.16, 0.72), (8, 0, 0), arm, "pelvis")

    # --- KETTLE-VISOR HELM ---
    helm_dome = make_sphere("HelmDome", 0.17, (0.96, 1.05, 1.05), mat=mat_plate)
    add_part(helm_dome, (0.0, 0.0, 1.74), (0, 0, 0), arm, "head")

    helm_brim = make_tapered_limb("HelmBrim", 0.06, 0.21, 0.17, segments=16, mat=mat_trim)
    add_part(helm_brim, (0.0, -0.01, 1.66), (4, 0, 0), arm, "head")

    helm_crest = make_beveled_box("HelmCrest", (0.045, 0.28, 0.07), bevel=0.012, mat=mat_trim)
    add_part(helm_crest, (0.0, 0.01, 1.88), (0, 0, 0), arm, "head")

    visor = make_beveled_box("HelmVisor", (0.22, 0.16, 0.14), bevel=0.025, mat=mat_plate)
    add_part(visor, (0.0, -0.10, 1.65), (0, 0, 0), arm, "head")

    visor_slit = make_beveled_box("VisorSlit", (0.16, 0.05, 0.032), bevel=0.005, mat=mat_dark)
    add_part(visor_slit, (0.0, -0.175, 1.68), (0, 0, 0), arm, "head")

    # --- TATTERED OCHRE MANTLE / CLOAK ---
    cloak_upper = make_beveled_box("CloakUpper", (0.50, 0.10, 0.44), bevel=0.02, mat=mat_cloth)
    add_part(cloak_upper, (0.0, 0.21, 1.24), (-14, 0, 0), arm, "cloak")

    cloak_lower = make_beveled_box("CloakLower", (0.58, 0.08, 0.56), bevel=0.02, mat=mat_cloth)
    add_part(cloak_lower, (0.0, 0.29, 0.78), (-12, 0, 0), arm, "cloak")

    # --- GLOWING HIP FURNACE LANTERN ---
    lantern_frame_top = make_tapered_limb("LanternCap", 0.08, 0.10, 0.04, segments=8, mat=mat_trim)
    add_part(lantern_frame_top, (-0.31, 0.05, 0.85), (0, 0, 0), arm, "lantern")

    lantern_core = make_tapered_limb("LanternCore", 0.16, 0.072, 0.082, segments=8, mat=mat_lantern_glow)
    add_part(lantern_core, (-0.31, 0.05, 0.69), (0, 0, 0), arm, "lantern")

    lantern_base = make_tapered_limb("LanternBase", 0.05, 0.07, 0.09, segments=8, mat=mat_trim)
    add_part(lantern_base, (-0.31, 0.05, 0.64), (0, 0, 0), arm, "lantern")

    # --- BROAD LAYERED PAULDRONS & ARMS ---
    for side, sgn in (("l", -1.0), ("r", 1.0)):
        pauldron_top = make_sphere(f"PauldronTop_{side}", 0.17, (1.15, 1.05, 0.82), mat=mat_plate)
        add_part(pauldron_top, (sgn * 0.34, 0.0, 1.48), (0, sgn * 18, 0), arm, f"upper_arm_{side}")

        pauldron_rim = make_sphere(f"PauldronRim_{side}", 0.15, (1.1, 1.0, 0.55), mat=mat_trim)
        add_part(pauldron_rim, (sgn * 0.38, 0.0, 1.38), (0, sgn * 24, 0), arm, f"upper_arm_{side}")

        uarm = make_tapered_limb(f"UpperArm_{side}", 0.30, 0.085, 0.10, segments=10, mat=mat_dark)
        add_part(uarm, (sgn * 0.37, -0.02, 1.15), (6, -sgn * 14, 0), arm, f"upper_arm_{side}")

        gauntlet = make_tapered_limb(f"Gauntlet_{side}", 0.30, 0.075, 0.095, segments=10, mat=mat_plate)
        add_part(gauntlet, (sgn * 0.38, -0.15, 0.90), (-36, sgn * 12, 0), arm, f"forearm_{side}")

        fist = make_sphere(f"Fist_{side}", 0.075, (1.0, 1.1, 0.95), mat=mat_trim)
        add_part(fist, (sgn * 0.35, -0.26, 0.89), (0, 0, 0), arm, f"forearm_{side}")

    # --- HEAVY CARVED MONOLITH PICK-HAMMER ---
    haft = make_tapered_limb("HammerHaft", 1.45, 0.032, 0.038, segments=10, mat=mat_wood)
    add_part(haft, (0.34, -0.08, 0.62), (44, 0, 0), arm, "weapon")

    collar = make_beveled_box("HammerCollar", (0.14, 0.16, 0.18), bevel=0.02, mat=mat_trim)
    add_part(collar, (0.34, -0.82, 1.38), (44, 0, 0), arm, "weapon")

    # Blunt carved monolith hammer face (forward)
    hammer_face = make_beveled_box("HammerFace", (0.20, 0.24, 0.24), bevel=0.03, mat=mat_stone_head, uv_scale=2.2)
    add_part(hammer_face, (0.34, -0.96, 1.28), (44, 0, 0), arm, "weapon")

    # Curved excavation pick spike (rear)
    pick_spike = make_tapered_limb("PickSpike", 0.38, 0.075, 0.014, segments=6, mat=mat_plate)
    add_part(pick_spike, (0.34, -0.76, 1.44), (-32, 0, 0), arm, "weapon")

    # --- ARMORED LEGS & GREAVES ---
    for side, sgn in (("l", -1.0), ("r", 1.0)):
        thigh = make_tapered_limb(f"Thigh_{side}", 0.42, 0.10, 0.125, segments=12, mat=mat_dark)
        add_part(thigh, (sgn * 0.16, -0.01, 0.48), (0, 0, 0), arm, f"thigh_{side}")

        knee = make_sphere(f"KneeCap_{side}", 0.105, (0.95, 1.1, 0.9), mat=mat_trim)
        add_part(knee, (sgn * 0.16, -0.05, 0.48), (0, 0, 0), arm, f"shin_{side}")

        greave = make_tapered_limb(f"Greave_{side}", 0.42, 0.095, 0.11, segments=12, mat=mat_plate)
        add_part(greave, (sgn * 0.16, 0.0, 0.07), (0, 0, 0), arm, f"shin_{side}")

        boot = make_beveled_box(f"Boot_{side}", (0.16, 0.28, 0.12), bevel=0.025, mat=mat_plate)
        add_part(boot, (sgn * 0.16, -0.05, 0.06), (0, 0, 0), arm, f"shin_{side}")

    # --- SKELETAL ANIMATION CLIPS (24 FPS) ---
    # 1. Idle (heavy breathing + subtle lantern sway)
    add_pose_action(arm, "Idle", 40, {
        1:  {"torso": {"rot": (3, 0, 0)}, "upper_arm_r": {"rot": (-8, 0, 4)}, "upper_arm_l": {"rot": (4, 0, -4)}, "lantern": {"rot": (0, 4, 0)}, "cloak": {"rot": (2, 0, 0)}},
        20: {"torso": {"rot": (7, 0, 0)}, "upper_arm_r": {"rot": (-4, 0, 6)}, "upper_arm_l": {"rot": (7, 0, -6)}, "lantern": {"rot": (0, -5, 0)}, "cloak": {"rot": (5, 0, 0)}},
        40: {"torso": {"rot": (3, 0, 0)}, "upper_arm_r": {"rot": (-8, 0, 4)}, "upper_arm_l": {"rot": (4, 0, -4)}, "lantern": {"rot": (0, 4, 0)}, "cloak": {"rot": (2, 0, 0)}},
    })

    # 2. Run (weighty armored stride)
    add_pose_action(arm, "Run", 20, {
        1:  {"pelvis": {"loc": (0, 0, -0.04)}, "torso": {"rot": (16, 0, -8)}, "thigh_l": {"rot": (-36, 0, 0)}, "shin_l": {"rot": (18, 0, 0)}, "thigh_r": {"rot": (32, 0, 0)}, "shin_r": {"rot": (24, 0, 0)}, "upper_arm_l": {"rot": (26, 0, -6)}, "upper_arm_r": {"rot": (-22, 0, 8)}, "lantern": {"rot": (12, -10, 0)}, "cloak": {"rot": (22, 0, 0)}},
        6:  {"pelvis": {"loc": (0, 0, 0.04)},  "torso": {"rot": (14, 0, 0)},  "thigh_l": {"rot": (-4, 0, 0)},  "shin_l": {"rot": (8, 0, 0)},  "thigh_r": {"rot": (4, 0, 0)},  "shin_r": {"rot": (38, 0, 0)}, "upper_arm_l": {"rot": (0, 0, -6)},  "upper_arm_r": {"rot": (-8, 0, 6)},  "lantern": {"rot": (8, 0, 0)},   "cloak": {"rot": (16, 0, 0)}},
        11: {"pelvis": {"loc": (0, 0, -0.04)}, "torso": {"rot": (16, 0, 8)},  "thigh_l": {"rot": (32, 0, 0)},  "shin_l": {"rot": (24, 0, 0)}, "thigh_r": {"rot": (-36, 0, 0)}, "shin_r": {"rot": (18, 0, 0)}, "upper_arm_l": {"rot": (-26, 0, -6)}, "upper_arm_r": {"rot": (14, 0, 8)}, "lantern": {"rot": (12, 10, 0)},  "cloak": {"rot": (24, 0, 0)}},
        16: {"pelvis": {"loc": (0, 0, 0.04)},  "torso": {"rot": (14, 0, 0)},  "thigh_l": {"rot": (4, 0, 0)},   "shin_l": {"rot": (38, 0, 0)}, "thigh_r": {"rot": (-4, 0, 0)},  "shin_r": {"rot": (8, 0, 0)},  "upper_arm_l": {"rot": (0, 0, -6)},  "upper_arm_r": {"rot": (-8, 0, 6)},  "lantern": {"rot": (8, 0, 0)},   "cloak": {"rot": (16, 0, 0)}},
        20: {"pelvis": {"loc": (0, 0, -0.04)}, "torso": {"rot": (16, 0, -8)}, "thigh_l": {"rot": (-36, 0, 0)}, "shin_l": {"rot": (18, 0, 0)}, "thigh_r": {"rot": (32, 0, 0)}, "shin_r": {"rot": (24, 0, 0)}, "upper_arm_l": {"rot": (26, 0, -6)}, "upper_arm_r": {"rot": (-22, 0, 8)}, "lantern": {"rot": (12, -10, 0)}, "cloak": {"rot": (22, 0, 0)}},
    })

    # 3. AttackCleave (crisp wind-up -> powerful wide horizontal swing -> recovery)
    add_pose_action(arm, "AttackCleave", 16, {
        1:  {"torso": {"rot": (6, 0, 0)},   "upper_arm_r": {"rot": (-10, 0, 8)},  "weapon": {"rot": (0, 0, 0)}},
        5:  {"torso": {"rot": (-6, 0, -34)}, "upper_arm_r": {"rot": (-78, -22, 24)}, "forearm_r": {"rot": (-28, 0, 0)}, "weapon": {"rot": (-24, 0, -25)}, "upper_arm_l": {"rot": (-24, 0, 18)}, "lantern": {"rot": (0, -22, 0)}},
        9:  {"torso": {"rot": (24, 0, 44)},  "upper_arm_r": {"rot": (36, 26, -42)},  "forearm_r": {"rot": (16, 0, 0)},  "weapon": {"rot": (52, 0, 32)},   "upper_arm_l": {"rot": (30, 0, -22)}, "lantern": {"rot": (10, 28, 0)}},
        13: {"torso": {"rot": (16, 0, 26)},  "upper_arm_r": {"rot": (18, 12, -22)},  "forearm_r": {"rot": (8, 0, 0)},   "weapon": {"rot": (26, 0, 16)}},
        16: {"torso": {"rot": (6, 0, 0)},   "upper_arm_r": {"rot": (-10, 0, 8)},  "forearm_r": {"rot": (0, 0, 0)},   "weapon": {"rot": (0, 0, 0)},     "upper_arm_l": {"rot": (4, 0, -4)},   "lantern": {"rot": (0, 4, 0)}},
    })

    # 4. CastSlam (two-handed overhead monolith lift -> seismic slam!)
    add_pose_action(arm, "CastSlam", 22, {
        1:  {"pelvis": {"loc": (0, 0, 0)},     "torso": {"rot": (4, 0, 0)},   "upper_arm_r": {"rot": (-10, 0, 6)},  "upper_arm_l": {"rot": (4, 0, -4)},   "weapon": {"rot": (0, 0, 0)}},
        8:  {"pelvis": {"loc": (0, 0, 0.12)},  "torso": {"rot": (-18, 0, 0)}, "upper_arm_r": {"rot": (-138, 0, -14)}, "upper_arm_l": {"rot": (-128, 0, 16)}, "weapon": {"rot": (-35, 0, 0)}, "cloak": {"rot": (-14, 0, 0)}},
        13: {"pelvis": {"loc": (0, 0, -0.18)}, "torso": {"rot": (42, 0, 0)},  "upper_arm_r": {"rot": (34, 0, -8)},  "upper_arm_l": {"rot": (26, 0, 8)},   "weapon": {"rot": (68, 0, 0)},  "thigh_l": {"rot": (-28, 0, 0)}, "thigh_r": {"rot": (-28, 0, 0)}, "cloak": {"rot": (34, 0, 0)}},
        18: {"pelvis": {"loc": (0, 0, -0.08)}, "torso": {"rot": (22, 0, 0)},  "upper_arm_r": {"rot": (12, 0, -4)},  "upper_arm_l": {"rot": (10, 0, 4)},   "weapon": {"rot": (28, 0, 0)}},
        22: {"pelvis": {"loc": (0, 0, 0)},     "torso": {"rot": (4, 0, 0)},   "upper_arm_r": {"rot": (-10, 0, 6)},  "upper_arm_l": {"rot": (4, 0, -4)},   "weapon": {"rot": (0, 0, 0)},   "thigh_l": {"rot": (0, 0, 0)},   "thigh_r": {"rot": (0, 0, 0)},   "cloak": {"rot": (2, 0, 0)}},
    })

    # 5. Hit (stagger back)
    add_pose_action(arm, "Hit", 10, {
        1:  {"torso": {"rot": (4, 0, 0)},   "head": {"rot": (0, 0, 0)}},
        4:  {"torso": {"rot": (-22, 0, 12)}, "head": {"rot": (-18, 0, -10)}, "upper_arm_l": {"rot": (-28, 0, -18)}, "upper_arm_r": {"rot": (-24, 0, 18)}},
        10: {"torso": {"rot": (4, 0, 0)},   "head": {"rot": (0, 0, 0)},    "upper_arm_l": {"rot": (4, 0, -4)},     "upper_arm_r": {"rot": (-8, 0, 4)}},
    })

    # 6. Death (heavy armored collapse)
    add_pose_action(arm, "Death", 24, {
        1:  {"pelvis": {"loc": (0, 0, 0)},     "torso": {"rot": (4, 0, 0)}},
        10: {"pelvis": {"loc": (0, 0, -0.35)}, "torso": {"rot": (26, 0, 14)}, "thigh_l": {"rot": (-56, 0, 0)}, "shin_l": {"rot": (78, 0, 0)}, "thigh_r": {"rot": (-42, 0, 0)}, "shin_r": {"rot": (64, 0, 0)}},
        24: {"pelvis": {"loc": (0, 0.25, -0.78)}, "torso": {"rot": (82, 16, 22)}, "head": {"rot": (24, 0, 0)}, "upper_arm_r": {"rot": (48, 0, 38)}, "upper_arm_l": {"rot": (40, 0, -42)}},
    })

    out_path = os.path.join(ROOT_DIR, "game", "assets", "models", "delver.glb")
    export_glb(out_path)


if __name__ == "__main__":
    build_delver()
