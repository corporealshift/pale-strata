"""Build the 3D Frontier Town & Pale Shelf Overworld architectural kit (overworld_kit.glb).

Exports 16 modular surface props using Pale Strata's weathered limestone, frontier timber,
slate roofs, canvas awnings, calcified dry town well, broken surface aqueduct arches,
subsidence chasm markers, windswept cypress/scrub trees, and sunken ruin portals.
"""

import math
import os
import sys
import bpy
import bmesh
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import (
    apply_box_uv,
    export_glb,
    load_pbr_material,
    make_curved_tube,
    make_rock_shard,
    reset_scene,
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
    apply_box_uv(obj, 0.5)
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


def main() -> None:
    reset_scene()
    repo_root = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
    tex_dir = os.path.join(repo_root, "game", "assets", "textures")
    out_glb = os.path.join(repo_root, "game", "assets", "models", "overworld_kit.glb")

    # Shared PBR materials
    mat_limestone = load_pbr_material("OW_Limestone", tex_dir, "stone_pillar", base_color=(0.94, 0.90, 0.82, 1.0), roughness=0.88, uv_scale=0.55)
    mat_flagstone = load_pbr_material("OW_Flagstone", tex_dir, "stone_flagstone", base_color=(0.88, 0.84, 0.76, 1.0), roughness=0.86, uv_scale=0.6)
    mat_slate_roof = load_pbr_material("OW_SlateRoof", tex_dir, "stone_pillar", base_color=(0.30, 0.36, 0.44, 1.0), roughness=0.76, uv_scale=0.8)
    mat_timber = load_pbr_material("OW_Timber", tex_dir, "", base_color=(0.28, 0.19, 0.12, 1.0), roughness=0.84)
    mat_plaster = load_pbr_material("OW_Plaster", tex_dir, "stone_pillar", base_color=(0.82, 0.77, 0.67, 1.0), roughness=0.90, uv_scale=0.9)
    mat_canvas_amber = load_pbr_material("OW_CanvasAmber", tex_dir, "", base_color=(0.68, 0.44, 0.22, 1.0), roughness=0.92)
    mat_canvas_teal = load_pbr_material("OW_CanvasTeal", tex_dir, "", base_color=(0.20, 0.42, 0.48, 1.0), roughness=0.92)
    mat_iron = load_pbr_material("OW_Iron", tex_dir, "", base_color=(0.20, 0.22, 0.25, 1.0), metallic=0.82, roughness=0.45)
    mat_brass = load_pbr_material("OW_Brass", tex_dir, "", base_color=(0.76, 0.58, 0.26, 1.0), metallic=0.85, roughness=0.32)
    mat_foliage = load_pbr_material("OW_Foliage", tex_dir, "", base_color=(0.24, 0.36, 0.21, 1.0), roughness=0.86)
    mat_foliage_light = load_pbr_material("OW_FoliageLight", tex_dir, "", base_color=(0.36, 0.46, 0.26, 1.0), roughness=0.84)
    mat_grass_gold = load_pbr_material("OW_GrassGold", tex_dir, "", base_color=(0.56, 0.52, 0.28, 1.0), roughness=0.88)
    mat_agave = load_pbr_material("OW_Agave", tex_dir, "", base_color=(0.22, 0.40, 0.36, 1.0), roughness=0.72)
    mat_blossom = load_pbr_material("OW_Blossom", tex_dir, "", base_color=(0.94, 0.78, 0.42, 1.0), roughness=0.65, emission_color=(0.90, 0.68, 0.28, 1.0), emission_strength=0.35)
    mat_moss_turf = load_pbr_material("OW_MossTurf", tex_dir, "stone_flagstone", base_color=(0.32, 0.42, 0.24, 1.0), roughness=0.94, uv_scale=0.55)
    mat_ochre_earth = load_pbr_material("OW_OchreEarth", tex_dir, "stone_pillar", base_color=(0.54, 0.44, 0.31, 1.0), roughness=0.95, uv_scale=0.50)
    mat_strata_dark = load_pbr_material("OW_StrataDark", tex_dir, "stone_pillar", base_color=(0.64, 0.58, 0.49, 1.0), roughness=0.92, uv_scale=0.45)
    mat_amber_glow = load_pbr_material("OW_AmberGlow", tex_dir, "", base_color=(1.0, 0.80, 0.38, 1.0), roughness=0.2, emission_color=(1.0, 0.66, 0.22, 1.0), emission_strength=4.5)
    mat_cyan_glow = load_pbr_material("OW_CyanGlow", tex_dir, "", base_color=(0.45, 0.94, 1.0, 1.0), roughness=0.2, emission_color=(0.24, 0.88, 1.0, 1.0), emission_strength=3.6)
    mat_fissure_glow = load_pbr_material("OW_FissureGlow", tex_dir, "", base_color=(0.14, 0.56, 0.68, 1.0), roughness=0.3, emission_color=(0.14, 0.72, 0.86, 1.0), emission_strength=1.45)

    # 1. CalcifiedWell — iconic Act I Town Centerpiece (dry limestone well choked with humming cyan crystals!)
    parts = [
        make_rod("CW_Base", (0, 0, 0.0), (0, 0, 0.22), 1.65, 1.52, 12, mat_flagstone),
        make_rod("CW_Rim", (0, 0, 0.22), (0, 0, 1.12), 1.24, 1.28, 12, mat_limestone),
        make_rod("CW_Pit", (0, 0, 0.24), (0, 0, 0.96), 0.92, 0.92, 10, mat_iron),
        make_rod("CW_PostL", (-1.12, 0, 0.95), (-1.12, 0, 2.95), 0.11, 0.09, 6, mat_timber),
        make_rod("CW_PostR", (1.12, 0, 0.95), (1.12, 0, 2.95), 0.11, 0.09, 6, mat_timber),
        make_rod("CW_Beam", (-1.28, 0, 2.86), (1.28, 0, 2.86), 0.09, 0.09, 6, mat_timber),
        make_box("CW_RoofL", (2.65, 1.15, 0.12), mat_slate_roof, loc=(0, -0.46, 3.22)),
        make_box("CW_RoofR", (2.65, 1.15, 0.12), mat_slate_roof, loc=(0, 0.46, 3.22)),
        # Calcified cyan crystal veins choking the dry well mouth
        make_rock_shard("CW_Crys1", (0.28, 0.26, 0.72), subdiv=1, amp=0.05, mat=mat_cyan_glow, seed=1),
        make_rock_shard("CW_Crys2", (0.22, 0.22, 0.56), subdiv=1, amp=0.05, mat=mat_cyan_glow, seed=2),
        make_rock_shard("CW_Crys3", (0.20, 0.24, 0.48), subdiv=1, amp=0.04, mat=mat_cyan_glow, seed=3),
    ]
    parts[6].rotation_euler = (0.48, 0, 0)
    parts[7].rotation_euler = (-0.48, 0, 0)
    parts[8].location = Vector((0.35, -0.18, 1.05))
    parts[8].rotation_euler = (0.25, 0.35, 0.1)
    parts[9].location = Vector((-0.42, 0.22, 1.02))
    parts[9].rotation_euler = (-0.30, -0.22, 0.2)
    parts[10].location = Vector((0.08, 0.42, 0.98))
    parts[10].rotation_euler = (-0.35, 0.15, 0.0)
    obj = join_objects("CalcifiedWell", parts)
    obj.location = Vector((0.0, 0.0, 0.0))

    # 2. GuildHallBuilding — Archivist Guild stone & timber lodge with glowing survey windows & banner
    parts = [
        make_box("GH_Plinth", (7.4, 5.4, 0.55), mat_flagstone, loc=(0, 0, 0.275)),
        make_box("GH_Walls", (6.8, 4.8, 3.5), mat_plaster, loc=(0, 0, 2.30)),
        make_box("GH_QuoinFL", (0.55, 0.55, 3.65), mat_limestone, loc=(-3.25, -2.25, 2.35)),
        make_box("GH_QuoinFR", (0.55, 0.55, 3.65), mat_limestone, loc=(3.25, -2.25, 2.35)),
        make_box("GH_QuoinBL", (0.55, 0.55, 3.65), mat_limestone, loc=(-3.25, 2.25, 2.35)),
        make_box("GH_QuoinBR", (0.55, 0.55, 3.65), mat_limestone, loc=(3.25, 2.25, 2.35)),
        make_box("GH_DoorFrame", (1.85, 0.32, 2.55), mat_limestone, loc=(0, -2.42, 1.80)),
        make_box("GH_DoorWood", (1.36, 0.18, 2.25), mat_timber, loc=(0, -2.46, 1.65)),
        make_box("GH_WinL", (1.15, 0.18, 1.15), mat_amber_glow, loc=(-1.85, -2.42, 2.45)),
        make_box("GH_WinR", (1.15, 0.18, 1.15), mat_amber_glow, loc=(1.85, -2.42, 2.45)),
        make_box("GH_RoofF", (7.5, 3.4, 0.28), mat_slate_roof, loc=(0, -1.25, 4.65)),
        make_box("GH_RoofB", (7.5, 3.4, 0.28), mat_slate_roof, loc=(0, 1.25, 4.65)),
        make_box("GH_Ridge", (7.6, 0.36, 0.32), mat_timber, loc=(0, 0, 5.42)),
        make_box("GH_Banner", (0.85, 0.08, 1.85), mat_canvas_teal, loc=(0, -2.62, 3.65)),
    ]
    parts[10].rotation_euler = (0.52, 0, 0)
    parts[11].rotation_euler = (-0.52, 0, 0)
    obj = join_objects("GuildHallBuilding", parts)
    obj.location = Vector((10.0, 0.0, 0.0))

    # 3. FrontierHouse — compact limestone-and-timber frontier dwelling for Town perimeter
    parts = [
        make_box("FH_Plinth", (4.8, 4.0, 0.45), mat_flagstone, loc=(0, 0, 0.225)),
        make_box("FH_Walls", (4.4, 3.6, 2.85), mat_plaster, loc=(0, 0, 1.85)),
        make_box("FH_BeamF", (4.55, 0.22, 0.22), mat_timber, loc=(0, -1.82, 2.95)),
        make_box("FH_Door", (1.05, 0.16, 1.95), mat_timber, loc=(-0.7, -1.82, 1.40)),
        make_box("FH_Win", (0.90, 0.16, 0.85), mat_amber_glow, loc=(0.95, -1.82, 1.95)),
        make_box("FH_RoofF", (4.9, 2.5, 0.24), mat_slate_roof, loc=(0, -0.92, 3.78)),
        make_box("FH_RoofB", (4.9, 2.5, 0.24), mat_slate_roof, loc=(0, 0.92, 3.78)),
        make_box("FH_Chimney", (0.75, 0.75, 1.65), mat_limestone, loc=(1.45, 0.75, 4.25)),
    ]
    parts[5].rotation_euler = (0.52, 0, 0)
    parts[6].rotation_euler = (-0.52, 0, 0)
    obj = join_objects("FrontierHouse", parts)
    obj.location = Vector((20.0, 0.0, 0.0))

    # 4. MerchantStall — striped frontier awning stall with crates & lanterns
    parts = [
        make_box("MS_Counter", (2.8, 1.1, 1.05), mat_timber, loc=(0, 0, 0.525)),
        make_rod("MS_PostFL", (-1.3, -0.45, 0), (-1.3, -0.45, 2.45), 0.08, 0.08, 6, mat_timber),
        make_rod("MS_PostFR", (1.3, -0.45, 0), (1.3, -0.45, 2.45), 0.08, 0.08, 6, mat_timber),
        make_rod("MS_PostBL", (-1.3, 0.55, 0), (-1.3, 0.55, 2.75), 0.08, 0.08, 6, mat_timber),
        make_rod("MS_PostBR", (1.3, 0.55, 0), (1.3, 0.55, 2.75), 0.08, 0.08, 6, mat_timber),
        make_box("MS_Awning", (3.1, 1.75, 0.10), mat_canvas_amber, loc=(0, 0.05, 2.62)),
        make_box("MS_Crate", (0.65, 0.65, 0.60), mat_timber, loc=(-1.75, 0.15, 0.30)),
        make_rod("MS_Lantern", (1.3, -0.58, 2.15), (1.3, -0.58, 1.82), 0.11, 0.11, 8, mat_amber_glow),
    ]
    parts[5].rotation_euler = (0.24, 0, 0)
    obj = join_objects("MerchantStall", parts)
    obj.location = Vector((28.0, 0.0, 0.0))

    # 5. SmithForge — glowing stone hearth, chimney, anvil & weapon rack
    parts = [
        make_box("SF_Hearth", (2.2, 1.6, 1.15), mat_limestone, loc=(0, 0.35, 0.575)),
        make_box("SF_Coals", (1.2, 0.9, 0.20), mat_amber_glow, loc=(0, 0.25, 1.16)),
        make_box("SF_Hood", (2.1, 1.3, 1.65), mat_limestone, loc=(0, 0.55, 2.55)),
        make_box("SF_AnvilBase", (0.70, 0.70, 0.55), mat_timber, loc=(-1.65, -0.45, 0.275)),
        make_box("SF_AnvilTop", (0.85, 0.38, 0.32), mat_iron, loc=(-1.65, -0.45, 0.72)),
        make_rod("SF_PostL", (-2.1, -0.85, 0), (-2.1, -0.85, 2.65), 0.09, 0.09, 6, mat_timber),
        make_rod("SF_PostR", (1.4, -0.85, 0), (1.4, -0.85, 2.65), 0.09, 0.09, 6, mat_timber),
        make_box("SF_Roof", (4.0, 2.3, 0.16), mat_slate_roof, loc=(-0.35, -0.1, 2.85)),
    ]
    parts[7].rotation_euler = (0.18, 0, 0)
    obj = join_objects("SmithForge", parts)
    obj.location = Vector((36.0, 0.0, 0.0))

    # 6. SurveyBoard — wooden Archivist Guild map board with pinned parchment & lantern
    parts = [
        make_rod("SB_PostL", (-1.05, 0, 0), (-1.05, 0, 2.25), 0.08, 0.08, 6, mat_timber),
        make_rod("SB_PostR", (1.05, 0, 0), (1.05, 0, 2.25), 0.08, 0.08, 6, mat_timber),
        make_box("SB_Board", (2.05, 0.14, 1.25), mat_timber, loc=(0, 0, 1.48)),
        make_box("SB_Map", (1.68, 0.06, 0.92), mat_plaster, loc=(0, -0.09, 1.48)),
        make_box("SB_Cap", (2.35, 0.55, 0.14), mat_slate_roof, loc=(0, 0, 2.26)),
        make_rod("SB_Glow", (0.0, -0.22, 2.15), (0.0, -0.22, 1.92), 0.09, 0.09, 6, mat_amber_glow),
    ]
    obj = join_objects("SurveyBoard", parts)
    obj.location = Vector((44.0, 0.0, 0.0))

    # 7. DryAqueductSpan — monumental broken ancient aqueduct arch spanning the Pale Shelf!
    parts = [
        make_box("AQ_PierL", (1.35, 1.55, 5.4), mat_limestone, loc=(-3.2, 0, 2.7)),
        make_box("AQ_PierR", (1.35, 1.55, 5.4), mat_limestone, loc=(3.2, 0, 2.7)),
        make_box("AQ_Lintel", (8.2, 1.65, 1.15), mat_limestone, loc=(0, 0, 5.55)),
        make_box("AQ_ChannelL", (8.2, 0.28, 0.65), mat_flagstone, loc=(0, -0.68, 6.35)),
        make_box("AQ_ChannelR", (8.2, 0.28, 0.65), mat_flagstone, loc=(0, 0.68, 6.35)),
        make_curved_tube("AQ_Arch", [(-2.6, 0, 3.0), (-1.9, 0, 4.45), (0.0, 0, 4.95), (1.9, 0, 4.45), (2.6, 0, 3.0)], [0.44]*5, 8, mat_limestone),
    ]
    obj = join_objects("DryAqueductSpan", parts)
    obj.location = Vector((0.0, 12.0, 0.0))

    # 8. RuinEntrancePortal — dramatic sunken staircase portal framed by glowing First-Builder monoliths!
    parts = [
        make_box("RE_PillarL", (1.25, 1.35, 4.6), mat_limestone, loc=(-2.35, 0, 2.3)),
        make_box("RE_PillarR", (1.25, 1.35, 4.6), mat_limestone, loc=(2.35, 0, 2.3)),
        make_box("RE_Lintel", (6.4, 1.55, 0.95), mat_limestone, loc=(0, 0, 4.75)),
        make_box("RE_Step1", (3.6, 1.1, 0.35), mat_flagstone, loc=(0, -0.85, 0.175)),
        make_box("RE_Step2", (3.4, 1.1, 0.22), mat_flagstone, loc=(0, 0.15, 0.05)),
        make_box("RE_PortalVoid", (3.5, 0.35, 4.0), mat_iron, loc=(0, 0.35, 2.0)),
        make_box("RE_RuneL", (0.18, 0.22, 2.8), mat_cyan_glow, loc=(-1.72, -0.64, 2.2)),
        make_box("RE_RuneR", (0.18, 0.22, 2.8), mat_cyan_glow, loc=(1.72, -0.64, 2.2)),
        make_box("RE_RuneTop", (2.6, 0.22, 0.22), mat_cyan_glow, loc=(0.0, -0.76, 4.65)),
    ]
    obj = join_objects("RuinEntrancePortal", parts)
    obj.location = Vector((12.0, 12.0, 0.0))

    # 9. LimestoneCrag — sculpted rugged Pale Shelf rock spire/outcrop
    parts = [
        make_rock_shard("LC_Main", (3.2, 2.6, 2.9), subdiv=2, amp=0.22, mat=mat_limestone, seed=51),
        make_rock_shard("LC_Side", (2.0, 1.8, 1.65), subdiv=2, amp=0.16, mat=mat_flagstone, seed=52),
    ]
    parts[0].location = Vector((0, 0, 1.1))
    parts[1].location = Vector((1.4, -0.6, 0.65))
    obj = join_objects("LimestoneCrag", parts)
    obj.location = Vector((22.0, 12.0, 0.0))

    # 10. ScrubCypress — windswept dry-plateau tree
    parts = [
        make_curved_tube("SC_Trunk", [(0, 0, 0), (0.12, 0.08, 1.2), (0.28, -0.05, 2.6), (0.42, 0.05, 3.8)], [0.22, 0.16, 0.11, 0.05], 7, mat_timber),
        make_rock_shard("SC_Canopy1", (1.65, 1.55, 1.45), subdiv=2, amp=0.16, mat=mat_foliage, seed=61),
        make_rock_shard("SC_Canopy2", (1.35, 1.25, 1.25), subdiv=2, amp=0.14, mat=mat_foliage, seed=62),
        make_rock_shard("SC_Canopy3", (1.10, 1.05, 1.05), subdiv=2, amp=0.12, mat=mat_foliage, seed=63),
    ]
    parts[1].location = Vector((0.32, 0.0, 2.75))
    parts[2].location = Vector((0.55, 0.25, 3.65))
    parts[3].location = Vector((0.05, -0.35, 3.30))
    obj = join_objects("ScrubCypress", parts)
    obj.location = Vector((30.0, 12.0, 0.0))

    # 11. TrailCairn — Archivist Guild stone waymarker with amber lantern
    parts = [
        make_rock_shard("TC_Base", (0.95, 0.90, 0.55), subdiv=2, amp=0.06, mat=mat_limestone, seed=71),
        make_rock_shard("TC_Mid", (0.68, 0.64, 0.50), subdiv=2, amp=0.05, mat=mat_limestone, seed=72),
        make_rod("TC_Pole", (0, 0, 0.55), (0, 0, 2.35), 0.06, 0.05, 6, mat_timber),
        make_rod("TC_Arm", (0, 0, 2.20), (0.55, 0, 2.20), 0.04, 0.04, 6, mat_iron),
        make_rod("TC_Lamp", (0.52, 0, 2.15), (0.52, 0, 1.82), 0.12, 0.10, 8, mat_amber_glow),
    ]
    parts[0].location = Vector((0, 0, 0.25))
    parts[1].location = Vector((0, 0, 0.72))
    obj = join_objects("TrailCairn", parts)
    obj.location = Vector((38.0, 12.0, 0.0))

    # 12. TownGateArch — fortified frontier stone gate leading from Town onto the Pale Shelf
    parts = [
        make_box("TG_TowerL", (2.0, 2.0, 4.6), mat_limestone, loc=(-3.2, 0, 2.3)),
        make_box("TG_TowerR", (2.0, 2.0, 4.6), mat_limestone, loc=(3.2, 0, 2.3)),
        make_box("TG_Bridge", (5.2, 1.4, 0.95), mat_limestone, loc=(0, 0, 4.15)),
        make_box("TG_BannerL", (0.72, 0.08, 1.65), mat_canvas_amber, loc=(-3.2, -1.06, 3.0)),
        make_box("TG_BannerR", (0.72, 0.08, 1.65), mat_canvas_amber, loc=(3.2, -1.06, 3.0)),
        make_rod("TG_LampL", (-2.15, -0.95, 2.9), (-2.15, -0.95, 2.55), 0.14, 0.12, 8, mat_amber_glow),
        make_rod("TG_LampR", (2.15, -0.95, 2.9), (2.15, -0.95, 2.55), 0.14, 0.12, 8, mat_amber_glow),
    ]
    obj = join_objects("TownGateArch", parts)
    obj.location = Vector((46.0, 12.0, 0.0))

    # 13. SubsidenceCrack — glowing turquoise mineral fissure splitting the surface plateau!
    parts = [
        make_box("SC_Fissure", (4.6, 0.34, 0.04), mat_fissure_glow, loc=(0, 0, 0.02)),
        make_rock_shard("SC_Lip1", (1.6, 0.65, 0.36), subdiv=1, amp=0.06, mat=mat_limestone, seed=81),
        make_rock_shard("SC_Lip2", (1.5, 0.60, 0.32), subdiv=1, amp=0.06, mat=mat_limestone, seed=82),
        make_rock_shard("SC_Lip3", (1.4, 0.55, 0.30), subdiv=1, amp=0.06, mat=mat_flagstone, seed=83),
    ]
    parts[1].location = Vector((-1.3, 0.45, 0.14))
    parts[2].location = Vector((1.2, -0.42, 0.12))
    parts[3].location = Vector((-0.2, -0.45, 0.11))
    obj = join_objects("SubsidenceCrack", parts)
    obj.location = Vector((0.0, 24.0, 0.0))

    # 14. LayeredMesaRock — dramatic stratified limestone spire formation with mossy ledges
    parts = [
        make_rock_shard("MR_Base", (4.4, 3.6, 1.4), subdiv=2, amp=0.24, mat=mat_strata_dark, seed=101),
        make_rock_shard("MR_Mid1", (3.5, 2.8, 1.3), subdiv=2, amp=0.22, mat=mat_limestone, seed=102),
        make_rock_shard("MR_Mid2", (2.6, 2.2, 1.25), subdiv=2, amp=0.20, mat=mat_strata_dark, seed=103),
        make_rock_shard("MR_Cap", (1.8, 1.5, 0.95), subdiv=2, amp=0.16, mat=mat_limestone, seed=104),
        make_rock_shard("MR_Moss1", (1.5, 1.3, 0.32), subdiv=2, amp=0.08, mat=mat_moss_turf, seed=105),
        make_rock_shard("MR_Side", (2.1, 1.7, 1.55), subdiv=2, amp=0.18, mat=mat_limestone, seed=106),
    ]
    parts[0].location = Vector((0.0, 0.0, 0.55))
    parts[1].location = Vector((-0.25, 0.18, 1.55))
    parts[2].location = Vector((-0.38, 0.25, 2.55))
    parts[3].location = Vector((-0.20, 0.12, 3.45))
    parts[4].location = Vector((0.85, -0.45, 1.15))
    parts[5].location = Vector((1.55, -0.65, 0.65))
    obj = join_objects("LayeredMesaRock", parts)
    obj.location = Vector((10.0, 24.0, 0.0))

    # 15. NaturalStoneArch — wind-carved natural limestone arch framing overworld trails
    parts = [
        make_curved_tube(
            "NA_Span",
            [(-3.2, 0.0, 0.0), (-2.9, 0.15, 2.0), (-1.8, -0.1, 3.6), (0.0, 0.0, 4.15), (1.8, 0.12, 3.55), (2.9, -0.1, 1.9), (3.2, 0.0, 0.0)],
            [1.15, 0.92, 0.72, 0.64, 0.76, 0.95, 1.18],
            8,
            mat_limestone,
        ),
        make_rock_shard("NA_FootL", (2.4, 2.1, 1.3), subdiv=2, amp=0.18, mat=mat_strata_dark, seed=111),
        make_rock_shard("NA_FootR", (2.3, 2.0, 1.3), subdiv=2, amp=0.18, mat=mat_strata_dark, seed=112),
        make_rock_shard("NA_Moss", (1.6, 1.1, 0.35), subdiv=2, amp=0.08, mat=mat_moss_turf, seed=113),
    ]
    parts[1].location = Vector((-3.2, 0.0, 0.45))
    parts[2].location = Vector((3.2, 0.0, 0.45))
    parts[3].location = Vector((-0.6, 0.0, 4.35))
    obj = join_objects("NaturalStoneArch", parts)
    obj.location = Vector((22.0, 24.0, 0.0))

    # 16. MossyBoulderCluster — weathered limestone boulders with clinging turf & pebbles
    parts = [
        make_rock_shard("MB_1", (1.9, 1.6, 1.25), subdiv=2, amp=0.16, mat=mat_limestone, seed=121),
        make_rock_shard("MB_2", (1.35, 1.2, 0.90), subdiv=2, amp=0.14, mat=mat_strata_dark, seed=122),
        make_rock_shard("MB_3", (0.95, 0.85, 0.62), subdiv=2, amp=0.10, mat=mat_limestone, seed=123),
        make_rock_shard("MB_Moss", (1.45, 1.25, 0.38), subdiv=2, amp=0.07, mat=mat_moss_turf, seed=124),
        make_rock_shard("MB_Shrub", (0.90, 0.85, 0.65), subdiv=2, amp=0.12, mat=mat_foliage_light, seed=125),
    ]
    parts[0].location = Vector((0.0, 0.0, 0.50))
    parts[1].location = Vector((1.15, -0.42, 0.38))
    parts[2].location = Vector((-0.92, -0.58, 0.25))
    parts[3].location = Vector((0.15, 0.12, 0.92))
    parts[4].location = Vector((-0.65, 0.55, 0.35))
    obj = join_objects("MossyBoulderCluster", parts)
    obj.location = Vector((34.0, 24.0, 0.0))

    # 17. AncientGnarledTree — dramatic wind-twisted plateau cedar with flaring roots & layered boughs
    parts = [
        make_curved_tube("AT_Trunk", [(0, 0, 0), (0.18, -0.10, 1.1), (-0.12, 0.14, 2.3), (0.24, 0.08, 3.5), (0.52, -0.05, 4.4)], [0.42, 0.30, 0.23, 0.16, 0.08], 8, mat_timber),
        make_curved_tube("AT_BranchL", [(-0.08, 0.12, 2.25), (-0.95, 0.42, 2.95), (-1.65, 0.55, 3.25)], [0.16, 0.11, 0.05], 6, mat_timber),
        make_curved_tube("AT_BranchR", [(0.16, 0.05, 2.85), (1.05, -0.45, 3.45), (1.75, -0.58, 3.70)], [0.15, 0.10, 0.05], 6, mat_timber),
        make_curved_tube("AT_Root1", [(0.1, 0.0, 0.45), (0.75, 0.45, 0.08), (1.35, 0.70, 0.0)], [0.16, 0.10, 0.03], 5, mat_timber),
        make_curved_tube("AT_Root2", [(-0.1, 0.0, 0.45), (-0.80, -0.35, 0.08), (-1.40, -0.60, 0.0)], [0.16, 0.10, 0.03], 5, mat_timber),
        make_curved_tube("AT_Root3", [(0.0, -0.1, 0.40), (0.20, -0.85, 0.06), (0.35, -1.35, 0.0)], [0.14, 0.09, 0.03], 5, mat_timber),
        make_rock_shard("AT_Can1", (2.6, 2.3, 1.45), subdiv=2, amp=0.22, mat=mat_foliage, seed=131),
        make_rock_shard("AT_Can2", (2.1, 1.9, 1.25), subdiv=2, amp=0.20, mat=mat_foliage_light, seed=132),
        make_rock_shard("AT_Can3", (2.0, 1.8, 1.15), subdiv=2, amp=0.18, mat=mat_foliage, seed=133),
        make_rock_shard("AT_Can4", (1.6, 1.5, 1.05), subdiv=2, amp=0.16, mat=mat_foliage_light, seed=134),
    ]
    parts[6].location = Vector((0.35, 0.0, 4.45))
    parts[7].location = Vector((-1.55, 0.52, 3.45))
    parts[8].location = Vector((1.65, -0.52, 3.85))
    parts[9].location = Vector((0.95, 0.65, 4.85))
    obj = join_objects("AncientGnarledTree", parts)
    obj.location = Vector((44.0, 24.0, 0.0))

    # 18. WildGrassTuft — lush arching fan of golden-olive steppe grass blades!
    parts = []
    for i in range(11):
        ang = (i / 11.0) * math.tau + (i % 3) * 0.17
        h = 0.62 + (i % 4) * 0.14
        lean = 0.34 + (i % 3) * 0.12
        dx, dy = math.cos(ang), math.sin(ang)
        m = mat_grass_gold if (i % 2 == 0) else mat_foliage_light
        parts.append(
            make_curved_tube(
                f"WG_{i}",
                [(dx * 0.08, dy * 0.08, 0.0), (dx * (lean * 0.55), dy * (lean * 0.55), h * 0.58), (dx * lean, dy * lean, h)],
                [0.045, 0.032, 0.008],
                4,
                m,
            )
        )
    obj = join_objects("WildGrassTuft", parts)
    obj.location = Vector((0.0, 34.0, 0.0))

    # 19. FloweringScrubBush — dense sage dryland bush speckled with warm amber blossoms!
    parts = [
        make_rock_shard("FS_B1", (1.35, 1.25, 0.85), subdiv=2, amp=0.14, mat=mat_foliage, seed=141),
        make_rock_shard("FS_B2", (1.05, 0.95, 0.72), subdiv=2, amp=0.12, mat=mat_foliage_light, seed=142),
        make_rock_shard("FS_B3", (0.85, 0.90, 0.62), subdiv=2, amp=0.10, mat=mat_foliage, seed=143),
    ]
    parts[0].location = Vector((0.0, 0.0, 0.38))
    parts[1].location = Vector((0.42, -0.25, 0.34))
    parts[2].location = Vector((-0.38, 0.28, 0.30))
    for bi, bp in enumerate([(0.25, 0.22, 0.76), (-0.30, -0.18, 0.70), (0.55, -0.20, 0.64), (-0.42, 0.32, 0.58), (0.05, -0.42, 0.62)]):
        fl = make_rock_shard(f"FS_Fl{bi}", (0.16, 0.16, 0.14), subdiv=1, amp=0.02, mat=mat_blossom, seed=145 + bi)
        fl.location = Vector(bp)
        parts.append(fl)
    obj = join_objects("FloweringScrubBush", parts)
    obj.location = Vector((8.0, 34.0, 0.0))

    # 20. PlateauAgave — sharp architectural blue-green succulent rosette thriving in rocky ground!
    parts = []
    for ring, (count, length, pitch, z_off) in enumerate([(8, 0.85, 0.42, 0.05), (6, 0.62, 0.78, 0.12)]):
        for i in range(count):
            ang = (i / float(count)) * math.tau + ring * 0.45
            dx, dy = math.cos(ang), math.sin(ang)
            parts.append(
                make_curved_tube(
                    f"AG_{ring}_{i}",
                    [(dx * 0.06, dy * 0.06, z_off), (dx * length * 0.52, dy * length * 0.52, z_off + length * pitch * 0.62), (dx * length, dy * length, z_off + length * pitch)],
                    [0.09, 0.065, 0.012],
                    4,
                    mat_agave,
                )
            )
    obj = join_objects("PlateauAgave", parts)
    obj.location = Vector((16.0, 34.0, 0.0))

    # 21. WeatheredObelisk — leaning moss-draped ancient First-Builder survey obelisk
    parts = [
        make_box("WO_Base", (1.35, 1.35, 0.45), mat_strata_dark, loc=(0, 0, 0.22)),
        make_rod("WO_Shaft", (0, 0, 0.40), (0.28, -0.18, 3.25), 0.46, 0.24, 4, mat_limestone, flat=True),
        make_rod("WO_Tip", (0.28, -0.18, 3.25), (0.34, -0.22, 3.85), 0.24, 0.02, 4, mat_limestone, flat=True),
        make_box("WO_Rune", (0.14, 0.52, 1.35), mat_fissure_glow, loc=(0.12, -0.08, 1.85), rot=(0.06, 0.09, 0.0)),
    ]
    obj = join_objects("WeatheredObelisk", parts)
    obj.location = Vector((24.0, 34.0, 0.0))

    # 22. RuinedSupplyWagon — abandoned Archivist Guild cart with broken wheel & crates
    parts = [
        make_box("RW_Bed", (2.4, 1.45, 0.16), mat_timber, loc=(0, 0, 0.72), rot=(0.12, -0.16, 0.0)),
        make_box("RW_SideL", (2.35, 0.10, 0.52), mat_timber, loc=(0, -0.68, 1.02), rot=(0.12, -0.16, 0.0)),
        make_box("RW_SideR", (2.35, 0.10, 0.52), mat_timber, loc=(0, 0.68, 1.02), rot=(0.12, -0.16, 0.0)),
        make_rod("RW_Wheel1", (0.2, -0.82, 0.58), (0.2, -0.92, 0.58), 0.58, 0.58, 12, mat_timber),
        make_rod("RW_Wheel2", (-1.55, 0.95, 0.12), (-1.55, 0.95, 0.22), 0.54, 0.54, 12, mat_timber),
        make_box("RW_Crate1", (0.68, 0.62, 0.58), mat_timber, loc=(0.45, 0.05, 1.08), rot=(0.12, -0.16, 0.25)),
        make_box("RW_Tarp", (1.25, 1.35, 0.14), mat_canvas_teal, loc=(-0.55, 0.0, 1.15), rot=(0.18, -0.22, 0.1)),
    ]
    obj = join_objects("RuinedSupplyWagon", parts)
    obj.location = Vector((34.0, 34.0, 0.0))

    # 23. OverworldMossPatch & OverworldEarthPatch — organic contoured ground cover slabs
    mp = make_rock_shard("OverworldMossPatch", (5.8, 4.6, 0.18), subdiv=2, amp=0.05, mat=mat_moss_turf, seed=161)
    mp.location = Vector((0.0, 44.0, 0.0))

    ep = make_rock_shard("OverworldEarthPatch", (6.2, 5.0, 0.16), subdiv=2, amp=0.04, mat=mat_ochre_earth, seed=162)
    ep.location = Vector((12.0, 44.0, 0.0))

    for obj_i in bpy.data.objects:
        if obj_i.type == "MESH":
            apply_box_uv(obj_i, scale=0.35)

    export_glb(out_glb)


if __name__ == "__main__":
    main()
