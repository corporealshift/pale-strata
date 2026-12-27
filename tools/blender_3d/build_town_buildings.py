#!/usr/bin/env python3
"""
Builds distinct architectural town buildings for Chalkhead Settlement:
  game/assets/models/town_buildings.glb

Includes:
  - TavernInn ("The Sunken Flask" 2-story timber-and-stone inn with warm glowing windows,
    porch canopy, wooden kegs, hanging lantern sign & stone chimney)
  - ApothecaryHouse (stone herbalist cottage with drying rack, glowing alchemy shelves & porch)
  - ArchivistChapel (weathered pale-limestone sanctuary with Gothic archway, glowing lancets & bell gable)
  - SupplyBarnDepot (open-sided timber expedition barn with stacked ore crates, barrels & lanterns)
  - MarketCanopyStall (crimson-ochre striped market stall with counter, wares & lantern)
  - GateWatchTower (fortified square limestone gatehouse tower flanking the north gate)
"""

import bpy
import math
import os
import sys
from mathutils import Vector

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)
from common import (
    reset_scene,
    export_glb,
    make_beveled_box,
    make_curved_tube,
    load_pbr_material,
)

ROOT_DIR = os.path.dirname(os.path.dirname(SCRIPT_DIR))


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


def make_rod(name, p0, p1, r0, r1, segments, mat):
    return make_curved_tube(name, [p0, p1], [r0, r1], segments=segments, mat=mat)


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


def build_town_buildings():
    reset_scene()
    mat_stone = load_pbr_material("TB_Stone", "stone_pillar")
    mat_plaster = make_flat_mat("TB_Plaster", (0.80, 0.75, 0.65), rough=0.90)
    mat_wood = make_flat_mat("TB_Timber", (0.28, 0.19, 0.12), rough=0.86)
    mat_plank = make_flat_mat("TB_Plank", (0.40, 0.28, 0.18), rough=0.84)
    mat_slate = make_flat_mat("TB_SlateRoof", (0.20, 0.24, 0.30), rough=0.82)
    mat_terracotta = make_flat_mat("TB_TerracottaRoof", (0.54, 0.26, 0.18), rough=0.82)
    mat_canvas_red = make_flat_mat("TB_CanvasRed", (0.62, 0.20, 0.16), rough=0.90)
    mat_canvas_cream = make_flat_mat("TB_CanvasCream", (0.82, 0.76, 0.62), rough=0.90)
    mat_iron = make_flat_mat("TB_Iron", (0.22, 0.24, 0.27), rough=0.45, metal=0.80)
    mat_brass = make_flat_mat("TB_Brass", (0.76, 0.58, 0.24), rough=0.35, metal=0.85)
    mat_warm = make_flat_mat("TB_WarmGlow", (1.0, 0.78, 0.34), rough=0.20, emission=(1.0, 0.68, 0.24), em_strength=3.2)
    mat_cyan = make_flat_mat("TB_CyanGlow", (0.36, 0.92, 1.0), rough=0.18, emission=(0.24, 0.88, 1.0), em_strength=3.0)
    mat_herb = make_flat_mat("TB_HerbGreen", (0.26, 0.44, 0.24), rough=0.88)
    mat_door = make_flat_mat("TB_Door", (0.18, 0.12, 0.08), rough=0.88)

    # =========================================================================
    # 1. TavernInn ("The Sunken Flask" — 2-story timber-framed stone tavern!)
    # =========================================================================
    parts = [
        # Ground floor stone base
        make_beveled_box("TI_Base", (7.4, 5.2, 2.7), bevel=0.06, mat=mat_stone, center_offset=(0, 0, 1.35)),
        # Overhanging half-timbered upper floor
        make_beveled_box("TI_Upper", (8.0, 5.8, 2.5), bevel=0.05, mat=mat_plaster, center_offset=(0, 0, 3.85)),
        # Pitched slate roof (twin sloped slabs + ridge cap)
        make_beveled_box("TI_RoofA", (8.6, 3.6, 0.34), bevel=0.04, mat=mat_slate, center_offset=(0, -1.55, 5.75)),
        make_beveled_box("TI_RoofB", (8.6, 3.6, 0.34), bevel=0.04, mat=mat_slate, center_offset=(0, 1.55, 5.75)),
        make_beveled_box("TI_Ridge", (8.8, 0.52, 0.45), bevel=0.04, mat=mat_wood, center_offset=(0, 0, 6.45)),
        # Stone chimney rising out the back-right
        make_beveled_box("TI_Chim", (1.15, 1.15, 7.6), bevel=0.05, mat=mat_stone, center_offset=(3.1, 1.6, 3.8)),
        # Heavy arched doorway & warm glowing tavern windows (front = -Y in Blender -> +Z in Godot!)
        make_beveled_box("TI_Door", (1.35, 0.18, 2.2), bevel=0.03, mat=mat_door, center_offset=(0.0, -2.62, 1.1)),
        make_beveled_box("TI_WinL1", (1.25, 0.14, 1.05), bevel=0.02, mat=mat_warm, center_offset=(-2.2, -2.62, 1.45)),
        make_beveled_box("TI_WinR1", (1.25, 0.14, 1.05), bevel=0.02, mat=mat_warm, center_offset=(2.2, -2.62, 1.45)),
        make_beveled_box("TI_WinL2", (1.15, 0.14, 1.05), bevel=0.02, mat=mat_warm, center_offset=(-2.2, -2.92, 3.9)),
        make_beveled_box("TI_WinC2", (1.15, 0.14, 1.05), bevel=0.02, mat=mat_warm, center_offset=(0.0, -2.92, 3.9)),
        make_beveled_box("TI_WinR2", (1.15, 0.14, 1.05), bevel=0.02, mat=mat_warm, center_offset=(2.2, -2.92, 3.9)),
        # Timber framing beams on upper story
        make_beveled_box("TI_BeamH1", (8.12, 5.92, 0.22), bevel=0.02, mat=mat_wood, center_offset=(0, 0, 2.70)),
        make_beveled_box("TI_BeamH2", (8.12, 5.92, 0.22), bevel=0.02, mat=mat_wood, center_offset=(0, 0, 5.02)),
        # Front porch canopy + support posts + tavern ale barrels + hanging tavern sign!
        make_beveled_box("TI_PorchRoof", (5.2, 1.75, 0.20), bevel=0.03, mat=mat_plank, center_offset=(0, -3.45, 2.48)),
        make_rod("TI_PostL", (-2.3, -4.15, 0), (-2.3, -4.15, 2.45), 0.11, 0.11, 6, mat_wood),
        make_rod("TI_PostR", (2.3, -4.15, 0), (2.3, -4.15, 2.45), 0.11, 0.11, 6, mat_wood),
        make_rod("TI_Keg1", (-3.0, -3.2, 0), (-3.0, -3.2, 0.95), 0.34, 0.34, 10, mat_plank),
        make_rod("TI_Keg2", (-2.2, -3.4, 0), (-2.2, -3.4, 0.88), 0.32, 0.32, 10, mat_plank),
        make_rod("TI_SignArm", (2.3, -4.15, 2.2), (3.4, -4.15, 2.2), 0.04, 0.04, 6, mat_iron),
        make_beveled_box("TI_Sign", (0.85, 0.08, 0.65), bevel=0.02, mat=mat_brass, center_offset=(3.0, -4.15, 1.75)),
    ]
    parts[2].rotation_euler.x = math.radians(28.0)
    parts[3].rotation_euler.x = math.radians(-28.0)
    o = join_objects("TavernInn", parts)
    o.location = Vector((0.0, 0.0, 0.0))

    # =========================================================================
    # 2. ApothecaryHouse (Herbalist & Tonic Shop with glowing vial shelf!)
    # =========================================================================
    parts = [
        make_beveled_box("AP_Base", (5.2, 4.4, 2.9), bevel=0.06, mat=mat_stone, center_offset=(0, 0, 1.45)),
        make_beveled_box("AP_RoofA", (5.8, 2.8, 0.28), bevel=0.04, mat=mat_terracotta, center_offset=(0, -1.2, 3.5)),
        make_beveled_box("AP_RoofB", (5.8, 2.8, 0.28), bevel=0.04, mat=mat_terracotta, center_offset=(0, 1.2, 3.5)),
        make_beveled_box("AP_Door", (1.1, 0.16, 2.05), bevel=0.03, mat=mat_door, center_offset=(-1.1, -2.22, 1.02)),
        make_beveled_box("AP_Win", (1.6, 0.14, 1.05), bevel=0.02, mat=mat_cyan, center_offset=(1.1, -2.22, 1.55)),
        # Exterior apothecary counter & glowing tonic flasks + hanging herb bundles
        make_beveled_box("AP_Counter", (2.4, 0.85, 0.95), bevel=0.03, mat=mat_plank, center_offset=(1.1, -2.75, 0.48)),
        make_rod("AP_Flask1", (0.5, -2.75, 0.96), (0.5, -2.75, 1.38), 0.12, 0.05, 8, mat_cyan),
        make_rod("AP_Flask2", (1.0, -2.75, 0.96), (1.0, -2.75, 1.32), 0.11, 0.05, 8, mat_warm),
        make_rod("AP_Flask3", (1.5, -2.75, 0.96), (1.5, -2.75, 1.42), 0.12, 0.05, 8, mat_herb),
        make_beveled_box("AP_Awning", (2.8, 1.35, 0.14), bevel=0.02, mat=mat_herb, center_offset=(1.1, -2.85, 2.38)),
        make_beveled_box("AP_Chim", (0.85, 0.85, 4.9), bevel=0.04, mat=mat_stone, center_offset=(-1.9, 1.4, 2.45)),
    ]
    parts[1].rotation_euler.x = math.radians(26.0)
    parts[2].rotation_euler.x = math.radians(-26.0)
    o = join_objects("ApothecaryHouse", parts)
    o.location = Vector((12.0, 0.0, 0.0))

    # =========================================================================
    # 3. ArchivistChapel (Pale-limestone sanctuary with bell gable & glowing lancets!)
    # =========================================================================
    parts = [
        make_beveled_box("AC_Nave", (5.8, 7.6, 4.2), bevel=0.07, mat=mat_stone, center_offset=(0, 0, 2.1)),
        make_beveled_box("AC_RoofA", (3.6, 8.0, 0.32), bevel=0.04, mat=mat_slate, center_offset=(-1.45, 0, 5.05)),
        make_beveled_box("AC_RoofB", (3.6, 8.0, 0.32), bevel=0.04, mat=mat_slate, center_offset=(1.45, 0, 5.05)),
        # Tall front bell-gable steeple
        make_beveled_box("AC_Gable", (2.2, 0.65, 2.6), bevel=0.05, mat=mat_stone, center_offset=(0, -3.55, 6.2)),
        make_rod("AC_Bell", (0, -3.55, 5.8), (0, -3.55, 6.45), 0.36, 0.14, 10, mat_brass),
        # Portal & stained cyan-gold lancet windows
        make_beveled_box("AC_Portal", (1.8, 0.25, 2.75), bevel=0.04, mat=mat_door, center_offset=(0, -3.82, 1.38)),
        make_beveled_box("AC_LancetC", (0.75, 0.16, 1.55), bevel=0.02, mat=mat_cyan, center_offset=(0, -3.82, 3.95)),
        make_beveled_box("AC_SideW1", (0.16, 0.85, 1.85), bevel=0.02, mat=mat_warm, center_offset=(-2.92, -1.6, 2.35)),
        make_beveled_box("AC_SideW2", (0.16, 0.85, 1.85), bevel=0.02, mat=mat_warm, center_offset=(-2.92, 1.6, 2.35)),
        make_beveled_box("AC_SideW3", (0.16, 0.85, 1.85), bevel=0.02, mat=mat_warm, center_offset=(2.92, -1.6, 2.35)),
        make_beveled_box("AC_SideW4", (0.16, 0.85, 1.85), bevel=0.02, mat=mat_warm, center_offset=(2.92, 1.6, 2.35)),
        # Side stone buttresses
        make_beveled_box("AC_But1", (0.55, 0.65, 3.6), bevel=0.04, mat=mat_stone, center_offset=(-3.1, 0.0, 1.8)),
        make_beveled_box("AC_But2", (0.55, 0.65, 3.6), bevel=0.04, mat=mat_stone, center_offset=(3.1, 0.0, 1.8)),
    ]
    parts[1].rotation_euler.y = math.radians(-32.0)
    parts[2].rotation_euler.y = math.radians(32.0)
    o = join_objects("ArchivistChapel", parts)
    o.location = Vector((24.0, 0.0, 0.0))

    # =========================================================================
    # 4. SupplyBarnDepot (Open-front timber supply depot with crates & barrels!)
    # =========================================================================
    parts = [
        make_beveled_box("SB_Back", (6.2, 0.45, 3.0), bevel=0.04, mat=mat_plank, center_offset=(0, 1.8, 1.5)),
        make_beveled_box("SB_SideL", (0.42, 4.0, 3.0), bevel=0.04, mat=mat_plank, center_offset=(-3.0, 0, 1.5)),
        make_beveled_box("SB_SideR", (0.42, 4.0, 3.0), bevel=0.04, mat=mat_plank, center_offset=(3.0, 0, 1.5)),
        make_rod("SB_P1", (-3.0, -1.9, 0), (-3.0, -1.9, 3.0), 0.14, 0.14, 6, mat_wood),
        make_rod("SB_P2", (0.0, -1.9, 0), (0.0, -1.9, 3.0), 0.14, 0.14, 6, mat_wood),
        make_rod("SB_P3", (3.0, -1.9, 0), (3.0, -1.9, 3.0), 0.14, 0.14, 6, mat_wood),
        make_beveled_box("SB_Roof", (6.9, 4.8, 0.28), bevel=0.04, mat=mat_slate, center_offset=(0, 0.0, 3.35)),
        # Stacked crates & barrels inside depot
        make_beveled_box("SB_Cr1", (1.2, 1.2, 1.1), bevel=0.04, mat=mat_wood, center_offset=(-1.8, 0.6, 0.55)),
        make_beveled_box("SB_Cr2", (1.0, 1.0, 0.95), bevel=0.04, mat=mat_plank, center_offset=(-1.7, 0.55, 1.55)),
        make_beveled_box("SB_Cr3", (1.3, 1.1, 1.05), bevel=0.04, mat=mat_wood, center_offset=(1.6, 0.7, 0.52)),
        make_rod("SB_Bar1", (0.4, 0.6, 0), (0.4, 0.6, 1.0), 0.38, 0.38, 10, mat_plank),
        make_rod("SB_Bar2", (-0.4, 0.8, 0), (-0.4, 0.8, 1.0), 0.38, 0.38, 10, mat_plank),
        make_rod("SB_Lantern", (0.0, -1.85, 2.35), (0.0, -1.85, 2.75), 0.14, 0.12, 8, mat_warm),
    ]
    parts[6].rotation_euler.x = math.radians(-10.0)
    o = join_objects("SupplyBarnDepot", parts)
    o.location = Vector((0.0, 14.0, 0.0))

    # =========================================================================
    # 5. MarketCanopyStall (Bustling crimson-cream striped market booth!)
    # =========================================================================
    parts = [
        make_beveled_box("MC_Counter", (3.6, 1.1, 0.96), bevel=0.03, mat=mat_plank, center_offset=(0, 0, 0.48)),
        make_rod("MC_P1", (-1.75, -0.5, 0), (-1.75, -0.5, 2.65), 0.085, 0.085, 6, mat_wood),
        make_rod("MC_P2", (1.75, -0.5, 0), (1.75, -0.5, 2.65), 0.085, 0.085, 6, mat_wood),
        make_rod("MC_P3", (-1.75, 0.9, 0), (-1.75, 0.9, 2.25), 0.085, 0.085, 6, mat_wood),
        make_rod("MC_P4", (1.75, 0.9, 0), (1.75, 0.9, 2.25), 0.085, 0.085, 6, mat_wood),
        # Striped canvas awning panels
        make_beveled_box("MC_Can1", (0.95, 2.1, 0.09), bevel=0.02, mat=mat_canvas_red, center_offset=(-1.35, 0.15, 2.52)),
        make_beveled_box("MC_Can2", (0.95, 2.1, 0.09), bevel=0.02, mat=mat_canvas_cream, center_offset=(-0.45, 0.15, 2.52)),
        make_beveled_box("MC_Can3", (0.95, 2.1, 0.09), bevel=0.02, mat=mat_canvas_red, center_offset=(0.45, 0.15, 2.52)),
        make_beveled_box("MC_Can4", (0.95, 2.1, 0.09), bevel=0.02, mat=mat_canvas_cream, center_offset=(1.35, 0.15, 2.52)),
        # Wares on counter
        make_beveled_box("MC_Box", (0.75, 0.55, 0.36), bevel=0.02, mat=mat_wood, center_offset=(-0.95, 0.0, 1.14)),
        make_rod("MC_Jar1", (0.35, 0.0, 0.96), (0.35, 0.0, 1.38), 0.16, 0.09, 8, mat_terracotta),
        make_rod("MC_Jar2", (0.85, 0.05, 0.96), (0.85, 0.05, 1.32), 0.15, 0.08, 8, mat_brass),
    ]
    for ci in range(5, 9):
        parts[ci].rotation_euler.x = math.radians(-12.0)
    o = join_objects("MarketCanopyStall", parts)
    o.location = Vector((12.0, 14.0, 0.0))

    # =========================================================================
    # 6. GateWatchTower (Fortified limestone frontier gatehouse tower!)
    # =========================================================================
    parts = [
        make_beveled_box("GT_Base", (3.9, 3.9, 1.6), bevel=0.06, mat=mat_stone, center_offset=(0, 0, 0.8)),
        make_beveled_box("GT_Shaft", (3.3, 3.3, 5.2), bevel=0.06, mat=mat_stone, center_offset=(0, 0, 4.1)),
        make_beveled_box("GT_Crown", (3.8, 3.8, 0.55), bevel=0.05, mat=mat_stone, center_offset=(0, 0, 6.8)),
        make_beveled_box("GT_Win", (0.55, 0.15, 1.15), bevel=0.02, mat=mat_warm, center_offset=(0, -1.68, 4.5)),
        make_beveled_box("GT_Braz", (0.95, 0.95, 0.65), bevel=0.04, mat=mat_warm, center_offset=(0, 0, 7.4)),
    ]
    for mx in (-1.5, 0.0, 1.5):
        for my in (-1.5, 1.5):
            parts.append(make_beveled_box(f"GT_M_{mx}_{my}", (0.72, 0.48, 0.78), bevel=0.03, mat=mat_stone, center_offset=(mx, my, 7.45)))
    o = join_objects("GateWatchTower", parts)
    o.location = Vector((24.0, 14.0, 0.0))

    out_path = os.path.join(ROOT_DIR, "game", "assets", "models", "town_buildings.glb")
    export_glb(out_path)


if __name__ == "__main__":
    build_town_buildings()
