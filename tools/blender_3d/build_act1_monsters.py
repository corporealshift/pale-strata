#!/usr/bin/env python3
"""
Rigs, PBR-projects, and animates our 4 new Act I Hunyuan3D-2.1 monsters for Godot 4 Forward Mobile:
  1. salt_skitterer.glb  (low 6-legged pale-limestone scarab with glowing turquoise seams)
  2. cistern_wraith.glb  (floating tattered limestone groundwater phantom with pale-cyan mist)
  3. choir_cantor.glb    (tall hooded stone-choir priest with pale-violet crystal censer-staff)
  4. kiln_hound.glb      (heavy bronze-and-shale furnace hound with molten orange-amber ribs)

Run via:
    blender --background --python tools/blender_3d/build_act1_monsters.py
"""

import collections
import math
import os
import sys
import numpy as np
import bpy
import bmesh
from mathutils import Vector

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(SCRIPT_DIR))
sys.path.insert(0, SCRIPT_DIR)

from common import reset_scene, add_pose_action, export_glb

ARTIFACT_DIR = "/home/kyle/.gemini/antigravity/brain/9e01bc95-5351-4a9b-a6f9-9f9d2a575fc0"
RAW_DIR = os.path.join(ROOT, "docs", "models_raw")
OUT_DIR = os.path.join(ROOT, "game", "assets", "models")
TEX_TMP = "/tmp/ps_act1_monster_tex"

MONSTERS = [
    {
        "id": "salt_skitterer",
        "raw_glb": os.path.join(RAW_DIR, "salt_skitterer_raw.glb"),
        "ref_img": os.path.join(ARTIFACT_DIR, "salt_skitterer_ref_1798475120594.jpg"),
        "out_glb": os.path.join(OUT_DIR, "salt_skitterer.glb"),
        "height": 0.92,
        "target_tris": 9000,
        "rig_type": "quadruped",
        "emission_mode": "cyan",
        "is_metal": False,
        "proj_angle_deg": 28.0,
    },
    {
        "id": "cistern_wraith",
        "raw_glb": os.path.join(RAW_DIR, "cistern_wraith_raw.glb"),
        "ref_img": os.path.join(ARTIFACT_DIR, "cistern_wraith_reference_1798475122208.jpg"),
        "out_glb": os.path.join(OUT_DIR, "cistern_wraith.glb"),
        "height": 2.05,
        "target_tris": 9500,
        "rig_type": "wraith",
        "emission_mode": "cyan",
        "is_metal": False,
        "proj_angle_deg": 0.0,
    },
    {
        "id": "choir_cantor",
        "raw_glb": os.path.join(RAW_DIR, "choir_cantor_raw.glb"),
        "ref_img": os.path.join(ARTIFACT_DIR, "choir_cantor_reference_1798475131213.jpg"),
        "out_glb": os.path.join(OUT_DIR, "choir_cantor.glb"),
        "height": 2.15,
        "target_tris": 10000,
        "rig_type": "priest",
        "emission_mode": "violet",
        "is_metal": False,
        "proj_angle_deg": 0.0,
    },
    {
        "id": "kiln_hound",
        "raw_glb": os.path.join(RAW_DIR, "kiln_hound_raw.glb"),
        "ref_img": os.path.join(ARTIFACT_DIR, "kiln_hound_ref_1798475132243.jpg"),
        "out_glb": os.path.join(OUT_DIR, "kiln_hound.glb"),
        "height": 1.32,
        "target_tris": 9500,
        "rig_type": "quadruped",
        "emission_mode": "amber",
        "is_metal": True,
        "proj_angle_deg": 28.0,
    },
]


def import_and_join(filepath: str, name: str) -> bpy.types.Object:
    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=filepath)
    imported = [o for o in bpy.context.scene.objects if o not in before]
    meshes = [o for o in imported if o.type == "MESH"]
    if not meshes:
        raise RuntimeError(f"No mesh objects in {filepath}")
    bpy.ops.object.select_all(action="DESELECT")
    for m in meshes:
        m.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if len(meshes) > 1:
        bpy.ops.object.join()
    obj = bpy.context.active_object
    obj.name = name
    for o in imported:
        if o != obj and o.name in bpy.data.objects:
            bpy.data.objects.remove(o, do_unlink=True)
    return obj


def normalize_mesh(obj: bpy.types.Object, target_height: float, rig_type: str) -> Vector:
    # For hovering wraiths, trim any thin circular pedestal Hunyuan3D placed under the hem
    if rig_type == "wraith":
        bm_w = bmesh.new()
        bm_w.from_mesh(obj.data)
        zs = [v.co.z for v in bm_w.verts]
        if zs:
            zmin, zmax = min(zs), max(zs)
            cut_z = zmin + (zmax - zmin) * 0.085
            base_verts = [v for v in bm_w.verts if v.co.z < cut_z]
            if base_verts and len(base_verts) < len(bm_w.verts) * 0.35:
                bmesh.ops.delete(bm_w, geom=base_verts, context="VERTS")
        bm_w.to_mesh(obj.data)
        bm_w.free()
        obj.data.update()

    bbox0 = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
    sx0 = max(v.x for v in bbox0) - min(v.x for v in bbox0)
    sy0 = max(v.y for v in bbox0) - min(v.y for v in bbox0)
    # Quadrupeds should be longer along Y (head toward -Y, tail toward +Y);
    # Humanoids/wraiths should be wider along X (shoulders left-right, facing -Y).
    yaw_deg = 0.0
    if rig_type == "quadruped":
        if sx0 > sy0 * 1.12:
            yaw_deg = 90.0
    else:
        if sy0 > sx0 * 1.15:
            yaw_deg = 90.0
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
    scale = target_height / max(1e-4, size.z)
    cx = (min_v.x + max_v.x) * 0.5
    cy = (min_v.y + max_v.y) * 0.5
    obj.location = Vector((-cx * scale, -cy * scale, -min_v.z * scale))
    obj.scale = Vector((scale, scale, scale))
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    obj.select_set(False)
    for p in obj.data.polygons:
        p.use_smooth = True
    bbox2 = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
    return Vector((
        max(v.x for v in bbox2) - min(v.x for v in bbox2),
        max(v.y for v in bbox2) - min(v.y for v in bbox2),
        max(v.z for v in bbox2) - min(v.z for v in bbox2),
    ))


def decimate_clean(obj: bpy.types.Object, target_tris: int) -> None:
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.0008)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(obj.data)
    bm.free()

    cur_tris = sum(max(1, len(p.vertices) - 2) for p in obj.data.polygons)
    if cur_tris > target_tris:
        mod = obj.modifiers.new("MobileDecimate", "DECIMATE")
        mod.ratio = max(0.03, float(target_tris) / float(cur_tris))
        mod.use_collapse_triangulate = True
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        bpy.ops.object.modifier_apply(modifier=mod.name)
        obj.select_set(False)

    bm2 = bmesh.new()
    bm2.from_mesh(obj.data)
    loose = [v for v in bm2.verts if not v.link_faces]
    if loose:
        bmesh.ops.delete(bm2, geom=loose, context="VERTS")
    bm2.to_mesh(obj.data)
    bm2.free()
    obj.data.validate(clean_customdata=False)
    for p in obj.data.polygons:
        p.use_smooth = True
    new_tris = sum(max(1, len(p.vertices) - 2) for p in obj.data.polygons)
    print(f"  {obj.name}: {cur_tris} -> {new_tris} tris")


def build_pbr_maps(ref_path: str, stem: str, emission_mode: str, is_metal: bool):
    os.makedirs(TEX_TMP, exist_ok=True)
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

    fg = ~bg_mask
    fg_eroded = fg.copy()
    for _ in range(2):
        p = np.pad(fg_eroded, 1, mode="constant", constant_values=False)
        fg_eroded = p[1:-1, 1:-1] & p[:-2, 1:-1] & p[2:, 1:-1] & p[1:-1, :-2] & p[1:-1, 2:]
    ys, xs = np.where(fg)
    y0, y1 = int(ys.min()), int(ys.max())
    x0, x1 = int(xs.min()), int(xs.max())

    filled = rgb.copy()
    valid = fg_eroded.copy()
    for _ in range(24):
        need = ~valid
        if not need.any():
            break
        acc = np.zeros_like(filled)
        cnt = np.zeros((size, size), dtype=np.float32)
        for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
            sv = np.roll(np.roll(valid, dy, axis=0), dx, axis=1)
            sc = np.roll(np.roll(filled, dy, axis=0), dx, axis=1)
            acc += sc * sv[:, :, None]
            cnt += sv.astype(np.float32)
        upd = need & (cnt > 0.5)
        filled[upd] = acc[upd] / cnt[upd, None]
        valid[upd] = True

    crop = filled[y0 : y1 + 1, x0 : x1 + 1]
    crop = np.clip(np.power(np.clip(crop, 0.0, 1.0), 1.12) * 0.96, 0.0, 1.0)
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

    albedo_path = os.path.join(TEX_TMP, f"{stem}_proj_albedo.png")
    normal_path = os.path.join(TEX_TMP, f"{stem}_proj_normal.png")
    rough_path = os.path.join(TEX_TMP, f"{stem}_proj_roughness.png")
    em_path = os.path.join(TEX_TMP, f"{stem}_proj_emission.png")

    save_arr(crop_rgba, albedo_path)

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

    r_min, r_max = (0.30, 0.68) if is_metal else (0.56, 0.90)
    inv_l = 1.0 - np.clip((lum - lum.min()) / (lum.max() - lum.min() + 1e-5), 0.0, 1.0)
    r_val = r_min + inv_l * (r_max - r_min)
    rough_arr = np.ones((ch, cw, 4), dtype=np.float32)
    rough_arr[:, :, 0] = r_val
    rough_arr[:, :, 1] = r_val
    rough_arr[:, :, 2] = r_val
    save_arr(rough_arr, rough_path, non_color=True)

    r_, g_, b_ = crop[:, :, 0], crop[:, :, 1], crop[:, :, 2]
    fg_crop = fg[y0 : y1 + 1, x0 : x1 + 1].astype(np.float32)
    em_arr = np.ones((ch, cw, 4), dtype=np.float32)
    if emission_mode == "cyan":
        mask = np.clip((np.minimum(g_, b_) - r_ * 1.08) * 4.5, 0.0, 1.0) * fg_crop
        em_arr[:, :, 0] = mask * 0.25
        em_arr[:, :, 1] = mask * 0.94
        em_arr[:, :, 2] = mask * 1.00
    elif emission_mode == "violet":
        mask = np.clip((np.minimum(r_, b_) - g_ * 1.02) * 5.0 * (b_ > 0.55), 0.0, 1.0) * fg_crop
        em_arr[:, :, 0] = mask * 0.80
        em_arr[:, :, 1] = mask * 0.48
        em_arr[:, :, 2] = mask * 1.00
    elif emission_mode == "amber":
        mask = np.clip((r_ - b_ * 1.55) * 3.8 * (r_ > 0.55) * (g_ > 0.22), 0.0, 1.0) * fg_crop
        em_arr[:, :, 0] = mask * 1.00
        em_arr[:, :, 1] = mask * 0.52
        em_arr[:, :, 2] = mask * 0.12
    else:
        em_arr[:, :, :3] = 0.0
    save_arr(em_arr, em_path)

    return albedo_path, normal_path, rough_path, em_path


def apply_projected_material(obj: bpy.types.Object, cfg: dict) -> None:
    albedo_p, normal_p, rough_p, em_p = build_pbr_maps(
        cfg["ref_img"], cfg["id"], cfg["emission_mode"], cfg["is_metal"]
    )
    mesh = obj.data
    ang = math.radians(float(cfg.get("proj_angle_deg", 0.0)))
    ca, sa = math.cos(ang), math.sin(ang)

    # Compute projected horizontal & vertical bounds
    u_vals = [v.co.x * ca + v.co.y * sa for v in mesh.vertices]
    z_vals = [v.co.z for v in mesh.vertices]
    u0, u1 = min(u_vals), max(u_vals)
    z0, z1 = min(z_vals), max(z_vals)
    du = max(1e-4, u1 - u0)
    dz = max(1e-4, z1 - z0)

    if not mesh.uv_layers:
        mesh.uv_layers.new(name="UVMap")
    uv_layer = mesh.uv_layers.active.data
    for poly in mesh.polygons:
        for li in poly.loop_indices:
            v = mesh.vertices[mesh.loops[li].vertex_index].co
            u = ((v.x * ca + v.y * sa) - u0) / du
            vv = (v.z - z0) / dz
            uv_layer[li].uv = (max(0.005, min(0.995, u)), max(0.005, min(0.995, vv)))

    mat = bpy.data.materials.new(f"{cfg['id']}_proj")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Metallic"].default_value = 0.52 if cfg["is_metal"] else 0.08
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    def add_tex(path, colorspace="sRGB"):
        t = nt.nodes.new("ShaderNodeTexImage")
        im = bpy.data.images.load(path, check_existing=False)
        im.colorspace_settings.name = colorspace
        t.image = im
        return t

    t_alb = add_tex(albedo_p, "sRGB")
    nt.links.new(t_alb.outputs["Color"], bsdf.inputs["Base Color"])

    t_rgh = add_tex(rough_p, "Non-Color")
    nt.links.new(t_rgh.outputs["Color"], bsdf.inputs["Roughness"])

    t_nrm = add_tex(normal_p, "Non-Color")
    nrm_node = nt.nodes.new("ShaderNodeNormalMap")
    nrm_node.inputs["Strength"].default_value = 0.9
    nt.links.new(t_nrm.outputs["Color"], nrm_node.inputs["Color"])
    nt.links.new(nrm_node.outputs["Normal"], bsdf.inputs["Normal"])

    t_em = add_tex(em_p, "sRGB")
    nt.links.new(t_em.outputs["Color"], bsdf.inputs["Emission Color"])
    bsdf.inputs["Emission Strength"].default_value = 2.6

    obj.data.materials.clear()
    obj.data.materials.append(mat)


def build_rig_and_anims(obj: bpy.types.Object, size: Vector, rig_type: str) -> bpy.types.Object:
    arm_data = bpy.data.armatures.new(f"{obj.name}_Armature")
    arm = bpy.data.objects.new(f"{obj.name}_Rig", arm_data)
    bpy.context.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_data.edit_bones

    h = size.z
    w = size.x
    d = size.y

    def add_bone(name, head, tail, parent=None):
        b = eb.new(name)
        b.head = Vector(head)
        b.tail = Vector(tail)
        if parent is not None:
            b.parent = parent
        return b

    root = add_bone("Root", (0, 0, h * 0.42), (0, 0, h * 0.56))
    if rig_type == "quadruped":
        head = add_bone("Head", (0, -d * 0.16, h * 0.54), (0, -d * 0.44, h * 0.62), root)
        rear = add_bone("Rear", (0, d * 0.12, h * 0.48), (0, d * 0.42, h * 0.44), root)
        add_bone("Leg_FL", (-w * 0.28, -d * 0.18, h * 0.44), (-w * 0.34, -d * 0.22, 0.04), root)
        add_bone("Leg_FR", (w * 0.28, -d * 0.18, h * 0.44), (w * 0.34, -d * 0.22, 0.04), root)
        add_bone("Leg_BL", (-w * 0.28, d * 0.20, h * 0.44), (-w * 0.34, d * 0.24, 0.04), rear)
        add_bone("Leg_BR", (w * 0.28, d * 0.20, h * 0.44), (w * 0.34, d * 0.24, 0.04), rear)
    else:
        spine = add_bone("Spine", (0, 0, h * 0.56), (0, 0, h * 0.78), root)
        add_bone("Head", (0, 0, h * 0.78), (0, 0, h * 0.96), spine)
        add_bone("Arm_L", (-w * 0.22, 0, h * 0.74), (-w * 0.44, -0.10, h * 0.46), spine)
        add_bone("Arm_R", (w * 0.22, 0, h * 0.74), (w * 0.44, -0.10, h * 0.46), spine)
        add_bone("Base_L", (-w * 0.14, 0, h * 0.42), (-w * 0.16, 0, 0.05), root)
        add_bone("Base_R", (w * 0.14, 0, h * 0.42), (w * 0.16, 0, 0.05), root)

    bpy.ops.object.mode_set(mode="OBJECT")

    # Smooth distance-based weights (zero bone-heat failure risk on Hunyuan meshes!)
    obj.parent = arm
    mod = obj.modifiers.new("Armature", "ARMATURE")
    mod.object = arm
    bones_info = []
    for b in arm.data.bones:
        mid = (b.head_local + b.tail_local) * 0.5
        bones_info.append((b.name, mid, obj.vertex_groups.new(name=b.name)))
    for v in obj.data.vertices:
        p = v.co
        weights = []
        for name, mid, vg in bones_info:
            dist = (p - mid).length
            wt = 1.0 / (dist * dist + 0.045)
            weights.append((wt, vg))
        weights.sort(key=lambda x: x[0], reverse=True)
        top = weights[:3]
        tot = sum(x[0] for x in top) + 1e-6
        for wt, vg in top:
            vg.add([v.index], wt / tot, "REPLACE")

    # Bake 5 crisp animation clips: Idle, Walk, Attack, Hit, Death
    if rig_type == "quadruped":
        add_pose_action(arm, "Idle", 30, {
            1: {"Root": ((0, 0, 0.0), (0, 0, 0)), "Head": ((0, 0, 0), (-3, 0, 0))},
            15: {"Root": ((0, 0, 0.025), (2, 0, 0)), "Head": ((0, 0, 0), (5, 4, 0))},
            30: {"Root": ((0, 0, 0.0), (0, 0, 0)), "Head": ((0, 0, 0), (-3, 0, 0))},
        })
        add_pose_action(arm, "Walk", 17, {
            1: {"Root": ((0, 0, 0.0), (0, 0, 3)), "Leg_FL": ((0, 0, 0), (-24, 0, 0)), "Leg_BR": ((0, 0, 0), (-22, 0, 0)), "Leg_FR": ((0, 0, 0), (20, 0, 0)), "Leg_BL": ((0, 0, 0), (18, 0, 0))},
            9: {"Root": ((0, 0, 0.03), (2, 0, -3)), "Leg_FL": ((0, 0, 0), (20, 0, 0)), "Leg_BR": ((0, 0, 0), (18, 0, 0)), "Leg_FR": ((0, 0, 0), (-24, 0, 0)), "Leg_BL": ((0, 0, 0), (-22, 0, 0))},
            17: {"Root": ((0, 0, 0.0), (0, 0, 3)), "Leg_FL": ((0, 0, 0), (-24, 0, 0)), "Leg_BR": ((0, 0, 0), (-22, 0, 0)), "Leg_FR": ((0, 0, 0), (20, 0, 0)), "Leg_BL": ((0, 0, 0), (18, 0, 0))},
        })
        add_pose_action(arm, "Attack", 24, {
            1: {"Root": ((0, 0, 0), (0, 0, 0)), "Head": ((0, 0, 0), (0, 0, 0))},
            8: {"Root": ((0, 0.14, 0.04), (-16, 0, 0)), "Head": ((0, 0, 0), (-18, 0, 0))},
            14: {"Root": ((0, -0.28, 0.02), (18, 0, 0)), "Head": ((0, 0, 0), (22, 0, 0))},
            24: {"Root": ((0, 0, 0), (0, 0, 0)), "Head": ((0, 0, 0), (0, 0, 0))},
        })
        add_pose_action(arm, "Hit", 12, {
            1: {"Root": ((0, 0, 0), (0, 0, 0))},
            5: {"Root": ((0, 0.10, 0.02), (-14, 0, 8))},
            12: {"Root": ((0, 0, 0), (0, 0, 0))},
        })
        add_pose_action(arm, "Death", 20, {
            1: {"Root": ((0, 0, 0), (0, 0, 0))},
            10: {"Root": ((0, 0.05, -0.10), (-12, 0, 35))},
            20: {"Root": ((0, 0.08, -h * 0.36), (-18, 0, 82))},
        })
    else:
        hover = 0.08 if rig_type == "wraith" else 0.0
        add_pose_action(arm, "Idle", 36, {
            1: {"Root": ((0, 0, hover), (0, 0, 0)), "Spine": ((0, 0, 0), (0, 0, 0)), "Arm_L": ((0, 0, 0), (4, 0, 4)), "Arm_R": ((0, 0, 0), (4, 0, -4))},
            18: {"Root": ((0, 0, hover + 0.06), (2, 0, 0)), "Spine": ((0, 0, 0), (3, 0, 0)), "Arm_L": ((0, 0, 0), (-6, 0, 8)), "Arm_R": ((0, 0, 0), (-6, 0, -8))},
            36: {"Root": ((0, 0, hover), (0, 0, 0)), "Spine": ((0, 0, 0), (0, 0, 0)), "Arm_L": ((0, 0, 0), (4, 0, 4)), "Arm_R": ((0, 0, 0), (4, 0, -4))},
        })
        add_pose_action(arm, "Walk", 24, {
            1: {"Root": ((0, 0, hover), (6, 0, 3)), "Base_L": ((0, 0, 0), (-16, 0, 0)), "Base_R": ((0, 0, 0), (16, 0, 0)), "Arm_L": ((0, 0, 0), (12, 0, 4)), "Arm_R": ((0, 0, 0), (-12, 0, -4))},
            12: {"Root": ((0, 0, hover + 0.05), (6, 0, -3)), "Base_L": ((0, 0, 0), (16, 0, 0)), "Base_R": ((0, 0, 0), (-16, 0, 0)), "Arm_L": ((0, 0, 0), (-12, 0, 4)), "Arm_R": ((0, 0, 0), (12, 0, -4))},
            24: {"Root": ((0, 0, hover), (6, 0, 3)), "Base_L": ((0, 0, 0), (-16, 0, 0)), "Base_R": ((0, 0, 0), (16, 0, 0)), "Arm_L": ((0, 0, 0), (12, 0, 4)), "Arm_R": ((0, 0, 0), (-12, 0, -4))},
        })
        add_pose_action(arm, "Attack", 26, {
            1: {"Spine": ((0, 0, 0), (0, 0, 0)), "Arm_L": ((0, 0, 0), (0, 0, 0)), "Arm_R": ((0, 0, 0), (0, 0, 0))},
            9: {"Spine": ((0, 0, 0), (-14, 0, 0)), "Arm_L": ((0, 0, 0), (-45, 0, 18)), "Arm_R": ((0, 0, 0), (-55, 0, -18))},
            16: {"Spine": ((0, 0, 0), (18, 0, 0)), "Arm_L": ((0, 0, 0), (32, 0, -10)), "Arm_R": ((0, 0, 0), (36, 0, 10))},
            26: {"Spine": ((0, 0, 0), (0, 0, 0)), "Arm_L": ((0, 0, 0), (0, 0, 0)), "Arm_R": ((0, 0, 0), (0, 0, 0))},
        })
        add_pose_action(arm, "Hit", 12, {
            1: {"Spine": ((0, 0, 0), (0, 0, 0))},
            5: {"Spine": ((0, 0, 0), (-18, 0, 10))},
            12: {"Spine": ((0, 0, 0), (0, 0, 0))},
        })
        add_pose_action(arm, "Death", 22, {
            1: {"Root": ((0, 0, hover), (0, 0, 0))},
            10: {"Root": ((0, 0.12, -0.20), (-32, 0, 18))},
            22: {"Root": ((0, 0.25, -h * 0.44), (-78, 0, 32))},
        })

    return arm


def main():
    for cfg in MONSTERS:
        if not os.path.exists(cfg["raw_glb"]):
            print(f"SKIP {cfg['id']}: missing {cfg['raw_glb']}")
            continue
        print(f"=== Building {cfg['id']} ===")
        reset_scene()
        obj = import_and_join(cfg["raw_glb"], cfg["id"])
        size = normalize_mesh(obj, cfg["height"], cfg["rig_type"])
        decimate_clean(obj, cfg["target_tris"])
        apply_projected_material(obj, cfg)
        build_rig_and_anims(obj, size, cfg["rig_type"])
        export_glb(cfg["out_glb"])
        print(f"  Exported -> {cfg['out_glb']}")


if __name__ == "__main__":
    main()
