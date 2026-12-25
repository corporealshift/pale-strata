#!/usr/bin/env python3
"""
Upgraded Sculpted Volumetric 3D Calcified Husk (v2) in Blender 5.3:
- Anatomical sculpted cranium with recessed eye sockets, cheekbone ridges,
  separated jaw, glowing phosphor-cyan eyes & throat core.
- Actual 5-pair curved C-shaped bone-stone ribcage wrapping a glowing cyan
  vertebral core, jagged limestone rock carapace shards across shoulders/back/
  forearms, and curved 4-claw skeletal stone hands.
- Rigged armature with 5 glTF animations: Idle, Walk, Attack, Hit, Death.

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
    make_sphere,
    make_tapered_limb,
    make_lofted_profile,
    make_curved_tube,
    make_rock_shard,
    bind_mesh_to_bone,
    add_pose_action,
    export_glb,
)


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
    add_bone("pelvis", (0.0, 0.04, 1.04), (0.0, 0.0, 1.20), "root")
    add_bone("spine", (0.0, 0.0, 1.20), (0.0, -0.18, 1.70), "pelvis")
    add_bone("head", (0.0, -0.22, 1.72), (0.0, -0.34, 2.04), "spine")

    add_bone("arm_l", (-0.38, -0.12, 1.60), (-0.54, -0.24, 1.16), "spine")
    add_bone("forearm_l", (-0.54, -0.24, 1.16), (-0.48, -0.54, 0.78), "arm_l")

    add_bone("arm_r", (0.38, -0.12, 1.60), (0.54, -0.24, 1.16), "spine")
    add_bone("forearm_r", (0.54, -0.24, 1.16), (0.48, -0.54, 0.78), "arm_r")

    add_bone("thigh_l", (-0.18, 0.04, 1.00), (-0.22, -0.10, 0.52), "pelvis")
    add_bone("shin_l", (-0.22, -0.10, 0.52), (-0.20, 0.02, 0.05), "thigh_l")

    add_bone("thigh_r", (0.18, 0.04, 1.00), (0.22, -0.10, 0.52), "pelvis")
    add_bone("shin_r", (0.22, -0.10, 0.52), (0.20, 0.02, 0.05), "thigh_r")

    bpy.ops.object.mode_set(mode="OBJECT")
    return arm_obj


def build_husk() -> None:
    reset_scene()
    tex_dir = os.path.join(ROOT_DIR, "game", "assets", "textures")

    mat_bone = load_pbr_material(
        "HuskBone", tex_dir, stem="husk_carapace",
        base_color=(0.88, 0.87, 0.82, 1.0), metallic=0.04, roughness=0.76, uv_scale=2.2,
    )
    mat_rock = load_pbr_material(
        "HuskCarapaceRock", tex_dir, stem="stone_pillar",
        base_color=(0.68, 0.70, 0.68, 1.0), metallic=0.05, roughness=0.86, uv_scale=2.4,
    )
    mat_dark = load_pbr_material(
        "HuskHollow", tex_dir,
        base_color=(0.05, 0.07, 0.09, 1.0), metallic=0.0, roughness=0.95,
    )
    mat_cyan_glow = load_pbr_material(
        "HuskPhosphorCore", tex_dir,
        base_color=(0.45, 0.96, 1.0, 1.0), metallic=0.0, roughness=0.18,
        emission_color=(0.24, 0.92, 1.0, 1.0), emission_strength=6.8,
    )

    arm = build_armature()

    # --- PELVIS & VERTEBRAL SPINE ---
    pelvis = make_rock_shard("Pelvis", (0.42, 0.28, 0.24), subdiv=2, amp=0.035, mat=mat_bone, seed=1)
    add_part(pelvis, (0.0, 0.02, 1.06), (10, 0, 0), arm, "pelvis")

    # Inner glowing phosphor-cyan core & segmented spine
    core = make_lofted_profile("PhosphorCore", [
        (1.18, 0.11, 0.10, -0.04),
        (1.38, 0.15, 0.13, -0.10),
        (1.56, 0.14, 0.12, -0.15),
    ], segments=12, mat=mat_cyan_glow)
    add_part(core, arm_obj=arm, bone_name="spine")

    spine_col = make_curved_tube(
        "Vertebrae",
        [(0.0, 0.04, 1.12), (0.0, 0.02, 1.32), (0.0, -0.04, 1.52), (0.0, -0.14, 1.72)],
        [0.068, 0.062, 0.065, 0.055],
        segments=8,
        mat=mat_bone,
    )
    add_part(spine_col, arm_obj=arm, bone_name="spine")

    # ACTUAL 5 PAIRS OF CURVED C-SHAPED RIBS WRAPPING THE GLOWING CORE!
    for i in range(5):
        t = float(i) / 4.0
        rz = 1.24 + t * 0.34
        ry_back = 0.02 - t * 0.08
        w = 0.22 + math.sin(t * math.pi * 0.85 + 0.3) * 0.11
        y_front = ry_back - (0.24 + t * 0.05)
        for sgn in (-1.0, 1.0):
            rib = make_curved_tube(
                f"Rib_{i}_{sgn}",
                [
                    (0.0, ry_back, rz + 0.03),
                    (sgn * w * 0.72, ry_back - 0.04, rz + 0.02),
                    (sgn * w, (ry_back + y_front) * 0.5, rz - 0.01),
                    (sgn * w * 0.65, y_front, rz - 0.04),
                    (sgn * 0.05, y_front - 0.02, rz - 0.04),
                ],
                [0.024, 0.030, 0.028, 0.024, 0.018],
                segments=6,
                mat=mat_bone,
            )
            add_part(rib, arm_obj=arm, bone_name="spine")

    # Sternum & calcified dorsal stone spikes jutting from spine
    sternum = make_rock_shard("Sternum", (0.14, 0.10, 0.36), subdiv=2, amp=0.02, mat=mat_rock, seed=3)
    add_part(sternum, (0.0, -0.25, 1.44), (16, 0, 0), arm, "spine")

    for i, (sx, sy, sz, pitch, length) in enumerate([
        (0.0, 0.04, 1.66, -34, 0.38),
        (-0.20, 0.02, 1.64, -26, 0.32),
        (0.20, 0.02, 1.64, -26, 0.32),
        (0.0, 0.09, 1.44, -48, 0.34),
        (-0.14, 0.08, 1.38, -42, 0.24),
        (0.14, 0.08, 1.38, -42, 0.24),
    ]):
        sp = make_tapered_limb(f"DorsalSpike_{i}", length, 0.068, 0.012, segments=6, mat=mat_rock)
        add_part(sp, (sx, sy, sz), (pitch, 0, 0), arm, "spine")

    # --- ANATOMICAL SCULPTED SKULL WITH SOCKETS, CHEEKBONES & JAW ---
    cranium = make_lofted_profile("SkullCranium", [
        (1.74, 0.115, 0.13, -0.24),
        (1.84, 0.155, 0.175, -0.27),
        (1.94, 0.150, 0.170, -0.26),
        (2.01, 0.095, 0.115, -0.24),
    ], segments=16, mat=mat_bone, noise_amp=0.008, seed=9)
    add_part(cranium, arm_obj=arm, bone_name="head")

    # Cheekbones & brow ridge framing dark eye sockets
    brow = make_rock_shard("SkullBrow", (0.24, 0.12, 0.065), subdiv=1, amp=0.012, mat=mat_bone, seed=11)
    add_part(brow, (0.0, -0.39, 1.90), (8, 0, 0), arm, "head")

    for sgn, name in ((-1.0, "L"), (1.0, "R")):
        socket = make_sphere(f"EyeSocket_{name}", 0.048, (1.1, 0.7, 0.9), mat=mat_dark)
        add_part(socket, (sgn * 0.068, -0.415, 1.84), arm_obj=arm, bone_name="head")
        eye = make_sphere(f"EyeGlow_{name}", 0.028, (1.0, 0.9, 0.9), mat=mat_cyan_glow)
        add_part(eye, (sgn * 0.068, -0.435, 1.84), arm_obj=arm, bone_name="head")
        cheek = make_rock_shard(f"Cheek_{name}", (0.075, 0.09, 0.065), subdiv=1, amp=0.01, mat=mat_bone, seed=12 + int(sgn))
        add_part(cheek, (sgn * 0.095, -0.39, 1.79), arm_obj=arm, bone_name="head")

    jaw = make_curved_tube(
        "SkullJaw",
        [(-0.095, -0.32, 1.74), (-0.072, -0.41, 1.69), (0.0, -0.44, 1.68), (0.072, -0.41, 1.69), (0.095, -0.32, 1.74)],
        [0.032, 0.034, 0.038, 0.034, 0.032],
        segments=6,
        mat=mat_bone,
    )
    add_part(jaw, arm_obj=arm, bone_name="head")

    mouth_glow = make_sphere("ThroatGlow", 0.065, (1.1, 0.85, 0.72), mat=mat_cyan_glow)
    add_part(mouth_glow, (0.0, -0.38, 1.73), arm_obj=arm, bone_name="head")

    # --- JAGGED STONE CARAPACE SHOULDERS & CLAWED ARMS ---
    for side, sgn in (("l", -1.0), ("r", 1.0)):
        sh_plate = make_rock_shard(f"ShoulderCarapace_{side}", (0.34, 0.30, 0.26), subdiv=2, amp=0.045, mat=mat_rock, seed=20 + int(sgn))
        add_part(sh_plate, (sgn * 0.40, -0.10, 1.62), (12, sgn * 24, 0), arm, f"arm_{side}")

        sh_spike = make_tapered_limb(f"ShoulderSpike_{side}", 0.32, 0.062, 0.010, segments=6, mat=mat_rock)
        add_part(sh_spike, (sgn * 0.50, -0.06, 1.70), (-18, sgn * 40, 0), arm, f"arm_{side}")

        uarm = make_curved_tube(
            f"UpperArm_{side}",
            [(sgn * 0.38, -0.12, 1.58), (sgn * 0.48, -0.18, 1.38), (sgn * 0.54, -0.24, 1.16)],
            [0.092, 0.072, 0.082],
            segments=8,
            mat=mat_bone,
        )
        add_part(uarm, arm_obj=arm, bone_name=f"arm_{side}")

        # Cracked stone forearm gauntlet with glowing cyan mineral vein
        farm = make_curved_tube(
            f"Forearm_{side}",
            [(sgn * 0.54, -0.24, 1.16), (sgn * 0.53, -0.38, 0.96), (sgn * 0.48, -0.54, 0.78)],
            [0.088, 0.096, 0.072],
            segments=8,
            mat=mat_rock,
        )
        add_part(farm, arm_obj=arm, bone_name=f"forearm_{side}")

        vein = make_curved_tube(
            f"ArmVein_{side}",
            [(sgn * 0.56, -0.27, 1.12), (sgn * 0.56, -0.40, 0.96), (sgn * 0.51, -0.50, 0.84)],
            [0.018, 0.026, 0.015],
            segments=5,
            mat=mat_cyan_glow,
        )
        add_part(vein, arm_obj=arm, bone_name=f"forearm_{side}")

        # 4 articulated curved stone-bone claws per hand!
        for ci, off_x in enumerate((-0.075, -0.025, 0.025, 0.075)):
            bx = sgn * 0.48 + off_x
            claw = make_curved_tube(
                f"Claw_{side}_{ci}",
                [(bx, -0.54, 0.78), (bx + off_x * 0.3, -0.64, 0.68), (bx + off_x * 0.2, -0.62, 0.54)],
                [0.024, 0.018, 0.005],
                segments=5,
                mat=mat_bone,
            )
            add_part(claw, arm_obj=arm, bone_name=f"forearm_{side}")

    # --- SKELETAL ROCK-FUSED LEGS ---
    for side, sgn in (("l", -1.0), ("r", 1.0)):
        thigh = make_curved_tube(
            f"Thigh_{side}",
            [(sgn * 0.18, 0.04, 1.00), (sgn * 0.21, -0.03, 0.76), (sgn * 0.22, -0.10, 0.52)],
            [0.105, 0.088, 0.095],
            segments=8,
            mat=mat_bone,
        )
        add_part(thigh, arm_obj=arm, bone_name=f"thigh_{side}")

        knee_rock = make_rock_shard(f"KneePlate_{side}", (0.16, 0.16, 0.16), subdiv=1, amp=0.022, mat=mat_rock, seed=30 + int(sgn))
        add_part(knee_rock, (sgn * 0.22, -0.13, 0.52), arm_obj=arm, bone_name=f"shin_{side}")

        shin = make_curved_tube(
            f"Shin_{side}",
            [(sgn * 0.22, -0.10, 0.52), (sgn * 0.21, -0.03, 0.28), (sgn * 0.20, 0.02, 0.06)],
            [0.088, 0.074, 0.065],
            segments=8,
            mat=mat_bone,
        )
        add_part(shin, arm_obj=arm, bone_name=f"shin_{side}")

        for ti, tx in enumerate((-0.055, 0.0, 0.055)):
            toe = make_curved_tube(
                f"Toe_{side}_{ti}",
                [(sgn * 0.20 + tx, 0.00, 0.06), (sgn * 0.20 + tx * 1.1, -0.14, 0.04), (sgn * 0.20 + tx * 1.2, -0.24, 0.015)],
                [0.028, 0.022, 0.008],
                segments=5,
                mat=mat_rock,
            )
            add_part(toe, arm_obj=arm, bone_name=f"shin_{side}")

    # --- SKELETAL ANIMATIONS (24 FPS) ---
    add_pose_action(arm, "Idle", 36, {
        1:  {"spine": {"rot": (8, 0, 0)},  "arm_l": {"rot": (-6, 0, -8)},  "arm_r": {"rot": (-6, 0, 8)},  "head": {"rot": (4, -6, 0)}},
        18: {"spine": {"rot": (14, 0, 0)}, "arm_l": {"rot": (6, 0, -14)},  "arm_r": {"rot": (6, 0, 14)},  "head": {"rot": (-4, 8, 0)}},
        36: {"spine": {"rot": (8, 0, 0)},  "arm_l": {"rot": (-6, 0, -8)},  "arm_r": {"rot": (-6, 0, 8)},  "head": {"rot": (4, -6, 0)}},
    })

    add_pose_action(arm, "Walk", 24, {
        1:  {"pelvis": {"loc": (0, 0, -0.05)}, "spine": {"rot": (14, 0, -10)}, "thigh_l": {"rot": (-32, 0, 0)}, "shin_l": {"rot": (16, 0, 0)}, "thigh_r": {"rot": (28, 0, 0)},  "shin_r": {"rot": (22, 0, 0)}, "arm_l": {"rot": (24, 0, -10)},  "arm_r": {"rot": (-26, 0, 10)}},
        7:  {"pelvis": {"loc": (0, 0, 0.04)},  "spine": {"rot": (10, 0, 0)},   "thigh_l": {"rot": (0, 0, 0)},   "shin_l": {"rot": (8, 0, 0)},  "thigh_r": {"rot": (0, 0, 0)},   "shin_r": {"rot": (32, 0, 0)}},
        13: {"pelvis": {"loc": (0, 0, -0.05)}, "spine": {"rot": (14, 0, 10)},  "thigh_l": {"rot": (28, 0, 0)},  "shin_l": {"rot": (22, 0, 0)}, "thigh_r": {"rot": (-32, 0, 0)}, "shin_r": {"rot": (16, 0, 0)}, "arm_l": {"rot": (-26, 0, -10)}, "arm_r": {"rot": (24, 0, 10)}},
        19: {"pelvis": {"loc": (0, 0, 0.04)},  "spine": {"rot": (10, 0, 0)},   "thigh_l": {"rot": (0, 0, 0)},   "shin_l": {"rot": (32, 0, 0)}, "thigh_r": {"rot": (0, 0, 0)},   "shin_r": {"rot": (8, 0, 0)}},
        24: {"pelvis": {"loc": (0, 0, -0.05)}, "spine": {"rot": (14, 0, -10)}, "thigh_l": {"rot": (-32, 0, 0)}, "shin_l": {"rot": (16, 0, 0)}, "thigh_r": {"rot": (28, 0, 0)},  "shin_r": {"rot": (22, 0, 0)}, "arm_l": {"rot": (24, 0, -10)},  "arm_r": {"rot": (-26, 0, 10)}},
    })

    add_pose_action(arm, "Attack", 22, {
        1:  {"spine": {"rot": (8, 0, 0)},     "arm_l": {"rot": (0, 0, -8)},     "arm_r": {"rot": (0, 0, 8)}},
        9:  {"spine": {"rot": (-22, 0, -14)}, "head": {"rot": (-18, 0, 0)},    "arm_l": {"rot": (-122, 0, -28)}, "arm_r": {"rot": (-134, 0, 28)}, "forearm_l": {"rot": (-26, 0, 0)}, "forearm_r": {"rot": (-26, 0, 0)}},
        14: {"spine": {"rot": (44, 0, 22)},   "head": {"rot": (20, 0, 0)},     "arm_l": {"rot": (50, 0, 18)},    "arm_r": {"rot": (58, 0, -22)},  "forearm_l": {"rot": (24, 0, 0)},  "forearm_r": {"rot": (24, 0, 0)}},
        19: {"spine": {"rot": (22, 0, 10)},   "arm_l": {"rot": (16, 0, -4)},   "arm_r": {"rot": (18, 0, 4)}},
        22: {"spine": {"rot": (8, 0, 0)},     "head": {"rot": (0, 0, 0)},      "arm_l": {"rot": (0, 0, -8)},     "arm_r": {"rot": (0, 0, 8)},     "forearm_l": {"rot": (0, 0, 0)},   "forearm_r": {"rot": (0, 0, 0)}},
    })

    add_pose_action(arm, "Hit", 10, {
        1:  {"spine": {"rot": (8, 0, 0)}},
        4:  {"spine": {"rot": (-26, 0, -16)}, "head": {"rot": (-22, 0, 12)}, "arm_l": {"rot": (-38, 0, -26)}, "arm_r": {"rot": (-34, 0, 24)}},
        10: {"spine": {"rot": (8, 0, 0)},     "head": {"rot": (0, 0, 0)},    "arm_l": {"rot": (0, 0, -8)},    "arm_r": {"rot": (0, 0, 8)}},
    })

    add_pose_action(arm, "Death", 22, {
        1:  {"pelvis": {"loc": (0, 0, 0)},        "spine": {"rot": (8, 0, 0)}},
        10: {"pelvis": {"loc": (0, 0.16, -0.40)}, "spine": {"rot": (-32, 0, -18)}, "thigh_l": {"rot": (-52, 0, 0)}, "thigh_r": {"rot": (-44, 0, 0)}},
        22: {"pelvis": {"loc": (0, 0.42, -0.88)}, "spine": {"rot": (-86, -14, -20)}, "arm_l": {"rot": (-46, 0, -54)}, "arm_r": {"rot": (-52, 0, 48)}},
    })

    out_path = os.path.join(ROOT_DIR, "game", "assets", "models", "calcified_husk.glb")
    export_glb(out_path)


if __name__ == "__main__":
    build_husk()
