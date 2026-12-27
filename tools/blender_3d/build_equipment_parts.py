#!/usr/bin/env python3
"""
Sculpts the Modular Procedural Equipment Parts Kit for Pale Strata (Blender 5.3).
Exports: game/assets/models/equipment_parts.glb

Every part is sculpted cleanly around its exact Rigify BoneAttachment3D origin with
neutral PBR materials (`PartPrimary`, `PartSecondary`, `PartGrip`, `PartGlow`) so
ProceduralGear3D can kitbash shafts, guards, blades, pommels, helm crests, pauldrons,
back-packs, and elemental affix runes with per-item strata metal/cloth palettes!

Orientation convention (matching build_equipment_kit.py & delver.glb):
  - Weapons (DEF-hand.R): grip at (0,0,0), shaft forward along -Y (Godot +Z), head along +/-X.
  - Helms (DEF-head): base at (0,0,0), top along +Z (Godot +Y), front along -Y (Godot +Z).
  - Chest/Pauldrons (DEF-spine.003): center (0,0,0), up +Z (Godot +Y), front -Y (Godot +Z).

Run:
    blender --background --python tools/blender_3d/build_equipment_parts.py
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
    make_curved_tube,
    make_rock_shard,
    make_draped_cloak,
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


def make_box(name: str, size_xyz, mat, loc=(0, 0, 0), rot=(0, 0, 0)) -> bpy.types.Object:
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    sx, sy, sz = size_xyz
    for v in bm.verts:
        v.co = Vector((v.co.x * sx, v.co.y * sy, v.co.z * sz))
    bm.to_mesh(mesh)
    bm.free()
    apply_box_uv(obj, 1.5)
    for p in obj.data.polygons:
        p.use_smooth = False
    if mat:
        obj.data.materials.append(mat)
    obj.location = Vector(loc)
    obj.rotation_euler = rot
    return obj


def make_rod(name: str, p0, p1, r0: float, r1: float, segments: int, mat, flat: bool = False) -> bpy.types.Object:
    obj = make_curved_tube(name, [p0, p1], [r0, r1], segments=segments, mat=mat)
    if flat:
        for p in obj.data.polygons:
            p.use_smooth = False
    return obj


def place_at(obj: bpy.types.Object, x: float, y: float) -> None:
    obj.location = Vector((x, y, 0.0))


def build_parts() -> None:
    reset_scene()
    tex_dir = os.path.join(ROOT_DIR, "game", "assets", "textures")

    # Four semantic material slots recognized by ProceduralGear3D for runtime palette re-skinning!
    mat_primary = load_pbr_material("PartPrimary", tex_dir, base_color=(0.68, 0.70, 0.74, 1.0), metallic=0.80, roughness=0.38)
    mat_secondary = load_pbr_material("PartSecondary", tex_dir, base_color=(0.76, 0.62, 0.36, 1.0), metallic=0.78, roughness=0.36)
    mat_grip = load_pbr_material("PartGrip", tex_dir, base_color=(0.34, 0.24, 0.16, 1.0), metallic=0.05, roughness=0.82)
    mat_glow = load_pbr_material(
        "PartGlow", tex_dir,
        base_color=(0.45, 0.94, 1.0, 1.0), metallic=0.10, roughness=0.14,
        emission_color=(0.30, 0.90, 1.0, 1.0), emission_strength=3.0,
    )

    # =========================================================================
    # ROW 0 (y=0): WEAPON SHAFTS (grip at 0,0,0 -> head anchor at y=-0.96)
    # =========================================================================
    # 1. WShaft_wrapped — sturdy timber shaft with leather wrap & grip rings
    parts = [
        make_rod("S1_Core", (0, 0.36, 0), (0, -0.98, 0), 0.028, 0.033, 8, mat_grip),
        make_rod("S1_Wrap", (0, 0.18, 0), (0, -0.22, 0), 0.036, 0.036, 8, mat_secondary),
        make_rod("S1_Band", (0, -0.58, 0), (0, -0.68, 0), 0.040, 0.040, 8, mat_secondary),
    ]
    place_at(join_objects("WShaft_wrapped", parts), 0.0, 0.0)

    # 2. WShaft_fluted — heavy forged metal ringed haft
    parts = [
        make_rod("S2_Core", (0, 0.40, 0), (0, -1.02, 0), 0.030, 0.038, 8, mat_primary),
        make_rod("S2_Grip", (0, 0.22, 0), (0, -0.24, 0), 0.040, 0.040, 8, mat_grip),
        make_rod("S2_R1", (0, -0.44, 0), (0, -0.52, 0), 0.048, 0.048, 8, mat_secondary),
        make_rod("S2_R2", (0, -0.74, 0), (0, -0.82, 0), 0.050, 0.050, 8, mat_secondary),
    ]
    place_at(join_objects("WShaft_fluted", parts), 2.0, 0.0)

    # 3. WShaft_bone — ancient curved carved-marrow haft with binding rings
    parts = [
        make_curved_tube("S3_Bone", [(0, 0.38, 0), (0.02, 0.0, 0.01), (-0.02, -0.50, -0.01), (0, -1.00, 0)], [0.034, 0.028, 0.032, 0.042], 8, mat_primary),
        make_rod("S3_Bind1", (0, 0.14, 0), (0, -0.18, 0), 0.036, 0.036, 8, mat_grip),
        make_rod("S3_Bind2", (0, -0.80, 0), (0, -0.92, 0), 0.048, 0.048, 8, mat_secondary),
    ]
    place_at(join_objects("WShaft_bone", parts), 4.0, 0.0)

    # 4. WShaft_polearm — long sleek polearm/stave shaft
    parts = [
        make_rod("S4_Core", (0, 0.54, 0), (0, -1.18, 0), 0.026, 0.034, 8, mat_primary),
        make_rod("S4_Grip", (0, 0.22, 0), (0, -0.34, 0), 0.035, 0.035, 8, mat_grip),
        make_rod("S4_Ferr1", (0, -0.72, 0), (0, -0.80, 0), 0.044, 0.044, 8, mat_secondary),
        make_rod("S4_Ferr2", (0, -1.08, 0), (0, -1.18, 0), 0.048, 0.046, 8, mat_secondary),
    ]
    place_at(join_objects("WShaft_polearm", parts), 6.0, 0.0)

    # =========================================================================
    # ROW 1 (y=2.5): WEAPON GUARDS & POMMELS (positioned at socket anchors)
    # =========================================================================
    parts = [
        make_box("G1_Col", (0.12, 0.14, 0.11), mat_secondary, loc=(0, -0.88, 0)),
        make_rod("G1_Ring", (0, -0.80, 0), (0, -0.96, 0), 0.056, 0.056, 8, mat_primary),
    ]
    place_at(join_objects("WGuard_collar", parts), 0.0, 2.5)

    parts = [
        make_curved_tube("G2_WingL", [(0.02, -0.82, 0), (0.14, -0.88, 0), (0.24, -0.80, 0)], [0.034, 0.024, 0.008], 6, mat_secondary),
        make_curved_tube("G2_WingR", [(-0.02, -0.82, 0), (-0.14, -0.88, 0), (-0.24, -0.80, 0)], [0.034, 0.024, 0.008], 6, mat_secondary),
        make_rod("G2_Core", (0, -0.78, 0), (0, -0.92, 0), 0.052, 0.052, 8, mat_primary),
    ]
    place_at(join_objects("WGuard_wings", parts), 2.0, 2.5)

    parts = [
        make_rod("G3_R1", (0, -0.74, 0), (0, -0.79, 0), 0.068, 0.068, 10, mat_secondary),
        make_rod("G3_R2", (0, -0.83, 0), (0, -0.88, 0), 0.078, 0.078, 10, mat_secondary),
        make_rod("G3_R3", (0, -0.92, 0), (0, -0.97, 0), 0.064, 0.064, 10, mat_secondary),
    ]
    place_at(join_objects("WGuard_rings", parts), 4.0, 2.5)

    parts = [
        make_rod("G4_Band", (0, -0.82, 0), (0, -0.94, 0), 0.060, 0.056, 8, mat_primary),
        make_rod("G4_Sp1", (0.04, -0.88, 0), (0.18, -0.94, 0), 0.024, 0.006, 5, mat_secondary, flat=True),
        make_rod("G4_Sp2", (-0.04, -0.88, 0), (-0.18, -0.94, 0), 0.024, 0.006, 5, mat_secondary, flat=True),
        make_rod("G4_Sp3", (0, -0.88, 0.04), (0, -0.94, 0.16), 0.022, 0.006, 5, mat_secondary, flat=True),
        make_rod("G4_Sp4", (0, -0.88, -0.04), (0, -0.94, -0.16), 0.022, 0.006, 5, mat_secondary, flat=True),
    ]
    place_at(join_objects("WGuard_spiked", parts), 6.0, 2.5)

    # Pommels (at butt end y = +0.38..+0.56)
    parts = [make_rock_shard("P1_Orb", (0.11, 0.11, 0.11), subdiv=2, amp=0.004, mat=mat_secondary, seed=1)]
    parts[0].location = Vector((0, 0.42, 0))
    place_at(join_objects("WPommel_orb", parts), 8.0, 2.5)

    parts = [make_rod("P2_Spk", (0, 0.36, 0), (0, 0.58, 0), 0.046, 0.008, 6, mat_secondary, flat=True)]
    place_at(join_objects("WPommel_spike", parts), 10.0, 2.5)

    parts = [
        make_curved_tube(
            "P3_Ring",
            [(0.06 * math.cos(a), 0.46 + 0.06 * math.sin(a), 0.0) for a in [i * math.tau / 10.0 for i in range(11)]],
            [0.016] * 11, 6, mat_secondary,
        )
    ]
    place_at(join_objects("WPommel_ring", parts), 12.0, 2.5)

    parts = [
        make_rod("P4_Cap", (0, 0.36, 0), (0, 0.44, 0), 0.044, 0.052, 6, mat_secondary),
        make_rod("P4_Gem", (0, 0.42, 0), (0, 0.58, 0), 0.048, 0.006, 6, mat_glow, flat=True),
    ]
    place_at(join_objects("WPommel_crystal", parts), 14.0, 2.5)

    # =========================================================================
    # ROW 2 (y=5.5): WEAPON HEADS / BLADES (10 distinct forged silhouettes!)
    # =========================================================================
    # 1. WHead_pick_curved
    parts = [
        make_curved_tube("H1_Pick", [(0.04, -0.94, 0), (0.26, -0.90, 0), (0.48, -0.78, 0)], [0.050, 0.032, 0.008], 6, mat_primary),
        make_box("H1_Adze", (0.28, 0.07, 0.14), mat_secondary, loc=(-0.18, -0.94, 0), rot=(0, 0, math.radians(-12))),
        make_rod("H1_Tip", (0, -0.98, 0), (0, -1.16, 0), 0.038, 0.008, 6, mat_primary, flat=True),
    ]
    place_at(join_objects("WHead_pick_curved", parts), 0.0, 5.5)

    # 2. WHead_pick_double (twin curved war-pick fangs!)
    parts = [
        make_curved_tube("H2_L", [(0.04, -0.94, 0), (0.25, -0.96, 0), (0.46, -0.82, 0)], [0.048, 0.030, 0.007], 6, mat_primary),
        make_curved_tube("H2_R", [(-0.04, -0.94, 0), (-0.25, -0.96, 0), (-0.46, -0.82, 0)], [0.048, 0.030, 0.007], 6, mat_primary),
        make_rod("H2_Crown", (0, -0.98, 0), (0, -1.24, 0), 0.048, 0.008, 6, mat_secondary, flat=True),
    ]
    place_at(join_objects("WHead_pick_double", parts), 2.5, 5.5)

    # 3. WHead_axe_bearded (single sweeping heavy bearded blade + counter spike)
    parts = [
        make_box("H3_Blade", (0.34, 0.44, 0.038), mat_primary, loc=(0.20, -0.98, 0), rot=(0, 0, math.radians(-6))),
        make_box("H3_Edge", (0.12, 0.52, 0.022), mat_secondary, loc=(0.34, -0.96, 0), rot=(0, 0, math.radians(-6))),
        make_curved_tube("H3_Back", [(-0.04, -0.96, 0), (-0.20, -0.94, 0), (-0.34, -0.84, 0)], [0.040, 0.024, 0.007], 6, mat_secondary),
        make_rod("H3_Top", (0, -1.14, 0), (0, -1.34, 0), 0.044, 0.008, 6, mat_primary, flat=True),
    ]
    place_at(join_objects("WHead_axe_bearded", parts), 5.0, 5.5)

    # 4. WHead_axe_twin (broad double-bitted battleaxe!)
    parts = [
        make_box("H4_PL", (0.32, 0.36, 0.038), mat_primary, loc=(0.19, -0.98, 0)),
        make_box("H4_PR", (0.32, 0.36, 0.038), mat_primary, loc=(-0.19, -0.98, 0)),
        make_box("H4_BL", (0.14, 0.46, 0.024), mat_secondary, loc=(0.31, -0.98, 0)),
        make_box("H4_BR", (0.14, 0.46, 0.024), mat_secondary, loc=(-0.31, -0.98, 0)),
        make_rod("H4_Spk", (0, -1.14, 0), (0, -1.38, 0), 0.048, 0.008, 6, mat_primary, flat=True),
    ]
    place_at(join_objects("WHead_axe_twin", parts), 7.5, 5.5)

    # 5. WHead_maul_flanged (heavy 6-flanged war-mace / breach maul!)
    parts = [
        make_rod("H5_Core", (0, -0.86, 0), (0, -1.26, 0), 0.11, 0.13, 10, mat_primary),
        make_rod("H5_Cap", (0, -1.26, 0), (0, -1.42, 0), 0.10, 0.012, 8, mat_secondary, flat=True),
    ]
    for fi in range(6):
        ang = fi * math.tau / 6.0
        parts.append(make_box(f"H5_Fl{fi}", (0.24, 0.36, 0.038), mat_secondary, loc=(math.cos(ang) * 0.13, -1.06, math.sin(ang) * 0.13), rot=(0, -ang, 0)))
    place_at(join_objects("WHead_maul_flanged", parts), 10.0, 5.5)

    # 6. WHead_maul_monolith (colossal banded rectangular warhammer block)
    parts = [
        make_box("H6_Block", (0.60, 0.36, 0.32), mat_primary, loc=(0, -1.02, 0)),
        make_box("H6_FaceL", (0.09, 0.40, 0.36), mat_secondary, loc=(0.31, -1.02, 0)),
        make_box("H6_FaceR", (0.09, 0.40, 0.36), mat_secondary, loc=(-0.31, -1.02, 0)),
        make_box("H6_Band", (0.64, 0.12, 0.35), mat_secondary, loc=(0, -1.02, 0)),
        make_rod("H6_Tip", (0, -1.20, 0), (0, -1.40, 0), 0.072, 0.012, 6, mat_primary, flat=True),
    ]
    place_at(join_objects("WHead_maul_monolith", parts), 12.5, 5.5)

    # 7. WHead_maul_spiked (studded brutalist sledge-maul with twin face spikes!)
    parts = [
        make_box("H7_Block", (0.50, 0.32, 0.28), mat_primary, loc=(0, -1.02, 0)),
        make_rod("H7_SpL", (0.25, -1.02, 0), (0.44, -1.02, 0), 0.075, 0.010, 6, mat_secondary, flat=True),
        make_rod("H7_SpR", (-0.25, -1.02, 0), (-0.44, -1.02, 0), 0.075, 0.010, 6, mat_secondary, flat=True),
        make_rod("H7_Top", (0, -1.16, 0), (0, -1.36, 0), 0.060, 0.010, 6, mat_secondary, flat=True),
    ]
    place_at(join_objects("WHead_maul_spiked", parts), 15.0, 5.5)

    # 8. WHead_glaive_crescent (long sweeping forged glaive blade)
    parts = [
        make_box("H8_B1", (0.22, 0.46, 0.032), mat_primary, loc=(0.11, -1.38, 0), rot=(0, 0, math.radians(8))),
        make_box("H8_B2", (0.16, 0.32, 0.026), mat_primary, loc=(0.08, -1.66, 0), rot=(0, 0, math.radians(-18))),
        make_curved_tube("H8_Spine", [(0.02, -1.14, 0), (0.04, -1.42, 0), (0.04, -1.86, 0)], [0.038, 0.028, 0.008], 6, mat_secondary),
        make_curved_tube("H8_Hook", [(-0.02, -1.24, 0), (-0.20, -1.28, 0), (-0.32, -1.18, 0)], [0.036, 0.024, 0.008], 6, mat_secondary),
    ]
    place_at(join_objects("WHead_glaive_crescent", parts), 17.5, 5.5)

    # 9. WHead_glaive_serrated (broad halberd with axe-face + long spear pike!)
    parts = [
        make_box("H9_Axe", (0.30, 0.38, 0.032), mat_primary, loc=(0.17, -1.32, 0)),
        make_rod("H9_Pike", (0, -1.18, 0), (0, -1.90, 0), 0.056, 0.008, 4, mat_primary, flat=True),
        make_curved_tube("H9_Beak", [(-0.02, -1.28, 0), (-0.24, -1.34, 0), (-0.36, -1.24, 0)], [0.040, 0.024, 0.008], 6, mat_secondary),
    ]
    place_at(join_objects("WHead_glaive_serrated", parts), 20.0, 5.5)

    # 10. WHead_stave_fork (harmonic twin-prong resonator cradling glowing prism!)
    parts = [
        make_curved_tube("H10_PL", [(0.02, -1.14, 0), (0.18, -1.26, 0), (0.20, -1.54, 0), (0.12, -1.76, 0)], [0.030, 0.026, 0.020, 0.010], 6, mat_secondary),
        make_curved_tube("H10_PR", [(-0.02, -1.14, 0), (-0.18, -1.26, 0), (-0.20, -1.54, 0), (-0.12, -1.76, 0)], [0.030, 0.026, 0.020, 0.010], 6, mat_secondary),
        make_rod("H10_CTop", (0, -1.46, 0), (0, -1.74, 0), 0.10, 0.012, 6, mat_glow, flat=True),
        make_rod("H10_CBot", (0, -1.46, 0), (0, -1.22, 0), 0.10, 0.014, 6, mat_glow, flat=True),
    ]
    place_at(join_objects("WHead_stave_fork", parts), 22.5, 5.5)

    # =========================================================================
    # ROW 3 (y=8.5): AFFIX-REACTIVE GLOWING WEAPON ACCENTS (WMod_*)
    # =========================================================================
    parts = [
        make_box("M1_Core", (0.18, 0.22, 0.14), mat_glow, loc=(0, -1.04, 0)),
        make_rod("M1_Sp1", (0.06, -1.06, 0), (0.24, -1.26, 0), 0.034, 0.006, 5, mat_glow, flat=True),
        make_rod("M1_Sp2", (-0.06, -1.06, 0), (-0.24, -1.26, 0), 0.034, 0.006, 5, mat_glow, flat=True),
    ]
    place_at(join_objects("WMod_magma_crest", parts), 0.0, 8.5)

    parts = [
        make_rod("M2_C1", (0, -1.08, 0), (0, -1.44, 0), 0.072, 0.008, 6, mat_glow, flat=True),
        make_rod("M2_C2", (0.12, -1.02, 0), (0.26, -1.26, 0.04), 0.042, 0.006, 6, mat_glow, flat=True),
        make_rod("M2_C3", (-0.12, -1.02, 0), (-0.26, -1.26, -0.04), 0.042, 0.006, 6, mat_glow, flat=True),
    ]
    place_at(join_objects("WMod_crystal_prism", parts), 2.5, 8.5)

    parts = [
        make_curved_tube("M3_F1", [(0.16, -0.84, 0), (0.36, -1.00, 0), (0.22, -1.24, 0)], [0.018, 0.022, 0.012], 5, mat_glow),
        make_curved_tube("M3_F2", [(-0.16, -0.84, 0), (-0.36, -1.00, 0), (-0.22, -1.24, 0)], [0.018, 0.022, 0.012], 5, mat_glow),
    ]
    place_at(join_objects("WMod_rune_fangs", parts), 5.0, 8.5)

    parts = [
        make_curved_tube(
            "M4_Halo",
            [(0.24 * math.cos(a), -1.06 + 0.24 * math.sin(a), 0.0) for a in [i * math.tau / 14.0 for i in range(15)]],
            [0.018] * 15, 6, mat_glow,
        ),
        make_rod("M4_Gem", (0, -1.00, 0), (0, -1.16, 0), 0.070, 0.070, 6, mat_glow, flat=True),
    ]
    place_at(join_objects("WMod_relic_halo", parts), 7.5, 8.5)

    # =========================================================================
    # ROW 4 (y=11.5): PROCEDURAL HELM ADD-ONS (HAdd_* on DEF-head!)
    # =========================================================================
    parts = [
        make_curved_tube("HA1_L", [(0.13, 0.0, 0.24), (0.24, -0.04, 0.34), (0.28, -0.10, 0.48)], [0.042, 0.028, 0.008], 7, mat_secondary),
        make_curved_tube("HA1_R", [(-0.13, 0.0, 0.24), (-0.24, -0.04, 0.34), (-0.28, -0.10, 0.48)], [0.042, 0.028, 0.008], 7, mat_secondary),
    ]
    place_at(join_objects("HAdd_horns_curved", parts), 0.0, 11.5)

    parts = [
        make_curved_tube("HA2_Crest", [(0, -0.14, 0.28), (0, -0.02, 0.40), (0, 0.14, 0.38), (0, 0.24, 0.22)], [0.024, 0.042, 0.046, 0.020], 6, mat_secondary),
        make_curved_tube("HA2_Glow", [(0, -0.12, 0.32), (0, 0.0, 0.44), (0, 0.16, 0.42)], [0.012, 0.016, 0.010], 5, mat_glow),
    ]
    place_at(join_objects("HAdd_crest_plume", parts), 2.5, 11.5)

    parts = [
        make_rod("HA3_C", (0, -0.15, 0.24), (0, -0.16, 0.44), 0.032, 0.006, 6, mat_secondary, flat=True),
        make_rod("HA3_L", (0.12, -0.10, 0.24), (0.18, -0.12, 0.40), 0.028, 0.006, 6, mat_secondary, flat=True),
        make_rod("HA3_R", (-0.12, -0.10, 0.24), (-0.18, -0.12, 0.40), 0.028, 0.006, 6, mat_secondary, flat=True),
    ]
    place_at(join_objects("HAdd_crown_spires", parts), 5.0, 11.5)

    parts = [
        make_rod("HA4_GL", (0.068, -0.15, 0.21), (0.068, -0.22, 0.21), 0.046, 0.042, 10, mat_secondary),
        make_rod("HA4_GR", (-0.068, -0.15, 0.21), (-0.068, -0.22, 0.21), 0.046, 0.042, 10, mat_secondary),
        make_rod("HA4_LL", (0.068, -0.21, 0.21), (0.068, -0.23, 0.21), 0.034, 0.032, 10, mat_glow),
        make_rod("HA4_LR", (-0.068, -0.21, 0.21), (-0.068, -0.23, 0.21), 0.034, 0.032, 10, mat_glow),
    ]
    place_at(join_objects("HAdd_goggles", parts), 7.5, 11.5)

    parts = [
        make_rod("HA5_C1", (0, -0.14, 0.24), (0, -0.16, 0.46), 0.036, 0.006, 6, mat_glow, flat=True),
        make_rod("HA5_C2", (0.10, -0.10, 0.23), (0.18, -0.12, 0.38), 0.026, 0.006, 6, mat_glow, flat=True),
        make_rod("HA5_C3", (-0.10, -0.10, 0.23), (-0.18, -0.12, 0.38), 0.026, 0.006, 6, mat_glow, flat=True),
    ]
    place_at(join_objects("HAdd_crystal_tiara", parts), 10.0, 11.5)

    parts = [
        make_curved_tube(
            "HA6_Halo",
            [(0.22 * math.cos(a), 0.08, 0.28 + 0.22 * math.sin(a)) for a in [i * math.tau / 14.0 for i in range(15)]],
            [0.018] * 15, 6, mat_secondary,
        ),
        make_rod("HA6_Top", (0, 0.08, 0.48), (0, 0.08, 0.58), 0.026, 0.006, 6, mat_glow, flat=True),
    ]
    place_at(join_objects("HAdd_halo_rivets", parts), 12.5, 11.5)

    # =========================================================================
    # ROW 5 (y=14.5): PROCEDURAL CHEST PAULDRONS, BACK GEAR & CORES (DEF-spine.003)
    # =========================================================================
    # Pauldrons (layered over shoulders)
    parts = [
        make_rock_shard("CP1_L", (0.34, 0.36, 0.26), subdiv=3, amp=0.010, mat=mat_primary, seed=101),
        make_rock_shard("CP1_R", (0.34, 0.36, 0.26), subdiv=3, amp=0.010, mat=mat_primary, seed=102),
        make_curved_tube("CP1_TL", [(0.20, -0.14, 0.14), (0.34, 0.0, 0.16), (0.20, 0.14, 0.14)], [0.024, 0.028, 0.024], 6, mat_secondary),
        make_curved_tube("CP1_TR", [(-0.20, -0.14, 0.14), (-0.34, 0.0, 0.16), (-0.20, 0.14, 0.14)], [0.024, 0.028, 0.024], 6, mat_secondary),
    ]
    parts[0].location = Vector((0.30, 0.02, 0.20)); parts[0].rotation_euler = (0, math.radians(24), 0)
    parts[1].location = Vector((-0.30, 0.02, 0.20)); parts[1].rotation_euler = (0, math.radians(-24), 0)
    place_at(join_objects("CPauld_domed", parts), 0.0, 14.5)

    parts = [
        make_rock_shard("CP2_L", (0.32, 0.34, 0.24), subdiv=3, amp=0.018, mat=mat_primary, seed=103),
        make_rock_shard("CP2_R", (0.32, 0.34, 0.24), subdiv=3, amp=0.018, mat=mat_primary, seed=104),
        make_rod("CP2_SL1", (0.32, 0.02, 0.24), (0.48, 0.02, 0.44), 0.044, 0.008, 6, mat_secondary, flat=True),
        make_rod("CP2_SR1", (-0.32, 0.02, 0.24), (-0.48, 0.02, 0.44), 0.044, 0.008, 6, mat_secondary, flat=True),
        make_rod("CP2_SL2", (0.28, -0.06, 0.26), (0.38, -0.10, 0.42), 0.032, 0.006, 6, mat_glow, flat=True),
        make_rod("CP2_SR2", (-0.28, -0.06, 0.26), (-0.38, -0.10, 0.42), 0.032, 0.006, 6, mat_glow, flat=True),
    ]
    parts[0].location = Vector((0.30, 0.02, 0.20)); parts[0].rotation_euler = (0, math.radians(24), 0)
    parts[1].location = Vector((-0.30, 0.02, 0.20)); parts[1].rotation_euler = (0, math.radians(-24), 0)
    place_at(join_objects("CPauld_spiked", parts), 3.0, 14.5)

    parts = [
        make_curved_tube("CP3_TL", [(0.26, 0.0, 0.22), (0.42, -0.08, 0.34), (0.46, -0.18, 0.48)], [0.046, 0.028, 0.007], 6, mat_secondary),
        make_curved_tube("CP3_TR", [(-0.26, 0.0, 0.22), (-0.42, -0.08, 0.34), (-0.46, -0.18, 0.48)], [0.046, 0.028, 0.007], 6, mat_secondary),
    ]
    place_at(join_objects("CPauld_tusked", parts), 6.0, 14.5)

    parts = [
        make_rod("CP4_CL1", (0.28, 0.04, 0.22), (0.44, 0.06, 0.46), 0.048, 0.008, 6, mat_glow, flat=True),
        make_rod("CP4_CL2", (0.22, 0.08, 0.24), (0.32, 0.12, 0.42), 0.034, 0.006, 6, mat_glow, flat=True),
        make_rod("CP4_CR1", (-0.28, 0.04, 0.22), (-0.44, 0.06, 0.46), 0.048, 0.008, 6, mat_glow, flat=True),
        make_rod("CP4_CR2", (-0.22, 0.08, 0.24), (-0.32, 0.12, 0.42), 0.034, 0.006, 6, mat_glow, flat=True),
    ]
    place_at(join_objects("CPauld_crystals", parts), 9.0, 14.5)

    # Back attachments (dramatic rear silhouettes visible from isometric camera!)
    parts = [
        make_rod("CB1_TL", (0.12, 0.24, -0.08), (0.12, 0.24, 0.28), 0.086, 0.082, 10, mat_secondary),
        make_rod("CB1_TR", (-0.12, 0.24, -0.08), (-0.12, 0.24, 0.28), 0.086, 0.082, 10, mat_secondary),
        make_rod("CB1_Pipe", (-0.12, 0.24, 0.24), (0.12, 0.24, 0.24), 0.026, 0.026, 8, mat_primary),
    ]
    place_at(join_objects("CBack_twin_tanks", parts), 12.0, 14.5)

    parts = [
        make_box("CB2_Pack", (0.30, 0.16, 0.34), mat_grip, loc=(0, 0.22, 0.06)),
        make_rod("CB2_C1", (0.06, 0.24, 0.18), (0.14, 0.30, 0.46), 0.048, 0.008, 6, mat_glow, flat=True),
        make_rod("CB2_C2", (-0.07, 0.24, 0.18), (-0.16, 0.29, 0.40), 0.040, 0.008, 6, mat_glow, flat=True),
    ]
    place_at(join_objects("CBack_crystal_rack", parts), 15.0, 14.5)

    cloak = make_draped_cloak("CB3_Mantle", 0.56, 0.72, 0.88, thickness=0.024, mat=mat_primary)
    cloak.location = Vector((0, 0.14, 0.22))
    place_at(join_objects("CBack_draped_mantle", [cloak]), 18.0, 14.5)

    parts = [
        make_box("CB4_Pack", (0.34, 0.18, 0.32), mat_grip, loc=(0, 0.22, 0.06)),
        make_rod("CB4_Roll", (-0.20, 0.24, 0.24), (0.20, 0.24, 0.24), 0.062, 0.062, 10, mat_secondary),
        make_rod("CB4_Lantern", (0.18, 0.28, -0.02), (0.18, 0.28, 0.10), 0.048, 0.044, 8, mat_glow),
    ]
    place_at(join_objects("CBack_lantern_pack", parts), 21.0, 14.5)

    # Chest Core Sigils (glowing front chest ornament!)
    parts = [make_rod("CC1_Gem", (0, -0.20, 0.02), (0, -0.22, 0.18), 0.072, 0.012, 6, mat_glow, flat=True)]
    place_at(join_objects("CCore_crystal", parts), 24.0, 14.5)

    parts = [
        make_rod("CC2_Rim", (0, -0.19, 0.08), (0, -0.23, 0.08), 0.076, 0.072, 12, mat_secondary),
        make_rod("CC2_Face", (0, -0.22, 0.08), (0, -0.245, 0.08), 0.052, 0.048, 12, mat_glow),
    ]
    place_at(join_objects("CCore_gauge", parts), 26.5, 14.5)

    out_path = os.path.join(ROOT_DIR, "game", "assets", "models", "equipment_parts.glb")
    export_glb(out_path)


if __name__ == "__main__":
    build_parts()
