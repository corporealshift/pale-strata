#!/usr/bin/env python3
"""
Builds rich, PBR-textured, architecturally unmistakable town buildings for Chalkhead Settlement:
  game/assets/models/town_buildings.glb

Every building uses true center-pivoted geometry, solid triangular gable walls, watertight
pitched roofs with overhanging eaves & ridge caps, and tinted PBR normal/roughness maps so
every district reads unmistakably from isometric view:
  - ArchivistGuildHall  (Grand 2-story limestone civic & library hall with 4-column portico,
                         true triangular pediment + glowing Archivist crest, flanking banners,
                         mullioned library windows, and brass-and-crystal observatory cupola)
  - BlacksmithSmithy    (Stone & heavy-timber workshop with tall tapered brick/stone chimney,
                         open roaring furnace hearth, exposed front workyard patio with anvil
                         on oak block + hot glowing iron bar, quenching trough, coal bin,
                         forged weapon rack & wrought-iron anvil hanging sign)
  - MarketPavilion      (Covered timber-truss market hall with vaulted terracotta roof, stone
                         plinths, festive valance, trestle tables, amphorae, grain sacks & cloth)
  - MarketStallProduce / MarketStallCloth / MarketStallTools / MarketCanopyStall / MarketBuntingArch
  - TownHouseTwoStory / LimestoneCottage / CraftsmanHome (3 distinct frontier home styles!)
  - TavernInn / ApothecaryHouse / ArchivistChapel / SupplyBarnDepot / GateWatchTower
"""

import bpy
import bmesh
import math
import os
import sys
from mathutils import Vector, Euler

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)
from common import (
    reset_scene,
    export_glb,
    make_beveled_box,
    make_curved_tube,
)

ROOT_DIR = os.path.dirname(os.path.dirname(SCRIPT_DIR))
TEX_DIR = os.path.join(ROOT_DIR, "game", "assets", "textures")


def _box_uv(obj, scale=0.35):
    """Assigns clean world-scale cubic UVs so PBR textures tile evenly without stretching."""
    me = obj.data
    bm = bmesh.new()
    bm.from_mesh(me)
    uv_layer = bm.loops.layers.uv.verify()
    for f in bm.faces:
        n = f.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for loop in f.loops:
            v = loop.vert.co
            if az >= ax and az >= ay:
                u, w = v.x * scale, v.y * scale
            elif ax >= ay:
                u, w = v.y * scale, v.z * scale
            else:
                u, w = v.x * scale, v.z * scale
            loop[uv_layer].uv = (u, w)
    bm.to_mesh(me)
    bm.free()


def make_box_at(name, size, loc=(0, 0, 0), rot_deg=(0, 0, 0), bevel=0.04, mat=None, uv_scale=0.35):
    """Creates a beveled box centered on its OWN origin, then moves & rotates cleanly."""
    obj = make_beveled_box(name, size, bevel=bevel, mat=mat, center_offset=(0.0, 0.0, 0.0))
    _box_uv(obj, scale=uv_scale)
    obj.location = Vector(loc)
    obj.rotation_euler = Euler((math.radians(rot_deg[0]), math.radians(rot_deg[1]), math.radians(rot_deg[2])), "XYZ")
    return obj


def make_gable_prism(name, width, depth, height, loc=(0, 0, 0), axis="x", mat=None, uv_scale=0.35):
    """Solid triangular gable prism filling the space beneath a pitched roof cleanly.
    axis='x': ridge runs along X (front/back slopes face -Y / +Y).
    axis='y': ridge runs along Y (left/right slopes face -X / +X).
    """
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    hw, hd = width * 0.5, depth * 0.5
    if axis == "x":
        v0 = bm.verts.new((-hw, -hd, 0.0))
        v1 = bm.verts.new((-hw, hd, 0.0))
        v2 = bm.verts.new((-hw, 0.0, height))
        v3 = bm.verts.new((hw, -hd, 0.0))
        v4 = bm.verts.new((hw, hd, 0.0))
        v5 = bm.verts.new((hw, 0.0, height))
    else:
        v0 = bm.verts.new((-hw, -hd, 0.0))
        v1 = bm.verts.new((hw, -hd, 0.0))
        v2 = bm.verts.new((0.0, -hd, height))
        v3 = bm.verts.new((-hw, hd, 0.0))
        v4 = bm.verts.new((hw, hd, 0.0))
        v5 = bm.verts.new((0.0, hd, height))
    bm.faces.new((v0, v2, v1))
    bm.faces.new((v3, v4, v5))
    bm.faces.new((v0, v1, v4, v3))
    bm.faces.new((v0, v3, v5, v2))
    bm.faces.new((v1, v2, v5, v4))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(obj)
    if mat is not None:
        obj.data.materials.append(mat)
    _box_uv(obj, scale=uv_scale)
    obj.location = Vector(loc)
    return obj


def make_pitched_roof(prefix, width, depth, eave_z, ridge_h, overhang, roof_mat, gable_mat, ridge_mat, axis="x", loc=(0, 0, 0)):
    """Builds a watertight pitched roof (solid gable wall prism + twin properly-pivoted roof slabs + ridge cap)."""
    ox, oy, oz = loc
    out = []
    if gable_mat is not None:
        out.append(make_gable_prism(f"{prefix}_Gable", width, depth, ridge_h, loc=(ox, oy, oz + eave_z), axis=axis, mat=gable_mat))

    span = (depth * 0.5) if axis == "x" else (width * 0.5)
    angle_rad = math.atan2(ridge_h, span)
    angle_deg = math.degrees(angle_rad)
    slope_len = math.hypot(span + overhang, ridge_h * ((span + overhang) / span))
    # Center of each sloped roof slab sits halfway along the slope from ridge down past eave
    mid_horiz = (span + overhang) * 0.5
    mid_z = eave_z + ridge_h - mid_horiz * math.tan(angle_rad) + 0.14
    thick = 0.28

    if axis == "x":
        r_len = width + overhang * 2.0
        out.append(make_box_at(f"{prefix}_RoofF", (r_len, slope_len, thick), loc=(ox, oy - mid_horiz, oz + mid_z), rot_deg=(angle_deg, 0, 0), bevel=0.04, mat=roof_mat, uv_scale=0.45))
        out.append(make_box_at(f"{prefix}_RoofB", (r_len, slope_len, thick), loc=(ox, oy + mid_horiz, oz + mid_z), rot_deg=(-angle_deg, 0, 0), bevel=0.04, mat=roof_mat, uv_scale=0.45))
        out.append(make_box_at(f"{prefix}_Ridge", (r_len + 0.16, 0.44, 0.36), loc=(ox, oy, oz + eave_z + ridge_h + 0.18), bevel=0.04, mat=ridge_mat))
    else:
        r_len = depth + overhang * 2.0
        out.append(make_box_at(f"{prefix}_RoofL", (slope_len, r_len, thick), loc=(ox - mid_horiz, oy, oz + mid_z), rot_deg=(0, -angle_deg, 0), bevel=0.04, mat=roof_mat, uv_scale=0.45))
        out.append(make_box_at(f"{prefix}_RoofR", (slope_len, r_len, thick), loc=(ox + mid_horiz, oy, oz + mid_z), rot_deg=(0, angle_deg, 0), bevel=0.04, mat=roof_mat, uv_scale=0.45))
        out.append(make_box_at(f"{prefix}_Ridge", (0.44, r_len + 0.16, 0.36), loc=(ox, oy, oz + eave_z + ridge_h + 0.18), bevel=0.04, mat=ridge_mat))
    return out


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
    obj = make_curved_tube(name, [p0, p1], [r0, r1], segments=segments, mat=mat)
    _box_uv(obj, scale=0.45)
    return obj


def make_mullioned_window(prefix, w, h, loc, face="-y", mat_glass=None, mat_frame=None, mat_sill=None, mat_shutter=None):
    """High-fidelity architectural window: recessed glowing glass, dark timber perimeter frame,
    crossed mullions, protruding carved limestone sill & lintel, and optional paired shutters."""
    x, y, z = loc
    out = []
    if face in ("-y", "+y"):
        sgn = -1.0 if face == "-y" else 1.0
        # Recessed glowing glass pane
        out.append(make_box_at(f"{prefix}_Gl", (w - 0.12, 0.08, h - 0.12), loc=(x, y + sgn * 0.02, z), bevel=0.01, mat=mat_glass))
        # Dark oak perimeter frame (top, bot, left, right)
        out.append(make_box_at(f"{prefix}_FrL", (0.10, 0.18, h + 0.04), loc=(x - w * 0.5, y + sgn * 0.05, z), bevel=0.015, mat=mat_frame))
        out.append(make_box_at(f"{prefix}_FrR", (0.10, 0.18, h + 0.04), loc=(x + w * 0.5, y + sgn * 0.05, z), bevel=0.015, mat=mat_frame))
        out.append(make_box_at(f"{prefix}_FrT", (w + 0.12, 0.18, 0.10), loc=(x, y + sgn * 0.05, z + h * 0.5), bevel=0.015, mat=mat_frame))
        out.append(make_box_at(f"{prefix}_FrB", (w + 0.12, 0.18, 0.10), loc=(x, y + sgn * 0.05, z - h * 0.5), bevel=0.015, mat=mat_frame))
        # Crossed timber mullions (vertical + horizontal muntins)
        out.append(make_box_at(f"{prefix}_MulV", (0.06, 0.14, h - 0.04), loc=(x, y + sgn * 0.06, z), bevel=0.01, mat=mat_frame))
        out.append(make_box_at(f"{prefix}_MulH", (w - 0.04, 0.14, 0.06), loc=(x, y + sgn * 0.06, z + h * 0.06), bevel=0.01, mat=mat_frame))
        # Protruding carved limestone sill & lintel
        if mat_sill is not None:
            out.append(make_box_at(f"{prefix}_Sill", (w + 0.28, 0.28, 0.14), loc=(x, y + sgn * 0.11, z - h * 0.5 - 0.08), bevel=0.02, mat=mat_sill))
            out.append(make_box_at(f"{prefix}_Lint", (w + 0.26, 0.24, 0.15), loc=(x, y + sgn * 0.09, z + h * 0.5 + 0.09), bevel=0.02, mat=mat_sill))
        # Optional paired louvered wooden shutters flanking the frame
        if mat_shutter is not None:
            sw = max(0.28, w * 0.34)
            out.append(make_box_at(f"{prefix}_ShL", (sw, 0.09, h + 0.02), loc=(x - w * 0.5 - sw * 0.55, y + sgn * 0.08, z), rot_deg=(0, 0, sgn * 10.0), bevel=0.015, mat=mat_shutter))
            out.append(make_box_at(f"{prefix}_ShR", (sw, 0.09, h + 0.02), loc=(x + w * 0.5 + sw * 0.55, y + sgn * 0.08, z), rot_deg=(0, 0, -sgn * 10.0), bevel=0.015, mat=mat_shutter))
    else:
        sgn = -1.0 if face == "-x" else 1.0
        out.append(make_box_at(f"{prefix}_Gl", (0.08, w - 0.12, h - 0.12), loc=(x + sgn * 0.02, y, z), bevel=0.01, mat=mat_glass))
        out.append(make_box_at(f"{prefix}_FrL", (0.18, 0.10, h + 0.04), loc=(x + sgn * 0.05, y - w * 0.5, z), bevel=0.015, mat=mat_frame))
        out.append(make_box_at(f"{prefix}_FrR", (0.18, 0.10, h + 0.04), loc=(x + sgn * 0.05, y + w * 0.5, z), bevel=0.015, mat=mat_frame))
        out.append(make_box_at(f"{prefix}_FrT", (0.18, w + 0.12, 0.10), loc=(x + sgn * 0.05, y, z + h * 0.5), bevel=0.015, mat=mat_frame))
        out.append(make_box_at(f"{prefix}_FrB", (0.18, w + 0.12, 0.10), loc=(x + sgn * 0.05, y, z - h * 0.5), bevel=0.015, mat=mat_frame))
        out.append(make_box_at(f"{prefix}_MulV", (0.14, 0.06, h - 0.04), loc=(x + sgn * 0.06, y, z), bevel=0.01, mat=mat_frame))
        out.append(make_box_at(f"{prefix}_MulH", (0.14, w - 0.04, 0.06), loc=(x + sgn * 0.06, y, z + h * 0.06), bevel=0.01, mat=mat_frame))
        if mat_sill is not None:
            out.append(make_box_at(f"{prefix}_Sill", (0.28, w + 0.28, 0.14), loc=(x + sgn * 0.11, y, z - h * 0.5 - 0.08), bevel=0.02, mat=mat_sill))
            out.append(make_box_at(f"{prefix}_Lint", (0.24, w + 0.26, 0.15), loc=(x + sgn * 0.09, y, z + h * 0.5 + 0.09), bevel=0.02, mat=mat_sill))
    return out


def make_framed_door(prefix, w, h, loc, mat_door, mat_frame, mat_iron, mat_stone, mat_brass):
    """Recessed heavy timber doorway with carved stone surround, threshold step, iron hinge straps & brass pull."""
    x, y, z = loc  # z = center height of door
    z_bot = z - h * 0.5
    return [
        # Threshold step
        make_box_at(f"{prefix}_Step", (w + 0.55, 0.72, 0.18), loc=(x, y - 0.28, max(0.09, z_bot + 0.06)), bevel=0.03, mat=mat_stone),
        # Carved surround posts + heavy lintel beam
        make_box_at(f"{prefix}_JambL", (0.20, 0.26, h + 0.12), loc=(x - w * 0.5 - 0.08, y - 0.04, z + 0.04), bevel=0.02, mat=mat_frame),
        make_box_at(f"{prefix}_JambR", (0.20, 0.26, h + 0.12), loc=(x + w * 0.5 + 0.08, y - 0.04, z + 0.04), bevel=0.02, mat=mat_frame),
        make_box_at(f"{prefix}_Head", (w + 0.44, 0.30, 0.22), loc=(x, y - 0.06, z + h * 0.5 + 0.12), bevel=0.025, mat=mat_frame),
        # Recessed heavy plank door leaf
        make_box_at(f"{prefix}_Leaf", (w, 0.14, h), loc=(x, y - 0.01, z), bevel=0.02, mat=mat_door),
        # Vertical center seam & twin forged iron hinge straps
        make_box_at(f"{prefix}_Hinge1", (w * 0.72, 0.04, 0.09), loc=(x - w * 0.10, y - 0.09, z + h * 0.24), bevel=0.008, mat=mat_iron),
        make_box_at(f"{prefix}_Hinge2", (w * 0.72, 0.04, 0.09), loc=(x - w * 0.10, y - 0.09, z - h * 0.24), bevel=0.008, mat=mat_iron),
        # Brass door ring handle
        make_rod(f"{prefix}_Handle", (x + w * 0.32, y - 0.10, z - 0.06), (x + w * 0.32, y - 0.16, z - 0.06), 0.065, 0.065, 8, mat_brass),
    ]


def make_draped_canopy(name, width, depth, thickness=0.06, sag=0.14, valance_drop=0.34,
                       loc=(0, 0, 0), rot_deg=(0, 0, 0), mat=None):
    """Subdivided softly-sagging cloth canopy with a scalloped hanging valance skirt along the -Y front edge!"""
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    nx, ny = 8, 5
    top_g, bot_g = [], []
    for iy in range(ny + 1):
        ty = iy / ny
        y = (ty - 0.5) * depth
        rt, rb = [], []
        for ix in range(nx + 1):
            tx = ix / nx
            x = (tx - 0.5) * width
            # Natural cloth catenary sag between support poles + soft fabric ripples
            z_sag = -sag * math.sin(math.pi * tx) * math.sin(math.pi * ty) - 0.025 * math.sin(tx * math.pi * 4.0)
            rt.append(bm.verts.new((x, y, z_sag + thickness * 0.5)))
            rb.append(bm.verts.new((x, y, z_sag - thickness * 0.5)))
        top_g.append(rt)
        bot_g.append(rb)
    for iy in range(ny):
        for ix in range(nx):
            bm.faces.new((top_g[iy][ix], top_g[iy][ix + 1], top_g[iy + 1][ix + 1], top_g[iy + 1][ix]))
            bm.faces.new((bot_g[iy][ix + 1], bot_g[iy][ix], bot_g[iy + 1][ix], bot_g[iy + 1][ix + 1]))
    for ix in range(nx):
        bm.faces.new((bot_g[0][ix], bot_g[0][ix + 1], top_g[0][ix + 1], top_g[0][ix]))
        bm.faces.new((top_g[ny][ix], top_g[ny][ix + 1], bot_g[ny][ix + 1], bot_g[ny][ix]))
    for iy in range(ny):
        bm.faces.new((top_g[iy][0], bot_g[iy][0], bot_g[iy + 1][0], top_g[iy + 1][0]))
        bm.faces.new((bot_g[iy][nx], top_g[iy][nx], top_g[iy + 1][nx], bot_g[iy + 1][nx]))

    # Scalloped 3D-thick hanging valance along front edge (iy = 0, y = -depth*0.5)
    if valance_drop > 0.02:
        val_tf, val_bf, val_tb, val_bb = [], [], [], []
        for ix in range(nx + 1):
            tx = ix / nx
            x = (tx - 0.5) * width
            scallop = valance_drop * (0.72 + 0.28 * abs(math.sin(tx * math.pi * 2.0)))
            y0 = -depth * 0.5
            z0 = top_g[0][ix].co.z
            val_tf.append(bm.verts.new((x, y0 - 0.035, z0)))
            val_bf.append(bm.verts.new((x, y0 - 0.055, z0 - scallop)))
            val_tb.append(bm.verts.new((x, y0 + 0.005, z0)))
            val_bb.append(bm.verts.new((x, y0 - 0.015, z0 - scallop)))
        for ix in range(nx):
            bm.faces.new((val_tf[ix], val_bf[ix], val_bf[ix + 1], val_tf[ix + 1]))
            bm.faces.new((val_tb[ix + 1], val_bb[ix + 1], val_bb[ix], val_tb[ix]))
            bm.faces.new((val_bf[ix], val_bb[ix], val_bb[ix + 1], val_bf[ix + 1]))
        bm.faces.new((val_tb[0], val_bb[0], val_bf[0], val_tf[0]))
        bm.faces.new((val_tf[nx], val_bf[nx], val_bb[nx], val_tb[nx]))

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(obj)
    if mat is not None:
        obj.data.materials.append(mat)
    for p in obj.data.polygons:
        p.use_smooth = True
    _box_uv(obj, scale=0.6)
    obj.location = Vector(loc)
    obj.rotation_euler = Euler((math.radians(rot_deg[0]), math.radians(rot_deg[1]), math.radians(rot_deg[2])), "XYZ")
    return obj


def make_corner_quoins(prefix, hw, hd, z_bot, z_top, mat, loc=(0, 0)):
    """Staggered carved limestone corner quoins giving masonry buildings authentic depth."""
    ox, oy = loc
    out = []
    n_courses = max(3, int((z_top - z_bot) / 0.52))
    step = (z_top - z_bot) / n_courses
    for ci in range(n_courses):
        zc = z_bot + (ci + 0.5) * step
        wide = (ci % 2 == 0)
        sx = 0.52 if wide else 0.34
        sy = 0.34 if wide else 0.52
        for sx_sgn in (-1.0, 1.0):
            for sy_sgn in (-1.0, 1.0):
                out.append(make_box_at(
                    f"{prefix}_Q_{ci}_{int(sx_sgn)}_{int(sy_sgn)}",
                    (sx, sy, step * 0.84),
                    loc=(ox + sx_sgn * (hw - sx * 0.42), oy + sy_sgn * (hd - sy * 0.42), zc),
                    bevel=0.02,
                    mat=mat,
                ))
    return out


def make_eave_brackets(prefix, width, depth, eave_z, mat, count=5, loc=(0, 0)):
    """Exposed timber rafter-tail brackets along the front (-Y) and back (+Y) eaves."""
    ox, oy = loc
    out = []
    for i in range(count):
        tx = (i / max(1, count - 1)) - 0.5
        x = ox + tx * (width - 0.6)
        for sgn in (-1.0, 1.0):
            out.append(make_box_at(
                f"{prefix}_Brk_{i}_{int(sgn)}",
                (0.16, 0.46, 0.24),
                loc=(x, oy + sgn * (depth * 0.5 + 0.16), eave_z - 0.16),
                bevel=0.015,
                mat=mat,
            ))
    return out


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
    """Creates a rich PBR architectural material multiplying a real tiled texture by a palette tint."""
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


def build_town_buildings():
    reset_scene()
    # Rich PBR-textured architectural palette!
    mat_stone = make_tinted_pbr_mat("TB_Stone", "stone_pillar", (0.94, 0.90, 0.82), rough=0.88, normal_strength=0.85)
    mat_limestone = make_tinted_pbr_mat("TB_Limestone", "stone_flagstone", (1.00, 0.95, 0.86), rough=0.84, normal_strength=0.65)
    mat_plaster = make_tinted_pbr_mat("TB_Plaster", "terrain_soil", (1.05, 0.98, 0.88), rough=0.90, normal_strength=0.35)
    mat_plaster_warm = make_tinted_pbr_mat("TB_PlasterWarm", "terrain_soil", (0.98, 0.86, 0.72), rough=0.90, normal_strength=0.38)
    mat_wood = make_tinted_pbr_mat("TB_Timber", "stone_pillar", (0.36, 0.24, 0.15), rough=0.86, normal_strength=0.70)
    mat_plank = make_tinted_pbr_mat("TB_Plank", "stone_pillar", (0.54, 0.38, 0.24), rough=0.82, normal_strength=0.60)
    mat_soot_stone = make_tinted_pbr_mat("TB_SootStone", "stone_pillar", (0.42, 0.40, 0.38), rough=0.92, normal_strength=0.95)
    mat_brick = make_tinted_pbr_mat("TB_Brick", "stone_flagstone", (0.72, 0.34, 0.24), rough=0.86, normal_strength=0.80)
    mat_slate = make_tinted_pbr_mat("TB_SlateRoof", "stone_flagstone", (0.32, 0.38, 0.48), rough=0.78, normal_strength=0.85)
    mat_terracotta = make_tinted_pbr_mat("TB_TerracottaRoof", "stone_flagstone", (0.82, 0.42, 0.26), rough=0.80, normal_strength=0.80)
    mat_iron = make_tinted_pbr_mat("TB_Iron", "delver_plate", (0.28, 0.30, 0.34), rough=0.42, metal=0.82, normal_strength=0.55)
    mat_steel = make_tinted_pbr_mat("TB_Steel", "delver_plate", (0.68, 0.72, 0.78), rough=0.30, metal=0.92, normal_strength=0.40)
    mat_brass = make_tinted_pbr_mat("TB_Brass", "delver_plate", (0.92, 0.72, 0.30), rough=0.32, metal=0.88, normal_strength=0.40)

    mat_canvas_red = make_flat_mat("TB_CanvasRed", (0.66, 0.19, 0.15), rough=0.90)
    mat_canvas_cream = make_flat_mat("TB_CanvasCream", (0.86, 0.80, 0.66), rough=0.90)
    mat_canvas_blue = make_flat_mat("TB_CanvasBlue", (0.16, 0.33, 0.56), rough=0.88)
    mat_canvas_gold = make_flat_mat("TB_CanvasGold", (0.80, 0.60, 0.20), rough=0.86)
    mat_canvas_ochre = make_flat_mat("TB_CanvasOchre", (0.68, 0.44, 0.18), rough=0.88)
    mat_canvas_green = make_flat_mat("TB_CanvasGreen", (0.22, 0.42, 0.25), rough=0.88)
    mat_warm = make_flat_mat("TB_WarmGlow", (1.0, 0.78, 0.34), rough=0.20, emission=(1.0, 0.68, 0.24), em_strength=3.0)
    mat_ember = make_flat_mat("TB_EmberGlow", (1.0, 0.38, 0.08), rough=0.25, emission=(1.0, 0.34, 0.06), em_strength=5.4)
    mat_cyan = make_flat_mat("TB_CyanGlow", (0.36, 0.92, 1.0), rough=0.16, emission=(0.24, 0.88, 1.0), em_strength=3.4)
    mat_water = make_flat_mat("TB_Water", (0.14, 0.48, 0.62), rough=0.12, metal=0.10)
    mat_herb = make_flat_mat("TB_HerbGreen", (0.24, 0.44, 0.22), rough=0.88)
    mat_flower = make_flat_mat("TB_Flower", (0.78, 0.30, 0.24), rough=0.85)
    mat_door = make_flat_mat("TB_Door", (0.18, 0.12, 0.08), rough=0.86)
    mat_coal = make_flat_mat("TB_Coal", (0.10, 0.10, 0.11), rough=0.95)
    mat_sack = make_flat_mat("TB_Sack", (0.66, 0.56, 0.40), rough=0.94)

    # =========================================================================
    # 1. ArchivistGuildHall (Grand Flagship Civic & Library Guild Hall!)
    #    Front faces -Y in Blender (+Z in Godot)
    # =========================================================================
    parts = [
        # Stepped pale-stone plinth foundation & front steps
        make_box_at("GH_Plinth", (10.6, 7.8, 0.48), loc=(0, -0.30, 0.24), bevel=0.06, mat=mat_stone),
        make_box_at("GH_Steps1", (5.6, 1.6, 0.24), loc=(0, -4.55, 0.12), bevel=0.04, mat=mat_limestone),
        make_box_at("GH_Steps2", (4.8, 1.0, 0.24), loc=(0, -4.20, 0.36), bevel=0.04, mat=mat_limestone),
        # Main 2-story carved limestone hall body + string course & cornice
        make_box_at("GH_Main", (9.8, 6.2, 4.9), loc=(0, 0.15, 2.93), bevel=0.07, mat=mat_stone),
        make_box_at("GH_StringCourse", (10.05, 6.45, 0.24), loc=(0, 0.15, 2.95), bevel=0.03, mat=mat_limestone),
        make_box_at("GH_Cornice", (10.35, 6.75, 0.38), loc=(0, 0.15, 5.45), bevel=0.05, mat=mat_limestone),
        # Iconic Archivist Observatory Cupola & glowing crystal astrolabe dome on the ridge!
        make_box_at("GH_CupBase", (2.6, 2.6, 1.15), loc=(0, 0.15, 7.65), bevel=0.06, mat=mat_limestone),
        make_rod("GH_CupP1", (-0.98, -0.82, 8.2), (-0.98, -0.82, 9.55), 0.11, 0.10, 8, mat_limestone),
        make_rod("GH_CupP2", (0.98, -0.82, 8.2), (0.98, -0.82, 9.55), 0.11, 0.10, 8, mat_limestone),
        make_rod("GH_CupP3", (-0.98, 1.12, 8.2), (-0.98, 1.12, 9.55), 0.11, 0.10, 8, mat_limestone),
        make_rod("GH_CupP4", (0.98, 1.12, 8.2), (0.98, 1.12, 9.55), 0.11, 0.10, 8, mat_limestone),
        make_rod("GH_Crystal", (0, 0.15, 8.35), (0, 0.15, 9.45), 0.42, 0.08, 6, mat_cyan),
        make_rod("GH_Dome", (0, 0.15, 9.50), (0, 0.15, 10.60), 1.42, 0.16, 12, mat_brass),
        make_rod("GH_Spire", (0, 0.15, 10.55), (0, 0.15, 11.45), 0.08, 0.02, 8, mat_brass),
        # Classical 4-column front portico + clean architrave + true triangular pediment!
        make_rod("GH_Col1", (-2.65, -3.75, 0.48), (-2.65, -3.75, 4.65), 0.26, 0.22, 10, mat_limestone),
        make_rod("GH_Col2", (-0.95, -3.75, 0.48), (-0.95, -3.75, 4.65), 0.26, 0.22, 10, mat_limestone),
        make_rod("GH_Col3", (0.95, -3.75, 0.48), (0.95, -3.75, 4.65), 0.26, 0.22, 10, mat_limestone),
        make_rod("GH_Col4", (2.65, -3.75, 0.48), (2.65, -3.75, 4.65), 0.26, 0.22, 10, mat_limestone),
        make_box_at("GH_PortRoof", (6.2, 2.1, 0.44), loc=(0, -3.35, 4.86), bevel=0.05, mat=mat_limestone),
        make_gable_prism("GH_Pediment", 6.1, 1.9, 1.35, loc=(0, -3.35, 5.06), axis="y", mat=mat_limestone),
        # Glowing cyan Archivist crest medallion cleanly centered on the front pediment!
        make_rod("GH_CrestRing", (0, -4.32, 5.60), (0, -4.40, 5.60), 0.46, 0.46, 12, mat_brass),
        make_rod("GH_CrestGem", (0, -4.38, 5.60), (0, -4.46, 5.60), 0.28, 0.14, 6, mat_cyan),
        # Grand carved double doors (open stone surround so oak leaves & brass strip stand proud!)
        make_box_at("GH_DoorJambL", (0.28, 0.36, 3.15), loc=(-1.05, -2.98, 2.02), bevel=0.04, mat=mat_limestone),
        make_box_at("GH_DoorJambR", (0.28, 0.36, 3.15), loc=(1.05, -2.98, 2.02), bevel=0.04, mat=mat_limestone),
        make_box_at("GH_DoorLintel", (2.46, 0.40, 0.32), loc=(0, -3.00, 3.48), bevel=0.04, mat=mat_limestone),
        make_box_at("GH_Door", (1.84, 0.18, 2.86), loc=(0, -3.04, 1.91), bevel=0.03, mat=mat_door),
        make_box_at("GH_DoorBar", (0.10, 0.06, 2.84), loc=(0, -3.14, 1.91), bevel=0.01, mat=mat_brass),
        make_box_at("GH_DoorH1", (1.68, 0.05, 0.10), loc=(0, -3.14, 2.62), bevel=0.01, mat=mat_iron),
        make_box_at("GH_DoorH2", (1.68, 0.05, 0.10), loc=(0, -3.14, 1.24), bevel=0.01, mat=mat_iron),
        make_rod("GH_RingL", (-0.28, -3.15, 1.80), (-0.28, -3.22, 1.80), 0.075, 0.075, 8, mat_brass),
        make_rod("GH_RingR", (0.28, -3.15, 1.80), (0.28, -3.22, 1.80), 0.075, 0.075, 8, mat_brass),
        # Sculpted royal-indigo & gold Archivist Guild banners hanging cleanly from portico columns!
        make_box_at("GH_BanL", (0.74, 0.08, 2.38), loc=(-2.65, -4.06, 2.95), bevel=0.02, mat=mat_canvas_blue),
        make_box_at("GH_BanLTrim", (0.78, 0.09, 0.18), loc=(-2.65, -4.07, 1.84), bevel=0.01, mat=mat_canvas_gold),
        make_box_at("GH_BanLCrst", (0.22, 0.10, 0.72), loc=(-2.65, -4.08, 3.05), bevel=0.02, mat=mat_canvas_gold),
        make_box_at("GH_BanLG", (0.86, 0.14, 0.18), loc=(-2.65, -4.06, 4.14), bevel=0.01, mat=mat_brass),
        make_box_at("GH_BanR", (0.74, 0.08, 2.38), loc=(2.65, -4.06, 2.95), bevel=0.02, mat=mat_canvas_blue),
        make_box_at("GH_BanRTrim", (0.78, 0.09, 0.18), loc=(2.65, -4.07, 1.84), bevel=0.01, mat=mat_canvas_gold),
        make_box_at("GH_BanRCrst", (0.22, 0.10, 0.72), loc=(2.65, -4.08, 3.05), bevel=0.02, mat=mat_canvas_gold),
        make_box_at("GH_BanRG", (0.86, 0.14, 0.18), loc=(2.65, -4.06, 4.14), bevel=0.01, mat=mat_brass),
        # Corner pilasters
        make_box_at("GH_Pil1", (0.55, 0.55, 5.2), loc=(-4.85, -2.90, 2.95), bevel=0.04, mat=mat_limestone),
        make_box_at("GH_Pil2", (0.55, 0.55, 5.2), loc=(4.85, -2.90, 2.95), bevel=0.04, mat=mat_limestone),
    ]
    # Tall warm mullioned library windows with carved sills & cross-muntins (2 tiers front + sides!)
    for wname, wx, wy, wz, wh, wface in [
        ("GH_WFL1", -3.75, -2.96, 1.75, 1.65, "-y"),
        ("GH_WFR1", 3.75, -2.96, 1.75, 1.65, "-y"),
        ("GH_WFL2", -3.75, -2.96, 4.08, 1.55, "-y"),
        ("GH_WFR2", 3.75, -2.96, 4.08, 1.55, "-y"),
        ("GH_WSL1", -4.92, -0.8, 3.95, 1.65, "-x"),
        ("GH_WSL2", -4.92, 1.2, 3.95, 1.65, "-x"),
        ("GH_WSR1", 4.92, -0.8, 3.95, 1.65, "+x"),
        ("GH_WSR2", 4.92, 1.2, 3.95, 1.65, "+x"),
    ]:
        parts += make_mullioned_window(wname, 1.12, wh, (wx, wy, wz), face=wface, mat_glass=mat_warm, mat_frame=mat_wood, mat_sill=mat_limestone)
    parts += make_eave_brackets("GH", 9.8, 6.2, 5.55, mat_limestone, count=7, loc=(0, 0.15))
    parts += make_pitched_roof("GH", 9.8, 6.2, eave_z=5.55, ridge_h=1.95, overhang=0.55, roof_mat=mat_slate, gable_mat=mat_stone, ridge_mat=mat_brass, axis="x", loc=(0, 0.15, 0))
    o = join_objects("ArchivistGuildHall", parts)
    o.location = Vector((0.0, 0.0, 0.0))

    # =========================================================================
    # 2. BlacksmithSmithy (Unmistakable Open-Bay Stone & Timber Smithy!)
    #    Rear half = enclosed stone workshop & towering chimney;
    #    Front half = open-air flagged smithy workyard patio so isometric camera
    #    directly sees the roaring hearth, glowing anvil, quenching trough & rack!
    # =========================================================================
    parts = [
        # Paved soot-darkened stone smithy apron (extends generously forward!)
        make_box_at("BS_Floor", (8.6, 7.6, 0.22), loc=(0, -0.5, 0.11), bevel=0.04, mat=mat_soot_stone),
        # Rear stone smithy workshop shell (back + side walls)
        make_box_at("BS_BackWall", (8.0, 0.55, 3.2), loc=(0, 2.85, 1.70), bevel=0.05, mat=mat_stone),
        make_box_at("BS_LeftWall", (0.55, 4.2, 3.2), loc=(-3.75, 1.0, 1.70), bevel=0.05, mat=mat_stone),
        make_box_at("BS_RightWall", (0.55, 3.2, 3.1), loc=(3.75, 1.5, 1.65), bevel=0.05, mat=mat_stone),
        # Open timber-post porch overhang sheltering ONLY the rear/mid forge bay
        # (leaves the front workyard patio completely open to view from above!)
        make_rod("BS_PostFL", (-3.7, -1.0, 0.2), (-3.7, -1.0, 3.25), 0.17, 0.15, 6, mat_wood),
        make_rod("BS_PostFM", (0.2, -1.0, 0.2), (0.2, -1.0, 3.25), 0.17, 0.15, 6, mat_wood),
        make_rod("BS_PostFR", (3.7, -1.0, 0.2), (3.7, -1.0, 3.25), 0.17, 0.15, 6, mat_wood),
        make_box_at("BS_FrontBeam", (7.8, 0.28, 0.30), loc=(0, -1.0, 3.18), bevel=0.03, mat=mat_wood),
        # MASSIVE tapered fieldstone & red-brick blacksmith chimney + roaring open forge hearth!
        make_box_at("BS_HearthBase", (2.8, 2.3, 1.25), loc=(-2.05, 0.85, 0.80), bevel=0.06, mat=mat_brick),
        make_box_at("BS_Coals", (1.95, 1.45, 0.44), loc=(-2.05, 0.45, 1.48), bevel=0.05, mat=mat_ember),
        make_box_at("BS_Hood", (2.4, 1.95, 1.35), loc=(-2.05, 1.05, 2.95), bevel=0.06, mat=mat_soot_stone),
        make_box_at("BS_Chim1", (1.80, 1.70, 2.8), loc=(-2.05, 1.35, 4.75), bevel=0.06, mat=mat_soot_stone),
        make_box_at("BS_Chim2", (1.35, 1.35, 2.3), loc=(-2.05, 1.35, 6.95), bevel=0.05, mat=mat_brick),
        make_box_at("BS_ChimCap", (1.68, 1.68, 0.28), loc=(-2.05, 1.35, 8.15), bevel=0.03, mat=mat_soot_stone),
        # (Hero anvil is placed cleanly on the open front patio via SmithyAnvilStation in village_clutter.glb!)
        # Open-Patio Wooden Water-Quenching Trough (clearly visible turquoise water!)
        make_box_at("BS_Trough", (1.50, 0.85, 0.72), loc=(1.35, -2.45, 0.54), bevel=0.04, mat=mat_plank),
        make_box_at("BS_Water", (1.28, 0.65, 0.12), loc=(1.35, -2.45, 0.86), bevel=0.01, mat=mat_water),
        # Open-Patio Glowing Charcoal Brazier + Coal Bin
        make_box_at("BS_CoalBin", (1.55, 1.10, 0.66), loc=(-3.05, -2.45, 0.52), bevel=0.03, mat=mat_wood),
        make_box_at("BS_CoalPile", (1.30, 0.90, 0.46), loc=(-3.05, -2.45, 0.86), bevel=0.08, mat=mat_coal),
        # Forged Weapon & Shield Display Rack on right patio!
        make_box_at("BS_RackBase", (2.3, 0.72, 0.24), loc=(2.45, -0.35, 0.30), bevel=0.03, mat=mat_plank),
        make_rod("BS_RackP1", (1.4, -0.35, 0.3), (1.4, -0.35, 2.05), 0.075, 0.075, 6, mat_wood),
        make_rod("BS_RackP2", (3.5, -0.35, 0.3), (3.5, -0.35, 2.05), 0.075, 0.075, 6, mat_wood),
        make_box_at("BS_RackBar", (2.3, 0.15, 0.15), loc=(2.45, -0.35, 1.85), bevel=0.02, mat=mat_wood),
        make_box_at("BS_Blade1", (0.16, 0.08, 1.35), loc=(1.90, -0.45, 1.20), bevel=0.02, mat=mat_steel),
        make_box_at("BS_Blade2", (0.18, 0.08, 1.45), loc=(2.45, -0.45, 1.22), bevel=0.02, mat=mat_steel),
        make_box_at("BS_Blade3", (0.30, 0.10, 1.35), loc=(3.02, -0.45, 1.20), bevel=0.02, mat=mat_brass),
        # Swinging wrought-iron Smithy Sign ("Anvil & Hammer" glowing ember emblem) on tall post!
        make_rod("BS_SignPost", (3.85, -3.55, 0.2), (3.85, -3.55, 3.25), 0.12, 0.11, 6, mat_wood),
        make_rod("BS_SignArm", (3.85, -3.55, 3.05), (5.05, -3.55, 3.05), 0.05, 0.05, 6, mat_iron),
        make_box_at("BS_SignBoard", (1.05, 0.12, 0.78), loc=(4.52, -3.55, 2.48), bevel=0.03, mat=mat_iron),
        make_box_at("BS_SignEmblem", (0.62, 0.16, 0.32), loc=(4.52, -3.55, 2.48), bevel=0.02, mat=mat_ember),
        # Hanging warm forge lantern at front eave
        make_rod("BS_Lantern", (0.2, -1.05, 2.55), (0.2, -1.05, 2.95), 0.16, 0.13, 8, mat_warm),
    ]
    # Watertight pitched slate roof covering ONLY the rear 4.2m workshop bay (y = -1.1..+3.1)
    parts += make_pitched_roof("BS", 8.0, 4.2, eave_z=3.25, ridge_h=1.55, overhang=0.45, roof_mat=mat_slate, gable_mat=mat_stone, ridge_mat=mat_wood, axis="x", loc=(0, 0.95, 0))
    o = join_objects("BlacksmithSmithy", parts)
    o.location = Vector((16.0, 0.0, 0.0))

    # =========================================================================
    # 3. MarketPavilion (Grand Open-Air Covered Market Hall!)
    # =========================================================================
    parts = [
        make_box_at("MP_Floor", (8.8, 5.6, 0.22), loc=(0, 0, 0.11), bevel=0.04, mat=mat_limestone),
        make_box_at("MP_Pl1", (0.62, 0.62, 0.55), loc=(-3.8, -2.2, 0.45), bevel=0.04, mat=mat_stone),
        make_box_at("MP_Pl2", (0.62, 0.62, 0.55), loc=(0.0, -2.2, 0.45), bevel=0.04, mat=mat_stone),
        make_box_at("MP_Pl3", (0.62, 0.62, 0.55), loc=(3.8, -2.2, 0.45), bevel=0.04, mat=mat_stone),
        make_box_at("MP_Pl4", (0.62, 0.62, 0.55), loc=(-3.8, 2.2, 0.45), bevel=0.04, mat=mat_stone),
        make_box_at("MP_Pl5", (0.62, 0.62, 0.55), loc=(0.0, 2.2, 0.45), bevel=0.04, mat=mat_stone),
        make_box_at("MP_Pl6", (0.62, 0.62, 0.55), loc=(3.8, 2.2, 0.45), bevel=0.04, mat=mat_stone),
        make_rod("MP_P1", (-3.8, -2.2, 0.6), (-3.8, -2.2, 3.55), 0.16, 0.15, 6, mat_wood),
        make_rod("MP_P2", (0.0, -2.2, 0.6), (0.0, -2.2, 3.55), 0.16, 0.15, 6, mat_wood),
        make_rod("MP_P3", (3.8, -2.2, 0.6), (3.8, -2.2, 3.55), 0.16, 0.15, 6, mat_wood),
        make_rod("MP_P4", (-3.8, 2.2, 0.6), (-3.8, 2.2, 3.55), 0.16, 0.15, 6, mat_wood),
        make_rod("MP_P5", (0.0, 2.2, 0.6), (0.0, 2.2, 3.55), 0.16, 0.15, 6, mat_wood),
        make_rod("MP_P6", (3.8, 2.2, 0.6), (3.8, 2.2, 3.55), 0.16, 0.15, 6, mat_wood),
        # Perimeter eaves beams + sculpted scalloped striped market valance!
        make_box_at("MP_BeamF", (8.2, 0.26, 0.26), loc=(0, -2.2, 3.45), bevel=0.03, mat=mat_wood),
        make_box_at("MP_BeamB", (8.2, 0.26, 0.26), loc=(0, 2.2, 3.45), bevel=0.03, mat=mat_wood),
        make_draped_canopy("MP_Val1", 1.98, 0.36, thickness=0.05, sag=0.03, valance_drop=0.42, loc=(-2.85, -2.20, 3.36), mat=mat_canvas_red),
        make_draped_canopy("MP_Val2", 1.98, 0.36, thickness=0.05, sag=0.03, valance_drop=0.42, loc=(-0.95, -2.20, 3.36), mat=mat_canvas_cream),
        make_draped_canopy("MP_Val3", 1.98, 0.36, thickness=0.05, sag=0.03, valance_drop=0.42, loc=(0.95, -2.20, 3.36), mat=mat_canvas_red),
        make_draped_canopy("MP_Val4", 1.98, 0.36, thickness=0.05, sag=0.03, valance_drop=0.42, loc=(2.85, -2.20, 3.36), mat=mat_canvas_cream),
        # Diagonal knee braces under the timber pavilion eaves
        make_rod("MP_Br1", (-3.8, -2.2, 2.85), (-3.1, -2.2, 3.45), 0.08, 0.08, 6, mat_wood),
        make_rod("MP_Br2", (3.8, -2.2, 2.85), (3.1, -2.2, 3.45), 0.08, 0.08, 6, mat_wood),
        make_rod("MP_Br3", (0.0, -2.2, 2.85), (-0.65, -2.2, 3.45), 0.08, 0.08, 6, mat_wood),
        make_rod("MP_Br4", (0.0, -2.2, 2.85), (0.65, -2.2, 3.45), 0.08, 0.08, 6, mat_wood),
        # Long merchant trestle tables packed with wares!
        make_box_at("MP_TblL", (3.1, 1.15, 0.96), loc=(-1.95, -0.35, 0.68), bevel=0.03, mat=mat_plank),
        make_box_at("MP_TblR", (3.1, 1.15, 0.96), loc=(1.95, -0.35, 0.68), bevel=0.03, mat=mat_plank),
        make_box_at("MP_Sack1", (0.72, 0.56, 0.68), loc=(-2.8, 1.15, 0.54), bevel=0.14, mat=mat_sack),
        make_box_at("MP_Sack2", (0.68, 0.54, 0.62), loc=(-2.0, 1.25, 0.51), bevel=0.14, mat=mat_sack),
        make_rod("MP_Amp1", (-2.6, -0.35, 1.16), (-2.6, -0.35, 1.72), 0.20, 0.10, 10, mat_terracotta),
        make_rod("MP_Amp2", (-2.0, -0.25, 1.16), (-2.0, -0.25, 1.65), 0.18, 0.09, 10, mat_brass),
        make_box_at("MP_Crate1", (0.85, 0.68, 0.46), loc=(-1.1, -0.35, 1.38), bevel=0.03, mat=mat_wood),
        make_box_at("MP_Cloth1", (0.90, 0.34, 0.30), loc=(1.2, -0.35, 1.32), bevel=0.06, mat=mat_canvas_blue),
        make_box_at("MP_Cloth2", (0.90, 0.34, 0.30), loc=(2.2, -0.35, 1.32), bevel=0.06, mat=mat_canvas_red),
        make_box_at("MP_Cloth3", (0.86, 0.34, 0.30), loc=(1.7, -0.35, 1.60), bevel=0.06, mat=mat_canvas_gold),
        make_rod("MP_Bar1", (2.8, 1.15, 0.2), (2.8, 1.15, 1.15), 0.38, 0.38, 10, mat_plank),
        make_rod("MP_Bar2", (1.9, 1.25, 0.2), (1.9, 1.25, 1.15), 0.38, 0.38, 10, mat_plank),
        make_rod("MP_LanL", (-1.9, -2.2, 2.65), (-1.9, -2.2, 3.15), 0.16, 0.12, 8, mat_warm),
        make_rod("MP_LanR", (1.9, -2.2, 2.65), (1.9, -2.2, 3.15), 0.16, 0.12, 8, mat_warm),
    ]
    parts += make_pitched_roof("MP", 8.4, 4.8, eave_z=3.55, ridge_h=1.45, overhang=0.55, roof_mat=mat_terracotta, gable_mat=mat_wood, ridge_mat=mat_wood, axis="x")
    o = join_objects("MarketPavilion", parts)
    o.location = Vector((30.0, 0.0, 0.0))

    # =========================================================================
    # 4. MarketStallProduce, MarketStallCloth, MarketStallTools, MarketBuntingArch
    # =========================================================================
    def _build_stall(name, loc, c1, c2, kind):
        st = [
            make_box_at(f"{name}_Cnt", (3.6, 1.15, 0.96), loc=(0, 0, 0.48), bevel=0.03, mat=mat_plank),
            make_box_at(f"{name}_CntTop", (3.78, 1.28, 0.10), loc=(0, 0, 0.96), bevel=0.02, mat=mat_wood),
            make_rod(f"{name}_P1", (-1.75, -0.52, 0), (-1.75, -0.52, 2.68), 0.085, 0.085, 6, mat_wood),
            make_rod(f"{name}_P2", (1.75, -0.52, 0), (1.75, -0.52, 2.68), 0.085, 0.085, 6, mat_wood),
            make_rod(f"{name}_P3", (-1.75, 0.92, 0), (-1.75, 0.92, 2.26), 0.085, 0.085, 6, mat_wood),
            make_rod(f"{name}_P4", (1.75, 0.92, 0), (1.75, 0.92, 2.26), 0.085, 0.085, 6, mat_wood),
            # Front & back canopy rails + sculpted draped striped cloth awnings w/ scalloped valances!
            make_box_at(f"{name}_RailF", (3.68, 0.10, 0.10), loc=(0, -0.52, 2.62), bevel=0.015, mat=mat_wood),
            make_box_at(f"{name}_RailB", (3.68, 0.10, 0.10), loc=(0, 0.92, 2.22), bevel=0.015, mat=mat_wood),
            make_draped_canopy(f"{name}_C1", 0.96, 2.15, thickness=0.055, sag=0.09, valance_drop=0.34, loc=(-1.35, 0.20, 2.48), rot_deg=(-14.0, 0, 0), mat=c1),
            make_draped_canopy(f"{name}_C2", 0.96, 2.15, thickness=0.055, sag=0.09, valance_drop=0.34, loc=(-0.45, 0.20, 2.48), rot_deg=(-14.0, 0, 0), mat=c2),
            make_draped_canopy(f"{name}_C3", 0.96, 2.15, thickness=0.055, sag=0.09, valance_drop=0.34, loc=(0.45, 0.20, 2.48), rot_deg=(-14.0, 0, 0), mat=c1),
            make_draped_canopy(f"{name}_C4", 0.96, 2.15, thickness=0.055, sag=0.09, valance_drop=0.34, loc=(1.35, 0.20, 2.48), rot_deg=(-14.0, 0, 0), mat=c2),
        ]
        if kind == "produce":
            st += [
                make_box_at(f"{name}_B1", (0.82, 0.62, 0.34), loc=(-1.05, 0.0, 1.13), bevel=0.04, mat=mat_wood),
                make_box_at(f"{name}_Pr1", (0.70, 0.50, 0.22), loc=(-1.05, 0.0, 1.32), bevel=0.06, mat=mat_flower),
                make_box_at(f"{name}_B2", (0.82, 0.62, 0.34), loc=(0.0, 0.0, 1.13), bevel=0.04, mat=mat_wood),
                make_box_at(f"{name}_Pr2", (0.70, 0.50, 0.22), loc=(0.0, 0.0, 1.32), bevel=0.06, mat=mat_herb),
                make_rod(f"{name}_J1", (1.05, 0.0, 0.96), (1.05, 0.0, 1.44), 0.18, 0.10, 8, mat_terracotta),
                make_box_at(f"{name}_Sack", (0.64, 0.52, 0.62), loc=(1.45, -0.75, 0.31), bevel=0.12, mat=mat_sack),
            ]
        elif kind == "cloth":
            st += [
                make_box_at(f"{name}_Drape", (3.4, 0.12, 0.72), loc=(0, -0.58, 0.60), bevel=0.02, mat=c1),
                make_rod(f"{name}_R1", (-1.35, 0.0, 1.12), (-0.45, 0.0, 1.12), 0.16, 0.16, 10, mat_canvas_blue),
                make_rod(f"{name}_R2", (-0.30, 0.0, 1.12), (0.60, 0.0, 1.12), 0.16, 0.16, 10, mat_canvas_gold),
                make_rod(f"{name}_R3", (0.75, 0.0, 1.12), (1.55, 0.0, 1.12), 0.16, 0.16, 10, mat_canvas_red),
                make_rod(f"{name}_R4", (-0.75, 0.0, 1.40), (0.20, 0.0, 1.40), 0.15, 0.15, 10, mat_canvas_cream),
            ]
        else:
            st += [
                make_box_at(f"{name}_Cr", (0.95, 0.65, 0.44), loc=(-1.0, 0.0, 1.18), bevel=0.03, mat=mat_wood),
                make_rod(f"{name}_Lan1", (0.05, 0.0, 0.96), (0.05, 0.0, 1.38), 0.14, 0.11, 8, mat_warm),
                make_rod(f"{name}_Lan2", (0.55, 0.05, 0.96), (0.55, 0.05, 1.34), 0.13, 0.10, 8, mat_brass),
                make_rod(f"{name}_Rope", (1.20, 0.0, 0.96), (1.20, 0.0, 1.24), 0.24, 0.22, 10, mat_sack),
                make_rod(f"{name}_Bar", (-1.55, -0.78, 0.0), (-1.55, -0.78, 0.88), 0.34, 0.34, 10, mat_plank),
            ]
        obj = join_objects(name, st)
        obj.location = Vector(loc)

    _build_stall("MarketStallProduce", (0.0, 14.0, 0.0), mat_canvas_red, mat_canvas_cream, "produce")
    _build_stall("MarketStallCloth", (8.0, 14.0, 0.0), mat_canvas_blue, mat_canvas_gold, "cloth")
    _build_stall("MarketStallTools", (16.0, 14.0, 0.0), mat_canvas_ochre, mat_slate, "tools")
    _build_stall("MarketCanopyStall", (24.0, 14.0, 0.0), mat_canvas_red, mat_canvas_cream, "produce")

    parts = [
        make_rod("MB_PostL", (-2.9, 0, 0), (-2.9, 0, 4.1), 0.14, 0.12, 8, mat_wood),
        make_rod("MB_PostR", (2.9, 0, 0), (2.9, 0, 4.1), 0.14, 0.12, 8, mat_wood),
        make_box_at("MB_Beam", (6.2, 0.20, 0.24), loc=(0, 0, 3.85), bevel=0.03, mat=mat_wood),
        make_rod("MB_Lantern", (0, 0, 3.25), (0, 0, 3.75), 0.18, 0.14, 8, mat_warm),
    ]
    pennant_mats = [mat_canvas_red, mat_canvas_gold, mat_canvas_blue, mat_canvas_cream, mat_canvas_red, mat_canvas_gold]
    for pi, px in enumerate([-2.2, -1.35, -0.55, 0.55, 1.35, 2.2]):
        parts.append(make_box_at(f"MB_Pen{pi}", (0.48, 0.08, 0.56), loc=(px, 0, 3.45), bevel=0.02, mat=pennant_mats[pi]))
    o = join_objects("MarketBuntingArch", parts)
    o.location = Vector((32.0, 14.0, 0.0))

    # =========================================================================
    # 5. THREE DISTINCT RESIDENTIAL FRONTIER HOMES (Watertight Pitched Roofs!)
    # =========================================================================
    # 5A. TownHouseTwoStory (Half-timbered 2-story gabled town home!)
    parts = [
        make_box_at("TH_Base", (5.8, 4.6, 2.45), loc=(0, 0, 1.22), bevel=0.06, mat=mat_stone),
        make_box_at("TH_Upper", (6.3, 5.1, 2.35), loc=(0, 0, 3.60), bevel=0.05, mat=mat_plaster),
        make_box_at("TH_BeamM", (6.42, 5.22, 0.22), loc=(0, 0, 2.48), bevel=0.02, mat=mat_wood),
        make_box_at("TH_BeamT", (6.42, 5.22, 0.22), loc=(0, 0, 4.72), bevel=0.02, mat=mat_wood),
        # Half-timber vertical posts on upper story
        make_box_at("TH_V1", (0.20, 5.24, 2.25), loc=(-3.10, 0, 3.60), bevel=0.02, mat=mat_wood),
        make_box_at("TH_V2", (0.20, 5.24, 2.25), loc=(0.0, 0, 3.60), bevel=0.02, mat=mat_wood),
        make_box_at("TH_V3", (0.20, 5.24, 2.25), loc=(3.10, 0, 3.60), bevel=0.02, mat=mat_wood),
        make_box_at("TH_Chim", (0.95, 0.95, 7.1), loc=(2.2, 1.35, 3.55), bevel=0.04, mat=mat_brick),
        make_box_at("TH_ChimCap", (1.16, 1.16, 0.22), loc=(2.2, 1.35, 7.12), bevel=0.02, mat=mat_soot_stone),
        make_box_at("TH_FlBox", (1.42, 0.34, 0.26), loc=(1.3, -2.52, 0.80), bevel=0.02, mat=mat_wood),
        make_box_at("TH_Flw", (1.28, 0.26, 0.22), loc=(1.3, -2.52, 1.00), bevel=0.04, mat=mat_flower),
        # Half-timber diagonal braces under upper overhang
        make_rod("TH_Diag1", (-3.05, -2.58, 2.55), (-2.25, -2.58, 3.35), 0.07, 0.07, 6, mat_wood),
        make_rod("TH_Diag2", (3.05, -2.58, 2.55), (2.25, -2.58, 3.35), 0.07, 0.07, 6, mat_wood),
    ]
    parts += make_framed_door("TH_Door", 1.15, 2.05, (-1.0, -2.30, 1.05), mat_door, mat_wood, mat_iron, mat_limestone, mat_brass)
    parts += make_mullioned_window("TH_W1", 1.25, 1.02, (1.3, -2.30, 1.48), "-y", mat_warm, mat_wood, mat_limestone)
    parts += make_mullioned_window("TH_W2L", 1.10, 1.05, (-1.45, -2.55, 3.65), "-y", mat_warm, mat_wood, mat_limestone, mat_canvas_blue)
    parts += make_mullioned_window("TH_W2R", 1.10, 1.05, (1.45, -2.55, 3.65), "-y", mat_warm, mat_wood, mat_limestone, mat_canvas_blue)
    parts += make_corner_quoins("TH", 2.90, 2.30, 0.05, 2.40, mat_limestone)
    parts += make_eave_brackets("TH", 6.3, 5.1, 4.78, mat_wood, count=5)
    parts += make_pitched_roof("TH", 6.3, 5.1, eave_z=4.78, ridge_h=1.75, overhang=0.45, roof_mat=mat_slate, gable_mat=mat_plaster, ridge_mat=mat_wood, axis="x")
    o = join_objects("TownHouseTwoStory", parts)
    o.location = Vector((0.0, 26.0, 0.0))

    # 5B. LimestoneCottage (Cozy Mediterranean/Colorado stone home with terracotta roof & porch!)
    parts = [
        make_box_at("LC_Body", (5.6, 4.4, 2.75), loc=(0, 0, 1.38), bevel=0.07, mat=mat_limestone),
        make_box_at("LC_Chim", (0.88, 0.88, 5.0), loc=(-2.0, 1.3, 2.50), bevel=0.05, mat=mat_stone),
        make_box_at("LC_ChimCap", (1.08, 1.08, 0.20), loc=(-2.0, 1.3, 5.02), bevel=0.02, mat=mat_soot_stone),
        make_box_at("LC_Porch", (3.6, 1.45, 0.16), loc=(0, -2.92, 2.30), rot_deg=(12.0, 0, 0), bevel=0.02, mat=mat_plank),
        make_rod("LC_P1", (-1.65, -3.55, 0), (-1.65, -3.55, 2.18), 0.09, 0.09, 6, mat_wood),
        make_rod("LC_P2", (1.65, -3.55, 0), (1.65, -3.55, 2.18), 0.09, 0.09, 6, mat_wood),
        make_box_at("LC_Bench", (1.35, 0.45, 0.46), loc=(1.55, -2.85, 0.23), bevel=0.03, mat=mat_plank),
        make_box_at("LC_Wood", (1.15, 0.55, 0.65), loc=(-2.15, -2.65, 0.32), bevel=0.04, mat=mat_wood),
        make_rod("LC_Pot", (0.92, -2.55, 0), (0.92, -2.55, 0.48), 0.22, 0.26, 8, mat_terracotta),
        make_rod("LC_Shrub", (0.92, -2.55, 0.44), (0.92, -2.55, 0.88), 0.30, 0.18, 8, mat_herb),
    ]
    parts += make_framed_door("LC_Door", 1.15, 2.02, (0.0, -2.20, 1.04), mat_door, mat_wood, mat_iron, mat_stone, mat_brass)
    parts += make_mullioned_window("LC_WL", 1.05, 0.96, (-1.7, -2.20, 1.48), "-y", mat_warm, mat_wood, mat_stone, mat_canvas_green)
    parts += make_mullioned_window("LC_WR", 1.05, 0.96, (1.7, -2.20, 1.48), "-y", mat_warm, mat_wood, mat_stone, mat_canvas_green)
    parts += make_corner_quoins("LC", 2.80, 2.20, 0.05, 2.68, mat_stone)
    parts += make_eave_brackets("LC", 5.6, 4.4, 2.75, mat_wood, count=5)
    parts += make_pitched_roof("LC", 5.6, 4.4, eave_z=2.75, ridge_h=1.45, overhang=0.45, roof_mat=mat_terracotta, gable_mat=mat_limestone, ridge_mat=mat_terracotta, axis="x")
    o = join_objects("LimestoneCottage", parts)
    o.location = Vector((12.0, 26.0, 0.0))

    # 5C. CraftsmanHome (L-shaped stone-and-plaster artisan home with side wing!)
    parts = [
        make_box_at("CH_Main", (5.4, 4.8, 3.05), loc=(-0.8, 0, 1.52), bevel=0.06, mat=mat_plaster_warm),
        make_box_at("CH_Wing", (2.6, 3.6, 2.35), loc=(2.6, 0.5, 1.18), bevel=0.05, mat=mat_stone),
        make_box_at("CH_WRoof", (3.0, 4.0, 0.24), loc=(2.65, 0.5, 2.52), rot_deg=(0, 14.0, 0), bevel=0.03, mat=mat_slate),
        make_box_at("CH_Chim", (0.90, 0.90, 5.4), loc=(-2.4, 1.5, 2.70), bevel=0.04, mat=mat_stone),
        make_box_at("CH_ChimCap", (1.10, 1.10, 0.20), loc=(-2.4, 1.5, 5.42), bevel=0.02, mat=mat_soot_stone),
        make_draped_canopy("CH_Awning", 2.45, 1.32, thickness=0.05, sag=0.08, valance_drop=0.28, loc=(2.5, -1.65, 2.08), rot_deg=(12.0, 0, 0), mat=mat_canvas_ochre),
        make_rod("CH_Bar1", (2.2, -1.6, 0), (2.2, -1.6, 0.88), 0.32, 0.32, 10, mat_plank),
        make_box_at("CH_Crate", (0.82, 0.65, 0.62), loc=(3.1, -1.55, 0.31), bevel=0.03, mat=mat_wood),
    ]
    parts += make_framed_door("CH_Door", 1.12, 2.04, (-0.8, -2.40, 1.04), mat_door, mat_wood, mat_iron, mat_limestone, mat_brass)
    parts += make_mullioned_window("CH_WL", 1.08, 1.00, (-2.3, -2.40, 1.56), "-y", mat_warm, mat_wood, mat_limestone, mat_canvas_green)
    parts += make_mullioned_window("CH_WR", 1.08, 1.00, (0.75, -2.40, 1.56), "-y", mat_warm, mat_wood, mat_limestone, mat_canvas_green)
    parts += make_eave_brackets("CH", 5.4, 4.8, 3.05, mat_wood, count=5, loc=(-0.8, 0))
    parts += make_pitched_roof("CH", 5.4, 4.8, eave_z=3.05, ridge_h=1.55, overhang=0.45, roof_mat=mat_terracotta, gable_mat=mat_plaster_warm, ridge_mat=mat_wood, axis="x", loc=(-0.8, 0, 0))
    o = join_objects("CraftsmanHome", parts)
    o.location = Vector((24.0, 26.0, 0.0))

    # =========================================================================
    # 6. TavernInn ("The Sunken Flask" — 2-story half-timbered stone tavern!)
    # =========================================================================
    parts = [
        make_box_at("TI_Base", (7.4, 5.2, 2.7), loc=(0, 0, 1.35), bevel=0.06, mat=mat_stone),
        make_box_at("TI_Upper", (8.0, 5.8, 2.5), loc=(0, 0, 3.85), bevel=0.05, mat=mat_plaster),
        make_box_at("TI_BeamH1", (8.12, 5.92, 0.22), loc=(0, 0, 2.70), bevel=0.02, mat=mat_wood),
        make_box_at("TI_BeamH2", (8.12, 5.92, 0.22), loc=(0, 0, 5.02), bevel=0.02, mat=mat_wood),
        make_box_at("TI_BeamV1", (0.22, 5.94, 2.40), loc=(-3.92, 0, 3.85), bevel=0.02, mat=mat_wood),
        make_box_at("TI_BeamV2", (0.22, 5.94, 2.40), loc=(-1.30, 0, 3.85), bevel=0.02, mat=mat_wood),
        make_box_at("TI_BeamV3", (0.22, 5.94, 2.40), loc=(1.30, 0, 3.85), bevel=0.02, mat=mat_wood),
        make_box_at("TI_BeamV4", (0.22, 5.94, 2.40), loc=(3.92, 0, 3.85), bevel=0.02, mat=mat_wood),
        # Half-timber diagonal bracing on Tavern facade
        make_rod("TI_DiagL", (-3.85, -2.92, 2.80), (-3.15, -2.92, 3.55), 0.08, 0.08, 6, mat_wood),
        make_rod("TI_DiagR", (3.85, -2.92, 2.80), (3.15, -2.92, 3.55), 0.08, 0.08, 6, mat_wood),
        make_box_at("TI_Chim", (1.15, 1.15, 7.8), loc=(3.1, 1.6, 3.90), bevel=0.05, mat=mat_stone),
        make_box_at("TI_ChimCap", (1.38, 1.38, 0.24), loc=(3.1, 1.6, 7.82), bevel=0.03, mat=mat_soot_stone),
        make_box_at("TI_PorchRoof", (5.4, 1.80, 0.20), loc=(0, -3.45, 2.42), rot_deg=(10.0, 0, 0), bevel=0.03, mat=mat_plank),
        make_rod("TI_PostL", (-2.4, -4.18, 0), (-2.4, -4.18, 2.30), 0.11, 0.11, 6, mat_wood),
        make_rod("TI_PostR", (2.4, -4.18, 0), (2.4, -4.18, 2.30), 0.11, 0.11, 6, mat_wood),
        make_rod("TI_Keg1", (-3.1, -3.2, 0), (-3.1, -3.2, 0.95), 0.34, 0.34, 10, mat_plank),
        make_rod("TI_Keg2", (-2.3, -3.4, 0), (-2.3, -3.4, 0.88), 0.32, 0.32, 10, mat_plank),
        make_rod("TI_SignArm", (2.4, -4.18, 2.15), (3.55, -4.18, 2.15), 0.04, 0.04, 6, mat_iron),
        make_box_at("TI_Sign", (0.92, 0.08, 0.68), loc=(3.1, -4.18, 1.70), bevel=0.02, mat=mat_brass),
        make_box_at("TI_Bench", (1.65, 0.48, 0.46), loc=(1.65, -3.55, 0.23), bevel=0.03, mat=mat_plank),
    ]
    parts += make_framed_door("TI_Door", 1.35, 2.18, (0.0, -2.60, 1.12), mat_door, mat_wood, mat_iron, mat_limestone, mat_brass)
    parts += make_mullioned_window("TI_WL1", 1.25, 1.05, (-2.2, -2.60, 1.48), "-y", mat_warm, mat_wood, mat_limestone)
    parts += make_mullioned_window("TI_WR1", 1.25, 1.05, (2.2, -2.60, 1.48), "-y", mat_warm, mat_wood, mat_limestone)
    parts += make_mullioned_window("TI_WL2", 1.15, 1.05, (-2.6, -2.90, 3.90), "-y", mat_warm, mat_wood, mat_limestone, mat_canvas_red)
    parts += make_mullioned_window("TI_WC2", 1.15, 1.05, (0.0, -2.90, 3.90), "-y", mat_warm, mat_wood, mat_limestone, mat_canvas_red)
    parts += make_mullioned_window("TI_WR2", 1.15, 1.05, (2.6, -2.90, 3.90), "-y", mat_warm, mat_wood, mat_limestone, mat_canvas_red)
    parts += make_corner_quoins("TI", 3.70, 2.60, 0.05, 2.65, mat_limestone)
    parts += make_eave_brackets("TI", 8.0, 5.8, 5.08, mat_wood, count=6)
    parts += make_pitched_roof("TI", 8.0, 5.8, eave_z=5.08, ridge_h=1.95, overhang=0.50, roof_mat=mat_slate, gable_mat=mat_plaster, ridge_mat=mat_wood, axis="x")
    o = join_objects("TavernInn", parts)
    o.location = Vector((0.0, 40.0, 0.0))

    # =========================================================================
    # 7. ApothecaryHouse (Herbalist & Tonic Shop with glowing vial shelf!)
    # =========================================================================
    parts = [
        make_box_at("AP_Base", (5.2, 4.4, 2.9), loc=(0, 0, 1.45), bevel=0.06, mat=mat_stone),
        make_box_at("AP_Counter", (2.4, 0.85, 0.95), loc=(1.1, -2.75, 0.48), bevel=0.03, mat=mat_plank),
        make_rod("AP_Flask1", (0.5, -2.75, 0.96), (0.5, -2.75, 1.38), 0.12, 0.05, 8, mat_cyan),
        make_rod("AP_Flask2", (1.0, -2.75, 0.96), (1.0, -2.75, 1.32), 0.11, 0.05, 8, mat_warm),
        make_rod("AP_Flask3", (1.5, -2.75, 0.96), (1.5, -2.75, 1.42), 0.12, 0.05, 8, mat_herb),
        make_draped_canopy("AP_Awning", 2.85, 1.38, thickness=0.05, sag=0.09, valance_drop=0.30, loc=(1.1, -2.85, 2.40), rot_deg=(12.0, 0, 0), mat=mat_herb),
        make_box_at("AP_Chim", (0.88, 0.88, 5.1), loc=(-1.9, 1.4, 2.55), bevel=0.04, mat=mat_stone),
    ]
    parts += make_framed_door("AP_Door", 1.10, 2.04, (-1.1, -2.20, 1.04), mat_door, mat_wood, mat_iron, mat_limestone, mat_brass)
    parts += make_mullioned_window("AP_Win", 1.56, 1.05, (1.1, -2.20, 1.56), "-y", mat_cyan, mat_wood, mat_limestone)
    parts += make_corner_quoins("AP", 2.60, 2.20, 0.05, 2.82, mat_limestone)
    parts += make_eave_brackets("AP", 5.2, 4.4, 2.90, mat_wood, count=5)
    parts += make_pitched_roof("AP", 5.2, 4.4, eave_z=2.90, ridge_h=1.45, overhang=0.45, roof_mat=mat_terracotta, gable_mat=mat_stone, ridge_mat=mat_wood, axis="x")
    o = join_objects("ApothecaryHouse", parts)
    o.location = Vector((12.0, 40.0, 0.0))

    # =========================================================================
    # 8. ArchivistChapel (Pale-limestone sanctuary with bell gable & lancets!)
    # =========================================================================
    parts = [
        make_box_at("AC_Nave", (5.8, 7.6, 4.2), loc=(0, 0, 2.10), bevel=0.07, mat=mat_stone),
        make_box_at("AC_GableTower", (2.2, 0.65, 2.4), loc=(0, -3.55, 6.70), bevel=0.05, mat=mat_limestone),
        make_rod("AC_Bell", (0, -3.55, 6.15), (0, -3.55, 6.85), 0.36, 0.14, 10, mat_brass),
        make_box_at("AC_But1", (0.55, 0.65, 3.6), loc=(-3.1, 0.0, 1.80), bevel=0.04, mat=mat_limestone),
        make_box_at("AC_But2", (0.55, 0.65, 3.6), loc=(3.1, 0.0, 1.80), bevel=0.04, mat=mat_limestone),
    ]
    parts += make_framed_door("AC_Door", 1.75, 2.70, (0, -3.80, 1.38), mat_door, mat_limestone, mat_iron, mat_limestone, mat_brass)
    parts += make_mullioned_window("AC_LanC", 0.85, 1.55, (0, -3.80, 3.95), "-y", mat_cyan, mat_wood, mat_limestone)
    parts += make_mullioned_window("AC_SW1", 0.90, 1.85, (-2.90, -1.6, 2.35), "-x", mat_warm, mat_wood, mat_limestone)
    parts += make_mullioned_window("AC_SW2", 0.90, 1.85, (-2.90, 1.6, 2.35), "-x", mat_warm, mat_wood, mat_limestone)
    parts += make_mullioned_window("AC_SW3", 0.90, 1.85, (2.90, -1.6, 2.35), "+x", mat_warm, mat_wood, mat_limestone)
    parts += make_mullioned_window("AC_SW4", 0.90, 1.85, (2.90, 1.6, 2.35), "+x", mat_warm, mat_wood, mat_limestone)
    parts += make_corner_quoins("AC", 2.90, 3.80, 0.05, 4.10, mat_limestone)
    parts += make_pitched_roof("AC", 5.8, 7.6, eave_z=4.20, ridge_h=2.05, overhang=0.45, roof_mat=mat_slate, gable_mat=mat_stone, ridge_mat=mat_brass, axis="y")
    o = join_objects("ArchivistChapel", parts)
    o.location = Vector((24.0, 40.0, 0.0))

    # =========================================================================
    # 9. SupplyBarnDepot & 10. GateWatchTower
    # =========================================================================
    parts = [
        make_box_at("SB_Back", (6.2, 0.45, 3.0), loc=(0, 1.8, 1.50), bevel=0.04, mat=mat_plank),
        make_box_at("SB_SideL", (0.42, 4.0, 3.0), loc=(-3.0, 0, 1.50), bevel=0.04, mat=mat_plank),
        make_box_at("SB_SideR", (0.42, 4.0, 3.0), loc=(3.0, 0, 1.50), bevel=0.04, mat=mat_plank),
        make_rod("SB_P1", (-3.0, -1.9, 0), (-3.0, -1.9, 3.0), 0.14, 0.14, 6, mat_wood),
        make_rod("SB_P2", (0.0, -1.9, 0), (0.0, -1.9, 3.0), 0.14, 0.14, 6, mat_wood),
        make_rod("SB_P3", (3.0, -1.9, 0), (3.0, -1.9, 3.0), 0.14, 0.14, 6, mat_wood),
        make_box_at("SB_Roof", (6.9, 4.8, 0.28), loc=(0, 0.0, 3.22), rot_deg=(-10.0, 0, 0), bevel=0.04, mat=mat_slate),
        make_box_at("SB_Cr1", (1.2, 1.2, 1.1), loc=(-1.8, 0.6, 0.55), bevel=0.04, mat=mat_wood),
        make_box_at("SB_Cr2", (1.0, 1.0, 0.95), loc=(-1.7, 0.55, 1.55), bevel=0.04, mat=mat_plank),
        make_box_at("SB_Cr3", (1.3, 1.1, 1.05), loc=(1.6, 0.7, 0.52), bevel=0.04, mat=mat_wood),
        make_rod("SB_Bar1", (0.4, 0.6, 0), (0.4, 0.6, 1.0), 0.38, 0.38, 10, mat_plank),
        make_rod("SB_Bar2", (-0.4, 0.8, 0), (-0.4, 0.8, 1.0), 0.38, 0.38, 10, mat_plank),
        make_rod("SB_Lantern", (0.0, -1.85, 2.35), (0.0, -1.85, 2.75), 0.14, 0.12, 8, mat_warm),
    ]
    o = join_objects("SupplyBarnDepot", parts)
    o.location = Vector((36.0, 40.0, 0.0))

    parts = [
        make_box_at("GT_Base", (3.9, 3.9, 1.6), loc=(0, 0, 0.80), bevel=0.06, mat=mat_stone),
        make_box_at("GT_Shaft", (3.3, 3.3, 5.2), loc=(0, 0, 4.10), bevel=0.06, mat=mat_stone),
        make_box_at("GT_Crown", (3.8, 3.8, 0.55), loc=(0, 0, 6.80), bevel=0.05, mat=mat_limestone),
        make_box_at("GT_Win", (0.55, 0.15, 1.15), loc=(0, -1.68, 4.50), bevel=0.02, mat=mat_warm),
        make_box_at("GT_Braz", (0.95, 0.95, 0.65), loc=(0, 0, 7.40), bevel=0.04, mat=mat_warm),
    ]
    for mx in (-1.5, 0.0, 1.5):
        for my in (-1.5, 1.5):
            parts.append(make_box_at(f"GT_M_{mx}_{my}", (0.72, 0.48, 0.78), loc=(mx, my, 7.45), bevel=0.03, mat=mat_limestone))
    o = join_objects("GateWatchTower", parts)
    o.location = Vector((46.0, 40.0, 0.0))

    out_path = os.path.join(ROOT_DIR, "game", "assets", "models", "town_buildings.glb")
    export_glb(out_path)


if __name__ == "__main__":
    build_town_buildings()
