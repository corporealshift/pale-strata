#!/usr/bin/env python3
"""
Sculpts the Stratum II — Copper Root Modular 3D Biome Kit & Interactive Dungeon Props (Blender 5.3).
Exports: game/assets/models/stratum2_kit.glb

Contains:
  - CopperPipeArch        (monumental oxidized verdigris-copper aqueduct conduit arch with rivets)
  - SluiceWheel           (3.2m rusted bronze hydraulic sluice wheel mounted on dark basalt blocks)
  - PhosphorFungusCluster (tiered bioluminescent phosphor-emerald subterranean fungal colony)
  - CopperConduitPillar   (fluted verdigris-bronze pressure column with glowing emerald mineral veins)
  - BronzeValvePedestal   (ancient aqueduct valve wheel pedestal)
  - CopperGrateInlay      (sunken oxidized-bronze floor channel grate)
  - WallSconce            (wrought-iron & brass dungeon wall torch sconce)
  - VolatileCrystalNode   (unstable jagged magma-orange resonant crystal cluster that explodes!)

Run:
    blender --background --python tools/blender_3d/build_stratum2_kit.py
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
    make_curved_tube,
    make_lofted_profile,
    make_rock_shard,
    make_beveled_box,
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


def make_rod(name: str, p0, p1, r0: float, r1: float, segments: int, mat, flat: bool = False) -> bpy.types.Object:
    obj = make_curved_tube(name, [p0, p1], [r0, r1], segments=segments, mat=mat)
    if flat:
        for p in obj.data.polygons:
            p.use_smooth = False
    return obj


def build_stratum2_kit() -> None:
    reset_scene()
    tex_dir = os.path.join(ROOT_DIR, "game", "assets", "textures")

    mat_verdigris = load_pbr_material("S2Verdigris", tex_dir, stem="stone_pillar", base_color=(0.20, 0.48, 0.42, 1.0), metallic=0.68, roughness=0.46, uv_scale=1.2)
    mat_bronze = load_pbr_material("S2Bronze", tex_dir, base_color=(0.56, 0.36, 0.18, 1.0), metallic=0.82, roughness=0.40)
    mat_basalt = load_pbr_material("S2Basalt", tex_dir, stem="stone_pillar", base_color=(0.24, 0.28, 0.30, 1.0), metallic=0.06, roughness=0.86, uv_scale=1.0)
    mat_iron = load_pbr_material("S2Iron", tex_dir, base_color=(0.18, 0.20, 0.24, 1.0), metallic=0.86, roughness=0.42)
    mat_fungus_stem = load_pbr_material("S2FungusStem", tex_dir, base_color=(0.24, 0.38, 0.34, 1.0), metallic=0.0, roughness=0.80)
    mat_emerald_glow = load_pbr_material(
        "S2EmeraldGlow", tex_dir,
        base_color=(0.30, 0.98, 0.68, 1.0), metallic=0.05, roughness=0.22,
        emission_color=(0.22, 0.96, 0.62, 1.0), emission_strength=3.4,
    )
    mat_volatile_glow = load_pbr_material(
        "S2VolatileGlow", tex_dir,
        base_color=(1.0, 0.56, 0.18, 1.0), metallic=0.10, roughness=0.16,
        emission_color=(1.0, 0.42, 0.10, 1.0), emission_strength=4.2,
    )
    mat_torch_glow = load_pbr_material(
        "S2TorchGlow", tex_dir,
        base_color=(1.0, 0.80, 0.36, 1.0),
        emission_color=(1.0, 0.62, 0.18, 1.0), emission_strength=4.0,
    )

    # 1. CopperPipeArch — massive arched verdigris-copper conduit framing rooms!
    arch_pts = [
        (-2.2, 0.0, 0.0), (-2.1, 0.0, 2.2), (-1.4, 0.0, 3.6),
        (0.0, 0.0, 4.15), (1.4, 0.0, 3.6), (2.1, 0.0, 2.2), (2.2, 0.0, 0.0),
    ]
    parts = [
        make_curved_tube("CP_Pipe", arch_pts, [0.42, 0.38, 0.36, 0.36, 0.36, 0.38, 0.42], 12, mat_verdigris),
        make_beveled_box("CP_BaseL", (1.1, 1.1, 0.75), bevel=0.04, mat=mat_basalt, center_offset=(-2.2, 0.0, 0.37)),
        make_beveled_box("CP_BaseR", (1.1, 1.1, 0.75), bevel=0.04, mat=mat_basalt, center_offset=(2.2, 0.0, 0.37)),
        make_rod("CP_FlangeL", (-2.15, 0.0, 1.9), (-2.05, 0.0, 2.2), 0.48, 0.48, 12, mat_bronze),
        make_rod("CP_FlangeR", (2.15, 0.0, 1.9), (2.05, 0.0, 2.2), 0.48, 0.48, 12, mat_bronze),
        make_rod("CP_FlangeTop", (-0.18, 0.0, 4.15), (0.18, 0.0, 4.15), 0.46, 0.46, 12, mat_bronze),
        make_rod("CP_Moss1", (-1.4, -0.34, 3.5), (-1.2, -0.45, 3.85), 0.10, 0.02, 6, mat_emerald_glow, flat=True),
        make_rod("CP_Moss2", (1.3, -0.34, 3.4), (1.5, -0.42, 3.75), 0.09, 0.02, 6, mat_emerald_glow, flat=True),
    ]
    o = join_objects("CopperPipeArch", parts)
    o.location = Vector((0.0, 0.0, 0.0))

    # 2. SluiceWheel — ancient 3.2m spoked bronze aqueduct gate wheel in basalt piers!
    parts = [
        make_beveled_box("SW_PierL", (0.72, 1.15, 2.2), bevel=0.04, mat=mat_basalt, center_offset=(-0.95, 0.0, 1.10)),
        make_beveled_box("SW_PierR", (0.72, 1.15, 2.2), bevel=0.04, mat=mat_basalt, center_offset=(0.95, 0.0, 1.10)),
        make_rod("SW_Axle", (-1.15, 0.0, 1.85), (1.15, 0.0, 1.85), 0.14, 0.14, 10, mat_iron),
        make_curved_tube(
            "SW_Rim",
            [(0.0, 1.38 * math.cos(a), 1.85 + 1.38 * math.sin(a)) for a in [i * math.tau / 18.0 for i in range(19)]],
            [0.11] * 19, 8, mat_verdigris,
        ),
    ]
    for si in range(8):
        a = si * math.tau / 8.0
        parts.append(make_rod(f"SW_Spk{si}", (0.0, 0.0, 1.85), (0.0, 1.38 * math.cos(a), 1.85 + 1.38 * math.sin(a)), 0.055, 0.045, 6, mat_bronze))
        parts.append(make_beveled_box(
            f"SW_Pad{si}", (0.55, 0.24, 0.08), bevel=0.015, mat=mat_bronze,
            center_offset=(0.0, 1.44 * math.cos(a), 1.85 + 1.44 * math.sin(a)),
        ))
    o = join_objects("SluiceWheel", parts)
    o.location = Vector((7.0, 0.0, 0.0))

    # 3. PhosphorFungusCluster — bioluminescent glowing emerald shelf-mushrooms!
    parts = [
        make_rock_shard("PF_Rock", (1.25, 1.15, 0.55), subdiv=2, amp=0.06, mat=mat_basalt, seed=11),
    ]
    parts[0].location = Vector((0.0, 0.0, 0.22))
    caps = [
        (0.0, 0.0, 1.18, 0.58, 0.22),
        (0.45, -0.25, 0.82, 0.42, 0.16),
        (-0.42, -0.18, 0.68, 0.36, 0.14),
        (0.18, 0.40, 0.94, 0.34, 0.14),
        (-0.28, 0.32, 0.54, 0.28, 0.12),
    ]
    for ci, (cx, cy, cz, rad, h) in enumerate(caps):
        parts.append(make_curved_tube(f"PF_St{ci}", [(cx * 0.4, cy * 0.4, 0.15), (cx * 0.85, cy * 0.85, cz * 0.65), (cx, cy, cz)], [rad * 0.24, rad * 0.18, rad * 0.15], 7, mat_fungus_stem))
        cap = make_rock_shard(f"PF_Cap{ci}", (rad * 2.0, rad * 2.0, h * 2.0), subdiv=3, amp=0.02, mat=mat_emerald_glow, seed=20 + ci)
        cap.location = Vector((cx, cy, cz + h * 0.3))
        parts.append(cap)
    o = join_objects("PhosphorFungusCluster", parts)
    o.location = Vector((13.0, 0.0, 0.0))

    # 4. CopperConduitPillar — oxidized verdigris-copper industrial column with glowing emerald seams!
    parts = [
        make_beveled_box("CC_Base", (1.25, 1.25, 0.55), bevel=0.04, mat=mat_basalt, center_offset=(0, 0, 0.27)),
        make_rod("CC_Core", (0, 0, 0.50), (0, 0, 4.10), 0.44, 0.40, 12, mat_verdigris),
        make_rod("CC_Band1", (0, 0, 1.25), (0, 0, 1.48), 0.50, 0.50, 12, mat_bronze),
        make_rod("CC_Band2", (0, 0, 2.75), (0, 0, 2.98), 0.48, 0.48, 12, mat_bronze),
        make_rod("CC_Cap", (0, 0, 3.85), (0, 0, 4.25), 0.46, 0.58, 12, mat_bronze),
        make_rod("CC_Vein1", (0.42, 0.0, 0.65), (0.40, 0.0, 3.65), 0.045, 0.045, 6, mat_emerald_glow),
        make_rod("CC_Vein2", (-0.42, 0.0, 0.65), (-0.40, 0.0, 3.65), 0.045, 0.045, 6, mat_emerald_glow),
    ]
    o = join_objects("CopperConduitPillar", parts)
    o.location = Vector((18.0, 0.0, 0.0))

    # 5. BronzeValvePedestal — ancient pressure-control valve stand
    parts = [
        make_rod("BV_Base", (0, 0, 0), (0, 0, 1.15), 0.34, 0.24, 10, mat_verdigris),
        make_rod("BV_Flange", (0, 0, 0.45), (0, 0, 0.58), 0.36, 0.36, 10, mat_bronze),
        make_curved_tube(
            "BV_Wheel",
            [(0.44 * math.cos(a), 0.44 * math.sin(a), 1.25) for a in [i * math.tau / 14.0 for i in range(15)]],
            [0.048] * 15, 7, mat_bronze,
        ),
        make_rod("BV_Sp1", (-0.42, 0, 1.25), (0.42, 0, 1.25), 0.032, 0.032, 6, mat_bronze),
        make_rod("BV_Sp2", (0, -0.42, 1.25), (0, 0.42, 1.25), 0.032, 0.032, 6, mat_bronze),
        make_rod("BV_Gauge", (0, -0.24, 0.84), (0, -0.32, 0.84), 0.11, 0.10, 10, mat_emerald_glow),
    ]
    o = join_objects("BronzeValvePedestal", parts)
    o.location = Vector((23.0, 0.0, 0.0))

    # 6. CopperGrateInlay — sunken verdigris-bronze drain grate
    parts = [
        make_beveled_box("CG_RimN", (2.6, 0.24, 0.10), bevel=0.015, mat=mat_verdigris, center_offset=(0, -1.18, 0.04)),
        make_beveled_box("CG_RimS", (2.6, 0.24, 0.10), bevel=0.015, mat=mat_verdigris, center_offset=(0, 1.18, 0.04)),
        make_beveled_box("CG_RimE", (0.24, 2.6, 0.10), bevel=0.015, mat=mat_verdigris, center_offset=(1.18, 0, 0.04)),
        make_beveled_box("CG_RimW", (0.24, 2.6, 0.10), bevel=0.015, mat=mat_verdigris, center_offset=(-1.18, 0, 0.04)),
    ]
    for gi in range(-3, 4):
        parts.append(make_rod(f"CG_Bar{gi}", (gi * 0.30, -1.10, 0.04), (gi * 0.30, 1.10, 0.04), 0.036, 0.036, 6, mat_bronze))
    o = join_objects("CopperGrateInlay", parts)
    o.location = Vector((0.0, 6.0, 0.0))

    # 7. WallSconce — wrought-iron dungeon wall torch sconce (faces +Z inward!)
    parts = [
        make_beveled_box("SC_Plate", (0.28, 0.08, 0.56), bevel=0.015, mat=mat_iron, center_offset=(0, 0.04, 0.0)),
        make_curved_tube("SC_Arm", [(0, 0.06, -0.10), (0, 0.28, 0.04), (0, 0.34, 0.24)], [0.036, 0.030, 0.036], 6, mat_iron),
        make_rod("SC_Cup", (0, 0.34, 0.18), (0, 0.34, 0.34), 0.06, 0.14, 8, mat_bronze),
        make_rod("SC_Flame", (0, 0.34, 0.32), (0, 0.34, 0.62), 0.11, 0.015, 6, mat_torch_glow, flat=True),
    ]
    o = join_objects("WallSconce", parts)
    o.location = Vector((6.0, 6.0, 0.0))

    # 8. VolatileCrystalNode — unstable glowing fiery-orange crystal cluster (explodes when struck!)
    parts = [
        make_rock_shard("VC_Base", (1.05, 1.05, 0.45), subdiv=2, amp=0.05, mat=mat_basalt, seed=77),
        make_rod("VC_S1", (0.0, 0.0, 0.15), (0.04, -0.04, 1.55), 0.22, 0.025, 6, mat_volatile_glow, flat=True),
        make_rod("VC_S2", (0.14, 0.08, 0.15), (0.56, 0.26, 1.18), 0.16, 0.020, 6, mat_volatile_glow, flat=True),
        make_rod("VC_S3", (-0.16, 0.06, 0.15), (-0.54, 0.18, 1.06), 0.15, 0.020, 6, mat_volatile_glow, flat=True),
        make_rod("VC_S4", (0.04, -0.16, 0.15), (0.14, -0.52, 0.96), 0.14, 0.018, 6, mat_volatile_glow, flat=True),
    ]
    parts[0].location = Vector((0.0, 0.0, 0.20))
    o = join_objects("VolatileCrystalNode", parts)
    o.location = Vector((12.0, 6.0, 0.0))

    out_path = os.path.join(ROOT_DIR, "game", "assets", "models", "stratum2_kit.glb")
    export_glb(out_path)


if __name__ == "__main__":
    build_stratum2_kit()
