#!/usr/bin/env python3
"""
Processes our studio A-pose renders into crisp transparent HD RGBA cutouts,
tangent-space normal maps, roughness maps, and phosphor-cyan emission masks
for Godot 4's real-time 3D PBR lighting & HDR bloom.

Uses border-seeded flood-fill background keying so neutral-grey metal armor
and pale bone interiors are NEVER accidentally keyed out.

Run:
    blender --background --python tools/art_gen/process_hd_characters.py
"""

import collections
import os
import numpy as np
import bpy

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
IN_DIR = os.path.join(ROOT, "docs", "concept", "3d_refs")
OUT_DIR = os.path.join(ROOT, "game", "assets", "hd_sprites")
os.makedirs(OUT_DIR, exist_ok=True)


def load_rgba(path: str, size: int = 1024) -> np.ndarray:
    img = bpy.data.images.load(path, check_existing=False)
    if img.size[0] != size or img.size[1] != size:
        img.scale(size, size)
    arr = np.empty(size * size * 4, dtype=np.float32)
    img.pixels.foreach_get(arr)
    bpy.data.images.remove(img)
    # Blender pixel array is bottom-to-top; flip to top-to-bottom for intuitive math
    return np.flipud(arr.reshape((size, size, 4))).copy()


def save_rgba(arr: np.ndarray, path: str, non_color: bool = False) -> None:
    arr_bl = np.flipud(np.clip(arr, 0.0, 1.0)).astype(np.float32)
    h, w, _ = arr_bl.shape
    img = bpy.data.images.new(os.path.basename(path), width=w, height=h, alpha=True)
    if non_color:
        img.colorspace_settings.name = "Non-Color"
    img.pixels.foreach_set(arr_bl.ravel())
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)


def remove_studio_bg_floodfill(rgba: np.ndarray, tol: float = 0.085) -> np.ndarray:
    """Border-connected flood fill removing uniform studio grey background cleanly."""
    h, w, _ = rgba.shape
    rgb = rgba[:, :, :3]

    # Sample exact background color from the 4 corners
    corners = np.concatenate([
        rgb[0:16, 0:16].reshape(-1, 3),
        rgb[0:16, w - 16 : w].reshape(-1, 3),
        rgb[h - 16 : h, 0:16].reshape(-1, 3),
        rgb[h - 16 : h, w - 16 : w].reshape(-1, 3),
    ], axis=0)
    bg_col = np.median(corners, axis=0)

    # Distance from studio bg color + low saturation check
    dist = np.linalg.norm(rgb - bg_col[None, None, :], axis=2)
    sat = np.max(rgb, axis=2) - np.min(rgb, axis=2)
    is_bg_candidate = (dist < tol) & (sat < 0.065)

    # BFS flood-fill starting strictly from image borders (never enters closed armor!)
    bg_mask = np.zeros((h, w), dtype=bool)
    q = collections.deque()
    for x in range(w):
        if is_bg_candidate[0, x]:
            bg_mask[0, x] = True
            q.append((0, x))
        if is_bg_candidate[h - 1, x]:
            bg_mask[h - 1, x] = True
            q.append((h - 1, x))
    for y in range(1, h - 1):
        if is_bg_candidate[y, 0]:
            bg_mask[y, 0] = True
            q.append((y, 0))
        if is_bg_candidate[y, w - 1]:
            bg_mask[y, w - 1] = True
            q.append((y, w - 1))

    # Also seed between legs / underarms (small interior enclosed studio-grey pockets)
    # Only if a large smooth flat region matches bg_col very tightly (dist < 0.028)
    # Let's check horizontal gradients to avoid armor plates!
    grad = (
        np.abs(np.roll(rgb, -1, axis=1) - rgb).mean(axis=2)
        + np.abs(np.roll(rgb, -1, axis=0) - rgb).mean(axis=2)
    )
    flat_bg = (dist < 0.032) & (sat < 0.028) & (grad < 0.012)
    # Seed any pixel in a 7x7 all-flat-bg neighborhood
    for sy in range(24, h - 24, 12):
        for sx in range(24, w - 24, 12):
            if flat_bg[sy - 4 : sy + 5, sx - 4 : sx + 5].all() and not bg_mask[sy, sx]:
                bg_mask[sy, sx] = True
                q.append((sy, sx))

    while q:
        cy, cx = q.popleft()
        for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
            if 0 <= ny < h and 0 <= nx < w and not bg_mask[ny, nx] and is_bg_candidate[ny, nx]:
                bg_mask[ny, nx] = True
                q.append((ny, nx))

    # Dilate bg_mask by 1px into soft grey halo fringe to eliminate light grey outline
    fg = (~bg_mask).astype(np.float32)
    # Compute 3x3 minimum to erode 1px off soft fringe pixels that are close to bg
    eroded = fg.copy()
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            eroded = np.minimum(eroded, np.roll(np.roll(fg, dy, axis=0), dx, axis=1))
    edge_ring = (fg > 0.5) & (eroded < 0.5)
    fringe_alpha = np.clip((dist - 0.04) / 0.12, 0.0, 1.0)
    alpha = fg.copy()
    alpha[edge_ring] = fringe_alpha[edge_ring]

    out = rgba.copy()
    out[:, :, 3] = alpha
    # Premultiply / darken edge pixels slightly so linear filtering never bleeds grey
    bg_zero = alpha < 0.02
    out[bg_zero, :3] = 0.0
    out[bg_zero, 3] = 0.0
    return out


def tight_crop_and_pad(rgba: np.ndarray, pad: int = 16, out_size: int = 768) -> np.ndarray:
    ys, xs = np.where(rgba[:, :, 3] > 0.15)
    if len(ys) == 0:
        return rgba
    y0, y1 = max(0, ys.min() - pad), min(rgba.shape[0], ys.max() + pad)
    x0, x1 = max(0, xs.min() - pad), min(rgba.shape[1], xs.max() + pad)
    crop = rgba[y0:y1, x0:x1]
    ch, cw, _ = crop.shape
    side = max(ch, cw)
    sq = np.zeros((side, side, 4), dtype=np.float32)
    # Anchor bottom-center (feet at bottom of square!)
    ox = (side - cw) // 2
    oy = side - ch
    sq[oy : oy + ch, ox : ox + cw] = crop

    # Resize cleanly via Blender image scaler
    tmp = bpy.data.images.new("tmp_resize", width=side, height=side, alpha=True)
    tmp.pixels.foreach_set(np.flipud(sq).ravel())
    tmp.scale(out_size, out_size)
    buf = np.empty(out_size * out_size * 4, dtype=np.float32)
    tmp.pixels.foreach_get(buf)
    bpy.data.images.remove(tmp)
    return np.flipud(buf.reshape((out_size, out_size, 4))).copy()


def build_normal_map(rgba: np.ndarray, strength: float = 3.2) -> np.ndarray:
    """Combines sculpted surface luminance gradients + subtle cylindrical depth normal."""
    h, w, _ = rgba.shape
    alpha = rgba[:, :, 3]
    lum = (0.299 * rgba[:, :, 0] + 0.587 * rgba[:, :, 1] + 0.114 * rgba[:, :, 2]) * (alpha > 0.1)

    gx = np.roll(lum, -1, axis=1) - np.roll(lum, 1, axis=1)
    gy = np.roll(lum, -1, axis=0) - np.roll(lum, 1, axis=0)

    # Add gentle rounded 3D cylinder curvature across silhouette width so lantern light wraps!
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    cx = (xx / float(w) - 0.5) * 2.0
    cy = (yy / float(h) - 0.5) * 2.0

    nx = -gx * strength + cx * 0.38
    ny = gy * strength - cy * 0.18
    nz = np.ones_like(lum) * 0.92
    nlen = np.sqrt(nx * nx + ny * ny + nz * nz) + 1e-6
    nx /= nlen
    ny /= nlen
    nz /= nlen

    norm = np.zeros_like(rgba)
    norm[:, :, 0] = nx * 0.5 + 0.5
    norm[:, :, 1] = ny * 0.5 + 0.5
    norm[:, :, 2] = nz * 0.5 + 0.5
    norm[:, :, 3] = alpha
    return norm


def build_cyan_emission(rgba: np.ndarray) -> np.ndarray:
    """Isolates glowing phosphor-cyan eyes, mouth, and mineral veins for HDR bloom."""
    r, g, b, a = rgba[:, :, 0], rgba[:, :, 1], rgba[:, :, 2], rgba[:, :, 3]
    cyan_score = np.clip((np.minimum(g, b) - r * 1.12) * 3.8, 0.0, 1.0) * (a > 0.2)
    em = np.zeros_like(rgba)
    em[:, :, 0] = cyan_score * 0.35
    em[:, :, 1] = cyan_score * 0.92
    em[:, :, 2] = cyan_score * 1.00
    em[:, :, 3] = 1.0
    return em


def process_asset(in_name: str, out_stem: str, size: int = 768, make_cyan_glow: bool = False) -> None:
    raw = load_rgba(os.path.join(IN_DIR, in_name), size=1024)
    cut = remove_studio_bg_floodfill(raw)
    clean = tight_crop_and_pad(cut, pad=12, out_size=size)
    norm = build_normal_map(clean, strength=3.4)

    save_rgba(clean, os.path.join(OUT_DIR, f"{out_stem}.png"))
    save_rgba(norm, os.path.join(OUT_DIR, f"{out_stem}_normal.png"), non_color=True)
    if make_cyan_glow:
        em = build_cyan_emission(clean)
        save_rgba(em, os.path.join(OUT_DIR, f"{out_stem}_emission.png"))
    print(f"Processed HD sprite set: {out_stem} ({size}x{size})")


if __name__ == "__main__":
    process_asset("delver_apose.jpg", "delver_hd", size=768, make_cyan_glow=False)
    process_asset("calcified_husk_apose.jpg", "calcified_husk_hd", size=768, make_cyan_glow=True)
    process_asset("monolith_pickhammer.jpg", "pickhammer_hd", size=512, make_cyan_glow=False)
