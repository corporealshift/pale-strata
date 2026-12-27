#!/usr/bin/env python3
"""
Hunyuan3D-2.1 -> Godot 4 Mobile Pipeline (Blender 5.3).

Takes sculpted .glb meshes from ComfyUI Hunyuan3D-2.1 and:
  1. Normalizes scale, orientation (-Y front -> Godot +Z), and foot grounding (Z=0)
  2. Decimates smoothly to mobile triangle budget (~14k chars / ~3k weapon)
  3. Orthographically projects the matching HD studio render onto the sculpted
     mesh's exact foreground bounds (zero grey halo!) + builds PBR Normal,
     Roughness, and (for Calcified Husk) Phosphor-Cyan Emission maps!
  4. Fits our skeletal rig to the exact sculpted proportions & runs smooth skinning
  5. Attaches the sculpted Hunyuan3D Monolith Pick-Hammer + 3D glowing Hip Lantern
     onto the Delver, bakes all combat animation clips, and exports to game/assets/models/

Usage:
    blender --background --python tools/blender_3d/rig_and_animate_glb.py -- \
        --input docs/models_raw/delver_raw.glb \
        --ref-image docs/concept/3d_refs/delver_apose.jpg \
        --output game/assets/models/delver.glb \
        --preset delver \
        --height 1.95 \
        --weapon-glb docs/models_raw/pickhammer_raw.glb \
        --weapon-ref docs/concept/3d_refs/monolith_pickhammer.jpg
"""

import argparse
import collections
import math
import os
import sys
import numpy as np
import bpy
import bmesh
from mathutils import Vector

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, SCRIPT_DIR)
from common import (
    reset_scene,
    add_pose_action,
    export_glb,
    make_lofted_profile,
    make_tapered_limb,
    load_pbr_material,
    bind_mesh_to_bone,
)


def parse_args():
    argv = sys.argv
    args = argv[argv.index("--") + 1 :] if "--" in argv else []
    p = argparse.ArgumentParser()
    p.add_argument("--input", required=True)
    p.add_argument("--output", required=True)
    p.add_argument("--ref-image", default="", help="Matching studio reference image to project onto sculpted mesh")
    p.add_argument("--preset", choices=["delver", "husk", "prop"], default="delver")
    p.add_argument("--height", type=float, default=1.95)
    p.add_argument("--target-tris", type=int, default=14000)
    p.add_argument("--yaw-offset", type=float, default=0.0, help="Extra Z rotation in degrees so front faces -Y")
    p.add_argument("--weapon-glb", default="")
    p.add_argument("--weapon-ref", default="")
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

    for o in imported:
        if o != joined and o.name in bpy.data.objects:
            bpy.data.objects.remove(o, do_unlink=True)
    return joined


def normalize_mesh(obj: bpy.types.Object, target_height: float, yaw_deg: float, auto_orient_apose: bool = True) -> Vector:
    # Auto-rotate 90 deg if A-pose arm span landed along Y instead of X
    bbox0 = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
    sx0 = max(v.x for v in bbox0) - min(v.x for v in bbox0)
    sy0 = max(v.y for v in bbox0) - min(v.y for v in bbox0)
    total_yaw = yaw_deg
    if auto_orient_apose and sy0 > sx0 * 1.15:
        total_yaw += 90.0

    if abs(total_yaw) > 0.01:
        obj.rotation_euler = (0.0, 0.0, math.radians(total_yaw))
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

    for poly in obj.data.polygons:
        poly.use_smooth = True

    bbox2 = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
    return Vector((
        max(v.x for v in bbox2) - min(v.x for v in bbox2),
        max(v.y for v in bbox2) - min(v.y for v in bbox2),
        max(v.z for v in bbox2) - min(v.z for v in bbox2),
    ))


def decimate_for_mobile(obj: bpy.types.Object, target_tris: int) -> None:
    # Weld duplicate vertices from marching-cubes / surface-net so decimate & smooth normals work cleanly!
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.0008)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(obj.data)
    bm.free()

    cur_tris = sum(max(1, len(p.vertices) - 2) for p in obj.data.polygons)
    if cur_tris <= target_tris:
        print(f"Mesh {obj.name}: {cur_tris} tris, {len(obj.data.vertices)} verts (within budget {target_tris})")
        return
    ratio = max(0.03, float(target_tris) / float(cur_tris))
    mod = obj.modifiers.new(name="MobileDecimate", type="DECIMATE")
    mod.ratio = ratio
    mod.use_collapse_triangulate = True
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.modifier_apply(modifier=mod.name)
    obj.select_set(False)

    # Purge any loose vertices left behind
    bm2 = bmesh.new()
    bm2.from_mesh(obj.data)
    loose = [v for v in bm2.verts if not v.link_faces]
    if loose:
        bmesh.ops.delete(bm2, geom=loose, context="VERTS")
    bm2.to_mesh(obj.data)
    bm2.free()
    obj.data.validate(clean_customdata=False)
    for poly in obj.data.polygons:
        poly.use_smooth = True

    new_tris = sum(max(1, len(p.vertices) - 2) for p in obj.data.polygons)
    print(f"Decimated {obj.name}: {cur_tris} -> {new_tris} tris ({len(obj.data.vertices)} welded verts)")


def compute_ref_foreground_bbox_and_maps(ref_path: str, is_husk: bool, is_metal: bool, out_dir: str, stem: str):
    """
    Loads studio render, computes exact foreground UV bounding box via border flood-fill,
    dilates edge colors slightly into background so UV projection never hits grey halo,
    and writes projected Albedo + Normal + Roughness (+ Cyan Emission for Husk).
    """
    os.makedirs(out_dir, exist_ok=True)
    img = bpy.data.images.load(ref_path, check_existing=False)
    size = 1024
    if img.size[0] != size or img.size[1] != size:
        img.scale(size, size)
    buf = np.empty(size * size * 4, dtype=np.float32)
    img.pixels.foreach_get(buf)
    bpy.data.images.remove(img)
    rgba = np.flipud(buf.reshape((size, size, 4))).copy()
    rgb = rgba[:, :, :3]

    corners = np.concatenate([
        rgb[0:16, 0:16].reshape(-1, 3),
        rgb[0:16, size - 16 : size].reshape(-1, 3),
        rgb[size - 16 : size, 0:16].reshape(-1, 3),
        rgb[size - 16 : size, size - 16 : size].reshape(-1, 3),
    ], axis=0)
    bg_col = np.median(corners, axis=0)
    dist = np.linalg.norm(rgb - bg_col[None, None, :], axis=2)
    sat = np.max(rgb, axis=2) - np.min(rgb, axis=2)
    cand = (dist < 0.085) & (sat < 0.065)

    bg_mask = np.zeros((size, size), dtype=bool)
    q = collections.deque()
    for x in range(size):
        if cand[0, x]:
            bg_mask[0, x] = True
            q.append((0, x))
        if cand[size - 1, x]:
            bg_mask[size - 1, x] = True
            q.append((size - 1, x))
    for y in range(1, size - 1):
        if cand[y, 0]:
            bg_mask[y, 0] = True
            q.append((y, 0))
        if cand[y, size - 1]:
            bg_mask[y, size - 1] = True
            q.append((y, size - 1))
    while q:
        cy, cx = q.popleft()
        for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
            if 0 <= ny < size and 0 <= nx < size and not bg_mask[ny, nx] and cand[ny, nx]:
                bg_mask[ny, nx] = True
                q.append((ny, nx))

    # Also mask enclosed neutral studio-grey pockets (between thighs / fingers / armpits)
    # so UV projection NEVER bleeds white studio background onto inner thighs or hands!
    lum_full = 0.299 * rgb[:, :, 0] + 0.587 * rgb[:, :, 1] + 0.114 * rgb[:, :, 2]
    studio_pocket = (dist < 0.14) & (sat < 0.055) & (lum_full > 0.68)
    bg_mask = bg_mask | studio_pocket
    # Erode foreground 2px so edge anti-aliasing halo is replaced by clean garment color during dilation
    fg = ~bg_mask
    fg_eroded = fg.copy()
    for _ in range(2):
        f_pad = np.pad(fg_eroded, 1, mode="constant", constant_values=False)
        fg_eroded = f_pad[1:-1, 1:-1] & f_pad[:-2, 1:-1] & f_pad[2:, 1:-1] & f_pad[1:-1, :-2] & f_pad[1:-1, 2:]
    ys, xs = np.where(fg)
    y0, y1 = int(ys.min()), int(ys.max())
    x0, x1 = int(xs.min()), int(xs.max())

    # Dilate foreground colors outward 22px into background & inner-thigh pockets!
    filled = rgb.copy()
    valid = fg_eroded.copy()
    for _ in range(22):
        need = ~valid
        if not need.any():
            break
        acc = np.zeros_like(filled)
        cnt = np.zeros((size, size), dtype=np.float32)
        for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
            shifted_v = np.roll(np.roll(valid, dy, axis=0), dx, axis=1)
            shifted_c = np.roll(np.roll(filled, dy, axis=0), dx, axis=1)
            acc += shifted_c * shifted_v[:, :, None]
            cnt += shifted_v.astype(np.float32)
        upd = need & (cnt > 0.5)
        filled[upd] = acc[upd] / cnt[upd, None]
        valid[upd] = True

    # Crop cleanly to exact foreground bounding box (with 2px margin) and resize to 1024x1024
    crop = filled[y0 : y1 + 1, x0 : x1 + 1]
    if is_husk:
        # Deepen crevice contrast so dark eye sockets, rib hollows, and limestone cracks look grim and menacing!
        crop = np.clip(np.power(np.clip(crop, 0.0, 1.0), 1.24) * 0.88, 0.0, 1.0)
    ch, cw, _ = crop.shape
    crop_rgba = np.ones((ch, cw, 4), dtype=np.float32)
    crop_rgba[:, :, :3] = crop

    def save_arr(arr4, path, non_color=False):
        h_, w_, _ = arr4.shape
        im = bpy.data.images.new(os.path.basename(path), width=w_, height=h_, alpha=True)
        if non_color:
            im.colorspace_settings.name = "Non-Color"
        im.pixels.foreach_set(np.flipud(np.clip(arr4, 0.0, 1.0)).astype(np.float32).ravel())
        im.scale(1024, 1024)
        im.filepath_raw = path
        im.file_format = "PNG"
        im.save()
        bpy.data.images.remove(im)

    albedo_path = os.path.join(out_dir, f"{stem}_proj_albedo.png")
    normal_path = os.path.join(out_dir, f"{stem}_proj_normal.png")
    rough_path = os.path.join(out_dir, f"{stem}_proj_roughness.png")
    em_path = os.path.join(out_dir, f"{stem}_proj_emission.png") if is_husk else ""

    save_arr(crop_rgba, albedo_path)

    # Synthesize micro-detail normal & roughness from projected artwork luminance
    lum = 0.299 * crop[:, :, 0] + 0.587 * crop[:, :, 1] + 0.114 * crop[:, :, 2]
    gx = np.roll(lum, -1, axis=1) - np.roll(lum, 1, axis=1)
    gy = np.roll(lum, -1, axis=0) - np.roll(lum, 1, axis=0)
    nx, ny, nz = -gx * 2.4, gy * 2.4, np.ones_like(lum)
    nl = np.sqrt(nx * nx + ny * ny + nz * nz) + 1e-6
    norm_arr = np.ones((ch, cw, 4), dtype=np.float32)
    norm_arr[:, :, 0] = (nx / nl) * 0.5 + 0.5
    norm_arr[:, :, 1] = (ny / nl) * 0.5 + 0.5
    norm_arr[:, :, 2] = (nz / nl) * 0.5 + 0.5
    save_arr(norm_arr, normal_path, non_color=True)

    r_min, r_max = (0.28, 0.65) if is_metal else (0.56, 0.92)
    inv_l = 1.0 - np.clip((lum - lum.min()) / (lum.max() - lum.min() + 1e-5), 0.0, 1.0)
    r_val = r_min + inv_l * (r_max - r_min)
    rough_arr = np.ones((ch, cw, 4), dtype=np.float32)
    rough_arr[:, :, 0] = r_val
    rough_arr[:, :, 1] = r_val
    rough_arr[:, :, 2] = r_val
    save_arr(rough_arr, rough_path, non_color=True)

    if is_husk:
        r_, g_, b_ = crop[:, :, 0], crop[:, :, 1], crop[:, :, 2]
        fg_crop = fg[y0 : y1 + 1, x0 : x1 + 1]
        cyan = np.clip((np.minimum(g_, b_) - r_ * 1.12) * 4.2, 0.0, 1.0) * fg_crop.astype(np.float32)
        em_arr = np.ones((ch, cw, 4), dtype=np.float32)
        em_arr[:, :, 0] = cyan * 0.30
        em_arr[:, :, 1] = cyan * 0.92
        em_arr[:, :, 2] = cyan * 1.00
        save_arr(em_arr, em_path)

    return albedo_path, normal_path, rough_path, em_path


def project_front_back_uv_and_material(obj: bpy.types.Object, ref_path: str, is_husk: bool, is_metal: bool, stem: str) -> None:
    """Maps normalized mesh (X, Z) directly onto the tight-cropped reference texture!"""
    mesh = obj.data
    bbox = [Vector(c) for c in obj.bound_box]
    min_x, max_x = min(v.x for v in bbox), max(v.x for v in bbox)
    min_z, max_z = min(v.z for v in bbox), max(v.z for v in bbox)
    span_x = max(1e-4, max_x - min_x)
    span_z = max(1e-4, max_z - min_z)

    bm = bmesh.new()
    bm.from_mesh(mesh)
    uv_layer = bm.loops.layers.uv.verify()
    for face in bm.faces:
        for loop in face.loops:
            co = loop.vert.co
            u = (co.x - min_x) / span_x
            v = (co.z - min_z) / span_z
            loop[uv_layer].uv = (max(0.005, min(0.995, u)), max(0.005, min(0.995, v)))
    bm.to_mesh(mesh)
    bm.free()

    tmp_tex_dir = os.path.join(os.path.dirname(os.path.dirname(SCRIPT_DIR)), "docs", "models_raw", "proj_tex")
    alb_p, norm_p, rough_p, em_p = compute_ref_foreground_bbox_and_maps(ref_path, is_husk, is_metal, tmp_tex_dir, stem)

    mat = bpy.data.materials.new(name=f"{stem}_ProjectedPBR")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Metallic"].default_value = 0.45 if is_metal else 0.05
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    def add_tex(path, non_color=False):
        n = nt.nodes.new("ShaderNodeTexImage")
        im = bpy.data.images.load(path, check_existing=False)
        if non_color:
            im.colorspace_settings.name = "Non-Color"
        im.pack()
        n.image = im
        return n

    nt.links.new(add_tex(alb_p).outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(add_tex(rough_p, True).outputs["Color"], bsdf.inputs["Roughness"])

    nmap = nt.nodes.new("ShaderNodeNormalMap")
    nmap.inputs["Strength"].default_value = 0.75
    nt.links.new(add_tex(norm_p, True).outputs["Color"], nmap.inputs["Color"])
    nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])

    if em_p:
        nt.links.new(add_tex(em_p).outputs["Color"], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = 5.5

    obj.data.materials.clear()
    obj.data.materials.append(mat)


def build_apose_rig(size: Vector, is_husk: bool = False) -> bpy.types.Object:
    h = size.z
    hw = size.x * 0.5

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
    chest_z = h * 0.77
    neck_z = h * 0.83
    shoulder_x = min(hw * 0.36, h * 0.19)
    elbow_x = hw * 0.62
    hand_x = hw * 0.88
    elbow_z = h * 0.62
    hand_z = h * 0.47 if not is_husk else h * 0.43
    hip_x = h * 0.095
    knee_z = h * 0.27

    b("root", (0, 0, 0), (0, 0, h * 0.12))
    b("pelvis", (0, 0, pelvis_z), (0, 0, pelvis_z + h * 0.09), "root")
    b("torso", (0, 0, pelvis_z + h * 0.09), (0, 0, chest_z), "pelvis")
    b("head", (0, 0, neck_z), (0, 0, h * 0.98), "torso")
    b("lantern", (-shoulder_x * 0.95, 0.06, pelvis_z), (-shoulder_x * 1.05, 0.06, pelvis_z - h * 0.16), "pelvis")

    b("upper_arm_l", (-shoulder_x, 0, chest_z), (-elbow_x, 0, elbow_z), "torso")
    b("forearm_l", (-elbow_x, 0, elbow_z), (-hand_x, -h * 0.02, hand_z), "upper_arm_l")

    b("upper_arm_r", (shoulder_x, 0, chest_z), (elbow_x, 0, elbow_z), "torso")
    b("forearm_r", (elbow_x, 0, elbow_z), (hand_x, -h * 0.02, hand_z), "upper_arm_r")
    b("weapon", (hand_x, -h * 0.02, hand_z), (hand_x, -h * 0.28, hand_z + h * 0.12), "forearm_r")

    b("thigh_l", (-hip_x, 0, pelvis_z - h * 0.02), (-hip_x * 1.10, 0, knee_z), "pelvis")
    b("shin_l", (-hip_x * 1.10, 0, knee_z), (-hip_x * 1.10, 0, h * 0.03), "thigh_l")

    b("thigh_r", (hip_x, 0, pelvis_z - h * 0.02), (hip_x * 1.10, 0, knee_z), "pelvis")
    b("shin_r", (hip_x * 1.10, 0, knee_z), (hip_x * 1.10, 0, h * 0.03), "thigh_r")

    bpy.ops.object.mode_set(mode="OBJECT")
    return arm_obj


def auto_skin_mesh(mesh_obj: bpy.types.Object, arm_obj: bpy.types.Object) -> None:
    mesh_obj.vertex_groups.clear()
    bones = [b for b in arm_obj.data.bones if b.name not in ("root", "weapon", "lantern")]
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
        inv = [(1.0 / ((d + 0.035) ** 2.6), bn) for d, bn in top]
        total = sum(w for w, _ in inv)
        for w, bn in inv:
            vgs[bn].add([v.index], w / total, "REPLACE")

    if not any(m.type == "ARMATURE" for m in mesh_obj.modifiers):
        mod = mesh_obj.modifiers.new(name="Armature", type="ARMATURE")
        mod.object = arm_obj
    mesh_obj.parent = arm_obj
    print(f"Smooth distance skinning applied to {len(mesh_obj.data.vertices)} verts")


def attach_hip_lantern(arm: bpy.types.Object) -> None:
    lb = arm.data.bones["lantern"]
    lx, ly, lz = lb.tail_local.x, lb.tail_local.y, lb.tail_local.z + 0.05
    tex_dir = os.path.join(os.path.dirname(os.path.dirname(SCRIPT_DIR)), "game", "assets", "textures")
    mat_iron = load_pbr_material("LanternIron", tex_dir, base_color=(0.18, 0.16, 0.14, 1.0), metallic=0.8, roughness=0.45)
    mat_glow = load_pbr_material("LanternGlow", tex_dir, base_color=(1.0, 0.80, 0.36, 1.0), emission_color=(1.0, 0.65, 0.18, 1.0), emission_strength=7.5)

    for obj in [
        make_lofted_profile("HipLanternCore", [(lz - 0.06, 0.045, 0.045), (lz + 0.02, 0.065, 0.065), (lz + 0.09, 0.055, 0.055)], segments=10, mat=mat_glow),
        make_lofted_profile("HipLanternCap", [(lz + 0.09, 0.09, 0.09), (lz + 0.16, 0.025, 0.025)], segments=8, mat=mat_iron),
        make_lofted_profile("HipLanternBase", [(lz - 0.11, 0.05, 0.05), (lz - 0.06, 0.085, 0.085)], segments=8, mat=mat_iron),
    ]:
        obj.location = Vector((lx, ly, 0.0))
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        bpy.ops.object.transform_apply(location=True)
        obj.select_set(False)
        bind_mesh_to_bone(obj, arm, "lantern")


def apply_delver_animations(arm: bpy.types.Object) -> None:
    add_pose_action(arm, "Idle", 40, {
        1:  {"torso": {"rot": (4, 0, 0)},  "upper_arm_l": {"rot": (12, 0, -24)}, "upper_arm_r": {"rot": (18, 0, 22)}, "forearm_r": {"rot": (-28, 0, 0)}, "lantern": {"rot": (0, 4, 0)}},
        20: {"torso": {"rot": (8, 0, 0)},  "upper_arm_l": {"rot": (15, 0, -26)}, "upper_arm_r": {"rot": (22, 0, 24)}, "forearm_r": {"rot": (-24, 0, 0)}, "lantern": {"rot": (0, -5, 0)}},
        40: {"torso": {"rot": (4, 0, 0)},  "upper_arm_l": {"rot": (12, 0, -24)}, "upper_arm_r": {"rot": (18, 0, 22)}, "forearm_r": {"rot": (-28, 0, 0)}, "lantern": {"rot": (0, 4, 0)}},
    })
    add_pose_action(arm, "Run", 20, {
        1:  {"pelvis": {"loc": (0, 0, -0.04)}, "torso": {"rot": (15, 0, -8)}, "thigh_l": {"rot": (-34, 0, 0)}, "shin_l": {"rot": (16, 0, 0)}, "thigh_r": {"rot": (30, 0, 0)},  "shin_r": {"rot": (22, 0, 0)}, "upper_arm_l": {"rot": (28, 0, -26)}, "upper_arm_r": {"rot": (-14, 0, 24)}, "lantern": {"rot": (10, -10, 0)}},
        6:  {"pelvis": {"loc": (0, 0, 0.04)},  "torso": {"rot": (12, 0, 0)},  "thigh_l": {"rot": (-4, 0, 0)},  "shin_l": {"rot": (8, 0, 0)},  "thigh_r": {"rot": (4, 0, 0)},   "shin_r": {"rot": (34, 0, 0)}},
        11: {"pelvis": {"loc": (0, 0, -0.04)}, "torso": {"rot": (15, 0, 8)},  "thigh_l": {"rot": (30, 0, 0)},  "shin_l": {"rot": (22, 0, 0)}, "thigh_r": {"rot": (-34, 0, 0)}, "shin_r": {"rot": (16, 0, 0)}, "upper_arm_l": {"rot": (-18, 0, -26)}, "upper_arm_r": {"rot": (22, 0, 24)}, "lantern": {"rot": (10, 10, 0)}},
        16: {"pelvis": {"loc": (0, 0, 0.04)},  "torso": {"rot": (12, 0, 0)},  "thigh_l": {"rot": (4, 0, 0)},   "shin_l": {"rot": (34, 0, 0)}, "thigh_r": {"rot": (-4, 0, 0)},  "shin_r": {"rot": (8, 0, 0)}},
        20: {"pelvis": {"loc": (0, 0, -0.04)}, "torso": {"rot": (15, 0, -8)}, "thigh_l": {"rot": (-34, 0, 0)}, "shin_l": {"rot": (16, 0, 0)}, "thigh_r": {"rot": (30, 0, 0)},  "shin_r": {"rot": (22, 0, 0)}, "upper_arm_l": {"rot": (28, 0, -26)}, "upper_arm_r": {"rot": (-14, 0, 24)}, "lantern": {"rot": (10, -10, 0)}},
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
    size = normalize_mesh(mesh_obj, args.height, args.yaw_offset, auto_orient_apose=(args.preset != "prop"))
    decimate_for_mobile(mesh_obj, args.target_tris)

    if args.ref_image and os.path.isfile(args.ref_image):
        project_front_back_uv_and_material(
            mesh_obj,
            args.ref_image,
            is_husk=(args.preset == "husk"),
            is_metal=(args.preset == "delver"),
            stem=args.preset,
        )

    if args.preset in ("delver", "husk"):
        arm = build_apose_rig(size, is_husk=(args.preset == "husk"))
        auto_skin_mesh(mesh_obj, arm)

        if args.preset == "delver":
            attach_hip_lantern(arm)
            if args.weapon_glb and os.path.isfile(args.weapon_glb):
                weap = import_and_join_meshes(args.weapon_glb, "WeaponMesh")
                normalize_mesh(weap, 1.55, 0.0, auto_orient_apose=False)
                decimate_for_mobile(weap, 3500)
                if args.weapon_ref and os.path.isfile(args.weapon_ref):
                    project_front_back_uv_and_material(weap, args.weapon_ref, False, True, "pickhammer")
                wb = arm.data.bones["weapon"]
                weap.location = wb.head_local + Vector((0.0, -0.14, -0.32))
                weap.rotation_euler = (math.radians(52.0), 0.0, math.radians(90.0))
                bpy.context.view_layer.objects.active = weap
                weap.select_set(True)
                bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
                weap.select_set(False)
                bind_mesh_to_bone(weap, arm, "weapon")
            apply_delver_animations(arm)
        else:
            apply_husk_animations(arm)

    export_glb(args.output)


if __name__ == "__main__":
    main()
