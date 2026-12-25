"""Shared Blender 5.3 helpers for Pale Strata 3D models, PBR materials, and glTF export."""

import math
import os
import bpy
import bmesh
from mathutils import Vector, Euler, Matrix


def reset_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def load_pbr_material(
    name: str,
    tex_dir: str,
    stem: str = "",
    base_color=(0.45, 0.43, 0.40, 1.0),
    metallic: float = 0.0,
    roughness: float = 0.72,
    emission_color=None,
    emission_strength: float = 0.0,
    uv_scale: float = 1.0,
) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Base Color"].default_value = base_color
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if emission_color is not None and emission_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = emission_color
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    if stem:
        albedo_path = os.path.join(tex_dir, f"{stem}_albedo.png")
        normal_path = os.path.join(tex_dir, f"{stem}_normal.png")
        rough_path = os.path.join(tex_dir, f"{stem}_roughness.png")

        tex_coord = nt.nodes.new("ShaderNodeTexCoord")
        mapping = nt.nodes.new("ShaderNodeMapping")
        mapping.inputs["Scale"].default_value = (uv_scale, uv_scale, uv_scale)
        nt.links.new(tex_coord.outputs["UV"], mapping.inputs["Vector"])

        if os.path.isfile(albedo_path):
            img_node = nt.nodes.new("ShaderNodeTexImage")
            img = bpy.data.images.load(albedo_path, check_existing=True)
            img.pack()
            img_node.image = img
            nt.links.new(mapping.outputs["Vector"], img_node.inputs["Vector"])
            # Subtle tint multiply if base_color != white
            if base_color != (1.0, 1.0, 1.0, 1.0):
                mix = nt.nodes.new("ShaderNodeMix")
                mix.data_type = "RGBA"
                mix.blend_type = "MULTIPLY"
                mix.inputs["Factor"].default_value = 0.35
                mix.inputs[7].default_value = base_color
                nt.links.new(img_node.outputs["Color"], mix.inputs[6])
                nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])
            else:
                nt.links.new(img_node.outputs["Color"], bsdf.inputs["Base Color"])

        if os.path.isfile(rough_path):
            r_node = nt.nodes.new("ShaderNodeTexImage")
            r_img = bpy.data.images.load(rough_path, check_existing=True)
            r_img.colorspace_settings.name = "Non-Color"
            r_img.pack()
            r_node.image = r_img
            nt.links.new(mapping.outputs["Vector"], r_node.inputs["Vector"])
            nt.links.new(r_node.outputs["Color"], bsdf.inputs["Roughness"])

        if os.path.isfile(normal_path):
            n_node = nt.nodes.new("ShaderNodeTexImage")
            n_img = bpy.data.images.load(normal_path, check_existing=True)
            n_img.colorspace_settings.name = "Non-Color"
            n_img.pack()
            n_node.image = n_img
            n_map = nt.nodes.new("ShaderNodeNormalMap")
            n_map.inputs["Strength"].default_value = 0.85
            nt.links.new(mapping.outputs["Vector"], n_node.inputs["Vector"])
            nt.links.new(n_node.outputs["Color"], n_map.inputs["Color"])
            nt.links.new(n_map.outputs["Normal"], bsdf.inputs["Normal"])

    return mat


def apply_box_uv(obj: bpy.types.Object, scale: float = 1.0) -> None:
    """Fast cubic tri-planar UV unwrap so every bevel/face receives crisp seamless PBR textures."""
    mesh = obj.data
    bm = bmesh.new()
    bm.from_mesh(mesh)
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
    bm.to_mesh(mesh)
    bm.free()


def shade_smooth(obj: bpy.types.Object) -> None:
    for poly in obj.data.polygons:
        poly.use_smooth = True


def add_bevel_and_subsurf(obj: bpy.types.Object, bevel_width: float = 0.02, segments: int = 2, subsurf: int = 0) -> None:
    if bevel_width > 0.0:
        bev = obj.modifiers.new(name="Bevel", type="BEVEL")
        bev.width = bevel_width
        bev.segments = segments
        bev.limit_method = "ANGLE"
    if subsurf > 0:
        sub = obj.modifiers.new(name="Subsurf", type="SUBSURF")
        sub.levels = subsurf
        sub.render_levels = subsurf
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    for mod in list(obj.modifiers):
        bpy.ops.object.modifier_apply(modifier=mod.name)
    obj.select_set(False)


def make_tapered_limb(
    name: str,
    length: float,
    r_bottom: float,
    r_top: float,
    segments: int = 12,
    mat: bpy.types.Material = None,
    uv_scale: float = 1.6,
) -> bpy.types.Object:
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    bmesh.ops.create_cone(
        bm,
        cap_ends=True,
        cap_tris=False,
        segments=segments,
        radius1=r_bottom,
        radius2=r_top,
        depth=length,
    )
    # Shift so base is at z=0 and top at z=length
    bmesh.ops.translate(bm, verts=bm.verts, vec=Vector((0.0, 0.0, length * 0.5)))
    bm.to_mesh(mesh)
    bm.free()
    add_bevel_and_subsurf(obj, bevel_width=min(r_bottom, r_top) * 0.16, segments=2)
    apply_box_uv(obj, uv_scale)
    shade_smooth(obj)
    if mat:
        obj.data.materials.append(mat)
    return obj


def make_beveled_box(
    name: str,
    size_xyz,
    bevel: float = 0.025,
    mat: bpy.types.Material = None,
    uv_scale: float = 1.0,
    center_offset=(0.0, 0.0, 0.0),
) -> bpy.types.Object:
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    sx, sy, sz = size_xyz
    bmesh.ops.scale(bm, verts=bm.verts, vec=Vector((sx, sy, sz)))
    bmesh.ops.translate(bm, verts=bm.verts, vec=Vector(center_offset))
    bm.to_mesh(mesh)
    bm.free()
    if bevel > 0.0:
        add_bevel_and_subsurf(obj, bevel_width=bevel, segments=2)
    apply_box_uv(obj, uv_scale)
    shade_smooth(obj)
    if mat:
        obj.data.materials.append(mat)
    return obj


def make_sphere(
    name: str,
    radius: float,
    scale_xyz=(1.0, 1.0, 1.0),
    mat: bpy.types.Material = None,
    uv_scale: float = 2.0,
) -> bpy.types.Object:
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=16, v_segments=12, radius=radius)
    bmesh.ops.scale(bm, verts=bm.verts, vec=Vector(scale_xyz))
    bm.to_mesh(mesh)
    bm.free()
    apply_box_uv(obj, uv_scale)
    shade_smooth(obj)
    if mat:
        obj.data.materials.append(mat)
    return obj


def bind_mesh_to_bone(mesh_obj: bpy.types.Object, arm_obj: bpy.types.Object, bone_name: str) -> None:
    """Rigidly skins an armor/limb piece to a single armature bone for clean glTF skeletal export."""
    vg = mesh_obj.vertex_groups.new(name=bone_name)
    all_verts = [v.index for v in mesh_obj.data.vertices]
    vg.add(all_verts, 1.0, "REPLACE")
    mod = mesh_obj.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm_obj
    mesh_obj.parent = arm_obj


def add_pose_action(
    arm_obj: bpy.types.Object,
    action_name: str,
    frame_end: int,
    keyframes: dict,
) -> bpy.types.Action:
    """
    Create a named skeletal animation Action and push it to NLA for glTF multi-action export.
    keyframes: { frame_int: { bone_name: {"rot": (rx_deg, ry_deg, rz_deg), "loc": (x,y,z)} } }
    """
    if arm_obj.animation_data is None:
        arm_obj.animation_data_create()

    action = bpy.data.actions.new(name=action_name)
    arm_obj.animation_data.action = action
    bpy.context.scene.frame_start = 1
    bpy.context.scene.frame_end = frame_end

    # Reset all pose bones before authoring this clip
    for pb in arm_obj.pose.bones:
        pb.rotation_mode = "XYZ"
        pb.rotation_euler = (0.0, 0.0, 0.0)
        pb.location = (0.0, 0.0, 0.0)

    for frame in sorted(keyframes.keys()):
        bpy.context.scene.frame_set(frame)
        bone_map = keyframes[frame]
        for bone_name, vals in bone_map.items():
            pb = arm_obj.pose.bones.get(bone_name)
            if pb is None:
                continue
            pb.rotation_mode = "XYZ"
            if "rot" in vals:
                rx, ry, rz = vals["rot"]
                pb.rotation_euler = (math.radians(rx), math.radians(ry), math.radians(rz))
                pb.keyframe_insert(data_path="rotation_euler", frame=frame)
            if "loc" in vals:
                pb.location = Vector(vals["loc"])
                pb.keyframe_insert(data_path="location", frame=frame)

    # Push action to NLA track so glTF exports all clips cleanly
    track = arm_obj.animation_data.nla_tracks.new()
    track.name = action_name
    strip = track.strips.new(action_name, 1, action)
    strip.action_frame_start = 1
    strip.action_frame_end = frame_end
    arm_obj.animation_data.action = None
    return action


def export_glb(filepath: str) -> None:
    os.makedirs(os.path.dirname(filepath), exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=filepath,
        export_format="GLB",
        export_yup=True,
        export_apply=False,
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
        export_animations=True,
        export_animation_mode="NLA_TRACKS",
        export_nla_strips=True,
        export_nla_strips_merged_animation_name="",
        export_optimize_animation_size=False,
    )
    print(f"Exported GLB -> {filepath}")
