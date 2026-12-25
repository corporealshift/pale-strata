#!/usr/bin/env python3
"""
Upgraded Sculpted 3D Stratum I (Chalk Foundations) Architectural Kit (Blender 5.3).
Replaces sharp primitive boxes with organic displaced cliff rock faces,
chipped weathered megalithic pillars, sculpted vaulted stone archways,
broken chasm bridge ledges, faceted glowing phosphor-cyan quartz clusters,
and weathered stone rubble—all textured with our AI-generated HD limestone PBR maps.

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
    make_beveled_box,
    make_tapered_limb,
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
    # Bake world coordinates directly into mesh vertices so the object origin sits cleanly at (0, 0, 0)!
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

        # Stratified horizontal geological erosion + chipped edges
        strata = math.sin(pz * 3.8 + ph1) * 0.55 + math.sin(pz * 8.5 + px * 1.4) * 0.25
        chip = math.sin(px * 2.9 + py * 2.3 + ph2) * math.cos(pz * 2.1 - px * 1.7)
        d = (strata * 0.55 + chip * 0.45) * roughness_amp

        is_top = v.co.z > 0.46
        if flatten_top and is_top:
            # Keep walkable flagstone surface mostly level with subtle wear
            pz += d * 0.14
        else:
            # Taper rock cliff inward slightly near chasm bottom for dramatic overhang!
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

    # 3. CliffBridge — sculpted arched stone chasm bridge spanning X: 7.2m long x 4.4m wide, flush with landings at Z = 0.0
    bridge_parts = []
    deck = sculpt_stone_block("BridgeDeck", (7.2, 4.4, 0.80), subdiv=4, roughness_amp=0.025, flatten_top=True, mat=mat_flagstone, seed=61)
    deck.location = Vector((0.0, 0.0, -0.405))
    bridge_parts.append(deck)

    # Under-bridge stone piers & arch ribs plunging into the chasm (never poke above Z=-0.2)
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

    # Broken weathered parapet curb blocks strictly along outer Z edges (Y = +/-1.96 in Blender)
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

    out_path = os.path.join(ROOT_DIR, "game", "assets", "models", "stratum1_kit.glb")
    export_glb(out_path)


if __name__ == "__main__":
    build_kit()
