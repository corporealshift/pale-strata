#!/usr/bin/env python3
"""
Converts our #808080 studio-grey A-pose renders into pure #FFFFFF white-background
PNGs (using border-seeded flood-fill) so Hunyuan3D-2.1 sculpts clean free-standing
3D characters/weapons with ZERO background plaque/slab.

Run:
    blender --background --python tools/art_gen/prep_white_bg.py
"""

import collections
import os
import numpy as np
import bpy

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
IN_DIR = os.path.join(ROOT, "docs", "concept", "3d_refs")
OUT_DIR = os.path.join(ROOT, "docs", "concept", "3d_refs_white")
os.makedirs(OUT_DIR, exist_ok=True)


def prep_white(in_name: str, out_name: str) -> None:
    path = os.path.join(IN_DIR, in_name)
    img = bpy.data.images.load(path, check_existing=False)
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

    # Also seed flat interior studio-grey pockets (between legs / inside hammer ring)
    grad = (
        np.abs(np.roll(rgb, -1, axis=1) - rgb).mean(axis=2)
        + np.abs(np.roll(rgb, -1, axis=0) - rgb).mean(axis=2)
    )
    flat_bg = (dist < 0.032) & (sat < 0.028) & (grad < 0.012)
    for sy in range(24, size - 24, 12):
        for sx in range(24, size - 24, 12):
            if flat_bg[sy - 4 : sy + 5, sx - 4 : sx + 5].all() and not bg_mask[sy, sx]:
                bg_mask[sy, sx] = True
                q.append((sy, sx))

    while q:
        cy, cx = q.popleft()
        for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
            if 0 <= ny < size and 0 <= nx < size and not bg_mask[ny, nx] and cand[ny, nx]:
                bg_mask[ny, nx] = True
                q.append((ny, nx))

    # Pure #FFFFFF white background + alpha=0 on bg (works for both RGB-white and RGBA loaders!)
    out = rgba.copy()
    out[bg_mask, 0] = 1.0
    out[bg_mask, 1] = 1.0
    out[bg_mask, 2] = 1.0
    out[bg_mask, 3] = 1.0

    # Slightly dilate white 1px into grey fringe pixels so no dark halo tricks Hunyuan3D
    fg = (~bg_mask).astype(np.float32)
    eroded = fg.copy()
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            eroded = np.minimum(eroded, np.roll(np.roll(fg, dy, axis=0), dx, axis=1))
    fringe = (fg > 0.5) & (eroded < 0.5) & (dist < 0.14)
    out[fringe, :3] = 1.0

    out_path = os.path.join(OUT_DIR, out_name)
    im = bpy.data.images.new(out_name, width=size, height=size, alpha=False)
    im.pixels.foreach_set(np.flipud(np.clip(out, 0.0, 1.0)).astype(np.float32).ravel())
    im.filepath_raw = out_path
    im.file_format = "PNG"
    im.save()
    bpy.data.images.remove(im)
    print(f"Prepared pure-white PNG -> {out_path}")


if __name__ == "__main__":
    prep_white("delver_apose.jpg", "delver_white.png")
    prep_white("calcified_husk_apose.jpg", "calcified_husk_white.png")
    prep_white("monolith_pickhammer.jpg", "pickhammer_white.png")
