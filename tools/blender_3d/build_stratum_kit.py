#!/usr/bin/env python3
"""
Upgraded Sculpted 3D Stratum I Ruined Cliffside Castle Kit (Blender 5.3).
Includes all original Stratum I props PLUS overgrown ruined-castle architecture:
  - CarvedPillar, BrokenPillar
  - MegalithArch, CliffBridge, CliffLedge, CastlePassage
  - CastleButtressWall, CastleWindowWall (see-through Gothic arches!), BreachedWall (collapsed vista gap!)
  - GnarledRoots, OvergrownVines, MossyFernClump
  - WallWaterSpout, QuartzCluster, StoneRubble, AncientBrazier
  - DistantRuinedTower (atmospheric exterior keep silhouette beyond broken walls!)

Every prop's local origin is baked cleanly to (0, 0, 0) at floor height Z = 0.0.

Run:
    blender --background --python tools/blender_3d/build_stratum_kit.py
"""

import math
import os
import random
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
    make_tapered_limb,
    make_curved_tube,
    make_rock_shard,
    apply_box_uv,
    shade_smooth,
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
    # Bake exact world coordinates into mesh vertices so origin sits cleanly at (0, 0, 0)!
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return res


def sculpt_stone_block(
    name: str,
    size_xyz,
    subdiv: int = 3,
    roughness_amp: float = 0.08,
    flatten_top: bool = False,
    mat: bpy.types.Material = None,
    seed: int = 11,
    uv_scale: float = 0.45,
) -> bpy.types.Object:
    """Creates a subdivided rock/masonry block displaced with deterministic stratified noise."""
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)

    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=subdiv, use_grid_fill=True)

    sx, sy, sz = size_xyz
    rng = random.Random(seed)
    ph1 = rng.uniform(0, math.tau)
    ph2 = rng.uniform(0, math.tau)

    for v in bm.verts:
        px = v.co.x * sx
        py = v.co.y * sy
        pz = v.co.z * sz

        strata = math.sin(pz * 3.8 + ph1) * 0.55 + math.sin(pz * 8.5 + px * 1.4) * 0.25
        chip = math.sin(px * 2.9 + py * 2.3 + ph2) * math.cos(pz * 2.1 - px * 1.7)
        d = (strata * 0.55 + chip * 0.45) * roughness_amp

        is_top = v.co.z > 0.46
        if flatten_top and is_top:
            pz += d * 0.14
        else:
            taper = 1.0 - max(0.0, -v.co.z) * 0.18 if flatten_top else 1.0
            px = px * taper + (1.0 if px >= 0 else -1.0) * d
            py = py * taper + (1.0 if py >= 0 else -1.0) * d
            pz += d * 0.35

        v.co = Vector((px, py, pz))

    bm.to_mesh(mesh)
    bm.free()
    apply_box_uv(obj, uv_scale)
    shade_smooth(obj)
    if mat:
        obj.data.materials.append(mat)
    return obj


def make_plank(name: str, size_xyz, mat: bpy.types.Material) -> bpy.types.Object:
    """Crisp flat-shaded weathered timber plank/beam (sharp medieval carpentry, never pillowy)."""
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
    apply_box_uv(obj, 1.2)
    for poly in obj.data.polygons:
        poly.use_smooth = False
    if mat:
        obj.data.materials.append(mat)
    return obj


def make_rod(name: str, p0, p1, r0: float, r1: float, segments: int = 6, mat: bpy.types.Material = None) -> bpy.types.Object:
    return make_curved_tube(name, [p0, p1], [r0, r1], segments=segments, mat=mat)


def make_leaf_frond(
    name: str,
    length: float,
    width: float,
    arch: float,
    mat: bpy.types.Material,
    seed: int = 1,
) -> bpy.types.Object:
    """Sculpts an arched organic subterranean fern/ivy frond blade with gentle twist."""
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    segs = 6
    rng = random.Random(seed)
    twist = rng.uniform(-0.22, 0.22)
    rings = []
    for i in range(segs + 1):
        t = float(i) / float(segs)
        # Tapered leaf silhouette: narrow stem -> broad mid-frond -> pointed tip
        w = width * math.sin(math.pow(t, 0.72) * math.pi) * (1.0 - 0.12 * t)
        w = max(0.006, w)
        y = t * length
        z = math.sin(t * math.pi * 0.85) * arch - (t * t) * arch * 0.42
        c = math.cos(twist * t)
        s = math.sin(twist * t)
        vl = bm.verts.new((-w * c, y, z - w * s))
        vm = bm.verts.new((0.0, y, z + 0.014 * (1.0 - t)))
        vr = bm.verts.new((w * c, y, z + w * s))
        rings.append((vl, vm, vr))
    for i in range(segs):
        l0, m0, r0 = rings[i]
        l1, m1, r1 = rings[i + 1]
        bm.faces.new((l0, m0, m1, l1))
        bm.faces.new((m0, r0, r1, m1))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(mesh)
    bm.free()
    apply_box_uv(obj, 1.5)
    shade_smooth(obj)
    obj.data.materials.append(mat)
    return obj


def build_kit() -> None:
    reset_scene()
    tex_dir = os.path.join(ROOT_DIR, "game", "assets", "textures")

    mat_stone = load_pbr_material(
        "StratumStone",
        tex_dir,
        stem="stone_pillar",
        base_color=(0.86, 0.83, 0.78, 1.0),
        metallic=0.02,
        roughness=0.84,
        uv_scale=0.55,
    )
    mat_flagstone = load_pbr_material(
        "StratumFlagstone",
        tex_dir,
        stem="stone_flagstone",
        base_color=(0.90, 0.86, 0.79, 1.0),
        metallic=0.02,
        roughness=0.82,
        uv_scale=0.42,
    )
    mat_damp_stone = load_pbr_material(
        "DampMossStone",
        tex_dir,
        stem="stone_pillar",
        base_color=(0.54, 0.60, 0.52, 1.0),
        metallic=0.02,
        roughness=0.76,
        uv_scale=0.55,
    )
    mat_crystal = load_pbr_material(
        "PhosphorQuartz",
        tex_dir,
        base_color=(0.45, 0.90, 1.0, 1.0),
        metallic=0.12,
        roughness=0.16,
        emission_color=(0.24, 0.86, 1.0, 1.0),
        emission_strength=2.3,
    )
    mat_brazier_iron = load_pbr_material(
        "BrazierIron",
        tex_dir,
        stem="delver_plate",
        base_color=(0.30, 0.28, 0.26, 1.0),
        metallic=0.75,
        roughness=0.48,
    )
    mat_ember = load_pbr_material(
        "BrazierEmber",
        tex_dir,
        base_color=(1.0, 0.64, 0.22, 1.0),
        metallic=0.0,
        roughness=0.3,
        emission_color=(1.0, 0.56, 0.16, 1.0),
        emission_strength=6.5,
    )
    # Rich dark-fantasy overgrown root bark, damp moss, and lush subterranean fern/ivy foliage
    mat_root_bark = load_pbr_material(
        "AncientRootBark",
        tex_dir,
        base_color=(0.25, 0.17, 0.11, 1.0),
        metallic=0.0,
        roughness=0.90,
    )
    mat_moss_foliage = load_pbr_material(
        "RuinMossFoliage",
        tex_dir,
        base_color=(0.13, 0.30, 0.14, 1.0),
        metallic=0.0,
        roughness=0.80,
    )
    mat_fern_foliage = load_pbr_material(
        "RuinFernFoliage",
        tex_dir,
        base_color=(0.19, 0.42, 0.18, 1.0),
        metallic=0.0,
        roughness=0.72,
    )
    mat_distant_keep = load_pbr_material(
        "DistantKeepStone",
        tex_dir,
        stem="stone_pillar",
        base_color=(0.34, 0.40, 0.48, 1.0),
        metallic=0.02,
        roughness=0.92,
        uv_scale=0.28,
    )
    mat_dark_wood = load_pbr_material(
        "AncientDarkOak",
        tex_dir,
        base_color=(0.20, 0.13, 0.08, 1.0),
        metallic=0.0,
        roughness=0.86,
    )
    mat_aged_wood = load_pbr_material(
        "AgedTimber",
        tex_dir,
        base_color=(0.30, 0.21, 0.13, 1.0),
        metallic=0.0,
        roughness=0.84,
    )
    mat_rust_iron = load_pbr_material(
        "RustedCastleIron",
        tex_dir,
        base_color=(0.22, 0.18, 0.16, 1.0),
        metallic=0.76,
        roughness=0.56,
    )
    mat_banner_crimson = load_pbr_material(
        "BannerCrimson",
        tex_dir,
        base_color=(0.44, 0.11, 0.12, 1.0),
        metallic=0.0,
        roughness=0.92,
    )
    mat_banner_slate = load_pbr_material(
        "BannerSlate",
        tex_dir,
        base_color=(0.14, 0.24, 0.30, 1.0),
        metallic=0.0,
        roughness=0.92,
    )
    mat_parchment = load_pbr_material(
        "DustyParchment",
        tex_dir,
        base_color=(0.70, 0.63, 0.48, 1.0),
        metallic=0.0,
        roughness=0.84,
    )
    mat_soil_moss = load_pbr_material(
        "MossyEarth",
        tex_dir,
        base_color=(0.15, 0.19, 0.11, 1.0),
        metallic=0.0,
        roughness=0.95,
    )
    mat_crystal_giant = load_pbr_material(
        "GiantPhosphorCrystal",
        tex_dir,
        base_color=(0.16, 0.72, 0.90, 1.0),
        metallic=0.16,
        roughness=0.14,
        emission_color=(0.10, 0.68, 0.92, 1.0),
        emission_strength=1.35,
    )

    # 1. CarvedPillar — stepped weathered plinth, recessed relief shaft, chipped capital
    pillar_parts = []
    p1 = sculpt_stone_block("PlinthBase", (1.42, 1.42, 0.34), subdiv=2, roughness_amp=0.04, mat=mat_flagstone, seed=1)
    p1.location = Vector((0, 0, 0.17))
    pillar_parts.append(p1)
    p2 = sculpt_stone_block("PlinthStep", (1.18, 1.18, 0.26), subdiv=2, roughness_amp=0.035, mat=mat_stone, seed=2)
    p2.location = Vector((0, 0, 0.46))
    pillar_parts.append(p2)
    shaft = sculpt_stone_block("Shaft", (0.92, 0.92, 2.85), subdiv=3, roughness_amp=0.045, mat=mat_stone, seed=3)
    shaft.location = Vector((0, 0, 1.98))
    pillar_parts.append(shaft)
    for idx, bz in enumerate((1.05, 1.95, 2.80)):
        band = sculpt_stone_block(f"Band_{idx}", (1.08, 1.08, 0.18), subdiv=2, roughness_amp=0.03, mat=mat_flagstone, seed=10 + idx)
        band.location = Vector((0, 0, bz))
        pillar_parts.append(band)
    cap1 = sculpt_stone_block("CapLower", (1.20, 1.20, 0.24), subdiv=2, roughness_amp=0.035, mat=mat_stone, seed=4)
    cap1.location = Vector((0, 0, 3.45))
    pillar_parts.append(cap1)
    cap2 = sculpt_stone_block("CapTop", (1.44, 1.44, 0.32), subdiv=2, roughness_amp=0.045, mat=mat_flagstone, seed=5)
    cap2.location = Vector((0, 0, 3.72))
    pillar_parts.append(cap2)
    pillar = join_objects("CarvedPillar", pillar_parts)
    pillar.location = Vector((0.0, 0.0, 0.0))

    # 2. MegalithArch — monumental ancient weathered archway with recessed voussoirs
    arch_parts = []
    for sgn in (-1.0, 1.0):
        col = sculpt_stone_block(f"ArchCol_{sgn}", (0.94, 1.02, 2.95), subdiv=3, roughness_amp=0.05, mat=mat_stone, seed=20 + int(sgn))
        col.location = Vector((sgn * 2.15, 0.0, 1.48))
        arch_parts.append(col)
        base = sculpt_stone_block(f"ArchBase_{sgn}", (1.28, 1.30, 0.42), subdiv=2, roughness_amp=0.04, mat=mat_flagstone, seed=25 + int(sgn))
        base.location = Vector((sgn * 2.15, 0.0, 0.21))
        arch_parts.append(base)
        cap = sculpt_stone_block(f"ArchCap_{sgn}", (1.24, 1.26, 0.34), subdiv=2, roughness_amp=0.04, mat=mat_stone, seed=30 + int(sgn))
        cap.location = Vector((sgn * 2.15, 0.0, 3.04))
        arch_parts.append(cap)
    num_stones = 11
    arch_radius = 2.10
    arch_center_z = 3.00
    for i in range(num_stones):
        t = (i + 0.5) / float(num_stones)
        angle = math.pi * t
        vx = math.cos(angle) * arch_radius
        vz = arch_center_z + math.sin(angle) * (arch_radius * 0.80)
        is_keystone = i == num_stones // 2
        sz = (0.76, 1.06, 0.72) if is_keystone else (0.66, 0.96, 0.56)
        stone = sculpt_stone_block(f"Voussoir_{i}", sz, subdiv=2, roughness_amp=0.04, mat=mat_stone, seed=40 + i)
        stone.location = Vector((vx, 0.0, vz))
        stone.rotation_euler = (0.0, angle - math.pi * 0.5, 0.0)
        arch_parts.append(stone)
    arch = join_objects("MegalithArch", arch_parts)
    arch.location = Vector((8.0, 0.0, 0.0))

    # 3. CliffBridge — sculpted arched stone chasm bridge spanning X: 7.2m long x 4.4m wide, flush at Z = 0.0
    bridge_parts = []
    deck = sculpt_stone_block("BridgeDeck", (7.2, 4.4, 0.80), subdiv=4, roughness_amp=0.025, flatten_top=True, mat=mat_flagstone, seed=61)
    deck.location = Vector((0.0, 0.0, -0.405))
    bridge_parts.append(deck)
    for sgn in (-1.0, 1.0):
        pier = sculpt_stone_block(f"BridgePier_{sgn}", (1.15, 4.1, 4.8), subdiv=3, roughness_amp=0.10, mat=mat_stone, seed=65 + int(sgn))
        pier.location = Vector((sgn * 2.95, 0.0, -2.75))
        bridge_parts.append(pier)
    for ai in range(7):
        t = (ai + 0.5) / 7.0
        ang = math.pi * t
        ax = math.cos(ang) * 2.45
        az = -2.25 + math.sin(ang) * 1.45
        rib = sculpt_stone_block(f"BridgeArchRib_{ai}", (0.78, 4.15, 0.55), subdiv=2, roughness_amp=0.04, mat=mat_stone, seed=80 + ai)
        rib.location = Vector((ax, 0.0, az))
        rib.rotation_euler = (0.0, ang - math.pi * 0.5, 0.0)
        bridge_parts.append(rib)
    curb_blocks = [
        (-2.25, -1.98, 0.28, (1.85, 0.44, 0.56)),
        (0.00,  -2.00, 0.20, (1.90, 0.42, 0.40)),
        (2.25,  -1.98, 0.30, (1.85, 0.44, 0.60)),
        (-2.20,  1.98, 0.30, (1.85, 0.44, 0.60)),
        (0.05,   2.00, 0.19, (1.85, 0.42, 0.38)),
        (2.25,   1.98, 0.27, (1.85, 0.44, 0.54)),
    ]
    for idx, (cx, cy, cz, csz) in enumerate(curb_blocks):
        cb = sculpt_stone_block(f"Curb_{idx}", csz, subdiv=2, roughness_amp=0.04, mat=mat_stone, seed=70 + idx)
        cb.location = Vector((cx, cy, cz))
        bridge_parts.append(cb)
    bridge = join_objects("CliffBridge", bridge_parts)
    bridge.location = Vector((16.0, 0.0, 0.0))

    # 4. CliffLedge — organic fractured cliff rock skirt (3.4m wide flank section, top flush at Z=0.0)
    ledge = sculpt_stone_block("CliffLedge", (1.2, 3.5, 5.2), subdiv=3, roughness_amp=0.14, flatten_top=True, mat=mat_stone, seed=91)
    ledge.location = Vector((26.0, 0.0, -2.6))

    # 5. QuartzCluster — dramatic glowing crystal spires erupting from jagged stone
    crystal_parts = []
    rock_base = sculpt_stone_block("QuartzBase", (0.95, 0.88, 0.32), subdiv=2, roughness_amp=0.07, mat=mat_flagstone, seed=101)
    rock_base.location = Vector((0, 0, 0.12))
    crystal_parts.append(rock_base)
    spires = [
        ((0.0, 0.0, 0.12), (4, -5, 12), 1.35, 0.20),
        ((-0.28, 0.12, 0.10), (-18, -26, 20), 0.92, 0.14),
        ((0.28, -0.10, 0.10), (14, 28, -15), 0.86, 0.135),
        ((0.10, 0.26, 0.08), (-30, 12, 40), 0.64, 0.11),
        ((-0.18, -0.24, 0.08), (26, -16, -30), 0.58, 0.10),
        ((0.36, 0.18, 0.06), (-22, 34, 15), 0.45, 0.085),
    ]
    for i, (loc, rot, length, rad) in enumerate(spires):
        sp = make_tapered_limb(f"CrystalSpire_{i}", length, rad, rad * 0.06, segments=6, mat=mat_crystal)
        sp.location = Vector(loc)
        sp.rotation_euler = (math.radians(rot[0]), math.radians(rot[1]), math.radians(rot[2]))
        for poly in sp.data.polygons:
            poly.use_smooth = False
        crystal_parts.append(sp)
    quartz = join_objects("QuartzCluster", crystal_parts)
    quartz.location = Vector((34.0, 0.0, 0.0))

    # 6. StoneRubble — tumbled fractured blocks & slabs
    rubble_parts = []
    chunks = [
        ((0.0, 0.0, 0.18), (0.68, 0.54, 0.36), (8, -6, 18)),
        ((0.48, 0.28, 0.12), (0.44, 0.38, 0.24), (-12, 14, 48)),
        ((-0.42, 0.24, 0.10), (0.38, 0.30, 0.20), (6, 18, -32)),
        ((0.14, -0.38, 0.08), (0.32, 0.24, 0.16), (-14, -10, 72)),
    ]
    for i, (loc, sz, rot) in enumerate(chunks):
        c = sculpt_stone_block(f"Rubble_{i}", sz, subdiv=2, roughness_amp=0.055, mat=mat_flagstone, seed=120 + i)
        c.location = Vector(loc)
        c.rotation_euler = (math.radians(rot[0]), math.radians(rot[1]), math.radians(rot[2]))
        rubble_parts.append(c)
    rubble = join_objects("StoneRubble", rubble_parts)
    rubble.location = Vector((38.0, 0.0, 0.0))

    # 7. AncientBrazier — weathered iron bowl on carved pedestal with glowing amber embers
    braz_parts = []
    ped = sculpt_stone_block("BrazierPed", (0.64, 0.64, 0.82), subdiv=2, roughness_amp=0.035, mat=mat_stone, seed=131)
    ped.location = Vector((0, 0, 0.41))
    braz_parts.append(ped)
    bowl = make_tapered_limb("BrazierBowl", 0.36, 0.24, 0.46, segments=10, mat=mat_brazier_iron)
    bowl.location = Vector((0, 0, 0.78))
    braz_parts.append(bowl)
    embers = sculpt_stone_block("BrazierEmbers", (0.62, 0.62, 0.20), subdiv=2, roughness_amp=0.06, mat=mat_ember, seed=133)
    embers.location = Vector((0, 0, 1.08))
    braz_parts.append(embers)
    brazier = join_objects("AncientBrazier", braz_parts)
    brazier.location = Vector((42.0, 0.0, 0.0))

    # =========================================================================
    # NEW RUINED CASTLE, OVERGROWTH, WATER & EXTERIOR VISTA PROPS (8..17)
    # =========================================================================

    # 8. BrokenPillar — snapped mid-shaft with jagged fracture + fallen masonry drum beside base
    bp_parts = []
    bp1 = sculpt_stone_block("BP_Base", (1.42, 1.42, 0.34), subdiv=2, roughness_amp=0.045, mat=mat_flagstone, seed=141)
    bp1.location = Vector((0, 0, 0.17))
    bp_parts.append(bp1)
    bp2 = sculpt_stone_block("BP_Step", (1.16, 1.16, 0.26), subdiv=2, roughness_amp=0.04, mat=mat_stone, seed=142)
    bp2.location = Vector((0, 0, 0.46))
    bp_parts.append(bp2)
    bp_sh = sculpt_stone_block("BP_Shaft", (0.90, 0.90, 1.35), subdiv=3, roughness_amp=0.075, mat=mat_damp_stone, seed=143)
    bp_sh.location = Vector((0, 0, 1.24))
    bp_sh.rotation_euler = (math.radians(3.0), math.radians(-4.0), 0.0)
    bp_parts.append(bp_sh)
    bp_jag = make_rock_shard("BP_Fracture", (0.78, 0.72, 0.46), subdiv=2, amp=0.08, mat=mat_stone, seed=144)
    bp_jag.location = Vector((-0.12, 0.08, 1.88))
    bp_parts.append(bp_jag)
    bp_drum = sculpt_stone_block("BP_FallenDrum", (0.86, 0.86, 0.62), subdiv=2, roughness_amp=0.06, mat=mat_stone, seed=145)
    bp_drum.location = Vector((0.82, 0.34, 0.32))
    bp_drum.rotation_euler = (math.radians(78.0), math.radians(15.0), math.radians(34.0))
    bp_parts.append(bp_drum)
    broken_pillar = join_objects("BrokenPillar", bp_parts)
    broken_pillar.location = Vector((46.0, 0.0, 0.0))

    # 9. CastleWindowWall — 3.6m wide x 4.4m tall Gothic ruined castle bay with OPEN SEE-THROUGH WINDOW ARCH!
    # Local X = along wall [-1.8, +1.8], Local Y = wall thickness [-0.48, +0.48], Local Z = [0, 4.4]
    cw_parts = []
    # Low weathered dado/sill below open window (Z = 0.0..1.02)
    sill = sculpt_stone_block("CW_Sill", (3.60, 0.94, 1.02), subdiv=3, roughness_amp=0.045, mat=mat_stone, seed=151)
    sill.location = Vector((0.0, 0.0, 0.51))
    cw_parts.append(sill)
    sill_lip = sculpt_stone_block("CW_SillLip", (2.10, 1.12, 0.18), subdiv=2, roughness_amp=0.03, mat=mat_flagstone, seed=152)
    sill_lip.location = Vector((0.0, 0.0, 1.05))
    cw_parts.append(sill_lip)
    # Flanking Gothic stone window jamb piers (leaving a wide 1.85m open window breach in the center!)
    for sgn in (-1.0, 1.0):
        pier = sculpt_stone_block(f"CW_Pier_{sgn}", (0.88, 1.02, 3.25), subdiv=3, roughness_amp=0.05, mat=mat_stone, seed=155 + int(sgn))
        pier.location = Vector((sgn * 1.36, 0.0, 2.62))
        cw_parts.append(pier)
        # Exterior castle buttress rib
        butt = sculpt_stone_block(f"CW_Butt_{sgn}", (0.48, 0.44, 3.55), subdiv=2, roughness_amp=0.04, mat=mat_damp_stone, seed=160 + int(sgn))
        butt.location = Vector((sgn * 1.56, 0.52, 1.78))
        cw_parts.append(butt)
    # Pointed Gothic arch voussoirs spanning the top of the open window (Z = 3.15..4.20)
    for i in range(7):
        t = (i + 0.5) / 7.0
        ang = math.pi * t
        vx = math.cos(ang) * 0.96
        vz = 3.22 + math.sin(ang) * 0.95
        vs = sculpt_stone_block(f"CW_Arch_{i}", (0.46, 0.96, 0.42), subdiv=2, roughness_amp=0.035, mat=mat_stone, seed=170 + i)
        vs.location = Vector((vx, 0.0, vz))
        vs.rotation_euler = (0.0, ang - math.pi * 0.5, 0.0)
        cw_parts.append(vs)
    # Broken castle merlon / battlement fragments along top cornice
    for mx, mz, msz in [(-1.32, 4.35, (0.95, 0.92, 0.52)), (1.28, 4.42, (0.92, 0.92, 0.62)), (0.0, 4.25, (0.72, 0.88, 0.34))]:
        mer = sculpt_stone_block(f"CW_Merlon_{mx}", msz, subdiv=2, roughness_amp=0.055, mat=mat_flagstone, seed=180 + int(mx * 10))
        mer.location = Vector((mx, 0.0, mz))
        cw_parts.append(mer)
    castle_window = join_objects("CastleWindowWall", cw_parts)
    castle_window.location = Vector((52.0, 0.0, 0.0))

    # 10. BreachedWall — 3.6m wide violently crumbled castle wall opening a huge jagged vista to the outside!
    bw_parts = []
    # Low crumbled foundation stones across the breach (Z = 0.0..0.72 so player sees straight out over the cliff!)
    bw_base = sculpt_stone_block("BW_LowBase", (3.60, 0.96, 0.72), subdiv=3, roughness_amp=0.065, mat=mat_damp_stone, seed=191)
    bw_base.location = Vector((0.0, 0.0, 0.36))
    bw_parts.append(bw_base)
    # Jagged stepped ruined castle wall shoulders on left and right
    left_steps = [
        (-1.42, 0.0, 1.85, (0.78, 0.96, 2.45)),
        (-0.92, 0.0, 1.25, (0.58, 0.92, 1.25)),
        (-1.45, 0.0, 3.35, (0.64, 0.90, 0.85)),
    ]
    right_steps = [
        (1.42, 0.0, 1.75, (0.78, 0.96, 2.25)),
        (0.95, 0.0, 1.15, (0.55, 0.90, 1.05)),
        (1.46, 0.0, 3.10, (0.62, 0.88, 0.75)),
    ]
    for idx, (sx, sy, sz, dim) in enumerate(left_steps + right_steps):
        st = sculpt_stone_block(f"BW_Step_{idx}", dim, subdiv=2, roughness_amp=0.065, mat=mat_stone, seed=195 + idx)
        st.location = Vector((sx, sy, sz))
        bw_parts.append(st)
    # Crumbled rubble spilling inward at base of the breach
    for idx, (rx, ry, rz) in enumerate([(-0.45, -0.52, 0.16), (0.35, -0.44, 0.14), (0.05, 0.42, 0.18)]):
        rb = make_rock_shard(f"BW_Debris_{idx}", (0.55, 0.48, 0.34), subdiv=2, amp=0.05, mat=mat_flagstone, seed=205 + idx)
        rb.location = Vector((rx, ry, rz))
        bw_parts.append(rb)
    breached_wall = join_objects("BreachedWall", bw_parts)
    breached_wall.location = Vector((58.0, 0.0, 0.0))

    # 11. CastleButtressWall — 3.6m wide solid ruined castle wall with Gothic buttresses, cornice & crenellations
    cb_parts = []
    cb_main = sculpt_stone_block("CB_Main", (3.60, 0.94, 3.95), subdiv=3, roughness_amp=0.05, mat=mat_stone, seed=211)
    cb_main.location = Vector((0.0, 0.0, 1.975))
    cb_parts.append(cb_main)
    cb_plinth = sculpt_stone_block("CB_Plinth", (3.62, 1.14, 0.48), subdiv=2, roughness_amp=0.035, mat=mat_damp_stone, seed=212)
    cb_plinth.location = Vector((0.0, 0.0, 0.24))
    cb_parts.append(cb_plinth)
    cb_cornice = sculpt_stone_block("CB_Cornice", (3.62, 1.12, 0.24), subdiv=2, roughness_amp=0.035, mat=mat_flagstone, seed=213)
    cb_cornice.location = Vector((0.0, 0.0, 3.85))
    cb_parts.append(cb_cornice)
    for sgn in (-1.0, 1.0):
        pil = sculpt_stone_block(f"CB_Pilaster_{sgn}", (0.52, 1.24, 3.85), subdiv=2, roughness_amp=0.04, mat=mat_flagstone, seed=215 + int(sgn))
        pil.location = Vector((sgn * 1.48, 0.0, 1.92))
        cb_parts.append(pil)
    # Ruined castle crenellations along top
    for mx, mz, msz in [(-1.25, 4.22, (0.86, 0.90, 0.56)), (0.05, 4.18, (0.78, 0.88, 0.46)), (1.28, 4.26, (0.88, 0.90, 0.62))]:
        mer = sculpt_stone_block(f"CB_Merlon_{mx}", msz, subdiv=2, roughness_amp=0.05, mat=mat_stone, seed=220 + int(mx * 10))
        mer.location = Vector((mx, 0.0, mz))
        cb_parts.append(mer)
    buttress_wall = join_objects("CastleButtressWall", cb_parts)
    buttress_wall.location = Vector((64.0, 0.0, 0.0))

    # 12. CastlePassage — 2.4m long x 4.4m wide flush castle doorway threshold connecting adjacent castle rooms!
    cp_parts = []
    cp_deck = sculpt_stone_block("CP_Deck", (2.50, 4.40, 0.80), subdiv=3, roughness_amp=0.02, flatten_top=True, mat=mat_flagstone, seed=231)
    cp_deck.location = Vector((0.0, 0.0, -0.405))
    cp_parts.append(cp_deck)
    for sgn in (-1.0, 1.0):
        # Thick flanking castle passage cheek walls framing the interior archway
        cheek = sculpt_stone_block(f"CP_Cheek_{sgn}", (2.30, 0.54, 2.85), subdiv=2, roughness_amp=0.045, mat=mat_stone, seed=235 + int(sgn))
        cheek.location = Vector((0.0, sgn * 2.04, 1.42))
        cp_parts.append(cheek)
        # Low worn threshold curb stone
        sub_base = sculpt_stone_block(f"CP_Base_{sgn}", (2.40, 0.68, 0.36), subdiv=2, roughness_amp=0.03, mat=mat_damp_stone, seed=240 + int(sgn))
        sub_base.location = Vector((0.0, sgn * 2.04, 0.18))
        cp_parts.append(sub_base)
    castle_passage = join_objects("CastlePassage", cp_parts)
    castle_passage.location = Vector((70.0, 0.0, 0.0))

    # 13. GnarledRoots — thick twisting ancient roots erupting from walls/floor & snaking across flagstones!
    root_parts = []
    root_paths = [
        ([(0.0, 0.35, 1.85), (0.08, 0.10, 1.15), (-0.12, -0.25, 0.42), (-0.38, -0.95, 0.10), (-0.65, -1.75, 0.04), (-0.82, -2.25, 0.01)],
         [0.14, 0.12, 0.10, 0.075, 0.045, 0.015]),
        ([(0.22, 0.30, 1.45), (0.34, 0.02, 0.78), (0.48, -0.42, 0.22), (0.68, -1.15, 0.08), (0.95, -1.85, 0.02)],
         [0.11, 0.095, 0.075, 0.05, 0.016]),
        ([(-0.18, 0.28, 1.25), (-0.22, -0.05, 0.58), (-0.02, -0.62, 0.14), (0.24, -1.32, 0.05), (0.35, -1.90, 0.015)],
         [0.10, 0.085, 0.065, 0.04, 0.014]),
        ([(0.05, 0.25, 0.85), (-0.32, -0.18, 0.30), (-0.75, -0.65, 0.10), (-1.22, -1.05, 0.02)],
         [0.085, 0.065, 0.042, 0.014]),
    ]
    for i, (pts, rads) in enumerate(root_paths):
        rt = make_curved_tube(f"RootBranch_{i}", pts, rads, segments=7, mat=mat_root_bark, uv_scale=2.2)
        root_parts.append(rt)
    # Mossy tufts clinging to the root knot
    for i, (mx, my, mz, r) in enumerate([(-0.1, -0.1, 0.32, 0.24), (0.28, -0.22, 0.22, 0.20), (-0.35, -0.78, 0.10, 0.18)]):
        m = make_rock_shard(f"RootMoss_{i}", (r * 1.6, r * 1.4, r * 0.75), subdiv=2, amp=0.04, mat=mat_moss_foliage, seed=250 + i)
        m.location = Vector((mx, my, mz))
        root_parts.append(m)
    gnarled_roots = join_objects("GnarledRoots", root_parts)
    gnarled_roots.location = Vector((76.0, 0.0, 0.0))

    # 14. OvergrownVines — wild asymmetric ivy curtains, winding woody tendrils & mossy drapery (facing -Y interior)
    vine_parts = []
    rng_v = random.Random(267)
    # 4 asymmetric sinuous vine runners of widely varied lengths, lateral drift, and thickness
    runner_specs = [
        (-1.28, 3.95, 1.05, 0.38, 0.036),
        (-0.35, 4.05, 2.15, -0.45, 0.028),
        (0.42, 3.80, 0.62, 0.52, 0.040),
        (1.18, 3.92, 1.65, -0.32, 0.030),
    ]
    for vi, (start_x, top_z, bot_z, drift_x, base_r) in enumerate(runner_specs):
        pts = []
        rads = []
        steps = 7
        for s in range(steps):
            u = float(s) / float(steps - 1)
            sway = math.sin(u * math.pi * 1.75 + vi * 1.9) * 0.22 + drift_x * (u ** 1.25)
            out_y = -0.05 - math.sin(u * math.pi) * 0.12 - rng_v.uniform(0.0, 0.05)
            pts.append((start_x + sway, out_y, top_z * (1.0 - u) + bot_z * u))
            rads.append(base_r * (1.0 - 0.62 * u))
        vine_parts.append(make_curved_tube(f"VineStem_{vi}", pts, rads, segments=5, mat=mat_root_bark))
        # Organic clustered mossy tufts & small irregular hanging ivy sprigs (no uniform paddle rows!)
        for s in range(1, steps):
            px, py, pz = pts[s]
            if rng_v.random() < 0.72:
                m_r = rng_v.uniform(0.11, 0.20)
                clump = make_rock_shard(
                    f"VineMoss_{vi}_{s}",
                    (m_r * 1.6, m_r * 0.95, m_r * 1.45),
                    subdiv=2,
                    amp=0.045,
                    mat=mat_moss_foliage,
                    seed=270 + vi * 13 + s,
                )
                clump.location = Vector((px + rng_v.uniform(-0.08, 0.08), py - 0.02, pz))
                vine_parts.append(clump)
            # 2-3 small varied-angle drooping ivy leaflets per cluster
            for li in range(rng_v.randint(2, 3)):
                llen = rng_v.uniform(0.17, 0.27)
                lw = rng_v.uniform(0.065, 0.105)
                fr = make_leaf_frond(
                    f"VineSprig_{vi}_{s}_{li}",
                    llen,
                    lw,
                    rng_v.uniform(0.04, 0.09),
                    mat_fern_foliage if (li % 2 == 0) else mat_moss_foliage,
                    seed=350 + vi * 29 + s * 5 + li,
                )
                fr.location = Vector((px + rng_v.uniform(-0.12, 0.12), py - 0.04, pz + rng_v.uniform(-0.08, 0.08)))
                fr.rotation_euler = (
                    math.radians(rng_v.uniform(-82.0, -42.0)),
                    math.radians(rng_v.uniform(-42.0, 42.0)),
                    math.radians(180.0 + rng_v.uniform(-68.0, 68.0)),
                )
                vine_parts.append(fr)
    # Thick irregular mossy overhang cushions draping along the upper ruined wall crest
    for ci, (cx, cz, csz) in enumerate([
        (-1.15, 3.72, (0.95, 0.56, 0.32)),
        (-0.22, 3.86, (0.78, 0.48, 0.26)),
        (0.55, 3.64, (1.02, 0.58, 0.34)),
        (1.24, 3.78, (0.72, 0.46, 0.28)),
    ]):
        cap = make_rock_shard(f"VineCrown_{ci}", csz, subdiv=2, amp=0.07, mat=mat_moss_foliage, seed=280 + ci)
        cap.location = Vector((cx, -0.06, cz))
        vine_parts.append(cap)
    overgrown_vines = join_objects("OvergrownVines", vine_parts)
    overgrown_vines.location = Vector((82.0, 0.0, 0.0))

    # 15. MossyFernClump — layered radial subterranean fern fronds + mossy stone tuft for floor cracks/corners
    fern_parts = []
    tuft = make_rock_shard("FernMossTuft", (0.52, 0.48, 0.16), subdiv=2, amp=0.03, mat=mat_moss_foliage, seed=290)
    tuft.location = Vector((0.0, 0.0, 0.06))
    fern_parts.append(tuft)
    for fi in range(9):
        ang = math.tau * float(fi) / 9.0 + (fi % 2) * 0.18
        length = 0.68 if (fi % 2 == 0) else 0.48
        arch = 0.36 if (fi % 2 == 0) else 0.24
        fr = make_leaf_frond(f"FernFrond_{fi}", length, 0.16, arch, mat_fern_foliage if (fi % 2 == 0) else mat_moss_foliage, seed=295 + fi)
        fr.location = Vector((0.0, 0.0, 0.08))
        fr.rotation_euler = (math.radians(12.0 if (fi % 2 == 0) else 24.0), 0.0, ang)
        fern_parts.append(fr)
    mossy_fern = join_objects("MossyFernClump", fern_parts)
    mossy_fern.location = Vector((88.0, 0.0, 0.0))

    # 16. WallWaterSpout — carved ancient stone aqueduct drain trough jutting inward from high castle masonry
    ws_parts = []
    ws_back = sculpt_stone_block("WS_Plate", (0.86, 0.26, 0.78), subdiv=2, roughness_amp=0.035, mat=mat_damp_stone, seed=301)
    ws_back.location = Vector((0.0, 0.10, 0.0))
    ws_parts.append(ws_back)
    ws_trough = sculpt_stone_block("WS_Trough", (0.44, 0.85, 0.22), subdiv=2, roughness_amp=0.03, mat=mat_damp_stone, seed=302)
    ws_trough.location = Vector((0.0, -0.34, -0.10))
    ws_trough.rotation_euler = (math.radians(-10.0), 0.0, 0.0)
    ws_parts.append(ws_trough)
    for sgn in (-1.0, 1.0):
        rim = sculpt_stone_block(f"WS_Rim_{sgn}", (0.10, 0.82, 0.18), subdiv=1, roughness_amp=0.02, mat=mat_stone, seed=305 + int(sgn))
        rim.location = Vector((sgn * 0.20, -0.34, 0.04))
        rim.rotation_euler = (math.radians(-10.0), 0.0, 0.0)
        ws_parts.append(rim)
    water_spout = join_objects("WallWaterSpout", ws_parts)
    water_spout.location = Vector((92.0, 0.0, 0.0))

    # 17. DistantRuinedTower — towering cliffside ruined keep silhouette seen OUTSIDE through broken castle walls!
    dt_parts = []
    # Craggy cliff pinnacle rising out of the misty canyon
    cliff = sculpt_stone_block("DT_Cliff", (6.5, 6.5, 16.0), subdiv=3, roughness_amp=0.55, mat=mat_distant_keep, seed=311)
    cliff.location = Vector((0.0, 0.0, -8.0))
    dt_parts.append(cliff)
    # Ruined castle keep body & flanking buttresses
    keep = sculpt_stone_block("DT_Keep", (4.6, 4.6, 11.5), subdiv=3, roughness_amp=0.22, mat=mat_distant_keep, seed=312)
    keep.location = Vector((0.0, 0.0, 5.5))
    dt_parts.append(keep)
    # Jagged shattered crown & broken corner turret reaching into the mist
    for tx, ty, tz, tsz in [
        (-1.6, -1.6, 12.2, (1.6, 1.6, 3.8)),
        (1.6, -1.5, 11.6, (1.5, 1.5, 2.4)),
        (-1.5, 1.6, 13.0, (1.8, 1.8, 5.2)),
        (1.5, 1.5, 11.2, (1.4, 1.4, 1.8)),
    ]:
        tur = sculpt_stone_block(f"DT_Tur_{tx}_{ty}", tsz, subdiv=2, roughness_amp=0.18, mat=mat_distant_keep, seed=315 + int((tx + ty) * 10))
        tur.location = Vector((tx, ty, tz))
        dt_parts.append(tur)
    distant_tower = join_objects("DistantRuinedTower", dt_parts)
    distant_tower.location = Vector((106.0, 0.0, 0.0))

    # 18. RuinedInteriorWall — jagged fallen castle interior partition ruin (2.5m wide, ~2.1m stepping down to rubble)
    riw_parts = []
    riw_tall = sculpt_stone_block("RIW_Tall", (0.95, 0.78, 2.15), subdiv=2, roughness_amp=0.06, mat=mat_stone, seed=331)
    riw_tall.location = Vector((-0.78, 0.0, 1.075))
    riw_parts.append(riw_tall)
    riw_mid = sculpt_stone_block("RIW_Mid", (0.85, 0.74, 1.28), subdiv=2, roughness_amp=0.06, mat=mat_damp_stone, seed=332)
    riw_mid.location = Vector((0.05, 0.02, 0.64))
    riw_parts.append(riw_mid)
    riw_low = sculpt_stone_block("RIW_Low", (0.82, 0.70, 0.62), subdiv=2, roughness_amp=0.05, mat=mat_flagstone, seed=333)
    riw_low.location = Vector((0.82, -0.04, 0.31))
    riw_parts.append(riw_low)
    # Fallen masonry block & mossy crown clinging to the shattered interior partition
    riw_fall = sculpt_stone_block("RIW_Fallen", (0.64, 0.56, 0.42), subdiv=2, roughness_amp=0.04, mat=mat_stone, seed=334)
    riw_fall.location = Vector((0.48, -0.58, 0.21))
    riw_fall.rotation_euler = (math.radians(8.0), math.radians(-12.0), math.radians(24.0))
    riw_parts.append(riw_fall)
    riw_moss = make_rock_shard("RIW_Moss", (0.72, 0.52, 0.24), subdiv=2, amp=0.05, mat=mat_moss_foliage, seed=335)
    riw_moss.location = Vector((-0.68, -0.05, 2.12))
    riw_parts.append(riw_moss)
    riw_moss2 = make_rock_shard("RIW_Moss2", (0.58, 0.46, 0.20), subdiv=2, amp=0.04, mat=mat_moss_foliage, seed=336)
    riw_moss2.location = Vector((0.12, -0.08, 1.26))
    riw_parts.append(riw_moss2)
    ruined_interior = join_objects("RuinedInteriorWall", riw_parts)
    ruined_interior.location = Vector((114.0, 0.0, 0.0))

    # 19. GothicRoseWall — 3.6m wide grand cathedral wall bay with open circular rose-window tracery!
    gr_parts = []
    gr_sill = sculpt_stone_block("GR_Sill", (3.60, 0.98, 1.05), subdiv=2, roughness_amp=0.045, mat=mat_stone, seed=341)
    gr_sill.location = Vector((0.0, 0.0, 0.525))
    gr_parts.append(gr_sill)
    for sgn in (-1.0, 1.0):
        jamb = sculpt_stone_block(f"GR_Jamb_{sgn}", (0.72, 1.00, 3.05), subdiv=2, roughness_amp=0.045, mat=mat_stone, seed=342 + int(sgn))
        jamb.location = Vector((sgn * 1.44, 0.0, 2.55))
        gr_parts.append(jamb)
    # Upper crown beam
    gr_top = sculpt_stone_block("GR_Crown", (3.62, 1.04, 0.44), subdiv=2, roughness_amp=0.045, mat=mat_flagstone, seed=345)
    gr_top.location = Vector((0.0, 0.0, 4.18))
    gr_parts.append(gr_top)
    # Circular rose-window outer stone ring (10 carved arc segments centered at Z = 2.65, radius = 0.96)
    rose_cz = 2.65
    rose_r = 0.96
    for ri in range(10):
        ang = math.tau * (ri + 0.5) / 10.0
        seg = sculpt_stone_block(f"GR_Ring_{ri}", (0.64, 0.58, 0.24), subdiv=1, roughness_amp=0.025, mat=mat_flagstone, seed=350 + ri)
        seg.location = Vector((math.cos(ang) * rose_r, 0.0, rose_cz + math.sin(ang) * rose_r))
        seg.rotation_euler = (0.0, -ang + math.pi * 0.5, 0.0)
        gr_parts.append(seg)
    # 6 radiating Gothic tracery spokes + central carved stone hub (completely see-through between spokes!)
    hub = sculpt_stone_block("GR_Hub", (0.34, 0.42, 0.34), subdiv=1, roughness_amp=0.02, mat=mat_stone, seed=365)
    hub.location = Vector((0.0, 0.0, rose_cz))
    gr_parts.append(hub)
    for si in range(6):
        ang = math.tau * si / 6.0
        spoke = sculpt_stone_block(f"GR_Spoke_{si}", (0.10, 0.24, rose_r * 0.95), subdiv=1, roughness_amp=0.015, mat=mat_stone, seed=370 + si)
        spoke.location = Vector((math.cos(ang) * rose_r * 0.5, 0.0, rose_cz + math.sin(ang) * rose_r * 0.5))
        spoke.rotation_euler = (0.0, -ang + math.pi * 0.5, 0.0)
        gr_parts.append(spoke)
    gothic_rose = join_objects("GothicRoseWall", gr_parts)
    gothic_rose.location = Vector((122.0, 0.0, 0.0))

    # 20. CloisterArcadeWall — 3.6m wide open twin-arched monastery arcade looking straight outside!
    ca_parts = []
    ca_bal = sculpt_stone_block("CA_Balustrade", (3.60, 0.86, 0.78), subdiv=2, roughness_amp=0.04, mat=mat_damp_stone, seed=381)
    ca_bal.location = Vector((0.0, 0.0, 0.39))
    ca_parts.append(ca_bal)
    for sgn in (-1.0, 1.0):
        end_p = sculpt_stone_block(f"CA_EndPillar_{sgn}", (0.56, 0.94, 3.15), subdiv=2, roughness_amp=0.04, mat=mat_stone, seed=382 + int(sgn))
        end_p.location = Vector((sgn * 1.54, 0.0, 2.35))
        ca_parts.append(end_p)
    # Slender carved central twin-arch column
    mid_p = sculpt_stone_block("CA_MidCol", (0.34, 0.46, 2.25), subdiv=2, roughness_amp=0.025, mat=mat_flagstone, seed=385)
    mid_p.location = Vector((0.0, 0.0, 1.90))
    ca_parts.append(mid_p)
    mid_cap = sculpt_stone_block("CA_MidCap", (0.56, 0.62, 0.24), subdiv=1, roughness_amp=0.02, mat=mat_stone, seed=386)
    mid_cap.location = Vector((0.0, 0.0, 3.04))
    ca_parts.append(mid_cap)
    # Twin pointed arches bridging left & right halves
    for arch_cx in (-0.78, 0.78):
        for ai in range(5):
            t = (ai + 0.5) / 5.0
            ang = math.pi * t
            v = sculpt_stone_block(f"CA_Vous_{arch_cx}_{ai}", (0.42, 0.78, 0.36), subdiv=1, roughness_amp=0.025, mat=mat_stone, seed=390 + ai)
            v.location = Vector((arch_cx + math.cos(ang) * 0.68, 0.0, 2.95 + math.sin(ang) * 0.74))
            v.rotation_euler = (0.0, ang - math.pi * 0.5, 0.0)
            ca_parts.append(v)
    ca_cornice = sculpt_stone_block("CA_Cornice", (3.62, 1.02, 0.34), subdiv=2, roughness_amp=0.04, mat=mat_flagstone, seed=399)
    ca_cornice.location = Vector((0.0, 0.0, 3.92))
    ca_parts.append(ca_cornice)
    cloister_arcade = join_objects("CloisterArcadeWall", ca_parts)
    cloister_arcade.location = Vector((128.0, 0.0, 0.0))

    # 21. IronGrateWall — 3.6m wide damp dungeon aqueduct wall with recessed rusted iron sewer grate
    ig_parts = []
    for sgn in (-1.0, 1.0):
        pier = sculpt_stone_block(f"IG_Pier_{sgn}", (1.04, 1.02, 4.05), subdiv=2, roughness_amp=0.045, mat=mat_damp_stone, seed=401 + int(sgn))
        pier.location = Vector((sgn * 1.28, 0.0, 2.02))
        ig_parts.append(pier)
    ig_top = sculpt_stone_block("IG_Lint", (3.62, 1.04, 1.48), subdiv=2, roughness_amp=0.05, mat=mat_stone, seed=404)
    ig_top.location = Vector((0.0, 0.0, 3.32))
    ig_parts.append(ig_top)
    ig_back = sculpt_stone_block("IG_Back", (1.65, 0.24, 2.65), subdiv=1, roughness_amp=0.03, mat=mat_distant_keep, seed=405)
    ig_back.location = Vector((0.0, 0.36, 1.32))
    ig_parts.append(ig_back)
    # Rusted iron vertical & horizontal bars recessed inside the stone tunnel arch
    for bx in (-0.62, -0.31, 0.0, 0.31, 0.62):
        bar = sculpt_stone_block(f"IG_VBar_{bx}", (0.075, 0.075, 2.55), subdiv=1, roughness_amp=0.008, mat=mat_rust_iron, seed=410)
        bar.location = Vector((bx, -0.18, 1.30))
        ig_parts.append(bar)
    for bz in (0.55, 1.30, 2.05):
        hbar = sculpt_stone_block(f"IG_HBar_{bz}", (1.55, 0.08, 0.08), subdiv=1, roughness_amp=0.008, mat=mat_rust_iron, seed=415)
        hbar.location = Vector((0.0, -0.18, bz))
        ig_parts.append(hbar)
    iron_grate_wall = join_objects("IronGrateWall", ig_parts)
    iron_grate_wall.location = Vector((134.0, 0.0, 0.0))

    # 22. VaultRibArch — shattered overhead cathedral ceiling rib springing inward (-Y) from a high wall!
    vr_parts = []
    corbel = sculpt_stone_block("VR_Corbel", (0.68, 0.72, 0.85), subdiv=2, roughness_amp=0.035, mat=mat_flagstone, seed=421)
    corbel.location = Vector((0.0, -0.18, 2.88))
    vr_parts.append(corbel)
    for ri in range(6):
        t = float(ri) / 5.0
        ry = -0.26 - t * 2.45
        rz = 3.25 + math.sin(t * math.pi * 0.56) * 1.95
        pitch = math.radians(52.0 * (1.0 - t * 0.82))
        blk = sculpt_stone_block(f"VR_Rib_{ri}", (0.48 - t * 0.08, 0.62, 0.44 - t * 0.06), subdiv=2, roughness_amp=0.035, mat=mat_stone, seed=425 + ri)
        blk.location = Vector((0.0, ry, rz))
        blk.rotation_euler = (pitch, 0.0, 0.0)
        vr_parts.append(blk)
    vault_rib = join_objects("VaultRibArch", vr_parts)
    vault_rib.location = Vector((140.0, 0.0, 0.0))

    # 23. IronPortcullis — raised rusted iron castle gate teeth suspended inside MegalithArch doorways!
    ip_parts = []
    ip_beam = sculpt_stone_block("IP_TopBar", (3.85, 0.16, 0.16), subdiv=1, roughness_amp=0.01, mat=mat_rust_iron, seed=431)
    ip_beam.location = Vector((0.0, 0.0, 3.65))
    ip_parts.append(ip_beam)
    ip_mid = sculpt_stone_block("IP_MidBar", (3.85, 0.12, 0.12), subdiv=1, roughness_amp=0.01, mat=mat_rust_iron, seed=432)
    ip_mid.location = Vector((0.0, 0.0, 3.05))
    ip_parts.append(ip_mid)
    for pi in range(9):
        px = -1.68 + pi * 0.42
        spike_drop = 0.22 if (pi % 2 == 0) else 0.05
        bar = sculpt_stone_block(f"IP_Bar_{pi}", (0.09, 0.09, 1.35 + spike_drop), subdiv=1, roughness_amp=0.008, mat=mat_rust_iron, seed=435 + pi)
        bar.location = Vector((px, 0.0, 3.15 - spike_drop * 0.4))
        ip_parts.append(bar)
    portcullis = join_objects("IronPortcullis", ip_parts)
    portcullis.location = Vector((146.0, 0.0, 0.0))

    # 24 & 25. TatteredBanner (Crimson & Slate) — weathered wind-rippled medieval banners hanging from wall rods!
    def build_banner(name: str, cloth_mat: bpy.types.Material, loc_x: float, seed_off: int) -> None:
        b_parts = []
        rod = sculpt_stone_block(f"{name}_Rod", (1.06, 0.07, 0.07), subdiv=1, roughness_amp=0.008, mat=mat_rust_iron, seed=seed_off)
        rod.location = Vector((0.0, -0.14, 3.12))
        b_parts.append(rod)
        for sgn in (-1.0, 1.0):
            brk = sculpt_stone_block(f"{name}_Brk_{sgn}", (0.08, 0.24, 0.10), subdiv=1, roughness_amp=0.006, mat=mat_rust_iron, seed=seed_off + 2)
            brk.location = Vector((sgn * 0.44, -0.04, 3.12))
            b_parts.append(brk)
        # Sculpted hanging wavy cloth sheet with torn jagged swallowtail bottom!
        mesh = bpy.data.meshes.new(f"{name}_Cloth")
        obj = bpy.data.objects.new(f"{name}_Cloth", mesh)
        bpy.context.collection.objects.link(obj)
        bm = bmesh.new()
        cols, rows = 6, 8
        grid = []
        rng_b = random.Random(seed_off + 7)
        for r in range(rows + 1):
            v_t = float(r) / float(rows)
            row_verts = []
            for c in range(cols + 1):
                u_t = float(c) / float(cols) - 0.5
                # Jagged torn lower hem on bottom two rows
                tear = 0.0
                if r == rows:
                    tear = (0.35 if abs(u_t) < 0.18 else rng_b.uniform(-0.14, 0.22))
                x = u_t * 0.84 * (1.0 - 0.08 * v_t)
                y = -0.16 - math.sin(v_t * math.pi * 1.4 + u_t * 2.2) * 0.065
                z = 3.08 - v_t * 2.15 + tear
                row_verts.append(bm.verts.new((x, y, z)))
            grid.append(row_verts)
        for r in range(rows):
            for c in range(cols):
                bm.faces.new((grid[r][c], grid[r][c + 1], grid[r + 1][c + 1], grid[r + 1][c]))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        bm.to_mesh(mesh)
        bm.free()
        apply_box_uv(obj, 1.0)
        shade_smooth(obj)
        obj.data.materials.append(cloth_mat)
        b_parts.append(obj)
        # Gold/parchment faded trim stripe near top
        trim = sculpt_stone_block(f"{name}_Trim", (0.82, 0.04, 0.14), subdiv=1, roughness_amp=0.008, mat=mat_parchment, seed=seed_off + 9)
        trim.location = Vector((0.0, -0.17, 2.86))
        b_parts.append(trim)
        b_obj = join_objects(name, b_parts)
        b_obj.location = Vector((loc_x, 0.0, 0.0))

    build_banner("TatteredBanner", mat_banner_crimson, 152.0, 450)
    build_banner("TatteredBannerSlate", mat_banner_slate, 156.0, 465)

    # 26. GiantCrystalIncursion — MASSIVE towering phosphor-cyan crystal cluster bursting through shattered stone!
    gci_parts = []
    # Fractured crater stone base
    for ci in range(5):
        ang = math.tau * ci / 5.0
        cr = make_rock_shard(f"GCI_Rock_{ci}", (1.15, 0.95, 0.72), subdiv=2, amp=0.14, mat=mat_damp_stone, seed=480 + ci)
        cr.location = Vector((math.cos(ang) * 0.78, math.sin(ang) * 0.78, 0.24))
        cr.rotation_euler = (math.radians(18.0), math.radians(-14.0), ang)
        gci_parts.append(cr)
    # 11 massive dramatic crystal monolith spires soaring up to 4.1m high!
    gci_specs = [
        ((0.0, 0.0, 0.1), (0.08, -0.12, 4.15), 0.44, 0.10),
        ((0.42, 0.28, 0.1), (1.15, 0.65, 3.25), 0.34, 0.07),
        ((-0.46, 0.20, 0.1), (-1.22, 0.48, 2.95), 0.32, 0.07),
        ((0.15, -0.44, 0.1), (0.45, -1.30, 2.65), 0.30, 0.06),
        ((-0.34, -0.36, 0.1), (-0.98, -1.08, 2.20), 0.26, 0.05),
        ((0.72, -0.22, 0.05), (1.65, -0.58, 1.75), 0.22, 0.045),
        ((-0.78, -0.05, 0.05), (-1.70, -0.10, 1.55), 0.20, 0.04),
        ((0.05, 0.68, 0.05), (0.20, 1.55, 1.95), 0.24, 0.05),
        ((-0.18, -0.70, 0.05), (-0.42, -1.55, 1.38), 0.18, 0.04),
        ((0.55, 0.58, 0.05), (1.28, 1.25, 1.45), 0.19, 0.04),
        ((-0.60, 0.52, 0.05), (-1.35, 1.15, 1.30), 0.18, 0.04),
    ]
    for si, (p0, p1, r0, r1) in enumerate(gci_specs):
        sp = make_rod(f"GCI_Spire_{si}", p0, p1, r0, r1, segments=6, mat=mat_crystal_giant)
        for poly in sp.data.polygons:
            poly.use_smooth = False
        gci_parts.append(sp)
    giant_crystal = join_objects("GiantCrystalIncursion", gci_parts)
    giant_crystal.location = Vector((164.0, 0.0, 0.0))

    # 27. RuinedFountain — octagonal carved ancient stone basin with broken rim & mossy central column
    rf_parts = []
    for fi in range(8):
        ang = math.tau * fi / 8.0
        # Leave 1 segment shattered lower so water spills out!
        h = 0.28 if fi == 2 else 0.64
        wall = sculpt_stone_block(f"RF_Wall_{fi}", (1.06, 0.32, h), subdiv=2, roughness_amp=0.035, mat=mat_damp_stone if fi % 2 == 0 else mat_stone, seed=500 + fi)
        wall.location = Vector((math.cos(ang) * 1.16, math.sin(ang) * 1.16, h * 0.5))
        wall.rotation_euler = (0.0, 0.0, ang + math.pi * 0.5)
        rf_parts.append(wall)
    rf_base = sculpt_stone_block("RF_Floor", (2.15, 2.15, 0.18), subdiv=2, roughness_amp=0.02, mat=mat_damp_stone, seed=510)
    rf_base.location = Vector((0.0, 0.0, 0.09))
    rf_parts.append(rf_base)
    rf_col = sculpt_stone_block("RF_Pedestal", (0.56, 0.56, 1.45), subdiv=2, roughness_amp=0.04, mat=mat_stone, seed=511)
    rf_col.location = Vector((0.0, 0.0, 0.78))
    rf_parts.append(rf_col)
    rf_bowl = sculpt_stone_block("RF_Bowl", (1.05, 1.05, 0.24), subdiv=2, roughness_amp=0.035, mat=mat_flagstone, seed=512)
    rf_bowl.location = Vector((0.04, -0.04, 1.54))
    rf_bowl.rotation_euler = (math.radians(8.0), math.radians(-6.0), 0.0)
    rf_parts.append(rf_bowl)
    rf_moss = make_rock_shard("RF_Moss", (0.62, 0.54, 0.24), subdiv=2, amp=0.05, mat=mat_moss_foliage, seed=513)
    rf_moss.location = Vector((-0.65, -0.65, 0.68))
    rf_parts.append(rf_moss)
    ruined_fountain = join_objects("RuinedFountain", rf_parts)
    ruined_fountain.location = Vector((172.0, 0.0, 0.0))

    # 28. RuinedCourtyardTree — ancient gnarled twisted tree bursting out of broken castle courtyard stones!
    rt_parts = []
    # Main twisted gnarled trunk
    trunk_pts = [(0.0, 0.0, 0.0), (0.08, -0.05, 0.85), (-0.10, 0.08, 1.75), (-0.22, 0.14, 2.55), (-0.12, 0.05, 3.25)]
    trunk_rads = [0.34, 0.24, 0.19, 0.14, 0.07]
    rt_parts.append(make_curved_tube("RT_Trunk", trunk_pts, trunk_rads, segments=7, mat=mat_root_bark))
    # 5 flaring surface roots cracking up the courtyard flagstones
    for ri in range(5):
        ang = math.tau * ri / 5.0 + 0.3
        ca, sa = math.cos(ang), math.sin(ang)
        rpts = [
            (ca * 0.18, sa * 0.18, 0.42),
            (ca * 0.65, sa * 0.65, 0.18),
            (ca * 1.25, sa * 1.25, 0.07),
            (ca * 1.72, sa * 1.72, 0.015),
        ]
        rt_parts.append(make_curved_tube(f"RT_Root_{ri}", rpts, [0.13, 0.09, 0.05, 0.018], segments=6, mat=mat_root_bark))
    # 4 gnarled spreading upper limbs with mossy overhang clumps
    limb_specs = [
        [(-0.08, 0.06, 1.85), (0.55, 0.35, 2.45), (1.18, 0.62, 2.95), (1.58, 0.72, 3.15)],
        [(-0.15, 0.10, 2.15), (-0.78, 0.42, 2.75), (-1.38, 0.58, 3.22)],
        [(-0.18, 0.12, 2.40), (0.28, -0.68, 2.98), (0.68, -1.28, 3.38)],
        [(-0.14, 0.08, 2.75), (-0.52, -0.58, 3.40), (-0.82, -0.95, 3.78)],
    ]
    for li, lpts in enumerate(limb_specs):
        lrads = [0.12 * (1.0 - 0.72 * float(k) / float(len(lpts) - 1)) for k in range(len(lpts))]
        rt_parts.append(make_curved_tube(f"RT_Limb_{li}", lpts, lrads, segments=6, mat=mat_root_bark))
        tip = lpts[-1]
        mid = lpts[-2]
        for ci, cp in enumerate((mid, tip)):
            fol = make_rock_shard(
                f"RT_Moss_{li}_{ci}",
                (0.76, 0.68, 0.42),
                subdiv=2,
                amp=0.10,
                mat=mat_moss_foliage if ci == 0 else mat_fern_foliage,
                seed=525 + li * 4 + ci,
            )
            fol.location = Vector((cp[0], cp[1], cp[2] + 0.12))
            rt_parts.append(fol)
    # Mossy earth ring & uplifted paving stones at the roots
    rt_soil = make_rock_shard("RT_Soil", (1.65, 1.55, 0.22), subdiv=2, amp=0.05, mat=mat_soil_moss, seed=540)
    rt_soil.location = Vector((0.0, 0.0, 0.08))
    rt_parts.append(rt_soil)
    courtyard_tree = join_objects("RuinedCourtyardTree", rt_parts)
    courtyard_tree.location = Vector((180.0, 0.0, 0.0))

    # 29. StoneSarcophagus — ancient carved tomb on stepped plinth with cracked shifted lid
    sc_parts = []
    sc_plinth = sculpt_stone_block("SC_Plinth", (1.42, 2.48, 0.24), subdiv=2, roughness_amp=0.03, mat=mat_flagstone, seed=551)
    sc_plinth.location = Vector((0.0, 0.0, 0.12))
    sc_parts.append(sc_plinth)
    sc_body = sculpt_stone_block("SC_Body", (1.12, 2.16, 0.66), subdiv=2, roughness_amp=0.04, mat=mat_stone, seed=552)
    sc_body.location = Vector((0.0, 0.0, 0.56))
    sc_parts.append(sc_body)
    # Slightly askew heavy carved lid
    sc_lid = sculpt_stone_block("SC_Lid", (1.22, 2.26, 0.22), subdiv=2, roughness_amp=0.035, mat=mat_damp_stone, seed=553)
    sc_lid.location = Vector((0.14, 0.06, 0.98))
    sc_lid.rotation_euler = (0.0, 0.0, math.radians(-10.0))
    sc_parts.append(sc_lid)
    sc_moss = make_rock_shard("SC_Moss", (0.52, 0.68, 0.18), subdiv=2, amp=0.04, mat=mat_moss_foliage, seed=554)
    sc_moss.location = Vector((-0.34, -0.62, 1.06))
    sc_parts.append(sc_moss)
    sarcophagus = join_objects("StoneSarcophagus", sc_parts)
    sarcophagus.location = Vector((188.0, 0.0, 0.0))

    # 30. FallenStatue — shattered ancient hooded sentinel bust & cracked stone pedestal half-buried in moss
    fs_parts = []
    fs_ped = sculpt_stone_block("FS_Pedestal", (1.25, 1.25, 0.72), subdiv=2, roughness_amp=0.05, mat=mat_stone, seed=561)
    fs_ped.location = Vector((-0.45, 0.0, 0.36))
    fs_parts.append(fs_ped)
    # Toppled broad-shouldered torso + hooded stone head resting sideways on flagstones
    fs_torso = sculpt_stone_block("FS_Torso", (0.98, 0.62, 1.18), subdiv=3, roughness_amp=0.055, mat=mat_damp_stone, seed=562)
    fs_torso.location = Vector((0.52, -0.10, 0.38))
    fs_torso.rotation_euler = (math.radians(74.0), math.radians(16.0), math.radians(-28.0))
    fs_parts.append(fs_torso)
    fs_head = make_rock_shard("FS_HoodedHead", (0.52, 0.56, 0.62), subdiv=3, amp=0.04, mat=mat_stone, seed=563)
    fs_head.location = Vector((1.12, -0.34, 0.28))
    fs_head.rotation_euler = (math.radians(66.0), math.radians(24.0), math.radians(-18.0))
    fs_parts.append(fs_head)
    fs_moss = make_rock_shard("FS_Moss", (0.68, 0.55, 0.22), subdiv=2, amp=0.045, mat=mat_moss_foliage, seed=564)
    fs_moss.location = Vector((0.18, 0.22, 0.32))
    fs_parts.append(fs_moss)
    fallen_statue = join_objects("FallenStatue", fs_parts)
    fallen_statue.location = Vector((195.0, 0.0, 0.0))

    # 31. RuinedBookshelf — dark timber castle bookcase with leaning ancient tomes & spilled books!
    bk_parts = []
    bk_back = sculpt_stone_block("BK_Back", (1.68, 0.12, 2.38), subdiv=1, roughness_amp=0.015, mat=mat_dark_wood, seed=571)
    bk_back.location = Vector((0.0, 0.22, 1.19))
    bk_parts.append(bk_back)
    for sgn in (-1.0, 1.0):
        side = sculpt_stone_block(f"BK_Side_{sgn}", (0.14, 0.56, 2.42), subdiv=1, roughness_amp=0.015, mat=mat_dark_wood, seed=572)
        side.location = Vector((sgn * 0.80, 0.0, 1.21))
        bk_parts.append(side)
    for sz in (0.16, 0.72, 1.28, 1.84, 2.38):
        sh = sculpt_stone_block(f"BK_Shelf_{sz}", (1.62, 0.52, 0.09), subdiv=1, roughness_amp=0.012, mat=mat_aged_wood, seed=575)
        sh.location = Vector((0.0, 0.0, sz))
        if sz == 1.28:
            sh.rotation_euler = (0.0, math.radians(4.5), 0.0)
        bk_parts.append(sh)
    # Rows of weathered bound books (crimson, slate, parchment)
    book_mats = [mat_banner_crimson, mat_parchment, mat_banner_slate, mat_dark_wood]
    rng_bk = random.Random(580)
    for s_idx, sz in enumerate((0.36, 0.92, 1.48, 2.04)):
        bx = -0.62
        while bx < 0.58:
            if rng_bk.random() < 0.25:
                bx += 0.22
                continue
            bw = rng_bk.uniform(0.06, 0.10)
            bh = rng_bk.uniform(0.24, 0.34)
            bk = sculpt_stone_block(f"BK_Book_{s_idx}_{int(bx*100)}", (bw, 0.32, bh), subdiv=1, roughness_amp=0.006, mat=book_mats[rng_bk.randint(0, 3)], seed=585 + s_idx)
            bk.location = Vector((bx, -0.02, sz + bh * 0.5 - 0.14))
            bk.rotation_euler = (0.0, math.radians(rng_bk.uniform(-12.0, 12.0)), 0.0)
            bk_parts.append(bk)
            bx += bw + 0.025
    # Two spilled tomes lying on the flagstones in front of the shelf
    for si, (fx, fy, fyaw) in enumerate([(-0.32, -0.54, 22.0), (0.42, -0.46, -38.0)]):
        fb = sculpt_stone_block(f"BK_FloorBook_{si}", (0.28, 0.34, 0.08), subdiv=1, roughness_amp=0.008, mat=book_mats[si], seed=595 + si)
        fb.location = Vector((fx, fy, 0.04))
        fb.rotation_euler = (0.0, 0.0, math.radians(fyaw))
        bk_parts.append(fb)
    bookshelf = join_objects("RuinedBookshelf", bk_parts)
    bookshelf.location = Vector((202.0, 0.0, 0.0))

    # 32. RuinedTable — weathered dark-oak medieval study/banquet table (one cracked leg, dusty scrolls & candles!)
    tb_parts = []
    tb_top = sculpt_stone_block("TB_Top", (2.05, 1.02, 0.12), subdiv=2, roughness_amp=0.015, mat=mat_dark_wood, seed=601)
    tb_top.location = Vector((0.0, 0.0, 0.84))
    tb_top.rotation_euler = (math.radians(3.5), math.radians(-4.5), 0.0)
    tb_parts.append(tb_top)
    for lx, ly, lh in [(-0.82, -0.38, 0.82), (0.82, -0.38, 0.78), (-0.82, 0.38, 0.84), (0.82, 0.38, 0.62)]:
        leg = sculpt_stone_block(f"TB_Leg_{lx}_{ly}", (0.14, 0.14, lh), subdiv=1, roughness_amp=0.012, mat=mat_aged_wood, seed=605)
        leg.location = Vector((lx, ly, lh * 0.5))
        tb_parts.append(leg)
    # Dusty parchment scroll, open ledger, and stubby wax candles on the table
    scroll = make_rod("TB_Scroll", (-0.42, -0.12, 0.96), (0.12, 0.08, 0.93), 0.055, 0.055, segments=7, mat=mat_parchment)
    tb_parts.append(scroll)
    ledger = sculpt_stone_block("TB_Ledger", (0.42, 0.32, 0.06), subdiv=1, roughness_amp=0.006, mat=mat_banner_crimson, seed=608)
    ledger.location = Vector((0.46, -0.08, 0.90))
    ledger.rotation_euler = (0.0, 0.0, math.radians(18.0))
    tb_parts.append(ledger)
    for ci, (cx, cy, ch) in enumerate([(-0.68, 0.18, 0.22), (-0.58, 0.24, 0.15)]):
        cnd = make_rod(f"TB_Candle_{ci}", (cx, cy, 0.92), (cx, cy, 0.92 + ch), 0.04, 0.032, segments=6, mat=mat_parchment)
        tb_parts.append(cnd)
    ruined_table = join_objects("RuinedTable", tb_parts)
    ruined_table.location = Vector((209.0, 0.0, 0.0))

    # 33. RuinedPewBench — crisp flat-shaded dark-oak cathedral pew bench with splintered backrest!
    pw_parts = []
    pw_seat = make_plank("PW_Seat", (2.15, 0.48, 0.08), mat_dark_wood)
    pw_seat.location = Vector((0.0, 0.0, 0.46))
    pw_parts.append(pw_seat)
    pw_back1 = make_plank("PW_BackL", (1.20, 0.07, 0.44), mat_aged_wood)
    pw_back1.location = Vector((-0.44, 0.21, 0.74))
    pw_parts.append(pw_back1)
    pw_back2 = make_plank("PW_BackR", (0.76, 0.07, 0.36), mat_aged_wood)
    pw_back2.location = Vector((0.64, 0.23, 0.64))
    pw_back2.rotation_euler = (math.radians(-14.0), math.radians(-10.0), 0.0)
    pw_parts.append(pw_back2)
    pw_rail = make_plank("PW_Rail", (2.06, 0.08, 0.12), mat_dark_wood)
    pw_rail.location = Vector((0.0, 0.0, 0.22))
    pw_parts.append(pw_rail)
    for sgn in (-1.0, 1.0):
        arm = make_plank(f"PW_End_{sgn}", (0.12, 0.56, 0.94), mat_dark_wood)
        arm.location = Vector((sgn * 1.04, 0.02, 0.47))
        pw_parts.append(arm)
    ruined_pew = join_objects("RuinedPewBench", pw_parts)
    ruined_pew.location = Vector((216.0, 0.0, 0.0))

    # 34. WeaponRack — medieval castle armory rack with rusted iron pikes & weathered shield
    wr_parts = []
    for sgn in (-1.0, 1.0):
        post = sculpt_stone_block(f"WR_Post_{sgn}", (0.13, 0.14, 1.48), subdiv=1, roughness_amp=0.012, mat=mat_dark_wood, seed=621)
        post.location = Vector((sgn * 0.64, 0.0, 0.74))
        wr_parts.append(post)
        foot = sculpt_stone_block(f"WR_Foot_{sgn}", (0.16, 0.56, 0.10), subdiv=1, roughness_amp=0.01, mat=mat_dark_wood, seed=622)
        foot.location = Vector((sgn * 0.64, 0.0, 0.05))
        wr_parts.append(foot)
    for rz in (0.42, 1.24):
        rail = sculpt_stone_block(f"WR_Rail_{rz}", (1.38, 0.10, 0.10), subdiv=1, roughness_amp=0.01, mat=mat_aged_wood, seed=624)
        rail.location = Vector((0.0, 0.0, rz))
        wr_parts.append(rail)
    # 3 leaning halberds/spears
    for wi, wx in enumerate((-0.38, 0.02, 0.36)):
        shaft = make_rod(f"WR_Spear_{wi}", (wx, 0.12, 0.05), (wx + (wi - 1) * 0.06, -0.10, 2.05), 0.032, 0.024, segments=6, mat=mat_aged_wood)
        wr_parts.append(shaft)
        tip = make_rod(f"WR_Blade_{wi}", (wx + (wi - 1) * 0.06, -0.10, 1.98), (wx + (wi - 1) * 0.07, -0.12, 2.38), 0.07, 0.01, segments=4, mat=mat_rust_iron)
        wr_parts.append(tip)
    # Dented round iron shield leaning on the side
    shield = make_rod("WR_Shield", (0.72, -0.18, 0.44), (0.86, -0.02, 0.44), 0.40, 0.38, segments=10, mat=mat_rust_iron)
    wr_parts.append(shield)
    weapon_rack = join_objects("WeaponRack", wr_parts)
    weapon_rack.location = Vector((223.0, 0.0, 0.0))

    # 35. BreakableBarrel — crisp tactile banded wooden barrel (destructible in gameplay!)
    bb_parts = []
    # Bulged barrel body built from 3 tapered segments
    bb_low = make_rod("BB_Low", (0.0, 0.0, 0.0), (0.0, 0.0, 0.48), 0.28, 0.35, segments=10, mat=mat_aged_wood)
    bb_hi = make_rod("BB_Hi", (0.0, 0.0, 0.48), (0.0, 0.0, 0.94), 0.35, 0.28, segments=10, mat=mat_aged_wood)
    bb_parts.extend([bb_low, bb_hi])
    for hz, hr in [(0.16, 0.32), (0.48, 0.365), (0.78, 0.32)]:
        hoop = make_rod(f"BB_Hoop_{hz}", (0.0, 0.0, hz - 0.035), (0.0, 0.0, hz + 0.035), hr, hr, segments=10, mat=mat_rust_iron)
        bb_parts.append(hoop)
    breakable_barrel = join_objects("BreakableBarrel", bb_parts)
    breakable_barrel.location = Vector((230.0, 0.0, 0.0))

    # 36. BreakableCrate — iron-cornered wooden supply crate (destructible in gameplay!)
    bc_parts = []
    bc_core = sculpt_stone_block("BC_Core", (0.76, 0.76, 0.76), subdiv=1, roughness_amp=0.012, mat=mat_aged_wood, seed=641)
    bc_core.location = Vector((0.0, 0.0, 0.38))
    bc_parts.append(bc_core)
    # Perimeter timber frame battens & iron corner straps
    for sgn in (-1.0, 1.0):
        for sgn2 in (-1.0, 1.0):
            post = sculpt_stone_block(f"BC_Post_{sgn}_{sgn2}", (0.11, 0.11, 0.80), subdiv=1, roughness_amp=0.008, mat=mat_dark_wood, seed=642)
            post.location = Vector((sgn * 0.36, sgn2 * 0.36, 0.40))
            bc_parts.append(post)
        brace = sculpt_stone_block(f"BC_Diag_{sgn}", (0.86, 0.08, 0.10), subdiv=1, roughness_amp=0.006, mat=mat_dark_wood, seed=645)
        brace.location = Vector((0.0, sgn * 0.38, 0.40))
        brace.rotation_euler = (0.0, math.radians(42.0 * sgn), 0.0)
        bc_parts.append(brace)
    bc_band = sculpt_stone_block("BC_Band", (0.83, 0.83, 0.08), subdiv=1, roughness_amp=0.005, mat=mat_rust_iron, seed=648)
    bc_band.location = Vector((0.0, 0.0, 0.74))
    bc_parts.append(bc_band)
    breakable_crate = join_objects("BreakableCrate", bc_parts)
    breakable_crate.location = Vector((235.0, 0.0, 0.0))

    # 37. MossySoilPatch — flat irregular mossy earth & cracked stone pebbles breaking through flagstones!
    ms_parts = []
    for ei, (ex, ey, esz) in enumerate([
        (0.0, 0.0, (1.85, 1.45, 0.045)),
        (-0.68, 0.36, (1.15, 0.95, 0.04)),
        (0.62, -0.34, (1.05, 0.88, 0.04)),
    ]):
        eb = make_rock_shard(f"MS_Earth_{ei}", esz, subdiv=2, amp=0.025, mat=mat_soil_moss, seed=651 + ei)
        eb.location = Vector((ex, ey, 0.008))
        ms_parts.append(eb)
    for mi, (mx, my, msz) in enumerate([(-0.42, 0.24, (0.75, 0.62, 0.065)), (0.48, -0.22, (0.68, 0.58, 0.06)), (0.05, 0.35, (0.58, 0.50, 0.055))]):
        mp = make_rock_shard(f"MS_Tuft_{mi}", msz, subdiv=2, amp=0.025, mat=mat_moss_foliage, seed=655 + mi)
        mp.location = Vector((mx, my, 0.018))
        ms_parts.append(mp)
    for si, (sx, sy, ssz) in enumerate([(-0.18, -0.28, (0.34, 0.26, 0.08)), (0.32, 0.16, (0.28, 0.22, 0.07))]):
        st = make_rock_shard(f"MS_Stone_{si}", ssz, subdiv=1, amp=0.02, mat=mat_flagstone, seed=662 + si)
        st.location = Vector((sx, sy, 0.028))
        ms_parts.append(st)
    mossy_soil = join_objects("MossySoilPatch", ms_parts)
    mossy_soil.location = Vector((242.0, 0.0, 0.0))

    # 38. RuinReeds — tall damp sedge grass & marsh reed blades thriving around puddles & waterfalls!
    rd_parts = []
    rng_rd = random.Random(660)
    for ri in range(13):
        ang = math.tau * ri / 13.0 + rng_rd.uniform(-0.2, 0.2)
        dist = rng_rd.uniform(0.05, 0.34)
        h = rng_rd.uniform(0.55, 1.05)
        blade = make_leaf_frond(f"RD_Blade_{ri}", h, 0.065, h * 0.28, mat_fern_foliage if ri % 2 == 0 else mat_moss_foliage, seed=665 + ri)
        blade.location = Vector((math.cos(ang) * dist, math.sin(ang) * dist, 0.02))
        blade.rotation_euler = (math.radians(rng_rd.uniform(62.0, 82.0)), 0.0, ang)
        rd_parts.append(blade)
    ruin_reeds = join_objects("RuinReeds", rd_parts)
    ruin_reeds.location = Vector((248.0, 0.0, 0.0))

    # 39. OuterCastleWallSpan — sweeping 14m distant ruined castle curtain wall + broken aqueduct arches OUTSIDE!
    oc_parts = []
    for pi, px in enumerate((-5.6, -1.9, 1.9, 5.6)):
        pier = sculpt_stone_block(f"OC_Pier_{pi}", (1.65, 1.85, 16.0), subdiv=2, roughness_amp=0.22, mat=mat_distant_keep, seed=680 + pi)
        pier.location = Vector((px, 0.0, 0.5))
        oc_parts.append(pier)
    # Sweeping broken upper parapet & aqueduct arches between piers (one span collapsed for ruined skyline!)
    for ai, ax in enumerate((-3.75, 0.0, 3.75)):
        if ai == 1:
            # Half-collapsed broken arch stub
            stub = sculpt_stone_block("OC_BrokenStub", (1.6, 1.6, 2.2), subdiv=2, roughness_amp=0.20, mat=mat_distant_keep, seed=688)
            stub.location = Vector((-0.95, 0.0, 6.2))
            oc_parts.append(stub)
            continue
        span = sculpt_stone_block(f"OC_Span_{ai}", (3.4, 1.7, 2.8), subdiv=2, roughness_amp=0.18, mat=mat_distant_keep, seed=690 + ai)
        span.location = Vector((ax, 0.0, 7.2))
        oc_parts.append(span)
        for mx in (-1.0, 0.2, 1.2):
            mer = sculpt_stone_block(f"OC_Mer_{ai}_{mx}", (0.85, 1.6, 1.15), subdiv=1, roughness_amp=0.12, mat=mat_distant_keep, seed=695 + ai)
            mer.location = Vector((ax + mx, 0.0, 9.0))
            oc_parts.append(mer)
    outer_wall_span = join_objects("OuterCastleWallSpan", oc_parts)
    outer_wall_span.location = Vector((262.0, 0.0, 0.0))

    # 40. CliffsideOutcrop — craggy cliffside rock shelf + clinging dead cliff tree dropping below breached walls!
    co_parts = []
    co_rock1 = make_rock_shard("CO_MainRock", (5.8, 4.4, 11.5), subdiv=3, amp=0.58, mat=mat_distant_keep, seed=701)
    co_rock1.location = Vector((0.0, 0.0, -5.8))
    co_parts.append(co_rock1)
    co_rock2 = make_rock_shard("CO_Shelf", (3.6, 3.2, 5.2), subdiv=2, amp=0.35, mat=mat_stone, seed=702)
    co_rock2.location = Vector((1.6, -1.2, -2.8))
    co_parts.append(co_rock2)
    # Windswept dead tree clinging out sideways from the sheer cliff rock!
    c_tree = make_curved_tube(
        "CO_CliffTree",
        [(1.2, -0.8, -1.6), (2.1, -1.8, -0.9), (2.9, -2.5, 0.15), (3.4, -2.8, 0.85)],
        [0.20, 0.14, 0.08, 0.025],
        segments=6,
        mat=mat_root_bark,
    )
    co_parts.append(c_tree)
    cliff_outcrop = join_objects("CliffsideOutcrop", co_parts)
    cliff_outcrop.location = Vector((278.0, 0.0, 0.0))

    # 41. StrataShrine — carved ancient monolith altar with stepped pedestal & glowing floating crystal core!
    sh_parts = []
    sh_base1 = sculpt_stone_block("SH_Base1", (1.85, 1.85, 0.24), subdiv=2, roughness_amp=0.03, mat=mat_flagstone, seed=711)
    sh_base1.location = Vector((0.0, 0.0, 0.12))
    sh_parts.append(sh_base1)
    sh_base2 = sculpt_stone_block("SH_Base2", (1.35, 1.35, 0.28), subdiv=2, roughness_amp=0.03, mat=mat_stone, seed=712)
    sh_base2.location = Vector((0.0, 0.0, 0.38))
    sh_parts.append(sh_base2)
    sh_ped = sculpt_stone_block("SH_Ped", (0.78, 0.78, 1.15), subdiv=2, roughness_amp=0.04, mat=mat_damp_stone, seed=713)
    sh_ped.location = Vector((0.0, 0.0, 1.05))
    sh_parts.append(sh_ped)
    sh_basin = sculpt_stone_block("SH_Basin", (1.12, 1.12, 0.26), subdiv=2, roughness_amp=0.035, mat=mat_flagstone, seed=714)
    sh_basin.location = Vector((0.0, 0.0, 1.68))
    sh_parts.append(sh_basin)
    for sgn in (-1.0, 1.0):
        wing = sculpt_stone_block(f"SH_Wing_{sgn}", (0.24, 0.42, 1.48), subdiv=2, roughness_amp=0.035, mat=mat_stone, seed=716 + int(sgn))
        wing.location = Vector((sgn * 0.64, 0.16, 2.28))
        wing.rotation_euler = (0.0, math.radians(sgn * -10.0), 0.0)
        sh_parts.append(wing)
    # Floating harmonic relic prism hovering over the shrine basin
    sh_prism = make_rod("SH_Prism", (0.0, 0.0, 1.98), (0.0, 0.0, 2.86), 0.24, 0.04, segments=6, mat=mat_crystal_giant)
    for poly in sh_prism.data.polygons:
        poly.use_smooth = False
    sh_parts.append(sh_prism)
    strata_shrine = join_objects("StrataShrine", sh_parts)
    strata_shrine.location = Vector((290.0, 0.0, 0.0))

    # 42 & 43. TreasureChestClosed & TreasureChestOpen — heavy iron-bound ancient reliquary chests!
    def build_chest(name: str, is_open: bool, loc_x: float) -> None:
        ch_parts = []
        body = make_plank(f"{name}_Body", (1.28, 0.78, 0.56), mat_dark_wood)
        body.location = Vector((0.0, 0.0, 0.28))
        ch_parts.append(body)
        for bx in (-0.54, 0.0, 0.54):
            band = make_plank(f"{name}_Band_{bx}", (0.10, 0.84, 0.60), mat_rust_iron)
            band.location = Vector((bx, 0.0, 0.30))
            ch_parts.append(band)
        clasp = make_plank(f"{name}_Lock", (0.18, 0.08, 0.20), mat_ember)
        clasp.location = Vector((0.0, -0.42, 0.48))
        ch_parts.append(clasp)
        lid = make_plank(f"{name}_Lid", (1.32, 0.82, 0.24), mat_aged_wood)
        if is_open:
            lid.location = Vector((0.0, 0.44, 0.92))
            lid.rotation_euler = (math.radians(74.0), 0.0, 0.0)
            # Glowing gold hoard inside opened chest
            hoard = make_rock_shard(f"{name}_Gold", (0.92, 0.52, 0.22), subdiv=2, amp=0.04, mat=mat_ember, seed=725)
            hoard.location = Vector((0.0, 0.0, 0.52))
            ch_parts.append(hoard)
        else:
            lid.location = Vector((0.0, 0.0, 0.66))
        ch_parts.append(lid)
        c_obj = join_objects(name, ch_parts)
        c_obj.location = Vector((loc_x, 0.0, 0.0))

    build_chest("TreasureChestClosed", False, 298.0)
    build_chest("TreasureChestOpen", True, 304.0)

    # 44. CrackedSecretWall — 3.6m castle wall with glowing fracture cracks (shatters under heavy attacks!)
    cw_parts = []
    for sgn in (-1.0, 1.0):
        flank = sculpt_stone_block(f"CSW_Flank_{sgn}", (1.06, 0.96, 3.92), subdiv=2, roughness_amp=0.05, mat=mat_stone, seed=730 + int(sgn))
        flank.location = Vector((sgn * 1.28, 0.0, 1.96))
        cw_parts.append(flank)
    # Center fractured weak masonry blocks slightly inset with faint glowing fissure seams!
    for bi, (bx, bz, bsz) in enumerate([
        (-0.32, 0.65, (0.78, 0.88, 1.15)),
        (0.36, 0.72, (0.74, 0.86, 1.25)),
        (-0.26, 1.85, (0.82, 0.86, 1.05)),
        (0.32, 1.92, (0.78, 0.88, 1.08)),
        (0.0, 3.15, (1.58, 0.94, 1.48)),
    ]):
        blk = sculpt_stone_block(f"CSW_Weak_{bi}", bsz, subdiv=2, roughness_amp=0.06, mat=mat_damp_stone, seed=735 + bi)
        blk.location = Vector((bx, 0.05, bz))
        blk.rotation_euler = (0.0, math.radians((bi - 2) * 2.5), 0.0)
        cw_parts.append(blk)
    # Glowing hairline fissure veins peeking from the cracked seam!
    fissure1 = make_rod("CSW_Fissure1", (-0.06, -0.42, 0.35), (0.12, -0.44, 1.55), 0.045, 0.035, segments=5, mat=mat_ember)
    fissure2 = make_rod("CSW_Fissure2", (0.12, -0.44, 1.55), (-0.18, -0.42, 2.55), 0.035, 0.025, segments=5, mat=mat_ember)
    cw_parts.extend([fissure1, fissure2])
    cracked_wall = join_objects("CrackedSecretWall", cw_parts)
    cracked_wall.location = Vector((312.0, 0.0, 0.0))

    # 45. CampTent — weathered expedition canvas A-frame tent for Chalkhead Camp
    ct_parts = []
    mesh_t = bpy.data.meshes.new("CT_Canvas")
    obj_t = bpy.data.objects.new("CT_Canvas", mesh_t)
    bpy.context.collection.objects.link(obj_t)
    bm = bmesh.new()
    v0 = bm.verts.new((-1.8, -1.6, 0.0))
    v1 = bm.verts.new((1.8, -1.6, 0.0))
    v2 = bm.verts.new((1.8, 1.6, 0.0))
    v3 = bm.verts.new((-1.8, 1.6, 0.0))
    v4 = bm.verts.new((0.0, -1.6, 2.35))
    v5 = bm.verts.new((0.0, 1.6, 2.35))
    bm.faces.new((v0, v4, v5, v3))
    bm.faces.new((v1, v2, v5, v4))
    bm.faces.new((v3, v5, v2))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(mesh_t)
    bm.free()
    apply_box_uv(obj_t, 0.8)
    for poly in obj_t.data.polygons:
        poly.use_smooth = False
    obj_t.data.materials.append(mat_parchment)
    ct_parts.append(obj_t)
    # Dark timber ridge pole & front posts
    ct_parts.append(make_rod("CT_Ridge", (0.0, -1.78, 2.38), (0.0, 1.78, 2.38), 0.06, 0.06, segments=6, mat=mat_dark_wood))
    ct_parts.append(make_rod("CT_PostF", (0.0, -1.68, 0.0), (0.0, -1.68, 2.48), 0.06, 0.05, segments=6, mat=mat_dark_wood))
    ct_parts.append(make_rod("CT_PostB", (0.0, 1.68, 0.0), (0.0, 1.68, 2.48), 0.06, 0.05, segments=6, mat=mat_dark_wood))
    camp_tent = join_objects("CampTent", ct_parts)
    camp_tent.location = Vector((322.0, 0.0, 0.0))

    # 46. CampfirePit — ringed stone campfire hearth with crossed charred logs & glowing ember bed
    cf_parts = []
    for ri in range(10):
        ang = math.tau * ri / 10.0
        st = make_rock_shard(f"CF_Stone_{ri}", (0.44, 0.36, 0.30), subdiv=2, amp=0.05, mat=mat_stone, seed=750 + ri)
        st.location = Vector((math.cos(ang) * 0.96, math.sin(ang) * 0.96, 0.14))
        cf_parts.append(st)
    cf_embers = make_rock_shard("CF_Embers", (1.28, 1.28, 0.24), subdiv=2, amp=0.05, mat=mat_ember, seed=765)
    cf_embers.location = Vector((0.0, 0.0, 0.12))
    cf_parts.append(cf_embers)
    for li, ang in enumerate((0.2, 1.3, 2.4)):
        ca, sa = math.cos(ang), math.sin(ang)
        log = make_rod(f"CF_Log_{li}", (-ca * 0.65, -sa * 0.65, 0.14), (ca * 0.65, sa * 0.65, 0.38), 0.09, 0.08, segments=6, mat=mat_dark_wood)
        cf_parts.append(log)
    campfire_pit = join_objects("CampfirePit", cf_parts)
    campfire_pit.location = Vector((332.0, 0.0, 0.0))

    # 47. EnchanterAnvil — carved stone & rusted iron strata enchanting workbench with glowing crystal shard
    ea_parts = []
    ea_base = sculpt_stone_block("EA_Base", (1.25, 0.92, 0.72), subdiv=2, roughness_amp=0.035, mat=mat_stone, seed=771)
    ea_base.location = Vector((0.0, 0.0, 0.36))
    ea_parts.append(ea_base)
    ea_anvil = make_plank("EA_Anvil", (1.10, 0.54, 0.28), mat_rust_iron)
    ea_anvil.location = Vector((0.0, 0.0, 0.84))
    ea_parts.append(ea_anvil)
    ea_horn = make_rod("EA_Horn", (0.50, 0.0, 0.86), (0.98, 0.0, 0.88), 0.14, 0.03, segments=6, mat=mat_rust_iron)
    ea_parts.append(ea_horn)
    ea_shard = make_rod("EA_Shard", (-0.36, 0.18, 0.96), (-0.32, 0.16, 1.48), 0.11, 0.02, segments=6, mat=mat_crystal_giant)
    for poly in ea_shard.data.polygons:
        poly.use_smooth = False
    ea_parts.append(ea_shard)
    enchanter_anvil = join_objects("EnchanterAnvil", ea_parts)
    enchanter_anvil.location = Vector((340.0, 0.0, 0.0))

    out_path = os.path.join(ROOT_DIR, "game", "assets", "models", "stratum1_kit.glb")
    export_glb(out_path)


if __name__ == "__main__":
    build_kit()
