#!/usr/bin/env python3
"""
Builds high-fidelity, RIGGED & SKELETALLY ANIMATED 3D town/camp NPCs plus village landmarks:
  - Individual rigged NPC GLBs -> game/assets/models/npcs/<NPC_Name>.glb
      Each NPC preserves its full Rigify skeleton, skin-preserving PBR humanoid mesh,
      bone-skinned clothing/pleated robes/hats/tools, and clean NLA skeletal animations:
        * Idle  (40f) — lifelike breathing, gentle head scan, subtle role-specific hand/tool sway
        * Walk  (28f) — full bipedal leg stride, knee bend, hip rise/drop & natural arm swing
        * Smith (32f) — weighty blacksmith hammer wind-up, strike impact, recoil & tongs inspection
  - Village landmarks GLB -> game/assets/models/npc_kit.glb
      GuildBannerPost, VillageSignpost, TimberFenceSpan, WayShrineAlcove, RuinedWatchtower
"""

import bpy
import bmesh
import math
import os
import sys
import numpy as np
from mathutils import Vector, Euler, Matrix

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)
from common import (
    reset_scene,
    export_glb,
    make_beveled_box,
    make_curved_tube,
    apply_box_uv,
)

ROOT_DIR = os.path.dirname(os.path.dirname(SCRIPT_DIR))
TEX_DIR = os.path.join(ROOT_DIR, "game", "assets", "textures")
MODELS_DIR = os.path.join(ROOT_DIR, "game", "assets", "models")
NPCS_DIR = os.path.join(MODELS_DIR, "npcs")


# ---------------------------------------------------------------------------
# Material & Geometry Helpers
# ---------------------------------------------------------------------------

def _load_img(path, colorspace="sRGB"):
    img = bpy.data.images.load(path, check_existing=True)
    img.colorspace_settings.name = colorspace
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
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    obj.select_set(False)
    return obj


def make_rod(name, p0, p1, r0, r1, segments, mat, flat=False):
    obj = make_curved_tube(name, [p0, p1], [r0, r1], segments=segments, mat=mat)
    if flat:
        for p in obj.data.polygons:
            p.use_smooth = False
    return obj


def make_lathe(name, profile_rz, segments=16, ang_start=0.0, ang_end=math.tau, scale_xy=(1.0, 1.0),
               thickness=0.0, mat=None, loc=(0, 0, 0), rot_deg=(0, 0, 0),
               cap_top=False, cap_bottom=False, flat=False, pleats=0, pleat_amp=0.0):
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
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    obj.select_set(False)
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


def make_recolored_hero_material(base_mat, new_name, garment_tint, sleeve_tint=None, hair_tint=None):
    """Skin-preserving PBR garment regrading for our Hunyuan3D-2.1 sculpted humanoids."""
    mat = base_mat.copy()
    mat.name = new_name
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Metallic"].default_value = 0.04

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

    below_neck = np.clip((yn - 0.165) / 0.030, 0.0, 1.0)
    skin_chroma = np.clip((r - g) * 6.0, 0.0, 1.0) * np.clip((g - b) * 5.0, 0.0, 1.0)
    near_hands = (
        np.clip((np.abs(xn - 0.5) - 0.30) / 0.06, 0.0, 1.0)
        * np.clip((yn - 0.40) / 0.05, 0.0, 1.0)
        * np.clip((0.60 - yn) / 0.05, 0.0, 1.0)
    )
    cloth_w = below_neck * (1.0 - near_hands * skin_chroma)
    boot_w = np.clip((yn - 0.80) / 0.05, 0.0, 1.0)
    cloth_w = cloth_w * (1.0 - boot_w * 0.72)

    gt = np.array(garment_tint, dtype=np.float32)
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
    new_img.pixels.foreach_set(np.flipud(np.clip(rgba, 0.0, 1.0)).astype(np.float32).ravel())
    new_img.scale(512, 512)
    new_img.pack()
    src_node.image = new_img
    return mat


# ---------------------------------------------------------------------------
# Exact World-Space Rigify Posing, Inverse-Skinning & Skeletal Action Baking
# ---------------------------------------------------------------------------

def clear_pose(arm):
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)
        pb.location = Vector((0.0, 0.0, 0.0))
        pb.scale = Vector((1.0, 1.0, 1.0))
    bpy.context.view_layer.update()


def aim_bone_dir(arm, bname, world_dir):
    """Aims a bone's +Y axis cleanly along world_dir using exact quaternion math (zero roll artifacts)."""
    pb = arm.pose.bones.get(bname)
    if not pb:
        return
    bpy.context.view_layer.update()
    cur_y = (pb.matrix.to_3x3() @ Vector((0.0, 1.0, 0.0))).normalized()
    tgt = Vector(world_dir).normalized()
    q_world = cur_y.rotation_difference(tgt)
    pb.rotation_mode = "QUATERNION"
    parent_m = pb.parent.matrix.to_3x3() if pb.parent else Matrix.Identity(3)
    rest_m = pb.bone.matrix_local.to_3x3()
    local_rest = (pb.parent.bone.matrix_local.to_3x3().inverted() @ rest_m) if pb.parent else rest_m
    target_m = q_world.to_matrix() @ pb.matrix.to_3x3()
    local_m = (parent_m @ local_rest).inverted() @ target_m
    pb.rotation_quaternion = local_m.to_quaternion()
    bpy.context.view_layer.update()


def apply_world_rot_delta(arm, bname, rx_deg=0.0, ry_deg=0.0, rz_deg=0.0):
    """Applies a clean world-space Euler offset (rx=pitch, ry=roll, rz=yaw) onto a pose bone."""
    pb = arm.pose.bones.get(bname)
    if not pb:
        return
    bpy.context.view_layer.update()
    r_world = Euler((math.radians(rx_deg), math.radians(ry_deg), math.radians(rz_deg)), "XYZ").to_matrix()
    pb.rotation_mode = "QUATERNION"
    parent_m = pb.parent.matrix.to_3x3() if pb.parent else Matrix.Identity(3)
    rest_m = pb.bone.matrix_local.to_3x3()
    local_rest = (pb.parent.bone.matrix_local.to_3x3().inverted() @ rest_m) if pb.parent else rest_m
    target_m = r_world @ pb.matrix.to_3x3()
    local_m = (parent_m @ local_rest).inverted() @ target_m
    pb.rotation_quaternion = local_m.to_quaternion()
    bpy.context.view_layer.update()


def set_bone_world_offset(arm, bname, world_vec):
    """Translates a pose bone (e.g. DEF-hips) by a clean world-space vector."""
    pb = arm.pose.bones.get(bname)
    if not pb:
        return
    rest_m = pb.bone.matrix_local.to_3x3()
    pb.location = rest_m.inverted() @ Vector(world_vec)
    bpy.context.view_layer.update()


def apply_arm_preset(arm, pose_preset):
    """Poses upper arms & forearms into natural village role stances."""
    if pose_preset == "staff":
        aim_bone_dir(arm, "DEF-upper_arm.R", (-0.30, -0.25, -0.92))
        aim_bone_dir(arm, "DEF-forearm.R", (-0.12, -0.78, -0.60))
        aim_bone_dir(arm, "DEF-upper_arm.L", (0.28, 0.04, -0.96))
        aim_bone_dir(arm, "DEF-forearm.L", (0.14, -0.32, -0.94))
    elif pose_preset == "smith":
        aim_bone_dir(arm, "DEF-upper_arm.R", (-0.36, -0.32, -0.87))
        aim_bone_dir(arm, "DEF-forearm.R", (-0.10, -0.85, 0.42))
        aim_bone_dir(arm, "DEF-upper_arm.L", (0.30, -0.28, -0.91))
        aim_bone_dir(arm, "DEF-forearm.L", (0.08, -0.82, -0.30))
    elif pose_preset == "basket":
        aim_bone_dir(arm, "DEF-upper_arm.R", (-0.28, -0.18, -0.94))
        aim_bone_dir(arm, "DEF-forearm.R", (0.22, -0.86, -0.38))
        aim_bone_dir(arm, "DEF-upper_arm.L", (0.28, -0.18, -0.94))
        aim_bone_dir(arm, "DEF-forearm.L", (-0.22, -0.86, -0.38))
    elif pose_preset == "tankard":
        aim_bone_dir(arm, "DEF-upper_arm.R", (-0.30, -0.22, -0.92))
        aim_bone_dir(arm, "DEF-forearm.R", (-0.06, -0.88, 0.16))
        aim_bone_dir(arm, "DEF-upper_arm.L", (0.26, 0.05, -0.96))
        aim_bone_dir(arm, "DEF-forearm.L", (0.12, -0.24, -0.96))
    elif pose_preset == "guard":
        aim_bone_dir(arm, "DEF-upper_arm.R", (-0.32, -0.26, -0.91))
        aim_bone_dir(arm, "DEF-forearm.R", (-0.15, -0.82, -0.38))
        aim_bone_dir(arm, "DEF-upper_arm.L", (0.34, -0.15, -0.93))
        aim_bone_dir(arm, "DEF-forearm.L", (0.18, -0.68, -0.66))
    else:
        aim_bone_dir(arm, "DEF-upper_arm.R", (-0.26, 0.04, -0.96))
        aim_bone_dir(arm, "DEF-forearm.R", (-0.14, -0.34, -0.93))
        aim_bone_dir(arm, "DEF-upper_arm.L", (0.26, 0.04, -0.96))
        aim_bone_dir(arm, "DEF-forearm.L", (0.14, -0.34, -0.93))


def keyframe_animated_bones(arm, frame, bones):
    for bn in bones:
        pb = arm.pose.bones.get(bn)
        if not pb:
            continue
        pb.rotation_mode = "QUATERNION"
        pb.keyframe_insert(data_path="rotation_quaternion", frame=frame)
        if bn == "DEF-hips":
            pb.keyframe_insert(data_path="location", frame=frame)


ANIM_BONES = [
    "DEF-hips", "DEF-spine.001", "DEF-spine.002", "DEF-spine.003", "DEF-neck", "DEF-head",
    "DEF-upper_arm.L", "DEF-forearm.L", "DEF-hand.L",
    "DEF-upper_arm.R", "DEF-forearm.R", "DEF-hand.R",
    "DEF-thigh.L", "DEF-shin.L", "DEF-foot.L",
    "DEF-thigh.R", "DEF-shin.R", "DEF-foot.R",
]


def push_action_to_nla(arm, action, action_name, frame_end):
    track = arm.animation_data.nla_tracks.new()
    track.name = action_name
    strip = track.strips.new(action_name, 1, action)
    strip.action_frame_start = 1
    strip.action_frame_end = frame_end
    arm.animation_data.action = None


def build_npc_animations(arm, pose_preset, include_smith=False):
    """Authors crisp, looping skeletal Idle, Walk (and Smith) clips directly onto the Rigify armature."""
    if arm.animation_data is None:
        arm.animation_data_create()
    arm.animation_data.action = None
    for tr in list(arm.animation_data.nla_tracks):
        arm.animation_data.nla_tracks.remove(tr)

    # -------------------------------------------------------------------------
    # 1. Idle (40f @ 24fps = 1.67s seamless breathing + gentle head look-around)
    # -------------------------------------------------------------------------
    act_idle = bpy.data.actions.new(name="Idle")
    arm.animation_data.action = act_idle
    idle_steps = [
        (1,  0.000,  0.0,  0.0,  0.0),
        (11, 0.008,  1.8,  4.5,  1.5),
        (21, 0.002,  0.4,  0.0, -1.2),
        (31, 0.007,  1.6, -5.0,  1.2),
        (40, 0.000,  0.0,  0.0,  0.0),
    ]
    for f, hip_z, chest_rx, head_rz, spine_rz in idle_steps:
        clear_pose(arm)
        set_bone_world_offset(arm, "DEF-hips", (0.0, 0.0, hip_z))
        apply_world_rot_delta(arm, "DEF-spine.002", rx_deg=chest_rx, rz_deg=spine_rz)
        apply_world_rot_delta(arm, "DEF-head", rx_deg=-chest_rx * 0.6, rz_deg=head_rz)
        apply_arm_preset(arm, pose_preset)
        # Subtle breathing sway on forearms
        if pose_preset == "staff":
            apply_world_rot_delta(arm, "DEF-forearm.L", rx_deg=chest_rx * 1.4)
        elif pose_preset == "tankard":
            apply_world_rot_delta(arm, "DEF-forearm.R", rx_deg=-chest_rx * 1.6)
        keyframe_animated_bones(arm, f, ANIM_BONES)
    push_action_to_nla(arm, act_idle, "Idle", 40)

    # -------------------------------------------------------------------------
    # 2. Walk (24f @ 24fps = 1.00s grounded casual village walk — narrow stance, natural ~0.50m step,
    #    crisp knee bend, and mathematically locked planted foot on every single frame!)
    # -------------------------------------------------------------------------
    act_walk = bpy.data.actions.new(name="Walk")
    arm.animation_data.action = act_walk
    carry_hands = pose_preset in ("basket",)
    hold_right = pose_preset in ("staff", "guard", "tankard", "smith")

    # Rest ankle height above ground so planted foot ALWAYS kisses the cobblestones cleanly!
    clear_pose(arm)
    rest_ankle_z = min(
        arm.pose.bones["DEF-foot.L"].head.z,
        arm.pose.bones["DEF-foot.R"].head.z,
    )

    def ground_lowest_foot():
        bpy.context.view_layer.update()
        fl_z = arm.pose.bones["DEF-foot.L"].head.z
        fr_z = arm.pose.bones["DEF-foot.R"].head.z
        dz = rest_ankle_z - min(fl_z, fr_z)
        pb_hips = arm.pose.bones.get("DEF-hips")
        if pb_hips:
            rest_m = pb_hips.bone.matrix_local.to_3x3()
            pb_hips.location += rest_m.inverted() @ Vector((0.0, 0.0, dz))
            bpy.context.view_layer.update()

    def set_walk_frame(f, phase_idx):
        clear_pose(arm)
        mirror = phase_idx >= 4
        p = phase_idx % 4
        sgn = -1.0 if mirror else 1.0
        t_lead, s_lead = ("DEF-thigh.R", "DEF-shin.R") if mirror else ("DEF-thigh.L", "DEF-shin.L")
        t_trail, s_trail = ("DEF-thigh.L", "DEF-shin.L") if mirror else ("DEF-thigh.R", "DEF-shin.R")
        u_opp, f_opp = ("DEF-upper_arm.L", "DEF-forearm.L") if mirror else ("DEF-upper_arm.R", "DEF-forearm.R")
        u_same, f_same = ("DEF-upper_arm.R", "DEF-forearm.R") if mirror else ("DEF-upper_arm.L", "DEF-forearm.L")
        # Gently adduct thighs INWARD toward the centerline so legs track naturally (dx ~ 0.12m, not wide straddle!)
        x_lead = 0.045 if mirror else -0.045
        x_trail = -x_lead

        if p == 0:
            # Contact: casual front heel strike (y ~ -0.24m), back toe push-off (y ~ +0.26m) -> ~0.50m step!
            apply_world_rot_delta(arm, "DEF-hips", ry_deg=2.2 * sgn, rz_deg=-4.5 * sgn)
            apply_world_rot_delta(arm, "DEF-spine.002", rx_deg=3.5, rz_deg=6.5 * sgn)
            apply_world_rot_delta(arm, "DEF-head", rx_deg=-2.5, rz_deg=-2.0 * sgn)
            aim_bone_dir(arm, t_lead, (x_lead, -0.32, -0.94))
            aim_bone_dir(arm, s_lead, (x_lead * 0.5, -0.24, -0.97))
            aim_bone_dir(arm, t_trail, (x_trail, 0.25, -0.96))
            aim_bone_dir(arm, s_trail, (x_trail * 0.5, 0.44, -0.89))
            arm_fwd, arm_bck = (-0.28, -0.50), (0.24, 0.08)
        elif p == 1:
            # Down / Weight-Loading: planted knee absorbs weight, trailing heel lifts with crisp ~62° knee bend!
            apply_world_rot_delta(arm, "DEF-hips", ry_deg=3.0 * sgn, rz_deg=-2.8 * sgn)
            apply_world_rot_delta(arm, "DEF-spine.002", rx_deg=4.2, rz_deg=4.0 * sgn)
            apply_world_rot_delta(arm, "DEF-head", rx_deg=-3.0, rz_deg=-1.2 * sgn)
            aim_bone_dir(arm, t_lead, (x_lead, -0.22, -0.97))
            aim_bone_dir(arm, s_lead, (x_lead * 0.5, 0.08, -0.995))
            aim_bone_dir(arm, t_trail, (x_trail, 0.14, -0.98))
            aim_bone_dir(arm, s_trail, (x_trail * 0.5, 0.78, -0.62))
            arm_fwd, arm_bck = (-0.18, -0.40), (0.18, 0.02)
        elif p == 2:
            # Passing: planted leg straight underneath hip, swinging knee drives forward with ~60° bent shin!
            apply_world_rot_delta(arm, "DEF-hips", ry_deg=-1.8 * sgn, rz_deg=0.0)
            apply_world_rot_delta(arm, "DEF-spine.002", rx_deg=2.5, rz_deg=0.0)
            apply_world_rot_delta(arm, "DEF-head", rx_deg=-2.0, rz_deg=0.0)
            aim_bone_dir(arm, t_lead, (x_lead * 0.8, 0.00, -0.999))
            aim_bone_dir(arm, s_lead, (x_lead * 0.4, 0.03, -0.999))
            aim_bone_dir(arm, t_trail, (x_trail, -0.30, -0.95))
            aim_bone_dir(arm, s_trail, (x_trail * 0.5, 0.62, -0.78))
            arm_fwd, arm_bck = (0.02, -0.22), (0.02, -0.22)
        else:
            # High-Point / Reach: planted leg begins push-off behind, swinging knee reaches forward to plant!
            apply_world_rot_delta(arm, "DEF-hips", ry_deg=-2.2 * sgn, rz_deg=3.0 * sgn)
            apply_world_rot_delta(arm, "DEF-spine.002", rx_deg=3.0, rz_deg=-4.2 * sgn)
            apply_world_rot_delta(arm, "DEF-head", rx_deg=-2.2, rz_deg=1.4 * sgn)
            aim_bone_dir(arm, t_lead, (x_lead, 0.16, -0.985))
            aim_bone_dir(arm, s_lead, (x_lead * 0.5, 0.24, -0.97))
            aim_bone_dir(arm, t_trail, (x_trail, -0.38, -0.92))
            aim_bone_dir(arm, s_trail, (x_trail * 0.5, -0.06, -0.995))
            arm_fwd, arm_bck = (0.18, 0.04), (-0.20, -0.42)

        if carry_hands:
            apply_arm_preset(arm, pose_preset)
        else:
            ux_opp = 0.18 if mirror else -0.18
            ux_same = -ux_opp
            if hold_right and u_opp == "DEF-upper_arm.R":
                aim_bone_dir(arm, "DEF-upper_arm.R", (-0.28, -0.24, -0.92))
                aim_bone_dir(arm, "DEF-forearm.R", (-0.12, -0.78, -0.58))
            else:
                aim_bone_dir(arm, u_opp, (ux_opp, arm_fwd[0], -0.92))
                aim_bone_dir(arm, f_opp, (ux_opp * 0.6, arm_fwd[1], -0.84))
            if hold_right and u_same == "DEF-upper_arm.R":
                aim_bone_dir(arm, "DEF-upper_arm.R", (-0.28, -0.20, -0.93))
                aim_bone_dir(arm, "DEF-forearm.R", (-0.12, -0.76, -0.60))
            else:
                aim_bone_dir(arm, u_same, (ux_same, arm_bck[0], -0.92))
                aim_bone_dir(arm, f_same, (ux_same * 0.6, arm_bck[1], -0.92))

        # Automatically lock the planted foot squarely onto the ground plane on every keyframe!
        ground_lowest_foot()
        keyframe_animated_bones(arm, f, ANIM_BONES)

    for fi, pidx in [(1, 0), (4, 1), (7, 2), (10, 3), (13, 4), (16, 5), (19, 6), (22, 7), (25, 0)]:
        set_walk_frame(fi, pidx)
    push_action_to_nla(arm, act_walk, "Walk", 25)

    # -------------------------------------------------------------------------
    # 3. Smith (32f @ 24fps = 1.33s weighty blacksmith hammering hitting dead-center on anvil!)
    # -------------------------------------------------------------------------
    if include_smith:
        act_smith = bpy.data.actions.new(name="Smith")
        arm.animation_data.action = act_smith

        def set_smith_pose(f, hip_z, torso_rx, torso_rz, u_r, f_r, u_l, f_l, head_rx=12.0):
            clear_pose(arm)
            set_bone_world_offset(arm, "DEF-hips", (0.0, 0.0, hip_z))
            # Braced athletic blacksmith stance with visible knee flex!
            aim_bone_dir(arm, "DEF-thigh.L", (0.12, -0.22, -0.96))
            aim_bone_dir(arm, "DEF-shin.L", (0.06, 0.14, -0.98))
            aim_bone_dir(arm, "DEF-thigh.R", (-0.14, 0.14, -0.97))
            aim_bone_dir(arm, "DEF-shin.R", (-0.06, 0.22, -0.97))
            apply_world_rot_delta(arm, "DEF-spine.002", rx_deg=torso_rx, rz_deg=torso_rz)
            apply_world_rot_delta(arm, "DEF-head", rx_deg=head_rx, rz_deg=-torso_rz * 0.45)
            aim_bone_dir(arm, "DEF-upper_arm.R", u_r)
            aim_bone_dir(arm, "DEF-forearm.R", f_r)
            aim_bone_dir(arm, "DEF-upper_arm.L", u_l)
            aim_bone_dir(arm, "DEF-forearm.L", f_l)
            keyframe_animated_bones(arm, f, ANIM_BONES)

        # f1: Poised ready over glowing iron bar on anvil
        set_smith_pose(1,  -0.04,  8.0,   4.0, (-0.26, -0.48, -0.84), (0.06, -0.92,  0.34), (0.24, -0.42, -0.87), (-0.08, -0.94, -0.28), 14.0)
        # f9: High overhead wind-up! Hammer lifted squarely behind right shoulder!
        set_smith_pose(9,   0.00, -8.0, -16.0, (-0.30, -0.14,  0.62), (-0.08,  0.32,  0.94), (0.24, -0.44, -0.86), (-0.08, -0.95, -0.24),  8.0)
        # f14: WEIGHTY ANVIL STRIKE IMPACT! Torso drives forward, hammer lands DEAD-CENTER on anvil face (y ~ -0.78, z ~ 1.10)!
        set_smith_pose(14, -0.09, 22.0,  14.0, (-0.12, -0.78, -0.61), (0.18, -0.95, -0.24), (0.24, -0.42, -0.87), (-0.10, -0.95, -0.30), 18.0)
        # f17: Crisp metallic recoil bounce off the steel!
        set_smith_pose(17, -0.04, 12.0,   6.0, (-0.22, -0.58, -0.78), (0.10, -0.94,  0.22), (0.24, -0.42, -0.87), (-0.08, -0.94, -0.26), 14.0)
        # f22: Rhythmic shaping-tap lift (left tongs rotate the glowing bar slightly!)
        set_smith_pose(22, -0.02,  2.0,  -8.0, (-0.28, -0.32, -0.28), (0.02, -0.42,  0.90), (0.24, -0.46, -0.85), (-0.02, -0.94, -0.14), 12.0)
        # f26: Crisp secondary shaping tap squarely onto the anvil!
        set_smith_pose(26, -0.07, 18.0,  11.0, (-0.14, -0.74, -0.66), (0.16, -0.95, -0.22), (0.24, -0.42, -0.87), (-0.10, -0.95, -0.28), 16.0)
        # f32: Seamless loop return to frame 1
        set_smith_pose(32, -0.04,  8.0,   4.0, (-0.26, -0.48, -0.84), (0.06, -0.92,  0.34), (0.24, -0.42, -0.87), (-0.08, -0.94, -0.28), 14.0)

        push_action_to_nla(arm, act_smith, "Smith", 32)

    clear_pose(arm)


def bind_rigid_prop(obj, arm, bone_name, pose_mats):
    """Inverse-transforms a prop authored in the reference pose back into rest-pose space
    and weights 100% of its vertices to `bone_name`, guaranteeing exact 0.000mm alignment at runtime!"""
    m_pose = pose_mats.get(bone_name)
    rest_b = arm.data.bones.get(bone_name)
    if m_pose is not None and rest_b is not None:
        m_bind = rest_b.matrix_local @ m_pose.inverted()
        for v in obj.data.vertices:
            v.co = m_bind @ v.co
        obj.data.update()
    obj.vertex_groups.clear()
    vg = obj.vertex_groups.new(name=bone_name)
    vg.add([v.index for v in obj.data.vertices], 1.0, "REPLACE")


def bind_skirt_prop(obj, arm):
    """Weights pleated robes, dresses & long aprons smoothly across DEF-hips, DEF-thigh.L/R & DEF-shin.L/R
    so skirts flow naturally with every stride instead of legs poking through a stiff cone!"""
    obj.vertex_groups.clear()
    vg_hips = obj.vertex_groups.new(name="DEF-hips")
    vg_tl = obj.vertex_groups.new(name="DEF-thigh.L")
    vg_tr = obj.vertex_groups.new(name="DEF-thigh.R")
    vg_sl = obj.vertex_groups.new(name="DEF-shin.L")
    vg_sr = obj.vertex_groups.new(name="DEF-shin.R")
    for v in obj.data.vertices:
        x, z = v.co.x, v.co.z
        # Smooth L/R blend across centerline (-0.08..+0.08)
        t_left = max(0.0, min(1.0, (x + 0.08) / 0.16))
        t_right = 1.0 - t_left
        # Smooth vertical blend: waist (z >= 0.86) -> hips, thighs (0.48..0.86), shins (z < 0.48)
        if z >= 0.86:
            vg_hips.add([v.index], 1.0, "REPLACE")
        elif z >= 0.46:
            leg_w = (0.86 - z) / 0.40  # 0 at waist -> 1 at knee
            hip_w = 1.0 - leg_w * 0.78
            rem = 1.0 - hip_w
            vg_hips.add([v.index], hip_w, "REPLACE")
            if t_left > 0.01:
                vg_tl.add([v.index], rem * t_left, "REPLACE")
            if t_right > 0.01:
                vg_tr.add([v.index], rem * t_right, "REPLACE")
        else:
            shin_w = min(0.55, (0.46 - z) / 0.44 * 0.55)
            thigh_w = 0.80 - shin_w
            hip_w = 0.20
            vg_hips.add([v.index], hip_w, "REPLACE")
            if t_left > 0.01:
                vg_tl.add([v.index], thigh_w * t_left, "REPLACE")
                vg_sl.add([v.index], shin_w * t_left, "REPLACE")
            if t_right > 0.01:
                vg_tr.add([v.index], thigh_w * t_right, "REPLACE")
                vg_sr.add([v.index], shin_w * t_right, "REPLACE")


def load_rigged_npc_base(glb_path, name, pose_preset, target_tris, height_scale, width_scale,
                         garment_tint, sleeve_tint=None, hair_tint=None):
    """Imports a clean rigged hero GLB, decimates while preserving exact Rigify weights,
    applies stature scaling cleanly to the armature, recolors garments, and returns
    (arm, body, anchors, pose_mats)."""
    reset_scene()
    bpy.ops.import_scene.gltf(filepath=glb_path)
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    body = next(o for o in bpy.data.objects if o.type == "MESH" and len(o.data.vertices) > 1000)
    for o in list(bpy.data.objects):
        if o not in (arm, body):
            bpy.data.objects.remove(o, do_unlink=True)

    # Clear imported hero actions
    if arm.animation_data:
        arm.animation_data.action = None
        for tr in list(arm.animation_data.nla_tracks):
            arm.animation_data.nla_tracks.remove(tr)
    clear_pose(arm)

    # Decimate mesh cleanly while preserving Armature modifier & vertex group weights!
    cur_tris = sum(max(1, len(p.vertices) - 2) for p in body.data.polygons)
    if cur_tris > target_tris:
        dec = body.modifiers.new("Dec", "DECIMATE")
        dec.ratio = max(0.08, float(target_tris) / float(cur_tris))
        dec.use_collapse_triangulate = True
        bpy.context.view_layer.objects.active = body
        bpy.ops.object.modifier_move_to_index(modifier=dec.name, index=0)
        bpy.ops.object.modifier_apply(modifier=dec.name)
    for p in body.data.polygons:
        p.use_smooth = True

    # Recolor clothing material while preserving sculpted face & hands!
    if body.data.materials:
        body.data.materials[0] = make_recolored_hero_material(
            body.data.materials[0], f"{name}_Mat", garment_tint, sleeve_tint, hair_tint
        )
    body.name = f"{name}_Body"
    arm.name = f"{name}_Armature"

    # Compute reference pose matrices & world anchor positions in the character's default pose
    apply_arm_preset(arm, pose_preset)
    anchors = {}
    pose_mats = {}
    for bn in ["DEF-hand.R", "DEF-hand.L", "DEF-head", "DEF-spine.001", "DEF-spine.002", "DEF-spine.003", "DEF-hips"]:
        pb = arm.pose.bones.get(bn)
        if pb:
            anchors[bn] = pb.head.copy()
            pose_mats[bn] = pb.matrix.copy()

    # Ground feet precisely at z = 0 using rest-pose vertices
    clear_pose(arm)
    min_z = min(v.co.z for v in body.data.vertices)
    if abs(min_z) > 1e-4:
        arm.location.z = -min_z

    # Store subtle stature scale on armature (applied cleanly in Godot!)
    arm.scale = Vector((width_scale, width_scale, height_scale))
    return arm, body, anchors, pose_mats


def finalize_and_export_npc(npc_name, arm, body, bound_parts, pose_preset, include_smith=False):
    """Joins all bone-weighted accessories into the skinned body mesh, bakes NLA animations,
    and exports game/assets/models/npcs/<npc_name>.glb!"""
    # Ensure armature modifier stays active on the joined mesh
    clear_pose(arm)
    bpy.ops.object.select_all(action="DESELECT")
    for p in bound_parts:
        p.select_set(True)
    body.select_set(True)
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.join()
    body = bpy.context.active_object
    body.name = npc_name
    body.data.validate(verbose=False)

    # Bake skeletal Idle, Walk (and Smith) clips directly onto the Rigify armature!
    build_npc_animations(arm, pose_preset, include_smith=include_smith)

    out_path = os.path.join(NPCS_DIR, f"{npc_name}.glb")
    export_glb(out_path)


def make_npc_palette():
    return {
        "indigo": make_tinted_pbr_mat("NpcIndigo", "stone_pillar", (0.11, 0.17, 0.42), rough=0.94, normal_strength=0.32),
        "ochre": make_tinted_pbr_mat("NpcOchre", "stone_pillar", (0.68, 0.46, 0.22), rough=0.90, normal_strength=0.32),
        "leather": make_tinted_pbr_mat("NpcLeather", "stone_pillar", (0.34, 0.20, 0.12), rough=0.84, normal_strength=0.48),
        "burgundy": make_tinted_pbr_mat("NpcBurgundy", "stone_pillar", (0.52, 0.14, 0.14), rough=0.92, normal_strength=0.32),
        "sage": make_tinted_pbr_mat("NpcSage", "stone_pillar", (0.22, 0.42, 0.26), rough=0.92, normal_strength=0.32),
        "saffron": make_tinted_pbr_mat("NpcSaffron", "stone_pillar", (0.78, 0.56, 0.20), rough=0.90, normal_strength=0.32),
        "linen": make_tinted_pbr_mat("NpcLinen", "stone_pillar", (0.86, 0.80, 0.68), rough=0.94, normal_strength=0.28),
        "iron": make_tinted_pbr_mat("NpcIron", "delver_plate", (0.34, 0.37, 0.42), rough=0.40, metal=0.84, normal_strength=0.55),
        "steel": make_tinted_pbr_mat("NpcSteel", "delver_plate", (0.62, 0.66, 0.72), rough=0.30, metal=0.90, normal_strength=0.40),
        "brass": make_tinted_pbr_mat("NpcBrass", "delver_plate", (0.90, 0.70, 0.30), rough=0.32, metal=0.86, normal_strength=0.40),
        "wood": make_tinted_pbr_mat("NpcWood", "stone_pillar", (0.42, 0.28, 0.18), rough=0.86, normal_strength=0.65),
        "wicker": make_tinted_pbr_mat("NpcWicker", "stone_flagstone", (0.76, 0.58, 0.32), rough=0.90, normal_strength=0.75),
        "stone": make_tinted_pbr_mat("NpcStone", "stone_pillar", (0.92, 0.88, 0.80), rough=0.88, normal_strength=0.85),
        "cyan": make_flat_mat("NpcCyanGlow", (0.36, 0.94, 1.0), rough=0.16, emission=(0.24, 0.88, 1.0), em_strength=3.0),
        "amber": make_flat_mat("NpcAmberGlow", (1.0, 0.80, 0.34), rough=0.18, emission=(1.0, 0.68, 0.22), em_strength=3.2),
        "red": make_flat_mat("NpcRedFruit", (0.76, 0.18, 0.14), rough=0.65),
        "green": make_flat_mat("NpcHerbGreen", (0.24, 0.52, 0.22), rough=0.82),
        "parchment": make_flat_mat("NpcParchment", (0.90, 0.84, 0.70), rough=0.90),
    }


def build_all_rigged_npcs():
    delver_glb = os.path.join(MODELS_DIR, "delver.glb")
    surveyor_glb = os.path.join(MODELS_DIR, "surveyor.glb")
    os.makedirs(NPCS_DIR, exist_ok=True)

    # 1. NPC_ArchivistOrin
    arm, body, anc, pm = load_rigged_npc_base(
        delver_glb, "Orin", "staff", 3600, 1.01, 0.96,
        garment_tint=(0.34, 0.44, 0.76), sleeve_tint=(0.28, 0.36, 0.62), hair_tint=(1.15, 1.18, 1.22),
    )
    m = make_npc_palette()
    hr, hd, sp = anc["DEF-hand.R"], anc["DEF-head"], anc["DEF-spine.003"]
    skirt_parts = [
        make_lathe("Orin_Robe", [(0.34, 0.04), (0.30, 0.46), (0.22, 0.92)], segments=28, scale_xy=(1.04, 0.86), thickness=0.018, mat=m["indigo"], pleats=9, pleat_amp=0.055),
        make_lathe("Orin_Hem", [(0.352, 0.04), (0.342, 0.11)], segments=28, scale_xy=(1.04, 0.86), thickness=0.014, mat=m["brass"], pleats=9, pleat_amp=0.055),
        make_box_at("Orin_Stole", (0.11, 0.03, 0.76), loc=(0.0, -0.24, 0.54), rot_deg=(-8.0, 0.0, 0.0), bevel=0.008, mat=m["brass"]),
    ]
    for p in skirt_parts:
        bind_skirt_prop(p, arm)
    sash = make_lathe("Orin_Sash", [(0.235, 0.88), (0.232, 0.99)], segments=18, scale_xy=(1.05, 0.88), thickness=0.018, mat=m["leather"])
    bind_rigid_prop(sash, arm, "DEF-spine.001", pm)
    mantle = make_lathe("Orin_Mantle", [(0.255, sp.z - 0.06), (0.265, sp.z + 0.08), (0.145, sp.z + 0.18)], segments=24, scale_xy=(1.06, 0.82), thickness=0.016, mat=m["indigo"], pleats=7, pleat_amp=0.035)
    bind_rigid_prop(mantle, arm, "DEF-spine.003", pm)
    hood = make_lathe("Orin_Hood", [(0.148, hd.z + 0.04), (0.152, hd.z + 0.20), (0.122, hd.z + 0.31), (0.012, hd.z + 0.34)], segments=16, ang_start=-math.radians(40), ang_end=math.radians(220), scale_xy=(1.0, 1.14), thickness=0.015, mat=m["indigo"], loc=(0, -0.02, 0))
    bind_rigid_prop(hood, arm, "DEF-head", pm)
    staff_parts = [
        make_rod("Orin_Staff", (hr.x, hr.y, 0.02), (hr.x, hr.y, 1.98), 0.024, 0.028, 8, m["wood"]),
        make_curved_tube("Orin_Ring", [(hr.x + 0.12 * math.cos(a), hr.y, 2.08 + 0.12 * math.sin(a)) for a in [i * math.tau / 14.0 for i in range(15)]], [0.016] * 15, 6, m["brass"]),
        make_rod("Orin_Gem", (hr.x, hr.y, 1.98), (hr.x, hr.y, 2.18), 0.044, 0.008, 6, m["cyan"], flat=True),
    ]
    for p in staff_parts:
        bind_rigid_prop(p, arm, "DEF-hand.R", pm)
    finalize_and_export_npc("NPC_ArchivistOrin", arm, body, skirt_parts + [sash, mantle, hood] + staff_parts, "staff")

    # 2. NPC_SeraSmith (WITH REAL SKELETAL SMITH HAMMERING ANIMATION!)
    arm, body, anc, pm = load_rigged_npc_base(
        delver_glb, "Sera", "smith", 3600, 0.99, 1.03,
        garment_tint=(0.48, 0.38, 0.32), sleeve_tint=(0.76, 0.66, 0.56),
    )
    m = make_npc_palette()
    hr, hl, hd, sp = anc["DEF-hand.R"], anc["DEF-hand.L"], anc["DEF-head"], anc["DEF-spine.003"]
    apron = make_lathe("Sera_Apron", [(0.26, 0.36), (0.23, 0.94), (0.215, sp.z + 0.04)], segments=14, ang_start=-math.radians(146), ang_end=-math.radians(34), scale_xy=(1.06, 0.92), thickness=0.018, mat=m["leather"], loc=(0, -0.035, 0))
    bind_skirt_prop(apron, arm)
    belt = make_lathe("Sera_Belt", [(0.238, 0.91), (0.238, 0.97)], segments=16, scale_xy=(1.05, 0.90), thickness=0.014, mat=m["iron"])
    bind_rigid_prop(belt, arm, "DEF-spine.001", pm)
    gog_parts = [
        make_rod("Sera_GogL", (0.048, hd.y - 0.12, hd.z + 0.22), (0.048, hd.y - 0.165, hd.z + 0.22), 0.032, 0.030, 10, m["brass"]),
        make_rod("Sera_GogR", (-0.048, hd.y - 0.12, hd.z + 0.22), (-0.048, hd.y - 0.165, hd.z + 0.22), 0.032, 0.030, 10, m["brass"]),
        make_rod("Sera_LensL", (0.048, hd.y - 0.16, hd.z + 0.22), (0.048, hd.y - 0.174, hd.z + 0.22), 0.022, 0.020, 10, m["amber"]),
        make_rod("Sera_LensR", (-0.048, hd.y - 0.16, hd.z + 0.22), (-0.048, hd.y - 0.174, hd.z + 0.22), 0.022, 0.020, 10, m["amber"]),
    ]
    for p in gog_parts:
        bind_rigid_prop(p, arm, "DEF-head", pm)
    # Forged hammer bound rigidly to DEF-hand.R — angled so flat face strikes dead-center onto anvil at frame 14!
    ham_parts = [
        make_rod("Sera_HShaft", (hr.x, hr.y + 0.05, hr.z - 0.06), (hr.x + 0.04, hr.y - 0.36, hr.z + 0.30), 0.022, 0.025, 8, m["wood"]),
        make_box_at("Sera_HHead", (0.12, 0.14, 0.25), loc=(hr.x + 0.04, hr.y - 0.35, hr.z + 0.29), rot_deg=(-38, 0, 0), bevel=0.02, mat=m["iron"]),
    ]
    for p in ham_parts:
        bind_rigid_prop(p, arm, "DEF-hand.R", pm)
    tong_parts = [
        make_rod("Sera_Tongs", (hl.x, hl.y, hl.z), (hl.x, hl.y - 0.34, hl.z - 0.04), 0.018, 0.014, 6, m["iron"]),
        make_box_at("Sera_HotBar", (0.05, 0.18, 0.035), loc=(hl.x, hl.y - 0.38, hl.z - 0.04), bevel=0.008, mat=m["amber"]),
    ]
    for p in tong_parts:
        bind_rigid_prop(p, arm, "DEF-hand.L", pm)
    finalize_and_export_npc("NPC_SeraSmith", arm, body, [apron, belt] + gog_parts + ham_parts + tong_parts, "smith", include_smith=True)

    # 3. NPC_QuartermasterBram
    arm, body, anc, pm = load_rigged_npc_base(
        surveyor_glb, "Bram", "basket", 3600, 1.00, 1.02,
        garment_tint=(0.94, 0.68, 0.34), sleeve_tint=(0.88, 0.78, 0.56),
    )
    m = make_npc_palette()
    hr, hl, hd, sp = anc["DEF-hand.R"], anc["DEF-hand.L"], anc["DEF-head"], anc["DEF-spine.003"]
    tric = make_lathe("Bram_Brim", [(0.125, hd.z + 0.18), (0.18, hd.z + 0.19), (0.24, hd.z + 0.22)], segments=20, scale_xy=(1.0, 1.12), thickness=0.014, mat=m["leather"], loc=(0, -0.04, 0))
    for v in tric.data.vertices:
        rr = math.hypot(v.co.x, v.co.y)
        if rr > 0.15:
            v.co.z += 0.042 * max(0.0, math.sin(math.atan2(v.co.y, v.co.x) * 3.0 + math.pi * 0.5))
    tric.data.update()
    crown = make_lathe("Bram_Crown", [(0.132, hd.z + 0.17), (0.126, hd.z + 0.26), (0.010, hd.z + 0.31)], segments=18, scale_xy=(0.98, 1.08), thickness=0.012, mat=m["leather"], loc=(0, -0.04, 0), cap_top=True)
    for p in [tric, crown]:
        bind_rigid_prop(p, arm, "DEF-head", pm)
    pack_parts = [
        make_box_at("Bram_Pack", (0.34, 0.18, 0.38), loc=(0, 0.22, sp.z - 0.06), bevel=0.03, mat=m["leather"]),
        make_rod("Bram_Roll", (-0.20, 0.24, sp.z + 0.15), (0.20, 0.24, sp.z + 0.15), 0.065, 0.065, 10, m["ochre"]),
    ]
    for p in pack_parts:
        bind_rigid_prop(p, arm, "DEF-spine.003", pm)
    mid_h = (hr + hl) * 0.5
    ledger_parts = [
        make_box_at("Bram_Ledger", (0.30, 0.22, 0.035), loc=(mid_h.x, mid_h.y - 0.06, mid_h.z + 0.02), rot_deg=(24, 0, 0), bevel=0.008, mat=m["leather"]),
        make_box_at("Bram_Pages", (0.26, 0.19, 0.025), loc=(mid_h.x, mid_h.y - 0.06, mid_h.z + 0.04), rot_deg=(24, 0, 0), bevel=0.004, mat=m["parchment"]),
    ]
    for p in ledger_parts:
        bind_rigid_prop(p, arm, "DEF-spine.002", pm)
    finalize_and_export_npc("NPC_QuartermasterBram", arm, body, [tric, crown] + pack_parts + ledger_parts, "basket")

    # 4. NPC_MarenLead
    arm, body, anc, pm = load_rigged_npc_base(
        surveyor_glb, "Maren", "staff", 3600, 0.99, 0.96,
        garment_tint=(0.42, 0.50, 0.62), sleeve_tint=(0.56, 0.50, 0.44),
    )
    m = make_npc_palette()
    hr, sp = anc["DEF-hand.R"], anc["DEF-spine.003"]
    chest_parts = [
        make_lathe("Maren_Plate", [(0.18, sp.z - 0.16), (0.205, sp.z + 0.06), (0.14, sp.z + 0.17)], segments=16, scale_xy=(1.04, 0.78), thickness=0.018, mat=m["iron"], loc=(0, -0.01, 0)),
        make_lathe("Maren_Gorget", [(0.145, sp.z + 0.15), (0.128, sp.z + 0.19)], segments=16, scale_xy=(1.02, 0.84), thickness=0.014, mat=m["brass"], loc=(0, -0.01, 0)),
    ]
    for p in chest_parts:
        bind_rigid_prop(p, arm, "DEF-spine.003", pm)
    pike_parts = [
        make_rod("Maren_Pike", (hr.x, hr.y, 0.02), (hr.x, hr.y, 2.08), 0.022, 0.022, 8, m["wood"]),
        make_rod("Maren_Tip", (hr.x, hr.y, 2.06), (hr.x, hr.y, 2.38), 0.042, 0.006, 4, m["steel"], flat=True),
    ]
    for p in pike_parts:
        bind_rigid_prop(p, arm, "DEF-hand.R", pm)
    finalize_and_export_npc("NPC_MarenLead", arm, body, chest_parts + pike_parts, "staff")

    # 5. NPC_TownGuard
    arm, body, anc, pm = load_rigged_npc_base(
        delver_glb, "Guard", "guard", 3600, 1.03, 1.03,
        garment_tint=(0.36, 0.40, 0.50), sleeve_tint=(0.52, 0.24, 0.24),
    )
    m = make_npc_palette()
    hr, hl, hd, sp = anc["DEF-hand.R"], anc["DEF-hand.L"], anc["DEF-head"], anc["DEF-spine.003"]
    cuirass = make_lathe("Guard_Cuirass", [(0.19, sp.z - 0.16), (0.22, sp.z + 0.06), (0.145, sp.z + 0.18)], segments=16, scale_xy=(1.05, 0.78), thickness=0.020, mat=m["iron"], loc=(0, -0.01, 0))
    bind_rigid_prop(cuirass, arm, "DEF-spine.003", pm)
    helm = make_lathe("Guard_Helm", [(0.21, hd.z + 0.15), (0.152, hd.z + 0.175), (0.142, hd.z + 0.24), (0.095, hd.z + 0.305), (0.012, hd.z + 0.325)], segments=18, scale_xy=(1.0, 1.08), thickness=0.015, mat=m["steel"], loc=(0, -0.04, 0), cap_top=True)
    bind_rigid_prop(helm, arm, "DEF-head", pm)
    halb_parts = [
        make_rod("Guard_Halb", (hr.x, hr.y, 0.02), (hr.x, hr.y, 2.15), 0.024, 0.024, 8, m["wood"]),
        make_box_at("Guard_Axe", (0.24, 0.03, 0.32), loc=(hr.x - 0.12, hr.y, 2.02), bevel=0.008, mat=m["steel"]),
        make_rod("Guard_Spike", (hr.x, hr.y, 2.15), (hr.x, hr.y, 2.48), 0.036, 0.006, 4, m["steel"], flat=True),
    ]
    for p in halb_parts:
        bind_rigid_prop(p, arm, "DEF-hand.R", pm)
    shld_parts = [
        make_box_at("Guard_Shield", (0.42, 0.055, 0.58), loc=(hl.x + 0.04, hl.y - 0.10, hl.z), rot_deg=(0, 0, -18), bevel=0.02, mat=m["indigo"]),
        make_box_at("Guard_Boss", (0.14, 0.085, 0.14), loc=(hl.x + 0.04, hl.y - 0.12, hl.z + 0.04), rot_deg=(0, 0, -18), bevel=0.02, mat=m["brass"]),
    ]
    for p in shld_parts:
        bind_rigid_prop(p, arm, "DEF-hand.L", pm)
    finalize_and_export_npc("NPC_TownGuard", arm, body, [cuirass, helm] + halb_parts + shld_parts, "guard")

    # 6. NPC_Innkeeper
    arm, body, anc, pm = load_rigged_npc_base(
        delver_glb, "Innkeeper", "tankard", 3500, 0.99, 1.05,
        garment_tint=(0.74, 0.34, 0.28), sleeve_tint=(1.18, 1.12, 1.02),
    )
    m = make_npc_palette()
    hr = anc["DEF-hand.R"]
    apron = make_lathe("Inn_Apron", [(0.26, 0.36), (0.235, 0.96)], segments=16, ang_start=-math.radians(150), ang_end=-math.radians(30), scale_xy=(1.06, 0.92), thickness=0.016, mat=m["linen"], loc=(0, -0.038, 0), pleats=6, pleat_amp=0.03)
    bind_skirt_prop(apron, arm)
    belt = make_lathe("Inn_Belt", [(0.242, 0.92), (0.242, 0.99)], segments=16, scale_xy=(1.06, 0.92), thickness=0.016, mat=m["leather"], loc=(0, -0.01, 0))
    bind_rigid_prop(belt, arm, "DEF-spine.001", pm)
    mug_parts = [
        make_rod("Inn_Mug", (hr.x, hr.y - 0.06, hr.z - 0.04), (hr.x, hr.y - 0.06, hr.z + 0.16), 0.062, 0.056, 10, m["wood"]),
        make_rod("Inn_Hoop", (hr.x, hr.y - 0.06, hr.z + 0.02), (hr.x, hr.y - 0.06, hr.z + 0.05), 0.066, 0.066, 10, m["brass"]),
        make_rod("Inn_Foam", (hr.x, hr.y - 0.06, hr.z + 0.15), (hr.x, hr.y - 0.06, hr.z + 0.20), 0.060, 0.036, 10, m["linen"]),
    ]
    for p in mug_parts:
        bind_rigid_prop(p, arm, "DEF-hand.R", pm)
    finalize_and_export_npc("NPC_Innkeeper", arm, body, [apron, belt] + mug_parts, "tankard")

    # 7. NPC_Herbalist
    arm, body, anc, pm = load_rigged_npc_base(
        surveyor_glb, "Herbalist", "tankard", 3500, 0.95, 0.92,
        garment_tint=(0.46, 0.78, 0.50), sleeve_tint=(0.94, 0.90, 0.78),
    )
    m = make_npc_palette()
    hr, sp = anc["DEF-hand.R"], anc["DEF-spine.003"]
    skirt = make_lathe("Herb_Skirt", [(0.31, 0.08), (0.26, 0.52), (0.20, 0.92)], segments=26, scale_xy=(1.02, 0.88), thickness=0.016, mat=m["sage"], pleats=9, pleat_amp=0.05)
    bind_skirt_prop(skirt, arm)
    sash = make_lathe("Herb_Sash", [(0.215, 0.88), (0.215, 0.96)], segments=16, scale_xy=(1.03, 0.88), thickness=0.016, mat=m["ochre"])
    bind_rigid_prop(sash, arm, "DEF-spine.001", pm)
    shawl = make_lathe("Herb_Shawl", [(0.24, sp.z - 0.04), (0.25, sp.z + 0.08), (0.14, sp.z + 0.17)], segments=22, scale_xy=(1.04, 0.84), thickness=0.015, mat=m["ochre"], pleats=7, pleat_amp=0.03)
    bind_rigid_prop(shawl, arm, "DEF-spine.003", pm)
    flask_parts = [
        make_rod("Herb_Flask", (hr.x, hr.y - 0.06, hr.z - 0.04), (hr.x, hr.y - 0.06, hr.z + 0.14), 0.072, 0.022, 12, m["cyan"]),
        make_rod("Herb_Cork", (hr.x, hr.y - 0.06, hr.z + 0.13), (hr.x, hr.y - 0.06, hr.z + 0.19), 0.026, 0.024, 8, m["brass"]),
    ]
    for p in flask_parts:
        bind_rigid_prop(p, arm, "DEF-hand.R", pm)
    finalize_and_export_npc("NPC_Herbalist", arm, body, [skirt, sash, shawl] + flask_parts, "tankard")

    # 8. NPC_Scholar
    arm, body, anc, pm = load_rigged_npc_base(
        surveyor_glb, "Scholar", "basket", 3500, 0.98, 0.95,
        garment_tint=(0.42, 0.52, 0.72), sleeve_tint=(0.86, 0.84, 0.80),
    )
    m = make_npc_palette()
    hr, hl = anc["DEF-hand.R"], anc["DEF-hand.L"]
    mid_h = (hr + hl) * 0.5
    skirt_parts = [
        make_lathe("Sch_Robe", [(0.31, 0.06), (0.26, 0.50), (0.20, 0.92)], segments=26, scale_xy=(1.02, 0.86), thickness=0.016, mat=m["indigo"], pleats=9, pleat_amp=0.05),
        make_lathe("Sch_Hem", [(0.32, 0.06), (0.312, 0.11)], segments=26, scale_xy=(1.02, 0.86), thickness=0.012, mat=m["brass"], pleats=9, pleat_amp=0.05),
    ]
    for p in skirt_parts:
        bind_skirt_prop(p, arm)
    sash = make_lathe("Sch_Sash", [(0.215, 0.88), (0.215, 0.96)], segments=16, scale_xy=(1.03, 0.86), thickness=0.015, mat=m["leather"])
    bind_rigid_prop(sash, arm, "DEF-spine.001", pm)
    book_parts = [
        make_box_at("Sch_Book", (0.32, 0.24, 0.036), loc=(mid_h.x, mid_h.y - 0.06, mid_h.z + 0.02), rot_deg=(28, 0, 0), bevel=0.008, mat=m["burgundy"]),
        make_box_at("Sch_Pages", (0.28, 0.20, 0.026), loc=(mid_h.x, mid_h.y - 0.06, mid_h.z + 0.042), rot_deg=(28, 0, 0), bevel=0.004, mat=m["parchment"]),
    ]
    for p in book_parts:
        bind_rigid_prop(p, arm, "DEF-spine.002", pm)
    finalize_and_export_npc("NPC_Scholar", arm, body, skirt_parts + [sash] + book_parts, "basket")

    # 9. NPC_Miner (includes Smith work animation too for supply depot hammering!)
    arm, body, anc, pm = load_rigged_npc_base(
        delver_glb, "Miner", "staff", 3500, 0.98, 1.01,
        garment_tint=(0.68, 0.58, 0.44), sleeve_tint=(0.76, 0.66, 0.52),
    )
    m = make_npc_palette()
    hr, hd = anc["DEF-hand.R"], anc["DEF-head"]
    helm_parts = [
        make_lathe("Min_Helm", [(0.195, hd.z + 0.14), (0.148, hd.z + 0.16), (0.138, hd.z + 0.23), (0.088, hd.z + 0.29), (0.012, hd.z + 0.31)], segments=18, scale_xy=(0.98, 1.08), thickness=0.014, mat=m["iron"], loc=(0, -0.04, 0), cap_top=True),
        make_rod("Min_Lamp", (0, hd.y - 0.14, hd.z + 0.21), (0, hd.y - 0.20, hd.z + 0.21), 0.040, 0.036, 10, m["brass"]),
        make_rod("Min_Glow", (0, hd.y - 0.19, hd.z + 0.21), (0, hd.y - 0.215, hd.z + 0.21), 0.030, 0.026, 10, m["amber"]),
    ]
    for p in helm_parts:
        bind_rigid_prop(p, arm, "DEF-head", pm)
    pick_parts = [
        make_rod("Min_PickS", (hr.x, hr.y, 0.04), (hr.x, hr.y, 1.68), 0.024, 0.026, 8, m["wood"]),
        make_curved_tube("Min_PickH", [(hr.x - 0.26, hr.y, 1.56), (hr.x, hr.y, 1.66), (hr.x + 0.28, hr.y, 1.54)], [0.010, 0.042, 0.010], 6, m["iron"]),
    ]
    for p in pick_parts:
        bind_rigid_prop(p, arm, "DEF-hand.R", pm)
    finalize_and_export_npc("NPC_Miner", arm, body, helm_parts + pick_parts, "staff", include_smith=True)

    # 10. NPC_Townswoman
    arm, body, anc, pm = load_rigged_npc_base(
        surveyor_glb, "Townswoman", "basket", 3500, 0.94, 0.92,
        garment_tint=(0.98, 0.68, 0.34), sleeve_tint=(1.12, 1.02, 0.86),
    )
    m = make_npc_palette()
    hr, hl, hd = anc["DEF-hand.R"], anc["DEF-hand.L"], anc["DEF-head"]
    mid_h = (hr + hl) * 0.5
    skirt_parts = [
        make_lathe("TW_Dress", [(0.33, 0.06), (0.27, 0.50), (0.20, 0.92)], segments=26, scale_xy=(1.04, 0.90), thickness=0.016, mat=m["saffron"], pleats=9, pleat_amp=0.05),
        make_lathe("TW_Apron", [(0.358, 0.16), (0.296, 0.54), (0.224, 0.92)], segments=26, ang_start=-math.radians(145), ang_end=-math.radians(35), scale_xy=(1.05, 0.92), thickness=0.014, mat=m["linen"], pleats=9, pleat_amp=0.05),
    ]
    for p in skirt_parts:
        bind_skirt_prop(p, arm)
    scarf = make_lathe("TW_Scarf", [(0.145, hd.z + 0.06), (0.148, hd.z + 0.20), (0.115, hd.z + 0.30), (0.012, hd.z + 0.32)], segments=16, ang_start=-math.radians(35), ang_end=math.radians(215), scale_xy=(1.0, 1.12), thickness=0.014, mat=m["burgundy"], loc=(0, -0.02, 0))
    bind_rigid_prop(scarf, arm, "DEF-head", pm)
    bsk_parts = [
        make_lathe("TW_Basket", [(0.14, -0.14), (0.21, 0.08)], segments=14, thickness=0.016, mat=m["wicker"], loc=(mid_h.x, mid_h.y - 0.10, mid_h.z + 0.02), cap_bottom=True),
        make_box_at("TW_Apple1", (0.10, 0.10, 0.09), loc=(mid_h.x - 0.06, mid_h.y - 0.12, mid_h.z + 0.08), bevel=0.03, mat=m["red"]),
        make_box_at("TW_Apple2", (0.10, 0.10, 0.09), loc=(mid_h.x + 0.06, mid_h.y - 0.10, mid_h.z + 0.09), bevel=0.03, mat=m["red"]),
        make_box_at("TW_Greens", (0.14, 0.12, 0.09), loc=(mid_h.x, mid_h.y - 0.05, mid_h.z + 0.09), bevel=0.03, mat=m["green"]),
    ]
    for p in bsk_parts:
        bind_rigid_prop(p, arm, "DEF-spine.002", pm)
    finalize_and_export_npc("NPC_Townswoman", arm, body, skirt_parts + [scarf] + bsk_parts, "basket")

    # 11. NPC_Townsman
    arm, body, anc, pm = load_rigged_npc_base(
        surveyor_glb, "Townsman", "idle", 3500, 0.99, 0.98,
        garment_tint=(0.64, 0.56, 0.46), sleeve_tint=(1.06, 0.98, 0.86),
    )
    m = make_npc_palette()
    hd = anc["DEF-head"]
    cap = make_lathe("TM_Cap", [(0.148, hd.z + 0.19), (0.162, hd.z + 0.24), (0.110, hd.z + 0.295), (0.012, hd.z + 0.305)], segments=16, scale_xy=(1.0, 1.14), thickness=0.014, mat=m["ochre"], loc=(0, -0.05, 0), cap_top=True)
    bind_rigid_prop(cap, arm, "DEF-head", pm)
    satchel = make_box_at("TM_Satchel", (0.14, 0.24, 0.24), loc=(-0.24, 0.04, 0.88), bevel=0.03, mat=m["leather"])
    bind_rigid_prop(satchel, arm, "DEF-hips", pm)
    finalize_and_export_npc("NPC_Townsman", arm, body, [cap, satchel], "idle")


def build_landmarks_kit():
    """Exports the 5 village landmark props to game/assets/models/npc_kit.glb."""
    reset_scene()
    m = make_npc_palette()

    # 12A. GuildBannerPost
    bm_b = bmesh.new()
    b_rows, b_cols = 10, 6
    b_verts = []
    for r in range(b_rows + 1):
        v = r / float(b_rows)
        z = 3.20 - v * 2.05
        half_w = 0.54 * (1.0 - 0.10 * v)
        row = []
        for c in range(b_cols + 1):
            u = (c / float(b_cols)) * 2.0 - 1.0
            x = u * half_w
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
    cloth_obj.data.materials.append(m["indigo"])
    for p in cloth_obj.data.polygons:
        p.use_smooth = True

    parts = [
        make_box_at("GB_Plinth1", (0.78, 0.78, 0.36), loc=(0, 0, 0.18), bevel=0.04, mat=m["stone"]),
        make_box_at("GB_Plinth2", (0.56, 0.56, 0.42), loc=(0, 0, 0.54), bevel=0.04, mat=m["stone"]),
        make_rod("GB_Pole", (0, 0, 0.65), (0, 0, 3.68), 0.068, 0.052, 10, m["wood"]),
        make_rod("GB_Collar", (0, 0, 3.22), (0, 0, 3.36), 0.085, 0.075, 10, m["brass"]),
        make_rod("GB_Cross", (-0.68, -0.04, 3.24), (0.68, -0.04, 3.24), 0.036, 0.036, 8, m["iron"]),
        make_rod("GB_EndL", (-0.68, -0.04, 3.24), (-0.78, -0.04, 3.24), 0.052, 0.012, 8, m["brass"]),
        make_rod("GB_EndR", (0.68, -0.04, 3.24), (0.78, -0.04, 3.24), 0.052, 0.012, 8, m["brass"]),
        make_rod("GB_Finial", (0, 0, 3.66), (0, 0, 4.02), 0.075, 0.012, 6, m["cyan"], flat=True),
        cloth_obj,
        make_curved_tube("GB_Crest", [(0.24 * math.cos(a), -0.14, 2.38 + 0.24 * math.sin(a)) for a in [i * math.tau / 14.0 for i in range(15)]], [0.022] * 15, 6, m["brass"]),
        make_rod("GB_CrestGem", (0, -0.13, 2.28), (0, -0.13, 2.48), 0.055, 0.012, 6, m["cyan"], flat=True),
    ]
    g = join_objects("GuildBannerPost", parts)
    g.location = Vector((0.0, 0.0, 0.0))

    # 12B. VillageSignpost
    parts = [
        make_box_at("VS_Base", (0.58, 0.58, 0.42), loc=(0, 0, 0.21), bevel=0.04, mat=m["stone"]),
        make_rod("VS_Post", (0, 0, 0.35), (0, 0, 2.95), 0.11, 0.092, 8, m["wood"]),
        make_box_at("VS_Cap", (0.28, 0.28, 0.12), loc=(0, 0, 2.98), bevel=0.02, mat=m["iron"]),
        make_box_at("VS_Sign1", (1.28, 0.08, 0.30), loc=(0.45, 0.0, 2.48), rot_deg=(0, 0, 12), bevel=0.015, mat=m["wood"]),
        make_box_at("VS_Strap1", (0.14, 0.10, 0.32), loc=(0.05, 0.0, 2.48), rot_deg=(0, 0, 12), bevel=0.01, mat=m["iron"]),
        make_box_at("VS_Sign2", (1.22, 0.08, 0.28), loc=(-0.42, 0.0, 2.08), rot_deg=(0, 0, -24), bevel=0.015, mat=m["wood"]),
        make_box_at("VS_Strap2", (0.14, 0.10, 0.30), loc=(-0.04, 0.0, 2.08), rot_deg=(0, 0, -24), bevel=0.01, mat=m["iron"]),
        make_box_at("VS_Sign3", (1.05, 0.08, 0.26), loc=(0.0, -0.38, 1.72), rot_deg=(0, 0, 86), bevel=0.015, mat=m["wood"]),
        make_curved_tube("VS_Arm", [(0.08, 0, 2.72), (0.42, 0, 2.86), (0.68, 0, 2.76)], [0.028, 0.024, 0.020], 6, m["iron"]),
        make_rod("VS_Chain", (0.68, 0, 2.52), (0.68, 0, 2.76), 0.014, 0.014, 6, m["iron"]),
        make_rod("VS_LanCap", (0.68, 0, 2.42), (0.68, 0, 2.56), 0.17, 0.04, 6, m["iron"], flat=True),
        make_rod("VS_LanGlow", (0.68, 0, 2.12), (0.68, 0, 2.42), 0.11, 0.13, 6, m["amber"], flat=True),
        make_rod("VS_LanBot", (0.68, 0, 2.04), (0.68, 0, 2.14), 0.05, 0.13, 6, m["iron"], flat=True),
    ]
    g = join_objects("VillageSignpost", parts)
    g.location = Vector((0.0, 0.0, 0.0))

    # 12C. TimberFenceSpan
    parts = [
        make_box_at("TF_StL", (0.34, 0.34, 0.28), loc=(-1.6, 0, 0.14), bevel=0.03, mat=m["stone"]),
        make_box_at("TF_StM", (0.34, 0.34, 0.28), loc=(0.0, 0, 0.14), bevel=0.03, mat=m["stone"]),
        make_box_at("TF_StR", (0.34, 0.34, 0.28), loc=(1.6, 0, 0.14), bevel=0.03, mat=m["stone"]),
        make_box_at("TF_PL", (0.18, 0.18, 1.18), loc=(-1.6, 0, 0.62), bevel=0.02, mat=m["wood"]),
        make_box_at("TF_PM", (0.18, 0.18, 1.18), loc=(0.0, 0, 0.62), bevel=0.02, mat=m["wood"]),
        make_box_at("TF_PR", (0.18, 0.18, 1.18), loc=(1.6, 0, 0.62), bevel=0.02, mat=m["wood"]),
        make_box_at("TF_TopR", (3.55, 0.14, 0.12), loc=(0, 0, 1.04), bevel=0.02, mat=m["wood"]),
        make_box_at("TF_MidR", (3.45, 0.10, 0.10), loc=(0, 0, 0.58), bevel=0.02, mat=m["wood"]),
        make_box_at("TF_Diag1", (1.65, 0.08, 0.09), loc=(-0.8, 0, 0.80), rot_deg=(0, 16, 0), bevel=0.015, mat=m["wood"]),
        make_box_at("TF_Diag2", (1.65, 0.08, 0.09), loc=(0.8, 0, 0.80), rot_deg=(0, -16, 0), bevel=0.015, mat=m["wood"]),
    ]
    g = join_objects("TimberFenceSpan", parts)
    g.location = Vector((0.0, 0.0, 0.0))

    # 12D. WayShrineAlcove
    parts = [
        make_box_at("WS_Base", (1.95, 1.45, 0.42), loc=(0, 0, 0.21), bevel=0.05, mat=m["stone"]),
        make_box_at("WS_Back", (1.55, 0.42, 2.25), loc=(0, 0.36, 1.50), bevel=0.04, mat=m["stone"]),
        make_rod("WS_ColL", (-0.64, -0.35, 0.40), (-0.64, -0.35, 2.52), 0.14, 0.12, 10, m["stone"]),
        make_rod("WS_ColR", (0.64, -0.35, 0.40), (0.64, -0.35, 2.52), 0.14, 0.12, 10, m["stone"]),
        make_box_at("WS_Roof", (2.15, 1.65, 0.34), loc=(0, 0, 2.68), bevel=0.05, mat=m["stone"]),
        make_box_at("WS_Altar", (0.75, 0.52, 0.65), loc=(0, -0.04, 0.74), bevel=0.03, mat=m["stone"]),
        make_rod("WS_Gem", (0, -0.06, 1.06), (0, -0.06, 1.72), 0.14, 0.02, 6, m["amber"], flat=True),
    ]
    g = join_objects("WayShrineAlcove", parts)
    g.location = Vector((0.0, 0.0, 0.0))

    # 12E. RuinedWatchtower
    parts = [
        make_lathe("RW_Body", [(2.35, 0.0), (2.10, 1.8), (1.92, 6.8), (2.15, 7.2)], segments=16, thickness=0.32, mat=m["stone"]),
        make_box_at("RW_Door", (1.2, 0.35, 2.1), loc=(0, -2.05, 1.05), bevel=0.03, mat=m["wood"]),
    ]
    for bi in range(8):
        ang = bi * math.tau / 8.0
        parts.append(make_box_at(f"RW_Merl{bi}", (0.72, 0.48, 0.85), loc=(math.cos(ang) * 1.95, math.sin(ang) * 1.95, 7.6), rot_deg=(0, 0, math.degrees(ang) + 90), bevel=0.03, mat=m["stone"]))
    g = join_objects("RuinedWatchtower", parts)
    g.location = Vector((0.0, 0.0, 0.0))

    out_path = os.path.join(MODELS_DIR, "npc_kit.glb")
    export_glb(out_path)


def build_npc_kit() -> None:
    build_all_rigged_npcs()
    build_landmarks_kit()


if __name__ == "__main__":
    build_npc_kit()
