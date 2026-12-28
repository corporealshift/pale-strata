#!/usr/bin/env python3
"""
Rigs, PBR-projects, and animates 4 unique Act I Bosses for Godot 4 Forward Mobile:
  1. arch_calcinator.glb    (Hunyuan3D-2.1 — Gothic limestone cathedral titan, cyan crystal ribcage)
  2. drowned_regulator.glb  (Hunyuan3D-2.1 — Verdigris-bronze diving colossus, spoked sluice wheel)
  3. slag_colossus.glb      (Hunyuan3D-2.1 — Horned furnace juggernaut, twin chimneys & molten grate)
  4. choir_sovereign.glb    (Hunyuan3D-2.1 base + sculpted cathedral seraph halo, bronze bells,
                             marble wing-mantles & floating amethyst reliquary crown)

Run via:
    blender --background --python tools/blender_3d/build_act1_bosses.py
"""

import collections
import math
import os
import sys
import numpy as np
import bpy
import bmesh
from mathutils import Vector, Matrix

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(SCRIPT_DIR))
sys.path.insert(0, SCRIPT_DIR)

from common import reset_scene, add_pose_action, export_glb

ARTIFACT_DIR = "/home/kyle/.gemini/antigravity/brain/9e01bc95-5351-4a9b-a6f9-9f9d2a575fc0"
RAW_DIR = os.path.join(ROOT, "docs", "models_raw")
OUT_DIR = os.path.join(ROOT, "game", "assets", "models")
TEX_TMP = "/tmp/ps_act1_boss_tex"

BOSSES = [
    {
        "id": "arch_calcinator",
        "raw_glb": os.path.join(RAW_DIR, "arch_calcinator_raw.glb"),
        "ref_img": os.path.join(ARTIFACT_DIR, "arch_calcinator_ref_1798485772993.jpg"),
        "out_glb": os.path.join(OUT_DIR, "arch_calcinator.glb"),
        "height": 3.55,
        "target_tris": 13000,
        "emission_mode": "cyan",
        "is_metal": False,
        "hover": 0.0,
        "seraph_augment": False,
    },
    {
        "id": "drowned_regulator",
        "raw_glb": os.path.join(RAW_DIR, "drowned_regulator_raw.glb"),
        "ref_img": os.path.join(ARTIFACT_DIR, "drowned_regulator_reference_1798485773646.jpg"),
        "out_glb": os.path.join(OUT_DIR, "drowned_regulator.glb"),
        "height": 3.30,
        "target_tris": 13000,
        "emission_mode": "cyan",
        "is_metal": True,
        "hover": 0.0,
        "seraph_augment": False,
    },
    {
        "id": "slag_colossus",
        "raw_glb": os.path.join(RAW_DIR, "slag_colossus_raw.glb"),
        "ref_img": os.path.join(ARTIFACT_DIR, "slag_colossus_reference_1798485774627.jpg"),
        "out_glb": os.path.join(OUT_DIR, "slag_colossus.glb"),
        "height": 3.40,
        "target_tris": 13000,
        "emission_mode": "amber",
        "is_metal": True,
        "hover": 0.0,
        "seraph_augment": False,
    },
    {
        "id": "choir_sovereign",
        "raw_glb": os.path.join(RAW_DIR, "choir_cantor_raw.glb"),
        "ref_img": os.path.join(ARTIFACT_DIR, "choir_cantor_reference_1798475131213.jpg"),
        "out_glb": os.path.join(OUT_DIR, "choir_sovereign.glb"),
        "height": 3.20,
        "target_tris": 10000,
        "emission_mode": "violet",
        "is_metal": False,
        "hover": 0.22,
        "seraph_augment": True,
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


def normalize_boss(obj: bpy.types.Object, target_height: float, hover_lift: float = 0.0) -> Vector:
    bbox0 = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
    sx0 = max(v.x for v in bbox0) - min(v.x for v in bbox0)
    sy0 = max(v.y for v in bbox0) - min(v.y for v in bbox0)
    if sy0 > sx0 * 1.15:
        obj.rotation_euler = (0.0, 0.0, math.radians(90.0))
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
    obj.location = Vector((-cx * scale, -cy * scale, -min_v.z * scale + hover_lift))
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
    is_white_studio = float(np.mean(bg_col)) > 0.85
    cand = (dist < (0.18 if is_white_studio else 0.095)) & (sat < (0.09 if is_white_studio else 0.075))

    bg_mask = np.zeros((size, size), dtype=bool)
    q = collections.deque()
    for x in range(size):
        for y in (0, size - 1):
            if cand[y, x] and not bg_mask[y, x]:
                bg_mask[y, x] = True
                q.append((y, x))
    for y in range(1, size - 1):
        for x in (0, size - 1):
            if cand[y, x] and not bg_mask[y, x]:
                bg_mask[y, x] = True
                q.append((y, x))
    while q:
        cy, cx = q.popleft()
        for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
            if 0 <= ny < size and 0 <= nx < size and not bg_mask[ny, nx] and cand[ny, nx]:
                bg_mask[ny, nx] = True
                q.append((ny, nx))

    # For white-studio renders, also mask enclosed white/light-grey pockets (between weapon shaft
    # & leg, inside sluice wheel spokes, under chimneys) so zero background ever leaks onto geometry!
    if is_white_studio:
        pure_white_pockets = (rgb.min(axis=2) > 0.74) & (sat < 0.065)
        bg_mask |= pure_white_pockets

    fg = ~bg_mask
    fg_eroded = fg.copy()
    erode_iters = 5 if is_white_studio else 2
    for _ in range(erode_iters):
        p = np.pad(fg_eroded, 1, mode="constant", constant_values=False)
        fg_eroded = p[1:-1, 1:-1] & p[:-2, 1:-1] & p[2:, 1:-1] & p[1:-1, :-2] & p[1:-1, 2:]
    ys, xs = np.where(fg)
    y0, y1 = int(ys.min()), int(ys.max())
    x0, x1 = int(xs.min()), int(xs.max())

    # Full outward dilation across the entire cropped bounding box so 0% white background remains
    crop_rgb = rgb[y0 : y1 + 1, x0 : x1 + 1].copy()
    crop_valid = fg_eroded[y0 : y1 + 1, x0 : x1 + 1].copy()
    crop_fg = fg[y0 : y1 + 1, x0 : x1 + 1].copy()
    filled = crop_rgb.copy()
    valid = crop_valid.copy()
    for _ in range(256):
        need = ~valid
        if not need.any():
            break
        acc = np.zeros_like(filled)
        cnt = np.zeros(valid.shape, dtype=np.float32)
        for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
            sv = np.roll(np.roll(valid, dy, axis=0), dx, axis=1)
            sc = np.roll(np.roll(filled, dy, axis=0), dx, axis=1)
            if dy == -1:
                sv[-1, :] = False
            elif dy == 1:
                sv[0, :] = False
            if dx == -1:
                sv[:, -1] = False
            elif dx == 1:
                sv[:, 0] = False
            acc += sc * sv[:, :, None]
            cnt += sv.astype(np.float32)
        upd = need & (cnt > 0.5)
        if not upd.any():
            break
        filled[upd] = acc[upd] / cnt[upd, None]
        valid[upd] = True

    crop = np.clip(np.power(np.clip(filled, 0.0, 1.0), 1.10) * 0.96, 0.0, 1.0)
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
    nx, ny, nz = -gx * 2.5, gy * 2.5, np.ones_like(lum)
    nl = np.sqrt(nx * nx + ny * ny + nz * nz) + 1e-6
    norm_arr = np.ones((ch, cw, 4), dtype=np.float32)
    norm_arr[:, :, 0] = (nx / nl) * 0.5 + 0.5
    norm_arr[:, :, 1] = (ny / nl) * 0.5 + 0.5
    norm_arr[:, :, 2] = (nz / nl) * 0.5 + 0.5
    save_arr(norm_arr, normal_path, non_color=True)

    r_min, r_max = (0.28, 0.66) if is_metal else (0.52, 0.88)
    inv_l = 1.0 - np.clip((lum - lum.min()) / (lum.max() - lum.min() + 1e-5), 0.0, 1.0)
    r_val = r_min + inv_l * (r_max - r_min)
    rough_arr = np.ones((ch, cw, 4), dtype=np.float32)
    rough_arr[:, :, 0] = r_val
    rough_arr[:, :, 1] = r_val
    rough_arr[:, :, 2] = r_val
    save_arr(rough_arr, rough_path, non_color=True)

    r_, g_, b_ = crop[:, :, 0], crop[:, :, 1], crop[:, :, 2]
    fg_crop = crop_fg.astype(np.float32)
    em_arr = np.ones((ch, cw, 4), dtype=np.float32)
    if emission_mode == "cyan":
        mask = np.clip((np.minimum(g_, b_) - r_ * 1.05) * 4.8 * (b_ > 0.42), 0.0, 1.0) * fg_crop
        em_arr[:, :, 0] = mask * 0.22
        em_arr[:, :, 1] = mask * 0.94
        em_arr[:, :, 2] = mask * 1.00
    elif emission_mode == "violet":
        mask = np.clip((np.minimum(r_, b_) - g_ * 1.02) * 5.0 * (b_ > 0.52), 0.0, 1.0) * fg_crop
        em_arr[:, :, 0] = mask * 0.84
        em_arr[:, :, 1] = mask * 0.46
        em_arr[:, :, 2] = mask * 1.00
    elif emission_mode == "amber":
        mask = np.clip((r_ - b_ * 1.50) * 3.8 * (r_ > 0.52) * (g_ > 0.22), 0.0, 1.0) * fg_crop
        em_arr[:, :, 0] = mask * 1.00
        em_arr[:, :, 1] = mask * 0.48
        em_arr[:, :, 2] = mask * 0.10
    else:
        em_arr[:, :, :3] = 0.0
    save_arr(em_arr, em_path)

    return albedo_path, normal_path, rough_path, em_path, crop_fg


def apply_projected_material(obj: bpy.types.Object, cfg: dict) -> None:
    albedo_p, normal_p, rough_p, em_p, crop_fg = build_pbr_maps(
        cfg["ref_img"], cfg["id"], cfg["emission_mode"], cfg["is_metal"]
    )
    mesh = obj.data
    coords = np.array([[v.co.x, v.co.y, v.co.z] for v in mesh.vertices], dtype=np.float32)
    ch, cw = crop_fg.shape
    z0, z1 = float(coords[:, 2].min()), float(coords[:, 2].max())
    dz = max(1e-4, z1 - z0)
    vy = np.clip(((1.0 - (coords[:, 2] - z0) / dz) * (ch - 1)).astype(np.int32), 0, ch - 1)

    # Auto-align horizontal projection yaw (-32..+32 deg) so weapons, chimneys, and limbs
    # match the reference painting silhouette dead-on!
    best_ang = 0.0
    best_score = -1.0
    for deg in range(-32, 34, 2):
        rad = math.radians(deg)
        u_raw = coords[:, 0] * math.cos(rad) + coords[:, 1] * math.sin(rad)
        u0_t, u1_t = float(u_raw.min()), float(u_raw.max())
        vx = np.clip(((u_raw - u0_t) / max(1e-4, u1_t - u0_t) * (cw - 1)).astype(np.int32), 0, cw - 1)
        score = float(crop_fg[vy, vx].mean())
        if score > best_score:
            best_score = score
            best_ang = rad
    print(f"  {cfg['id']}: auto-aligned proj yaw = {math.degrees(best_ang):.1f} deg (silhouette match {best_score*100:.1f}%)")

    ca, sa = math.cos(best_ang), math.sin(best_ang)
    u_vals = coords[:, 0] * ca + coords[:, 1] * sa
    u0, u1 = float(u_vals.min()), float(u_vals.max())
    du = max(1e-4, u1 - u0)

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
    bsdf.inputs["Metallic"].default_value = 0.56 if cfg["is_metal"] else 0.10
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    def add_tex(path, colorspace="sRGB"):
        t = nt.nodes.new("ShaderNodeTexImage")
        im = bpy.data.images.load(path, check_existing=False)
        im.colorspace_settings.name = colorspace
        t.image = im
        return t

    nt.links.new(add_tex(albedo_p, "sRGB").outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(add_tex(rough_p, "Non-Color").outputs["Color"], bsdf.inputs["Roughness"])
    nrm_node = nt.nodes.new("ShaderNodeNormalMap")
    nrm_node.inputs["Strength"].default_value = 0.95
    nt.links.new(add_tex(normal_p, "Non-Color").outputs["Color"], nrm_node.inputs["Color"])
    nt.links.new(nrm_node.outputs["Normal"], bsdf.inputs["Normal"])
    nt.links.new(add_tex(em_p, "sRGB").outputs["Color"], bsdf.inputs["Emission Color"])
    bsdf.inputs["Emission Strength"].default_value = 2.8

    obj.data.materials.clear()
    obj.data.materials.append(mat)


def make_textured_stone_mat(name: str, tint, metallic=0.12, roughness=0.76):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    tex_dir = os.path.join(ROOT, "game", "assets", "textures")
    alb_p = os.path.join(tex_dir, "stone_pillar_albedo.png")
    nrm_p = os.path.join(tex_dir, "stone_pillar_normal.png")
    rgh_p = os.path.join(tex_dir, "stone_pillar_roughness.png")
    if os.path.exists(alb_p):
        t_alb = nt.nodes.new("ShaderNodeTexImage")
        t_alb.image = bpy.data.images.load(alb_p, check_existing=False)
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        mix.blend_type = "MULTIPLY"
        mix.inputs["Factor"].default_value = 1.0
        mix.inputs[7].default_value = (*tint, 1.0)
        nt.links.new(t_alb.outputs["Color"], mix.inputs[6])
        nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])
    else:
        bsdf.inputs["Base Color"].default_value = (*tint, 1.0)
    if os.path.exists(nrm_p):
        t_nrm = nt.nodes.new("ShaderNodeTexImage")
        im_n = bpy.data.images.load(nrm_p, check_existing=False)
        im_n.colorspace_settings.name = "Non-Color"
        t_nrm.image = im_n
        nrm_n = nt.nodes.new("ShaderNodeNormalMap")
        nrm_n.inputs["Strength"].default_value = 1.15
        nt.links.new(t_nrm.outputs["Color"], nrm_n.inputs["Color"])
        nt.links.new(nrm_n.outputs["Normal"], bsdf.inputs["Normal"])
    if os.path.exists(rgh_p):
        t_rgh = nt.nodes.new("ShaderNodeTexImage")
        im_r = bpy.data.images.load(rgh_p, check_existing=False)
        im_r.colorspace_settings.name = "Non-Color"
        t_rgh.image = im_r
        nt.links.new(t_rgh.outputs["Color"], bsdf.inputs["Roughness"])
    return mat


def make_pbr_mat(name: str, color, metallic=0.1, roughness=0.65, emission=None, em_strength=0.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if emission is not None and em_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = em_strength
    return mat


def build_seraph_ornaments(size: Vector) -> list:
    """Adds weathered carved-limestone Gothic Cathedral Seraph wings, slender tarnished-bronze
    spire halo, hanging choir bells, and rich deep-amethyst crystal shards to Choir Sovereign."""
    h = size.z
    m_marble = make_textured_stone_mat("SeraphStone", (0.50, 0.44, 0.58), metallic=0.08, roughness=0.78)
    m_bronze = make_textured_stone_mat("SeraphBronze", (0.58, 0.44, 0.28), metallic=0.76, roughness=0.44)
    m_amethyst = make_pbr_mat(
        "SeraphAmethyst", (0.56, 0.26, 0.88), metallic=0.15, roughness=0.22,
        emission=(0.54, 0.22, 0.90), em_strength=1.45
    )

    parts = []

    def add_mesh(name, bm, mat):
        me = bpy.data.meshes.new(name)
        bm.to_mesh(me)
        bm.free()
        # World-space planar UVs so carved stone texture maps crisply across every rib & blade!
        me.uv_layers.new(name="UVMap")
        uv_l = me.uv_layers.active.data
        for poly in me.polygons:
            poly.use_smooth = True
            for li in poly.loop_indices:
                co = me.vertices[me.loops[li].vertex_index].co
                uv_l[li].uv = (co.x * 0.55 + co.y * 0.35, co.z * 0.55)
        ob = bpy.data.objects.new(name, me)
        ob.data.materials.append(mat)
        bpy.context.collection.objects.link(ob)
        parts.append(ob)
        return ob

    # 1. Slender Burnished-Bronze Cathedral Halo Arch + 9 Carved Radial Spire-Rays behind shoulders
    bm_halo = bmesh.new()
    halo_center = Vector((0.0, 0.34, h * 0.82))
    halo_r = 0.96
    segs = 28
    ring_verts = []
    for i in range(segs):
        a = (i / segs) * math.tau
        ca, sa = math.cos(a), math.sin(a)
        for dr, dy in ((-0.045, -0.032), (0.045, -0.032), (0.045, 0.032), (-0.045, 0.032)):
            r = halo_r + dr
            v = bm_halo.verts.new(halo_center + Vector((ca * r, dy, sa * r)))
            ring_verts.append(v)
    for i in range(segs):
        ni = (i + 1) % segs
        for k in range(4):
            nk = (k + 1) % 4
            bm_halo.faces.new((
                ring_verts[i * 4 + k], ring_verts[ni * 4 + k],
                ring_verts[ni * 4 + nk], ring_verts[i * 4 + nk]
            ))
    for idx in range(9):
        ang = math.radians(-10.0 + idx * 25.0)
        dir_v = Vector((math.cos(ang), 0.0, math.sin(ang)))
        perp_v = Vector((-math.sin(ang), 0.0, math.cos(ang)))
        length = 0.62 if idx % 2 == 0 else 0.38
        base_c = halo_center + dir_v * (halo_r + 0.02)
        tip = base_c + dir_v * length
        b0 = bm_halo.verts.new(base_c - perp_v * 0.055 + Vector((0, -0.028, 0)))
        b1 = bm_halo.verts.new(base_c + perp_v * 0.055 + Vector((0, -0.028, 0)))
        b2 = bm_halo.verts.new(base_c + perp_v * 0.055 + Vector((0, 0.028, 0)))
        b3 = bm_halo.verts.new(base_c - perp_v * 0.055 + Vector((0, 0.028, 0)))
        vt = bm_halo.verts.new(tip)
        bm_halo.faces.new((b0, b1, vt))
        bm_halo.faces.new((b1, b2, vt))
        bm_halo.faces.new((b2, b3, vt))
        bm_halo.faces.new((b3, b0, vt))
        bm_halo.faces.new((b3, b2, b1, b0))
    bmesh.ops.recalc_face_normals(bm_halo, faces=bm_halo.faces[:])
    add_mesh("SeraphHalo", bm_halo, m_bronze)

    # 2. Sweeping Carved Lavender-Limestone Gothic Wing-Blades (tapered, set behind back!)
    bm_wings = bmesh.new()
    for side in (-1.0, 1.0):
        for blade in range(5):
            t = blade / 4.0
            root_p = Vector((side * (0.38 + t * 0.12), 0.36 + t * 0.06, h * (0.72 - t * 0.10)))
            tip_p = Vector((side * (1.72 - t * 0.26), 0.64 + t * 0.12, h * (0.94 - t * 0.18)))
            mid_p = root_p.lerp(tip_p, 0.52) + Vector((0.0, -0.05, 0.16 - t * 0.05))
            w_rad = 0.11 - t * 0.012
            up_v = Vector((0.0, 0.0, w_rad))
            th_v = Vector((0.0, 0.035, 0.0))
            pts = [
                root_p - up_v * 0.5 - th_v, root_p + up_v * 0.5 - th_v,
                root_p + up_v * 0.5 + th_v, root_p - up_v * 0.5 + th_v,
                mid_p - up_v - th_v, mid_p + up_v - th_v,
                mid_p + up_v + th_v, mid_p - up_v + th_v,
            ]
            vs = [bm_wings.verts.new(p) for p in pts]
            vt = bm_wings.verts.new(tip_p)
            for k in range(4):
                nk = (k + 1) % 4
                bm_wings.faces.new((vs[k], vs[nk], vs[4 + nk], vs[4 + k]))
                bm_wings.faces.new((vs[4 + k], vs[4 + nk], vt))
            bm_wings.faces.new((vs[3], vs[2], vs[1], vs[0]))
    bmesh.ops.recalc_face_normals(bm_wings, faces=bm_wings.faces[:])
    add_mesh("SeraphWings", bm_wings, m_marble)

    # 3. 4 Delicate Hanging Burnished-Bronze Choir Bells suspended from the outer Halo arch
    bm_bells = bmesh.new()
    for ang_deg in (-12, 26, 154, 192):
        a = math.radians(ang_deg)
        bc = halo_center + Vector((math.cos(a) * halo_r, -0.02, math.sin(a) * halo_r - 0.16))
        bmesh.ops.create_cone(
            bm_bells, cap_ends=True, cap_tris=False, segments=10,
            radius1=0.105, radius2=0.042, depth=0.22,
            matrix=Matrix.Translation(bc)
        )
    bmesh.ops.recalc_face_normals(bm_bells, faces=bm_bells.faces[:])
    add_mesh("SeraphBells", bm_bells, m_bronze)

    # 4. 5 Faceted Deep-Amethyst Crystal Spires crowning the upper Halo arch
    bm_crys = bmesh.new()
    for ang_deg in (40, 66, 90, 114, 140):
        a = math.radians(ang_deg)
        cp = halo_center + Vector((math.cos(a) * (halo_r - 0.14), -0.05, math.sin(a) * (halo_r - 0.14)))
        bmesh.ops.create_cone(
            bm_crys, cap_ends=True, cap_tris=False, segments=6,
            radius1=0.068, radius2=0.01, depth=0.36,
            matrix=Matrix.Translation(cp) @ Matrix.Rotation(a - math.pi * 0.5, 4, "Y")
        )
    bmesh.ops.recalc_face_normals(bm_crys, faces=bm_crys.faces[:])
    add_mesh("SeraphCrystals", bm_crys, m_amethyst)

    return parts


def build_boss_rig_and_anims(meshes: list, size: Vector, hover: float = 0.0) -> bpy.types.Object:
    arm_data = bpy.data.armatures.new(f"{meshes[0].name}_Armature")
    arm = bpy.data.objects.new(f"{meshes[0].name}_Rig", arm_data)
    bpy.context.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_data.edit_bones

    h = size.z
    w = size.x

    def add_bone(name, head, tail, parent=None):
        b = eb.new(name)
        b.head = Vector(head)
        b.tail = Vector(tail)
        if parent is not None:
            b.parent = parent
        return b

    root = add_bone("Root", (0, 0, h * 0.40), (0, 0, h * 0.55))
    spine = add_bone("Spine", (0, 0, h * 0.55), (0, 0, h * 0.78), root)
    add_bone("Head", (0, 0, h * 0.78), (0, 0, h * 0.98), spine)
    add_bone("Arm_L", (-w * 0.24, 0, h * 0.72), (-w * 0.46, -0.14, h * 0.44), spine)
    add_bone("Arm_R", (w * 0.24, 0, h * 0.72), (w * 0.46, -0.14, h * 0.44), spine)
    add_bone("Leg_L", (-w * 0.16, 0, h * 0.40), (-w * 0.18, 0, 0.06), root)
    add_bone("Leg_R", (w * 0.16, 0, h * 0.40), (w * 0.18, 0, 0.06), root)

    bpy.ops.object.mode_set(mode="OBJECT")

    for obj in meshes:
        obj.parent = arm
        mod = obj.modifiers.new("Armature", "ARMATURE")
        mod.object = arm
        # Seraph halo/wings/bells/crystals rigidly follow Spine so they sway majestically with torso!
        if obj.name.startswith("Seraph"):
            vg = obj.vertex_groups.new(name="Spine")
            vg.add([v.index for v in obj.data.vertices], 1.0, "REPLACE")
            continue
        bones_info = []
        for b in arm.data.bones:
            mid = (b.head_local + b.tail_local) * 0.5
            bones_info.append((b.name, mid, obj.vertex_groups.new(name=b.name)))
        for v in obj.data.vertices:
            p = v.co
            weights = []
            for name, mid, vg in bones_info:
                dist = (p - mid).length
                wt = 1.0 / (dist * dist + 0.075)
                weights.append((wt, vg))
            weights.sort(key=lambda x: x[0], reverse=True)
            top = weights[:3]
            tot = sum(x[0] for x in top) + 1e-6
            for wt, vg in top:
                vg.add([v.index], wt / tot, "REPLACE")

    # Boss Animations synced to StratumGuardian3D (Idle, Walk, Attack, Hit, Death)
    add_pose_action(arm, "Idle", 40, {
        1: {"Root": ((0, 0, hover), (0, 0, 0)), "Spine": ((0, 0, 0), (0, 0, 0)), "Arm_L": ((0, 0, 0), (4, 0, 5)), "Arm_R": ((0, 0, 0), (4, 0, -5))},
        20: {"Root": ((0, 0, hover + 0.07), (2, 0, 0)), "Spine": ((0, 0, 0), (4, 0, 0)), "Arm_L": ((0, 0, 0), (-7, 0, 9)), "Arm_R": ((0, 0, 0), (-7, 0, -9))},
        40: {"Root": ((0, 0, hover), (0, 0, 0)), "Spine": ((0, 0, 0), (0, 0, 0)), "Arm_L": ((0, 0, 0), (4, 0, 5)), "Arm_R": ((0, 0, 0), (4, 0, -5))},
    })
    add_pose_action(arm, "Walk", 28, {
        1: {"Root": ((0, 0, hover), (5, 0, 4)), "Leg_L": ((0, 0, 0), (-18, 0, 0)), "Leg_R": ((0, 0, 0), (16, 0, 0)), "Arm_L": ((0, 0, 0), (12, 0, 5)), "Arm_R": ((0, 0, 0), (-12, 0, -5))},
        14: {"Root": ((0, 0, hover + 0.06), (5, 0, -4)), "Leg_L": ((0, 0, 0), (16, 0, 0)), "Leg_R": ((0, 0, 0), (-18, 0, 0)), "Arm_L": ((0, 0, 0), (-12, 0, 5)), "Arm_R": ((0, 0, 0), (12, 0, -5))},
        28: {"Root": ((0, 0, hover), (5, 0, 4)), "Leg_L": ((0, 0, 0), (-18, 0, 0)), "Leg_R": ((0, 0, 0), (16, 0, 0)), "Arm_L": ((0, 0, 0), (12, 0, 5)), "Arm_R": ((0, 0, 0), (-12, 0, -5))},
    })
    # Impact right at frame 11 (~0.425s at 24fps) to match StratumGuardian3D._play_anim("Attack", 0.425 / _windup_total)!
    add_pose_action(arm, "Attack", 26, {
        1: {"Spine": ((0, 0, 0), (0, 0, 0)), "Arm_L": ((0, 0, 0), (0, 0, 0)), "Arm_R": ((0, 0, 0), (0, 0, 0))},
        8: {"Spine": ((0, 0, 0), (-20, 0, 0)), "Arm_L": ((0, 0, 0), (-42, 0, 18)), "Arm_R": ((0, 0, 0), (-68, 0, -18))},
        12: {"Spine": ((0, 0, 0), (24, 0, 0)), "Arm_L": ((0, 0, 0), (22, 0, -10)), "Arm_R": ((0, 0, 0), (48, 0, 14))},
        26: {"Spine": ((0, 0, 0), (0, 0, 0)), "Arm_L": ((0, 0, 0), (0, 0, 0)), "Arm_R": ((0, 0, 0), (0, 0, 0))},
    })
    add_pose_action(arm, "Hit", 14, {
        1: {"Spine": ((0, 0, 0), (0, 0, 0))},
        5: {"Spine": ((0, 0, 0), (-16, 0, 10))},
        14: {"Spine": ((0, 0, 0), (0, 0, 0))},
    })
    add_pose_action(arm, "Death", 26, {
        1: {"Root": ((0, 0, hover), (0, 0, 0))},
        12: {"Root": ((0, 0.16, -0.35), (-34, 0, 16))},
        26: {"Root": ((0, 0.35, -h * 0.46), (-82, 0, 28))},
    })
    return arm


def main():
    for cfg in BOSSES:
        if not os.path.exists(cfg["raw_glb"]):
            print(f"SKIP {cfg['id']}: missing {cfg['raw_glb']}")
            continue
        print(f"\n=== Building Boss: {cfg['id']} ===")
        reset_scene()
        obj = import_and_join(cfg["raw_glb"], cfg["id"])
        size = normalize_boss(obj, cfg["height"], cfg["hover"])
        decimate_clean(obj, cfg["target_tris"])
        apply_projected_material(obj, cfg)
        meshes = [obj]
        if cfg["seraph_augment"]:
            meshes.extend(build_seraph_ornaments(size))
        build_boss_rig_and_anims(meshes, size, cfg["hover"])
        export_glb(cfg["out_glb"])
        print(f"  Exported -> {cfg['out_glb']}")


if __name__ == "__main__":
    main()
