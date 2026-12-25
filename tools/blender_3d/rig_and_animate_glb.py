#!/usr/bin/env python3
"""
Universal Image-to-3D -> Godot 4 Mobile Pipeline (Blender 5.3).

Takes ANY high-detail sculpted .glb exported by Hunyuan3D / TRELLIS / Tripo / Meshy
(generated from our clean studio A-pose renders), and automatically:
  1. Normalizes scale, orientation (-Y front -> Godot +Z), and foot grounding (Z=0)
  2. Decimates smoothly to a mobile-friendly triangle budget while keeping UVs/PBR textures
  3. Fits our skeletal rig to the character's exact proportions & runs automatic skinning
     (bone heat weights with nearest-bone fallback for non-manifold AI meshes)
  4. Applies all Pale Strata combat animation clips (Hero or Husk preset)
  5. Exports a ready-to-play .glb straight into game/assets/models/

Usage:
    blender --background --python tools/blender_3d/rig_and_animate_glb.py -- \
        --input docs/models_raw/delver_raw.glb \
        --output game/assets/models/delver.glb \
        --preset delver \
        --height 1.90 \
        --target-tris 12000 \
        --yaw-offset 0
"""

import argparse
import math
import os
import sys
import bpy
from mathutils import Vector

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, SCRIPT_DIR)
from common import reset_scene, add_pose_action, export_glb


def parse_args():
    argv = sys.argv
    args = argv[argv.index("--") + 1 :] if "--" in argv else []
    p = argparse.ArgumentParser()
    p.add_argument("--input", required=True)
    p.add_argument("--output", required=True)
    p.add_argument("--preset", choices=["delver", "husk", "prop"], default="delver")
    p.add_argument("--height", type=float, default=1.90)
    p.add_argument("--target-tris", type=int, default=12000)
    p.add_argument("--yaw-offset", type=float, default=0.0, help="Extra Z rotation in degrees so front faces -Y")
    p.add_argument("--weapon-glb", default="", help="Optional sculpted weapon GLB to socket onto Delver's right hand")
    return p.parse_args(args)


def import_and_join_meshes(filepath: str, name: str) -> bpy.types.Object:
    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=filepath)
    imported = [o for o in bpy.context.scene.objects if o not in before]
    meshes = [o for o in imported if o.type == "MESH"]
    if not meshes:
        raise RuntimeError(f"No mesh objects found in {filepath}")

    bpy.ops.object.select_all(action="DESELECT")
    for m in meshes:
        m.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if len(meshes) > 1:
        bpy.ops.object.join()
    joined = bpy.context.active_object
    joined.name = name

    # Remove leftover imported empties/armatures
    for o in imported:
        if o != joined and o.name in bpy.data.objects:
            bpy.data.objects.remove(o, do_unlink=True)
    return joined


def normalize_mesh(obj: bpy.types.Object, target_height: float, yaw_deg: float) -> Vector:
    if abs(yaw_deg) > 0.01:
        obj.rotation_euler = (0.0, 0.0, math.radians(yaw_deg))
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
        obj.select_set(False)

    bbox = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
    min_v = Vector((min(v.x for v in bbox), min(v.y for v in bbox), min(v.z for v in bbox)))
    max_v = Vector((max(v.x for v in bbox), max(v.y for v in bbox), max(v.z for v in bbox)))
    size = max_v - min_v
    cur_h = max(1e-4, size.z)
    scale = target_height / cur_h

    cx = (min_v.x + max_v.x) * 0.5
    cy = (min_v.y + max_v.y) * 0.5
    obj.location = Vector((-cx * scale, -cy * scale, -min_v.z * scale))
    obj.scale = Vector((scale, scale, scale))

    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    obj.select_set(False)

    bbox2 = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
    return Vector((
        max(v.x for v in bbox2) - min(v.x for v in bbox2),
        max(v.y for v in bbox2) - min(v.y for v in bbox2),
        max(v.z for v in bbox2) - min(v.z for v in bbox2),
    ))


def decimate_for_mobile(obj: bpy.types.Object, target_tris: int) -> None:
    cur_tris = sum(max(1, len(p.vertices) - 2) for p in obj.data.polygons)
    if cur_tris <= target_tris:
        print(f"Mesh {obj.name}: {cur_tris} tris (within budget {target_tris})")
        return
    ratio = max(0.05, float(target_tris) / float(cur_tris))
    mod = obj.modifiers.new(name="MobileDecimate", type="DECIMATE")
    mod.ratio = ratio
    mod.use_collapse_triangulate = True
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.modifier_apply(modifier=mod.name)
    obj.select_set(False)
    new_tris = sum(max(1, len(p.vertices) - 2) for p in obj.data.polygons)
    print(f"Decimated {obj.name}: {cur_tris} -> {new_tris} tris")


def build_apose_rig(size: Vector, is_husk: bool = False) -> bpy.types.Object:
    h = size.z
    hw = size.x * 0.5  # half-span including A-pose arms

    arm_data = bpy.data.armatures.new("CharRig")
    arm_obj = bpy.data.objects.new("CharRig", arm_data)
    bpy.context.collection.objects.link(arm_obj)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_data.edit_bones

    def b(name, head, tail, parent=None):
        bone = eb.new(name)
        bone.head = Vector(head)
        bone.tail = Vector(tail)
        if parent:
            bone.parent = eb[parent]
        return bone

    pelvis_z = h * 0.50
    chest_z = h * 0.78
    neck_z = h * 0.83
    shoulder_x = min(hw * 0.36, h * 0.19)
    elbow_x = hw * 0.62
    hand_x = hw * 0.88
    elbow_z = h * 0.62
    hand_z = h * 0.48 if not is_husk else h * 0.42
    hip_x = h * 0.095
    knee_z = h * 0.27

    b("root", (0, 0, 0), (0, 0, h * 0.12))
    b("pelvis", (0, 0, pelvis_z), (0, 0, pelvis_z + h * 0.09), "root")
    b("torso", (0, 0, pelvis_z + h * 0.09), (0, -h * 0.03 if is_husk else 0, chest_z), "pelvis")
    b("head", (0, -h * 0.04 if is_husk else 0, neck_z), (0, -h * 0.06 if is_husk else 0, h * 0.98), "torso")

    b("upper_arm_l", (-shoulder_x, 0, chest_z), (-elbow_x, 0, elbow_z), "torso")
    b("forearm_l", (-elbow_x, 0, elbow_z), (-hand_x, -h * 0.03, hand_z), "upper_arm_l")

    b("upper_arm_r", (shoulder_x, 0, chest_z), (elbow_x, 0, elbow_z), "torso")
    b("forearm_r", (elbow_x, 0, elbow_z), (hand_x, -h * 0.03, hand_z), "upper_arm_r")
    b("weapon", (hand_x, -h * 0.03, hand_z), (hand_x, -h * 0.28, hand_z + h * 0.10), "forearm_r")

    b("thigh_l", (-hip_x, 0, pelvis_z - h * 0.02), (-hip_x * 1.15, 0, knee_z), "pelvis")
    b("shin_l", (-hip_x * 1.15, 0, knee_z), (-hip_x * 1.15, 0, h * 0.03), "thigh_l")

    b("thigh_r", (hip_x, 0, pelvis_z - h * 0.02), (hip_x * 1.15, 0, knee_z), "pelvis")
    b("shin_r", (hip_x * 1.15, 0, knee_z), (hip_x * 1.15, 0, h * 0.03), "thigh_r")

    bpy.ops.object.mode_set(mode="OBJECT")
    return arm_obj


def auto_skin_mesh(mesh_obj: bpy.types.Object, arm_obj: bpy.types.Object) -> None:
    """Try Blender bone heat; if mesh is non-manifold, assign smooth inverse-distance weights."""
    bpy.ops.object.select_all(action="DESELECT")
    mesh_obj.select_set(True)
    arm_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj

    try:
        bpy.ops.object.parent_set(type="ARMATURE_AUTO")
        # Check whether bone heat actually weighted vertices
        weighted = sum(1 for v in mesh_obj.data.vertices if len(v.groups) > 0)
        if weighted > len(mesh_obj.data.vertices) * 0.85:
            print(f"Bone heat skinning succeeded ({weighted}/{len(mesh_obj.data.vertices)} verts)")
            return
    except Exception as e:
        print(f"Bone heat exception ({e}); falling back to smooth distance skinning")

    # Clean smooth inverse-distance segment skinning (works on 100% of AI meshes!)
    mesh_obj.vertex_groups.clear()
    bones = [b for b in arm_obj.data.bones if b.name not in ("root", "weapon")]
    vgs = {b.name: mesh_obj.vertex_groups.new(name=b.name) for b in bones}
    segs = [(b.name, b.head_local, b.tail_local) for b in bones]

    for v in mesh_obj.data.vertices:
        p = v.co
        dists = []
        for bname, a, c in segs:
            ab = c - a
            ab_len2 = max(1e-6, ab.length_squared)
            t = max(0.0, min(1.0, (p - a).dot(ab) / ab_len2))
            closest = a + ab * t
            d = (p - closest).length
            dists.append((d, bname))
        dists.sort(key=lambda item: item[0])
        top = dists[:2]
        inv = [(1.0 / ((d + 0.02) ** 2.4), bn) for d, bn in top]
        total = sum(w for w, _ in inv)
        for w, bn in inv:
            vgs[bn].add([v.index], w / total, "REPLACE")

    if not any(m.type == "ARMATURE" for m in mesh_obj.modifiers):
        mod = mesh_obj.modifiers.new(name="Armature", type="ARMATURE")
        mod.object = arm_obj
    mesh_obj.parent = arm_obj
    print(f"Smooth distance skinning applied to {len(mesh_obj.data.vertices)} verts")


def apply_delver_animations(arm: bpy.types.Object) -> None:
    # A-pose base offset brings arms slightly down into natural combat stance
    add_pose_action(arm, "Idle", 40, {
        1:  {"torso": {"rot": (4, 0, 0)},  "upper_arm_l": {"rot": (12, 0, -24)}, "upper_arm_r": {"rot": (18, 0, 22)}, "forearm_r": {"rot": (-28, 0, 0)}},
        20: {"torso": {"rot": (8, 0, 0)},  "upper_arm_l": {"rot": (15, 0, -26)}, "upper_arm_r": {"rot": (22, 0, 24)}, "forearm_r": {"rot": (-24, 0, 0)}},
        40: {"torso": {"rot": (4, 0, 0)},  "upper_arm_l": {"rot": (12, 0, -24)}, "upper_arm_r": {"rot": (18, 0, 22)}, "forearm_r": {"rot": (-28, 0, 0)}},
    })
    add_pose_action(arm, "Run", 20, {
        1:  {"pelvis": {"loc": (0, 0, -0.04)}, "torso": {"rot": (15, 0, -8)}, "thigh_l": {"rot": (-34, 0, 0)}, "shin_l": {"rot": (16, 0, 0)}, "thigh_r": {"rot": (30, 0, 0)},  "shin_r": {"rot": (22, 0, 0)}, "upper_arm_l": {"rot": (28, 0, -26)}, "upper_arm_r": {"rot": (-14, 0, 24)}},
        6:  {"pelvis": {"loc": (0, 0, 0.04)},  "torso": {"rot": (12, 0, 0)},  "thigh_l": {"rot": (-4, 0, 0)},  "shin_l": {"rot": (8, 0, 0)},  "thigh_r": {"rot": (4, 0, 0)},   "shin_r": {"rot": (34, 0, 0)}},
        11: {"pelvis": {"loc": (0, 0, -0.04)}, "torso": {"rot": (15, 0, 8)},  "thigh_l": {"rot": (30, 0, 0)},  "shin_l": {"rot": (22, 0, 0)}, "thigh_r": {"rot": (-34, 0, 0)}, "shin_r": {"rot": (16, 0, 0)}, "upper_arm_l": {"rot": (-18, 0, -26)}, "upper_arm_r": {"rot": (22, 0, 24)}},
        16: {"pelvis": {"loc": (0, 0, 0.04)},  "torso": {"rot": (12, 0, 0)},  "thigh_l": {"rot": (4, 0, 0)},   "shin_l": {"rot": (34, 0, 0)}, "thigh_r": {"rot": (-4, 0, 0)},  "shin_r": {"rot": (8, 0, 0)}},
        20: {"pelvis": {"loc": (0, 0, -0.04)}, "torso": {"rot": (15, 0, -8)}, "thigh_l": {"rot": (-34, 0, 0)}, "shin_l": {"rot": (16, 0, 0)}, "thigh_r": {"rot": (30, 0, 0)},  "shin_r": {"rot": (22, 0, 0)}, "upper_arm_l": {"rot": (28, 0, -26)}, "upper_arm_r": {"rot": (-14, 0, 24)}},
    })
    add_pose_action(arm, "AttackCleave", 16, {
        1:  {"torso": {"rot": (5, 0, 0)},    "upper_arm_r": {"rot": (16, 0, 22)}},
        5:  {"torso": {"rot": (-8, 0, -34)}, "upper_arm_r": {"rot": (-62, -22, 12)}, "forearm_r": {"rot": (-34, 0, 0)}, "upper_arm_l": {"rot": (-18, 0, -14)}},
        9:  {"torso": {"rot": (24, 0, 44)},  "upper_arm_r": {"rot": (48, 22, -26)},  "forearm_r": {"rot": (18, 0, 0)},  "upper_arm_l": {"rot": (24, 0, -32)}},
        16: {"torso": {"rot": (5, 0, 0)},    "upper_arm_r": {"rot": (16, 0, 22)},    "forearm_r": {"rot": (-28, 0, 0)}, "upper_arm_l": {"rot": (12, 0, -24)}},
    })
    add_pose_action(arm, "CastSlam", 22, {
        1:  {"pelvis": {"loc": (0, 0, 0)},     "torso": {"rot": (4, 0, 0)},   "upper_arm_r": {"rot": (16, 0, 22)},   "upper_arm_l": {"rot": (12, 0, -24)}},
        8:  {"pelvis": {"loc": (0, 0, 0.12)},  "torso": {"rot": (-18, 0, 0)}, "upper_arm_r": {"rot": (-118, 0, -18)}, "upper_arm_l": {"rot": (-112, 0, 18)}},
        13: {"pelvis": {"loc": (0, 0, -0.18)}, "torso": {"rot": (40, 0, 0)},  "upper_arm_r": {"rot": (44, 0, -12)},   "upper_arm_l": {"rot": (38, 0, 12)}, "thigh_l": {"rot": (-24, 0, 0)}, "thigh_r": {"rot": (-24, 0, 0)}},
        22: {"pelvis": {"loc": (0, 0, 0)},     "torso": {"rot": (4, 0, 0)},   "upper_arm_r": {"rot": (16, 0, 22)},   "upper_arm_l": {"rot": (12, 0, -24)}, "thigh_l": {"rot": (0, 0, 0)}, "thigh_r": {"rot": (0, 0, 0)}},
    })
    add_pose_action(arm, "Hit", 10, {
        1:  {"torso": {"rot": (4, 0, 0)}},
        4:  {"torso": {"rot": (-22, 0, 12)}, "head": {"rot": (-16, 0, -8)}},
        10: {"torso": {"rot": (4, 0, 0)},    "head": {"rot": (0, 0, 0)}},
    })
    add_pose_action(arm, "Death", 24, {
        1:  {"pelvis": {"loc": (0, 0, 0)},        "torso": {"rot": (4, 0, 0)}},
        11: {"pelvis": {"loc": (0, 0, -0.35)},    "torso": {"rot": (28, 0, 14)}, "thigh_l": {"rot": (-54, 0, 0)}, "shin_l": {"rot": (74, 0, 0)}, "thigh_r": {"rot": (-42, 0, 0)}, "shin_r": {"rot": (62, 0, 0)}},
        24: {"pelvis": {"loc": (0, 0.25, -0.78)}, "torso": {"rot": (82, 16, 22)}},
    })


def apply_husk_animations(arm: bpy.types.Object) -> None:
    add_pose_action(arm, "Idle", 36, {
        1:  {"torso": {"rot": (14, 0, 0)}, "upper_arm_l": {"rot": (14, 0, -18)}, "upper_arm_r": {"rot": (14, 0, 18)}, "head": {"rot": (6, -6, 0)}},
        18: {"torso": {"rot": (20, 0, 0)}, "upper_arm_l": {"rot": (22, 0, -24)}, "upper_arm_r": {"rot": (22, 0, 24)}, "head": {"rot": (-2, 8, 0)}},
        36: {"torso": {"rot": (14, 0, 0)}, "upper_arm_l": {"rot": (14, 0, -18)}, "upper_arm_r": {"rot": (14, 0, 18)}, "head": {"rot": (6, -6, 0)}},
    })
    add_pose_action(arm, "Walk", 24, {
        1:  {"pelvis": {"loc": (0, 0, -0.05)}, "torso": {"rot": (20, 0, -10)}, "thigh_l": {"rot": (-30, 0, 0)}, "shin_l": {"rot": (16, 0, 0)}, "thigh_r": {"rot": (28, 0, 0)},  "shin_r": {"rot": (20, 0, 0)}, "upper_arm_l": {"rot": (28, 0, -18)},  "upper_arm_r": {"rot": (-14, 0, 18)}},
        13: {"pelvis": {"loc": (0, 0, -0.05)}, "torso": {"rot": (20, 0, 10)},  "thigh_l": {"rot": (28, 0, 0)},  "shin_l": {"rot": (20, 0, 0)}, "thigh_r": {"rot": (-30, 0, 0)}, "shin_r": {"rot": (16, 0, 0)}, "upper_arm_l": {"rot": (-14, 0, -18)}, "upper_arm_r": {"rot": (28, 0, 18)}},
        24: {"pelvis": {"loc": (0, 0, -0.05)}, "torso": {"rot": (20, 0, -10)}, "thigh_l": {"rot": (-30, 0, 0)}, "shin_l": {"rot": (16, 0, 0)}, "thigh_r": {"rot": (28, 0, 0)},  "shin_r": {"rot": (20, 0, 0)}, "upper_arm_l": {"rot": (28, 0, -18)},  "upper_arm_r": {"rot": (-14, 0, 18)}},
    })
    add_pose_action(arm, "Attack", 22, {
        1:  {"torso": {"rot": (14, 0, 0)},    "upper_arm_l": {"rot": (14, 0, -18)},    "upper_arm_r": {"rot": (14, 0, 18)}},
        9:  {"torso": {"rot": (-18, 0, -14)}, "upper_arm_l": {"rot": (-108, 0, -16)}, "upper_arm_r": {"rot": (-118, 0, 16)}},
        14: {"torso": {"rot": (44, 0, 20)},   "upper_arm_l": {"rot": (52, 0, 12)},    "upper_arm_r": {"rot": (58, 0, -14)}},
        22: {"torso": {"rot": (14, 0, 0)},    "upper_arm_l": {"rot": (14, 0, -18)},    "upper_arm_r": {"rot": (14, 0, 18)}},
    })
    add_pose_action(arm, "Hit", 10, {
        1:  {"torso": {"rot": (14, 0, 0)}},
        4:  {"torso": {"rot": (-24, 0, -16)}, "head": {"rot": (-20, 0, 10)}},
        10: {"torso": {"rot": (14, 0, 0)},    "head": {"rot": (0, 0, 0)}},
    })
    add_pose_action(arm, "Death", 22, {
        1:  {"pelvis": {"loc": (0, 0, 0)},        "torso": {"rot": (14, 0, 0)}},
        11: {"pelvis": {"loc": (0, 0.16, -0.40)}, "torso": {"rot": (-32, 0, -18)}},
        22: {"pelvis": {"loc": (0, 0.42, -0.88)}, "torso": {"rot": (-86, -14, -20)}},
    })


def main():
    args = parse_args()
    reset_scene()
    mesh_obj = import_and_join_meshes(args.input, f"{args.preset}_mesh")
    size = normalize_mesh(mesh_obj, args.height, args.yaw_offset)
    decimate_for_mobile(mesh_obj, args.target_tris)

    if args.preset in ("delver", "husk"):
        arm = build_apose_rig(size, is_husk=(args.preset == "husk"))
        auto_skin_mesh(mesh_obj, arm)

        # Optional sculpted weapon attached cleanly to the Delver's right hand bone
        if args.weapon_glb and os.path.isfile(args.weapon_glb):
            weap = import_and_join_meshes(args.weapon_glb, "WeaponMesh")
            normalize_mesh(weap, 1.55, 0.0)
            decimate_for_mobile(weap, 3000)
            wb = arm.data.bones["weapon"]
            weap.location = wb.head_local + Vector((0.0, -0.15, -0.35))
            weap.rotation_euler = (math.radians(52.0), 0.0, 0.0)
            bpy.context.view_layer.objects.active = weap
            weap.select_set(True)
            bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
            weap.select_set(False)
            vg = weap.vertex_groups.new(name="weapon")
            vg.add([v.index for v in weap.data.vertices], 1.0, "REPLACE")
            mod = weap.modifiers.new(name="Armature", type="ARMATURE")
            mod.object = arm
            weap.parent = arm

        if args.preset == "delver":
            apply_delver_animations(arm)
        else:
            apply_husk_animations(arm)

    export_glb(args.output)


if __name__ == "__main__":
    main()
