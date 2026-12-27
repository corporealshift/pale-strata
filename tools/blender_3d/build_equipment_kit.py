#!/usr/bin/env python3
"""
Sculpts tailored, form-fitting 3D Weapon & Armor models for Pale Strata heroes (Blender 5.3).
Exports: game/assets/models/equipment_kit.glb

Every armor piece uses precision lathe-revolved anatomical shells, articulated layered
pauldrons (curved overlapping lames — zero balloon spheres!), beveled trim rims, and
cleanly proportioned helms sized to match the Rigify DEF-head / DEF-spine.003 / forearm /
shin skeleton without clipping or floating:
  - Weapons (DEF-hand.R): grip at (0,0,0), shaft forward along -Y (Godot +Z), head along X.
  - Helms   (DEF-head):   base at (0,0,0), crown z = 0.04..0.28 (Godot +Y), front -Y (Godot +Z).
  - Chests  (DEF-spine.003): centered around torso z = -0.15..+0.18, shoulders x = +-0.21.
  - Gloves  (DEF-forearm.L/R): tapered vambrace along +Z (0.04..0.25).
  - Boots   (DEF-shin.L/R): tapered greave + knee cop along +Z (0.08..0.40).

Run:
    blender --background --python tools/blender_3d/build_equipment_kit.py
"""

import math
import os
import sys
import bpy
import bmesh
from mathutils import Vector, Euler

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
ROOT_DIR = os.path.dirname(os.path.dirname(SCRIPT_DIR))
sys.path.insert(0, SCRIPT_DIR)

from common import (
    reset_scene,
    load_pbr_material,
    make_curved_tube,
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


def make_lathe_shell(
    name: str,
    profile_rz: list,
    segments: int = 18,
    ang_start: float = 0.0,
    ang_end: float = math.tau,
    scale_xy=(1.0, 1.0),
    thickness: float = 0.0,
    mat: bpy.types.Material = None,
    loc=(0, 0, 0),
    rot_deg=(0, 0, 0),
    flat: bool = False,
    cap_top: bool = False,
    cap_bottom: bool = False,
    front_ridge: float = 0.0,
) -> bpy.types.Object:
    """Revolves a (radius, z) profile into a sleek anatomical armor shell, helm dome, or curved plate.
    front_ridge > 0 adds a subtle medieval keel ridge down the front (-Y) face!
    """
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    closed = abs((ang_end - ang_start) - math.tau) < 1e-4
    ring_steps = segments if closed else (segments + 1)
    sx, sy = scale_xy
    rings = []
    for r, z in profile_rz:
        ring = []
        for si in range(ring_steps):
            t = si / float(segments)
            ang = ang_start + (ang_end - ang_start) * t
            # In Blender front is -Y (ang = -pi/2 or 3*pi/2)
            cx = math.cos(ang) * r * sx
            cy = math.sin(ang) * r * sy
            if front_ridge > 0.0 and cy < 0.0:
                ridge = max(0.0, -math.sin(ang)) ** 3
                cy -= front_ridge * ridge * (r / max(0.01, profile_rz[len(profile_rz) // 2][0]))
            ring.append(bm.verts.new((cx, cy, z)))
        rings.append(ring)

    for ri in range(len(rings) - 1):
        r0 = rings[ri]
        r1 = rings[ri + 1]
        for si in range(segments):
            s_next = (si + 1) % segments if closed else (si + 1)
            bm.faces.new((r0[si], r0[s_next], r1[s_next], r1[si]))

    if closed and cap_bottom and len(rings[0]) >= 3:
        bm.faces.new(list(reversed(rings[0])))
    if closed and cap_top and len(rings[-1]) >= 3:
        bm.faces.new(rings[-1])

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()

    if thickness > 0.0:
        mod = obj.modifiers.new("Solidify", "SOLIDIFY")
        mod.thickness = thickness
        mod.offset = 0.0
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.modifier_apply(modifier=mod.name)

    apply_box_uv(obj, 1.8)
    for p in obj.data.polygons:
        p.use_smooth = not flat
    if mat:
        obj.data.materials.append(mat)
    obj.location = Vector(loc)
    obj.rotation_euler = Euler((math.radians(rot_deg[0]), math.radians(rot_deg[1]), math.radians(rot_deg[2])), "XYZ")
    return obj


def make_layered_pauldron(prefix: str, side: int, mat_plate, mat_trim, style: str = "plate") -> list:
    """Builds a sleek, contoured 2-lame or 3-lame articulated shoulder pauldron hugging the actual
    deltoid contour (x = side * 0.215, z = 0.125) — NEVER a fat floating sphere!
    side = +1 (left shoulder) or -1 (right shoulder).
    """
    parts = []
    # Main sculpted curved dome shell open on the inner torso side
    if style == "light":
        # Slim leather/cloth shoulder cap
        prof = [(0.088, -0.035), (0.104, 0.015), (0.082, 0.060), (0.012, 0.085)]
    elif style == "heavy":
        # Pronounced layered knightly/dredger pauldron with flaring outer lame
        prof = [(0.110, -0.055), (0.122, 0.000), (0.098, 0.058), (0.014, 0.090)]
    else:
        prof = [(0.098, -0.045), (0.112, 0.008), (0.090, 0.056), (0.012, 0.086)]

    ang_s = -math.radians(78) if side > 0 else math.radians(102)
    ang_e = math.radians(78) if side > 0 else math.radians(258)
    px = side * 0.205
    pz = 0.132
    tilt = 22.0 if side > 0 else -22.0

    # Upper main shoulder cop
    parts.append(make_lathe_shell(
        f"{prefix}_Upper", prof, segments=10, ang_start=ang_s, ang_end=ang_e,
        scale_xy=(0.95, 1.15), thickness=0.018, mat=mat_plate,
        loc=(px, 0.01, pz), rot_deg=(0, tilt, 0),
    ))
    # Overlapping lower articulated lame hugging the upper bicep
    lame_prof = [(0.098, -0.085), (0.112, -0.045), (0.104, -0.018)]
    parts.append(make_lathe_shell(
        f"{prefix}_Lame", lame_prof, segments=10, ang_start=ang_s, ang_end=ang_e,
        scale_xy=(0.94, 1.10), thickness=0.015, mat=mat_plate,
        loc=(px + side * 0.018, 0.01, pz - 0.015), rot_deg=(0, tilt + (8.0 * side), 0),
    ))
    # Crisp raised metallic trim rim along the top ridge & lower edge
    trim_pts = [
        (px + side * 0.04, -0.095, pz + 0.02),
        (px + side * 0.095, 0.01, pz + 0.055),
        (px + side * 0.04, 0.115, pz + 0.02),
    ]
    parts.append(make_curved_tube(f"{prefix}_Trim", trim_pts, [0.012, 0.016, 0.012], 6, mat_trim))
    return parts


def make_cuirass_shell(name: str, mat_main, mat_trim, slim: float = 1.0, front_ridge: float = 0.028) -> list:
    """Builds a sleek, V-tapered contoured front-and-back torso breastplate with beveled waist fauld
    and sculpted gorget rim that hugs the Delver/Resonant/Surveyor torso without bulk."""
    # Profile from waist (-0.16) through narrow ribs (-0.06) up to broad chest (+0.08) and collar (+0.175)
    prof = [
        (0.180 * slim, -0.165),
        (0.168 * slim, -0.090),
        (0.192 * slim, -0.005),
        (0.208 * slim, 0.085),
        (0.186 * slim, 0.145),
        (0.132 * slim, 0.182),
    ]
    shell = make_lathe_shell(
        f"{name}_Plate", prof, segments=18, scale_xy=(1.04, 0.74),
        thickness=0.020, mat=mat_main, loc=(0, -0.012, 0.0), front_ridge=front_ridge,
    )
    # Sculpted neck gorget collar hugging collarbone
    gorget = make_lathe_shell(
        f"{name}_Gorget", [(0.138 * slim, 0.162), (0.122 * slim, 0.198)],
        segments=16, scale_xy=(1.02, 0.84), thickness=0.016, mat=mat_trim, loc=(0, -0.010, 0.0),
    )
    # Waist trim belt band (cleanly proud of cuirass bottom — zero z-fighting!)
    belt = make_lathe_shell(
        f"{name}_Belt", [(0.194 * slim, -0.162), (0.194 * slim, -0.120)],
        segments=18, scale_xy=(1.06, 0.78), thickness=0.014, mat=mat_trim, loc=(0, -0.012, 0.0),
    )
    return [shell, gorget, belt]


def build_equipment() -> None:
    reset_scene()
    tex_dir = os.path.join(ROOT_DIR, "game", "assets", "textures")

    mat_iron = load_pbr_material("EquipIron", tex_dir, base_color=(0.30, 0.32, 0.37, 1.0), metallic=0.82, roughness=0.40)
    mat_dark_steel = load_pbr_material("EquipDarkSteel", tex_dir, base_color=(0.18, 0.20, 0.25, 1.0), metallic=0.86, roughness=0.36)
    mat_brass = load_pbr_material("EquipBrass", tex_dir, base_color=(0.74, 0.56, 0.26, 1.0), metallic=0.82, roughness=0.34)
    mat_wood = load_pbr_material("EquipWood", tex_dir, base_color=(0.30, 0.20, 0.12, 1.0), metallic=0.0, roughness=0.84)
    mat_leather = load_pbr_material("EquipLeather", tex_dir, base_color=(0.34, 0.22, 0.14, 1.0), metallic=0.0, roughness=0.82)
    mat_hood_cloth = load_pbr_material("EquipHoodCloth", tex_dir, base_color=(0.30, 0.25, 0.20, 1.0), metallic=0.0, roughness=0.92)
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
        emission_color=(1.0, 0.68, 0.22, 1.0), emission_strength=3.0,
    )
    mat_verdigris = load_pbr_material(
        "EquipVerdigris", tex_dir,
        base_color=(0.22, 0.44, 0.39, 1.0), metallic=0.64, roughness=0.46,
    )
    mat_bone = load_pbr_material(
        "EquipBone", tex_dir,
        base_color=(0.82, 0.77, 0.65, 1.0), metallic=0.02, roughness=0.74,
    )
    mat_archivist_cloth = load_pbr_material(
        "EquipArchivistCloth", tex_dir,
        base_color=(0.16, 0.23, 0.38, 1.0), metallic=0.04, roughness=0.88,
    )
    mat_obsidian = load_pbr_material(
        "EquipObsidian", tex_dir,
        base_color=(0.11, 0.12, 0.15, 1.0), metallic=0.35, roughness=0.28,
    )
    mat_emerald_glow = load_pbr_material(
        "EquipEmeraldGlow", tex_dir,
        base_color=(0.35, 0.96, 0.56, 1.0), metallic=0.08, roughness=0.16,
        emission_color=(0.24, 0.95, 0.48, 1.0), emission_strength=2.8,
    )

    # =========================================================================
    # WEAPONS (grip at (0,0,0), shaft forward along -Y -> Godot +Z, head along X)
    # =========================================================================

    # 1. Weapon_survey_pick — agile curved miner's pick-axe
    parts = [
        make_rod("SP_Shaft", (0, 0.34, 0), (0, -0.96, 0), 0.028, 0.032, 8, mat_wood),
        make_rod("SP_Pommel", (0, 0.38, 0), (0, 0.30, 0), 0.042, 0.034, 8, mat_brass),
        make_box("SP_Collar", (0.11, 0.14, 0.10), mat_iron, loc=(0, -0.86, 0)),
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
        make_curved_tube("TS_ProngL", [(0.02, -1.18, 0), (0.16, -1.28, 0), (0.18, -1.52, 0), (0.11, -1.72, 0)], [0.028, 0.024, 0.020, 0.010], 6, mat_brass),
        make_curved_tube("TS_ProngR", [(-0.02, -1.18, 0), (-0.16, -1.28, 0), (-0.18, -1.52, 0), (-0.11, -1.72, 0)], [0.028, 0.024, 0.020, 0.010], 6, mat_brass),
        make_rod("TS_CrystalTop", (0, -1.46, 0), (0, -1.70, 0), 0.095, 0.012, 6, mat_cyan_glow, flat=True),
        make_rod("TS_CrystalBot", (0, -1.46, 0), (0, -1.24, 0), 0.095, 0.014, 6, mat_cyan_glow, flat=True),
    ]
    w = join_objects("Weapon_tuning_stave", parts)
    w.location = Vector((5.0, 0.0, 0.0))

    # 4. Weapon_harpoon_bow — heavy subterranean harpoon crossbow with loaded barbed bolt!
    parts = [
        make_box("HB_Stock", (0.10, 0.92, 0.11), mat_wood, loc=(0, -0.34, 0)),
        make_box("HB_Rail", (0.12, 0.74, 0.05), mat_dark_steel, loc=(0.04, -0.44, 0)),
        make_curved_tube("HB_ProdL", [(0.04, -0.76, 0), (0.04, -0.68, 0.30), (0.04, -0.52, 0.56)], [0.036, 0.028, 0.018], 6, mat_iron),
        make_curved_tube("HB_ProdR", [(0.04, -0.76, 0), (0.04, -0.68, -0.30), (0.04, -0.52, -0.56)], [0.036, 0.028, 0.018], 6, mat_iron),
        make_rod("HB_StrL", (0.06, -0.52, 0.54), (0.06, -0.18, 0.0), 0.008, 0.008, 4, mat_rope),
        make_rod("HB_StrR", (0.06, -0.52, -0.54), (0.06, -0.18, 0.0), 0.008, 0.008, 4, mat_rope),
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
        make_box("FG_BladeCore1", (0.20, 0.44, 0.032), mat_obsidian, loc=(0.10, -1.42, 0), rot=(0, 0, math.radians(8))),
        make_box("FG_BladeCore2", (0.16, 0.28, 0.026), mat_obsidian, loc=(0.08, -1.66, 0), rot=(0, 0, math.radians(-18))),
        make_curved_tube("FG_BladeSpine", [(0.02, -1.16, 0), (0.04, -1.38, 0), (0.06, -1.62, 0), (0.04, -1.84, 0)], [0.036, 0.032, 0.026, 0.010], 6, mat_dark_steel),
        make_curved_tube("FG_BladeEdge", [(0.08, -1.20, 0), (0.22, -1.38, 0), (0.23, -1.60, 0), (0.06, -1.85, 0)], [0.016, 0.020, 0.016, 0.006], 5, mat_amber_glow),
        make_curved_tube("FG_Hook", [(-0.02, -1.24, 0), (-0.18, -1.28, 0), (-0.30, -1.20, 0)], [0.038, 0.026, 0.008], 6, mat_iron),
    ]
    w = join_objects("Weapon_fissure_glaive", parts)
    w.location = Vector((12.5, 0.0, 0.0))

    # 5c. Weapon_runed_waraxe — solid forged twin-bearded dark steel battle-axe with cyan rune core!
    parts = [
        make_rod("RW_Shaft", (0, 0.44, 0), (0, -1.14, 0), 0.032, 0.038, 8, mat_wood),
        make_rod("RW_Pommel", (0, 0.50, 0), (0, 0.40, 0), 0.050, 0.040, 8, mat_brass),
        make_rod("RW_Collar", (0, -0.82, 0), (0, -1.14, 0), 0.058, 0.054, 8, mat_dark_steel),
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
    # HELMS (Tailored lathe-sculpted helms & hoods — ZERO rock-shard balls!)
    # Fitted to DEF-head (z = 0.02..0.28, head radius ~ 0.115..0.135)
    # =========================================================================

    # 6. Helm_miners_hood — sleek tailored frontier canvas hood/cowl framing the face cleanly
    parts = [
        make_lathe_shell(
            "MH_Cowl",
            [(0.142, 0.01), (0.140, 0.09), (0.138, 0.175), (0.118, 0.235), (0.060, 0.270), (0.008, 0.278)],
            segments=16, ang_start=-math.radians(48), ang_end=math.radians(228),
            scale_xy=(0.98, 1.12), thickness=0.016, mat=mat_hood_cloth, loc=(0, 0.02, 0.0),
        ),
        make_curved_tube(
            "MH_Rim",
            [(-0.115, -0.075, 0.02), (-0.132, -0.115, 0.14), (0.0, -0.135, 0.255), (0.132, -0.115, 0.14), (0.115, -0.075, 0.02)],
            [0.024, 0.028, 0.032, 0.028, 0.024], 8, mat_leather,
        ),
        make_lathe_shell(
            "MH_Collar",
            [(0.165, -0.035), (0.142, 0.025)],
            segments=16, scale_xy=(1.04, 0.98), thickness=0.016, mat=mat_hood_cloth, loc=(0, 0.01, 0.0),
        ),
    ]
    h = join_objects("Helm_miners_hood", parts)
    h.location = Vector((0.0, 3.0, 0.0))

    # 7. Helm_lamp_helm — smooth riveted iron sallet/brodie helm with clean brim & brass headlamp!
    parts = [
        make_lathe_shell(
            "LH_Dome",
            [(0.195, 0.115), (0.146, 0.132), (0.138, 0.185), (0.118, 0.238), (0.068, 0.272), (0.010, 0.282)],
            segments=20, scale_xy=(0.98, 1.08), thickness=0.015, mat=mat_iron, loc=(0, 0.0, 0.0), cap_top=True,
        ),
        make_lathe_shell(
            "LH_Band",
            [(0.146, 0.136), (0.144, 0.166)],
            segments=20, scale_xy=(0.99, 1.09), thickness=0.010, mat=mat_brass, loc=(0, 0.0, 0.0),
        ),
        make_rod("LH_LampBody", (0, -0.138, 0.185), (0, -0.205, 0.185), 0.046, 0.042, 12, mat_brass),
        make_rod("LH_LampLens", (0, -0.198, 0.185), (0, -0.218, 0.185), 0.036, 0.032, 12, mat_amber_glow),
    ]
    h = join_objects("Helm_lamp_helm", parts)
    h.location = Vector((2.5, 3.0, 0.0))

    # 8. Helm_chalk_mask — fitted dark-iron skullcap + carved pale-limestone faceplate & swept horns!
    parts = [
        make_lathe_shell(
            "CM_Cap",
            [(0.134, 0.075), (0.138, 0.165), (0.116, 0.232), (0.062, 0.268), (0.010, 0.278)],
            segments=18, scale_xy=(0.96, 1.05), thickness=0.014, mat=mat_dark_steel, loc=(0, 0.01, 0.0), cap_top=True,
        ),
        # Sculpted angular pale-limestone mask plate over the face (-Y arc!)
        make_lathe_shell(
            "CM_Mask",
            [(0.070, 0.030), (0.128, 0.080), (0.142, 0.165), (0.130, 0.228)],
            segments=12, ang_start=-math.radians(150), ang_end=-math.radians(30),
            scale_xy=(0.98, 1.06), thickness=0.016, mat=mat_chalk, loc=(0, -0.008, 0.0), front_ridge=0.022,
        ),
        make_curved_tube("CM_HornL", [(0.095, -0.03, 0.22), (0.175, 0.01, 0.31), (0.185, 0.05, 0.41)], [0.030, 0.020, 0.006], 8, mat_chalk),
        make_curved_tube("CM_HornR", [(-0.095, -0.03, 0.22), (-0.175, 0.01, 0.31), (-0.185, 0.05, 0.41)], [0.030, 0.020, 0.006], 8, mat_chalk),
        make_rod("CM_Crest", (0, -0.04, 0.25), (0, 0.02, 0.38), 0.024, 0.005, 6, mat_cyan_glow, flat=True),
        make_box("CM_EyeL", (0.046, 0.020, 0.018), mat_cyan_glow, loc=(0.048, -0.148, 0.148)),
        make_box("CM_EyeR", (0.046, 0.020, 0.018), mat_cyan_glow, loc=(-0.048, -0.148, 0.148)),
    ]
    h = join_objects("Helm_chalk_mask", parts)
    h.location = Vector((5.0, 3.0, 0.0))

    # 8b. Helm_verdigris_diving_helm — sleek proportioned riveted deep-stratum bronze diving bell (NOT a giant balloon!)
    parts = [
        make_lathe_shell(
            "VD_Bell",
            [(0.156, 0.020), (0.144, 0.065), (0.146, 0.145), (0.132, 0.215), (0.088, 0.262), (0.014, 0.280)],
            segments=20, scale_xy=(0.98, 1.02), thickness=0.014, mat=mat_verdigris, loc=(0, 0.0, 0.0), cap_top=True,
        ),
        make_lathe_shell(
            "VD_NeckFlange",
            [(0.178, 0.015), (0.162, 0.055)],
            segments=20, scale_xy=(1.02, 0.98), thickness=0.014, mat=mat_brass, loc=(0, 0.0, 0.0),
        ),
        make_rod("VD_PortFrame", (0, -0.125, 0.148), (0, -0.176, 0.148), 0.078, 0.074, 14, mat_brass),
        make_rod("VD_PortGlass", (0, -0.162, 0.148), (0, -0.184, 0.148), 0.060, 0.056, 14, mat_amber_glow),
        make_rod("VD_GrillH", (-0.068, -0.188, 0.148), (0.068, -0.188, 0.148), 0.009, 0.009, 6, mat_dark_steel),
        make_rod("VD_GrillV", (0, -0.188, 0.082), (0, -0.188, 0.214), 0.009, 0.009, 6, mat_dark_steel),
        make_rod("VD_ValveL", (0.132, 0.0, 0.142), (0.172, 0.0, 0.142), 0.038, 0.034, 10, mat_brass),
        make_rod("VD_ValveR", (-0.132, 0.0, 0.142), (-0.172, 0.0, 0.142), 0.038, 0.034, 10, mat_brass),
        make_rod("VD_TopValve", (0, 0.0, 0.268), (0, 0.0, 0.315), 0.036, 0.026, 10, mat_brass),
    ]
    h = join_objects("Helm_verdigris_diving_helm", parts)
    h.location = Vector((7.5, 3.0, 0.0))

    # 8c. Helm_ossuary_crown — graceful bone crown circlet with swept spires & emerald brow gem!
    parts = [
        make_lathe_shell(
            "OC_Band",
            [(0.130, 0.165), (0.134, 0.210)],
            segments=18, scale_xy=(0.98, 1.06), thickness=0.014, mat=mat_bone, loc=(0, 0.0, 0.0),
        ),
        make_curved_tube("OC_SpireC", [(0, -0.135, 0.195), (0, -0.155, 0.305), (0, -0.125, 0.405)], [0.028, 0.018, 0.005], 6, mat_bone),
        make_curved_tube("OC_SpireL1", [(0.088, -0.10, 0.190), (0.130, -0.115, 0.285), (0.145, -0.095, 0.365)], [0.024, 0.015, 0.005], 6, mat_bone),
        make_curved_tube("OC_SpireR1", [(-0.088, -0.10, 0.190), (-0.130, -0.115, 0.285), (-0.145, -0.095, 0.365)], [0.024, 0.015, 0.005], 6, mat_bone),
        make_curved_tube("OC_SpireL2", [(0.122, 0.03, 0.190), (0.168, 0.045, 0.270), (0.175, 0.055, 0.325)], [0.022, 0.014, 0.005], 6, mat_bone),
        make_curved_tube("OC_SpireR2", [(-0.122, 0.03, 0.190), (-0.168, 0.045, 0.270), (-0.175, 0.055, 0.325)], [0.022, 0.014, 0.005], 6, mat_bone),
        make_rod("OC_BrowGem", (0, -0.145, 0.165), (0, -0.145, 0.240), 0.028, 0.008, 6, mat_emerald_glow, flat=True),
    ]
    h = join_objects("Helm_ossuary_crown", parts)
    h.location = Vector((10.0, 3.0, 0.0))

    # 8d. Helm_surveyor_tricorne — tailored wide-brim leather frontier tricorne with solid upturned 3-point brim & brass goggles!
    tricorne_brim = make_lathe_shell(
        "ST_BrimSolid",
        [(0.128, 0.140), (0.182, 0.145), (0.242, 0.172)],
        segments=24, scale_xy=(1.02, 1.12), thickness=0.014, mat=mat_leather, loc=(0, 0.0, 0.0),
    )
    # Sculpt authentic 3-point upturned tricorne curl on outer brim vertices!
    for v in tricorne_brim.data.vertices:
        rr = math.hypot(v.co.x, v.co.y)
        if rr > 0.155:
            ang = math.atan2(v.co.y, v.co.x)
            curl = max(0.0, math.sin(ang * 3.0 + math.pi * 0.5))
            v.co.z += 0.048 * curl * ((rr - 0.155) / 0.10)
    tricorne_brim.data.update()
    parts = [
        make_lathe_shell(
            "ST_Crown",
            [(0.136, 0.125), (0.132, 0.210), (0.114, 0.268), (0.010, 0.275)],
            segments=20, scale_xy=(0.98, 1.08), thickness=0.012, mat=mat_leather, loc=(0, 0.0, 0.0), cap_top=True,
        ),
        tricorne_brim,
        make_lathe_shell(
            "ST_Band",
            [(0.140, 0.150), (0.138, 0.180)],
            segments=20, scale_xy=(0.99, 1.09), thickness=0.008, mat=mat_brass, loc=(0, 0.0, 0.0),
        ),
        make_rod("ST_GogL", (0.055, -0.128, 0.190), (0.055, -0.175, 0.190), 0.036, 0.034, 10, mat_brass),
        make_rod("ST_GogR", (-0.055, -0.128, 0.190), (-0.055, -0.175, 0.190), 0.036, 0.034, 10, mat_brass),
        make_rod("ST_LensL", (0.055, -0.170, 0.190), (0.055, -0.182, 0.190), 0.026, 0.024, 10, mat_cyan_glow),
        make_rod("ST_LensR", (-0.055, -0.170, 0.190), (-0.055, -0.182, 0.190), 0.026, 0.024, 10, mat_cyan_glow),
    ]
    h = join_objects("Helm_surveyor_tricorne", parts)
    h.location = Vector((12.5, 3.0, 0.0))

    # =========================================================================
    # CHEST ARMOR & ARTICULATED PAULDRONS (Fitted anatomical shells — ZERO balls!)
    # =========================================================================

    # 9. Chest_padded_vest — tailored leather expedition vest, bandolier & slim shoulder caps
    parts = make_cuirass_shell("PV", mat_leather, mat_brass, slim=0.96, front_ridge=0.010)
    parts += make_layered_pauldron("PV_PL", +1, mat_leather, mat_brass, style="light")
    parts += make_layered_pauldron("PV_PR", -1, mat_leather, mat_brass, style="light")
    parts += [
        make_curved_tube("PV_Strap", [(-0.15, -0.10, 0.16), (-0.03, -0.175, 0.02), (0.14, -0.145, -0.14)], [0.028, 0.030, 0.028], 6, mat_hood_cloth),
        make_box("PV_Buckle", (0.068, 0.032, 0.068), mat_brass, loc=(-0.03, -0.182, 0.02)),
    ]
    c = join_objects("Chest_padded_vest", parts)
    c.location = Vector((0.0, 6.0, 0.0))

    # 10. Chest_shoring_plate — contoured dark-iron breastplate with crisp brass trim & layered steel pauldrons!
    parts = make_cuirass_shell("SP", mat_iron, mat_brass, slim=1.02, front_ridge=0.032)
    parts += make_layered_pauldron("SP_PL", +1, mat_dark_steel, mat_brass, style="plate")
    parts += make_layered_pauldron("SP_PR", -1, mat_dark_steel, mat_brass, style="plate")
    c = join_objects("Chest_shoring_plate", parts)
    c.location = Vector((2.5, 6.0, 0.0))

    # 11. Chest_strata_cuirass — sculpted pale-stone relic breastplate with dark-steel pauldrons & glowing cyan chest prism!
    parts = make_cuirass_shell("SC", mat_stone, mat_dark_steel, slim=1.04, front_ridge=0.036)
    parts += make_layered_pauldron("SC_PL", +1, mat_stone, mat_dark_steel, style="heavy")
    parts += make_layered_pauldron("SC_PR", -1, mat_stone, mat_dark_steel, style="heavy")
    parts += [
        make_rod("SC_Heart", (0, -0.175, 0.01), (0, -0.185, 0.145), 0.052, 0.010, 6, mat_cyan_glow, flat=True),
        make_rod("SC_SpikeL", (0.24, 0.01, 0.19), (0.33, 0.02, 0.34), 0.030, 0.006, 6, mat_cyan_glow, flat=True),
        make_rod("SC_SpikeR", (-0.24, 0.01, 0.19), (-0.33, 0.02, 0.34), 0.030, 0.006, 6, mat_cyan_glow, flat=True),
    ]
    c = join_objects("Chest_strata_cuirass", parts)
    c.location = Vector((5.0, 6.0, 0.0))

    # 11b. Chest_archivist_mantle — tailored deep-indigo scholarly mantle with high collar, brass astrolabe & slim shoulder capes!
    parts = make_cuirass_shell("AM", mat_archivist_cloth, mat_brass, slim=0.98, front_ridge=0.012)
    parts += make_layered_pauldron("AM_PL", +1, mat_archivist_cloth, mat_brass, style="light")
    parts += make_layered_pauldron("AM_PR", -1, mat_archivist_cloth, mat_brass, style="light")
    parts += [
        make_lathe_shell(
            "AM_HighCollar",
            [(0.145, 0.155), (0.165, 0.255)],
            segments=12, ang_start=-math.radians(15), ang_end=math.radians(195),
            scale_xy=(1.04, 0.92), thickness=0.014, mat=mat_archivist_cloth, loc=(0, 0.015, 0.0),
        ),
        make_rod("AM_Astrolabe", (0, -0.172, 0.075), (0, -0.198, 0.075), 0.056, 0.054, 12, mat_brass),
        make_rod("AM_Gem", (0, -0.192, 0.075), (0, -0.210, 0.075), 0.030, 0.026, 8, mat_cyan_glow),
    ]
    c = join_objects("Chest_archivist_mantle", parts)
    c.location = Vector((7.5, 6.0, 0.0))

    # 11c. Chest_dredger_harness — sleek contoured verdigris-bronze deep-pressure cuirass, articulated pauldrons & compact brass dive tanks!
    parts = make_cuirass_shell("DH", mat_verdigris, mat_brass, slim=1.04, front_ridge=0.026)
    parts += make_layered_pauldron("DH_PL", +1, mat_verdigris, mat_brass, style="heavy")
    parts += make_layered_pauldron("DH_PR", -1, mat_verdigris, mat_brass, style="heavy")
    parts += [
        # Compact twin brass pressure cylinders tucked neatly against the upper back (NOT huge floating barrels!)
        make_rod("DH_TankL", (0.088, 0.165, -0.08), (0.088, 0.165, 0.165), 0.056, 0.054, 12, mat_brass),
        make_rod("DH_TankR", (-0.088, 0.165, -0.08), (-0.088, 0.165, 0.165), 0.056, 0.054, 12, mat_brass),
        make_rod("DH_Pipe", (-0.088, 0.165, 0.135), (0.088, 0.165, 0.135), 0.018, 0.018, 8, mat_iron),
        make_rod("DH_Gauge", (0, -0.175, 0.065), (0, -0.205, 0.065), 0.050, 0.048, 12, mat_amber_glow),
    ]
    c = join_objects("Chest_dredger_harness", parts)
    c.location = Vector((10.0, 6.0, 0.0))

    # 11d. Chest_stalker_carapace — contoured calcified bone-plate cuirass with sculpted rib plates, sleek pauldrons & swept shoulder tusks!
    parts = make_cuirass_shell("SK", mat_bone, mat_dark_steel, slim=1.00, front_ridge=0.032)
    parts += make_layered_pauldron("SK_PL", +1, mat_bone, mat_dark_steel, style="plate")
    parts += make_layered_pauldron("SK_PR", -1, mat_bone, mat_dark_steel, style="plate")
    parts += [
        make_curved_tube("SK_Rib1", [(-0.18, -0.07, 0.11), (0.0, -0.182, 0.085), (0.18, -0.07, 0.11)], [0.022, 0.028, 0.022], 6, mat_bone),
        make_curved_tube("SK_Rib2", [(-0.17, -0.07, 0.01), (0.0, -0.176, -0.015), (0.17, -0.07, 0.01)], [0.020, 0.026, 0.020], 6, mat_bone),
        make_curved_tube("SK_TuskL", [(0.22, 0.0, 0.18), (0.32, -0.06, 0.27), (0.35, -0.14, 0.37)], [0.030, 0.020, 0.006], 6, mat_bone),
        make_curved_tube("SK_TuskR", [(-0.22, 0.0, 0.18), (-0.32, -0.06, 0.27), (-0.35, -0.14, 0.37)], [0.030, 0.020, 0.006], 6, mat_bone),
        make_rod("SK_Marrow", (0, -0.175, 0.03), (0, -0.190, 0.135), 0.036, 0.012, 6, mat_emerald_glow, flat=True),
    ]
    c = join_objects("Chest_stalker_carapace", parts)
    c.location = Vector((12.5, 6.0, 0.0))

    # =========================================================================
    # GLOVES & BOOTS (Tapered anatomical vambraces & sculpted shin greaves!)
    # =========================================================================
    parts = [
        make_lathe_shell("RW_Wrap", [(0.076, 0.05), (0.072, 0.14), (0.064, 0.23)], segments=14, thickness=0.010, mat=mat_rope),
        make_lathe_shell("RW_Band", [(0.080, 0.11), (0.078, 0.155)], segments=14, thickness=0.008, mat=mat_leather),
    ]
    g = join_objects("Glove_rope_wraps", parts)
    g.location = Vector((0.0, 9.0, 0.0))

    parts = [
        make_lathe_shell("RG_Vambrace", [(0.084, 0.045), (0.078, 0.15), (0.068, 0.245)], segments=14, thickness=0.012, mat=mat_dark_steel),
        make_lathe_shell("RG_Cuff", [(0.094, 0.045), (0.088, 0.085)], segments=14, thickness=0.010, mat=mat_brass),
    ]
    g = join_objects("Glove_riveted_grips", parts)
    g.location = Vector((2.5, 9.0, 0.0))

    parts = [
        make_lathe_shell("HB_Greave", [(0.090, 0.11), (0.084, 0.25), (0.078, 0.39)], segments=14, thickness=0.012, mat=mat_leather),
        make_lathe_shell("HB_Knee", [(0.098, 0.08), (0.094, 0.145)], segments=12, ang_start=-math.radians(150), ang_end=-math.radians(30), thickness=0.012, mat=mat_iron),
    ]
    b = join_objects("Boot_hobnail_boots", parts)
    b.location = Vector((5.0, 9.0, 0.0))

    parts = [
        make_lathe_shell("SR_Greave", [(0.088, 0.095), (0.082, 0.25), (0.076, 0.39)], segments=14, thickness=0.012, mat=mat_dark_steel),
        make_lathe_shell("SR_Trim", [(0.095, 0.095), (0.092, 0.140)], segments=14, thickness=0.010, mat=mat_brass),
        make_box("SR_Spur", (0.032, 0.070, 0.032), mat_cyan_glow, loc=(0, 0.072, 0.34)),
    ]
    b = join_objects("Boot_shaft_runners", parts)
    b.location = Vector((7.5, 9.0, 0.0))

    parts = [
        make_lathe_shell("CG_Vambrace", [(0.086, 0.040), (0.080, 0.15), (0.070, 0.255)], segments=14, thickness=0.012, mat=mat_dark_steel),
        make_lathe_shell("CG_Cuff", [(0.096, 0.040), (0.090, 0.085)], segments=14, thickness=0.012, mat=mat_stone),
        make_rod("CG_Shard1", (0.068, 0.0, 0.11), (0.142, 0.01, 0.21), 0.026, 0.005, 6, mat_cyan_glow, flat=True),
        make_rod("CG_Shard2", (-0.068, 0.01, 0.10), (-0.135, 0.02, 0.19), 0.022, 0.005, 6, mat_cyan_glow, flat=True),
    ]
    g = join_objects("Glove_crystal_gauntlets", parts)
    g.location = Vector((10.0, 9.0, 0.0))

    parts = [
        make_lathe_shell("DG_Greave", [(0.094, 0.085), (0.088, 0.24), (0.082, 0.395)], segments=14, thickness=0.014, mat=mat_verdigris),
        make_lathe_shell("DG_KneeFlange", [(0.106, 0.075), (0.100, 0.145)], segments=14, thickness=0.012, mat=mat_brass),
        make_lathe_shell("DG_AnkleRing", [(0.092, 0.335), (0.094, 0.390)], segments=14, thickness=0.010, mat=mat_brass),
    ]
    b = join_objects("Boot_dredger_greaves", parts)
    b.location = Vector((12.5, 9.0, 0.0))

    out_path = os.path.join(ROOT_DIR, "game", "assets", "models", "equipment_kit.glb")
    export_glb(out_path)


if __name__ == "__main__":
    build_equipment()
