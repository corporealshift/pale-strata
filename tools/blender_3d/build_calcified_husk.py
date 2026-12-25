#!/usr/bin/env python3
"""
Builds and animates the Calcified Husk (first Stratum I enemy) in Blender 5.3:
- Hunched limestone-and-bone horror with jagged stratified rock carapace plates,
  glowing phosphor-cyan ribcage/eye fissures, elongated clawed arms, and
  skeletal legs.
- Rigged armature with 5 glTF-exported animations:
  Idle, Walk, Attack (clear D1 wind-up + savage claw lunge), Hit, Death.

Run:
    blender --background --python tools/blender_3d/build_calcified_husk.py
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
    bind_mesh_to_bone,
    add_pose_action,
    export_glb,
)


def add_part(obj, loc, rot_deg=(0, 0, 0), arm_obj=None, bone_name=None):
    obj.location = Vector(loc)
    obj.rotation_euler = (math.radians(rot_deg[0]), math.radians(rot_deg[1]), math.radians(rot_deg[2]))
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    obj.select_set(False)
    if arm_obj and bone_name:
        bind_mesh_to_bone(obj, arm_obj, bone_name)
    return obj


def build_armature() -> bpy.types.Object:
    arm_data = bpy.data.armatures.new("HuskRig")
    arm_obj = bpy.data.objects.new("HuskRig", arm_data)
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
    add_bone("pelvis", (0.0, 0.04, 1.02), (0.0, 0.0, 1.18), "root")
    add_bone("spine", (0.0, 0.0, 1.18), (0.0, -0.18, 1.66), "pelvis")
    add_bone("head", (0.0, -0.22, 1.68), (0.0, -0.34, 1.98), "spine")

    # Elongated predatory clawed arms
    add_bone("arm_l", (-0.38, -0.12, 1.56), (-0.54, -0.24, 1.14), "spine")
    add_bone("forearm_l", (-0.54, -0.24, 1.14), (-0.48, -0.52, 0.78), "arm_l")

    add_bone("arm_r", (0.38, -0.12, 1.56), (0.54, -0.24, 1.14), "spine")
    add_bone("forearm_r", (0.54, -0.24, 1.14), (0.48, -0.52, 0.78), "arm_r")

    # Hunched digitigrade-ish legs
    add_bone("thigh_l", (-0.18, 0.04, 0.98), (-0.22, -0.10, 0.52), "pelvis")
    add_bone("shin_l", (-0.22, -0.10, 0.52), (-0.20, 0.02, 0.05), "thigh_l")

    add_bone("thigh_r", (0.18, 0.04, 0.98), (0.22, -0.10, 0.52), "pelvis")
    add_bone("shin_r", (0.22, -0.10, 0.52), (0.20, 0.02, 0.05), "thigh_r")

    bpy.ops.object.mode_set(mode="OBJECT")
    return arm_obj


def build_husk() -> None:
    reset_scene()
    tex_dir = os.path.join(ROOT_DIR, "game", "assets", "textures")

    mat_carapace = load_pbr_material(
        "HuskCarapace",
        tex_dir,
        stem="husk_carapace",
        base_color=(0.86, 0.88, 0.86, 1.0),
        metallic=0.05,
        roughness=0.78,
        uv_scale=2.0,
    )
    mat_dark_bone = load_pbr_material(
        "HuskDarkBone",
        tex_dir,
        stem="husk_carapace",
        base_color=(0.35, 0.38, 0.42, 1.0),
        metallic=0.05,
        roughness=0.86,
        uv_scale=2.4,
    )
    mat_cyan_glow = load_pbr_material(
        "HuskPhosphorCore",
        tex_dir,
        base_color=(0.45, 0.94, 1.0, 1.0),
        metallic=0.0,
        roughness=0.2,
        emission_color=(0.30, 0.92, 1.0, 1.0),
        emission_strength=5.8,
    )

    arm = build_armature()

    # --- PELVIS & SPINE ---
    pelvis = make_beveled_box("PelvisStone", (0.36, 0.24, 0.20), bevel=0.04, mat=mat_carapace)
    add_part(pelvis, (0.0, 0.04, 1.04), (10, 0, 0), arm, "pelvis")

    core_glow = make_sphere("PhosphorRibCore", 0.16, (1.15, 0.95, 1.45), mat=mat_cyan_glow)
    add_part(core_glow, (0.0, -0.10, 1.40), (18, 0, 0), arm, "spine")

    # Jagged calcified rib plates wrapping the glowing core
    for idx, rz in enumerate((1.24, 1.38, 1.52)):
        w = 0.46 + idx * 0.07
        rib = make_beveled_box(f"RibPlate_{idx}", (w, 0.34, 0.10), bevel=0.025, mat=mat_carapace)
        add_part(rib, (0.0, -0.09 - idx * 0.03, rz), (18, 0, 0), arm, "spine")

    # Hunched dorsal limestone spikes
    for i, (sx, sy, sz, pitch) in enumerate([
        (0.0, 0.10, 1.66, -34),
        (-0.22, 0.06, 1.64, -26),
        (0.22, 0.06, 1.64, -26),
        (0.0, 0.14, 1.44, -46),
    ]):
        spike = make_tapered_limb(f"DorsalSpike_{i}", 0.32, 0.075, 0.014, segments=6, mat=mat_carapace)
        add_part(spike, (sx, sy, sz), (pitch, 0, 0), arm, "spine")

    # --- SKULL & GLOWING MINERAL EYES ---
    skull = make_sphere("HuskSkull", 0.17, (0.92, 1.12, 1.10), mat=mat_carapace)
    add_part(skull, (0.0, -0.28, 1.80), (14, 0, 0), arm, "head")

    jaw = make_beveled_box("HuskJaw", (0.16, 0.18, 0.10), bevel=0.02, mat=mat_dark_bone)
    add_part(jaw, (0.0, -0.34, 1.67), (20, 0, 0), arm, "head")

    for sgn, name in ((-1.0, "EyeL"), (1.0, "EyeR")):
        eye = make_sphere(name, 0.036, (1.1, 0.8, 0.85), mat=mat_cyan_glow)
        add_part(eye, (sgn * 0.068, -0.43, 1.82), (0, 0, 0), arm, "head")

    mouth_glow = make_beveled_box("MouthGlow", (0.11, 0.08, 0.045), bevel=0.01, mat=mat_cyan_glow)
    add_part(mouth_glow, (0.0, -0.41, 1.71), (0, 0, 0), arm, "head")

    # --- JAGGED STONE SHOULDERS & ELONGATED CLAWED ARMS ---
    for side, sgn in (("l", -1.0), ("r", 1.0)):
        sh_rock = make_beveled_box(f"ShoulderRock_{side}", (0.28, 0.28, 0.24), bevel=0.04, mat=mat_carapace)
        add_part(sh_rock, (sgn * 0.40, -0.10, 1.60), (12, sgn * 22, sgn * 10), arm, f"arm_{side}")

        sh_spike = make_tapered_limb(f"ShoulderSpike_{side}", 0.28, 0.065, 0.012, segments=6, mat=mat_carapace)
        add_part(sh_spike, (sgn * 0.48, -0.06, 1.68), (-18, sgn * 36, 0), arm, f"arm_{side}")

        uarm = make_tapered_limb(f"UpperArm_{side}", 0.44, 0.08, 0.105, segments=8, mat=mat_carapace)
        add_part(uarm, (sgn * 0.50, -0.22, 1.15), (14, -sgn * 18, 0), arm, f"arm_{side}")

        # Glowing mineral fissure along forearm
        farm = make_tapered_limb(f"Forearm_{side}", 0.46, 0.085, 0.095, segments=8, mat=mat_carapace)
        add_part(farm, (sgn * 0.50, -0.42, 0.82), (-42, sgn * 10, 0), arm, f"forearm_{side}")

        vein = make_tapered_limb(f"ArmVein_{side}", 0.28, 0.032, 0.022, segments=6, mat=mat_cyan_glow)
        add_part(vein, (sgn * 0.53, -0.38, 0.92), (-42, sgn * 10, 0), arm, f"forearm_{side}")

        # 3 long jagged stone claws per hand
        for ci, off_x in enumerate((-0.07, 0.0, 0.07)):
            claw = make_tapered_limb(f"Claw_{side}_{ci}", 0.26, 0.028, 0.006, segments=5, mat=mat_dark_bone)
            add_part(claw, (sgn * 0.48 + off_x, -0.58, 0.68), (-118, sgn * (ci - 1) * 14, 0), arm, f"forearm_{side}")

    # --- SKELETAL LIMESTONE LEGS ---
    for side, sgn in (("l", -1.0), ("r", 1.0)):
        thigh = make_tapered_limb(f"Thigh_{side}", 0.48, 0.085, 0.11, segments=8, mat=mat_carapace)
        add_part(thigh, (sgn * 0.20, -0.06, 0.52), (-16, 0, 0), arm, f"thigh_{side}")

        shin = make_tapered_limb(f"Shin_{side}", 0.48, 0.07, 0.09, segments=8, mat=mat_carapace)
        add_part(shin, (sgn * 0.20, -0.02, 0.05), (14, 0, 0), arm, f"shin_{side}")

        foot = make_beveled_box(f"Foot_{side}", (0.16, 0.30, 0.09), bevel=0.02, mat=mat_dark_bone)
        add_part(foot, (sgn * 0.20, -0.08, 0.045), (0, 0, 0), arm, f"shin_{side}")

    # --- SKELETAL ANIMATIONS (24 FPS) ---
    # 1. Idle (menacing hunched breathe)
    add_pose_action(arm, "Idle", 36, {
        1:  {"spine": {"rot": (6, 0, 0)},  "arm_l": {"rot": (-6, 0, -8)},  "arm_r": {"rot": (-6, 0, 8)},  "head": {"rot": (4, -6, 0)}},
        18: {"spine": {"rot": (12, 0, 0)}, "arm_l": {"rot": (6, 0, -14)},  "arm_r": {"rot": (6, 0, 14)},  "head": {"rot": (-4, 8, 0)}},
        36: {"spine": {"rot": (6, 0, 0)},  "arm_l": {"rot": (-6, 0, -8)},  "arm_r": {"rot": (-6, 0, 8)},  "head": {"rot": (4, -6, 0)}},
    })

    # 2. Walk (stalking hunched stride)
    add_pose_action(arm, "Walk", 24, {
        1:  {"pelvis": {"loc": (0, 0, -0.05)}, "spine": {"rot": (14, 0, -10)}, "thigh_l": {"rot": (-32, 0, 0)}, "shin_l": {"rot": (16, 0, 0)}, "thigh_r": {"rot": (28, 0, 0)},  "shin_r": {"rot": (22, 0, 0)}, "arm_l": {"rot": (24, 0, -10)},  "arm_r": {"rot": (-26, 0, 10)}},
        7:  {"pelvis": {"loc": (0, 0, 0.04)},  "spine": {"rot": (10, 0, 0)},   "thigh_l": {"rot": (0, 0, 0)},   "shin_l": {"rot": (8, 0, 0)},  "thigh_r": {"rot": (0, 0, 0)},   "shin_r": {"rot": (32, 0, 0)}},
        13: {"pelvis": {"loc": (0, 0, -0.05)}, "spine": {"rot": (14, 0, 10)},  "thigh_l": {"rot": (28, 0, 0)},  "shin_l": {"rot": (22, 0, 0)}, "thigh_r": {"rot": (-32, 0, 0)}, "shin_r": {"rot": (16, 0, 0)}, "arm_l": {"rot": (-26, 0, -10)}, "arm_r": {"rot": (24, 0, 10)}},
        19: {"pelvis": {"loc": (0, 0, 0.04)},  "spine": {"rot": (10, 0, 0)},   "thigh_l": {"rot": (0, 0, 0)},   "shin_l": {"rot": (32, 0, 0)}, "thigh_r": {"rot": (0, 0, 0)},   "shin_r": {"rot": (8, 0, 0)}},
        24: {"pelvis": {"loc": (0, 0, -0.05)}, "spine": {"rot": (14, 0, -10)}, "thigh_l": {"rot": (-32, 0, 0)}, "shin_l": {"rot": (16, 0, 0)}, "thigh_r": {"rot": (28, 0, 0)},  "shin_r": {"rot": (22, 0, 0)}, "arm_l": {"rot": (24, 0, -10)},  "arm_r": {"rot": (-26, 0, 10)}},
    })

    # 3. Attack (huge readable D1 telegraph raise -> savage twin-claw rake!)
    add_pose_action(arm, "Attack", 22, {
        1:  {"spine": {"rot": (8, 0, 0)},    "arm_l": {"rot": (0, 0, -8)},    "arm_r": {"rot": (0, 0, 8)}},
        9:  {"spine": {"rot": (-22, 0, -14)}, "head": {"rot": (-18, 0, 0)},   "arm_l": {"rot": (-118, 0, -28)}, "arm_r": {"rot": (-132, 0, 28)}, "forearm_l": {"rot": (-26, 0, 0)}, "forearm_r": {"rot": (-26, 0, 0)}},
        14: {"spine": {"rot": (44, 0, 22)},   "head": {"rot": (20, 0, 0)},    "arm_l": {"rot": (48, 0, 18)},    "arm_r": {"rot": (56, 0, -22)},  "forearm_l": {"rot": (24, 0, 0)},  "forearm_r": {"rot": (24, 0, 0)}},
        19: {"spine": {"rot": (22, 0, 10)},   "arm_l": {"rot": (16, 0, -4)},  "arm_r": {"rot": (18, 0, 4)}},
        22: {"spine": {"rot": (8, 0, 0)},     "head": {"rot": (0, 0, 0)},     "arm_l": {"rot": (0, 0, -8)},     "arm_r": {"rot": (0, 0, 8)},     "forearm_l": {"rot": (0, 0, 0)},   "forearm_r": {"rot": (0, 0, 0)}},
    })

    # 4. Hit (stagger recoil)
    add_pose_action(arm, "Hit", 10, {
        1:  {"spine": {"rot": (8, 0, 0)}},
        4:  {"spine": {"rot": (-26, 0, -16)}, "head": {"rot": (-22, 0, 12)}, "arm_l": {"rot": (-38, 0, -26)}, "arm_r": {"rot": (-34, 0, 24)}},
        10: {"spine": {"rot": (8, 0, 0)},     "head": {"rot": (0, 0, 0)},    "arm_l": {"rot": (0, 0, -8)},    "arm_r": {"rot": (0, 0, 8)}},
    })

    # 5. Death (crumple backward onto stone)
    add_pose_action(arm, "Death", 22, {
        1:  {"pelvis": {"loc": (0, 0, 0)},       "spine": {"rot": (8, 0, 0)}},
        10: {"pelvis": {"loc": (0, 0.16, -0.40)}, "spine": {"rot": (-32, 0, -18)}, "thigh_l": {"rot": (-52, 0, 0)}, "thigh_r": {"rot": (-44, 0, 0)}},
        22: {"pelvis": {"loc": (0, 0.42, -0.88)}, "spine": {"rot": (-86, -14, -20)}, "arm_l": {"rot": (-46, 0, -54)}, "arm_r": {"rot": (-52, 0, 48)}},
    })

    out_path = os.path.join(ROOT_DIR, "game", "assets", "models", "calcified_husk.glb")
    export_glb(out_path)


if __name__ == "__main__":
    build_husk()
