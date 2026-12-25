#!/usr/bin/env python3
"""
Synthesizes Normal and Roughness PBR maps from albedo images (JPG/PNG) using
Blender's built-in Python (bpy + numpy), plus generates high-res procedural
hammered dark iron & ochre-bronze relic armor PBR maps when needed.

Run via:
    blender --background --python tools/art_gen/make_pbr_maps.py -- <input_dir> <output_dir>
"""

import os
import sys
import numpy as np
import bpy


def load_image_rgba(path: str, max_size: int = 1024) -> np.ndarray:
    img = bpy.data.images.load(path, check_existing=False)
    w, h = img.size[0], img.size[1]
    if w > max_size or h > max_size:
        img.scale(max_size, max_size)
        w, h = max_size, max_size
    arr = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(arr)
    bpy.data.images.remove(img)
    return arr.reshape((h, w, 4))


def save_image_rgba(arr: np.ndarray, path: str, is_non_color: bool = False) -> None:
    h, w, _ = arr.shape
    img = bpy.data.images.new(os.path.basename(path), width=w, height=h, alpha=True)
    if is_non_color:
        img.colorspace_settings.name = "Non-Color"
    clipped = np.clip(arr, 0.0, 1.0).astype(np.float32)
    img.pixels.foreach_set(clipped.ravel())
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)


def make_normal_and_roughness(
    albedo: np.ndarray,
    normal_strength: float = 3.2,
    rough_min: float = 0.45,
    rough_max: float = 0.92,
):
    """Compute tileable tangent-space normal map and roughness map from luminance."""
    lum = 0.299 * albedo[:, :, 0] + 0.587 * albedo[:, :, 1] + 0.114 * albedo[:, :, 2]

    # Multi-scale Sobel gradient (fine detail + medium relief) using periodic roll
    gx = (
        np.roll(lum, -1, axis=1) - np.roll(lum, 1, axis=1)
        + 0.5 * (np.roll(lum, -2, axis=1) - np.roll(lum, 2, axis=1))
    )
    gy = (
        np.roll(lum, -1, axis=0) - np.roll(lum, 1, axis=0)
        + 0.5 * (np.roll(lum, -2, axis=0) - np.roll(lum, 2, axis=0))
    )

    nx = -gx * normal_strength
    ny = -gy * normal_strength
    nz = np.ones_like(lum)
    norm_len = np.sqrt(nx * nx + ny * ny + nz * nz) + 1e-6
    nx /= norm_len
    ny /= norm_len
    nz /= norm_len

    normal = np.ones_like(albedo)
    normal[:, :, 0] = nx * 0.5 + 0.5
    normal[:, :, 1] = ny * 0.5 + 0.5
    normal[:, :, 2] = nz * 0.5 + 0.5
    normal[:, :, 3] = 1.0

    # Darker crevices are rougher; raised worn highlights are smoother
    inv_lum = 1.0 - np.clip((lum - lum.min()) / (lum.max() - lum.min() + 1e-5), 0.0, 1.0)
    r_val = rough_min + inv_lum * (rough_max - rough_min)
    rough = np.ones_like(albedo)
    rough[:, :, 0] = r_val
    rough[:, :, 1] = r_val
    rough[:, :, 2] = r_val
    rough[:, :, 3] = 1.0

    return normal, rough


def generate_procedural_iron_plate(size: int = 1024):
    """High-res seamless hammered dark gunmetal iron + worn ochre-bronze patina."""
    rng = np.random.default_rng(7711)
    y, x = np.mgrid[0:size, 0:size].astype(np.float32) / float(size)
    tau = 2.0 * np.pi

    # Layered periodic trigonometric octaves for hammered iron relief + pitting
    h_map = np.zeros((size, size), dtype=np.float32)
    for freq, amp in [(6, 0.30), (13, 0.22), (29, 0.16), (61, 0.10), (113, 0.06)]:
        ph1 = rng.uniform(0, tau)
        ph2 = rng.uniform(0, tau)
        h_map += amp * np.sin(x * tau * freq + ph1) * np.cos(y * tau * freq + ph2)

    # Fine diagonal brush / forging scratches
    scratch = np.sin((x * 1.0 + y * 0.35) * tau * 85.0) * 0.04
    scratch += np.sin((x * 0.4 - y * 1.0) * tau * 64.0) * 0.03
    grain = rng.normal(0.0, 0.04, (size, size)).astype(np.float32)
    h_map = h_map + scratch + grain
    h_norm = (h_map - h_map.min()) / (h_map.max() - h_map.min() + 1e-5)

    # Dark hammered iron base + warm ochre-bronze edge wear + dusty strata crevices
    albedo = np.ones((size, size, 4), dtype=np.float32)
    wear = np.clip((h_norm - 0.58) / 0.42, 0.0, 1.0)
    dust = np.clip((0.26 - h_norm) / 0.26, 0.0, 1.0)

    # Base gunmetal iron
    r = 0.21 + h_norm * 0.14
    g = 0.22 + h_norm * 0.13
    b = 0.24 + h_norm * 0.12

    # Warm tarnished bronze/ochre highlights
    r = r * (1.0 - wear * 0.48) + 0.54 * (wear * 0.48)
    g = g * (1.0 - wear * 0.48) + 0.42 * (wear * 0.48)
    b = b * (1.0 - wear * 0.48) + 0.26 * (wear * 0.48)

    # Pale chalk dust in deep pits
    r = r * (1.0 - dust * 0.38) + 0.44 * (dust * 0.38)
    g = g * (1.0 - dust * 0.38) + 0.41 * (dust * 0.38)
    b = b * (1.0 - dust * 0.38) + 0.36 * (dust * 0.38)

    albedo[:, :, 0] = r
    albedo[:, :, 1] = g
    albedo[:, :, 2] = b
    albedo[:, :, 3] = 1.0

    normal, rough = make_normal_and_roughness(albedo, normal_strength=4.0, rough_min=0.28, rough_max=0.68)
    return albedo, normal, rough


def generate_procedural_limestone(size: int = 1024, stratified: bool = False):
    """Fallback high-res pale limestone flagstones or stratified monolith stone."""
    rng = np.random.default_rng(9902 if stratified else 4401)
    y, x = np.mgrid[0:size, 0:size].astype(np.float32) / float(size)
    tau = 2.0 * np.pi

    h_map = np.zeros((size, size), dtype=np.float32)
    for freq, amp in [(4, 0.35), (9, 0.22), (19, 0.14), (41, 0.09), (83, 0.05)]:
        h_map += amp * np.sin(x * tau * freq + rng.uniform(0, tau)) * np.cos(y * tau * freq + rng.uniform(0, tau))

    if stratified:
        bands = np.sin(y * tau * 8.0 + np.sin(x * tau * 2.0) * 0.35) * 0.32
        bands += np.sin(y * tau * 24.0) * 0.12
        h_map += bands
    else:
        # Flagstone grid seams
        seam_x = np.abs((x * 4.0) % 1.0 - 0.5) > 0.47
        seam_y = np.abs(((y + (np.floor(x * 4.0) % 2) * 0.125) * 4.0) % 1.0 - 0.5) > 0.47
        h_map[seam_x | seam_y] -= 0.75

    h_map += rng.normal(0.0, 0.04, (size, size)).astype(np.float32)
    h_norm = (h_map - h_map.min()) / (h_map.max() - h_map.min() + 1e-5)

    albedo = np.ones((size, size, 4), dtype=np.float32)
    albedo[:, :, 0] = 0.30 + h_norm * 0.28
    albedo[:, :, 1] = 0.28 + h_norm * 0.26
    albedo[:, :, 2] = 0.24 + h_norm * 0.22
    albedo[:, :, 3] = 1.0

    normal, rough = make_normal_and_roughness(albedo, normal_strength=4.2, rough_min=0.58, rough_max=0.95)
    return albedo, normal, rough


def main():
    argv = sys.argv
    if "--" in argv:
        args = argv[argv.index("--") + 1 :]
    else:
        args = []

    in_dir = args[0] if len(args) >= 1 else "docs/textures_raw"
    out_dir = args[1] if len(args) >= 2 else "game/assets/textures"
    os.makedirs(out_dir, exist_ok=True)

    processed = set()
    if os.path.isdir(in_dir):
        for fname in sorted(os.listdir(in_dir)):
            if not fname.lower().endswith((".png", ".jpg", ".jpeg")):
                continue
            stem = os.path.splitext(fname)[0]
            albedo = load_image_rgba(os.path.join(in_dir, fname), max_size=1024)
            is_metal = "armor" in stem or "iron" in stem or "plate" in stem
            normal, rough = make_normal_and_roughness(
                albedo,
                normal_strength=3.6 if not is_metal else 4.0,
                rough_min=0.28 if is_metal else 0.52,
                rough_max=0.68 if is_metal else 0.94,
            )
            save_image_rgba(albedo, os.path.join(out_dir, f"{stem}_albedo.png"))
            save_image_rgba(normal, os.path.join(out_dir, f"{stem}_normal.png"), is_non_color=True)
            save_image_rgba(rough, os.path.join(out_dir, f"{stem}_roughness.png"), is_non_color=True)
            processed.add(stem)
            print(f"Synthesized PBR set for {stem}")

    # Ensure core materials always exist even if an AI texture wasn't supplied
    if "delver_plate" not in processed:
        a, n, r = generate_procedural_iron_plate(1024)
        save_image_rgba(a, os.path.join(out_dir, "delver_plate_albedo.png"))
        save_image_rgba(n, os.path.join(out_dir, "delver_plate_normal.png"), is_non_color=True)
        save_image_rgba(r, os.path.join(out_dir, "delver_plate_roughness.png"), is_non_color=True)
        print("Generated procedural PBR set for delver_plate")

    if "stone_flagstone" not in processed:
        a, n, r = generate_procedural_limestone(1024, stratified=False)
        save_image_rgba(a, os.path.join(out_dir, "stone_flagstone_albedo.png"))
        save_image_rgba(n, os.path.join(out_dir, "stone_flagstone_normal.png"), is_non_color=True)
        save_image_rgba(r, os.path.join(out_dir, "stone_flagstone_roughness.png"), is_non_color=True)
        print("Generated procedural PBR set for stone_flagstone")

    if "stone_pillar" not in processed:
        a, n, r = generate_procedural_limestone(1024, stratified=True)
        save_image_rgba(a, os.path.join(out_dir, "stone_pillar_albedo.png"))
        save_image_rgba(n, os.path.join(out_dir, "stone_pillar_normal.png"), is_non_color=True)
        save_image_rgba(r, os.path.join(out_dir, "stone_pillar_roughness.png"), is_non_color=True)
        print("Generated procedural PBR set for stone_pillar")


if __name__ == "__main__":
    main()
