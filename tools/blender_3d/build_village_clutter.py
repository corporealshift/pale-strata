#!/usr/bin/env python3
"""
Builds high-fidelity, PBR-textured village clutter & focal props for Chalkhead Settlement:
  game/assets/models/village_clutter.glb

Every prop is centered at its own local origin (feet/base at Z = 0, front facing -Y in Blender / +Z in Godot)
using precision lathe-turned ceramics/barrels/wheels, bmesh masonry rings, cloth-draped bolts, and real
tiled PBR normal/roughness maps so every district feels richly hand-crafted up close:

  1.  TownWellHero          — 16-block coursed stone well, timber windlass with coiled rope & bucket,
                              shingled gable roof, glowing strata-crystal well water
  2.  SurveyBoardHero       — Carved stone-plinth Archivist notice board with shingled hood, tilted
                              wax-sealed parchment directives, brass emblem & caged hanging lantern
  3.  SmithyAnvilStation    — Iron-banded oak anvil stump, sculpted double-horn forge anvil, glowing
                              red-hot blade blank, cross-peen hammer & blacksmith tongs
  4.  SmithyGrindstone      — Heavy A-frame timber sharpening wheel with sandstone wheel, iron axle,
                              hand crank, tool rest & wooden water drip trough
  5.  SmithyBellows         — Double-paddle pleated leather-and-oak forge bellows on timber stand
                              with brass studs, iron blast nozzle & pumping lever
  6.  SmithyWeaponRack      — Slotted oak armory rack holding forged broadswords, war-picks,
                              double-bit battleaxe & iron-bossed heater shield
  7.  MarketHandcart        — Two-wheeled 8-spoke wooden merchant handcart loaded with hooped oak
                              barrels, tied burlap grain sacks & produce crate
  8.  MarketProduceDisplay  — Tiered market produce stand with ribbed wicker baskets overflowing
                              with apples, citrus, leafy greens & crusty hearth loaves
  9.  MarketPotteryStand    — Rustic merchant table displaying 5 lathe-turned terracotta Greek
                              amphorae (with curved handles) & burnished brass ewers
  10. MarketClothRack       — A-frame wooden drapers rack with sculpted wavy draped crimson,
                              indigo & saffron cloth bolts + hanging brass merchant scales
  11. TavernTableSet        — Heavy oak tavern trestle table & twin benches set with lathe-turned
                              wooden tankards, pewter flagon, bread trencher & glowing candlestick
  12. AleKegCradle          — Timber cradle holding two horizontal hooped oak ale kegs with brass
                              spigots, bungs & wooden drip bucket
  13. VillageStreetLamp     — Carved limestone plinth, fluted wrought-iron post with graceful S-scroll
                              bracket & hexagonal caged amber glass lantern
  14. FirewoodShelter       — Slanted shingled timber woodshed packed with split oak firewood logs
                              plus a side chopping stump with embedded woodcutter's axe
  15. StoneFlowerPlanter    — Carved limestone street planter box filled with soil, Mediterranean
                              sage greenery & clustered terracotta/gold blossoms
  16. VillageCrateCluster   — Grouped cross-braced expedition crates, iron-hooped barrel, coiled
                              hemp rope & resting brass camp lantern
"""

import bpy
import bmesh
import math
import os
import sys
from mathutils import Vector, Euler

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)
from common import (
    reset_scene,
    export_glb,
    make_beveled_box,
    make_curved_tube,
)

ROOT_DIR = os.path.dirname(os.path.dirname(SCRIPT_DIR))
TEX_DIR = os.path.join(ROOT_DIR, "game", "assets", "textures")


# ---------------------------------------------------------------------------
# Mesh & PBR Material Helpers
# ---------------------------------------------------------------------------

def _box_uv(obj, scale=0.6):
    me = obj.data
    bm = bmesh.new()
    bm.from_mesh(me)
    uv_layer = bm.loops.layers.uv.verify()
    for f in bm.faces:
        n = f.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for loop in f.loops:
            v = loop.vert.co
            if az >= ax and az >= ay:
                u, w = v.x * scale, v.y * scale
            elif ax >= ay:
                u, w = v.y * scale, v.z * scale
            else:
                u, w = v.x * scale, v.z * scale
            loop[uv_layer].uv = (u, w)
    bm.to_mesh(me)
    bm.free()


def make_box_at(name, size, loc=(0, 0, 0), rot_deg=(0, 0, 0), bevel=0.025, mat=None, uv_scale=0.6):
    obj = make_beveled_box(name, size, bevel=bevel, mat=mat, center_offset=(0.0, 0.0, 0.0))
    _box_uv(obj, scale=uv_scale)
    obj.location = Vector(loc)
    obj.rotation_euler = Euler((math.radians(rot_deg[0]), math.radians(rot_deg[1]), math.radians(rot_deg[2])), "XYZ")
    return obj


def make_rod(name, p0, p1, r0, r1, segments=10, mat=None, uv_scale=0.7):
    obj = make_curved_tube(name, [p0, p1], [r0, r1], segments=segments, mat=mat)
    _box_uv(obj, scale=uv_scale)
    return obj


def make_lathe(name, profile_rz, loc=(0, 0, 0), rot_deg=(0, 0, 0), segs=16, mat=None, uv_scale=0.8):
    """Builds a smooth revolved vessel/barrel/pot/tankard from [(radius, z), ...]."""
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    rings = []
    for r, z in profile_rz:
        ring = []
        for s in range(segs):
            ang = 2.0 * math.pi * s / segs
            ring.append(bm.verts.new((r * math.cos(ang), r * math.sin(ang), z)))
        rings.append(ring)
    for i in range(len(rings) - 1):
        r0, r1 = rings[i], rings[i + 1]
        for s in range(segs):
            sn = (s + 1) % segs
            bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
    # Cap bottom & top if open
    if profile_rz[0][0] > 0.002:
        c_bot = bm.verts.new((0.0, 0.0, profile_rz[0][1]))
        for s in range(segs):
            sn = (s + 1) % segs
            bm.faces.new((rings[0][sn], rings[0][s], c_bot))
    if profile_rz[-1][0] > 0.002:
        c_top = bm.verts.new((0.0, 0.0, profile_rz[-1][1]))
        for s in range(segs):
            sn = (s + 1) % segs
            bm.faces.new((rings[-1][s], rings[-1][sn], c_top))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(obj)
    if mat is not None:
        obj.data.materials.append(mat)
    for p in obj.data.polygons:
        p.use_smooth = True
    _box_uv(obj, scale=uv_scale)
    obj.location = Vector(loc)
    obj.rotation_euler = Euler((math.radians(rot_deg[0]), math.radians(rot_deg[1]), math.radians(rot_deg[2])), "XYZ")
    return obj


def make_sphere_at(name, radius, loc=(0, 0, 0), scale=(1, 1, 1), segs=10, rings=7, mat=None):
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=radius)
    for v in bm.verts:
        v.co.x *= scale[0]
        v.co.y *= scale[1]
        v.co.z *= scale[2]
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(obj)
    if mat is not None:
        obj.data.materials.append(mat)
    for p in obj.data.polygons:
        p.use_smooth = True
    _box_uv(obj, scale=0.9)
    obj.location = Vector(loc)
    return obj


def make_draped_cloth_sheet(name, width, length, thickness=0.025, sag=0.08, wave_amp=0.03,
                            loc=(0, 0, 0), rot_deg=(0, 0, 0), mat=None):
    """Creates a subdivided softly waving cloth sheet (for draped fabrics, table runners, awnings)."""
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    nx, ny = 8, 6
    top_grid = []
    bot_grid = []
    for iy in range(ny + 1):
        ty = iy / ny
        y = (ty - 0.5) * length
        row_t, row_b = [], []
        for ix in range(nx + 1):
            tx = ix / nx
            x = (tx - 0.5) * width
            # Gentle catenary sag across width + soft wind pleats along length
            z_sag = -sag * math.sin(math.pi * tx) * math.sin(math.pi * ty)
            z_wave = wave_amp * math.sin(tx * math.pi * 4.0) * (0.35 + 0.65 * ty)
            z = z_sag + z_wave
            row_t.append(bm.verts.new((x, y, z + thickness * 0.5)))
            row_b.append(bm.verts.new((x, y, z - thickness * 0.5)))
        top_grid.append(row_t)
        bot_grid.append(row_b)
    for iy in range(ny):
        for ix in range(nx):
            bm.faces.new((top_grid[iy][ix], top_grid[iy][ix + 1], top_grid[iy + 1][ix + 1], top_grid[iy + 1][ix]))
            bm.faces.new((bot_grid[iy][ix + 1], bot_grid[iy][ix], bot_grid[iy + 1][ix], bot_grid[iy + 1][ix + 1]))
    # Stitch edges
    for ix in range(nx):
        bm.faces.new((bot_grid[0][ix], bot_grid[0][ix + 1], top_grid[0][ix + 1], top_grid[0][ix]))
        bm.faces.new((top_grid[ny][ix], top_grid[ny][ix + 1], bot_grid[ny][ix + 1], bot_grid[ny][ix]))
    for iy in range(ny):
        bm.faces.new((top_grid[iy][0], bot_grid[iy][0], bot_grid[iy + 1][0], top_grid[iy + 1][0]))
        bm.faces.new((bot_grid[iy][nx], top_grid[iy][nx], top_grid[iy + 1][nx], bot_grid[iy + 1][nx]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(obj)
    if mat is not None:
        obj.data.materials.append(mat)
    for p in obj.data.polygons:
        p.use_smooth = True
    _box_uv(obj, scale=0.8)
    obj.location = Vector(loc)
    obj.rotation_euler = Euler((math.radians(rot_deg[0]), math.radians(rot_deg[1]), math.radians(rot_deg[2])), "XYZ")
    return obj


def make_grain_sack(prefix, loc=(0, 0, 0), rot_deg=(0, 0, 0), radius=0.26, height=0.56, mat_burlap=None, mat_rope=None):
    """Slumped burlap grain sack with cinched rope tie and flared pleated mouth!"""
    prof = [
        (radius * 0.80, 0.0),
        (radius * 1.04, height * 0.22),
        (radius * 0.96, height * 0.56),
        (radius * 0.54, height * 0.78),
        (radius * 0.34, height * 0.84),
        (radius * 0.58, height * 0.96),
        (radius * 0.44, height * 1.00),
    ]
    parts = [make_lathe(f"{prefix}_Sack", prof, loc=(0, 0, 0), segs=14, mat=mat_burlap)]
    rprof = [
        (radius * 0.38, height * 0.81),
        (radius * 0.43, height * 0.83),
        (radius * 0.43, height * 0.86),
        (radius * 0.38, height * 0.87),
    ]
    parts.append(make_lathe(f"{prefix}_Tie", rprof, loc=(0, 0, 0), segs=12, mat=mat_rope))
    joined = join_objects(f"{prefix}_GrainSack", parts)
    joined.location = Vector(loc)
    joined.rotation_euler = Euler((math.radians(rot_deg[0]), math.radians(rot_deg[1]), math.radians(rot_deg[2])), "XYZ")
    return joined


def make_barrel(prefix, loc=(0, 0, 0), rot_deg=(0, 0, 0), r=0.32, h=0.82, mat_wood=None, mat_iron=None):
    """Lathe-turned bulged oak barrel with twin wrought-iron hoops."""
    profile = [
        (r * 0.84, 0.0),
        (r * 0.94, h * 0.18),
        (r * 1.00, h * 0.50),
        (r * 0.94, h * 0.82),
        (r * 0.84, h),
    ]
    parts = [make_lathe(f"{prefix}_Body", profile, loc=(0, 0, 0), segs=14, mat=mat_wood)]
    for hi, hz in enumerate([h * 0.18, h * 0.36, h * 0.64, h * 0.82]):
        hr = r * (0.975 if hi in (0, 3) else 1.015)
        hprof = [(hr, hz - 0.028), (hr + 0.014, hz - 0.028), (hr + 0.014, hz + 0.028), (hr, hz + 0.028)]
        parts.append(make_lathe(f"{prefix}_Hoop{hi}", hprof, loc=(0, 0, 0), segs=14, mat=mat_iron))
    joined = join_objects(f"{prefix}_Barrel", parts)
    joined.location = Vector(loc)
    joined.rotation_euler = Euler((math.radians(rot_deg[0]), math.radians(rot_deg[1]), math.radians(rot_deg[2])), "XYZ")
    return joined


def make_spoked_wheel(prefix, radius=0.46, rim_thick=0.065, loc=(0, 0, 0), rot_deg=(0, 0, 0),
                      spokes=8, mat_wood=None, mat_iron=None):
    """Builds a genuine 8-spoke timber cartwheel with iron tire band and hub (lies in Y-Z plane, axle along X)."""
    parts = []
    # Build segmented rim ring (16 segments around Y-Z circle)
    n_seg = 16
    for i in range(n_seg):
        a0 = 2.0 * math.pi * i / n_seg
        a1 = 2.0 * math.pi * (i + 1) / n_seg
        p0 = (0.0, radius * math.cos(a0), radius * math.sin(a0))
        p1 = (0.0, radius * math.cos(a1), radius * math.sin(a1))
        parts.append(make_rod(f"{prefix}_Rim{i}", p0, p1, rim_thick * 0.52, rim_thick * 0.52, 6, mat_wood))
        # Outer iron tire strip
        r_tire = radius + rim_thick * 0.42
        t0 = (0.0, r_tire * math.cos(a0), r_tire * math.sin(a0))
        t1 = (0.0, r_tire * math.cos(a1), r_tire * math.sin(a1))
        parts.append(make_rod(f"{prefix}_Tire{i}", t0, t1, rim_thick * 0.28, rim_thick * 0.28, 6, mat_iron))
    # Central hub
    parts.append(make_rod(f"{prefix}_Hub", (-0.09, 0.0, 0.0), (0.09, 0.0, 0.0), 0.10, 0.10, 10, mat_wood))
    parts.append(make_rod(f"{prefix}_HubCap", (-0.105, 0.0, 0.0), (0.105, 0.0, 0.0), 0.06, 0.06, 8, mat_iron))
    # Spokes
    for s in range(spokes):
        ang = 2.0 * math.pi * s / spokes
        p1 = (0.0, (radius - 0.02) * math.cos(ang), (radius - 0.02) * math.sin(ang))
        parts.append(make_rod(f"{prefix}_Spk{s}", (0.0, 0.0, 0.0), p1, 0.026, 0.022, 6, mat_wood))
    joined = join_objects(f"{prefix}_Wheel", parts)
    joined.location = Vector(loc)
    joined.rotation_euler = Euler((math.radians(rot_deg[0]), math.radians(rot_deg[1]), math.radians(rot_deg[2])), "XYZ")
    return joined


def make_amphora(prefix, loc=(0, 0, 0), height=0.64, r_belly=0.19, mat=None):
    """Lathe-turned Greek/Mediterranean terracotta amphora with twin curved loop handles."""
    prof = [
        (r_belly * 0.46, 0.0),
        (r_belly * 0.52, height * 0.08),
        (r_belly * 0.96, height * 0.36),
        (r_belly * 1.00, height * 0.54),
        (r_belly * 0.66, height * 0.72),
        (r_belly * 0.36, height * 0.80),
        (r_belly * 0.34, height * 0.92),
        (r_belly * 0.48, height * 0.97),
        (r_belly * 0.44, height * 1.00),
    ]
    parts = [make_lathe(f"{prefix}_Body", prof, loc=(0, 0, 0), segs=14, mat=mat)]
    for side in (-1.0, 1.0):
        pts = [
            (side * r_belly * 0.34, 0.0, height * 0.88),
            (side * r_belly * 0.98, 0.0, height * 0.86),
            (side * r_belly * 1.08, 0.0, height * 0.66),
            (side * r_belly * 0.88, 0.0, height * 0.52),
        ]
        parts.append(make_curved_tube(f"{prefix}_Hnd{int(side)}", pts, [0.022, 0.024, 0.024, 0.022], segments=6, mat=mat))
    joined = join_objects(f"{prefix}_Amphora", parts)
    joined.location = Vector(loc)
    return joined


def join_objects(name, objs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    res = bpy.context.active_object
    res.name = name
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return res


_IMG_CACHE = {}


def _load_img(path, colorspace="sRGB"):
    key = (path, colorspace)
    if key in _IMG_CACHE:
        return _IMG_CACHE[key]
    img = bpy.data.images.load(path, check_existing=True)
    img.colorspace_settings.name = colorspace
    _IMG_CACHE[key] = img
    return img


def make_tinted_pbr_mat(name, stem, tint, rough=0.84, metal=0.0, normal_strength=0.65):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Metallic"].default_value = metal

    alb_p = os.path.join(TEX_DIR, f"{stem}_albedo.png")
    nrm_p = os.path.join(TEX_DIR, f"{stem}_normal.png")
    rgh_p = os.path.join(TEX_DIR, f"{stem}_roughness.png")

    if os.path.exists(alb_p):
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = _load_img(alb_p, "sRGB")
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        mix.blend_type = "MULTIPLY"
        mix.inputs["Factor"].default_value = 1.0
        mix.inputs["B"].default_value = (*tint, 1.0)
        nt.links.new(tex.outputs["Color"], mix.inputs["A"])
        nt.links.new(mix.outputs["Result"], bsdf.inputs["Base Color"])
    else:
        bsdf.inputs["Base Color"].default_value = (*tint, 1.0)

    if os.path.exists(rgh_p):
        rtex = nt.nodes.new("ShaderNodeTexImage")
        rtex.image = _load_img(rgh_p, "Non-Color")
        rmix = nt.nodes.new("ShaderNodeMix")
        rmix.data_type = "FLOAT"
        rmix.inputs["Factor"].default_value = 0.45
        rmix.inputs["B"].default_value = rough
        nt.links.new(rtex.outputs["Color"], rmix.inputs["A"])
        nt.links.new(rmix.outputs["Result"], bsdf.inputs["Roughness"])
    else:
        bsdf.inputs["Roughness"].default_value = rough

    if os.path.exists(nrm_p):
        ntex = nt.nodes.new("ShaderNodeTexImage")
        ntex.image = _load_img(nrm_p, "Non-Color")
        nmap = nt.nodes.new("ShaderNodeNormalMap")
        nmap.inputs["Strength"].default_value = normal_strength
        nt.links.new(ntex.outputs["Color"], nmap.inputs["Color"])
        nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])

    return mat


def make_flat_mat(name, color, rough=0.85, metal=0.0, emission=None, em_strength=0.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if emission is not None and em_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = em_strength
    return mat


# ---------------------------------------------------------------------------
# Build All 16 High-Fidelity Village Clutter Assets
# ---------------------------------------------------------------------------

def build_village_clutter():
    reset_scene()

    # Cohesive Mediterranean / Colorado Limestone Frontier PBR Material Library
    mat_limestone = make_tinted_pbr_mat("VC_Limestone", "stone_flagstone", (0.98, 0.93, 0.84), rough=0.84, normal_strength=0.75)
    mat_stone = make_tinted_pbr_mat("VC_Stone", "stone_pillar", (0.86, 0.82, 0.74), rough=0.88, normal_strength=0.85)
    mat_sandstone = make_tinted_pbr_mat("VC_Sandstone", "terrain_soil", (0.86, 0.78, 0.64), rough=0.88, normal_strength=0.65)
    mat_oak = make_tinted_pbr_mat("VC_Oak", "stone_pillar", (0.38, 0.25, 0.15), rough=0.84, normal_strength=0.70)
    mat_plank = make_tinted_pbr_mat("VC_Plank", "stone_pillar", (0.56, 0.39, 0.24), rough=0.80, normal_strength=0.60)
    mat_bark = make_tinted_pbr_mat("VC_Bark", "stone_pillar", (0.28, 0.20, 0.14), rough=0.92, normal_strength=0.90)
    mat_slate = make_tinted_pbr_mat("VC_Slate", "stone_flagstone", (0.34, 0.40, 0.50), rough=0.76, normal_strength=0.82)
    mat_terracotta = make_tinted_pbr_mat("VC_Terracotta", "stone_flagstone", (0.82, 0.42, 0.26), rough=0.76, normal_strength=0.60)
    mat_terracotta_lt = make_tinted_pbr_mat("VC_TerracottaLt", "terrain_soil", (0.90, 0.58, 0.36), rough=0.78, normal_strength=0.45)
    mat_iron = make_tinted_pbr_mat("VC_Iron", "delver_plate", (0.24, 0.26, 0.30), rough=0.42, metal=0.84, normal_strength=0.55)
    mat_steel = make_tinted_pbr_mat("VC_Steel", "delver_plate", (0.72, 0.76, 0.82), rough=0.28, metal=0.94, normal_strength=0.40)
    mat_brass = make_tinted_pbr_mat("VC_Brass", "delver_plate", (0.94, 0.74, 0.30), rough=0.30, metal=0.90, normal_strength=0.42)
    mat_soil = make_tinted_pbr_mat("VC_Soil", "terrain_soil", (0.36, 0.28, 0.20), rough=0.94, normal_strength=0.75)

    mat_leather = make_tinted_pbr_mat("VC_Leather", "stone_pillar", (0.34, 0.19, 0.11), rough=0.82, normal_strength=0.45)
    mat_rope = make_tinted_pbr_mat("VC_Rope", "stone_pillar", (0.64, 0.50, 0.30), rough=0.94, normal_strength=0.60)
    mat_burlap = make_tinted_pbr_mat("VC_Burlap", "stone_pillar", (0.58, 0.46, 0.30), rough=0.95, normal_strength=0.55)
    mat_wicker = make_tinted_pbr_mat("VC_Wicker", "stone_flagstone", (0.68, 0.48, 0.24), rough=0.90, normal_strength=0.70)
    mat_parchment = make_tinted_pbr_mat("VC_Parchment", "terrain_soil", (0.88, 0.80, 0.64), rough=0.88, normal_strength=0.20)
    mat_wax = make_flat_mat("VC_Wax", (0.72, 0.14, 0.12), rough=0.40)
    mat_cloth_red = make_tinted_pbr_mat("VC_ClothRed", "stone_pillar", (0.60, 0.16, 0.14), rough=0.92, normal_strength=0.32)
    mat_cloth_blue = make_tinted_pbr_mat("VC_ClothBlue", "stone_pillar", (0.14, 0.28, 0.52), rough=0.92, normal_strength=0.32)
    mat_cloth_gold = make_tinted_pbr_mat("VC_ClothGold", "stone_pillar", (0.80, 0.58, 0.18), rough=0.90, normal_strength=0.32)
    mat_cloth_cream = make_tinted_pbr_mat("VC_ClothCream", "stone_pillar", (0.82, 0.74, 0.60), rough=0.92, normal_strength=0.28)
    mat_apple = make_flat_mat("VC_Apple", (0.74, 0.17, 0.13), rough=0.52)
    mat_citrus = make_flat_mat("VC_Citrus", (0.86, 0.50, 0.12), rough=0.58)
    mat_greens = make_flat_mat("VC_Greens", (0.22, 0.44, 0.20), rough=0.82)
    mat_sage = make_flat_mat("VC_Sage", (0.32, 0.44, 0.28), rough=0.86)
    mat_bread = make_tinted_pbr_mat("VC_Bread", "terrain_soil", (0.72, 0.46, 0.22), rough=0.86, normal_strength=0.40)
    mat_bloom_red = make_flat_mat("VC_BloomRed", (0.82, 0.24, 0.20), rough=0.72)
    mat_bloom_gold = make_flat_mat("VC_BloomGold", (0.94, 0.74, 0.18), rough=0.72)
    mat_bloom_lav = make_flat_mat("VC_BloomLav", (0.56, 0.38, 0.76), rough=0.75)
    mat_water_dark = make_flat_mat("VC_WaterDark", (0.12, 0.38, 0.48), rough=0.14, metal=0.10)
    mat_cyan = make_flat_mat("VC_CyanGlow", (0.32, 0.90, 0.98), rough=0.18, emission=(0.20, 0.84, 0.98), em_strength=2.1)
    mat_amber = make_flat_mat("VC_AmberGlow", (1.0, 0.78, 0.34), rough=0.20, emission=(1.0, 0.68, 0.24), em_strength=3.2)
    mat_ember = make_flat_mat("VC_EmberGlow", (1.0, 0.36, 0.08), rough=0.25, emission=(1.0, 0.32, 0.06), em_strength=4.8)

    # =========================================================================
    # 1. TownWellHero (Coursed Limestone Well + Windlass + Shingled Roof!)
    # =========================================================================
    parts = [
        # Octagonal stepped stone apron plinth
        make_lathe("TW_Apron", [(1.72, 0.0), (1.68, 0.12), (1.52, 0.16), (1.42, 0.24)], segs=8, mat=mat_stone),
    ]
    # 3 staggered courses of 12 sculpted limestone masonry blocks forming the circular parapet!
    well_r = 1.06
    for course in range(3):
        z_c = 0.24 + course * 0.27 + 0.135
        ang_off = (math.pi / 12.0) if (course % 2 == 1) else 0.0
        for bi in range(12):
            ang = 2.0 * math.pi * bi / 12.0 + ang_off
            bx = well_r * math.cos(ang)
            by = well_r * math.sin(ang)
            parts.append(make_box_at(
                f"TW_Blk_{course}_{bi}",
                (0.50, 0.28, 0.24),
                loc=(bx, by, z_c),
                rot_deg=(0.0, 0.0, math.degrees(ang) + 90.0),
                bevel=0.03,
                mat=mat_limestone if (bi + course) % 2 == 0 else mat_stone,
            ))
    # Beveled coping rim & glowing calcified strata water + crystal formations inside!
    parts += [
        make_lathe("TW_Coping", [(1.22, 1.02), (1.26, 1.12), (0.86, 1.12), (0.88, 1.02)], segs=16, mat=mat_limestone),
        make_lathe("TW_Water", [(0.88, 0.80), (0.88, 0.84)], segs=14, mat=mat_water_dark),
        make_rod("TW_Crys1", (-0.36, -0.22, 0.78), (-0.42, -0.28, 1.28), 0.13, 0.02, 6, mat_cyan),
        make_rod("TW_Crys2", (0.38, 0.18, 0.78), (0.48, 0.24, 1.22), 0.11, 0.02, 6, mat_cyan),
        make_rod("TW_Crys3", (-0.12, 0.42, 0.78), (-0.10, 0.50, 1.16), 0.09, 0.02, 6, mat_cyan),
        # Twin stout carved oak roof posts with diagonal braces
        make_box_at("TW_PostL", (0.18, 0.18, 2.55), loc=(-1.18, 0.0, 1.48), bevel=0.02, mat=mat_oak),
        make_box_at("TW_PostR", (0.18, 0.18, 2.55), loc=(1.18, 0.0, 1.48), bevel=0.02, mat=mat_oak),
        make_rod("TW_BraceL", (-1.18, 0.0, 2.15), (-0.65, 0.0, 2.68), 0.06, 0.06, 6, mat_oak),
        make_rod("TW_BraceR", (1.18, 0.0, 2.15), (0.65, 0.0, 2.68), 0.06, 0.06, 6, mat_oak),
        make_box_at("TW_TieBeam", (2.56, 0.18, 0.18), loc=(0.0, 0.0, 2.68), bevel=0.02, mat=mat_oak),
        # Windlass roller wrapped with rope, iron crank & hanging wooden bucket!
        make_rod("TW_Roller", (-1.12, 0.0, 1.92), (1.12, 0.0, 1.92), 0.08, 0.08, 10, mat_plank),
        make_rod("TW_RopeWrap", (-0.36, 0.0, 1.92), (0.36, 0.0, 1.92), 0.11, 0.11, 10, mat_rope),
        make_rod("TW_Crank1", (1.18, 0.0, 1.92), (1.42, 0.0, 1.92), 0.03, 0.03, 6, mat_iron),
        make_rod("TW_Crank2", (1.42, 0.0, 1.92), (1.42, 0.28, 1.92), 0.028, 0.028, 6, mat_iron),
        make_rod("TW_CrankH", (1.42, 0.28, 1.92), (1.64, 0.28, 1.92), 0.032, 0.032, 6, mat_plank),
        make_rod("TW_DropRope", (0.0, 0.0, 1.88), (0.0, 0.0, 1.38), 0.022, 0.022, 6, mat_rope),
        make_lathe("TW_Bucket", [(0.14, 1.06), (0.18, 1.36), (0.16, 1.36), (0.13, 1.12)], segs=12, mat=mat_plank),
        make_lathe("TW_BucketHoop", [(0.175, 1.24), (0.185, 1.24), (0.185, 1.28), (0.175, 1.28)], segs=12, mat=mat_iron),
        # Shingled gable roof over the well + brass finial
        make_box_at("TW_RoofF", (2.82, 1.48, 0.16), loc=(0.0, -0.56, 3.04), rot_deg=(32.0, 0.0, 0.0), bevel=0.03, mat=mat_slate),
        make_box_at("TW_RoofB", (2.82, 1.48, 0.16), loc=(0.0, 0.56, 3.04), rot_deg=(-32.0, 0.0, 0.0), bevel=0.03, mat=mat_slate),
        make_box_at("TW_Ridge", (2.94, 0.22, 0.22), loc=(0.0, 0.0, 3.44), bevel=0.02, mat=mat_oak),
        make_rod("TW_Finial", (0.0, 0.0, 3.50), (0.0, 0.0, 3.88), 0.05, 0.015, 8, mat_brass),
        # Resting bucket on the stone apron for extra storytelling!
        make_lathe("TW_SideBucket", [(0.15, 0.22), (0.20, 0.54), (0.18, 0.54), (0.14, 0.28)], loc=(0.95, -1.05, 0.0), segs=12, mat=mat_plank),
    ]
    o = join_objects("TownWellHero", parts)
    o.location = Vector((0.0, 0.0, 0.0))

    # =========================================================================
    # 2. SurveyBoardHero (Archivist Guild Notice Board w/ Wax-Sealed Directives)
    # =========================================================================
    parts = [
        make_box_at("SB_Plinth", (2.30, 0.72, 0.22), loc=(0.0, 0.0, 0.11), bevel=0.04, mat=mat_limestone),
        make_box_at("SB_PostL", (0.16, 0.16, 2.55), loc=(-0.98, 0.0, 1.48), bevel=0.02, mat=mat_oak),
        make_box_at("SB_PostR", (0.16, 0.16, 2.55), loc=(0.98, 0.0, 1.48), bevel=0.02, mat=mat_oak),
        make_box_at("SB_Board", (1.92, 0.12, 1.28), loc=(0.0, 0.0, 1.56), bevel=0.02, mat=mat_plank),
        make_box_at("SB_FrameT", (2.14, 0.18, 0.12), loc=(0.0, 0.0, 2.22), bevel=0.02, mat=mat_oak),
        make_box_at("SB_FrameB", (2.14, 0.18, 0.12), loc=(0.0, 0.0, 0.90), bevel=0.02, mat=mat_oak),
        # Pitched slate hood sheltering the notices
        make_box_at("SB_RoofF", (2.42, 0.76, 0.12), loc=(0.0, -0.28, 2.68), rot_deg=(28.0, 0.0, 0.0), bevel=0.02, mat=mat_slate),
        make_box_at("SB_RoofB", (2.42, 0.76, 0.12), loc=(0.0, 0.28, 2.68), rot_deg=(-28.0, 0.0, 0.0), bevel=0.02, mat=mat_slate),
        make_box_at("SB_Ridge", (2.52, 0.16, 0.16), loc=(0.0, 0.0, 2.86), bevel=0.02, mat=mat_brass),
        # Archivist brass crest medallion at the top center
        make_rod("SB_Crest", (0.0, -0.10, 2.48), (0.0, -0.16, 2.48), 0.18, 0.18, 10, mat_brass),
        make_rod("SB_CrestGem", (0.0, -0.15, 2.48), (0.0, -0.20, 2.48), 0.09, 0.05, 6, mat_cyan),
        # Hanging lantern on right bracket
        make_rod("SB_LanArm", (1.02, 0.0, 2.38), (1.42, 0.0, 2.38), 0.024, 0.024, 6, mat_iron),
        make_rod("SB_LanCap", (1.36, 0.0, 2.24), (1.36, 0.0, 2.36), 0.12, 0.04, 6, mat_iron),
        make_rod("SB_LanGlow", (1.36, 0.0, 1.98), (1.36, 0.0, 2.24), 0.09, 0.10, 6, mat_amber),
        make_rod("SB_LanBot", (1.36, 0.0, 1.92), (1.36, 0.0, 1.98), 0.10, 0.10, 6, mat_iron),
    ]
    # 5 pinned tilted parchment notices with red wax seals!
    notices = [
        (-0.62, 1.82, 0.38, 0.44, 4.0),
        (-0.12, 1.78, 0.44, 0.50, -3.0),
        (0.46, 1.84, 0.42, 0.46, 5.0),
        (-0.46, 1.26, 0.46, 0.38, -5.0),
        (0.28, 1.24, 0.50, 0.42, 2.5),
    ]
    for ni, (nx, nz, nw, nh, tilt) in enumerate(notices):
        parts.append(make_box_at(f"SB_Note{ni}", (nw, 0.022, nh), loc=(nx, -0.075, nz), rot_deg=(0.0, tilt, 0.0), bevel=0.005, mat=mat_parchment))
        parts.append(make_sphere_at(f"SB_Seal{ni}", 0.032, loc=(nx, -0.09, nz + nh * 0.34), mat=mat_wax))
    o = join_objects("SurveyBoardHero", parts)
    o.location = Vector((5.0, 0.0, 0.0))

    # =========================================================================
    # 3. SmithyAnvilStation (Iron-Banded Oak Stump + Double-Horn Anvil + Tools)
    # =========================================================================
    parts = [
        make_lathe("SA_Stump", [(0.42, 0.0), (0.40, 0.30), (0.37, 0.66), (0.36, 0.68)], segs=12, mat=mat_bark),
        make_lathe("SA_Band1", [(0.405, 0.14), (0.415, 0.14), (0.415, 0.20), (0.405, 0.20)], segs=12, mat=mat_iron),
        make_lathe("SA_Band2", [(0.382, 0.54), (0.392, 0.54), (0.392, 0.60), (0.382, 0.60)], segs=12, mat=mat_iron),
        # Sculpted double-horn forge anvil
        make_box_at("SA_Foot", (0.64, 0.36, 0.12), loc=(0.0, 0.0, 0.72), bevel=0.025, mat=mat_iron),
        make_box_at("SA_Waist", (0.44, 0.24, 0.18), loc=(0.0, 0.0, 0.85), bevel=0.025, mat=mat_iron),
        make_box_at("SA_Face", (0.74, 0.30, 0.16), loc=(-0.06, 0.0, 1.00), bevel=0.02, mat=mat_steel),
        make_rod("SA_Horn", (0.30, 0.0, 1.01), (0.72, 0.0, 1.03), 0.115, 0.025, 10, mat_steel),
        make_box_at("SA_Heel", (0.20, 0.26, 0.12), loc=(-0.48, 0.0, 1.02), bevel=0.015, mat=mat_steel),
        # Red-hot glowing forged blade blank resting on face + hammer + tongs!
        make_box_at("SA_HotBlade", (0.52, 0.09, 0.035), loc=(-0.05, 0.02, 1.10), rot_deg=(0.0, 0.0, 14.0), bevel=0.008, mat=mat_ember),
        make_rod("SA_HamHnd", (-0.34, -0.18, 1.09), (-0.06, -0.34, 1.09), 0.022, 0.024, 6, mat_plank),
        make_box_at("SA_HamHead", (0.09, 0.18, 0.08), loc=(-0.34, -0.18, 1.11), rot_deg=(0.0, 0.0, -30.0), bevel=0.015, mat=mat_iron),
        # Tongs leaning against the stump
        make_rod("SA_Tong1", (0.28, -0.42, 0.02), (0.36, -0.26, 0.72), 0.016, 0.014, 6, mat_iron),
        make_rod("SA_Tong2", (0.34, -0.40, 0.02), (0.38, -0.24, 0.72), 0.016, 0.014, 6, mat_iron),
    ]
    o = join_objects("SmithyAnvilStation", parts)
    o.location = Vector((10.0, 0.0, 0.0))

    # =========================================================================
    # 4. SmithyGrindstone (Timber A-Frame Sharpening Wheel + Crank + Drip Box)
    # =========================================================================
    parts = [
        # A-frame timber trestle legs
        make_rod("SG_LegFL", (-0.38, -0.44, 0.0), (-0.24, -0.06, 0.92), 0.055, 0.05, 6, mat_oak),
        make_rod("SG_LegBL", (-0.38, 0.44, 0.0), (-0.24, 0.06, 0.92), 0.055, 0.05, 6, mat_oak),
        make_rod("SG_LegFR", (0.38, -0.44, 0.0), (0.24, -0.06, 0.92), 0.055, 0.05, 6, mat_oak),
        make_rod("SG_LegBR", (0.38, 0.44, 0.0), (0.24, 0.06, 0.92), 0.055, 0.05, 6, mat_oak),
        make_box_at("SG_RailL", (0.10, 0.78, 0.10), loc=(-0.30, 0.0, 0.42), bevel=0.015, mat=mat_oak),
        make_box_at("SG_RailR", (0.10, 0.78, 0.10), loc=(0.30, 0.0, 0.42), bevel=0.015, mat=mat_oak),
        make_box_at("SG_TopL", (0.10, 0.34, 0.10), loc=(-0.24, 0.0, 0.90), bevel=0.015, mat=mat_oak),
        make_box_at("SG_TopR", (0.10, 0.34, 0.10), loc=(0.24, 0.0, 0.90), bevel=0.015, mat=mat_oak),
        # Water drip trough slung beneath the wheel
        make_box_at("SG_Trough", (0.50, 0.68, 0.22), loc=(0.0, 0.0, 0.40), bevel=0.02, mat=mat_plank),
        make_box_at("SG_Water", (0.40, 0.56, 0.04), loc=(0.0, 0.0, 0.49), bevel=0.005, mat=mat_water_dark),
        # Heavy rotating sandstone grinding wheel (cylinder along X)
        make_rod("SG_Wheel", (-0.11, 0.0, 0.92), (0.11, 0.0, 0.92), 0.42, 0.42, 18, mat_sandstone),
        make_rod("SG_Axle", (-0.38, 0.0, 0.92), (0.42, 0.0, 0.92), 0.04, 0.04, 8, mat_iron),
        # Hand crank on right side + tool rest bar on front
        make_rod("SG_CrankArm", (0.42, 0.0, 0.92), (0.42, -0.24, 0.92), 0.025, 0.025, 6, mat_iron),
        make_rod("SG_CrankHnd", (0.42, -0.24, 0.92), (0.60, -0.24, 0.92), 0.028, 0.028, 6, mat_plank),
        make_box_at("SG_ToolRest", (0.58, 0.12, 0.06), loc=(0.0, -0.50, 0.98), bevel=0.01, mat=mat_iron),
    ]
    o = join_objects("SmithyGrindstone", parts)
    o.location = Vector((15.0, 0.0, 0.0))

    # =========================================================================
    # 5. SmithyBellows (Double-Paddle Leather & Oak Forge Bellows on Stand)
    # =========================================================================
    parts = [
        make_box_at("SBel_StandB", (0.95, 1.35, 0.12), loc=(0.0, 0.0, 0.06), bevel=0.02, mat=mat_oak),
        make_rod("SBel_Leg1", (-0.38, -0.52, 0.08), (-0.34, -0.44, 0.72), 0.05, 0.045, 6, mat_oak),
        make_rod("SBel_Leg2", (0.38, -0.52, 0.08), (0.34, -0.44, 0.72), 0.05, 0.045, 6, mat_oak),
        make_rod("SBel_Leg3", (-0.38, 0.52, 0.08), (-0.34, 0.44, 0.72), 0.05, 0.045, 6, mat_oak),
        make_rod("SBel_Leg4", (0.38, 0.52, 0.08), (0.34, 0.44, 0.72), 0.05, 0.045, 6, mat_oak),
        # Lower & upper tear-drop oak paddles + pleated leather accordion ribs
        make_box_at("SBel_BotPad", (0.86, 1.12, 0.09), loc=(0.0, 0.04, 0.74), rot_deg=(-4.0, 0.0, 0.0), bevel=0.03, mat=mat_plank),
        make_box_at("SBel_Pleat1", (0.76, 0.98, 0.13), loc=(0.0, 0.08, 0.86), rot_deg=(4.0, 0.0, 0.0), bevel=0.04, mat=mat_leather),
        make_box_at("SBel_Pleat2", (0.80, 1.02, 0.13), loc=(0.0, 0.10, 0.98), rot_deg=(9.0, 0.0, 0.0), bevel=0.04, mat=mat_leather),
        make_box_at("SBel_TopPad", (0.86, 1.12, 0.09), loc=(0.0, 0.10, 1.12), rot_deg=(14.0, 0.0, 0.0), bevel=0.03, mat=mat_plank),
        # Tapered iron blast nozzle facing -Y
        make_rod("SBel_Nozzle", (0.0, -0.48, 0.80), (0.0, -1.08, 0.76), 0.13, 0.055, 10, mat_iron),
        make_rod("SBel_NozRing", (0.0, -0.52, 0.80), (0.0, -0.60, 0.80), 0.145, 0.145, 10, mat_brass),
        # Overhead rocker lever & pull chain handle
        make_rod("SBel_Post", (0.0, 0.56, 0.08), (0.0, 0.56, 1.56), 0.055, 0.05, 6, mat_oak),
        make_rod("SBel_Lever", (0.0, 0.10, 1.38), (0.0, 1.08, 1.58), 0.035, 0.03, 6, mat_oak),
        make_rod("SBel_Link", (0.0, 0.12, 1.14), (0.0, 0.12, 1.38), 0.02, 0.02, 6, mat_iron),
    ]
    for rx in (-0.34, 0.34):
        for ry in (-0.28, 0.04, 0.36):
            parts.append(make_sphere_at(f"SBel_Riv_{rx}_{ry}", 0.024, loc=(rx, ry, 1.16 + ry * 0.24), mat=mat_brass))
    o = join_objects("SmithyBellows", parts)
    o.location = Vector((20.0, 0.0, 0.0))

    # =========================================================================
    # 6. SmithyWeaponRack (Armory Rack with Swords, War-Picks, Battleaxe & Shield)
    # =========================================================================
    parts = [
        make_box_at("SWR_Base", (1.85, 0.58, 0.14), loc=(0.0, 0.0, 0.07), bevel=0.02, mat=mat_oak),
        make_box_at("SWR_FootL", (0.14, 0.68, 0.18), loc=(-0.82, 0.0, 0.09), bevel=0.02, mat=mat_oak),
        make_box_at("SWR_FootR", (0.14, 0.68, 0.18), loc=(0.82, 0.0, 0.09), bevel=0.02, mat=mat_oak),
        make_box_at("SWR_PostL", (0.12, 0.12, 1.72), loc=(-0.82, 0.05, 0.94), bevel=0.015, mat=mat_oak),
        make_box_at("SWR_PostR", (0.12, 0.12, 1.72), loc=(0.82, 0.05, 0.94), bevel=0.015, mat=mat_oak),
        make_box_at("SWR_BarMid", (1.76, 0.14, 0.10), loc=(0.0, 0.05, 0.92), bevel=0.015, mat=mat_plank),
        make_box_at("SWR_BarTop", (1.86, 0.16, 0.12), loc=(0.0, 0.05, 1.66), bevel=0.015, mat=mat_plank),
        # Broadsword 1
        make_box_at("SWR_Sw1B", (0.09, 0.025, 0.95), loc=(-0.56, -0.08, 0.88), bevel=0.008, mat=mat_steel),
        make_box_at("SWR_Sw1G", (0.28, 0.04, 0.045), loc=(-0.56, -0.08, 1.38), bevel=0.01, mat=mat_brass),
        make_rod("SWR_Sw1H", (-0.56, -0.08, 1.40), (-0.56, -0.08, 1.62), 0.024, 0.022, 6, mat_leather),
        # Greatsword 2
        make_box_at("SWR_Sw2B", (0.11, 0.028, 1.12), loc=(-0.22, -0.08, 0.94), bevel=0.008, mat=mat_steel),
        make_box_at("SWR_Sw2G", (0.34, 0.045, 0.05), loc=(-0.22, -0.08, 1.52), bevel=0.01, mat=mat_iron),
        make_rod("SWR_Sw2H", (-0.22, -0.08, 1.54), (-0.22, -0.08, 1.80), 0.026, 0.024, 6, mat_leather),
        # Delver War-Pick 3
        make_rod("SWR_PkH", (0.16, -0.08, 0.18), (0.16, -0.08, 1.54), 0.028, 0.028, 6, mat_plank),
        make_rod("SWR_PkB1", (0.16, -0.08, 1.44), (-0.10, -0.08, 1.36), 0.045, 0.012, 6, mat_steel),
        make_box_at("SWR_PkB2", (0.14, 0.09, 0.11), loc=(0.24, -0.08, 1.44), bevel=0.015, mat=mat_iron),
        # Double-Bit Battleaxe 4
        make_rod("SWR_AxH", (0.52, -0.08, 0.18), (0.52, -0.08, 1.62), 0.030, 0.028, 6, mat_oak),
        make_box_at("SWR_AxB", (0.36, 0.035, 0.28), loc=(0.52, -0.08, 1.42), bevel=0.015, mat=mat_steel),
        # Iron-bossed wooden heater shield leaning at the left end!
        make_box_at("SWR_Shld", (0.56, 0.06, 0.72), loc=(-0.56, -0.26, 0.44), rot_deg=(-14.0, 0.0, 12.0), bevel=0.025, mat=mat_cloth_blue),
        make_box_at("SWR_ShldRim", (0.60, 0.04, 0.76), loc=(-0.56, -0.24, 0.44), rot_deg=(-14.0, 0.0, 12.0), bevel=0.02, mat=mat_iron),
        make_sphere_at("SWR_ShldBoss", 0.09, loc=(-0.56, -0.30, 0.46), scale=(1.0, 0.45, 1.0), mat=mat_brass),
    ]
    o = join_objects("SmithyWeaponRack", parts)
    o.location = Vector((25.0, 0.0, 0.0))

    # =========================================================================
    # 7. MarketHandcart (2-Wheeled 8-Spoke Cart + Barrel, Sacks & Produce Crate)
    # =========================================================================
    parts = [
        # Spoked left & right cartwheels!
        make_spoked_wheel("MC_WL", radius=0.46, loc=(-0.78, 0.08, 0.48), mat_wood=mat_oak, mat_iron=mat_iron),
        make_spoked_wheel("MC_WR", radius=0.46, loc=(0.78, 0.08, 0.48), mat_wood=mat_oak, mat_iron=mat_iron),
        make_rod("MC_Axle", (-0.88, 0.08, 0.48), (0.88, 0.08, 0.48), 0.045, 0.045, 8, mat_iron),
        # Cart bed & slatted side rails
        make_box_at("MC_Bed", (1.32, 1.88, 0.12), loc=(0.0, 0.06, 0.56), bevel=0.02, mat=mat_plank),
        make_box_at("MC_SideL1", (0.08, 1.86, 0.12), loc=(-0.62, 0.06, 0.80), bevel=0.015, mat=mat_plank),
        make_box_at("MC_SideL2", (0.08, 1.86, 0.12), loc=(-0.62, 0.06, 1.02), bevel=0.015, mat=mat_plank),
        make_box_at("MC_SideR1", (0.08, 1.86, 0.12), loc=(0.62, 0.06, 0.80), bevel=0.015, mat=mat_plank),
        make_box_at("MC_SideR2", (0.08, 1.86, 0.12), loc=(0.62, 0.06, 1.02), bevel=0.015, mat=mat_plank),
        make_box_at("MC_Back", (1.32, 0.08, 0.52), loc=(0.0, 0.96, 0.86), bevel=0.015, mat=mat_plank),
        make_box_at("MC_Front", (1.32, 0.08, 0.46), loc=(0.0, -0.84, 0.82), bevel=0.015, mat=mat_plank),
        # Pulling shafts & resting front prop legs
        make_rod("MC_ShL", (-0.54, -0.84, 0.56), (-0.54, -1.96, 0.46), 0.045, 0.038, 6, mat_oak),
        make_rod("MC_ShR", (0.54, -0.84, 0.56), (0.54, -1.96, 0.46), 0.045, 0.038, 6, mat_oak),
        make_rod("MC_StandL", (-0.54, -0.82, 0.52), (-0.54, -0.88, 0.0), 0.035, 0.032, 6, mat_oak),
        make_rod("MC_StandR", (0.54, -0.82, 0.52), (0.54, -0.88, 0.0), 0.035, 0.032, 6, mat_oak),
        # Rich cargo: hooped oak barrel, 2 cinched burlap grain sacks, and crate of apples!
        make_barrel("MC_Bar", loc=(-0.22, 0.42, 0.62), r=0.28, h=0.72, mat_wood=mat_plank, mat_iron=mat_iron),
        make_grain_sack("MC_Sack1", loc=(0.28, 0.36, 0.62), rot_deg=(4.0, -8.0, 18.0), radius=0.24, height=0.58, mat_burlap=mat_burlap, mat_rope=mat_rope),
        make_grain_sack("MC_Sack2", loc=(0.22, -0.22, 0.62), rot_deg=(-6.0, 10.0, -24.0), radius=0.23, height=0.52, mat_burlap=mat_burlap, mat_rope=mat_rope),
        make_box_at("MC_Crate", (0.54, 0.54, 0.36), loc=(-0.24, -0.34, 0.80), bevel=0.02, mat=mat_oak),
    ]
    for ai, (ax, ay) in enumerate([(-0.36, -0.44), (-0.18, -0.44), (-0.28, -0.26), (-0.10, -0.26)]):
        parts.append(make_sphere_at(f"MC_Ap{ai}", 0.085, loc=(ax, ay, 0.98), mat=mat_apple if ai % 2 == 0 else mat_citrus))
    o = join_objects("MarketHandcart", parts)
    o.location = Vector((0.0, 6.0, 0.0))

    # =========================================================================
    # 8. MarketProduceDisplay (Tiered Produce Stand w/ Ribbed Baskets & Fruit)
    # =========================================================================
    parts = [
        make_box_at("MPD_LegFL", (0.10, 0.10, 0.72), loc=(-0.86, -0.42, 0.36), bevel=0.015, mat=mat_oak),
        make_box_at("MPD_LegFR", (0.10, 0.10, 0.72), loc=(0.86, -0.42, 0.36), bevel=0.015, mat=mat_oak),
        make_box_at("MPD_LegBL", (0.10, 0.10, 1.12), loc=(-0.86, 0.42, 0.56), bevel=0.015, mat=mat_oak),
        make_box_at("MPD_LegBR", (0.10, 0.10, 1.12), loc=(0.86, 0.42, 0.56), bevel=0.015, mat=mat_oak),
        make_box_at("MPD_Shelf1", (1.92, 0.96, 0.09), loc=(0.0, 0.0, 0.74), rot_deg=(-16.0, 0.0, 0.0), bevel=0.02, mat=mat_plank),
        make_box_at("MPD_Shelf2", (1.92, 0.48, 0.09), loc=(0.0, 0.24, 1.08), rot_deg=(-14.0, 0.0, 0.0), bevel=0.02, mat=mat_plank),
    ]
    # 3 ribbed wicker baskets on lower tier + 3 on upper tier brimming with fruit, greens & loaves!
    basket_specs = [
        (-0.58, -0.14, 0.74, mat_apple, 0.075),
        (0.0, -0.14, 0.74, mat_greens, 0.09),
        (0.58, -0.14, 0.74, mat_citrus, 0.078),
        (-0.56, 0.24, 1.10, mat_bread, 0.10),
        (0.0, 0.24, 1.10, mat_apple, 0.075),
        (0.56, 0.24, 1.10, mat_greens, 0.088),
    ]
    for bi, (bx, by, bz, fmat, fr) in enumerate(basket_specs):
        bprof = [(0.19, 0.0), (0.24, 0.14), (0.26, 0.24), (0.23, 0.24), (0.20, 0.14)]
        parts.append(make_lathe(f"MPD_Bsk{bi}", bprof, loc=(bx, by, bz), rot_deg=(-12.0, 0.0, 0.0), segs=12, mat=mat_wicker))
        for fi, (ox, oy, oz) in enumerate([(-0.08, -0.05, 0.22), (0.08, -0.05, 0.22), (0.0, 0.06, 0.23), (0.0, -0.01, 0.29)]):
            sc = (1.3, 0.85, 0.75) if fmat == mat_bread else (1.0, 1.0, 0.92)
            parts.append(make_sphere_at(f"MPD_Fr{bi}_{fi}", fr, loc=(bx + ox, by + oy, bz + oz), scale=sc, mat=fmat))
    o = join_objects("MarketProduceDisplay", parts)
    o.location = Vector((5.0, 6.0, 0.0))

    # =========================================================================
    # 9. MarketPotteryStand (Table w/ 5 Lathe-Turned Greek Terracotta Amphorae!)
    # =========================================================================
    parts = [
        make_box_at("MPS_Top", (2.10, 0.92, 0.10), loc=(0.0, 0.0, 0.82), bevel=0.02, mat=mat_plank),
        make_box_at("MPS_L1", (0.10, 0.10, 0.82), loc=(-0.92, -0.34, 0.41), bevel=0.015, mat=mat_oak),
        make_box_at("MPS_L2", (0.10, 0.10, 0.82), loc=(0.92, -0.34, 0.41), bevel=0.015, mat=mat_oak),
        make_box_at("MPS_L3", (0.10, 0.10, 0.82), loc=(-0.92, 0.34, 0.41), bevel=0.015, mat=mat_oak),
        make_box_at("MPS_L4", (0.10, 0.10, 0.82), loc=(0.92, 0.34, 0.41), bevel=0.015, mat=mat_oak),
        make_box_at("MPS_LowShelf", (1.92, 0.76, 0.07), loc=(0.0, 0.0, 0.26), bevel=0.015, mat=mat_plank),
        # Terracotta Greek amphorae on tabletop & beside legs!
        make_amphora("MPS_A1", loc=(-0.68, 0.06, 0.87), height=0.66, r_belly=0.19, mat=mat_terracotta),
        make_amphora("MPS_A2", loc=(-0.18, -0.06, 0.87), height=0.52, r_belly=0.16, mat=mat_terracotta_lt),
        make_amphora("MPS_A3", loc=(0.30, 0.08, 0.87), height=0.72, r_belly=0.20, mat=mat_terracotta),
        make_amphora("MPS_A4", loc=(0.74, -0.04, 0.87), height=0.48, r_belly=0.14, mat=mat_brass),
        make_amphora("MPS_A5", loc=(-0.44, 0.0, 0.30), height=0.46, r_belly=0.16, mat=mat_terracotta_lt),
        make_amphora("MPS_A6", loc=(0.48, -0.62, 0.0), height=0.76, r_belly=0.22, mat=mat_terracotta),
    ]
    o = join_objects("MarketPotteryStand", parts)
    o.location = Vector((10.0, 6.0, 0.0))

    # =========================================================================
    # 10. MarketClothRack (A-Frame Wooden Display w/ Wavy Draped Cloth Bolts)
    # =========================================================================
    parts = [
        make_rod("MCR_LegFL", (-0.88, -0.44, 0.0), (-0.88, 0.0, 1.88), 0.055, 0.048, 6, mat_oak),
        make_rod("MCR_LegBL", (-0.88, 0.44, 0.0), (-0.88, 0.0, 1.88), 0.055, 0.048, 6, mat_oak),
        make_rod("MCR_LegFR", (0.88, -0.44, 0.0), (0.88, 0.0, 1.88), 0.055, 0.048, 6, mat_oak),
        make_rod("MCR_LegBR", (0.88, 0.44, 0.0), (0.88, 0.0, 1.88), 0.055, 0.048, 6, mat_oak),
        make_rod("MCR_BarTop", (-0.98, 0.0, 1.82), (0.98, 0.0, 1.82), 0.042, 0.042, 8, mat_plank),
        make_rod("MCR_BarMid", (-0.94, -0.22, 1.10), (0.94, -0.22, 1.10), 0.036, 0.036, 8, mat_plank),
        # Three sculpted draped wavy cloth lengths hanging cleanly over the top rail!
        make_draped_cloth_sheet("MCR_Drape1", 0.50, 1.18, sag=0.04, wave_amp=0.035, loc=(-0.54, -0.14, 1.24), rot_deg=(78.0, 0.0, 0.0), mat=mat_cloth_red),
        make_draped_cloth_sheet("MCR_Drape2", 0.50, 1.24, sag=0.04, wave_amp=0.035, loc=(0.0, -0.14, 1.20), rot_deg=(76.0, 0.0, 0.0), mat=mat_cloth_blue),
        make_draped_cloth_sheet("MCR_Drape3", 0.50, 1.12, sag=0.04, wave_amp=0.035, loc=(0.54, -0.14, 1.26), rot_deg=(80.0, 0.0, 0.0), mat=mat_cloth_gold),
        # Rolled fabric bolts stacked at base
        make_rod("MCR_Bolt1", (-0.65, 0.0, 0.16), (0.05, 0.0, 0.16), 0.13, 0.13, 10, mat_cloth_cream),
        make_rod("MCR_Bolt2", (0.12, 0.0, 0.16), (0.76, 0.0, 0.16), 0.13, 0.13, 10, mat_cloth_red),
        make_rod("MCR_Bolt3", (-0.30, 0.0, 0.38), (0.40, 0.0, 0.38), 0.12, 0.12, 10, mat_cloth_blue),
    ]
    o = join_objects("MarketClothRack", parts)
    o.location = Vector((15.0, 6.0, 0.0))

    # =========================================================================
    # 11. TavernTableSet (Oak Trestle Table, Twin Benches, Tankards & Candle!)
    # =========================================================================
    parts = [
        # Heavy oak tabletop + twin A-frame trestles + stretcher beam
        make_box_at("TTS_Top", (2.15, 0.96, 0.10), loc=(0.0, 0.0, 0.80), bevel=0.025, mat=mat_plank),
        make_box_at("TTS_FootL", (0.14, 0.84, 0.10), loc=(-0.74, 0.0, 0.05), bevel=0.015, mat=mat_oak),
        make_box_at("TTS_FootR", (0.14, 0.84, 0.10), loc=(0.74, 0.0, 0.05), bevel=0.015, mat=mat_oak),
        make_box_at("TTS_LegL", (0.14, 0.24, 0.72), loc=(-0.74, 0.0, 0.42), bevel=0.02, mat=mat_oak),
        make_box_at("TTS_LegR", (0.14, 0.24, 0.72), loc=(0.74, 0.0, 0.42), bevel=0.02, mat=mat_oak),
        make_box_at("TTS_Stretch", (1.68, 0.10, 0.10), loc=(0.0, 0.0, 0.24), bevel=0.015, mat=mat_oak),
        # Twin wooden benches flanking the table
        make_box_at("TTS_BenchF", (1.92, 0.34, 0.08), loc=(0.0, -0.78, 0.46), bevel=0.02, mat=mat_plank),
        make_box_at("TTS_BFL1", (0.10, 0.28, 0.44), loc=(-0.68, -0.78, 0.22), bevel=0.015, mat=mat_oak),
        make_box_at("TTS_BFL2", (0.10, 0.28, 0.44), loc=(0.68, -0.78, 0.22), bevel=0.015, mat=mat_oak),
        make_box_at("TTS_BenchB", (1.92, 0.34, 0.08), loc=(0.0, 0.78, 0.46), bevel=0.02, mat=mat_plank),
        make_box_at("TTS_BBL1", (0.10, 0.28, 0.44), loc=(-0.68, 0.78, 0.22), bevel=0.015, mat=mat_oak),
        make_box_at("TTS_BBL2", (0.10, 0.28, 0.44), loc=(0.68, 0.78, 0.22), bevel=0.015, mat=mat_oak),
        # Tabletop feast: wooden tankards, brass pitcher, bread loaf, glowing brass candlestick!
        make_lathe("TTS_Tank1", [(0.065, 0.0), (0.072, 0.08), (0.062, 0.17)], loc=(-0.56, -0.18, 0.85), segs=10, mat=mat_oak),
        make_lathe("TTS_Tank2", [(0.065, 0.0), (0.072, 0.08), (0.062, 0.17)], loc=(0.48, 0.16, 0.85), segs=10, mat=mat_oak),
        make_lathe("TTS_Flagon", [(0.08, 0.0), (0.105, 0.11), (0.065, 0.24), (0.085, 0.29)], loc=(-0.20, 0.14, 0.85), segs=12, mat=mat_brass),
        make_lathe("TTS_Plate", [(0.16, 0.0), (0.19, 0.03)], loc=(0.52, -0.16, 0.85), segs=12, mat=mat_plank),
        make_sphere_at("TTS_Bread", 0.11, loc=(0.52, -0.16, 0.91), scale=(1.25, 0.88, 0.65), mat=mat_bread),
        make_lathe("TTS_CandleBase", [(0.085, 0.0), (0.03, 0.04), (0.035, 0.14)], loc=(0.08, -0.02, 0.85), segs=10, mat=mat_brass),
        make_rod("TTS_Candle", (0.08, -0.02, 0.98), (0.08, -0.02, 1.15), 0.024, 0.022, 8, mat_cloth_cream),
        make_sphere_at("TTS_Flame", 0.036, loc=(0.08, -0.02, 1.19), scale=(0.75, 0.75, 1.45), mat=mat_amber),
    ]
    o = join_objects("TavernTableSet", parts)
    o.location = Vector((20.0, 6.0, 0.0))

    # =========================================================================
    # 12. AleKegCradle (Twin Horizontal Hooped Oak Ale Kegs w/ Brass Spigots)
    # =========================================================================
    parts = [
        make_box_at("AKC_RackL", (0.14, 0.96, 0.42), loc=(-0.44, 0.0, 0.21), bevel=0.02, mat=mat_oak),
        make_box_at("AKC_RackR", (0.14, 0.96, 0.42), loc=(0.44, 0.0, 0.21), bevel=0.02, mat=mat_oak),
        make_box_at("AKC_Cross1", (1.02, 0.12, 0.12), loc=(0.0, -0.34, 0.18), bevel=0.015, mat=mat_oak),
        make_box_at("AKC_Cross2", (1.02, 0.12, 0.12), loc=(0.0, 0.34, 0.18), bevel=0.015, mat=mat_oak),
        # Two horizontal barrels resting in cradle!
        make_barrel("AKC_KegL", loc=(-0.44, -0.44, 0.68), rot_deg=(-90.0, 0.0, 0.0), r=0.32, h=0.88, mat_wood=mat_plank, mat_iron=mat_iron),
        make_barrel("AKC_KegR", loc=(0.44, -0.44, 0.68), rot_deg=(-90.0, 0.0, 0.0), r=0.32, h=0.88, mat_wood=mat_oak, mat_iron=mat_iron),
        # Brass spigots protruding forward (-Y) + drip bucket below
        make_rod("AKC_SpigL", (-0.44, -0.44, 0.56), (-0.44, -0.60, 0.56), 0.026, 0.022, 6, mat_brass),
        make_rod("AKC_SpigR", (0.44, -0.44, 0.56), (0.44, -0.60, 0.56), 0.026, 0.022, 6, mat_brass),
        make_lathe("AKC_Drip", [(0.13, 0.0), (0.17, 0.30), (0.15, 0.30), (0.12, 0.06)], loc=(-0.44, -0.62, 0.0), segs=12, mat=mat_plank),
    ]
    o = join_objects("AleKegCradle", parts)
    o.location = Vector((25.0, 6.0, 0.0))

    # =========================================================================
    # 13. VillageStreetLamp (Stone Plinth + Wrought-Iron Scroll + Hex Lantern)
    # =========================================================================
    parts = [
        # Stepped limestone base plinth
        make_lathe("VSL_Plinth", [(0.34, 0.0), (0.34, 0.18), (0.26, 0.24), (0.22, 0.56), (0.16, 0.62)], segs=8, mat=mat_limestone),
        # Fluted wrought-iron lamppost shaft + collars
        make_rod("VSL_Pole", (0.0, 0.0, 0.58), (0.0, 0.0, 3.65), 0.068, 0.044, 10, mat_iron),
        make_lathe("VSL_Collar1", [(0.095, 1.40), (0.105, 1.46), (0.08, 1.54)], segs=10, mat=mat_brass),
        make_lathe("VSL_Collar2", [(0.082, 2.85), (0.092, 2.90), (0.072, 2.96)], segs=10, mat=mat_brass),
        make_rod("VSL_Finial", (0.0, 0.0, 3.62), (0.0, 0.0, 3.92), 0.065, 0.012, 8, mat_brass),
        # Graceful curved S-scroll iron hanging arm (extending toward -Y)
        make_curved_tube(
            "VSL_Arm",
            [(0.0, 0.0, 3.38), (0.0, -0.26, 3.62), (0.0, -0.62, 3.58), (0.0, -0.82, 3.36)],
            [0.036, 0.030, 0.026, 0.024],
            segments=8,
            mat=mat_iron,
        ),
        make_curved_tube(
            "VSL_Scroll",
            [(0.0, 0.0, 2.92), (0.0, -0.24, 3.16), (0.0, -0.50, 3.46)],
            [0.024, 0.022, 0.020],
            segments=6,
            mat=mat_iron,
        ),
        # Hexagonal caged amber lantern hanging from the arm tip!
        make_rod("VSL_Chain", (0.0, -0.82, 3.36), (0.0, -0.82, 3.18), 0.016, 0.016, 6, mat_iron),
        make_lathe("VSL_LanCap", [(0.22, 3.04), (0.12, 3.14), (0.04, 3.20)], loc=(0.0, -0.82, 0.0), segs=6, mat=mat_iron),
        make_lathe("VSL_LanGlass", [(0.14, 2.66), (0.18, 3.04)], loc=(0.0, -0.82, 0.0), segs=6, mat=mat_amber),
        make_lathe("VSL_LanBot", [(0.05, 2.54), (0.16, 2.66)], loc=(0.0, -0.82, 0.0), segs=6, mat=mat_iron),
    ]
    for ci in range(6):
        ang = 2.0 * math.pi * ci / 6.0
        parts.append(make_rod(
            f"VSL_Cage{ci}",
            (0.15 * math.cos(ang), -0.82 + 0.15 * math.sin(ang), 2.66),
            (0.19 * math.cos(ang), -0.82 + 0.19 * math.sin(ang), 3.04),
            0.012, 0.012, 4, mat_iron
        ))
    o = join_objects("VillageStreetLamp", parts)
    o.location = Vector((0.0, 12.0, 0.0))

    # =========================================================================
    # 14. FirewoodShelter (Timber Woodshed Packed w/ Split Logs + Axe Stump)
    # =========================================================================
    parts = [
        make_box_at("FWS_Base", (1.88, 0.92, 0.10), loc=(-0.22, 0.0, 0.05), bevel=0.02, mat=mat_oak),
        make_box_at("FWS_PL1", (0.11, 0.11, 1.56), loc=(-1.08, -0.38, 0.80), bevel=0.015, mat=mat_oak),
        make_box_at("FWS_PR1", (0.11, 0.11, 1.56), loc=(0.64, -0.38, 0.80), bevel=0.015, mat=mat_oak),
        make_box_at("FWS_PL2", (0.11, 0.11, 1.24), loc=(-1.08, 0.38, 0.64), bevel=0.015, mat=mat_oak),
        make_box_at("FWS_PR2", (0.11, 0.11, 1.24), loc=(0.64, 0.38, 0.64), bevel=0.015, mat=mat_oak),
        make_box_at("FWS_Roof", (2.12, 1.18, 0.12), loc=(-0.22, 0.0, 1.46), rot_deg=(-18.0, 0.0, 0.0), bevel=0.02, mat=mat_slate),
        # Side chopping block with embedded woodcutter's axe!
        make_lathe("FWS_Chop", [(0.26, 0.0), (0.24, 0.56)], loc=(1.12, -0.14, 0.0), segs=10, mat=mat_bark),
        make_box_at("FWS_AxeB", (0.04, 0.16, 0.16), loc=(1.12, -0.14, 0.62), rot_deg=(12.0, 0.0, 22.0), bevel=0.01, mat=mat_steel),
        make_rod("FWS_AxeH", (1.12, -0.14, 0.66), (1.36, -0.46, 1.14), 0.024, 0.022, 6, mat_plank),
    ]
    # Stacked neat rows of split firewood logs
    for row in range(5):
        n_logs = 7 if row % 2 == 0 else 6
        x_start = -0.94 if row % 2 == 0 else -0.82
        z_l = 0.20 + row * 0.18
        for li in range(n_logs):
            lx = x_start + li * 0.235
            parts.append(make_rod(f"FWS_Log_{row}_{li}", (lx, -0.34, z_l), (lx, 0.34, z_l), 0.095, 0.090, 7, mat_bark if (li + row) % 2 == 0 else mat_plank))
    o = join_objects("FirewoodShelter", parts)
    o.location = Vector((5.0, 12.0, 0.0))

    # =========================================================================
    # 15. StoneFlowerPlanter (Carved Limestone Planter Box w/ Sage & Blooms!)
    # =========================================================================
    parts = [
        make_box_at("SFP_Foot", (1.82, 0.82, 0.14), loc=(0.0, 0.0, 0.07), bevel=0.03, mat=mat_stone),
        make_box_at("SFP_Body", (1.66, 0.68, 0.50), loc=(0.0, 0.0, 0.36), bevel=0.035, mat=mat_limestone),
        make_box_at("SFP_Rim", (1.84, 0.84, 0.12), loc=(0.0, 0.0, 0.64), bevel=0.03, mat=mat_limestone),
        make_box_at("SFP_Soil", (1.56, 0.58, 0.08), loc=(0.0, 0.0, 0.66), bevel=0.01, mat=mat_soil),
    ]
    # Lush sculpted Mediterranean botanical foliage (layered angled leaves/fronds + bright blossoms!)
    leaf_clusters = [
        (-0.58, 0.02, mat_greens),
        (-0.20, -0.04, mat_sage),
        (0.20, 0.04, mat_greens),
        (0.58, -0.02, mat_sage),
    ]
    for ci, (cx, cy, lmat) in enumerate(leaf_clusters):
        # 7 angled tapered sage/rosemary fronds radiating from each clump
        for fi in range(7):
            ang = fi * (math.tau / 7.0) + ci * 0.45
            reach = 0.22 + 0.06 * ((fi + ci) % 2)
            tip_z = 0.94 + 0.12 * ((fi + ci) % 3) * 0.5
            parts.append(make_rod(
                f"SFP_Leaf_{ci}_{fi}",
                (cx + 0.03 * math.cos(ang), cy + 0.03 * math.sin(ang), 0.67),
                (cx + reach * math.cos(ang), cy + reach * math.sin(ang), tip_z),
                0.048, 0.012, 5, lmat
            ))
        # Upright central sprigs
        parts.append(make_rod(f"SFP_Mid_{ci}", (cx, cy, 0.67), (cx + 0.04, cy - 0.02, 1.06), 0.045, 0.014, 5, lmat))
    blooms = [
        (-0.62, -0.08, 1.02, mat_bloom_red),
        (-0.46, 0.10, 1.05, mat_bloom_gold),
        (-0.22, -0.10, 1.08, mat_bloom_lav),
        (-0.06, 0.08, 1.10, mat_bloom_red),
        (0.18, -0.08, 1.06, mat_bloom_gold),
        (0.34, 0.10, 1.04, mat_bloom_lav),
        (0.54, -0.06, 1.00, mat_bloom_red),
        (0.66, 0.06, 0.98, mat_bloom_gold),
    ]
    for fli, (fx, fy, fz, fmat) in enumerate(blooms):
        parts.append(make_rod(f"SFP_Stem{fli}", (fx * 0.96, fy * 0.85, 0.70), (fx, fy, fz - 0.02), 0.014, 0.010, 4, mat_greens))
        parts.append(make_sphere_at(f"SFP_Flw{fli}", 0.056, loc=(fx, fy, fz), scale=(1.15, 1.15, 0.68), segs=7, rings=5, mat=fmat))
    o = join_objects("StoneFlowerPlanter", parts)
    o.location = Vector((10.0, 12.0, 0.0))

    # =========================================================================
    # 16. VillageCrateCluster (Expedition Crates, Barrel, Coiled Rope & Lantern)
    # =========================================================================
    parts = [
        # Large cross-braced expedition crate
        make_box_at("VCC_Cr1", (0.86, 0.72, 0.68), loc=(-0.38, 0.12, 0.34), rot_deg=(0.0, 0.0, 10.0), bevel=0.025, mat=mat_plank),
        make_box_at("VCC_Cr1RimT", (0.90, 0.76, 0.08), loc=(-0.38, 0.12, 0.66), rot_deg=(0.0, 0.0, 10.0), bevel=0.015, mat=mat_oak),
        make_box_at("VCC_Cr1RimB", (0.90, 0.76, 0.08), loc=(-0.38, 0.12, 0.04), rot_deg=(0.0, 0.0, 10.0), bevel=0.015, mat=mat_oak),
        # Smaller crate stacked diagonally on top
        make_box_at("VCC_Cr2", (0.54, 0.48, 0.44), loc=(-0.44, 0.16, 0.90), rot_deg=(0.0, 0.0, -18.0), bevel=0.02, mat=mat_oak),
        # Iron-hooped oak barrel beside the crates
        make_barrel("VCC_Bar", loc=(0.44, 0.18, 0.0), r=0.31, h=0.82, mat_wood=mat_plank, mat_iron=mat_iron),
        # Tied burlap grain sack leaning against front
        make_grain_sack("VCC_Sack", loc=(0.06, -0.44, 0.0), rot_deg=(8.0, -4.0, 14.0), radius=0.26, height=0.58, mat_burlap=mat_burlap, mat_rope=mat_rope),
        # Coiled hemp rope + glowing brass expedition lantern on top of the barrel!
        make_lathe("VCC_Rope1", [(0.14, 0.68), (0.24, 0.72), (0.22, 0.80), (0.12, 0.80)], loc=(-0.05, 0.05, 0.0), segs=12, mat=mat_rope),
        make_lathe("VCC_LanBase", [(0.10, 0.82), (0.11, 0.86)], loc=(0.44, 0.18, 0.0), segs=8, mat=mat_brass),
        make_lathe("VCC_LanGlow", [(0.08, 0.86), (0.09, 1.06)], loc=(0.44, 0.18, 0.0), segs=8, mat=mat_amber),
        make_lathe("VCC_LanCap", [(0.12, 1.06), (0.04, 1.14)], loc=(0.44, 0.18, 0.0), segs=8, mat=mat_brass),
    ]
    o = join_objects("VillageCrateCluster", parts)
    o.location = Vector((15.0, 12.0, 0.0))

    # Recenter each root object's geometry cleanly at its own local origin so Godot instancing is exact!
    for obj in list(bpy.context.scene.objects):
        if obj.type == "MESH":
            obj.location = Vector((0.0, 0.0, 0.0))

    out_path = os.path.join(ROOT_DIR, "game", "assets", "models", "village_clutter.glb")
    export_glb(out_path)
    print(f"Exported {len([o for o in bpy.context.scene.objects if o.type == 'MESH'])} village clutter assets to {out_path}")


if __name__ == "__main__":
    build_village_clutter()
