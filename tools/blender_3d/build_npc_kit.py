#!/usr/bin/env python3
"""
Builds High-Fidelity Sculpted, Posed, PBR-Textured 3D Town/Camp NPCs & Frontier Landmarks
for Pale Strata (Blender 5.3).
Exports: game/assets/models/npc_kit.glb

Uses our real Hunyuan3D-2.1 sculpted, Rigify-rigged humanoids (delver.glb & surveyor.glb)
re-posed via the Rigify armature into lifelike standing, crafting, guarding, and carrying
stances, with custom skin-preserving PBR garment grading + bespoke sculpted 3D role gear,
hats, robes, aprons, staves, hammers, baskets, halberds, codices & lanterns!

NPCs (11 distinct high-fidelity characters):
  - NPC_ArchivistOrin     (Bearded elder in indigo/gold Archivist robe, hood & astrolabe staff)
  - NPC_SeraSmith         (Master blacksmith in soot-weathered forge apron, goggles, hammer & tongs)
  - NPC_QuartermasterBram (Ochre merchant coat, sculpted tricorne, ledger & supply pack)
  - NPC_MarenLead         (Expedition captain in steel breastplate, shoulder cloak & surveyor pike)
  - NPC_TownGuard         (Frontier sentry in riveted iron cuirass, sallet helm, halberd & shield)
  - NPC_Innkeeper         (Tavern host in warm linen shirt, burgundy apron & frothy oak ale tankard)
  - NPC_Herbalist         (Apothecary Mira in sage-green shawl & glowing turquoise tonic flask)
  - NPC_Scholar           (Guild scribe in slate mantle holding an open illuminated manuscript)
  - NPC_Miner             (Chalkhead excavator in canvas vest, glowing headlamp helm & pickaxe)
  - NPC_Townswoman        (Villager in saffron/terracotta dress, shawl & overflowing wicker basket)
  - NPC_Townsman          (Villager in weathered frontier vest, wool cap & courier parcel satchel)

High-Fidelity Landmarks (5 upgraded PBR structures):
  - GuildBannerPost       (Carved stone plinth, crystal finial, wind-rippled indigo & gold banner)
  - VillageSignpost       (Hewn oak post, iron-strapped directional arrows & caged hanging lantern)
  - TimberFenceSpan       (Rustic cross-braced oak fence with stone post collars & cap rails)
  - WayShrineAlcove       (Carved limestone roadside shrine with fluted pilasters & amber core)
  - RuinedWatchtower      (Weathered stone frontier watchtower with broken battlements)

Run:
    blender --background --python tools/blender_3d/build_npc_kit.py
"""

import math
import os
import sys
import bpy
import bmesh
import numpy as np
from mathutils import Vector, Euler, Quaternion

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
ROOT_DIR = os.path.dirname(os.path.dirname(SCRIPT_DIR))
TEX_DIR = os.path.join(ROOT_DIR, "game", "assets", "textures")
MODELS_DIR = os.path.join(ROOT_DIR, "game", "assets", "models")
sys.path.insert(0, SCRIPT_DIR)

from common import (
    reset_scene,
    make_curved_tube,
    make_beveled_box,
    apply_box_uv,
    export_glb,
)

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


def make_box_at(name, size, loc=(0, 0, 0), rot_deg=(0, 0, 0), bevel=0.02, mat=None):
    obj = make_beveled_box(name, size, bevel=bevel, mat=mat, center_offset=(0.0, 0.0, 0.0))
    apply_box_uv(obj, 1.4)
    obj.location = Vector(loc)
    obj.rotation_euler = Euler((math.radians(rot_deg[0]), math.radians(rot_deg[1]), math.radians(rot_deg[2])), "XYZ")
    return obj


def make_rod(name, p0, p1, r0, r1, segments, mat, flat=False):
    obj = make_curved_tube(name, [p0, p1], [r0, r1], segments=segments, mat=mat)
    if flat:
        for p in obj.data.polygons:
            p.use_smooth = False
    return obj


def make_lathe(name, profile_rz, segments=16, ang_start=0.0, ang_end=math.tau, scale_xy=(1.0, 1.0), thickness=0.0, mat=None, loc=(0, 0, 0), rot_deg=(0, 0, 0), cap_top=False, cap_bottom=False, flat=False, pleats=0, pleat_amp=0.0):
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    closed = abs((ang_end - ang_start) - math.tau) < 1e-4
    ring_steps = segments if closed else (segments + 1)
    sx, sy = scale_xy
    rings = []
    n_prof = max(1, len(profile_rz) - 1)
    for ri_p, (r, z) in enumerate(profile_rz):
        # Taper pleats gently toward waist so hem ripples naturally like tailored fabric!
        pleat_w = 1.0 - 0.65 * (ri_p / float(n_prof))
        ring = []
        for si in range(ring_steps):
            t = si / float(segments)
            ang = ang_start + (ang_end - ang_start) * t
            rp = r * (1.0 + pleat_amp * pleat_w * math.cos(ang * pleats)) if pleats > 0 else r
            ring.append(bm.verts.new((math.cos(ang) * rp * sx, math.sin(ang) * rp * sy, z)))
        rings.append(ring)
    for ri in range(len(rings) - 1):
        r0, r1 = rings[ri], rings[ri + 1]
        for si in range(segments):
            sn = (si + 1) % segments if closed else (si + 1)
            bm.faces.new((r0[si], r0[sn], r1[sn], r1[si]))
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
    apply_box_uv(obj, 1.6)
    for p in obj.data.polygons:
        p.use_smooth = not flat
    if mat:
        obj.data.materials.append(mat)
    obj.location = Vector(loc)
    obj.rotation_euler = Euler((math.radians(rot_deg[0]), math.radians(rot_deg[1]), math.radians(rot_deg[2])), "XYZ")
    return obj


def join_objects(name, objs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    res = bpy.context.active_object
    res.name = name
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    res.data.validate(verbose=False)
    return res


def make_recolored_hero_material(base_mat, new_name, garment_tint, sleeve_tint=None, hair_tint=None, is_delver=False):
    """Creates a realistic skin-preserving PBR material derived from our Hunyuan3D hero albedo/normal/roughness.
    Recolors the clothing below the jawline while keeping the sculpted face, eyes, beard & hands natural!
    """
    mat = base_mat.copy()
    mat.name = new_name
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Metallic"].default_value = 0.04

    # Find the Base Color ImageTexture node and clone/regrade its image cleanly
    bc_inp = bsdf.inputs["Base Color"]
    if not bc_inp.links:
        return mat
    src_node = bc_inp.links[0].from_node
    if src_node.type != "TEX_IMAGE" or src_node.image is None:
        return mat

    src_img = src_node.image
    w, h = src_img.size[0], src_img.size[1]
    buf = np.empty(w * h * 4, dtype=np.float32)
    src_img.pixels.foreach_get(buf)
    rgba = np.flipud(buf.reshape((h, w, 4))).copy()
    rgb = rgba[:, :, :3]

    yy, xx = np.mgrid[0:h, 0:w]
    yn, xn = yy / float(h), xx / float(w)
    r, g, b = rgb[:, :, 0], rgb[:, :, 1], rgb[:, :, 2]
    lum = 0.299 * r + 0.587 * g + 0.114 * b

    # Protect head/face (yn < 0.175) and hands (outer arm tips)
    below_neck = np.clip((yn - 0.165) / 0.030, 0.0, 1.0)
    skin_chroma = np.clip((r - g) * 6.0, 0.0, 1.0) * np.clip((g - b) * 5.0, 0.0, 1.0)
    near_hands = np.clip((np.abs(xn - 0.5) - 0.30) / 0.06, 0.0, 1.0) * np.clip((yn - 0.40) / 0.05, 0.0, 1.0) * np.clip((0.60 - yn) / 0.05, 0.0, 1.0)
    cloth_w = below_neck * (1.0 - near_hands * skin_chroma)

    # Keep boots dark leather below knee (yn > 0.80)
    boot_w = np.clip((yn - 0.80) / 0.05, 0.0, 1.0)
    cloth_w = cloth_w * (1.0 - boot_w * 0.72)

    gt = np.array(garment_tint, dtype=np.float32)
    # Luminance-preserving tint so every stitched crease, leather strap & fabric wrinkle stays razor-sharp!
    recolored = np.clip(np.stack([lum * gt[0], lum * gt[1], lum * gt[2]], axis=2) * 1.15, 0.0, 1.0)

    if sleeve_tint is not None:
        st = np.array(sleeve_tint, dtype=np.float32)
        arm_zone = np.clip((np.abs(xn - 0.5) - 0.14) / 0.06, 0.0, 1.0) * np.clip((0.56 - yn) / 0.05, 0.0, 1.0)
        sl_col = np.clip(np.stack([lum * st[0], lum * st[1], lum * st[2]], axis=2) * 1.20, 0.0, 1.0)
        recolored = recolored * (1.0 - arm_zone[:, :, None]) + sl_col * arm_zone[:, :, None]

    out = rgb * (1.0 - cloth_w[:, :, None]) + recolored * cloth_w[:, :, None]

    if hair_tint is not None:
        ht = np.array(hair_tint, dtype=np.float32)
        hair_w = np.clip((0.105 - yn) / 0.025, 0.0, 1.0) * (1.0 - skin_chroma)
        hair_col = np.clip(np.stack([lum * ht[0], lum * ht[1], lum * ht[2]], axis=2) + 0.06, 0.0, 1.0)
        out = out * (1.0 - hair_w[:, :, None]) + hair_col * hair_w[:, :, None]

    rgba[:, :, :3] = out
    new_img = bpy.data.images.new(f"{new_name}_alb", width=w, height=h, alpha=False)
    # Downsample NPC albedo cleanly to 512x512 so 11 distinct NPCs stay super compact (~3.5MB GLB total!)
    new_img.pixels.foreach_set(np.flipud(np.clip(rgba, 0.0, 1.0)).astype(np.float32).ravel())
    new_img.scale(512, 512)
    new_img.pack()
    src_node.image = new_img
    return mat


def extract_posed_humanoid(glb_path, name, pose_preset, target_tris, height_scale, width_scale, garment_tint, sleeve_tint=None, hair_tint=None, is_delver=False):
    """Imports a rigged Hunyuan3D hero GLB, poses its Rigify skeleton into a lifelike NPC stance,
    bakes the posed mesh, decimates cleanly for mobile, and returns (mesh_obj, hand_pos_dict)."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=glb_path)
    added = [o for o in bpy.data.objects if o not in before]

    arm = next((o for o in added if o.type == "ARMATURE"), None)
    body = next((o for o in added if o.type == "MESH" and ("sculpt" in o.name.lower() or len(o.data.vertices) > 1000)), None)

    # Remove auxiliary hip lantern meshes from the imported hero
    for o in list(added):
        if o not in (arm, body):
            bpy.data.objects.remove(o, do_unlink=True)

    # Reset all pose bones cleanly, then apply a natural, relaxed, lifelike human stance!
    if arm.animation_data:
        arm.animation_data.action = None
        for tr in list(arm.animation_data.nla_tracks):
            arm.animation_data.nla_tracks.remove(tr)
    for pb in arm.pose.bones:
        pb.rotation_mode = "XYZ"
        pb.rotation_euler = Euler((0.0, 0.0, 0.0), "XYZ")
        pb.location = Vector((0.0, 0.0, 0.0))

    def rot(bname, rx, ry, rz):
        pb = arm.pose.bones.get(bname)
        if pb:
            pb.rotation_euler = Euler((math.radians(rx), math.radians(ry), math.radians(rz)), "XYZ")

    # Natural standing base: lower T-pose arms gently down to sides!
    # For Rigify DEF-upper_arm.L/R: local Z rotation lowers arms (L = +deg, R = -deg around Z? Let's use bone local axes!)
    # Recall from bone dump: DEF-upper_arm.L has x=(0,0,-1), y=(+1,0,0), z=(0,-1,0)
    # Rotating around local Z (+deg) swings +Y (+X world) toward -X (-Z world = DOWN!) for BOTH L and R!
    # Wait: let's verify! R has x=(0,0,-1), y=(-1,0,0), z=(0,+1,0) or similar — let's compute exact world-down quaternion!
    def aim_bone_dir(bname, world_dir):
        pb = arm.pose.bones.get(bname)
        if not pb:
            return
        bpy.context.view_layer.update()
        # Current bone +Y direction in armature space
        cur_y = (pb.matrix.to_3x3() @ Vector((0.0, 1.0, 0.0))).normalized()
        tgt = Vector(world_dir).normalized()
        q_world = cur_y.rotation_difference(tgt)
        # Convert delta to local bone quaternion
        pb.rotation_mode = "QUATERNION"
        parent_m = pb.parent.matrix.to_3x3() if pb.parent else arm.matrix_world.to_3x3()
        rest_m = pb.bone.matrix_local.to_3x3()
        if pb.parent:
            local_rest = pb.parent.bone.matrix_local.to_3x3().inverted() @ rest_m
        else:
            local_rest = rest_m
        target_m = q_world.to_matrix() @ pb.matrix.to_3x3()
        local_m = (parent_m @ local_rest).inverted() @ target_m
        pb.rotation_quaternion = local_m.to_quaternion()
        bpy.context.view_layer.update()

    # Slight relaxed torso/head turn so NPCs look alive and natural (not stiff statues!)
    if pose_preset == "staff":
        # Right hand forward-outward holding tall staff/halberd; left arm relaxed at side
        aim_bone_dir("DEF-upper_arm.R", (-0.30, -0.25, -0.92))
        aim_bone_dir("DEF-forearm.R", (-0.12, -0.78, -0.60))
        aim_bone_dir("DEF-upper_arm.L", (0.28, 0.04, -0.96))
        aim_bone_dir("DEF-forearm.L", (0.14, -0.32, -0.94))
    elif pose_preset == "smith":
        # Right arm bent ready with forging hammer; left arm forward with tongs
        aim_bone_dir("DEF-upper_arm.R", (-0.36, -0.32, -0.87))
        aim_bone_dir("DEF-forearm.R", (-0.10, -0.85, 0.42))
        aim_bone_dir("DEF-upper_arm.L", (0.30, -0.28, -0.91))
        aim_bone_dir("DEF-forearm.L", (0.08, -0.82, -0.30))
    elif pose_preset == "basket":
        # Both forearms gently bent forward cradling market basket or open codex
        aim_bone_dir("DEF-upper_arm.R", (-0.28, -0.18, -0.94))
        aim_bone_dir("DEF-forearm.R", (0.22, -0.86, -0.38))
        aim_bone_dir("DEF-upper_arm.L", (0.28, -0.18, -0.94))
        aim_bone_dir("DEF-forearm.L", (-0.22, -0.86, -0.38))
    elif pose_preset == "tankard":
        # Right hand raised slightly holding ale tankard / glowing tonic bottle; left arm relaxed
        aim_bone_dir("DEF-upper_arm.R", (-0.30, -0.22, -0.92))
        aim_bone_dir("DEF-forearm.R", (-0.06, -0.88, 0.16))
        aim_bone_dir("DEF-upper_arm.L", (0.26, 0.05, -0.96))
        aim_bone_dir("DEF-forearm.L", (0.12, -0.24, -0.96))
    elif pose_preset == "guard":
        # Upright sentinel: right arm holds halberd vertical, left arm holds heater shield
        aim_bone_dir("DEF-upper_arm.R", (-0.32, -0.26, -0.91))
        aim_bone_dir("DEF-forearm.R", (-0.15, -0.82, -0.38))
        aim_bone_dir("DEF-upper_arm.L", (0.34, -0.15, -0.93))
        aim_bone_dir("DEF-forearm.L", (0.18, -0.68, -0.66))
    else:
        # Relaxed natural townsperson stance (arms comfortably down with slight elbow bend)
        aim_bone_dir("DEF-upper_arm.R", (-0.26, 0.04, -0.96))
        aim_bone_dir("DEF-forearm.R", (-0.14, -0.34, -0.93))
        aim_bone_dir("DEF-upper_arm.L", (0.26, 0.04, -0.96))
        aim_bone_dir("DEF-forearm.L", (0.14, -0.34, -0.93))

    bpy.context.view_layer.update()

    # Record exact posed world coordinates of hands, head & shoulders for prop attachment!
    anchors = {}
    for bn in ["DEF-hand.R", "DEF-hand.L", "DEF-head", "DEF-spine.003"]:
        pb = arm.pose.bones.get(bn)
        if pb:
            anchors[bn] = (arm.matrix_world @ pb.head).copy()

    # Bake posed mesh & discard armature
    bpy.context.view_layer.objects.active = body
    body.select_set(True)
    for mod in list(body.modifiers):
        if mod.type == "ARMATURE":
            bpy.ops.object.modifier_apply(modifier=mod.name)
    body.parent = None
    body.vertex_groups.clear()
    bpy.data.objects.remove(arm, do_unlink=True)

    # Decimate cleanly to mobile budget (~3,600 tris keeps sculpted face & wrinkles crisp!)
    cur_tris = sum(max(1, len(p.vertices) - 2) for p in body.data.polygons)
    if cur_tris > target_tris:
        dec = body.modifiers.new("Dec", "DECIMATE")
        dec.ratio = max(0.08, float(target_tris) / float(cur_tris))
        dec.use_collapse_triangulate = True
        bpy.context.view_layer.objects.active = body
        bpy.ops.object.modifier_apply(modifier=dec.name)
    for p in body.data.polygons:
        p.use_smooth = True

    # Apply subtle character stature/build scaling & ground feet cleanly to z = 0
    for v in body.data.vertices:
        v.co.x *= width_scale
        v.co.y *= width_scale
        v.co.z *= height_scale
    min_z = min(v.co.z for v in body.data.vertices)
    for v in body.data.vertices:
        v.co.z -= min_z
    body.data.update()

    for k in list(anchors.keys()):
        a = anchors[k]
        anchors[k] = Vector((a.x * width_scale, a.y * width_scale, a.z * height_scale - min_z))

    # Recolor material while preserving natural face/skin/hands!
    if body.data.materials:
        body.data.materials[0] = make_recolored_hero_material(
            body.data.materials[0], f"{name}_Mat", garment_tint, sleeve_tint, hair_tint, is_delver=is_delver
        )
    body.name = f"{name}_Body"
    return body, anchors


def build_npc_kit() -> None:
    reset_scene()
    delver_glb = os.path.join(MODELS_DIR, "delver.glb")
    surveyor_glb = os.path.join(MODELS_DIR, "surveyor.glb")

    # Shared rich PBR materials for NPC gear, props, hats, banners & landmarks
    mat_indigo = make_tinted_pbr_mat("NpcIndigo", "stone_pillar", (0.11, 0.17, 0.42), rough=0.94, normal_strength=0.32)
    mat_ochre = make_tinted_pbr_mat("NpcOchre", "stone_pillar", (0.68, 0.46, 0.22), rough=0.90, normal_strength=0.32)
    mat_leather = make_tinted_pbr_mat("NpcLeather", "stone_pillar", (0.34, 0.20, 0.12), rough=0.84, normal_strength=0.48)
    mat_burgundy = make_tinted_pbr_mat("NpcBurgundy", "stone_pillar", (0.52, 0.14, 0.14), rough=0.92, normal_strength=0.32)
    mat_sage = make_tinted_pbr_mat("NpcSage", "stone_pillar", (0.22, 0.42, 0.26), rough=0.92, normal_strength=0.32)
    mat_saffron = make_tinted_pbr_mat("NpcSaffron", "stone_pillar", (0.78, 0.56, 0.20), rough=0.90, normal_strength=0.32)
    mat_linen = make_tinted_pbr_mat("NpcLinen", "stone_pillar", (0.86, 0.80, 0.68), rough=0.94, normal_strength=0.28)
    mat_iron = make_tinted_pbr_mat("NpcIron", "delver_plate", (0.34, 0.37, 0.42), rough=0.40, metal=0.84, normal_strength=0.55)
    mat_steel = make_tinted_pbr_mat("NpcSteel", "delver_plate", (0.62, 0.66, 0.72), rough=0.30, metal=0.90, normal_strength=0.40)
    mat_brass = make_tinted_pbr_mat("NpcBrass", "delver_plate", (0.90, 0.70, 0.30), rough=0.32, metal=0.86, normal_strength=0.40)
    mat_wood = make_tinted_pbr_mat("NpcWood", "stone_pillar", (0.42, 0.28, 0.18), rough=0.86, normal_strength=0.65)
    mat_wicker = make_tinted_pbr_mat("NpcWicker", "stone_flagstone", (0.76, 0.58, 0.32), rough=0.90, normal_strength=0.75)
    mat_stone = make_tinted_pbr_mat("NpcStone", "stone_pillar", (0.92, 0.88, 0.80), rough=0.88, normal_strength=0.85)
    mat_cyan = make_flat_mat("NpcCyanGlow", (0.36, 0.94, 1.0), rough=0.16, emission=(0.24, 0.88, 1.0), em_strength=3.2)
    mat_amber = make_flat_mat("NpcAmberGlow", (1.0, 0.80, 0.34), rough=0.18, emission=(1.0, 0.68, 0.22), em_strength=3.4)
    mat_red = make_flat_mat("NpcRedFruit", (0.76, 0.18, 0.14), rough=0.65)
    mat_green = make_flat_mat("NpcHerbGreen", (0.24, 0.52, 0.22), rough=0.82)
    mat_parchment = make_flat_mat("NpcParchment", (0.90, 0.84, 0.70), rough=0.90)

    # =========================================================================
    # 1. NPC_ArchivistOrin — Elder Archivist in indigo & gold robe, hood & crystal staff!
    # =========================================================================
    body, anc = extract_posed_humanoid(
        delver_glb, "Orin", "staff", 3600, 1.01, 0.96,
        garment_tint=(0.34, 0.44, 0.76), sleeve_tint=(0.28, 0.36, 0.62), hair_tint=(1.15, 1.18, 1.22), is_delver=True,
    )
    hr = anc["DEF-hand.R"]
    hd = anc["DEF-head"]
    sp = anc["DEF-spine.003"]
    parts = [
        body,
        # Sculpted pleated indigo Archivist over-robe skirt, leather waist sash, gold stole & mantle
        make_lathe("Orin_Robe", [(0.34, 0.04), (0.30, 0.46), (0.22, 0.92)], segments=28, scale_xy=(1.04, 0.86), thickness=0.018, mat=mat_indigo, pleats=9, pleat_amp=0.055),
        make_lathe("Orin_Hem", [(0.352, 0.04), (0.342, 0.11)], segments=28, scale_xy=(1.04, 0.86), thickness=0.014, mat=mat_brass, pleats=9, pleat_amp=0.055),
        make_lathe("Orin_Sash", [(0.235, 0.88), (0.232, 0.99)], segments=18, scale_xy=(1.05, 0.88), thickness=0.018, mat=mat_leather),
        make_box_at("Orin_Stole", (0.11, 0.03, 0.76), loc=(0.0, -0.24, 0.54), rot_deg=(-8.0, 0.0, 0.0), bevel=0.008, mat=mat_brass),
        make_lathe("Orin_Mantle", [(0.255, sp.z - 0.06), (0.265, sp.z + 0.08), (0.145, sp.z + 0.18)], segments=24, scale_xy=(1.06, 0.82), thickness=0.016, mat=mat_indigo, pleats=7, pleat_amp=0.035),
        # Draped scholar hood framing bearded head
        make_lathe("Orin_Hood", [(0.148, hd.z + 0.04), (0.152, hd.z + 0.20), (0.122, hd.z + 0.31), (0.012, hd.z + 0.34)], segments=16, ang_start=-math.radians(40), ang_end=math.radians(220), scale_xy=(1.0, 1.14), thickness=0.015, mat=mat_indigo, loc=(0, -0.02, 0)),
        # Tall brass astrolabe staff in right hand with glowing cyan prism!
        make_rod("Orin_Staff", (hr.x, hr.y, 0.02), (hr.x, hr.y, 1.98), 0.024, 0.028, 8, mat_wood),
        make_curved_tube("Orin_Ring", [(hr.x + 0.12 * math.cos(a), hr.y, 2.08 + 0.12 * math.sin(a)) for a in [i * math.tau / 14.0 for i in range(15)]], [0.016] * 15, 6, mat_brass),
        make_rod("Orin_Gem", (hr.x, hr.y, 1.98), (hr.x, hr.y, 2.18), 0.044, 0.008, 6, mat_cyan, flat=True),
    ]
    n = join_objects("NPC_ArchivistOrin", parts)
    n.location = Vector((0.0, 0.0, 0.0))

    # =========================================================================
    # 2. NPC_SeraSmith — Master Blacksmith in leather forge apron, goggles, hammer & tongs!
    # =========================================================================
    body, anc = extract_posed_humanoid(
        delver_glb, "Sera", "smith", 3600, 0.99, 1.03,
        garment_tint=(0.48, 0.38, 0.32), sleeve_tint=(0.76, 0.66, 0.56), is_delver=True,
    )
    hr, hl, hd, sp = anc["DEF-hand.R"], anc["DEF-hand.L"], anc["DEF-head"], anc["DEF-spine.003"]
    parts = [
        body,
        # Heavy front leather blacksmith apron (clean chest clearance & waist tie)
        make_lathe("Sera_Apron", [(0.26, 0.36), (0.23, 0.94), (0.215, sp.z + 0.04)], segments=14, ang_start=-math.radians(146), ang_end=-math.radians(34), scale_xy=(1.06, 0.92), thickness=0.018, mat=mat_leather, loc=(0, -0.035, 0)),
        make_lathe("Sera_Belt", [(0.238, 0.91), (0.238, 0.97)], segments=16, scale_xy=(1.05, 0.90), thickness=0.014, mat=mat_iron),
        # Brass smithing goggles pushed up onto brow
        make_rod("Sera_GogL", (0.048, hd.y - 0.12, hd.z + 0.22), (0.048, hd.y - 0.165, hd.z + 0.22), 0.032, 0.030, 10, mat_brass),
        make_rod("Sera_GogR", (-0.048, hd.y - 0.12, hd.z + 0.22), (-0.048, hd.y - 0.165, hd.z + 0.22), 0.032, 0.030, 10, mat_brass),
        make_rod("Sera_LensL", (0.048, hd.y - 0.16, hd.z + 0.22), (0.048, hd.y - 0.174, hd.z + 0.22), 0.022, 0.020, 10, mat_amber),
        make_rod("Sera_LensR", (-0.048, hd.y - 0.16, hd.z + 0.22), (-0.048, hd.y - 0.174, hd.z + 0.22), 0.022, 0.020, 10, mat_amber),
        # Forged blacksmith hammer in right hand
        make_rod("Sera_HShaft", (hr.x, hr.y + 0.06, hr.z - 0.08), (hr.x, hr.y - 0.26, hr.z + 0.30), 0.022, 0.024, 8, mat_wood),
        make_box_at("Sera_HHead", (0.11, 0.24, 0.12), loc=(hr.x, hr.y - 0.25, hr.z + 0.29), rot_deg=(45, 0, 0), bevel=0.02, mat=mat_iron),
        # Blacksmith tongs & glowing iron bar in left hand!
        make_rod("Sera_Tongs", (hl.x, hl.y, hl.z), (hl.x, hl.y - 0.34, hl.z - 0.04), 0.018, 0.014, 6, mat_iron),
        make_box_at("Sera_HotBar", (0.05, 0.18, 0.035), loc=(hl.x, hl.y - 0.38, hl.z - 0.04), bevel=0.008, mat=mat_amber),
    ]
    n = join_objects("NPC_SeraSmith", parts)
    n.location = Vector((2.5, 0.0, 0.0))

    # =========================================================================
    # 3. NPC_QuartermasterBram — Merchant Quartermaster in ochre coat, tricorne & pack!
    # =========================================================================
    body, anc = extract_posed_humanoid(
        surveyor_glb, "Bram", "basket", 3600, 1.00, 1.02,
        garment_tint=(0.94, 0.68, 0.34), sleeve_tint=(0.88, 0.78, 0.56),
    )
    hr, hl, hd, sp = anc["DEF-hand.R"], anc["DEF-hand.L"], anc["DEF-head"], anc["DEF-spine.003"]
    tric = make_lathe("Bram_Brim", [(0.125, hd.z + 0.18), (0.18, hd.z + 0.19), (0.24, hd.z + 0.22)], segments=20, scale_xy=(1.0, 1.12), thickness=0.014, mat=mat_leather, loc=(0, -0.04, 0))
    for v in tric.data.vertices:
        rr = math.hypot(v.co.x, v.co.y)
        if rr > 0.15:
            v.co.z += 0.042 * max(0.0, math.sin(math.atan2(v.co.y, v.co.x) * 3.0 + math.pi * 0.5))
    tric.data.update()
    mid_h = (hr + hl) * 0.5
    parts = [
        body, tric,
        make_lathe("Bram_Crown", [(0.132, hd.z + 0.17), (0.126, hd.z + 0.26), (0.010, hd.z + 0.31)], segments=18, scale_xy=(0.98, 1.08), thickness=0.012, mat=mat_leather, loc=(0, -0.04, 0), cap_top=True),
        make_box_at("Bram_Pack", (0.34, 0.18, 0.38), loc=(0, 0.22, sp.z - 0.06), bevel=0.03, mat=mat_leather),
        make_rod("Bram_Roll", (-0.20, 0.24, sp.z + 0.15), (0.20, 0.24, sp.z + 0.15), 0.065, 0.065, 10, mat_ochre),
        # Open guild ledger held in hands
        make_box_at("Bram_Ledger", (0.30, 0.22, 0.035), loc=(mid_h.x, mid_h.y - 0.06, mid_h.z + 0.02), rot_deg=(24, 0, 0), bevel=0.008, mat=mat_leather),
        make_box_at("Bram_Pages", (0.26, 0.19, 0.025), loc=(mid_h.x, mid_h.y - 0.06, mid_h.z + 0.04), rot_deg=(24, 0, 0), bevel=0.004, mat=mat_parchment),
    ]
    n = join_objects("NPC_QuartermasterBram", parts)
    n.location = Vector((5.0, 0.0, 0.0))

    # =========================================================================
    # 4. NPC_MarenLead — Expedition Captain in steel plate, cloak & surveyor pike!
    # =========================================================================
    body, anc = extract_posed_humanoid(
        surveyor_glb, "Maren", "staff", 3600, 0.99, 0.96,
        garment_tint=(0.42, 0.50, 0.62), sleeve_tint=(0.56, 0.50, 0.44),
    )
    hr, sp = anc["DEF-hand.R"], anc["DEF-spine.003"]
    parts = [
        body,
        make_lathe("Maren_Plate", [(0.18, sp.z - 0.16), (0.205, sp.z + 0.06), (0.14, sp.z + 0.17)], segments=16, scale_xy=(1.04, 0.78), thickness=0.018, mat=mat_iron, loc=(0, -0.01, 0)),
        make_lathe("Maren_Gorget", [(0.145, sp.z + 0.15), (0.128, sp.z + 0.19)], segments=16, scale_xy=(1.02, 0.84), thickness=0.014, mat=mat_brass, loc=(0, -0.01, 0)),
        # Tall brass-tipped expedition pike in right hand
        make_rod("Maren_Pike", (hr.x, hr.y, 0.02), (hr.x, hr.y, 2.08), 0.022, 0.022, 8, mat_wood),
        make_rod("Maren_Tip", (hr.x, hr.y, 2.06), (hr.x, hr.y, 2.38), 0.042, 0.006, 4, mat_steel, flat=True),
    ]
    n = join_objects("NPC_MarenLead", parts)
    n.location = Vector((7.5, 0.0, 0.0))

    # =========================================================================
    # 5. NPC_TownGuard — Frontier Gate Sentry in iron cuirass, sallet helm, halberd & shield!
    # =========================================================================
    body, anc = extract_posed_humanoid(
        delver_glb, "Guard", "guard", 3600, 1.03, 1.03,
        garment_tint=(0.36, 0.40, 0.50), sleeve_tint=(0.52, 0.24, 0.24), is_delver=True,
    )
    hr, hl, hd, sp = anc["DEF-hand.R"], anc["DEF-hand.L"], anc["DEF-head"], anc["DEF-spine.003"]
    parts = [
        body,
        make_lathe("Guard_Cuirass", [(0.19, sp.z - 0.16), (0.22, sp.z + 0.06), (0.145, sp.z + 0.18)], segments=16, scale_xy=(1.05, 0.78), thickness=0.020, mat=mat_iron, loc=(0, -0.01, 0)),
        # Steel kettle/sallet helmet sitting cleanly over head
        make_lathe("Guard_Helm", [(0.21, hd.z + 0.15), (0.152, hd.z + 0.175), (0.142, hd.z + 0.24), (0.095, hd.z + 0.305), (0.012, hd.z + 0.325)], segments=18, scale_xy=(1.0, 1.08), thickness=0.015, mat=mat_steel, loc=(0, -0.04, 0), cap_top=True),
        # Tall forged halberd in right hand
        make_rod("Guard_Halb", (hr.x, hr.y, 0.02), (hr.x, hr.y, 2.15), 0.024, 0.024, 8, mat_wood),
        make_box_at("Guard_Axe", (0.24, 0.03, 0.32), loc=(hr.x - 0.12, hr.y, 2.02), bevel=0.008, mat=mat_steel),
        make_rod("Guard_Spike", (hr.x, hr.y, 2.15), (hr.x, hr.y, 2.48), 0.036, 0.006, 4, mat_steel, flat=True),
        # Heraldic heater shield on left forearm
        make_box_at("Guard_Shield", (0.42, 0.055, 0.58), loc=(hl.x + 0.04, hl.y - 0.10, hl.z), rot_deg=(0, 0, -18), bevel=0.02, mat=mat_indigo),
        make_box_at("Guard_Boss", (0.14, 0.085, 0.14), loc=(hl.x + 0.04, hl.y - 0.12, hl.z + 0.04), rot_deg=(0, 0, -18), bevel=0.02, mat=mat_brass),
    ]
    n = join_objects("NPC_TownGuard", parts)
    n.location = Vector((10.0, 0.0, 0.0))

    # =========================================================================
    # 6. NPC_Innkeeper — Warm Tavern Host in linen sleeves, burgundy apron & frothy tankard!
    # =========================================================================
    body, anc = extract_posed_humanoid(
        delver_glb, "Innkeeper", "tankard", 3500, 0.99, 1.05,
        garment_tint=(0.74, 0.34, 0.28), sleeve_tint=(1.18, 1.12, 1.02), is_delver=True,
    )
    hr, sp = anc["DEF-hand.R"], anc["DEF-spine.003"]
    parts = [
        body,
        # Clean waist-tied linen tavern apron (zero chest clipping) + leather waist belt
        make_lathe("Inn_Apron", [(0.26, 0.36), (0.235, 0.96)], segments=16, ang_start=-math.radians(150), ang_end=-math.radians(30), scale_xy=(1.06, 0.92), thickness=0.016, mat=mat_linen, loc=(0, -0.038, 0), pleats=6, pleat_amp=0.03),
        make_lathe("Inn_Belt", [(0.242, 0.92), (0.242, 0.99)], segments=16, scale_xy=(1.06, 0.92), thickness=0.016, mat=mat_leather, loc=(0, -0.01, 0)),
        # Banded oak ale tankard with frothy foam top in right hand!
        make_rod("Inn_Mug", (hr.x, hr.y - 0.06, hr.z - 0.04), (hr.x, hr.y - 0.06, hr.z + 0.16), 0.062, 0.056, 10, mat_wood),
        make_rod("Inn_Hoop", (hr.x, hr.y - 0.06, hr.z + 0.02), (hr.x, hr.y - 0.06, hr.z + 0.05), 0.066, 0.066, 10, mat_brass),
        make_rod("Inn_Foam", (hr.x, hr.y - 0.06, hr.z + 0.15), (hr.x, hr.y - 0.06, hr.z + 0.20), 0.060, 0.036, 10, mat_linen),
    ]
    n = join_objects("NPC_Innkeeper", parts)
    n.location = Vector((12.5, 0.0, 0.0))

    # =========================================================================
    # 7. NPC_Herbalist — Apothecary Mira in sage-green shawl & glowing turquoise tonic flask!
    # =========================================================================
    body, anc = extract_posed_humanoid(
        surveyor_glb, "Herbalist", "tankard", 3500, 0.95, 0.92,
        garment_tint=(0.46, 0.78, 0.50), sleeve_tint=(0.94, 0.90, 0.78),
    )
    hr, sp = anc["DEF-hand.R"], anc["DEF-spine.003"]
    parts = [
        body,
        make_lathe("Herb_Skirt", [(0.31, 0.08), (0.26, 0.52), (0.20, 0.92)], segments=26, scale_xy=(1.02, 0.88), thickness=0.016, mat=mat_sage, pleats=9, pleat_amp=0.05),
        make_lathe("Herb_Sash", [(0.215, 0.88), (0.215, 0.96)], segments=16, scale_xy=(1.03, 0.88), thickness=0.016, mat=mat_ochre),
        make_lathe("Herb_Shawl", [(0.24, sp.z - 0.04), (0.25, sp.z + 0.08), (0.14, sp.z + 0.17)], segments=22, scale_xy=(1.04, 0.84), thickness=0.015, mat=mat_ochre, pleats=7, pleat_amp=0.03),
        # Glowing turquoise apothecary tonic flask in right hand!
        make_rod("Herb_Flask", (hr.x, hr.y - 0.06, hr.z - 0.04), (hr.x, hr.y - 0.06, hr.z + 0.14), 0.072, 0.022, 12, mat_cyan),
        make_rod("Herb_Cork", (hr.x, hr.y - 0.06, hr.z + 0.13), (hr.x, hr.y - 0.06, hr.z + 0.19), 0.026, 0.024, 8, mat_brass),
    ]
    n = join_objects("NPC_Herbalist", parts)
    n.location = Vector((15.0, 0.0, 0.0))

    # =========================================================================
    # 8. NPC_Scholar — Guild Scribe in slate Archivist coat holding open illuminated codex!
    # =========================================================================
    body, anc = extract_posed_humanoid(
        surveyor_glb, "Scholar", "basket", 3500, 0.98, 0.95,
        garment_tint=(0.42, 0.52, 0.72), sleeve_tint=(0.86, 0.84, 0.80),
    )
    hr, hl, sp = anc["DEF-hand.R"], anc["DEF-hand.L"], anc["DEF-spine.003"]
    mid_h = (hr + hl) * 0.5
    parts = [
        body,
        make_lathe("Sch_Robe", [(0.31, 0.06), (0.26, 0.50), (0.20, 0.92)], segments=26, scale_xy=(1.02, 0.86), thickness=0.016, mat=mat_indigo, pleats=9, pleat_amp=0.05),
        make_lathe("Sch_Sash", [(0.215, 0.88), (0.215, 0.96)], segments=16, scale_xy=(1.03, 0.86), thickness=0.015, mat=mat_leather),
        make_lathe("Sch_Hem", [(0.32, 0.06), (0.312, 0.11)], segments=26, scale_xy=(1.02, 0.86), thickness=0.012, mat=mat_brass, pleats=9, pleat_amp=0.05),
        make_box_at("Sch_Book", (0.32, 0.24, 0.036), loc=(mid_h.x, mid_h.y - 0.06, mid_h.z + 0.02), rot_deg=(28, 0, 0), bevel=0.008, mat=mat_burgundy),
        make_box_at("Sch_Pages", (0.28, 0.20, 0.026), loc=(mid_h.x, mid_h.y - 0.06, mid_h.z + 0.042), rot_deg=(28, 0, 0), bevel=0.004, mat=mat_parchment),
    ]
    n = join_objects("NPC_Scholar", parts)
    n.location = Vector((17.5, 0.0, 0.0))

    # =========================================================================
    # 9. NPC_Miner — Chalkhead Excavator in rugged canvas, glowing headlamp & pickaxe!
    # =========================================================================
    body, anc = extract_posed_humanoid(
        delver_glb, "Miner", "staff", 3500, 0.98, 1.01,
        garment_tint=(0.68, 0.58, 0.44), sleeve_tint=(0.76, 0.66, 0.52), is_delver=True,
    )
    hr, hd = anc["DEF-hand.R"], anc["DEF-head"]
    parts = [
        body,
        make_lathe("Min_Helm", [(0.195, hd.z + 0.14), (0.148, hd.z + 0.16), (0.138, hd.z + 0.23), (0.088, hd.z + 0.29), (0.012, hd.z + 0.31)], segments=18, scale_xy=(0.98, 1.08), thickness=0.014, mat=mat_iron, loc=(0, -0.04, 0), cap_top=True),
        make_rod("Min_Lamp", (0, hd.y - 0.14, hd.z + 0.21), (0, hd.y - 0.20, hd.z + 0.21), 0.040, 0.036, 10, mat_brass),
        make_rod("Min_Glow", (0, hd.y - 0.19, hd.z + 0.21), (0, hd.y - 0.215, hd.z + 0.21), 0.030, 0.026, 10, mat_amber),
        # Miner's pickaxe held upright in right hand
        make_rod("Min_PickS", (hr.x, hr.y, 0.04), (hr.x, hr.y, 1.68), 0.024, 0.026, 8, mat_wood),
        make_curved_tube("Min_PickH", [(hr.x - 0.26, hr.y, 1.56), (hr.x, hr.y, 1.66), (hr.x + 0.28, hr.y, 1.54)], [0.010, 0.042, 0.010], 6, mat_iron),
    ]
    n = join_objects("NPC_Miner", parts)
    n.location = Vector((20.0, 0.0, 0.0))

    # =========================================================================
    # 10. NPC_Townswoman — Villager in warm saffron/terracotta dress & overflowing market basket!
    # =========================================================================
    body, anc = extract_posed_humanoid(
        surveyor_glb, "Townswoman", "basket", 3500, 0.94, 0.92,
        garment_tint=(0.98, 0.68, 0.34), sleeve_tint=(1.12, 1.02, 0.86),
    )
    hr, hl, hd, sp = anc["DEF-hand.R"], anc["DEF-hand.L"], anc["DEF-head"], anc["DEF-spine.003"]
    mid_h = (hr + hl) * 0.5
    parts = [
        body,
        make_lathe("TW_Dress", [(0.33, 0.06), (0.27, 0.50), (0.20, 0.92)], segments=26, scale_xy=(1.04, 0.90), thickness=0.016, mat=mat_saffron, pleats=9, pleat_amp=0.05),
        make_lathe("TW_Apron", [(0.345, 0.16), (0.285, 0.54), (0.215, 0.92)], segments=16, ang_start=-math.radians(145), ang_end=-math.radians(35), scale_xy=(1.05, 0.92), thickness=0.014, mat=mat_linen, pleats=5, pleat_amp=0.03),
        make_lathe("TW_Scarf", [(0.145, hd.z + 0.06), (0.148, hd.z + 0.20), (0.115, hd.z + 0.30), (0.012, hd.z + 0.32)], segments=16, ang_start=-math.radians(35), ang_end=math.radians(215), scale_xy=(1.0, 1.12), thickness=0.014, mat=mat_burgundy, loc=(0, -0.02, 0)),
        # Ribbed wicker market basket brimming with red apples & fresh greens!
        make_lathe("TW_Basket", [(0.14, -0.14), (0.21, 0.08)], segments=14, thickness=0.016, mat=mat_wicker, loc=(mid_h.x, mid_h.y - 0.10, mid_h.z + 0.02), cap_bottom=True),
        make_box_at("TW_Apple1", (0.10, 0.10, 0.09), loc=(mid_h.x - 0.06, mid_h.y - 0.12, mid_h.z + 0.08), bevel=0.03, mat=mat_red),
        make_box_at("TW_Apple2", (0.10, 0.10, 0.09), loc=(mid_h.x + 0.06, mid_h.y - 0.10, mid_h.z + 0.09), bevel=0.03, mat=mat_red),
        make_box_at("TW_Greens", (0.14, 0.12, 0.09), loc=(mid_h.x, mid_h.y - 0.05, mid_h.z + 0.09), bevel=0.03, mat=mat_green),
    ]
    n = join_objects("NPC_Townswoman", parts)
    n.location = Vector((22.5, 0.0, 0.0))

    # =========================================================================
    # 11. NPC_Townsman — Villager in weathered frontier vest, flat wool cap & satchel!
    # =========================================================================
    body, anc = extract_posed_humanoid(
        surveyor_glb, "Townsman", "idle", 3500, 0.99, 0.98,
        garment_tint=(0.64, 0.56, 0.46), sleeve_tint=(1.06, 0.98, 0.86),
    )
    hd = anc["DEF-head"]
    parts = [
        body,
        # Weathered flat wool cap
        make_lathe("TM_Cap", [(0.148, hd.z + 0.19), (0.162, hd.z + 0.24), (0.110, hd.z + 0.295), (0.012, hd.z + 0.305)], segments=16, scale_xy=(1.0, 1.14), thickness=0.014, mat=mat_ochre, loc=(0, -0.05, 0), cap_top=True),
        make_box_at("TM_Satchel", (0.14, 0.24, 0.24), loc=(-0.24, 0.04, 0.88), bevel=0.03, mat=mat_leather),
    ]
    n = join_objects("NPC_Townsman", parts)
    n.location = Vector((25.0, 0.0, 0.0))

    # =========================================================================
    # 12. HIGH-FIDELITY VILLAGE LANDMARKS (Banners, Signpost, Fence, Shrine, Watchtower)
    # =========================================================================
    # 12A. GuildBannerPost — Carved stone plinth, crystal finial, wind-rippled Archivist banner!
    # Build sculpted rippling wind-curved banner mesh (12x6 subdivided cloth!)
    bm_b = bmesh.new()
    b_rows, b_cols = 10, 6
    b_verts = []
    for r in range(b_rows + 1):
        v = r / float(b_rows)  # 0=top crossbar, 1=bottom pointed swallowtail
        z = 3.20 - v * 2.05
        half_w = 0.54 * (1.0 - 0.10 * v)
        row = []
        for c in range(b_cols + 1):
            u = (c / float(b_cols)) * 2.0 - 1.0  # -1..1
            x = u * half_w
            # Gentle rippling wind wave + swallowtail notch at bottom center
            wave_y = -0.08 + math.sin(v * math.pi * 1.4 + u * 0.8) * 0.12 * v
            notch_z = (1.0 - abs(u)) * 0.28 * (v ** 3)
            row.append(bm_b.verts.new((x, wave_y, z + notch_z)))
        b_verts.append(row)
    for r in range(b_rows):
        for c in range(b_cols):
            bm_b.faces.new((b_verts[r][c], b_verts[r][c + 1], b_verts[r + 1][c + 1], b_verts[r + 1][c]))
    bmesh.ops.recalc_face_normals(bm_b, faces=bm_b.faces)
    bm_mesh = bpy.data.meshes.new("GB_Cloth")
    bm_b.to_mesh(bm_mesh)
    bm_b.free()
    cloth_obj = bpy.data.objects.new("GB_Cloth", bm_mesh)
    bpy.context.collection.objects.link(cloth_obj)
    mod_sol = cloth_obj.modifiers.new("Solidify", "SOLIDIFY")
    mod_sol.thickness = 0.025
    bpy.context.view_layer.objects.active = cloth_obj
    bpy.ops.object.modifier_apply(modifier=mod_sol.name)
    apply_box_uv(cloth_obj, 1.2)
    cloth_obj.data.materials.append(mat_indigo)
    for p in cloth_obj.data.polygons:
        p.use_smooth = True

    parts = [
        make_box_at("GB_Plinth1", (0.78, 0.78, 0.36), loc=(0, 0, 0.18), bevel=0.04, mat=mat_stone),
        make_box_at("GB_Plinth2", (0.56, 0.56, 0.42), loc=(0, 0, 0.54), bevel=0.04, mat=mat_stone),
        make_rod("GB_Pole", (0, 0, 0.65), (0, 0, 3.68), 0.068, 0.052, 10, mat_wood),
        make_rod("GB_Collar", (0, 0, 3.22), (0, 0, 3.36), 0.085, 0.075, 10, mat_brass),
        make_rod("GB_Cross", (-0.68, -0.04, 3.24), (0.68, -0.04, 3.24), 0.036, 0.036, 8, mat_iron),
        make_rod("GB_EndL", (-0.68, -0.04, 3.24), (-0.78, -0.04, 3.24), 0.052, 0.012, 8, mat_brass),
        make_rod("GB_EndR", (0.68, -0.04, 3.24), (0.78, -0.04, 3.24), 0.052, 0.012, 8, mat_brass),
        make_rod("GB_Finial", (0, 0, 3.66), (0, 0, 4.02), 0.075, 0.012, 6, mat_cyan, flat=True),
        cloth_obj,
        # Embossed brass astrolabe crest centered on banner front!
        make_curved_tube("GB_Crest", [(0.24 * math.cos(a), -0.14, 2.38 + 0.24 * math.sin(a)) for a in [i * math.tau / 14.0 for i in range(15)]], [0.022] * 15, 6, mat_brass),
        make_rod("GB_CrestGem", (0, -0.13, 2.28), (0, -0.13, 2.48), 0.055, 0.012, 6, mat_cyan, flat=True),
    ]
    g = join_objects("GuildBannerPost", parts)
    g.location = Vector((0.0, 5.0, 0.0))

    # 12B. VillageSignpost — Hewn timber post, stone collar, iron-strapped directional arrows & caged street lantern!
    parts = [
        make_box_at("VS_Base", (0.58, 0.58, 0.42), loc=(0, 0, 0.21), bevel=0.04, mat=mat_stone),
        make_rod("VS_Post", (0, 0, 0.35), (0, 0, 2.95), 0.11, 0.092, 8, mat_wood),
        make_box_at("VS_Cap", (0.28, 0.28, 0.12), loc=(0, 0, 2.98), bevel=0.02, mat=mat_iron),
        # 3 angled iron-strapped wooden directional signs
        make_box_at("VS_Sign1", (1.28, 0.08, 0.30), loc=(0.45, 0.0, 2.48), rot_deg=(0, 0, 12), bevel=0.015, mat=mat_wood),
        make_box_at("VS_Strap1", (0.14, 0.10, 0.32), loc=(0.05, 0.0, 2.48), rot_deg=(0, 0, 12), bevel=0.01, mat=mat_iron),
        make_box_at("VS_Sign2", (1.22, 0.08, 0.28), loc=(-0.42, 0.0, 2.08), rot_deg=(0, 0, -24), bevel=0.015, mat=mat_wood),
        make_box_at("VS_Strap2", (0.14, 0.10, 0.30), loc=(-0.04, 0.0, 2.08), rot_deg=(0, 0, -24), bevel=0.01, mat=mat_iron),
        make_box_at("VS_Sign3", (1.05, 0.08, 0.26), loc=(0.0, -0.38, 1.72), rot_deg=(0, 0, 86), bevel=0.015, mat=mat_wood),
        # Curved wrought-iron lantern bracket + caged hexagonal warm street lantern!
        make_curved_tube("VS_Arm", [(0.08, 0, 2.72), (0.42, 0, 2.86), (0.68, 0, 2.76)], [0.028, 0.024, 0.020], 6, mat_iron),
        make_rod("VS_Chain", (0.68, 0, 2.52), (0.68, 0, 2.76), 0.014, 0.014, 6, mat_iron),
        make_rod("VS_LanCap", (0.68, 0, 2.42), (0.68, 0, 2.56), 0.17, 0.04, 6, mat_iron, flat=True),
        make_rod("VS_LanGlow", (0.68, 0, 2.12), (0.68, 0, 2.42), 0.11, 0.13, 6, mat_amber, flat=True),
        make_rod("VS_LanBot", (0.68, 0, 2.04), (0.68, 0, 2.14), 0.05, 0.13, 6, mat_iron, flat=True),
    ]
    g = join_objects("VillageSignpost", parts)
    g.location = Vector((3.5, 5.0, 0.0))

    # 12C. TimberFenceSpan — Rustic mortised oak village fence with stone collars & diagonal cross-brace!
    parts = [
        make_box_at("TF_StL", (0.34, 0.34, 0.28), loc=(-1.6, 0, 0.14), bevel=0.03, mat=mat_stone),
        make_box_at("TF_StM", (0.34, 0.34, 0.28), loc=(0.0, 0, 0.14), bevel=0.03, mat=mat_stone),
        make_box_at("TF_StR", (0.34, 0.34, 0.28), loc=(1.6, 0, 0.14), bevel=0.03, mat=mat_stone),
        make_box_at("TF_PL", (0.18, 0.18, 1.18), loc=(-1.6, 0, 0.62), bevel=0.02, mat=mat_wood),
        make_box_at("TF_PM", (0.18, 0.18, 1.18), loc=(0.0, 0, 0.62), bevel=0.02, mat=mat_wood),
        make_box_at("TF_PR", (0.18, 0.18, 1.18), loc=(1.6, 0, 0.62), bevel=0.02, mat=mat_wood),
        make_box_at("TF_TopR", (3.55, 0.14, 0.12), loc=(0, 0, 1.04), bevel=0.02, mat=mat_wood),
        make_box_at("TF_MidR", (3.45, 0.10, 0.10), loc=(0, 0, 0.58), bevel=0.02, mat=mat_wood),
        make_box_at("TF_Diag1", (1.65, 0.08, 0.09), loc=(-0.8, 0, 0.80), rot_deg=(0, 16, 0), bevel=0.015, mat=mat_wood),
        make_box_at("TF_Diag2", (1.65, 0.08, 0.09), loc=(0.8, 0, 0.80), rot_deg=(0, -16, 0), bevel=0.015, mat=mat_wood),
    ]
    g = join_objects("TimberFenceSpan", parts)
    g.location = Vector((8.0, 5.0, 0.0))

    # 12D. WayShrineAlcove — Carved limestone roadside shrine with fluted columns & glowing amber crystal!
    parts = [
        make_box_at("WS_Base", (1.95, 1.45, 0.42), loc=(0, 0, 0.21), bevel=0.05, mat=mat_stone),
        make_box_at("WS_Back", (1.55, 0.42, 2.25), loc=(0, 0.36, 1.50), bevel=0.04, mat=mat_stone),
        make_rod("WS_ColL", (-0.64, -0.35, 0.40), (-0.64, -0.35, 2.52), 0.14, 0.12, 10, mat_stone),
        make_rod("WS_ColR", (0.64, -0.35, 0.40), (0.64, -0.35, 2.52), 0.14, 0.12, 10, mat_stone),
        make_box_at("WS_Roof", (2.15, 1.65, 0.34), loc=(0, 0, 2.68), bevel=0.05, mat=mat_stone),
        make_box_at("WS_Altar", (0.75, 0.52, 0.65), loc=(0, -0.04, 0.74), bevel=0.03, mat=mat_stone),
        make_rod("WS_Gem", (0, -0.06, 1.06), (0, -0.06, 1.72), 0.14, 0.02, 6, mat_amber, flat=True),
    ]
    g = join_objects("WayShrineAlcove", parts)
    g.location = Vector((13.0, 5.0, 0.0))

    # 12E. RuinedWatchtower — Weathered circular stone frontier tower (for Overworld compatibility)
    parts = [
        make_lathe("RW_Body", [(2.35, 0.0), (2.10, 1.8), (1.92, 6.8), (2.15, 7.2)], segments=16, thickness=0.32, mat=mat_stone),
        make_box_at("RW_Door", (1.2, 0.35, 2.1), loc=(0, -2.05, 1.05), bevel=0.03, mat=mat_wood),
    ]
    for bi in range(8):
        ang = bi * math.tau / 8.0
        parts.append(make_box_at(f"RW_Merl{bi}", (0.72, 0.48, 0.85), loc=(math.cos(ang) * 1.95, math.sin(ang) * 1.95, 7.6), rot_deg=(0, 0, math.degrees(ang) + 90), bevel=0.03, mat=mat_stone))
    g = join_objects("RuinedWatchtower", parts)
    g.location = Vector((19.0, 5.0, 0.0))

    out_path = os.path.join(MODELS_DIR, "npc_kit.glb")
    export_glb(out_path)


if __name__ == "__main__":
    build_npc_kit()
