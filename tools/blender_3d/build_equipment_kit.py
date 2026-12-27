#!/usr/bin/env python3
"""
Sculpts distinct 3D Weapon & Armor visual models for The Delver (Blender 5.3).
Exports: game/assets/models/equipment_kit.glb

Orientation convention (aligned natively to delver.glb Rigify BoneAttachment3D):
  - Weapons (attached to DEF-hand.R): grip at (0,0,0), shaft forward along -Y (Godot +Z), head/blade along +X/-X.
  - Helms (attached to DEF-head): base at (0,0,0), top along +Z (Godot +Y), front along -Y (Godot +Z).
  - Chest/Pauldrons (attached to DEF-spine.003): centered at (0,0,0), up +Z (Godot +Y), front -Y (Godot +Z).
  - Gloves/Boots (attached to DEF-forearm.L/R, DEF-shin.L/R): cuff centered along +Z (Godot +Y limb axis).

Run:
    blender --background --python tools/blender_3d/build_equipment_kit.py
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


def make_box(name: str, size_xyz, mat: bpy.types.Material, loc=(0, 0, 0), rot=(0, 0, 0)) -> bpy.types.Object:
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
    apply_box_uv(obj, 1.4)
    for p in obj.data.polygons:
        p.use_smooth = False
    if mat:
        obj.data.materials.append(mat)
    obj.location = Vector(loc)
    obj.rotation_euler = rot
    return obj


def make_rod(name: str, p0, p1, r0: float, r1: float, segments: int, mat: bpy.types.Material, flat: bool = False) -> bpy.types.Object:
    obj = make_curved_tube(name, [p0, p1], [r0, r1], segments=segments, mat=mat)
    if flat:
        for p in obj.data.polygons:
            p.use_smooth = False
    return obj


def build_equipment() -> None:
    reset_scene()
    tex_dir = os.path.join(ROOT_DIR, "game", "assets", "textures")

    mat_iron = load_pbr_material("EquipIron", tex_dir, base_color=(0.28, 0.30, 0.34, 1.0), metallic=0.82, roughness=0.40)
    mat_dark_steel = load_pbr_material("EquipDarkSteel", tex_dir, base_color=(0.16, 0.18, 0.22, 1.0), metallic=0.86, roughness=0.36)
    mat_brass = load_pbr_material("EquipBrass", tex_dir, base_color=(0.72, 0.54, 0.24, 1.0), metallic=0.82, roughness=0.34)
    mat_wood = load_pbr_material("EquipWood", tex_dir, base_color=(0.30, 0.20, 0.12, 1.0), metallic=0.0, roughness=0.82)
    mat_leather = load_pbr_material("EquipLeather", tex_dir, base_color=(0.34, 0.22, 0.14, 1.0), metallic=0.0, roughness=0.80)
    mat_hood_cloth = load_pbr_material("EquipHoodCloth", tex_dir, base_color=(0.36, 0.28, 0.20, 1.0), metallic=0.0, roughness=0.92)
    mat_rope = load_pbr_material("EquipRope", tex_dir, base_color=(0.62, 0.54, 0.38, 1.0), metallic=0.0, roughness=0.92)
    mat_stone = load_pbr_material("EquipStone", tex_dir, stem="stone_pillar", base_color=(0.82, 0.80, 0.74, 1.0), metallic=0.05, roughness=0.84, uv_scale=1.6)
    mat_chalk = load_pbr_material("EquipChalk", tex_dir, base_color=(0.84, 0.82, 0.76, 1.0), metallic=0.02, roughness=0.78)
    mat_cyan_glow = load_pbr_material(
        "EquipCyanGlow", tex_dir,
        base_color=(0.30, 0.90, 1.0, 1.0), metallic=0.12, roughness=0.14,
        emission_color=(0.20, 0.86, 1.0, 1.0), emission_strength=2.4,
    )
    mat_amber_glow = load_pbr_material(
        "EquipAmberGlow", tex_dir,
        base_color=(1.0, 0.82, 0.36, 1.0), metallic=0.10, roughness=0.18,
        emission_color=(1.0, 0.68, 0.22, 1.0), emission_strength=3.2,
    )
    mat_verdigris = load_pbr_material(
        "EquipVerdigris", tex_dir,
        base_color=(0.24, 0.48, 0.42, 1.0), metallic=0.68, roughness=0.44,
    )
    mat_bone = load_pbr_material(
        "EquipBone", tex_dir,
        base_color=(0.82, 0.77, 0.65, 1.0), metallic=0.02, roughness=0.72,
    )
    mat_archivist_cloth = load_pbr_material(
        "EquipArchivistCloth", tex_dir,
        base_color=(0.16, 0.22, 0.36, 1.0), metallic=0.05, roughness=0.88,
    )
    mat_obsidian = load_pbr_material(
        "EquipObsidian", tex_dir,
        base_color=(0.11, 0.12, 0.15, 1.0), metallic=0.35, roughness=0.28,
    )
    mat_emerald_glow = load_pbr_material(
        "EquipEmeraldGlow", tex_dir,
        base_color=(0.35, 0.96, 0.56, 1.0), metallic=0.08, roughness=0.16,
        emission_color=(0.24, 0.95, 0.48, 1.0), emission_strength=3.0,
    )

    # =========================================================================
    # WEAPONS (grip at (0,0,0), shaft forward along -Y -> Godot +Z, head along X)
    # =========================================================================

    # 1. Weapon_survey_pick — agile curved miner's pick-axe
    parts = [
        make_rod("SP_Shaft", (0, 0.34, 0), (0, -0.96, 0), 0.028, 0.032, 8, mat_wood),
        make_rod("SP_Pommel", (0, 0.38, 0), (0, 0.30, 0), 0.042, 0.034, 8, mat_brass),
        make_box("SP_Collar", (0.11, 0.14, 0.10), mat_iron, loc=(0, -0.86, 0)),
        # Curved sharp pick spike (+X) and broad chisel adze (-X)
        make_curved_tube("SP_Pick", [(0.04, -0.86, 0), (0.24, -0.82, 0), (0.44, -0.72, 0)], [0.046, 0.030, 0.008], 6, mat_iron),
        make_box("SP_Adze", (0.26, 0.06, 0.13), mat_dark_steel, loc=(-0.18, -0.85, 0), rot=(0, 0, math.radians(-12))),
        make_rod("SP_Tip", (0, -0.94, 0), (0, -1.08, 0), 0.034, 0.008, 6, mat_iron, flat=True),
    ]
    w = join_objects("Weapon_survey_pick", parts)
    w.location = Vector((0.0, 0.0, 0.0))

    # 2. Weapon_breach_maul — massive heavy iron-studded sledge-maul
    parts = [
        make_rod("BM_Shaft", (0, 0.42, 0), (0, -1.05, 0), 0.034, 0.040, 8, mat_wood),
        make_rod("BM_Pommel", (0, 0.48, 0), (0, 0.36, 0), 0.056, 0.042, 8, mat_dark_steel),
        make_rod("BM_Band", (0, -0.76, 0), (0, -0.90, 0), 0.056, 0.056, 8, mat_brass),
        make_box("BM_Head", (0.54, 0.32, 0.28), mat_dark_steel, loc=(0, -0.98, 0)),
        make_box("BM_FaceL", (0.08, 0.36, 0.32), mat_iron, loc=(0.28, -0.98, 0)),
        make_box("BM_FaceR", (0.08, 0.36, 0.32), mat_iron, loc=(-0.28, -0.98, 0)),
        make_box("BM_BandH", (0.58, 0.12, 0.31), mat_brass, loc=(0, -0.98, 0)),
        make_rod("BM_Crown", (0, -1.12, 0), (0, -1.26, 0), 0.065, 0.012, 6, mat_iron, flat=True),
    ]
    w = join_objects("Weapon_breach_maul", parts)
    w.location = Vector((2.5, 0.0, 0.0))

    # 3. Weapon_tuning_stave — tall harmonic polearm with glowing cyan crystal in twin brass prongs!
    parts = [
        make_rod("TS_Shaft", (0, 0.48, 0), (0, -1.18, 0), 0.026, 0.032, 8, mat_dark_steel),
        make_rod("TS_Butt", (0, 0.56, 0), (0, 0.44, 0), 0.016, 0.038, 6, mat_brass),
        make_rod("TS_Collar", (0, -1.08, 0), (0, -1.20, 0), 0.058, 0.048, 8, mat_brass),
        # Twin curving tuning-fork prongs flanking the crystal core
        make_curved_tube("TS_ProngL", [(0.02, -1.18, 0), (0.16, -1.28, 0), (0.18, -1.52, 0), (0.11, -1.72, 0)], [0.028, 0.024, 0.020, 0.010], 6, mat_brass),
        make_curved_tube("TS_ProngR", [(-0.02, -1.18, 0), (-0.16, -1.28, 0), (-0.18, -1.52, 0), (-0.11, -1.72, 0)], [0.028, 0.024, 0.020, 0.010], 6, mat_brass),
        # Glowing cyan crystal resonance prism hovering between the prongs!
        make_rod("TS_CrystalTop", (0, -1.46, 0), (0, -1.70, 0), 0.095, 0.012, 6, mat_cyan_glow, flat=True),
        make_rod("TS_CrystalBot", (0, -1.46, 0), (0, -1.24, 0), 0.095, 0.014, 6, mat_cyan_glow, flat=True),
    ]
    w = join_objects("Weapon_tuning_stave", parts)
    w.location = Vector((5.0, 0.0, 0.0))

    # 4. Weapon_harpoon_bow — heavy subterranean harpoon crossbow with loaded barbed bolt!
    parts = [
        make_box("HB_Stock", (0.10, 0.92, 0.11), mat_wood, loc=(0, -0.34, 0)),
        make_box("HB_Rail", (0.12, 0.74, 0.05), mat_dark_steel, loc=(0.04, -0.44, 0)),
        # Wide steel bow prod arching across Z (horizontal when held in hand!)
        make_curved_tube("HB_ProdL", [(0.04, -0.76, 0), (0.04, -0.68, 0.30), (0.04, -0.52, 0.56)], [0.036, 0.028, 0.018], 6, mat_iron),
        make_curved_tube("HB_ProdR", [(0.04, -0.76, 0), (0.04, -0.68, -0.30), (0.04, -0.52, -0.56)], [0.036, 0.028, 0.018], 6, mat_iron),
        # Taut bowstring drawn back to trigger latch
        make_rod("HB_StrL", (0.06, -0.52, 0.54), (0.06, -0.18, 0.0), 0.008, 0.008, 4, mat_rope),
        make_rod("HB_StrR", (0.06, -0.52, -0.54), (0.06, -0.18, 0.0), 0.008, 0.008, 4, mat_rope),
        # Loaded steel barbed harpoon bolt pointing straight out forward (-Y)
        make_rod("HB_Bolt", (0.07, -0.18, 0), (0.07, -1.04, 0), 0.018, 0.014, 6, mat_brass),
        make_rod("HB_BoltTip", (0.07, -1.02, 0), (0.07, -1.18, 0), 0.052, 0.006, 4, mat_cyan_glow, flat=True),
    ]
    w = join_objects("Weapon_harpoon_bow", parts)
    w.location = Vector((7.5, 0.0, 0.0))

    # 5. Weapon_monolith_hammer — colossal ancient carved limestone war-hammer with cyan rune core!
    parts = [
        make_rod("MH_Shaft", (0, 0.44, 0), (0, -1.12, 0), 0.036, 0.044, 8, mat_dark_steel),
        make_rod("MH_Grip", (0, 0.20, 0), (0, -0.24, 0), 0.044, 0.044, 8, mat_leather),
        make_box("MH_Monolith", (0.64, 0.38, 0.34), mat_stone, loc=(0, -1.04, 0)),
        make_box("MH_FrameL", (0.10, 0.42, 0.38), mat_dark_steel, loc=(0.24, -1.04, 0)),
        make_box("MH_FrameR", (0.10, 0.42, 0.38), mat_dark_steel, loc=(-0.24, -1.04, 0)),
        make_box("MH_RuneCore", (0.68, 0.14, 0.14), mat_cyan_glow, loc=(0, -1.04, 0)),
        make_rod("MH_Spike", (0, -1.22, 0), (0, -1.40, 0), 0.075, 0.012, 6, mat_cyan_glow, flat=True),
    ]
    w = join_objects("Weapon_monolith_hammer", parts)
    w.location = Vector((10.0, 0.0, 0.0))

    # 5b. Weapon_fissure_glaive — solid forged obsidian halberd-glaive with magma edge & back hook!
    parts = [
        make_rod("FG_Shaft", (0, 0.52, 0), (0, -1.24, 0), 0.028, 0.034, 8, mat_dark_steel),
        make_rod("FG_Wrap", (0, 0.16, 0), (0, -0.32, 0), 0.036, 0.036, 8, mat_leather),
        make_rod("FG_Butt", (0, 0.62, 0), (0, 0.50, 0), 0.014, 0.040, 6, mat_brass),
        make_rod("FG_Collar", (0, -1.14, 0), (0, -1.28, 0), 0.056, 0.050, 8, mat_brass),
        # Solid forged obsidian glaive blade body + curved back spine & glowing magma edge!
        make_box("FG_BladeCore1", (0.20, 0.44, 0.032), mat_obsidian, loc=(0.10, -1.42, 0), rot=(0, 0, math.radians(8))),
        make_box("FG_BladeCore2", (0.16, 0.28, 0.026), mat_obsidian, loc=(0.08, -1.66, 0), rot=(0, 0, math.radians(-18))),
        make_curved_tube("FG_BladeSpine", [(0.02, -1.16, 0), (0.04, -1.38, 0), (0.06, -1.62, 0), (0.04, -1.84, 0)], [0.036, 0.032, 0.026, 0.010], 6, mat_dark_steel),
        make_curved_tube("FG_BladeEdge", [(0.08, -1.20, 0), (0.22, -1.38, 0), (0.23, -1.60, 0), (0.06, -1.85, 0)], [0.016, 0.020, 0.016, 0.006], 5, mat_amber_glow),
        # Solid dark-iron back hook (-X)
        make_curved_tube("FG_Hook", [(-0.02, -1.24, 0), (-0.18, -1.28, 0), (-0.30, -1.20, 0)], [0.038, 0.026, 0.008], 6, mat_iron),
    ]
    w = join_objects("Weapon_fissure_glaive", parts)
    w.location = Vector((12.5, 0.0, 0.0))

    # 5c. Weapon_runed_waraxe — solid forged twin-bearded dark steel battle-axe with cyan rune core!
    parts = [
        make_rod("RW_Shaft", (0, 0.44, 0), (0, -1.14, 0), 0.032, 0.038, 8, mat_wood),
        make_rod("RW_Pommel", (0, 0.50, 0), (0, 0.40, 0), 0.050, 0.040, 8, mat_brass),
        make_rod("RW_Collar", (0, -0.82, 0), (0, -1.14, 0), 0.058, 0.054, 8, mat_dark_steel),
        # Solid forged dark-steel double axe blade plates (+X and -X)
        make_box("RW_PlateL", (0.30, 0.34, 0.036), mat_dark_steel, loc=(0.18, -0.98, 0)),
        make_box("RW_PlateR", (0.30, 0.34, 0.036), mat_dark_steel, loc=(-0.18, -0.98, 0)),
        make_box("RW_BevelL", (0.14, 0.42, 0.024), mat_iron, loc=(0.28, -0.98, 0)),
        make_box("RW_BevelR", (0.14, 0.42, 0.024), mat_iron, loc=(-0.28, -0.98, 0)),
        make_curved_tube("RW_EdgeL", [(0.28, -0.76, 0), (0.37, -0.98, 0), (0.28, -1.20, 0)], [0.014, 0.018, 0.014], 5, mat_cyan_glow),
        make_curved_tube("RW_EdgeR", [(-0.28, -0.76, 0), (-0.37, -0.98, 0), (-0.28, -1.20, 0)], [0.014, 0.018, 0.014], 5, mat_cyan_glow),
        make_rod("RW_RuneCore", (0, -0.92, 0), (0, -1.06, 0), 0.068, 0.068, 8, mat_cyan_glow, flat=True),
        make_rod("RW_Spike", (0, -1.12, 0), (0, -1.34, 0), 0.048, 0.008, 6, mat_iron, flat=True),
    ]
    w = join_objects("Weapon_runed_waraxe", parts)
    w.location = Vector((15.0, 0.0, 0.0))

    # =========================================================================
    # HELMS (contoured smooth-sculpted armor shells fitting DEF-head cleanly!)
    # =========================================================================

    # 6. Helm_miners_hood — contoured dark-canvas cowl/hood framing the head
    parts = [
        make_rock_shard("HH_Crown", (0.31, 0.34, 0.31), subdiv=3, amp=0.012, mat=mat_hood_cloth, seed=11),
        make_curved_tube("HH_CowlRim", [(-0.14, -0.06, 0.08), (-0.13, -0.14, 0.22), (0.0, -0.16, 0.28), (0.13, -0.14, 0.22), (0.14, -0.06, 0.08)], [0.045, 0.048, 0.052, 0.048, 0.045], 8, mat_leather),
        make_rock_shard("HH_BackDrape", (0.30, 0.22, 0.24), subdiv=2, amp=0.012, mat=mat_hood_cloth, seed=12),
    ]
    parts[0].location = Vector((0, 0.03, 0.16))
    parts[2].location = Vector((0, 0.10, 0.05))
    h = join_objects("Helm_miners_hood", parts)
    h.location = Vector((0.0, 3.0, 0.0))

    # 7. Helm_lamp_helm — riveted iron helmet with broad brim & glowing brass headlamp!
    parts = [
        make_rock_shard("LH_Dome", (0.32, 0.34, 0.28), subdiv=3, amp=0.008, mat=mat_iron, seed=21),
        make_rod("LH_Brim", (0, 0, 0.12), (0, 0, 0.16), 0.22, 0.20, 14, mat_dark_steel),
        make_rod("LH_Band", (0, 0, 0.16), (0, 0, 0.20), 0.175, 0.172, 14, mat_brass),
        make_rod("LH_LampBody", (0, -0.15, 0.22), (0, -0.24, 0.22), 0.064, 0.058, 10, mat_brass),
        make_rod("LH_LampLens", (0, -0.23, 0.22), (0, -0.26, 0.22), 0.052, 0.046, 10, mat_amber_glow),
    ]
    parts[0].location = Vector((0, 0.0, 0.18))
    h = join_objects("Helm_lamp_helm", parts)
    h.location = Vector((2.5, 3.0, 0.0))

    # 8. Helm_chalk_mask — sculpted contoured pale-limestone horned visor crown with cyan eyes!
    parts = [
        make_rock_shard("CM_Helm", (0.31, 0.33, 0.31), subdiv=3, amp=0.014, mat=mat_chalk, seed=31),
        make_curved_tube("CM_BrowRidge", [(-0.14, -0.12, 0.20), (0.0, -0.17, 0.22), (0.14, -0.12, 0.20)], [0.032, 0.040, 0.032], 6, mat_dark_steel),
        make_curved_tube("CM_HornL", [(0.11, 0.0, 0.24), (0.20, 0.04, 0.34), (0.22, 0.02, 0.46)], [0.044, 0.030, 0.008], 7, mat_chalk),
        make_curved_tube("CM_HornR", [(-0.11, 0.0, 0.24), (-0.20, 0.04, 0.34), (-0.22, 0.02, 0.46)], [0.044, 0.030, 0.008], 7, mat_chalk),
        make_rod("CM_Crest", (0, -0.04, 0.27), (0, 0.02, 0.42), 0.034, 0.006, 6, mat_cyan_glow, flat=True),
        make_rock_shard("CM_EyeL", (0.065, 0.035, 0.026), subdiv=1, amp=0.002, mat=mat_cyan_glow, seed=33),
        make_rock_shard("CM_EyeR", (0.065, 0.035, 0.026), subdiv=1, amp=0.002, mat=mat_cyan_glow, seed=34),
    ]
    parts[0].location = Vector((0, 0.01, 0.16))
    parts[5].location = Vector((0.062, -0.165, 0.165))
    parts[6].location = Vector((-0.062, -0.165, 0.165))
    h = join_objects("Helm_chalk_mask", parts)
    h.location = Vector((5.0, 3.0, 0.0))

    # 8b. Helm_verdigris_diving_helm — iconic riveted deep-stratum bronze diving dome with glowing brass porthole!
    parts = [
        make_rock_shard("VD_Dome", (0.36, 0.36, 0.36), subdiv=3, amp=0.006, mat=mat_verdigris, seed=71),
        make_rod("VD_NeckRing", (0, 0, 0.02), (0, 0, 0.09), 0.21, 0.19, 14, mat_brass),
        make_rod("VD_PortFrame", (0, -0.14, 0.17), (0, -0.22, 0.17), 0.105, 0.098, 12, mat_brass),
        make_rod("VD_PortGlass", (0, -0.20, 0.17), (0, -0.23, 0.17), 0.082, 0.076, 12, mat_amber_glow),
        make_rod("VD_GrillH", (-0.09, -0.235, 0.17), (0.09, -0.235, 0.17), 0.012, 0.012, 6, mat_dark_steel),
        make_rod("VD_GrillV", (0, -0.235, 0.08), (0, -0.235, 0.26), 0.012, 0.012, 6, mat_dark_steel),
        make_rod("VD_SideValveL", (0.16, 0.0, 0.16), (0.22, 0.0, 0.16), 0.056, 0.048, 10, mat_brass),
        make_rod("VD_SideValveR", (-0.16, 0.0, 0.16), (-0.22, 0.0, 0.16), 0.056, 0.048, 10, mat_brass),
        make_rod("VD_TopValve", (0, 0.0, 0.31), (0, 0.0, 0.38), 0.052, 0.036, 10, mat_brass),
    ]
    parts[0].location = Vector((0, 0.0, 0.17))
    h = join_objects("Helm_verdigris_diving_helm", parts)
    h.location = Vector((7.5, 3.0, 0.0))

    # 8c. Helm_ossuary_crown — menacing jagged pale bone crown circlet with tall rib-spires & emerald brow gem!
    parts = [
        make_curved_tube(
            "OC_Circlet",
            [(0.16 * math.cos(a), 0.17 * math.sin(a), 0.19) for a in [i * math.tau / 12.0 for i in range(13)]],
            [0.034] * 13, 8, mat_bone
        ),
        make_curved_tube("OC_SpireC", [(0, -0.17, 0.21), (0, -0.19, 0.34), (0, -0.16, 0.45)], [0.038, 0.024, 0.006], 6, mat_bone),
        make_curved_tube("OC_SpireL1", [(0.11, -0.12, 0.20), (0.16, -0.14, 0.31), (0.18, -0.12, 0.40)], [0.032, 0.020, 0.006], 6, mat_bone),
        make_curved_tube("OC_SpireR1", [(-0.11, -0.12, 0.20), (-0.16, -0.14, 0.31), (-0.18, -0.12, 0.40)], [0.032, 0.020, 0.006], 6, mat_bone),
        make_curved_tube("OC_SpireL2", [(0.15, 0.04, 0.20), (0.21, 0.06, 0.30), (0.22, 0.07, 0.36)], [0.028, 0.018, 0.006], 6, mat_bone),
        make_curved_tube("OC_SpireR2", [(-0.15, 0.04, 0.20), (-0.21, 0.06, 0.30), (-0.22, 0.07, 0.36)], [0.028, 0.018, 0.006], 6, mat_bone),
        make_rock_shard("OC_BrowGem", (0.065, 0.045, 0.085), subdiv=1, amp=0.003, mat=mat_emerald_glow, seed=76),
    ]
    parts[6].location = Vector((0.0, -0.195, 0.21))
    h = join_objects("Helm_ossuary_crown", parts)
    h.location = Vector((10.0, 3.0, 0.0))

    # 8d. Helm_surveyor_tricorne — rugged Guild wide-brim leather hat with brass surveyor goggles!
    parts = [
        make_rock_shard("ST_Crown", (0.30, 0.32, 0.24), subdiv=3, amp=0.008, mat=mat_leather, seed=81),
        make_curved_tube(
            "ST_Brim",
            [(0.27 * math.cos(a), 0.29 * math.sin(a), 0.16 + 0.04 * abs(math.sin(a * 1.5))) for a in [i * math.tau / 16.0 for i in range(17)]],
            [0.032] * 17, 7, mat_leather
        ),
        make_rod("ST_Band", (0, 0, 0.16), (0, 0, 0.20), 0.165, 0.162, 14, mat_brass),
        make_rod("ST_GogL", (0.068, -0.15, 0.21), (0.068, -0.21, 0.21), 0.048, 0.044, 10, mat_brass),
        make_rod("ST_GogR", (-0.068, -0.15, 0.21), (-0.068, -0.21, 0.21), 0.048, 0.044, 10, mat_brass),
        make_rod("ST_LensL", (0.068, -0.205, 0.21), (0.068, -0.22, 0.21), 0.036, 0.034, 10, mat_cyan_glow),
        make_rod("ST_LensR", (-0.068, -0.205, 0.21), (-0.068, -0.22, 0.21), 0.036, 0.034, 10, mat_cyan_glow),
    ]
    parts[0].location = Vector((0, 0.0, 0.21))
    h = join_objects("Helm_surveyor_tricorne", parts)
    h.location = Vector((12.5, 3.0, 0.0))

    # =========================================================================
    # CHEST ARMOR & PAULDRONS (contoured sculpted shoulder & chest harnesses — zero boxy cubes!)
    # =========================================================================

    # 9. Chest_padded_vest — contoured leather shoulder mantle, scarf collar & diagonal expedition sash
    parts = [
        make_curved_tube("PV_Collar", [(-0.18, 0.02, 0.18), (-0.14, -0.14, 0.16), (0.0, -0.18, 0.14), (0.14, -0.14, 0.16), (0.18, 0.02, 0.18), (0.12, 0.15, 0.19), (-0.12, 0.15, 0.19), (-0.18, 0.02, 0.18)], [0.055]*8, 8, mat_hood_cloth),
        make_curved_tube("PV_StrapF", [(-0.18, -0.12, 0.18), (-0.04, -0.19, 0.04), (0.14, -0.16, -0.14)], [0.044, 0.046, 0.044], 6, mat_leather),
        make_rock_shard("PV_Buckle", (0.09, 0.05, 0.09), subdiv=1, amp=0.004, mat=mat_brass, seed=39),
        make_rock_shard("PV_CapL", (0.24, 0.28, 0.18), subdiv=3, amp=0.012, mat=mat_leather, seed=40),
        make_rock_shard("PV_CapR", (0.24, 0.28, 0.18), subdiv=3, amp=0.012, mat=mat_leather, seed=41),
    ]
    parts[2].location = Vector((-0.04, -0.21, 0.04))
    parts[3].location = Vector((0.24, 0.02, 0.16))
    parts[3].rotation_euler = (0, math.radians(22), 0)
    parts[4].location = Vector((-0.24, 0.02, 0.16))
    parts[4].rotation_euler = (0, math.radians(-22), 0)
    c = join_objects("Chest_padded_vest", parts)
    c.location = Vector((0.0, 6.0, 0.0))

    # 10. Chest_shoring_plate — sculpted domed dark-iron breastplate & twin layered steel pauldrons!
    parts = [
        make_rock_shard("SP_Breast", (0.44, 0.34, 0.42), subdiv=3, amp=0.012, mat=mat_iron, seed=43),
        make_curved_tube("SP_Gorget", [(-0.18, 0.0, 0.21), (0.0, -0.18, 0.20), (0.18, 0.0, 0.21)], [0.045, 0.052, 0.045], 7, mat_brass),
        make_rock_shard("SP_PauldronL", (0.30, 0.34, 0.24), subdiv=3, amp=0.012, mat=mat_dark_steel, seed=44),
        make_rock_shard("SP_PauldronR", (0.30, 0.34, 0.24), subdiv=3, amp=0.012, mat=mat_dark_steel, seed=45),
        make_curved_tube("SP_TrimL", [(0.16, -0.12, 0.12), (0.28, 0.0, 0.14), (0.16, 0.12, 0.12)], [0.026, 0.030, 0.026], 6, mat_brass),
        make_curved_tube("SP_TrimR", [(-0.16, -0.12, 0.12), (-0.28, 0.0, 0.14), (-0.16, 0.12, 0.12)], [0.026, 0.030, 0.026], 6, mat_brass),
    ]
    parts[0].location = Vector((0, -0.02, 0.03))
    parts[2].location = Vector((0.27, 0.02, 0.18))
    parts[2].rotation_euler = (0, math.radians(24), 0)
    parts[3].location = Vector((-0.27, 0.02, 0.18))
    parts[3].rotation_euler = (0, math.radians(-24), 0)
    c = join_objects("Chest_shoring_plate", parts)
    c.location = Vector((2.5, 6.0, 0.0))

    # 11. Chest_strata_cuirass — contoured calcified-stone relic cuirass, curved spiked pauldrons & glowing core!
    parts = [
        make_rock_shard("SC_Cuirass", (0.46, 0.36, 0.44), subdiv=3, amp=0.022, mat=mat_stone, seed=50),
        make_curved_tube("SC_Gorget", [(-0.20, 0.0, 0.22), (0.0, -0.20, 0.21), (0.20, 0.0, 0.22)], [0.052, 0.060, 0.052], 7, mat_dark_steel),
        make_rod("SC_Heart", (0, -0.19, 0.00), (0, -0.20, 0.17), 0.075, 0.015, 6, mat_cyan_glow, flat=True),
        make_rock_shard("SC_PauldronL", (0.36, 0.38, 0.28), subdiv=3, amp=0.024, mat=mat_stone, seed=51),
        make_rock_shard("SC_PauldronR", (0.36, 0.38, 0.28), subdiv=3, amp=0.024, mat=mat_stone, seed=52),
        make_rod("SC_SpikeL", (0.32, 0.02, 0.22), (0.46, 0.04, 0.44), 0.048, 0.008, 6, mat_cyan_glow, flat=True),
        make_rod("SC_SpikeR", (-0.32, 0.02, 0.22), (-0.46, 0.04, 0.44), 0.048, 0.008, 6, mat_cyan_glow, flat=True),
    ]
    parts[0].location = Vector((0, -0.02, 0.03))
    parts[3].location = Vector((0.30, 0.02, 0.19))
    parts[3].rotation_euler = (0, math.radians(26), 0)
    parts[4].location = Vector((-0.30, 0.02, 0.19))
    parts[4].rotation_euler = (0, math.radians(-26), 0)
    c = join_objects("Chest_strata_cuirass", parts)
    c.location = Vector((5.0, 6.0, 0.0))

    # 11b. Chest_archivist_mantle — layered deep-indigo scholarly mantle with gold astrolabe clasp & cyan shoulder runes!
    parts = [
        make_rock_shard("AM_Mantle", (0.50, 0.36, 0.34), subdiv=3, amp=0.014, mat=mat_archivist_cloth, seed=90),
        make_curved_tube("AM_HighCollar", [(-0.20, -0.06, 0.20), (-0.18, 0.14, 0.29), (0.0, 0.20, 0.34), (0.18, 0.14, 0.29), (0.20, -0.06, 0.20)], [0.052, 0.058, 0.062, 0.058, 0.052], 8, mat_archivist_cloth),
        make_curved_tube("AM_GoldTrim", [(-0.22, -0.14, 0.12), (0.0, -0.22, 0.04), (0.22, -0.14, 0.12)], [0.026, 0.032, 0.026], 7, mat_brass),
        make_rod("AM_Astrolabe", (0, -0.20, 0.08), (0, -0.24, 0.08), 0.072, 0.068, 12, mat_brass),
        make_rod("AM_Gem", (0, -0.23, 0.08), (0, -0.255, 0.08), 0.040, 0.034, 8, mat_cyan_glow),
        make_rock_shard("AM_CapeL", (0.30, 0.34, 0.22), subdiv=3, amp=0.010, mat=mat_archivist_cloth, seed=91),
        make_rock_shard("AM_CapeR", (0.30, 0.34, 0.22), subdiv=3, amp=0.010, mat=mat_archivist_cloth, seed=92),
    ]
    parts[0].location = Vector((0, 0.02, 0.08))
    parts[5].location = Vector((0.28, 0.04, 0.17))
    parts[5].rotation_euler = (0, math.radians(24), 0)
    parts[6].location = Vector((-0.28, 0.04, 0.17))
    parts[6].rotation_euler = (0, math.radians(-24), 0)
    c = join_objects("Chest_archivist_mantle", parts)
    c.location = Vector((7.5, 6.0, 0.0))

    # 11c. Chest_dredger_harness — heavy verdigris-bronze deep-pressure armor with domed pauldrons & twin back air tanks!
    parts = [
        make_rock_shard("DH_Cuirass", (0.48, 0.38, 0.44), subdiv=3, amp=0.010, mat=mat_verdigris, seed=94),
        make_curved_tube("DH_CollarRing", [(-0.22, 0.0, 0.22), (0.0, -0.21, 0.21), (0.22, 0.0, 0.22), (0.0, 0.20, 0.22), (-0.22, 0.0, 0.22)], [0.056]*5, 8, mat_brass),
        make_rock_shard("DH_PauldL", (0.34, 0.36, 0.28), subdiv=3, amp=0.008, mat=mat_verdigris, seed=95),
        make_rock_shard("DH_PauldR", (0.34, 0.36, 0.28), subdiv=3, amp=0.008, mat=mat_verdigris, seed=96),
        make_rod("DH_TankL", (0.11, 0.22, -0.08), (0.11, 0.22, 0.26), 0.086, 0.082, 10, mat_brass),
        make_rod("DH_TankR", (-0.11, 0.22, -0.08), (-0.11, 0.22, 0.26), 0.086, 0.082, 10, mat_brass),
        make_rod("DH_Gauge", (0, -0.20, 0.06), (0, -0.24, 0.06), 0.066, 0.062, 10, mat_amber_glow),
    ]
    parts[0].location = Vector((0, -0.02, 0.03))
    parts[2].location = Vector((0.29, 0.02, 0.19))
    parts[2].rotation_euler = (0, math.radians(24), 0)
    parts[3].location = Vector((-0.29, 0.02, 0.19))
    parts[3].rotation_euler = (0, math.radians(-24), 0)
    c = join_objects("Chest_dredger_harness", parts)
    c.location = Vector((10.0, 6.0, 0.0))

    # 11d. Chest_stalker_carapace — jagged calcified bone-plate armor with curved pale shoulder tusks & emerald marrow!
    parts = [
        make_rock_shard("SK_Shell", (0.44, 0.35, 0.42), subdiv=3, amp=0.024, mat=mat_bone, seed=98),
        make_curved_tube("SK_Rib1", [(-0.22, -0.08, 0.14), (0.0, -0.21, 0.11), (0.22, -0.08, 0.14)], [0.034, 0.042, 0.034], 6, mat_bone),
        make_curved_tube("SK_Rib2", [(-0.20, -0.08, 0.02), (0.0, -0.20, -0.01), (0.20, -0.08, 0.02)], [0.030, 0.038, 0.030], 6, mat_bone),
        make_rock_shard("SK_PauldL", (0.32, 0.34, 0.26), subdiv=3, amp=0.024, mat=mat_bone, seed=99),
        make_rock_shard("SK_PauldR", (0.32, 0.34, 0.26), subdiv=3, amp=0.024, mat=mat_bone, seed=100),
        make_curved_tube("SK_TuskL", [(0.28, 0.0, 0.22), (0.42, -0.08, 0.34), (0.46, -0.18, 0.46)], [0.048, 0.030, 0.008], 6, mat_bone),
        make_curved_tube("SK_TuskR", [(-0.28, 0.0, 0.22), (-0.42, -0.08, 0.34), (-0.46, -0.18, 0.46)], [0.048, 0.030, 0.008], 6, mat_bone),
        make_rod("SK_Marrow", (0, -0.19, 0.04), (0, -0.21, 0.16), 0.048, 0.018, 6, mat_emerald_glow, flat=True),
    ]
    parts[0].location = Vector((0, -0.02, 0.03))
    parts[3].location = Vector((0.29, 0.02, 0.19))
    parts[3].rotation_euler = (0, math.radians(24), 0)
    parts[4].location = Vector((-0.29, 0.02, 0.19))
    parts[4].rotation_euler = (0, math.radians(-24), 0)
    c = join_objects("Chest_stalker_carapace", parts)
    c.location = Vector((12.5, 6.0, 0.0))

    # =========================================================================
    # GLOVES & BOOTS (sleek snug-fitting cuffs & greaves)
    # =========================================================================
    parts = [
        make_rod("RW_Wrap1", (0, 0, 0.06), (0, 0, 0.23), 0.078, 0.068, 10, mat_rope),
        make_rod("RW_Band", (0, 0, 0.12), (0, 0, 0.16), 0.084, 0.084, 10, mat_leather),
    ]
    g = join_objects("Glove_rope_wraps", parts)
    g.location = Vector((0.0, 9.0, 0.0))

    parts = [
        make_rod("RG_Vambrace", (0, 0, 0.05), (0, 0, 0.25), 0.086, 0.074, 10, mat_dark_steel),
        make_rod("RG_Cuff", (0, 0, 0.05), (0, 0, 0.09), 0.096, 0.092, 10, mat_brass),
    ]
    g = join_objects("Glove_riveted_grips", parts)
    g.location = Vector((2.5, 9.0, 0.0))

    parts = [
        make_rod("HB_Greave", (0, 0, 0.12), (0, 0, 0.39), 0.092, 0.082, 10, mat_leather),
        make_rod("HB_IronCap", (0, 0, 0.33), (0, 0, 0.40), 0.092, 0.094, 10, mat_iron),
    ]
    b = join_objects("Boot_hobnail_boots", parts)
    b.location = Vector((5.0, 9.0, 0.0))

    parts = [
        make_rod("SR_Greave", (0, 0, 0.10), (0, 0, 0.39), 0.090, 0.080, 10, mat_dark_steel),
        make_rod("SR_Trim", (0, 0, 0.10), (0, 0, 0.15), 0.098, 0.095, 10, mat_brass),
        make_rock_shard("SR_Spur", (0.04, 0.09, 0.04), subdiv=1, amp=0.002, mat=mat_cyan_glow, seed=66),
    ]
    parts[2].location = Vector((0, 0.075, 0.35))
    b = join_objects("Boot_shaft_runners", parts)
    b.location = Vector((7.5, 9.0, 0.0))

    # 15b. Glove_crystal_gauntlets — dark steel vambraces bristling with glowing cyan quartz crystal clusters!
    parts = [
        make_rod("CG_Vambrace", (0, 0, 0.04), (0, 0, 0.26), 0.090, 0.078, 10, mat_dark_steel),
        make_rod("CG_Cuff", (0, 0, 0.04), (0, 0, 0.09), 0.104, 0.098, 10, mat_stone),
        make_rod("CG_Shard1", (0.07, 0.0, 0.12), (0.17, 0.02, 0.24), 0.034, 0.006, 6, mat_cyan_glow, flat=True),
        make_rod("CG_Shard2", (-0.07, 0.02, 0.10), (-0.16, 0.03, 0.21), 0.028, 0.006, 6, mat_cyan_glow, flat=True),
    ]
    g = join_objects("Glove_crystal_gauntlets", parts)
    g.location = Vector((10.0, 9.0, 0.0))

    # 15c. Boot_dredger_greaves — heavy verdigris-bronze armored dive-greaves with brass flanges!
    parts = [
        make_rod("DG_Greave", (0, 0, 0.08), (0, 0, 0.40), 0.102, 0.092, 10, mat_verdigris),
        make_rod("DG_KneeFlange", (0, 0, 0.08), (0, 0, 0.15), 0.114, 0.108, 10, mat_brass),
        make_rod("DG_AnkleRing", (0, 0, 0.34), (0, 0, 0.40), 0.106, 0.108, 10, mat_brass),
    ]
    b = join_objects("Boot_dredger_greaves", parts)
    b.location = Vector((12.5, 9.0, 0.0))

    out_path = os.path.join(ROOT_DIR, "game", "assets", "models", "equipment_kit.glb")
    export_glb(out_path)


if __name__ == "__main__":
    build_equipment()
