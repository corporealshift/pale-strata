#!/usr/bin/env python3
"""
Sculpts Stylized 3D Town/Camp NPCs & Frontier/Overworld Landmarks for Pale Strata (Blender 5.3).
Exports: game/assets/models/npc_kit.glb

Contains:
  - NPC_ArchivistOrin   (robed Guild archivist with hood, astrolabe staff & glowing cyan lantern)
  - NPC_SeraSmith       (smithy-enchanter in leather apron with raised forging hammer & goggles)
  - NPC_QuartermasterBram (frontier quartermaster in ochre coat, tricorne & supply pack)
  - NPC_MarenLead       (expedition captain in iron-mantled cloak & surveyor spear-rod)
  - NPC_TownGuard       (frontier gate sentry in iron helm with upright halberd)
  - VillageSignpost     (timber crossroads signpost with warm hanging iron lantern)
  - TimberFenceSpan     (rustic post-and-rail village garden fence)
  - GuildBannerPost     (tall Archivist banner mast with draped indigo & gold pennant)
  - RuinedWatchtower    (weathered 8.5m circular stone frontier watchtower for Overworld)
  - WayShrineAlcove     (carved limestone roadside shrine with glowing amber core)

Run:
    blender --background --python tools/blender_3d/build_npc_kit.py
"""

import math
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
    make_lofted_profile,
    make_curved_tube,
    make_draped_cloak,
    make_rock_shard,
    make_beveled_box,
    make_sphere,
    apply_box_uv,
    export_glb,
)


def join_objects(name: str, objs: list) -> bpy.types.Object:
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    res = bpy.context.active_object
    res.name = name
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return res


def make_rod(name: str, p0, p1, r0: float, r1: float, segments: int, mat) -> bpy.types.Object:
    return make_curved_tube(name, [p0, p1], [r0, r1], segments=segments, mat=mat)


def build_humanoid_base(prefix: str, robe_mat, skin_mat, belt_mat, boot_mat, is_robed: bool = False) -> list:
    """Sculpts a grounded 1.80m humanoid silhouette facing -Y (Godot +Z)."""
    parts = []
    if is_robed:
        # Flowing ankle-length archivist robe
        body = make_lofted_profile(
            f"{prefix}_Robe",
            [
                (0.02, 0.34, 0.28, 0.0),
                (0.45, 0.28, 0.23, 0.0),
                (0.95, 0.21, 0.17, 0.0),
                (1.36, 0.28, 0.20, 0.0),
                (1.48, 0.14, 0.12, 0.0),
            ],
            segments=14, mat=robe_mat,
        )
        parts.append(body)
    else:
        # Boots + trousers + tunic torso
        parts.append(make_rod(f"{prefix}_LegL", (0.12, 0.0, 0.0), (0.11, 0.0, 0.86), 0.095, 0.105, 10, boot_mat))
        parts.append(make_rod(f"{prefix}_LegR", (-0.12, 0.0, 0.0), (-0.11, 0.0, 0.86), 0.095, 0.105, 10, boot_mat))
        torso = make_lofted_profile(
            f"{prefix}_Torso",
            [
                (0.74, 0.24, 0.18, 0.0),
                (0.96, 0.20, 0.16, 0.0),
                (1.34, 0.28, 0.20, 0.0),
                (1.48, 0.14, 0.12, 0.0),
            ],
            segments=14, mat=robe_mat,
        )
        parts.append(torso)

    # Belt / waist sash
    parts.append(make_rod(f"{prefix}_Belt", (0, 0, 0.92), (0, 0, 1.00), 0.225, 0.22, 14, belt_mat))

    # Head & neck
    head = make_sphere(f"{prefix}_Head", 0.145, scale_xyz=(0.94, 1.02, 1.12), mat=skin_mat)
    head.location = Vector((0.0, -0.02, 1.62))
    parts.append(head)
    parts.append(make_rod(f"{prefix}_Neck", (0, 0, 1.44), (0, -0.01, 1.54), 0.085, 0.078, 10, skin_mat))
    return parts


def build_npc_kit() -> None:
    reset_scene()
    tex_dir = os.path.join(ROOT_DIR, "game", "assets", "textures")

    mat_indigo = load_pbr_material("NpcIndigo", tex_dir, base_color=(0.16, 0.23, 0.40, 1.0), metallic=0.04, roughness=0.88)
    mat_ochre = load_pbr_material("NpcOchre", tex_dir, base_color=(0.48, 0.34, 0.18, 1.0), metallic=0.04, roughness=0.86)
    mat_leather = load_pbr_material("NpcLeather", tex_dir, base_color=(0.28, 0.18, 0.12, 1.0), metallic=0.05, roughness=0.82)
    mat_slate = load_pbr_material("NpcSlate", tex_dir, base_color=(0.24, 0.28, 0.34, 1.0), metallic=0.25, roughness=0.68)
    mat_skin = load_pbr_material("NpcSkin", tex_dir, base_color=(0.74, 0.58, 0.46, 1.0), metallic=0.0, roughness=0.76)
    mat_iron = load_pbr_material("NpcIron", tex_dir, base_color=(0.28, 0.30, 0.35, 1.0), metallic=0.84, roughness=0.38)
    mat_brass = load_pbr_material("NpcBrass", tex_dir, base_color=(0.76, 0.58, 0.26, 1.0), metallic=0.84, roughness=0.32)
    mat_wood = load_pbr_material("NpcWood", tex_dir, base_color=(0.32, 0.22, 0.14, 1.0), metallic=0.0, roughness=0.88)
    mat_stone = load_pbr_material("NpcStone", tex_dir, stem="stone_pillar", base_color=(0.82, 0.78, 0.70, 1.0), metallic=0.04, roughness=0.88, uv_scale=0.55)
    mat_cyan = load_pbr_material("NpcCyan", tex_dir, base_color=(0.35, 0.94, 1.0, 1.0), emission_color=(0.24, 0.90, 1.0, 1.0), emission_strength=3.2)
    mat_amber = load_pbr_material("NpcAmber", tex_dir, base_color=(1.0, 0.80, 0.36, 1.0), emission_color=(1.0, 0.66, 0.20, 1.0), emission_strength=3.6)

    # =========================================================================
    # 1. NPC_ArchivistOrin — Hooded Guild Elder with glowing cyan staff
    # =========================================================================
    parts = build_humanoid_base("Orin", mat_indigo, mat_skin, mat_brass, mat_leather, is_robed=True)
    # Hood cowl + draped shoulder mantle
    hood = make_rock_shard("Orin_Hood", (0.36, 0.38, 0.36), subdiv=3, amp=0.012, mat=mat_indigo, seed=1)
    hood.location = Vector((0.0, 0.03, 1.66))
    parts.append(hood)
    cloak = make_draped_cloak("Orin_Cloak", 0.56, 0.76, 1.24, thickness=0.025, mat=mat_indigo)
    cloak.location = Vector((0.0, 0.12, 1.44))
    parts.append(cloak)
    # Arms + upright astrolabe lantern staff
    parts.append(make_curved_tube("Orin_ArmR", [(-0.26, 0.0, 1.34), (-0.34, -0.14, 1.10), (-0.30, -0.26, 1.06)], [0.075, 0.065, 0.055], 8, mat_indigo))
    parts.append(make_curved_tube("Orin_ArmL", [(0.26, 0.0, 1.34), (0.30, -0.10, 1.04), (0.18, -0.20, 0.98)], [0.075, 0.065, 0.055], 8, mat_indigo))
    parts.append(make_rod("Orin_Staff", (-0.32, -0.28, 0.0), (-0.32, -0.28, 2.02), 0.028, 0.032, 8, mat_wood))
    parts.append(make_curved_tube("Orin_StaffRing", [(-0.32 + 0.11 * math.cos(a), -0.28, 2.12 + 0.11 * math.sin(a)) for a in [i * math.tau / 12.0 for i in range(13)]], [0.018] * 13, 6, mat_brass))
    parts.append(make_rod("Orin_StaffGem", (-0.32, -0.28, 2.04), (-0.32, -0.28, 2.20), 0.055, 0.012, 6, mat_cyan))
    o = join_objects("NPC_ArchivistOrin", parts)
    o.location = Vector((0.0, 0.0, 0.0))

    # =========================================================================
    # 2. NPC_SeraSmith — Lithic Forge Enchanter with hammer & brass goggles
    # =========================================================================
    parts = build_humanoid_base("Sera", mat_slate, mat_skin, mat_leather, mat_leather, is_robed=False)
    apron = make_beveled_box("Sera_Apron", (0.40, 0.05, 0.78), bevel=0.015, mat=mat_leather, center_offset=(0.0, -0.19, 0.86))
    parts.append(apron)
    # Shoulder pads + goggles on forehead
    p_l = make_rock_shard("Sera_PL", (0.24, 0.26, 0.18), subdiv=2, amp=0.008, mat=mat_iron, seed=2)
    p_l.location = Vector((0.28, 0.0, 1.36))
    p_r = make_rock_shard("Sera_PR", (0.24, 0.26, 0.18), subdiv=2, amp=0.008, mat=mat_iron, seed=3)
    p_r.location = Vector((-0.28, 0.0, 1.36))
    parts.extend([p_l, p_r])
    parts.append(make_rod("Sera_GogL", (0.06, -0.13, 1.68), (0.06, -0.20, 1.68), 0.042, 0.038, 8, mat_brass))
    parts.append(make_rod("Sera_GogR", (-0.06, -0.13, 1.68), (-0.06, -0.20, 1.68), 0.042, 0.038, 8, mat_brass))
    parts.append(make_rod("Sera_LenL", (0.06, -0.19, 1.68), (0.06, -0.21, 1.68), 0.030, 0.028, 8, mat_amber))
    parts.append(make_rod("Sera_LenR", (-0.06, -0.19, 1.68), (-0.06, -0.21, 1.68), 0.030, 0.028, 8, mat_amber))
    # Arms + raised smithing hammer!
    parts.append(make_curved_tube("Sera_ArmR", [(-0.28, 0.0, 1.34), (-0.38, -0.12, 1.18), (-0.34, -0.28, 1.24)], [0.072, 0.062, 0.052], 8, mat_skin))
    parts.append(make_curved_tube("Sera_ArmL", [(0.28, 0.0, 1.34), (0.34, -0.16, 1.12), (0.22, -0.28, 1.06)], [0.072, 0.062, 0.052], 8, mat_skin))
    parts.append(make_rod("Sera_HamShaft", (-0.34, -0.28, 1.08), (-0.34, -0.44, 1.68), 0.024, 0.028, 8, mat_wood))
    parts.append(make_beveled_box("Sera_HamHead", (0.26, 0.14, 0.14), bevel=0.015, mat=mat_iron, center_offset=(-0.34, -0.44, 1.68)))
    o = join_objects("NPC_SeraSmith", parts)
    o.location = Vector((3.0, 0.0, 0.0))

    # =========================================================================
    # 3. NPC_QuartermasterBram — Frontier Merchant in ochre coat & tricorne
    # =========================================================================
    parts = build_humanoid_base("Bram", mat_ochre, mat_skin, mat_leather, mat_leather, is_robed=False)
    hat_c = make_rock_shard("Bram_Hat", (0.32, 0.34, 0.20), subdiv=3, amp=0.008, mat=mat_leather, seed=4)
    hat_c.location = Vector((0.0, -0.02, 1.76))
    parts.append(hat_c)
    parts.append(make_curved_tube("Bram_Brim", [(0.26 * math.cos(a), -0.02 + 0.28 * math.sin(a), 1.72) for a in [i * math.tau / 14.0 for i in range(15)]], [0.032] * 15, 6, mat_leather))
    parts.append(make_beveled_box("Bram_Pack", (0.38, 0.22, 0.44), bevel=0.02, mat=mat_leather, center_offset=(0.0, 0.24, 1.18)))
    parts.append(make_curved_tube("Bram_ArmL", [(0.28, 0.0, 1.34), (0.36, -0.10, 1.08), (0.20, -0.22, 1.04)], [0.075, 0.065, 0.055], 8, mat_ochre))
    parts.append(make_curved_tube("Bram_ArmR", [(-0.28, 0.0, 1.34), (-0.36, -0.10, 1.08), (-0.22, -0.22, 1.06)], [0.075, 0.065, 0.055], 8, mat_ochre))
    o = join_objects("NPC_QuartermasterBram", parts)
    o.location = Vector((6.0, 0.0, 0.0))

    # =========================================================================
    # 4. NPC_MarenLead — Expedition Lead Captain in iron-trimmed mantle
    # =========================================================================
    parts = build_humanoid_base("Maren", mat_slate, mat_skin, mat_brass, mat_iron, is_robed=False)
    cloak = make_draped_cloak("Maren_Cloak", 0.54, 0.68, 1.12, thickness=0.024, mat=mat_ochre)
    cloak.location = Vector((0.0, 0.12, 1.44))
    parts.append(cloak)
    hat = make_rock_shard("Maren_Hat", (0.30, 0.32, 0.20), subdiv=3, amp=0.008, mat=mat_slate, seed=5)
    hat.location = Vector((0.0, -0.02, 1.75))
    parts.append(hat)
    parts.append(make_curved_tube("Maren_ArmR", [(-0.26, 0.0, 1.34), (-0.34, -0.12, 1.12), (-0.30, -0.24, 1.10)], [0.072, 0.062, 0.052], 8, mat_slate))
    parts.append(make_curved_tube("Maren_ArmL", [(0.26, 0.0, 1.34), (0.32, -0.08, 1.06), (0.24, -0.18, 0.98)], [0.072, 0.062, 0.052], 8, mat_slate))
    parts.append(make_rod("Maren_Rod", (-0.32, -0.26, 0.0), (-0.32, -0.26, 1.98), 0.024, 0.026, 8, mat_iron))
    parts.append(make_rod("Maren_Tip", (-0.32, -0.26, 1.96), (-0.32, -0.26, 2.22), 0.048, 0.008, 6, mat_brass))
    o = join_objects("NPC_MarenLead", parts)
    o.location = Vector((9.0, 0.0, 0.0))

    # =========================================================================
    # 5. NPC_TownGuard — Gatehouse Sentry with kettle helm & upright halberd
    # =========================================================================
    parts = build_humanoid_base("Guard", mat_iron, mat_skin, mat_leather, mat_iron, is_robed=False)
    dome = make_rock_shard("Guard_Helm", (0.32, 0.34, 0.24), subdiv=3, amp=0.006, mat=mat_iron, seed=6)
    dome.location = Vector((0.0, -0.02, 1.72))
    parts.append(dome)
    parts.append(make_rod("Guard_Brim", (0, -0.02, 1.66), (0, -0.02, 1.70), 0.22, 0.20, 14, mat_iron))
    parts.append(make_curved_tube("Guard_ArmR", [(-0.28, 0.0, 1.34), (-0.36, -0.12, 1.12), (-0.34, -0.26, 1.14)], [0.076, 0.066, 0.056], 8, mat_iron))
    parts.append(make_curved_tube("Guard_ArmL", [(0.28, 0.0, 1.34), (0.34, -0.06, 1.04), (0.30, -0.10, 0.90)], [0.076, 0.066, 0.056], 8, mat_iron))
    parts.append(make_rod("Guard_Pole", (-0.36, -0.28, 0.0), (-0.36, -0.28, 2.38), 0.026, 0.028, 8, mat_wood))
    parts.append(make_beveled_box("Guard_Blade", (0.24, 0.04, 0.42), bevel=0.008, mat=mat_iron, center_offset=(-0.24, -0.28, 2.22)))
    o = join_objects("NPC_TownGuard", parts)
    o.location = Vector((12.0, 0.0, 0.0))

    # =========================================================================
    # 6. VILLAGE & OVERWORLD PROPS (Row 2, y = 5.0)
    # =========================================================================
    # VillageSignpost
    parts = [
        make_rod("Sign_Post", (0, 0, 0), (0, 0, 2.65), 0.095, 0.082, 8, mat_wood),
        make_beveled_box("Sign_B1", (1.15, 0.08, 0.24), bevel=0.012, mat=mat_wood, center_offset=(0.35, 0.0, 2.25)),
        make_beveled_box("Sign_B2", (1.05, 0.08, 0.24), bevel=0.012, mat=mat_wood, center_offset=(-0.32, 0.0, 1.88)),
        make_rod("Sign_Arm", (0, 0, 2.52), (0.58, 0, 2.52), 0.024, 0.020, 6, mat_iron),
        make_rod("Sign_Lantern", (0.54, 0, 2.18), (0.54, 0, 2.46), 0.095, 0.085, 8, mat_amber),
        make_rod("Sign_Cap", (0.54, 0, 2.45), (0.54, 0, 2.55), 0.13, 0.03, 8, mat_iron),
    ]
    o = join_objects("VillageSignpost", parts)
    o.location = Vector((0.0, 5.0, 0.0))

    # TimberFenceSpan (3.6m post-and-rail village fence)
    parts = [
        make_rod("F_P1", (-1.7, 0, 0), (-1.7, 0, 1.15), 0.085, 0.075, 7, mat_wood),
        make_rod("F_P2", (0.0, 0, 0), (0.0, 0, 1.18), 0.085, 0.075, 7, mat_wood),
        make_rod("F_P3", (1.7, 0, 0), (1.7, 0, 1.14), 0.085, 0.075, 7, mat_wood),
        make_rod("F_R1", (-1.8, 0, 0.88), (1.8, 0, 0.90), 0.055, 0.055, 6, mat_wood),
        make_rod("F_R2", (-1.8, 0, 0.44), (1.8, 0, 0.42), 0.052, 0.052, 6, mat_wood),
    ]
    o = join_objects("TimberFenceSpan", parts)
    o.location = Vector((5.0, 5.0, 0.0))

    # GuildBannerPost
    parts = [
        make_rod("GB_Pole", (0, 0, 0), (0, 0, 4.2), 0.065, 0.048, 8, mat_iron),
        make_rod("GB_Bar", (-0.55, 0, 3.85), (0.55, 0, 3.85), 0.036, 0.036, 6, mat_brass),
        make_rod("GB_Finial", (0, 0, 4.18), (0, 0, 4.55), 0.075, 0.012, 6, mat_brass),
    ]
    banner = make_draped_cloak("GB_Cloth", 0.92, 0.72, 2.05, thickness=0.022, mat=mat_indigo)
    banner.location = Vector((0.0, -0.05, 3.82))
    parts.append(banner)
    o = join_objects("GuildBannerPost", parts)
    o.location = Vector((10.0, 5.0, 0.0))

    # RuinedWatchtower (dramatic 8.5m Overworld stone landmark!)
    parts = [
        make_lofted_profile(
            "WT_Body",
            [
                (0.0, 2.65, 2.65, 0.0),
                (1.6, 2.35, 2.35, 0.0),
                (5.2, 2.15, 2.15, 0.0),
                (6.8, 2.28, 2.28, 0.0),
                (7.4, 2.32, 2.32, 0.0),
            ],
            segments=14, mat=mat_stone, uv_scale=0.35, noise_amp=0.06, seed=42,
        ),
        make_rod("WT_Beacon", (0, 0, 7.4), (0, 0, 8.2), 0.55, 0.35, 10, mat_amber),
    ]
    # Broken battlements around the rim
    for bi in range(8):
        if bi in (2, 5):
            continue
        ang = bi * math.tau / 8.0
        h = 1.15 if bi % 2 == 0 else 0.72
        parts.append(make_beveled_box(
            f"WT_M{bi}", (0.85, 0.55, h), bevel=0.04, mat=mat_stone,
            center_offset=(math.cos(ang) * 2.02, math.sin(ang) * 2.02, 7.4 + h * 0.5),
        ))
    o = join_objects("RuinedWatchtower", parts)
    o.location = Vector((0.0, 12.0, 0.0))

    # WayShrineAlcove (roadside Overworld pilgrim alcove)
    parts = [
        make_beveled_box("WS_Base", (1.9, 1.3, 0.55), bevel=0.04, mat=mat_stone, center_offset=(0, 0, 0.27)),
        make_beveled_box("WS_Back", (1.6, 0.42, 2.2), bevel=0.04, mat=mat_stone, center_offset=(0, 0.38, 1.55)),
        make_beveled_box("WS_PilL", (0.36, 0.42, 2.1), bevel=0.03, mat=mat_stone, center_offset=(0.68, -0.25, 1.50)),
        make_beveled_box("WS_PilR", (0.36, 0.42, 2.1), bevel=0.03, mat=mat_stone, center_offset=(-0.68, -0.25, 1.50)),
        make_beveled_box("WS_Roof", (2.15, 1.55, 0.38), bevel=0.05, mat=mat_stone, center_offset=(0, 0.05, 2.72)),
        make_rod("WS_Core", (0, -0.05, 0.65), (0, -0.05, 1.65), 0.16, 0.03, 6, mat_amber),
    ]
    o = join_objects("WayShrineAlcove", parts)
    o.location = Vector((8.0, 12.0, 0.0))

    out_path = os.path.join(ROOT_DIR, "game", "assets", "models", "npc_kit.glb")
    export_glb(out_path)


if __name__ == "__main__":
    build_npc_kit()
