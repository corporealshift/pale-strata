#!/usr/bin/env python3
"""
Renders crisp, dramatically lit 160x160 transparent-background studio PNG icons
for ALL 28 equipment bases in Pale Strata directly from their real 3D models in
`game/assets/models/equipment_kit.glb` (+ 3 sculpted 3D talismans) into:
  game/assets/icons/items/<base_id>.png
"""

import bpy
import bmesh
import math
import os
from mathutils import Vector, Euler, Matrix

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
KIT_GLB = os.path.join(ROOT, "game", "assets", "models", "equipment_kit.glb")
OUT_DIR = os.path.join(ROOT, "game", "assets", "icons", "items")

# (base_id, kit_mesh_name, euler_deg, pad_scale)
ICON_SPECS = [
    # 7 Weapons (weapons run along -Y in equipment_kit.glb -> rotate X=90 to stand upright, Y=42 for crisp diagonal!)
    ("survey_pick", "Weapon_survey_pick", (84, 42, 10), 1.08),
    ("breach_maul", "Weapon_breach_maul", (84, 42, 12), 1.08),
    ("tuning_stave", "Weapon_tuning_stave", (84, 42, 10), 1.06),
    ("harpoon_bow", "Weapon_harpoon_bow", (54, 34, 48), 1.12),
    ("monolith_hammer", "Weapon_monolith_hammer", (84, 42, 14), 1.08),
    ("fissure_glaive", "Weapon_fissure_glaive", (84, 44, 10), 1.06),
    ("runed_waraxe", "Weapon_runed_waraxe", (84, 42, 12), 1.08),
    # 6 Helms (heroic 3/4 portrait!)
    ("miners_hood", "Helm_miners_hood", (12, 0, -28), 1.24),
    ("lamp_helm", "Helm_lamp_helm", (12, 0, -28), 1.24),
    ("chalk_mask", "Helm_chalk_mask", (10, 0, -22), 1.24),
    ("verdigris_diving_helm", "Helm_verdigris_diving_helm", (12, 0, -28), 1.24),
    ("ossuary_crown", "Helm_ossuary_crown", (16, 0, -26), 1.24),
    ("surveyor_tricorne", "Helm_surveyor_tricorne", (16, 0, -28), 1.24),
    # 6 Chests (3/4 heroic cuirass presentation)
    ("padded_vest", "Chest_padded_vest", (10, 0, -24), 1.22),
    ("shoring_plate", "Chest_shoring_plate", (10, 0, -24), 1.22),
    ("strata_cuirass", "Chest_strata_cuirass", (10, 0, -24), 1.22),
    ("archivist_mantle", "Chest_archivist_mantle", (10, 0, -24), 1.22),
    ("dredger_harness", "Chest_dredger_harness", (10, 0, -24), 1.22),
    ("stalker_carapace", "Chest_stalker_carapace", (10, 0, -24), 1.22),
    # 3 Gloves
    ("rope_wraps", "Glove_rope_wraps", (22, -26, -24), 1.26),
    ("riveted_grips", "Glove_riveted_grips", (22, -26, -24), 1.26),
    ("crystal_gauntlets", "Glove_crystal_gauntlets", (22, -26, -24), 1.26),
    # 3 Boots
    ("hobnail_boots", "Boot_hobnail_boots", (14, 0, -36), 1.24),
    ("shaft_runners", "Boot_shaft_runners", (14, 0, -36), 1.24),
    ("dredger_greaves", "Boot_dredger_greaves", (14, 0, -36), 1.24),
]


def make_mat(name, color, rough=0.45, metal=0.2, emission=None, em_str=0.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if emission is not None and em_str > 0.0:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = em_str
    return mat


def make_bm_obj(name, bm, mat):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(mat)
    for p in me.polygons:
        p.use_smooth = True
    return obj


def join_objs(name, objs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    obj.name = name
    return obj


def build_talismans():
    m_bone = make_mat("T_Bone", (0.86, 0.80, 0.66), rough=0.62, metal=0.05)
    m_cord = make_mat("T_Cord", (0.34, 0.22, 0.14), rough=0.88, metal=0.0)
    m_gold = make_mat("T_Gold", (0.88, 0.68, 0.26), rough=0.28, metal=0.90)
    m_bronze = make_mat("T_Bronze", (0.64, 0.44, 0.22), rough=0.35, metal=0.84)
    m_cyan = make_mat("T_Cyan", (0.32, 0.94, 1.0), rough=0.14, metal=0.1, emission=(0.24, 0.92, 1.0), em_str=3.0)
    m_amber = make_mat("T_Amber", (1.0, 0.62, 0.18), rough=0.18, metal=0.1, emission=(1.0, 0.56, 0.14), em_str=2.6)

    # 1. bone_charm — carved pale ossuary fang amulet on braided leather ring
    parts = []
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=8, radius1=0.18, radius2=0.03, depth=0.72,
                          matrix=Matrix.Translation((0, 0, -0.10)) @ Euler((0, math.radians(16), 0), "XYZ").to_matrix().to_4x4())
    parts.append(make_bm_obj("bc_fang", bm, m_bone))
    bm2 = bmesh.new()
    bmesh.ops.create_cone(bm2, cap_ends=True, segments=12, radius1=0.22, radius2=0.20, depth=0.16, matrix=Matrix.Translation((0, 0, 0.24)))
    parts.append(make_bm_obj("bc_cap", bm2, m_bronze))
    bm3 = bmesh.new()
    for i in range(14):
        a = 2.0 * math.pi * i / 14.0
        bmesh.ops.create_uvsphere(bm3, u_segments=6, v_segments=4, radius=0.045,
                                  matrix=Matrix.Translation((math.cos(a) * 0.22, 0.0, 0.46 + math.sin(a) * 0.22)))
    parts.append(make_bm_obj("bc_loop", bm3, m_cord))
    t1 = join_objs("Talisman_bone_charm", parts)

    # 2. quartz_pendant — faceted glowing cyan quartz crystal held in gold prongs
    parts = []
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=6, radius1=0.24, radius2=0.02, depth=0.58, matrix=Matrix.Translation((0, 0, 0.08)))
    bmesh.ops.create_cone(bm, cap_ends=True, segments=6, radius1=0.02, radius2=0.24, depth=0.36, matrix=Matrix.Translation((0, 0, -0.39)))
    parts.append(make_bm_obj("qp_gem", bm, m_cyan))
    bm2 = bmesh.new()
    bmesh.ops.create_cone(bm2, cap_ends=True, segments=8, radius1=0.28, radius2=0.26, depth=0.12, matrix=Matrix.Translation((0, 0, 0.04)))
    for k in range(4):
        a = k * math.pi * 0.5
        bmesh.ops.create_cube(bm2, size=1.0, matrix=Matrix.Translation((math.cos(a) * 0.23, math.sin(a) * 0.23, 0.22)) @ Matrix.Diagonal((0.06, 0.06, 0.42, 1.0)))
    parts.append(make_bm_obj("qp_gold", bm2, m_gold))
    t2 = join_objs("Talisman_quartz_pendant", parts)

    # 3. first_builder_seal — ornate gilded concentric strata medallion with glowing amber core
    parts = []
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=24, radius1=0.46, radius2=0.46, depth=0.10,
                          matrix=Euler((math.radians(90), 0, 0), "XYZ").to_matrix().to_4x4())
    for k in range(8):
        a = k * math.pi * 0.25
        bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Translation((math.cos(a) * 0.48, 0, math.sin(a) * 0.48)) @ Euler((0, -a, 0), "XYZ").to_matrix().to_4x4() @ Matrix.Diagonal((0.12, 0.14, 0.08, 1.0)))
    parts.append(make_bm_obj("fb_ring", bm, m_gold))
    bm2 = bmesh.new()
    bmesh.ops.create_icosphere(bm2, subdivisions=2, radius=0.19)
    parts.append(make_bm_obj("fb_core", bm2, m_amber))
    t3 = join_objs("Talisman_first_builder_seal", parts)

    return [
        ("bone_charm", t1, (10, 0, -18), 1.24),
        ("quartz_pendant", t2, (12, 0, -20), 1.24),
        ("first_builder_seal", t3, (14, 0, -20), 1.24),
    ]


def setup_studio():
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 160
    scene.render.resolution_y = 160
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.view_settings.view_transform = "AgX" if "AgX" in [i.identifier for i in scene.view_settings.bl_rna.properties["view_transform"].enum_items] else "Filmic"
    scene.view_settings.exposure = 0.25

    world = bpy.data.worlds.new("IconStudio")
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.14, 0.17, 0.22, 1.0)
        bg.inputs["Strength"].default_value = 0.75
    scene.world = world

    # Orthographic camera looking along +Y toward origin
    cam_data = bpy.data.cameras.new("IconCam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = 2.0
    cam_obj = bpy.data.objects.new("IconCam", cam_data)
    bpy.context.collection.objects.link(cam_obj)
    cam_obj.location = (0.0, -5.0, 0.0)
    cam_obj.rotation_euler = (math.radians(90.0), 0.0, 0.0)
    scene.camera = cam_obj

    # 3-point RPG studio lighting (warm golden key, cool cyan rim, soft bottom fill)
    lights = [
        ("KeyLight", "AREA", (2.8, -3.2, 3.0), (55, 0, 42), (1.0, 0.90, 0.76), 180.0, 2.5),
        ("RimLight", "AREA", (-2.6, 2.4, 2.2), (120, 0, -45), (0.48, 0.86, 1.0), 140.0, 2.2),
        ("FillLight", "AREA", (-2.2, -3.0, -1.4), (105, 0, -35), (0.76, 0.82, 0.96), 70.0, 3.0),
    ]
    for lname, ltype, loc, rot_d, col, energy, size in lights:
        ld = bpy.data.lights.new(lname, type=ltype)
        ld.color = col
        ld.energy = energy
        ld.size = size
        lo = bpy.data.objects.new(lname, ld)
        bpy.context.collection.objects.link(lo)
        lo.location = loc
        lo.rotation_euler = tuple(math.radians(a) for a in rot_d)

    return cam_obj


def render_item(obj, cam_obj, euler_deg, pad_scale, out_path):
    obj.hide_render = False
    obj.hide_viewport = False
    obj.parent = None
    obj.rotation_mode = "XYZ"
    obj.location = (0.0, 0.0, 0.0)
    obj.rotation_euler = tuple(math.radians(a) for a in euler_deg)
    obj.scale = (1.0, 1.0, 1.0)
    bpy.context.view_layer.update()

    # Compute world-space AABB after rotation and center cleanly in camera X/Z frame!
    corners = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
    xs = [c.x for c in corners]
    ys = [c.y for c in corners]
    zs = [c.z for c in corners]
    cx, cy, cz = 0.5 * (min(xs) + max(xs)), 0.5 * (min(ys) + max(ys)), 0.5 * (min(zs) + max(zs))
    obj.location = (-cx, -cy, -cz)
    bpy.context.view_layer.update()

    span = max(max(xs) - min(xs), max(zs) - min(zs), 0.1)
    cam_obj.data.ortho_scale = span * pad_scale
    bpy.context.scene.render.filepath = out_path
    bpy.ops.render.render(write_still=True)
    obj.hide_render = True
    obj.hide_viewport = True


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=KIT_GLB)
    cam_obj = setup_studio()

    # Hide all imported meshes initially
    all_meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    for o in all_meshes:
        o.hide_render = True
        o.hide_viewport = True

    rendered = 0
    for base_id, mesh_name, euler_deg, pad in ICON_SPECS:
        obj = bpy.data.objects.get(mesh_name)
        if obj is None:
            print(f"[WARN] Missing mesh {mesh_name} for {base_id}")
            continue
        out_path = os.path.join(OUT_DIR, f"{base_id}.png")
        render_item(obj, cam_obj, euler_deg, pad, out_path)
        rendered += 1

    # Build & hide all 3 sculpted talismans first so they never overlap in each other's render!
    talismans = build_talismans()
    for _, tobj, _, _ in talismans:
        tobj.hide_render = True
        tobj.hide_viewport = True
    for base_id, tobj, euler_deg, pad in talismans:
        out_path = os.path.join(OUT_DIR, f"{base_id}.png")
        render_item(tobj, cam_obj, euler_deg, pad, out_path)
        rendered += 1

    print(f"[DONE] Rendered {rendered} studio 3D item icons into {OUT_DIR}")


if __name__ == "__main__":
    main()
