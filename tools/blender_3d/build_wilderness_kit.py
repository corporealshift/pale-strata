#!/usr/bin/env python3
"""
Builds Pale Strata's Colorado-meets-Greece semi-arid wilderness 3D prop kit:
  game/assets/models/wilderness_kit.glb

Ingests Hunyuan3D-2.1 ComfyUI hero meshes when present in /tmp/ps_comfy_wilderness/
(hero_cliff.glb, hero_portico.glb, hero_olive.glb) — decimating, grounding at Z=0,
and applying crisp box-projected PBR materials — and pairs them with sculpted
Mediterranean cypresses, gnarled olive/juniper trees, sagebrush, lavender, dry
golden highland grass, stratified canyon cliff walls, arched stone footbridges,
classical fluted Greek columns, limestone scree, and a weathered hill watchtower.
"""

import bpy
import bmesh
import math
import os
import random
from mathutils import Vector, Matrix, Euler

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
TEX_DIR = os.path.join(ROOT, "game", "assets", "textures")
OUT_GLB = os.path.join(ROOT, "game", "assets", "models", "wilderness_kit.glb")
COMFY_DIR = "/tmp/ps_comfy_wilderness"


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_pbr_tex_mat(name, stem, tint=(1.0, 1.0, 1.0, 1.0), rough=0.88, uv_scale=1.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = 0.0
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    tex_coord = nt.nodes.new("ShaderNodeTexCoord")
    mapping = nt.nodes.new("ShaderNodeMapping")
    mapping.inputs["Scale"].default_value = (uv_scale, uv_scale, uv_scale)
    nt.links.new(tex_coord.outputs["UV"], mapping.inputs["Vector"])

    alb_path = os.path.join(TEX_DIR, f"{stem}_albedo.png")
    if os.path.exists(alb_path):
        t_alb = nt.nodes.new("ShaderNodeTexImage")
        t_alb.image = bpy.data.images.load(alb_path, check_existing=True)
        nt.links.new(mapping.outputs["Vector"], t_alb.inputs["Vector"])
        if tint != (1.0, 1.0, 1.0, 1.0):
            mix = nt.nodes.new("ShaderNodeMix")
            mix.data_type = "RGBA"
            mix.blend_type = "MULTIPLY"
            mix.inputs["Factor"].default_value = 1.0
            mix.inputs["B"].default_value = tint
            nt.links.new(t_alb.outputs["Color"], mix.inputs["A"])
            nt.links.new(mix.outputs["Result"], bsdf.inputs["Base Color"])
        else:
            nt.links.new(t_alb.outputs["Color"], bsdf.inputs["Base Color"])

    nrm_path = os.path.join(TEX_DIR, f"{stem}_normal.png")
    if os.path.exists(nrm_path):
        t_nrm = nt.nodes.new("ShaderNodeTexImage")
        t_nrm.image = bpy.data.images.load(nrm_path, check_existing=True)
        t_nrm.image.colorspace_settings.name = "Non-Color"
        nmap = nt.nodes.new("ShaderNodeNormalMap")
        nmap.inputs["Strength"].default_value = 0.85
        nt.links.new(mapping.outputs["Vector"], t_nrm.inputs["Vector"])
        nt.links.new(t_nrm.outputs["Color"], nmap.inputs["Color"])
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


def box_uv_project(mesh_obj, scale=0.35):
    """Fast cubic/box UV projection so sculpted & Hunyuan meshes show seamless PBR stone/cliff textures."""
    me = mesh_obj.data
    bm = bmesh.new()
    bm.from_mesh(me)
    uv_layer = bm.loops.layers.uv.verify()
    for face in bm.faces:
        n = face.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for loop in face.loops:
            co = loop.vert.co
            if az >= ax and az >= ay:
                u, v = co.x * scale, co.y * scale
            elif ax >= ay:
                u, v = co.y * scale, co.z * scale
            else:
                u, v = co.x * scale, co.z * scale
            loop[uv_layer].uv = (u, v)
    bm.to_mesh(me)
    bm.free()


def import_comfy_mesh(glb_path, name, target_height, target_tris, mat, uv_scale=0.22, rot_z_deg=0.0):
    if not os.path.exists(glb_path):
        print(f"[WARN] Missing ComfyUI GLB {glb_path}; skipping {name}")
        return None
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=glb_path)
    new_objs = [o for o in bpy.data.objects if o not in before]
    mesh_objs = [o for o in new_objs if o.type == "MESH"]
    if not mesh_objs:
        return None
    # Join if multiple meshes
    bpy.ops.object.select_all(action="DESELECT")
    for o in mesh_objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = mesh_objs[0]
    if len(mesh_objs) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    for o in new_objs:
        if o != obj and o.name in bpy.data.objects:
            bpy.data.objects.remove(o, do_unlink=True)
    obj.parent = None
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if rot_z_deg != 0.0:
        obj.rotation_euler = Euler((0.0, 0.0, math.radians(rot_z_deg)), "XYZ")
        bpy.ops.object.transform_apply(rotation=True)

    # CRITICAL: ComfyUI VoxelToMeshBasic exports un-welded triangle soup (duplicate verts per tri)!
    # Weld vertices FIRST before decimating so Decimate preserves a solid watertight mesh
    # instead of turning it into disconnected confetti triangles!
    bm_w = bmesh.new()
    bm_w.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm_w, verts=bm_w.verts, dist=0.002)
    bmesh.ops.recalc_face_normals(bm_w, faces=bm_w.faces)
    if bm_w.calc_volume(signed=True) < 0.0:
        bmesh.ops.reverse_faces(bm_w, faces=bm_w.faces)
    bm_w.to_mesh(obj.data)
    bm_w.free()
    obj.data.update()

    # Now Decimate cleanly for mobile Forward Mobile budget
    tri_count = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    if tri_count > target_tris:
        mod = obj.modifiers.new("Decimate", "DECIMATE")
        mod.ratio = max(0.008, float(target_tris) / float(tri_count))
        bpy.ops.object.modifier_apply(modifier=mod.name)

    # Normalize scale to target_height and ground cleanly at Z = 0, centered in XY
    verts = [v.co for v in obj.data.vertices]
    xs = [v.x for v in verts]
    ys = [v.y for v in verts]
    zs = [v.z for v in verts]
    cx = 0.5 * (min(xs) + max(xs))
    cy = 0.5 * (min(ys) + max(ys))
    zmin = min(zs)
    h = max(0.001, max(zs) - zmin)
    s = target_height / h
    for v in obj.data.vertices:
        v.co = Vector(((v.co.x - cx) * s, (v.co.y - cy) * s, (v.co.z - zmin) * s))
    obj.data.update()

    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    vol = bm.calc_volume(signed=True)
    if vol < 0.0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
        vol = -vol
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()

    obj.name = name
    obj.data.materials.clear()
    obj.data.materials.append(mat)
    box_uv_project(obj, scale=uv_scale)
    bpy.ops.object.shade_smooth()
    print(f"[OK] Imported ComfyUI hero '{name}' (height={target_height:.1f}m, polys={len(obj.data.polygons)}, vol={vol:.1f}m3)")
    return obj


def make_mesh_obj(name, bm, mat, smooth=True, uv_scale=0.35):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(mat)
    box_uv_project(obj, scale=uv_scale)
    if smooth:
        for p in me.polygons:
            p.use_smooth = True
    return obj


def join_parts(name, parts):
    bpy.ops.object.select_all(action="DESELECT")
    for p in parts:
        p.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    if len(parts) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    obj.name = name
    return obj


def build_olive_tree(name, seed, m_bark, m_leaf_a, m_leaf_b):
    """Gnarled ancient Mediterranean olive tree with twisted split trunk & layered silvery-olive crown."""
    rng = random.Random(seed)
    parts = []

    # Sculpt gnarled multi-branch trunk & flaring roots
    bm = bmesh.new()
    # Main trunk rising with organic twist
    rings = 8
    segs = 9
    prev_ring = None
    for ri in range(rings):
        t = ri / (rings - 1)
        z = t * 2.35
        rad = 0.56 * (1.0 - t * 0.52) + (0.14 if ri == 0 else 0.0)
        cx = math.sin(t * 2.4 + seed) * 0.20
        cy = math.cos(t * 2.0 + seed) * 0.16
        ring = []
        for si in range(segs):
            ang = 2.0 * math.pi * si / segs + t * 0.85
            flute = 1.0 + 0.18 * math.sin(ang * 3.0 + t * 4.0)
            v = bm.verts.new((cx + math.cos(ang) * rad * flute, cy + math.sin(ang) * rad * flute, z))
            ring.append(v)
        if prev_ring:
            for si in range(segs):
                ni = (si + 1) % segs
                bm.faces.new((prev_ring[si], prev_ring[ni], ring[ni], ring[si]))
        prev_ring = ring

    # 4 sturdy spreading limbs + root buttresses
    limb_tips = []
    for bi in range(4):
        ang = bi * (math.pi * 0.5) + rng.uniform(-0.28, 0.28)
        pitch_r = rng.uniform(1.35, 1.95)
        tip_z = rng.uniform(3.25, 3.95)
        b_prev = None
        for si_l in range(5):
            u = si_l / 4.0
            bx = math.cos(ang) * (0.18 + u * pitch_r)
            by = math.sin(ang) * (0.18 + u * pitch_r)
            bz = 1.95 + u * (tip_z - 1.95) + math.sin(u * math.pi) * 0.28
            brad = 0.22 * (1.0 - u * 0.62)
            ring = []
            for k in range(6):
                ka = 2.0 * math.pi * k / 6
                dx = -math.sin(ang) * math.cos(ka) * brad
                dy = math.cos(ang) * math.cos(ka) * brad
                dz = math.sin(ka) * brad
                ring.append(bm.verts.new((bx + dx, by + dy, bz + dz)))
            if b_prev:
                for k in range(6):
                    nk = (k + 1) % 6
                    bm.faces.new((b_prev[k], b_prev[nk], ring[nk], ring[k]))
            b_prev = ring
        limb_tips.append(Vector((math.cos(ang) * (0.2 + pitch_r), math.sin(ang) * (0.2 + pitch_r), tip_z)))
    parts.append(make_mesh_obj(f"{name}_trunk", bm, m_bark, smooth=True, uv_scale=0.6))

    # Silvery-olive dense organic foliage clusters (textured & craggy — zero smooth clay blobs!)
    for idx, tip in enumerate(limb_tips + [Vector((0.0, 0.0, 4.05)), Vector((0.35, -0.35, 3.75))]):
        for sub in range(4):
            bm_c = bmesh.new()
            off = Vector((rng.uniform(-0.95, 0.95), rng.uniform(-0.95, 0.95), rng.uniform(-0.28, 0.42)))
            rad = rng.uniform(0.55, 0.96)
            bmesh.ops.create_icosphere(bm_c, subdivisions=2, radius=rad)
            for v in bm_c.verts:
                v.co.z *= 0.56
                n = 1.0 + 0.34 * math.sin(v.co.x * 4.7 + idx * 1.7) * math.cos(v.co.y * 4.3 + sub * 2.1)
                v.co *= n
                v.co += tip + off
            parts.append(make_mesh_obj(f"{name}_fol_{idx}_{sub}", bm_c, m_leaf_a if (idx + sub) % 2 == 0 else m_leaf_b, smooth=True, uv_scale=0.85))

    return join_parts(name, parts)


def build_cypress_tree(name, seed, height, m_bark, m_cypress):
    """Slender flame-shaped dark Mediterranean cypress tree (iconic in Colorado-Greek highlands!)."""
    rng = random.Random(seed)
    parts = []
    bm_t = bmesh.new()
    bmesh.ops.create_cone(bm_t, cap_ends=True, cap_tris=False, segments=7, radius1=0.28, radius2=0.12, depth=1.6, matrix=Matrix.Translation((0, 0, 0.8)))
    parts.append(make_mesh_obj(f"{name}_t", bm_t, m_bark, smooth=True))

    # Stacked organic ruffled foliage cones tapering to a crisp needle tip
    tiers = 7
    for ti in range(tiers):
        u = ti / float(tiers - 1)
        z = 1.05 + u * (height - 1.35)
        profile = math.sin(max(0.15, (1.0 - u * 0.88)) * math.pi * 0.72)
        rad = (0.95 * profile + 0.16 * (1.0 - u)) * (height / 7.0)
        bm_f = bmesh.new()
        bmesh.ops.create_icosphere(bm_f, subdivisions=2, radius=rad)
        for v in bm_f.verts:
            v.co.z *= 1.65
            v.co.x *= 1.0 + 0.16 * math.sin(v.co.z * 4.0 + ti + seed)
            v.co.y *= 1.0 + 0.16 * math.cos(v.co.z * 3.6 + ti)
            v.co += Vector((rng.uniform(-0.08, 0.08), rng.uniform(-0.08, 0.08), z))
        parts.append(make_mesh_obj(f"{name}_f{ti}", bm_f, m_cypress, smooth=True, uv_scale=0.95))
    return join_parts(name, parts)


def build_stratified_cliff_wall(name, seed, width, depth, height, m_cliff):
    """Monumental stepped Colorado/Greek stratified limestone-and-ochre canyon cliff slab."""
    rng = random.Random(seed)
    bm = bmesh.new()
    # Stack 4 jagged receding sedimentary rock strata tiers
    tiers = 4
    for ti in range(tiers):
        u = ti / float(tiers)
        z0 = u * height
        z1 = (u + 1.05 / tiers) * height
        w_t = width * (1.0 - u * 0.14)
        d_t = depth * (1.0 - u * 0.22)
        ox = rng.uniform(-0.35, 0.35)
        oy = rng.uniform(-0.25, 0.25)
        res = bmesh.ops.create_cube(bm, size=1.0)
        verts = res["verts"]
        # Subdivide slightly for natural fractured block edges
        edges = list({e for v in verts for e in v.link_edges})
        bmesh.ops.subdivide_edges(bm, edges=edges, cuts=2, use_grid_fill=True)
        # Re-gather tier verts via bounding transform
        for v in bm.verts:
            if abs(v.co.x) <= 0.51 and abs(v.co.y) <= 0.51 and abs(v.co.z) <= 0.51:
                px = v.co.x * w_t + ox
                py = v.co.y * d_t + oy
                pz = z0 + (v.co.z + 0.5) * (z1 - z0)
                # Craggy sedimentary fracture jitter
                j = math.sin(px * 0.9 + ti * 2.1 + seed) * math.cos(py * 1.1 + seed)
                px += j * 0.38
                py += math.sin(pz * 1.4 + px * 0.6) * 0.32
                pz += j * 0.18
                v.co = Vector((px, py, max(0.0, pz)))
    return make_mesh_obj(name, bm, m_cliff, smooth=False, uv_scale=0.14)


def build_scree_boulders(name, seed, m_cliff):
    rng = random.Random(seed)
    bm = bmesh.new()
    for i in range(6):
        rad = rng.uniform(0.45, 1.35) if i < 2 else rng.uniform(0.24, 0.65)
        ox = rng.uniform(-1.4, 1.4)
        oy = rng.uniform(-1.2, 1.2)
        res = bmesh.ops.create_icosphere(bm, subdivisions=1, radius=rad)
        for v in res["verts"]:
            v.co.z *= rng.uniform(0.55, 0.85)
            v.co.x *= rng.uniform(0.85, 1.25)
            v.co += Vector((ox, oy, rad * 0.32))
    return make_mesh_obj(name, bm, m_cliff, smooth=False, uv_scale=0.28)


def build_scrub_bush(name, seed, m_fol, m_flower=None):
    rng = random.Random(seed)
    parts = []
    for i in range(5):
        bm = bmesh.new()
        rad = rng.uniform(0.32, 0.58)
        bmesh.ops.create_icosphere(bm, subdivisions=1, radius=rad)
        ox = rng.uniform(-0.48, 0.48)
        oy = rng.uniform(-0.48, 0.48)
        for v in bm.verts:
            v.co.z *= 0.72
            v.co *= 1.0 + 0.22 * math.sin(v.co.x * 5.0 + i)
            v.co += Vector((ox, oy, rad * 0.48))
        parts.append(make_mesh_obj(f"{name}_b{i}", bm, m_fol, smooth=True, uv_scale=1.2))
    if m_flower is not None:
        bm_fl = bmesh.new()
        for k in range(10):
            ang = rng.uniform(0, 2.0 * math.pi)
            d = rng.uniform(0.12, 0.62)
            res = bmesh.ops.create_cone(bm_fl, cap_ends=True, segments=5, radius1=0.055, radius2=0.015, depth=0.34,
                                        matrix=Matrix.Translation((math.cos(ang) * d, math.sin(ang) * d, 0.58 + rng.uniform(0.0, 0.22))))
        parts.append(make_mesh_obj(f"{name}_fl", bm_fl, m_flower, smooth=True))
    return join_parts(name, parts)


def build_dry_grass_tuft(name, seed, m_grass):
    rng = random.Random(seed)
    bm = bmesh.new()
    for i in range(14):
        ang = (2.0 * math.pi * i / 14.0) + rng.uniform(-0.2, 0.2)
        h = rng.uniform(0.45, 0.92)
        lean = rng.uniform(0.18, 0.48)
        w = 0.055
        bx = math.cos(ang) * rng.uniform(0.05, 0.32)
        by = math.sin(ang) * rng.uniform(0.05, 0.32)
        tx = bx + math.cos(ang) * lean
        ty = by + math.sin(ang) * lean
        px = -math.sin(ang) * w
        py = math.cos(ang) * w
        v0 = bm.verts.new((bx - px, by - py, 0.0))
        v1 = bm.verts.new((bx + px, by + py, 0.0))
        v2 = bm.verts.new((tx, ty, h))
        bm.faces.new((v0, v1, v2))
    return make_mesh_obj(name, bm, m_grass, smooth=False)


def build_fluted_column(name, fallen, m_limestone):
    bm = bmesh.new()
    h = 3.8
    segs = 18
    rings = 7
    prev = None
    for ri in range(rings):
        t = ri / float(rings - 1)
        z = t * h
        rad = 0.44 * (1.0 - t * 0.14)
        ring = []
        for si in range(segs):
            a = 2.0 * math.pi * si / segs
            flute = 1.0 - 0.07 * abs(math.sin(a * 9.0))
            ring.append(bm.verts.new((math.cos(a) * rad * flute, math.sin(a) * rad * flute, z)))
        if prev:
            for si in range(segs):
                ni = (si + 1) % segs
                bm.faces.new((prev[si], prev[ni], ring[ni], ring[si]))
        prev = ring
    # Base plinth
    bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Translation((0, 0, 0.20)) @ Matrix.Diagonal((1.22, 1.22, 0.40, 1.0)))
    if not fallen:
        bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Translation((0, 0, h + 0.15)) @ Matrix.Diagonal((1.18, 1.18, 0.30, 1.0)))
    else:
        bmesh.ops.rotate(bm, verts=bm.verts, cent=(0, 0, 0), matrix=Euler((math.radians(90.0), 0.0, 0.0), "XYZ").to_matrix())
        bmesh.ops.translate(bm, verts=bm.verts, vec=(0.0, 0.0, 0.44))
    return make_mesh_obj(name, bm, m_limestone, smooth=False, uv_scale=0.32)


def build_stone_footbridge(name, m_limestone):
    """Graceful weathered Greek-stone arched footbridge crossing rocky mountain streams."""
    bm = bmesh.new()
    # Arch deck spanning X in [-4.0, 4.0], Y in [-2.2, 2.2]
    steps = 12
    for i in range(steps):
        t0 = i / float(steps)
        t1 = (i + 1) / float(steps)
        x0 = -4.2 + t0 * 8.4
        x1 = -4.2 + t1 * 8.4
        z0 = math.sin(t0 * math.pi) * 0.72
        z1 = math.sin(t1 * math.pi) * 0.72
        thick = 0.55 if (0.18 < t0 < 0.82) else 1.2
        cx = 0.5 * (x0 + x1)
        cz = 0.5 * (z0 + z1)
        ang = math.atan2(z1 - z0, x1 - x0)
        seg_len = math.hypot(x1 - x0, z1 - z0) + 0.08
        m = Matrix.Translation((cx, 0.0, cz - thick * 0.5 + 0.15)) @ Euler((0.0, -ang, 0.0), "XYZ").to_matrix().to_4x4() @ Matrix.Diagonal((seg_len, 4.6, thick, 1.0))
        bmesh.ops.create_cube(bm, size=1.0, matrix=m)
        # Low weathered stone parapets along both sides
        for sy in (-2.05, 2.05):
            pm = Matrix.Translation((cx, sy, cz + 0.42)) @ Euler((0.0, -ang, 0.0), "XYZ").to_matrix().to_4x4() @ Matrix.Diagonal((seg_len, 0.45, 0.72, 1.0))
            bmesh.ops.create_cube(bm, size=1.0, matrix=pm)
    return make_mesh_obj(name, bm, m_limestone, smooth=False, uv_scale=0.25)


def build_hill_watchtower(name, m_limestone, m_cliff):
    """Square weathered Mediterranean stone ridge watchtower matching our concept painting."""
    parts = []
    bm = bmesh.new()
    # Tapered battered stone tower body
    bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Translation((0, 0, 3.6)) @ Matrix.Diagonal((4.2, 4.2, 7.2, 1.0)))
    # Sloped rubble base skirt
    bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Translation((0, 0, 0.75)) @ Matrix.Diagonal((5.1, 5.1, 1.5, 1.0)))
    # Broken battlements along top rim
    for bx in (-1.75, 0.0, 1.75):
        for by in (-1.75, 1.75):
            bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Translation((bx, by, 7.55)) @ Matrix.Diagonal((0.85, 0.65, 0.95, 1.0)))
    for by in (-0.6, 0.6):
        for bx in (-1.75, 1.75):
            bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Translation((bx, by, 7.45)) @ Matrix.Diagonal((0.65, 0.85, 0.75, 1.0)))
    parts.append(make_mesh_obj(f"{name}_body", bm, m_limestone, smooth=False, uv_scale=0.22))
    # Dark recessed arched doorway & arrow slit
    m_dark = make_flat_mat("TowerDark", (0.04, 0.04, 0.05), rough=0.95)
    bm_d = bmesh.new()
    bmesh.ops.create_cube(bm_d, size=1.0, matrix=Matrix.Translation((0.0, -2.12, 1.5)) @ Matrix.Diagonal((1.35, 0.15, 2.35, 1.0)))
    bmesh.ops.create_cube(bm_d, size=1.0, matrix=Matrix.Translation((0.0, -2.12, 5.2)) @ Matrix.Diagonal((0.52, 0.15, 1.15, 1.0)))
    parts.append(make_mesh_obj(f"{name}_door", bm_d, m_dark, smooth=False))
    return join_parts(name, parts)


def build_cliff_crag_hero(name, seed, m_cliff):
    """Chunky multi-tiered Colorado-meets-Greece rocky limestone & ochre crag formation."""
    rng = random.Random(seed)
    bm = bmesh.new()
    # Base jagged rocky core + 6 overlapping stepped sedimentary limestone ledges
    specs = [
        ((0.0, 0.0, 1.3), (5.2, 4.4, 2.8)),
        ((-1.4, -0.6, 2.7), (3.8, 3.4, 2.4)),
        ((1.3, 0.5, 3.1), (3.6, 3.2, 2.6)),
        ((0.0, -0.2, 4.4), (3.4, 2.8, 2.3)),
        ((-0.8, 0.6, 5.5), (2.4, 2.2, 1.8)),
        ((2.2, -1.2, 1.0), (2.6, 2.2, 1.8)),
        ((-2.3, 1.1, 1.1), (2.5, 2.3, 1.9)),
    ]
    for si, (pos, sz) in enumerate(specs):
        res = bmesh.ops.create_cube(bm, size=1.0)
        verts = res["verts"]
        edges = list({e for v in verts for e in v.link_edges})
        bmesh.ops.subdivide_edges(bm, edges=edges, cuts=2, use_grid_fill=True)
        # Re-select newly subdivided verts belonging to this unit cube
        # Apply craggy strata displacement cleanly using a temporary sub-bmesh
        bm.clear() if False else None
    # Build via clean per-block sub-bmesh join so every strata ledge has crisp fractured rock edges!
    bm.free()
    parts = []
    for si, (pos, sz) in enumerate(specs):
        b = bmesh.new()
        bmesh.ops.create_cube(b, size=1.0)
        bmesh.ops.subdivide_edges(b, edges=list(b.edges), cuts=2, use_grid_fill=True)
        for v in b.verts:
            px = v.co.x * sz[0]
            py = v.co.y * sz[1]
            pz = v.co.z * sz[2]
            taper = 1.0 - max(0.0, v.co.z + 0.5) * 0.22
            px *= taper
            py *= taper
            n = math.sin(px * 0.85 + si * 1.9 + seed) * math.cos(py * 0.95 + seed)
            px += n * 0.42 + rng.uniform(-0.14, 0.14)
            py += math.sin(pz * 1.3 + px * 0.5) * 0.36 + rng.uniform(-0.14, 0.14)
            pz += n * 0.22
            v.co = Vector((pos[0] + px, pos[1] + py, max(-0.15, pos[2] + pz)))
        parts.append(make_mesh_obj(f"{name}_s{si}", b, m_cliff, smooth=False, uv_scale=0.16))
    return join_parts(name, parts)


def main():
    clear_scene()

    m_cliff = make_pbr_tex_mat("Mat_StratifiedCliff", "terrain_cliff", tint=(0.98, 0.93, 0.88, 1.0), rough=0.92)
    m_limestone = make_pbr_tex_mat("Mat_GreekLimestone", "stone_pillar", tint=(1.02, 0.96, 0.86, 1.0), rough=0.88)
    m_bark = make_pbr_tex_mat("Mat_OliveBark", "terrain_cliff", tint=(0.42, 0.30, 0.22, 1.0), rough=0.94, uv_scale=1.4)
    m_olive_a = make_pbr_tex_mat("Mat_OliveLeafA", "terrain_grass", tint=(0.56, 0.68, 0.44, 1.0), rough=0.90, uv_scale=1.6)
    m_olive_b = make_pbr_tex_mat("Mat_OliveLeafB", "terrain_grass", tint=(0.68, 0.74, 0.50, 1.0), rough=0.88, uv_scale=1.6)
    m_cypress = make_pbr_tex_mat("Mat_CypressLeaf", "terrain_grass", tint=(0.24, 0.42, 0.22, 1.0), rough=0.92, uv_scale=1.8)
    m_sage = make_pbr_tex_mat("Mat_Sagebrush", "terrain_grass", tint=(0.54, 0.64, 0.50, 1.0), rough=0.92, uv_scale=2.0)
    m_lavender = make_flat_mat("Mat_WildLavender", (0.44, 0.28, 0.68), rough=0.84)
    m_gold_flower = make_flat_mat("Mat_WildMarigold", (0.84, 0.62, 0.18), rough=0.82)
    m_dry_grass = make_pbr_tex_mat("Mat_DryHighlandGrass", "terrain_grass", tint=(0.92, 0.82, 0.48, 1.0), rough=0.90, uv_scale=1.5)

    # 1. Import ComfyUI Hunyuan3D-2.1 Greek Temple Portico hero monument (sink thin studio skirt -0.30m)
    portico = import_comfy_mesh(os.path.join(COMFY_DIR, "hero_portico.glb"), "TemplePorticoHero", target_height=6.8, target_tris=5200, mat=m_limestone, uv_scale=0.22, rot_z_deg=0.0)
    if portico is not None:
        for v in portico.data.vertices:
            v.co.z -= 0.34
        portico.data.update()

    # 2. Sculpted Colorado-Greek stratified cliff crags, canyon walls & scree formations
    build_cliff_crag_hero("CliffFormationHero", 77, m_cliff)
    build_stratified_cliff_wall("CliffWallWide", 11, width=14.0, depth=6.2, height=7.8, m_cliff=m_cliff)
    build_stratified_cliff_wall("CliffWallTall", 22, width=10.5, depth=5.8, height=11.5, m_cliff=m_cliff)
    build_stratified_cliff_wall("CliffLedgeLow", 33, width=8.2, depth=4.4, height=3.2, m_cliff=m_cliff)
    build_scree_boulders("LimestoneScreeA", 44, m_cliff)
    build_scree_boulders("LimestoneScreeB", 55, m_cliff)

    # 3. Mediterranean & Colorado highland trees & scrub flora
    build_olive_tree("MediterraneanOliveA", 101, m_bark, m_olive_a, m_olive_b)
    build_olive_tree("MediterraneanOliveB", 202, m_bark, m_olive_b, m_olive_a)
    build_olive_tree("MediterraneanOliveC", 253, m_bark, m_olive_a, m_olive_b)
    build_cypress_tree("TallCypressA", 303, height=7.4, m_bark=m_bark, m_cypress=m_cypress)
    build_cypress_tree("TallCypressB", 404, height=5.8, m_bark=m_bark, m_cypress=m_cypress)
    build_scrub_bush("SagebrushClump", 505, m_sage, None)
    build_scrub_bush("LavenderScrub", 606, m_olive_a, m_lavender)
    build_scrub_bush("GoldenScrubBush", 707, m_olive_b, m_gold_flower)
    build_dry_grass_tuft("DryHighlandGrass", 808, m_dry_grass)

    # 4. Classical ancient ruins & crossings matching the concept paintings
    build_fluted_column("FlutedColumnStanding", False, m_limestone)
    build_fluted_column("FlutedColumnFallen", True, m_limestone)
    build_stone_footbridge("StoneFootbridge", m_limestone)
    build_hill_watchtower("HillWatchtower", m_limestone, m_cliff)

    # Export clean GLB with embedded textures
    os.makedirs(os.path.dirname(OUT_GLB), exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=OUT_GLB,
        export_format="GLB",
        export_apply=True,
        export_materials="EXPORT",
        export_texcoords=True,
        export_normals=True,
    )
    print(f"[DONE] Exported {OUT_GLB}")


if __name__ == "__main__":
    main()
