#!/usr/bin/env python3
"""
Retargets our sculpted Hunyuan3D-2.1 characters onto the CC0 Quaternius
Universal Animation Library (AnimationLibrary_Godot_Standard.gltf — 53-bone
Rigify humanoid skeleton with 46 professional mocap animations).

Pipeline:
  1. Loads AnimationLibrary_Godot_Standard.gltf keeping BOTH Rig + template Mannequin
     (which already carries clean hand-painted 53-bone skin weights!) and prunes/renames
     its NLA mocap clips to Pale Strata animation names while strictly preserving
     QUATERNION rotation_mode on every pose bone.
  2. Imports, welds, decimates, normalizes, and PBR-projects our Hunyuan3D sculpt.
  3. Measures the sculpt's exact A-pose arm droop & slight forward angle, poses Rig
     (via quaternions!) into that matching A-pose, and bakes an A-posed copy of
     Mannequin scaled to the sculpt's height.
  4. Transfers skin weights from Mannequin_APose onto our sculpt via Blender's
     DATA_TRANSFER (VGROUP_WEIGHTS / POLYINTERP_NEAREST), collapses fine finger
     sub-bones into DEF-hand.L/R so solid gauntlets/claws never pinch, protects
     Delver's back cloak from thigh/arm sticking, and runs 3 passes of topological
     Laplacian smoothing.
  5. Applies the exact inverse quaternion lift to bring our sculpted mesh cleanly
     into Rig's T-pose rest pose, resets Rig to identity quaternions, removes the
     template Mannequin, and binds the final Armature modifier.
  6. Sockets the sculpted Monolith Pick-Hammer directly in DEF-hand.R's local sword
     grip frame and the glowing 3D Hip Lantern onto DEF-hips (for Delver), then
     exports a clean mobile-ready .glb with full animated mocap tracks.

Usage:
    blender --background --python tools/blender_3d/retarget_mocap_glb.py -- \
        --input docs/models_raw/delver_raw.glb \
        --ref-image docs/concept/3d_refs/delver_apose.jpg \
        --output game/assets/models/delver.glb \
        --preset delver \
        --weapon-glb docs/models_raw/pickhammer_raw.glb \
        --weapon-ref docs/concept/3d_refs/monolith_pickhammer.jpg
"""

import argparse
import math
import os
import sys
import bpy
from mathutils import Vector, Matrix, Quaternion

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
ROOT_DIR = os.path.dirname(os.path.dirname(SCRIPT_DIR))
sys.path.insert(0, SCRIPT_DIR)

from common import (
    reset_scene,
    export_glb,
    make_lofted_profile,
    make_rock_shard,
    make_tapered_limb,
    make_sphere,
    load_pbr_material,
    bind_mesh_to_bone,
)
from rig_and_animate_glb import (
    import_and_join_meshes,
    normalize_mesh,
    decimate_for_mobile,
    project_front_back_uv_and_material,
)

ANIM_LIB_PATH = os.path.join(ROOT_DIR, "tools", "anim_library", "AnimationLibrary_Godot_Standard.gltf")

DELVER_ANIM_MAP = {
    "Sword_Idle": "Idle",
    "Jog_Fwd_Loop": "Run",
    "Sword_Attack": "AttackCleave",
    "Spell_Simple_Shoot": "CastSlam",
    "Hit_Chest": "Hit",
    "Death01": "Death",
}

HUSK_ANIM_MAP = {
    "Idle_Loop": "Idle",
    "Walk_Loop": "Walk",
    "Punch_Cross": "Attack",
    "Hit_Head": "Hit",
    "Death01": "Death",
}

SPITTER_ANIM_MAP = {
    "Crouch_Idle_Loop": "Idle",
    "Crouch_Fwd_Loop": "Walk",
    "Spell_Simple_Shoot": "Attack",
    "Hit_Head": "Hit",
    "Death01": "Death",
}

STALKER_ANIM_MAP = {
    "Crouch_Idle_Loop": "Idle",
    "Sprint_Loop": "Run",
    "Punch_Cross": "Attack",
    "Hit_Chest": "Hit",
    "Death01": "Death",
}

ACOLYTE_ANIM_MAP = {
    "Idle_Loop": "Idle",
    "Walk_Loop": "Walk",
    "Spell_Simple_Shoot": "Attack",
    "Hit_Chest": "Hit",
    "Death01": "Death",
}

ARBALEST_ANIM_MAP = {
    "Idle_Loop": "Idle",
    "Jog_Fwd_Loop": "Walk",
    "Spell_Simple_Shoot": "Attack",
    "Hit_Head": "Hit",
    "Death01": "Death",
}


def parse_args():
    argv = sys.argv
    args = argv[argv.index("--") + 1 :] if "--" in argv else []
    p = argparse.ArgumentParser()
    p.add_argument("--input", required=True)
    p.add_argument("--ref-image", required=True)
    p.add_argument("--output", required=True)
    p.add_argument("--preset", choices=["delver", "surveyor", "resonant", "husk", "spitter", "stalker", "guardian", "dredger", "acolyte", "colossus", "arbalest"], required=True)
    p.add_argument("--height", type=float, default=1.86)
    p.add_argument("--target-tris", type=int, default=14000)
    p.add_argument("--weapon-glb", default="")
    p.add_argument("--weapon-ref", default="")
    p.add_argument("--strip-pedestal", type=float, default=0.0)
    p.add_argument("--strip-ceiling", type=float, default=0.0)
    p.add_argument("--strip-backdrop", type=float, default=0.0)
    return p.parse_args(args)


def load_base_rig_and_prune_anims(anim_map: dict):
    bpy.ops.import_scene.gltf(filepath=ANIM_LIB_PATH)
    arm = bpy.data.objects.get("Rig")
    mannequin = bpy.data.objects.get("Mannequin")
    if arm is None or mannequin is None:
        raise RuntimeError("Rig or Mannequin not found in AnimationLibrary_Godot_Standard.gltf")

    # Remove helper objects (like Icosphere) while keeping Rig and Mannequin
    for obj in list(bpy.context.scene.objects):
        if obj not in (arm, mannequin):
            bpy.data.objects.remove(obj, do_unlink=True)

    if not arm.animation_data:
        raise RuntimeError("Rig has no animation_data after importing AnimationLibrary_Godot_Standard.gltf")
    arm.animation_data.action = None

    # Keep the original NLA tracks & Blender 5 action_slots intact (just prune & rename!)
    kept_actions = {}
    for tr in list(arm.animation_data.nla_tracks):
        src_name = tr.name
        if src_name not in anim_map and tr.strips:
            src_name = tr.strips[0].action.name if tr.strips[0].action else src_name
        if src_name in anim_map:
            dst_name = anim_map[src_name]
            tr.name = dst_name
            for st in tr.strips:
                st.name = dst_name
                if st.action:
                    st.action.name = dst_name
                    kept_actions[dst_name] = st.action
        else:
            arm.animation_data.nla_tracks.remove(tr)

    # Purge unused actions so GLB stays super lean
    for act in list(bpy.data.actions):
        if act not in kept_actions.values():
            bpy.data.actions.remove(act)

    # CRITICAL: Preserve QUATERNION rotation_mode so every imported quaternion F-curve evaluates!
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"

    print(f"Kept intact Rig NLA mocap clips: {list(kept_actions.keys())}")
    return arm, mannequin


def reset_rig_pose_quat(arm: bpy.types.Object) -> None:
    """Resets every pose bone to identity using QUATERNION mode (never switching to XYZ!)."""
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = Quaternion((1.0, 0.0, 0.0, 0.0))
        pb.location = Vector((0.0, 0.0, 0.0))
        pb.scale = Vector((1.0, 1.0, 1.0))
    bpy.context.view_layer.update()


def compute_arm_local_quats(arm: bpy.types.Object, deg_down: float, deg_fwd: float) -> dict:
    """
    Computes exact local-bone rotation_quaternions for DEF-upper_arm.L and .R
    that rotate each arm downward by deg_down (world -Z) and slightly forward by deg_fwd (world -Y).
    """
    reset_rig_pose_quat(arm)
    quats = {}
    for bname, sign_x in (("DEF-upper_arm.L", 1.0), ("DEF-upper_arm.R", -1.0)):
        b = arm.data.bones[bname]
        # Rest bone direction in world space (points along +X for L, -X for R)
        rest_world = (arm.matrix_world.to_3x3() @ (b.tail_local - b.head_local)).normalized()
        rad_d = math.radians(deg_down)
        rad_f = math.radians(deg_fwd)
        # Desired world direction: angled down by deg_down, tilted forward (-Y) by deg_fwd
        target_world = Vector((
            sign_x * math.cos(rad_d) * math.cos(rad_f),
            -math.sin(rad_f) * math.cos(rad_d * 0.35),
            -math.sin(rad_d),
        )).normalized()
        # Shortest-arc world rotation, conjugated into bone-local space
        q_world = rest_world.rotation_difference(target_world)
        rot_bone_world = (arm.matrix_world @ b.matrix_local).to_quaternion()
        q_local = rot_bone_world.inverted() @ q_world @ rot_bone_world
        quats[bname] = q_local
    return quats


def apply_arm_quats(arm: bpy.types.Object, quats: dict, invert: bool = False) -> None:
    reset_rig_pose_quat(arm)
    for bname, q in quats.items():
        pb = arm.pose.bones[bname]
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = q.inverted() if invert else q.copy()
    bpy.context.view_layer.update()


def skin_mesh_via_mannequin(
    mesh_obj: bpy.types.Object,
    arm: bpy.types.Object,
    mannequin: bpy.types.Object,
    target_height: float,
    is_husk: bool,
) -> None:
    """
    1. Measures exact arm droop & forward angle of our Hunyuan3D A-pose sculpt
    2. Poses Rig + baked Mannequin copy into that exact matching A-pose
    3. Transfers clean 53-bone skin weights via Blender DATA_TRANSFER (POLYINTERP_NEAREST)
    4. Collapses sub-finger groups into DEF-hand.L/R, pins Delver's back cloak to
       DEF-hips/spine.001, and applies 3 passes of topological Laplacian smoothing
    5. Applies the exact inverse quaternion lift to bring our sculpt into Rig's T-pose
       rest pose, resets Rig to clean identity quaternions, and binds final Armature!
    """
    orig_mutes = [tr.mute for tr in arm.animation_data.nla_tracks]
    for tr in arm.animation_data.nla_tracks:
        tr.mute = True
    arm.animation_data.action = None
    reset_rig_pose_quat(arm)

    # Measure sculpt arm angle from Rig shoulder head to outermost +X hand tip
    sh_l_rest = arm.matrix_world @ arm.pose.bones["DEF-upper_arm.L"].head
    world_pts = [mesh_obj.matrix_world @ v.co for v in mesh_obj.data.vertices]
    hand_tip_l = max(world_pts, key=lambda p: p.x)
    dx = max(0.05, hand_tip_l.x - sh_l_rest.x)
    dz = max(0.0, sh_l_rest.z - hand_tip_l.z)
    dy_fwd = max(0.0, sh_l_rest.y - hand_tip_l.y)
    deg_down = max(25.0, min(60.0, math.degrees(math.atan2(dz, dx))))
    deg_fwd = max(0.0, min(22.0, math.degrees(math.atan2(dy_fwd, math.hypot(dx, dz)))))
    print(f"Measured sculpt A-pose: down={deg_down:.1f} deg, fwd={deg_fwd:.1f} deg (tip_L={tuple(round(c,3) for c in hand_tip_l)})")

    arm_quats = compute_arm_local_quats(arm, deg_down, deg_fwd)
    apply_arm_quats(arm, arm_quats, invert=False)

    # Bake a temporary A-posed copy of Mannequin (retaining all 53 vertex groups!)
    man_copy = mannequin.copy()
    man_copy.data = mannequin.data.copy()
    man_copy.name = "Mannequin_APose"
    bpy.context.collection.objects.link(man_copy)

    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = man_copy
    man_copy.select_set(True)
    for mod in list(man_copy.modifiers):
        if mod.type == "ARMATURE":
            bpy.ops.object.modifier_apply(modifier=mod.name)
    man_copy.parent = None
    man_copy.matrix_world = Matrix.Identity(4)

    # Match Mannequin_APose height cleanly to our sculpt height (so knees/hips/shoulders align)
    m_pts = [v.co for v in man_copy.data.vertices]
    m_h = max(p.z for p in m_pts) - min(p.z for p in m_pts)
    z_scale = target_height / max(0.5, m_h)
    if abs(z_scale - 1.0) > 0.005:
        for v in man_copy.data.vertices:
            v.co.z *= z_scale
        man_copy.data.update()

    # Transfer weights from Mannequin_APose -> sculpted mesh via DATA_TRANSFER!
    mesh_obj.vertex_groups.clear()
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = mesh_obj
    mesh_obj.select_set(True)

    dt = mesh_obj.modifiers.new(name="TransferWeights", type="DATA_TRANSFER")
    dt.object = man_copy
    dt.use_vert_data = True
    dt.data_types_verts = {"VGROUP_WEIGHTS"}
    dt.vert_mapping = "POLYINTERP_NEAREST"
    dt.mix_mode = "REPLACE"
    bpy.ops.object.datalayout_transfer(modifier=dt.name)
    bpy.ops.object.modifier_apply(modifier=dt.name)
    mesh_obj.select_set(False)

    # Extract transferred weights into a Python dict for clean post-processing
    vg_names = [vg.name for vg in mesh_obj.vertex_groups]
    n_verts = len(mesh_obj.data.vertices)
    raw_weights = [{} for _ in range(n_verts)]
    for i, v in enumerate(mesh_obj.data.vertices):
        wmap = {}
        for g in v.groups:
            if g.weight <= 1e-4:
                continue
            bn = vg_names[g.group]
            # Collapse finger/thumb/palm sub-bones into DEF-hand.L/R so solid gauntlets/claws stay rigid!
            if bn.startswith(("DEF-f_", "DEF-thumb", "DEF-palm")):
                bn = "DEF-hand.L" if bn.endswith(".L") else "DEF-hand.R"
            wmap[bn] = wmap.get(bn, 0.0) + g.weight
        if not wmap:
            wmap = {"DEF-hips": 1.0}
        tot = sum(wmap.values())
        raw_weights[i] = {bn: w / tot for bn, w in wmap.items()}

    # Protect Delver's tattered back cloak so it drapes naturally off hips/spine instead of sticking to calves or armpits!
    if not is_husk:
        hips_z = (arm.matrix_world @ arm.data.bones["DEF-hips"].head_local).z
        for i, p in enumerate(world_pts):
            # Back cloak region: behind back/shoulder-blades/thighs (+Y > 0.095), below collar, inside arm span
            if p.y > 0.095 and 0.20 < p.z < 1.38 and abs(p.x) < 0.44:
                blend = min(1.0, (p.y - 0.095) / 0.055)
                if p.z < hips_z + 0.15:
                    t_up = max(0.0, min(1.0, (p.z - (hips_z - 0.25)) / 0.40))
                    cloak_w = {"DEF-hips": 1.0 - t_up * 0.60, "DEF-spine.001": t_up * 0.60}
                else:
                    t_up = max(0.0, min(1.0, (p.z - (hips_z + 0.15)) / 0.30))
                    cloak_w = {"DEF-spine.001": 1.0 - t_up * 0.65, "DEF-spine.002": t_up * 0.65}
                merged = {}
                for bn, w in raw_weights[i].items():
                    merged[bn] = merged.get(bn, 0.0) + w * (1.0 - blend)
                for bn, w in cloak_w.items():
                    merged[bn] = merged.get(bn, 0.0) + w * blend
                tot = sum(merged.values()) or 1.0
                raw_weights[i] = {bn: w / tot for bn, w in merged.items()}

    # 3 gentle passes of topological Laplacian smoothing across mesh edges for silky joint bends
    adj = [[] for _ in range(n_verts)]
    for e in mesh_obj.data.edges:
        a, b = e.vertices[0], e.vertices[1]
        adj[a].append(b)
        adj[b].append(a)

    for _ in range(3):
        nxt = []
        for i in range(n_verts):
            nbrs = adj[i]
            if not nbrs:
                nxt.append(raw_weights[i])
                continue
            acc = {}
            for bn, w in raw_weights[i].items():
                acc[bn] = acc.get(bn, 0.0) + w * 0.62
            step = 0.38 / float(len(nbrs))
            for nb in nbrs:
                for bn, w in raw_weights[nb].items():
                    acc[bn] = acc.get(bn, 0.0) + w * step
            top4 = sorted(acc.items(), key=lambda kv: kv[1], reverse=True)[:4]
            s = sum(w for _, w in top4) or 1.0
            nxt.append({bn: w / s for bn, w in top4})
        raw_weights = nxt

    # Write finalized clean vertex groups back to mesh_obj
    mesh_obj.vertex_groups.clear()
    used_bones = sorted({bn for wm in raw_weights for bn in wm.keys()})
    vgs = {bn: mesh_obj.vertex_groups.new(name=bn) for bn in used_bones}
    for i, wmap in enumerate(raw_weights):
        for bn, w in wmap.items():
            if w > 0.005:
                vgs[bn].add([i], w, "REPLACE")

    # Lift sculpted A-pose arms smoothly into Rig's exact T-pose rest pose via inverse quaternion!
    apply_arm_quats(arm, arm_quats, invert=True)
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = mesh_obj
    mesh_obj.select_set(True)
    lift_mod = mesh_obj.modifiers.new(name="ArmatureLift", type="ARMATURE")
    lift_mod.object = arm
    bpy.ops.object.modifier_apply(modifier=lift_mod.name)
    mesh_obj.select_set(False)

    # Remove template Mannequin & temporary copy
    bpy.data.objects.remove(man_copy, do_unlink=True)
    bpy.data.objects.remove(mannequin, do_unlink=True)

    # Reset Rig to clean identity T-pose (strictly QUATERNION!) and bind final Armature modifier
    reset_rig_pose_quat(arm)
    final_mod = mesh_obj.modifiers.new(name="Armature", type="ARMATURE")
    final_mod.object = arm
    mesh_obj.parent = arm

    # Restore NLA tracks (unmuted so exporter writes every track cleanly)
    for tr, _orig in zip(arm.animation_data.nla_tracks, orig_mutes):
        tr.mute = False


def attach_delver_props(arm: bpy.types.Object, weapon_glb: str, weapon_ref: str) -> None:
    # 1. Glowing 3D Hip Lantern bound to DEF-hips (left hip, +X in Rig space)
    hips_b = arm.data.bones["DEF-hips"]
    lx, ly, lz = 0.27, 0.05, hips_b.head_local.z - 0.14
    tex_dir = os.path.join(ROOT_DIR, "game", "assets", "textures")
    mat_iron = load_pbr_material("LanternIron", tex_dir, base_color=(0.18, 0.16, 0.14, 1.0), metallic=0.8, roughness=0.45)
    mat_glow = load_pbr_material("LanternGlow", tex_dir, base_color=(1.0, 0.80, 0.36, 1.0), emission_color=(1.0, 0.65, 0.18, 1.0), emission_strength=6.5)

    for obj in [
        make_lofted_profile("HipLanternCore", [(lz - 0.055, 0.042, 0.042), (lz + 0.015, 0.062, 0.062), (lz + 0.085, 0.052, 0.052)], segments=10, mat=mat_glow),
        make_lofted_profile("HipLanternCap", [(lz + 0.085, 0.085, 0.085), (lz + 0.15, 0.025, 0.025)], segments=8, mat=mat_iron),
        make_lofted_profile("HipLanternBase", [(lz - 0.10, 0.048, 0.048), (lz - 0.055, 0.080, 0.080)], segments=8, mat=mat_iron),
    ]:
        offset = Vector((lx, ly, 0.0))
        for v in obj.data.vertices:
            v.co += offset
        obj.data.update()
        bind_mesh_to_bone(obj, arm, "DEF-hips")

    # 2. Sculpted Hunyuan3D Monolith Pick-Hammer socketed directly into DEF-hand.R local frame!
    if weapon_glb and os.path.isfile(weapon_glb):
        weap = import_and_join_meshes(weapon_glb, "MonolithPickHammer")
        normalize_mesh(weap, 1.32, 0.0, auto_orient_apose=False)
        decimate_for_mobile(weap, 3500)
        if weapon_ref and os.path.isfile(weapon_ref):
            project_front_back_uv_and_material(weap, weapon_ref, False, True, "pickhammer")

        # DEF-hand.R rest matrix_local:
        #   local +Z points along sword blade axis (forward -Y in T-pose, forward-up in Sword_Idle, sweeping across in Sword_Attack!)
        #   local +X points along strike edge plane
        #   local +Y points along fingers (palm center at y = +0.05)
        hb = arm.data.bones["DEF-hand.R"]
        hand_mat = arm.matrix_world @ hb.matrix_local
        palm_shift = Vector((0.0, 0.048, 0.0))
        grip_z = 0.34  # lower handle grip position along weapon +Z shaft
        for v in weap.data.vertices:
            local_p = Vector((v.co.x, v.co.y, v.co.z - grip_z)) + palm_shift
            v.co = hand_mat @ local_p
        weap.data.update()
        weap.data.validate(clean_customdata=False)
        bind_mesh_to_bone(weap, arm, "DEF-hand.R")


def apply_weapon_carry_to_run(arm: bpy.types.Object) -> None:
    """
    Blends Delver's right weapon arm in Run (Jog_Fwd_Loop) toward Sword_Idle's low
    combat-carry pose so the heavy Monolith Pick-Hammer rides cleanly at his right
    side during running instead of swinging across his helmet!
    """
    run_act = bpy.data.actions.get("Run")
    idle_act = bpy.data.actions.get("Idle")
    if run_act is None or idle_act is None:
        return

    def get_fcurves(act):
        # Blender 5.x layered actions store fcurves under layers[].strips[].channelbags[].fcurves
        if hasattr(act, "layers") and act.layers:
            fcs = []
            for layer in act.layers:
                for strip in layer.strips:
                    for bag in strip.channelbags:
                        fcs.extend(bag.fcurves)
            return fcs
        return list(act.fcurves)

    idle_fcs = get_fcurves(idle_act)
    run_fcs = get_fcurves(run_act)

    # Sample Sword_Idle right-arm quaternion at frame 10 as natural heavy-weapon carry pose
    carry_bones = {"DEF-upper_arm.R", "DEF-forearm.R", "DEF-hand.R"}
    idle_vals = {}
    for fc in idle_fcs:
        for bn in carry_bones:
            if fc.data_path == f'pose.bones["{bn}"].rotation_quaternion':
                idle_vals[(bn, fc.array_index)] = fc.evaluate(10.0)

    if not idle_vals:
        return

    # Blend Run's right-arm rotation 85% toward Sword_Idle carry (keeping 15% natural jog sway!)
    modified = 0
    for fc in run_fcs:
        for bn in carry_bones:
            if fc.data_path == f'pose.bones["{bn}"].rotation_quaternion':
                target_v = idle_vals.get((bn, fc.array_index))
                if target_v is None:
                    continue
                for kp in fc.keyframe_points:
                    v_run = kp.co[1]
                    v_new = target_v * 0.85 + v_run * 0.15
                    kp.co[1] = v_new
                    kp.handle_left[1] = v_new
                    kp.handle_right[1] = v_new
                fc.update()
                modified += 1
    print(f"Applied heavy-weapon carry blend to Run right arm ({modified} fcurves)")


def build_overhead_slam_action(arm: bpy.types.Object) -> None:
    """
    Replaces CastSlam (formerly wizard Spell_Simple_Shoot) with a true heavyweight
    overhead Monolith Pick-Hammer ground smash layered cleanly on top of Sword_Idle's
    natural mocap combat stance using world-space quaternion deltas + automatic
    foot-to-floor grounding!
    """
    idle_act = bpy.data.actions.get("Idle")
    if idle_act is None:
        return

    # Find CastSlam NLA track
    slam_track = None
    for tr in arm.animation_data.nla_tracks:
        if tr.name == "CastSlam":
            slam_track = tr
            break
    if slam_track is None:
        return

    # Mute all NLA tracks and sample Sword_Idle at frame 10 as our organic base pose
    for tr in arm.animation_data.nla_tracks:
        tr.mute = True
    arm.animation_data.action = idle_act
    if hasattr(idle_act, "slots") and len(idle_act.slots) > 0:
        arm.animation_data.action_slot = idle_act.slots[0]
    bpy.context.scene.frame_set(10)
    bpy.context.view_layer.update()

    base_quats = {pb.name: pb.rotation_quaternion.copy() for pb in arm.pose.bones}
    base_locs = {pb.name: pb.location.copy() for pb in arm.pose.bones}
    base_foot_z = min(
        (arm.matrix_world @ arm.pose.bones["DEF-toe.L"].tail).z,
        (arm.matrix_world @ arm.pose.bones["DEF-toe.R"].tail).z,
    )

    # Create fresh CastSlam action (24 frames @ 24fps = 1.00s -> played at 1.25x = 0.80s)
    old_act = bpy.data.actions.get("CastSlam")
    if old_act is not None:
        old_act.name = "CastSlam_Old"
    slam_act = bpy.data.actions.new(name="CastSlam")
    arm.animation_data.action = slam_act

    def apply_world_delta(bname: str, axis_world: Vector, deg: float) -> None:
        pb = arm.pose.bones.get(bname)
        if pb is None or abs(deg) < 1e-3:
            return
        bpy.context.view_layer.update()
        r_bone_world = (arm.matrix_world @ pb.matrix).to_quaternion()
        q_world = Quaternion(axis_world.normalized(), math.radians(deg))
        q_local_delta = r_bone_world.inverted() @ q_world @ r_bone_world
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = (pb.rotation_quaternion @ q_local_delta).normalized()

    def aim_bone_axis_world(bname: str, local_col_idx: int, desired_world_dir: Vector) -> None:
        """Rotates a bone via shortest-arc quaternion so its local axis (0=X,1=Y/bone,2=Z/weapon) points along desired_world_dir."""
        pb = arm.pose.bones.get(bname)
        if pb is None:
            return
        bpy.context.view_layer.update()
        m_world = arm.matrix_world @ pb.matrix
        cur_dir = m_world.to_3x3().col[local_col_idx].normalized()
        tgt_dir = desired_world_dir.normalized()
        q_world = cur_dir.rotation_difference(tgt_dir)
        r_bone_world = m_world.to_quaternion()
        q_local_delta = r_bone_world.inverted() @ q_world @ r_bone_world
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = (pb.rotation_quaternion @ q_local_delta).normalized()

    def shift_hips_world(delta_world: Vector) -> None:
        pb = arm.pose.bones["DEF-hips"]
        b = arm.data.bones["DEF-hips"]
        rest_rot = (arm.matrix_world @ b.matrix_local).to_3x3()
        pb.location = pb.location + (rest_rot.inverted() @ delta_world)

    # World axes in Rig space: -Y = forward, +X = Delver's Left, +Z = Up
    WX = Vector((1.0, 0.0, 0.0))
    WZ = Vector((0.0, 0.0, 1.0))

    # Each pose: (frame, angle_deltas, aim_directives[(bname, col_idx, dir_vec)], ground_feet)
    # Ordered parent -> child so world-space orientations compose cleanly!
    poses = [
        (1, [], [], False),
        # Frame 6: High Overhead Wind-up (Pick-Hammer hoisted high above helmet!)
        (6, [
            ("DEF-thigh.L", WX, -12.0), ("DEF-thigh.R", WX, -12.0),
            ("DEF-shin.L", WX, 20.0), ("DEF-shin.R", WX, 20.0),
            ("DEF-foot.L", WX, -8.0), ("DEF-foot.R", WX, -8.0),
            ("DEF-spine.001", WX, -8.0), ("DEF-spine.001", WZ, -8.0),
            ("DEF-spine.002", WX, -10.0), ("DEF-spine.002", WZ, -10.0),
            ("DEF-spine.003", WX, -10.0),
            ("DEF-head", WX, 14.0),
        ], [
            ("DEF-upper_arm.R", 1, Vector((-0.30, 0.16, 0.94))),
            ("DEF-forearm.R", 1, Vector((-0.16, 0.30, 0.94))),
            ("DEF-hand.R", 2, Vector((-0.08, 0.50, 0.86))),
            ("DEF-upper_arm.L", 1, Vector((0.36, -0.68, -0.64))),
            ("DEF-forearm.L", 1, Vector((-0.24, -0.88, 0.40))),
        ], True),
        # Frame 8: Sweeping Forward Apex (forces giant overhead-to-forward arc!)
        (8, [
            ("DEF-thigh.L", WX, -22.0), ("DEF-thigh.R", WX, -20.0),
            ("DEF-shin.L", WX, 38.0), ("DEF-shin.R", WX, 34.0),
            ("DEF-foot.L", WX, -16.0), ("DEF-foot.R", WX, -14.0),
            ("DEF-spine.001", WX, 4.0), ("DEF-spine.001", WZ, 4.0),
            ("DEF-spine.002", WX, 6.0), ("DEF-spine.002", WZ, 6.0),
            ("DEF-spine.003", WX, 6.0),
        ], [
            ("DEF-upper_arm.R", 1, Vector((-0.24, -0.82, 0.52))),
            ("DEF-forearm.R", 1, Vector((-0.14, -0.92, 0.36))),
            ("DEF-hand.R", 2, Vector((-0.08, -0.94, 0.32))),
            ("DEF-upper_arm.L", 1, Vector((0.55, 0.25, -0.79))),
            ("DEF-forearm.L", 1, Vector((0.45, 0.45, -0.77))),
        ], True),
        # Frame 10: Explosive Ground Smash (Monolith Pick-Hammer head slams into flagstones!)
        (10, [
            ("DEF-thigh.L", WX, -36.0), ("DEF-thigh.R", WX, -34.0),
            ("DEF-shin.L", WX, 62.0), ("DEF-shin.R", WX, 58.0),
            ("DEF-foot.L", WX, -26.0), ("DEF-foot.R", WX, -24.0),
            ("DEF-spine.001", WX, 15.0), ("DEF-spine.001", WZ, 12.0),
            ("DEF-spine.002", WX, 18.0), ("DEF-spine.002", WZ, 14.0),
            ("DEF-spine.003", WX, 14.0),
            ("DEF-head", WX, -22.0),
        ], [
            ("DEF-upper_arm.R", 1, Vector((-0.18, -0.80, -0.57))),
            ("DEF-forearm.R", 1, Vector((-0.08, -0.76, -0.64))),
            ("DEF-hand.R", 2, Vector((-0.04, -0.78, -0.62))),
            ("DEF-upper_arm.L", 1, Vector((0.56, 0.62, -0.55))),
            ("DEF-forearm.L", 1, Vector((0.48, 0.76, -0.44))),
        ], True),
        # Frame 14: Heavy Impact Tremor Hold (hammer embedded in cracked stone!)
        (14, [
            ("DEF-thigh.L", WX, -38.0), ("DEF-thigh.R", WX, -36.0),
            ("DEF-shin.L", WX, 66.0), ("DEF-shin.R", WX, 62.0),
            ("DEF-foot.L", WX, -28.0), ("DEF-foot.R", WX, -26.0),
            ("DEF-spine.001", WX, 17.0), ("DEF-spine.001", WZ, 12.0),
            ("DEF-spine.002", WX, 20.0), ("DEF-spine.002", WZ, 14.0),
            ("DEF-spine.003", WX, 15.0),
            ("DEF-head", WX, -24.0),
        ], [
            ("DEF-upper_arm.R", 1, Vector((-0.18, -0.78, -0.60))),
            ("DEF-forearm.R", 1, Vector((-0.08, -0.74, -0.67))),
            ("DEF-hand.R", 2, Vector((-0.04, -0.76, -0.65))),
            ("DEF-upper_arm.L", 1, Vector((0.58, 0.64, -0.50))),
            ("DEF-forearm.L", 1, Vector((0.50, 0.78, -0.38))),
        ], True),
        # Frame 23: Recovery back to Sword_Idle stance
        (23, [], [], False),
    ]

    for frame, deltas, aims, ground_feet in poses:
        bpy.context.scene.frame_set(frame)
        for pb in arm.pose.bones:
            pb.rotation_mode = "QUATERNION"
            pb.rotation_quaternion = base_quats[pb.name].copy()
            pb.location = base_locs[pb.name].copy()
        bpy.context.view_layer.update()

        for bname, axis_w, deg in deltas:
            apply_world_delta(bname, axis_w, deg)
        for bname, col_idx, dir_vec in aims:
            aim_bone_axis_world(bname, col_idx, dir_vec)

        bpy.context.view_layer.update()
        if ground_feet:
            cur_foot_z = min(
                (arm.matrix_world @ arm.pose.bones["DEF-toe.L"].tail).z,
                (arm.matrix_world @ arm.pose.bones["DEF-toe.R"].tail).z,
            )
            shift_hips_world(Vector((0.0, 0.0, base_foot_z - cur_foot_z)))
            bpy.context.view_layer.update()

        if frame in (1, 6, 8, 10):
            m_hand = arm.matrix_world @ arm.pose.bones["DEF-hand.R"].matrix
            hammer_head = m_hand @ Vector((0.0, 0.048, 0.90))
            fl = (arm.matrix_world @ arm.pose.bones["DEF-toe.L"].tail).z
            fr = (arm.matrix_world @ arm.pose.bones["DEF-toe.R"].tail).z
            print(f"CastSlam f={frame:2d}: hammer_head={tuple(round(c,2) for c in hammer_head)} toes_z=({fl:.3f}, {fr:.3f})")

        for pb in arm.pose.bones:
            pb.keyframe_insert(data_path="rotation_quaternion", frame=frame)
            if pb.name == "DEF-hips":
                pb.keyframe_insert(data_path="location", frame=frame)

    # Replace CastSlam NLA strip with our new overhead slam action!
    for st in list(slam_track.strips):
        slam_track.strips.remove(st)
    new_strip = slam_track.strips.new("CastSlam", 1, slam_act)
    new_strip.action_frame_start = 1
    new_strip.action_frame_end = 23
    if hasattr(slam_act, "slots") and len(slam_act.slots) > 0 and hasattr(new_strip, "action_slot"):
        new_strip.action_slot = slam_act.slots[0]

    arm.animation_data.action = None
    if old_act is not None:
        bpy.data.actions.remove(old_act)
    reset_rig_pose_quat(arm)
    for tr in arm.animation_data.nla_tracks:
        tr.mute = False


def _apply_world_delta(arm: bpy.types.Object, bname: str, axis_world: Vector, deg: float) -> None:
    pb = arm.pose.bones.get(bname)
    if pb is None or abs(deg) < 1e-3:
        return
    bpy.context.view_layer.update()
    r_bone_world = (arm.matrix_world @ pb.matrix).to_quaternion()
    q_world = Quaternion(axis_world.normalized(), math.radians(deg))
    q_local_delta = r_bone_world.inverted() @ q_world @ r_bone_world
    pb.rotation_mode = "QUATERNION"
    pb.rotation_quaternion = (pb.rotation_quaternion @ q_local_delta).normalized()


def _aim_bone_axis_world(arm: bpy.types.Object, bname: str, local_col_idx: int, desired_world_dir: Vector) -> None:
    pb = arm.pose.bones.get(bname)
    if pb is None:
        return
    bpy.context.view_layer.update()
    m_world = arm.matrix_world @ pb.matrix
    cur_dir = m_world.to_3x3().col[local_col_idx].normalized()
    tgt_dir = desired_world_dir.normalized()
    q_world = cur_dir.rotation_difference(tgt_dir)
    r_bone_world = m_world.to_quaternion()
    q_local_delta = r_bone_world.inverted() @ q_world @ r_bone_world
    pb.rotation_mode = "QUATERNION"
    pb.rotation_quaternion = (pb.rotation_quaternion @ q_local_delta).normalized()


def _shift_hips_world(arm: bpy.types.Object, delta_world: Vector) -> None:
    pb = arm.pose.bones["DEF-hips"]
    b = arm.data.bones["DEF-hips"]
    rest_rot = (arm.matrix_world @ b.matrix_local).to_3x3()
    pb.location = pb.location + (rest_rot.inverted() @ delta_world)


def _replace_nla_track_action(arm: bpy.types.Object, track_name: str, new_act: bpy.types.Action, frame_end: int) -> None:
    for tr in arm.animation_data.nla_tracks:
        if tr.name == track_name:
            for st in list(tr.strips):
                tr.strips.remove(st)
            new_strip = tr.strips.new(track_name, 1, new_act)
            new_strip.action_frame_start = 1
            new_strip.action_frame_end = frame_end
            if hasattr(new_act, "slots") and len(new_act.slots) > 0 and hasattr(new_strip, "action_slot"):
                new_strip.action_slot = new_act.slots[0]
            return


def _apply_husk_calcified_posture(arm: bpy.types.Object, strain: float = 0.0) -> None:
    """
    Layers a hulking, menacing mineral-brute posture & wide predatory claws onto the Husk.
    Head & neck stay locked in an aggressive forward-glaring tilt (never glitching);
    `strain` (smooth 0..1) adds subtle torso tension during joint-seize stalls.
    """
    WX = Vector((1.0, 0.0, 0.0))
    WY = Vector((0.0, 1.0, 0.0))
    WZ = Vector((0.0, 0.0, 1.0))

    # Deeper hulking predator hunch & broad crooked back (like pale_strata_visual_target.jpg!)
    _apply_world_delta(arm, "DEF-spine.001", WX, 12.0)
    _apply_world_delta(arm, "DEF-spine.001", WY, 4.0)
    _apply_world_delta(arm, "DEF-spine.002", WX, 16.0 + strain * 3.5)
    _apply_world_delta(arm, "DEF-spine.002", WY, -5.0)
    _apply_world_delta(arm, "DEF-spine.003", WX, 14.0 + strain * 3.0)
    _apply_world_delta(arm, "DEF-spine.003", WZ, 6.0 + strain * 3.0)

    # Aggressive jutting forward skull glare (tucked chin, piercing eyes locked forward)
    _apply_world_delta(arm, "DEF-neck", WX, -10.0)
    _apply_world_delta(arm, "DEF-neck", WY, 7.0)
    _apply_world_delta(arm, "DEF-head", WX, -12.0)
    _apply_world_delta(arm, "DEF-head", WY, 5.0)

    # Wider, meaner hulking predator arms with splayed menacing claws held ready to rake
    _aim_bone_axis_world(arm, "DEF-upper_arm.R", 1, Vector((-0.52, -0.46, -0.72)))
    _aim_bone_axis_world(arm, "DEF-forearm.R", 1, Vector((-0.24, -0.84, -0.49 + strain * 0.05)))
    _aim_bone_axis_world(arm, "DEF-upper_arm.L", 1, Vector((0.54, -0.38, -0.75)))
    _aim_bone_axis_world(arm, "DEF-forearm.L", 1, Vector((0.26, -0.80, -0.54)))


def attach_husk_menace_props(arm: bpy.types.Object) -> None:
    """
    Sculpts the fierce mineral-brute silhouette details from pale_strata_visual_target.jpg:
      - Jagged limestone dorsal & nape spines erupting off the hunched upper back
      - Broad craggy rock shoulder pauldrons & outer forearm limestone spurs
      - Glowing phosphor-cyan crystal shards jutting from shoulders & forearms
      - Angry scowling limestone brow ridge + burning phosphor-cyan eye embers
    All bound cleanly to Rig bones in T-pose so they animate 1:1 with the Husk!
    """
    tex_dir = os.path.join(ROOT_DIR, "game", "assets", "textures")
    mat_carapace = load_pbr_material(
        "HuskCarapaceRock",
        tex_dir,
        stem="stone_pillar",
        base_color=(0.68, 0.66, 0.60, 1.0),
        metallic=0.04,
        roughness=0.86,
        uv_scale=2.2,
    )
    mat_cyan_shard = load_pbr_material(
        "HuskCyanCrystal",
        tex_dir,
        base_color=(0.32, 0.94, 1.0, 1.0),
        metallic=0.08,
        roughness=0.16,
        emission_color=(0.24, 0.92, 1.0, 1.0),
        emission_strength=3.6,
    )
    mat_eye_glow = load_pbr_material(
        "HuskEyeEmber",
        tex_dir,
        base_color=(0.70, 0.98, 1.0, 1.0),
        metallic=0.0,
        roughness=0.1,
        emission_color=(0.30, 0.96, 1.0, 1.0),
        emission_strength=7.5,
    )

    def place_and_bind(obj: bpy.types.Object, loc, rot_deg, bone_name: str):
        mat_xform = (
            Matrix.Translation(Vector(loc))
            @ Matrix.Rotation(math.radians(rot_deg[2]), 4, "Z")
            @ Matrix.Rotation(math.radians(rot_deg[1]), 4, "Y")
            @ Matrix.Rotation(math.radians(rot_deg[0]), 4, "X")
        )
        for v in obj.data.vertices:
            v.co = mat_xform @ v.co
        obj.data.update()
        obj.data.validate(clean_customdata=False)
        bind_mesh_to_bone(obj, arm, bone_name)

    # 1. Burning phosphor-cyan eyes recessed DEEP inside the dark skull eye sockets!
    for sgn, tag in ((-1.0, "R"), (1.0, "L")):
        eye = make_sphere(f"HuskEye_{tag}", 0.013, (1.15, 0.80, 0.80), mat=mat_eye_glow)
        place_and_bind(eye, (sgn * 0.042, -0.150, 1.796), (0.0, 0.0, 0.0), "DEF-head")

        # Subtle jagged calcified mandible/cheek spurs integrated into the jaw sides
        cheek = make_rock_shard(f"HuskCheekSpur_{tag}", (0.042, 0.068, 0.042), subdiv=2, amp=0.012, mat=mat_carapace, seed=210 + int(sgn))
        place_and_bind(cheek, (sgn * 0.074, -0.098, 1.732), (-12.0, sgn * 18.0, sgn * -24.0), "DEF-head")

    # 2. Thick jagged limestone dorsal & nape spines erupting along upper spine (like concept art!)
    dorsal_specs = [
        ("DorsalSpine_0", (0.0, 0.140, 1.565), (-52.0, 0.0, 0.0), 0.20, 0.056, "DEF-spine.003"),
        ("DorsalSpine_1", (-0.090, 0.140, 1.535), (-46.0, -24.0, 0.0), 0.17, 0.050, "DEF-spine.003"),
        ("DorsalSpine_2", (0.090, 0.140, 1.535), (-46.0, 24.0, 0.0), 0.17, 0.050, "DEF-spine.003"),
        ("DorsalSpine_3", (0.0, 0.172, 1.460), (-66.0, 0.0, 0.0), 0.19, 0.052, "DEF-spine.003"),
        ("DorsalSpine_4", (0.0, 0.178, 1.355), (-76.0, 0.0, 0.0), 0.16, 0.046, "DEF-spine.002"),
        ("DorsalSpine_5", (-0.082, 0.168, 1.405), (-62.0, -26.0, 0.0), 0.14, 0.040, "DEF-spine.003"),
        ("DorsalSpine_6", (0.082, 0.168, 1.405), (-62.0, 26.0, 0.0), 0.14, 0.040, "DEF-spine.003"),
    ]
    for name, loc, rot_d, length, rad, bn in dorsal_specs:
        sp = make_tapered_limb(name, length, rad, rad * 0.18, segments=6, mat=mat_carapace)
        for p in sp.data.polygons:
            p.use_smooth = False
        place_and_bind(sp, loc, rot_d, bn)

    # 3. Fused craggy limestone shoulder crests + glowing cyan crystal shards & forearm spurs!
    for sgn, tag in ((-1.0, "R"), (1.0, "L")):
        # Jagged rock shoulder crest fused tightly into the deltoid
        sh_rock = make_rock_shard(f"HuskShoulderCrag_{tag}", (0.17, 0.21, 0.16), subdiv=2, amp=0.040, mat=mat_carapace, seed=230 + int(sgn))
        place_and_bind(sh_rock, (sgn * 0.232, 0.055, 1.505), (-12.0, sgn * 16.0, sgn * -10.0), f"DEF-upper_arm.{tag}")

        # Chunky jagged limestone shoulder spur
        sh_horn = make_tapered_limb(f"HuskShoulderHorn_{tag}", 0.17, 0.055, 0.014, segments=6, mat=mat_carapace)
        for p in sh_horn.data.polygons:
            p.use_smooth = False
        place_and_bind(sh_horn, (sgn * 0.235, 0.072, 1.535), (-22.0, sgn * 34.0, 0.0), f"DEF-upper_arm.{tag}")

        # Glowing cyan quartz shard bursting from shoulder fissure
        sh_crys = make_tapered_limb(f"HuskShoulderCrystal_{tag}", 0.13, 0.024, 0.005, segments=5, mat=mat_cyan_shard)
        for p in sh_crys.data.polygons:
            p.use_smooth = False
        place_and_bind(sh_crys, (sgn * 0.205, 0.088, 1.545), (-32.0, sgn * 20.0, 0.0), f"DEF-upper_arm.{tag}")

        # Jagged limestone elbow/forearm blade spurs
        fa_spur = make_tapered_limb(f"HuskForearmSpur_{tag}", 0.17, 0.044, 0.010, segments=6, mat=mat_carapace)
        for p in fa_spur.data.polygons:
            p.use_smooth = False
        place_and_bind(fa_spur, (sgn * 0.520, 0.085, 1.460), (-25.0, sgn * -48.0, 0.0), f"DEF-forearm.{tag}")

        # Glowing cyan crystal vein shard jutting from outer forearm
        fa_crys = make_tapered_limb(f"HuskForearmCrystal_{tag}", 0.12, 0.020, 0.004, segments=5, mat=mat_cyan_shard)
        for p in fa_crys.data.polygons:
            p.use_smooth = False
        place_and_bind(fa_crys, (sgn * 0.580, 0.072, 1.470), (-18.0, sgn * -34.0, 0.0), f"DEF-forearm.{tag}")

    # 4. Glowing cyan core fissure tucked deep inside the cracked ribcage
    rib_core = make_sphere("HuskRibCore", 0.085, (1.1, 0.65, 1.45), mat=mat_cyan_shard)
    place_and_bind(rib_core, (0.0, -0.025, 1.24), (0.0, 0.0, 0.0), "DEF-spine.002")


def build_calcified_husk_anims(arm: bpy.types.Object) -> None:
    """
    Rebuilds Calcified Husk's Idle, Walk, and Attack for uncanny mineral-corpse authenticity:
      - Idle: upright-hunched rigid posture with occasional calcified joint twitches
      - Walk: upright stiff shamble with a partially locked right knee AND two distinct
              joint-seize stalls followed by sharp forward lurches!
      - Attack: wide telegraphed horizontal-diagonal raking Claw Swipe (NOT a boxing punch!)
    """
    src_idle = bpy.data.actions.get("Idle")
    src_walk = bpy.data.actions.get("Walk")
    src_attack = bpy.data.actions.get("Attack")
    if src_idle is None or src_walk is None:
        return

    for tr in arm.animation_data.nla_tracks:
        tr.mute = True

    def sample_action(act: bpy.types.Action, frame_f: float):
        arm.animation_data.action = act
        if hasattr(act, "slots") and len(act.slots) > 0:
            arm.animation_data.action_slot = act.slots[0]
        bpy.context.scene.frame_set(int(frame_f), subframe=frame_f - int(frame_f))
        bpy.context.view_layer.update()
        return (
            {pb.name: pb.rotation_quaternion.copy() for pb in arm.pose.bones},
            {pb.name: pb.location.copy() for pb in arm.pose.bones},
        )

    # Measure grounded foot height from upright Idle_Loop frame 1
    idle_q0, idle_l0 = sample_action(src_idle, 1.0)
    base_foot_z = min(
        (arm.matrix_world @ arm.pose.bones["DEF-toe.L"].tail).z,
        (arm.matrix_world @ arm.pose.bones["DEF-toe.R"].tail).z,
    )
    straight_shin_r = idle_q0["DEF-shin.R"].copy()

    # 1. Build calcified twitching Idle (48 frames @ 24fps = 2.0s seamless loop)
    src_idle.name = "Idle_Old"
    new_idle = bpy.data.actions.new(name="Idle")
    arm.animation_data.action = new_idle
    husk_idle_q0 = None
    husk_idle_l0 = None

    for f in range(1, 49):
        t = float(f - 1) / 47.0
        src_f = 1.0 + t * 59.0
        q_map, l_map = sample_action(src_idle, src_f)
        arm.animation_data.action = new_idle
        bpy.context.scene.frame_set(f)
        for pb in arm.pose.bones:
            pb.rotation_mode = "QUATERNION"
            pb.rotation_quaternion = q_map[pb.name].copy()
            pb.location = l_map[pb.name].copy()
        bpy.context.view_layer.update()

        # Calm rigid mineral stance with slow natural breathing (zero jerky head twitches)
        _apply_husk_calcified_posture(arm, strain=0.0)
        bpy.context.view_layer.update()

        cur_fz = min(
            (arm.matrix_world @ arm.pose.bones["DEF-toe.L"].tail).z,
            (arm.matrix_world @ arm.pose.bones["DEF-toe.R"].tail).z,
        )
        _shift_hips_world(arm, Vector((0.0, 0.0, base_foot_z - cur_fz)))
        bpy.context.view_layer.update()

        if f == 1:
            husk_idle_q0 = {pb.name: pb.rotation_quaternion.copy() for pb in arm.pose.bones}
            husk_idle_l0 = {pb.name: pb.location.copy() for pb in arm.pose.bones}

        for pb in arm.pose.bones:
            pb.keyframe_insert(data_path="rotation_quaternion", frame=f)
            if pb.name == "DEF-hips":
                pb.keyframe_insert(data_path="location", frame=f)

    _replace_nla_track_action(arm, "Idle", new_idle, 48)

    # 2. Build Stiff, Joint-Seizing Stuttering Walk (38 frames @ 24fps = 1.54s loop)
    # Piece-wise time warp: two crisp 5-frame joint-seize freezes + sharp snap-lurches!
    # Keep these exact frame knots synced with CalcifiedHusk3D._calc_walk_stride_mult()!
    src_walk.name = "Walk_Old"
    new_walk = bpy.data.actions.new(name="Walk")
    warp_knots = [
        (1,  1.0),
        (7,  7.5),
        (12, 7.8),   # SEIZE #1 (frames 7..12): calcified right knee locks almost solid!
        (16, 16.5),  # SNAP-LURCH #1 (frames 12..16): jerks abruptly forward!
        (24, 23.0),
        (29, 23.3),  # SEIZE #2 (frames 24..29): calcified hip/spine locks almost solid!
        (33, 30.2),  # SNAP-LURCH #2 (frames 29..33): snaps forward sharply!
        (38, 33.0),  # Seamless wrap back to Walk_Loop start (frame 33 == frame 1)
    ]

    def eval_warp(f: int) -> float:
        for i in range(len(warp_knots) - 1):
            f0, s0 = warp_knots[i]
            f1, s1 = warp_knots[i + 1]
            if f0 <= f <= f1:
                u = float(f - f0) / float(max(1, f1 - f0))
                return s0 + (s1 - s0) * u
        return 1.0

    prev_walk_q = {}
    for f in range(1, 39):
        src_f = eval_warp(f)
        q_map, l_map = sample_action(src_walk, src_f)
        arm.animation_data.action = new_walk
        bpy.context.scene.frame_set(f)
        for pb in arm.pose.bones:
            pb.rotation_mode = "QUATERNION"
            pb.rotation_quaternion = q_map[pb.name].copy()
            pb.location = l_map[pb.name].copy()

        # Partially fuse/stiffen the right knee (dragging calcified leg!)
        pb_shin_r = arm.pose.bones.get("DEF-shin.R")
        if pb_shin_r is not None:
            pb_shin_r.rotation_quaternion = pb_shin_r.rotation_quaternion.slerp(straight_shin_r, 0.62)

        bpy.context.view_layer.update()

        # Smooth subtle torso-strain bell curve during the two seize freezes (zero head jitter!)
        strain = 0.0
        if 7 <= f <= 12:
            strain = math.sin(math.pi * float(f - 7) / 5.0)
        elif 24 <= f <= 29:
            strain = math.sin(math.pi * float(f - 24) / 5.0)

        _apply_husk_calcified_posture(arm, strain=strain)
        bpy.context.view_layer.update()

        cur_fz = min(
            (arm.matrix_world @ arm.pose.bones["DEF-toe.L"].tail).z,
            (arm.matrix_world @ arm.pose.bones["DEF-toe.R"].tail).z,
        )
        _shift_hips_world(arm, Vector((0.0, 0.0, base_foot_z - cur_fz)))
        bpy.context.view_layer.update()

        for pb in arm.pose.bones:
            q = pb.rotation_quaternion.copy()
            if pb.name in prev_walk_q and prev_walk_q[pb.name].dot(q) < 0.0:
                q = -q
                pb.rotation_quaternion = q
            prev_walk_q[pb.name] = q
            pb.keyframe_insert(data_path="rotation_quaternion", frame=f)
            if pb.name == "DEF-hips":
                pb.keyframe_insert(data_path="location", frame=f)

    _replace_nla_track_action(arm, "Walk", new_walk, 38)

    # 3. Build Wide Raking Claw Swipe Attack (22 frames @ 24fps = 0.92s)
    if src_attack is not None:
        src_attack.name = "Attack_Old"
    new_attack = bpy.data.actions.new(name="Attack")
    arm.animation_data.action = new_attack

    WX = Vector((1.0, 0.0, 0.0))
    WZ = Vector((0.0, 0.0, 1.0))

    swipe_poses = [
        # Frame 1: Start seamlessly from Husk hunched Idle posture
        (1, [], []),
        # Frame 8: Wide Coiled Wind-up Telegraph (right claw reeled high & wide open!)
        (8, [
            ("DEF-thigh.L", WX, -14.0), ("DEF-thigh.R", WX, -10.0),
            ("DEF-shin.L", WX, 24.0), ("DEF-shin.R", WX, 18.0),
            ("DEF-foot.L", WX, -10.0), ("DEF-foot.R", WX, -8.0),
            ("DEF-spine.001", WZ, -14.0), ("DEF-spine.001", WX, -6.0),
            ("DEF-spine.002", WZ, -16.0), ("DEF-spine.002", WX, -6.0),
            ("DEF-spine.003", WZ, -12.0),
            ("DEF-head", WZ, 14.0),
        ], [
            ("DEF-upper_arm.R", 1, Vector((-0.82, 0.40, 0.41))),
            ("DEF-forearm.R", 1, Vector((-0.58, -0.45, 0.68))),
            ("DEF-hand.R", 1, Vector((-0.45, -0.65, 0.61))),
            ("DEF-upper_arm.L", 1, Vector((0.35, -0.70, -0.62))),
            ("DEF-forearm.L", 1, Vector((-0.10, -0.92, -0.38))),
        ]),
        # Frame 11: Explosive Mid-Swipe Rake (right claws slashing wide across the front!)
        (11, [
            ("DEF-thigh.L", WX, -26.0), ("DEF-thigh.R", WX, -18.0),
            ("DEF-shin.L", WX, 42.0), ("DEF-shin.R", WX, 30.0),
            ("DEF-foot.L", WX, -16.0), ("DEF-foot.R", WX, -12.0),
            ("DEF-spine.001", WZ, 12.0), ("DEF-spine.001", WX, 10.0),
            ("DEF-spine.002", WZ, 16.0), ("DEF-spine.002", WX, 12.0),
            ("DEF-spine.003", WZ, 14.0), ("DEF-spine.003", WX, 8.0),
            ("DEF-head", WZ, -10.0), ("DEF-head", WX, -8.0),
        ], [
            ("DEF-upper_arm.R", 1, Vector((-0.22, -0.95, -0.22))),
            ("DEF-forearm.R", 1, Vector((0.46, -0.87, -0.18))),
            ("DEF-hand.R", 1, Vector((0.68, -0.71, -0.18))),
            ("DEF-upper_arm.L", 1, Vector((0.62, 0.56, -0.55))),
            ("DEF-forearm.L", 1, Vector((0.55, 0.72, -0.42))),
        ]),
        # Frame 14: Deep Cross-Body Follow-Through Rake (claws swung all the way across left!)
        (14, [
            ("DEF-thigh.L", WX, -28.0), ("DEF-thigh.R", WX, -20.0),
            ("DEF-shin.L", WX, 46.0), ("DEF-shin.R", WX, 32.0),
            ("DEF-foot.L", WX, -18.0), ("DEF-foot.R", WX, -12.0),
            ("DEF-spine.001", WZ, 18.0), ("DEF-spine.001", WX, 12.0),
            ("DEF-spine.002", WZ, 22.0), ("DEF-spine.002", WX, 14.0),
            ("DEF-spine.003", WZ, 18.0), ("DEF-spine.003", WX, 10.0),
            ("DEF-head", WZ, -14.0), ("DEF-head", WX, -10.0),
        ], [
            ("DEF-upper_arm.R", 1, Vector((0.36, -0.86, -0.36))),
            ("DEF-forearm.R", 1, Vector((0.76, -0.52, -0.39))),
            ("DEF-hand.R", 1, Vector((0.84, -0.36, -0.40))),
            ("DEF-upper_arm.L", 1, Vector((0.66, 0.62, -0.42))),
            ("DEF-forearm.L", 1, Vector((0.58, 0.74, -0.34))),
        ]),
        # Frame 22: Stiff Calcified Recovery back to hunched Idle
        (22, [], []),
    ]

    for frame, deltas, aims in swipe_poses:
        bpy.context.scene.frame_set(frame)
        for pb in arm.pose.bones:
            pb.rotation_mode = "QUATERNION"
            pb.rotation_quaternion = husk_idle_q0[pb.name].copy()
            pb.location = husk_idle_l0[pb.name].copy()
        bpy.context.view_layer.update()

        for bname, axis_w, deg in deltas:
            _apply_world_delta(arm, bname, axis_w, deg)
        for bname, col_idx, dir_vec in aims:
            _aim_bone_axis_world(arm, bname, col_idx, dir_vec)
        bpy.context.view_layer.update()

        cur_fz = min(
            (arm.matrix_world @ arm.pose.bones["DEF-toe.L"].tail).z,
            (arm.matrix_world @ arm.pose.bones["DEF-toe.R"].tail).z,
        )
        _shift_hips_world(arm, Vector((0.0, 0.0, base_foot_z - cur_fz)))
        bpy.context.view_layer.update()

        if frame in (8, 11, 14):
            claw_r = arm.matrix_world @ arm.pose.bones["DEF-hand.R"].tail
            print(f"HuskSwipe f={frame:2d}: claw_R={tuple(round(c,2) for c in claw_r)}")

        for pb in arm.pose.bones:
            pb.keyframe_insert(data_path="rotation_quaternion", frame=frame)
            if pb.name == "DEF-hips":
                pb.keyframe_insert(data_path="location", frame=frame)

    _replace_nla_track_action(arm, "Attack", new_attack, 22)

    arm.animation_data.action = None
    for old_name in ("Idle_Old", "Walk_Old", "Attack_Old"):
        old_a = bpy.data.actions.get(old_name)
        if old_a is not None:
            bpy.data.actions.remove(old_a)
    reset_rig_pose_quat(arm)
    for tr in arm.animation_data.nla_tracks:
        tr.mute = False
    print("Built Calcified Husk stiff seizing Idle/Walk and wide Claw Swipe Attack!")


def attach_spitter_crystals(arm: bpy.types.Object) -> None:
    """Adds crisp faceted glowing phosphor-cyan quartz spires & burning cyan eyes to Quartz Spitter."""
    tex_dir = os.path.join(ROOT_DIR, "game", "assets", "textures")
    mat_crys = load_pbr_material(
        "SpitterQuartz",
        tex_dir,
        base_color=(0.35, 0.94, 1.0, 1.0),
        metallic=0.08,
        roughness=0.14,
        emission_color=(0.24, 0.92, 1.0, 1.0),
        emission_strength=3.8,
    )
    mat_eye = load_pbr_material(
        "SpitterEye",
        tex_dir,
        base_color=(0.75, 0.99, 1.0, 1.0),
        emission_color=(0.32, 0.96, 1.0, 1.0),
        emission_strength=7.5,
    )

    def place_and_bind(obj: bpy.types.Object, loc, rot_deg, bone_name: str):
        mat_xform = (
            Matrix.Translation(Vector(loc))
            @ Matrix.Rotation(math.radians(rot_deg[2]), 4, "Z")
            @ Matrix.Rotation(math.radians(rot_deg[1]), 4, "Y")
            @ Matrix.Rotation(math.radians(rot_deg[0]), 4, "X")
        )
        for v in obj.data.vertices:
            v.co = mat_xform @ v.co
        obj.data.update()
        obj.data.validate(clean_customdata=False)
        bind_mesh_to_bone(obj, arm, bone_name)

    for sgn, tag in ((-1.0, "R"), (1.0, "L")):
        eye = make_sphere(f"SpitterEye_{tag}", 0.013, (1.1, 0.8, 0.8), mat=mat_eye)
        place_and_bind(eye, (sgn * 0.036, -0.145, 1.695), (0.0, 0.0, 0.0), "DEF-head")

        # Tall glowing shoulder quartz spires erupting behind shoulders
        for idx, (ox, oy, oz, rx, ry, length, rad) in enumerate([
            (0.14, 0.08, 1.44, -22.0, 22.0, 0.28, 0.036),
            (0.22, 0.06, 1.41, -18.0, 38.0, 0.21, 0.028),
            (0.08, 0.12, 1.48, -32.0, 10.0, 0.22, 0.028),
        ]):
            sp = make_tapered_limb(f"SpitterShCrys_{tag}_{idx}", length, rad, rad * 0.10, segments=5, mat=mat_crys)
            for p in sp.data.polygons:
                p.use_smooth = False
            place_and_bind(sp, (sgn * ox, oy, oz), (rx, sgn * ry, 0.0), "DEF-spine.003")

    # Glowing cyan core inside split chest cavity
    core = make_sphere("SpitterChestCore", 0.085, (0.95, 0.65, 1.4), mat=mat_crys)
    place_and_bind(core, (0.0, -0.02, 1.20), (0.0, 0.0, 0.0), "DEF-spine.002")


def attach_stalker_eyes_and_lunge(arm: bpy.types.Object) -> None:
    """Adds fierce pale-amber glowing predator eyes and a fast dual-claw lunge Attack for Chalk Stalker."""
    tex_dir = os.path.join(ROOT_DIR, "game", "assets", "textures")
    mat_eye = load_pbr_material(
        "StalkerAmberEye",
        tex_dir,
        base_color=(1.0, 0.85, 0.42, 1.0),
        emission_color=(1.0, 0.66, 0.16, 1.0),
        emission_strength=7.0,
    )
    for sgn, tag in ((-1.0, "R"), (1.0, "L")):
        eye = make_sphere(f"StalkerEye_{tag}", 0.013, (1.2, 0.8, 0.65), mat=mat_eye)
        m = Matrix.Translation(Vector((sgn * 0.036, -0.145, 1.59)))
        for v in eye.data.vertices:
            v.co = m @ v.co
        eye.data.update()
        eye.data.validate(clean_customdata=False)
        bind_mesh_to_bone(eye, arm, "DEF-head")

    # Replace Punch_Cross with a ferocious crouching dual scythe-claw pounce slash!
    src_idle = bpy.data.actions.get("Idle")
    src_atk = bpy.data.actions.get("Attack")
    if src_idle is None:
        return
    for tr in arm.animation_data.nla_tracks:
        tr.mute = True
    arm.animation_data.action = src_idle
    if hasattr(src_idle, "slots") and len(src_idle.slots) > 0:
        arm.animation_data.action_slot = src_idle.slots[0]
    bpy.context.scene.frame_set(1)
    bpy.context.view_layer.update()
    base_q = {pb.name: pb.rotation_quaternion.copy() for pb in arm.pose.bones}
    base_l = {pb.name: pb.location.copy() for pb in arm.pose.bones}
    base_fz = min(
        (arm.matrix_world @ arm.pose.bones["DEF-toe.L"].tail).z,
        (arm.matrix_world @ arm.pose.bones["DEF-toe.R"].tail).z,
    )

    if src_atk is not None:
        src_atk.name = "Attack_Old"
    new_atk = bpy.data.actions.new(name="Attack")
    arm.animation_data.action = new_atk

    WX = Vector((1.0, 0.0, 0.0))
    WZ = Vector((0.0, 0.0, 1.0))
    poses = [
        (1, [], []),
        # Frame 6: Low feral coil — both scythe claws drawn wide & high!
        (6, [
            ("DEF-spine.001", WX, 8.0), ("DEF-spine.002", WX, 10.0),
        ], [
            ("DEF-upper_arm.R", 1, Vector((-0.82, 0.35, 0.45))),
            ("DEF-forearm.R", 1, Vector((-0.62, -0.45, 0.64))),
            ("DEF-upper_arm.L", 1, Vector((0.82, 0.35, 0.45))),
            ("DEF-forearm.L", 1, Vector((0.62, -0.45, 0.64))),
        ]),
        # Frame 10: Explosive dual X-claw lunge slash straight forward & downward!
        (10, [
            ("DEF-spine.001", WX, 18.0), ("DEF-spine.002", WX, 20.0), ("DEF-spine.003", WX, 14.0),
            ("DEF-head", WX, -22.0),
        ], [
            ("DEF-upper_arm.R", 1, Vector((0.20, -0.92, -0.34))),
            ("DEF-forearm.R", 1, Vector((0.42, -0.82, -0.39))),
            ("DEF-upper_arm.L", 1, Vector((-0.20, -0.92, -0.34))),
            ("DEF-forearm.L", 1, Vector((-0.42, -0.82, -0.39))),
        ]),
        # Frame 18: Snap back to crouched stalking Idle
        (18, [], []),
    ]
    for frame, deltas, aims in poses:
        bpy.context.scene.frame_set(frame)
        for pb in arm.pose.bones:
            pb.rotation_mode = "QUATERNION"
            pb.rotation_quaternion = base_q[pb.name].copy()
            pb.location = base_l[pb.name].copy()
        bpy.context.view_layer.update()
        for bname, axis_w, deg in deltas:
            _apply_world_delta(arm, bname, axis_w, deg)
        for bname, col_idx, dvec in aims:
            _aim_bone_axis_world(arm, bname, col_idx, dvec)
        bpy.context.view_layer.update()
        cur_fz = min(
            (arm.matrix_world @ arm.pose.bones["DEF-toe.L"].tail).z,
            (arm.matrix_world @ arm.pose.bones["DEF-toe.R"].tail).z,
        )
        _shift_hips_world(arm, Vector((0.0, 0.0, base_fz - cur_fz)))
        bpy.context.view_layer.update()
        for pb in arm.pose.bones:
            pb.keyframe_insert(data_path="rotation_quaternion", frame=frame)
            if pb.name == "DEF-hips":
                pb.keyframe_insert(data_path="location", frame=frame)

    _replace_nla_track_action(arm, "Attack", new_atk, 18)
    arm.animation_data.action = None
    if src_atk is not None:
        bpy.data.actions.remove(src_atk)
    reset_rig_pose_quat(arm)
    for tr in arm.animation_data.nla_tracks:
        tr.mute = False


def main():
    args = parse_args()
    reset_scene()

    anim_maps = {
        "delver": DELVER_ANIM_MAP,
        "surveyor": DELVER_ANIM_MAP,
        "resonant": DELVER_ANIM_MAP,
        "husk": HUSK_ANIM_MAP,
        "spitter": SPITTER_ANIM_MAP,
        "stalker": STALKER_ANIM_MAP,
        "guardian": HUSK_ANIM_MAP,
        "dredger": HUSK_ANIM_MAP,
        "acolyte": ACOLYTE_ANIM_MAP,
        "colossus": HUSK_ANIM_MAP,
        "arbalest": ARBALEST_ANIM_MAP,
    }
    arm, mannequin = load_base_rig_and_prune_anims(anim_maps[args.preset])

    mesh_obj = import_and_join_meshes(args.input, f"{args.preset}_sculpt")
    if args.strip_pedestal > 0.0 or args.strip_ceiling > 0.0 or args.strip_backdrop > 0.0:
        import bmesh
        bm = bmesh.new()
        bm.from_mesh(mesh_obj.data)
        to_del = set()
        if args.strip_pedestal > 0.0 or args.strip_ceiling > 0.0:
            zs = [v.co.z for v in bm.verts]
            if zs:
                z_lo = min(zs) + (max(zs) - min(zs)) * args.strip_pedestal
                z_hi = max(zs) - (max(zs) - min(zs)) * args.strip_ceiling
                for v in bm.verts:
                    if (args.strip_pedestal > 0.0 and v.co.z < z_lo) or (args.strip_ceiling > 0.0 and v.co.z > z_hi):
                        to_del.add(v)
        if args.strip_backdrop > 0.0:
            ys = [v.co.y for v in bm.verts]
            if ys:
                y_cut = max(ys) - (max(ys) - min(ys)) * args.strip_backdrop
                for v in bm.verts:
                    if v.co.y > y_cut:
                        to_del.add(v)
        if to_del:
            bmesh.ops.delete(bm, geom=list(to_del), context="VERTS")
            bm.to_mesh(mesh_obj.data)
            mesh_obj.data.update()
            print(f"Stripped studio artifacts ({len(to_del)} verts removed)")
        bm.free()
    # Hunyuan3D faces +Y, Rig faces -Y -> rotate 180 deg around Z
    normalize_mesh(mesh_obj, args.height, 180.0, auto_orient_apose=True)
    # Center torso Y median onto Rig spine (prevents tails or protruding horns from shifting torso off Rig!)
    torso_ys = sorted(v.co.y for v in mesh_obj.data.vertices if abs(v.co.x) < 0.25 and args.height * 0.25 < v.co.z < args.height * 0.78)
    if torso_ys:
        med_y = torso_ys[len(torso_ys) // 2]
        if abs(med_y) > 0.02:
            for v in mesh_obj.data.vertices:
                v.co.y -= med_y
            mesh_obj.data.update()
            print(f"Recentered {args.preset} torso Y by {-med_y:+.3f}m onto Rig spine")
    decimate_for_mobile(mesh_obj, args.target_tris)
    project_front_back_uv_and_material(
        mesh_obj,
        args.ref_image,
        is_husk=(args.preset in ("husk", "spitter", "guardian", "acolyte", "colossus")),
        is_metal=(args.preset == "dredger"),
        stem=args.preset,
    )

    is_player_hero = args.preset in ("delver", "surveyor", "resonant")
    skin_mesh_via_mannequin(
        mesh_obj,
        arm,
        mannequin,
        target_height=args.height,
        is_husk=(not is_player_hero),
    )

    if is_player_hero:
        attach_delver_props(arm, args.weapon_glb, args.weapon_ref)
        apply_weapon_carry_to_run(arm)
        build_overhead_slam_action(arm)
    elif args.preset == "husk":
        attach_husk_menace_props(arm)
        build_calcified_husk_anims(arm)
    elif args.preset == "spitter":
        attach_spitter_crystals(arm)
    elif args.preset == "stalker":
        attach_stalker_eyes_and_lunge(arm)

    export_glb(args.output)


if __name__ == "__main__":
    main()
