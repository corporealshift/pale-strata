#!/usr/bin/env python3
"""
Slices our razor-clean HD A-pose cutouts (delver_hd.png & calcified_husk_hd.png)
along with their matching normal and emission maps into articulated overlapping
puppet parts (torso, arm_l, arm_r, leg_l, leg_r) so the characters hold real
Diablo combat stances and animate smoothly in Godot 3D.

Also renders a crisp glowing iron-cage hip lantern sprite + emission mask.

Run:
    blender --background --python tools/art_gen/slice_hd_puppets.py
"""

import json
import os
import numpy as np
import bpy

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SPR_DIR = os.path.join(ROOT, "game", "assets", "hd_sprites")
OUT_DIR = os.path.join(SPR_DIR, "parts")
os.makedirs(OUT_DIR, exist_ok=True)


def load_png(path: str) -> np.ndarray:
    img = bpy.data.images.load(path, check_existing=False)
    w, h = img.size[0], img.size[1]
    arr = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(arr)
    bpy.data.images.remove(img)
    return np.flipud(arr.reshape((h, w, 4))).copy()


def save_png(arr: np.ndarray, path: str, non_color: bool = False) -> None:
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


def smooth_step(edge0: float, edge1: float, x: np.ndarray) -> np.ndarray:
    t = np.clip((x - edge0) / (edge1 - edge0 + 1e-6), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def apply_mask(img: np.ndarray, mask: np.ndarray, is_emission: bool = False) -> np.ndarray:
    out = img.copy()
    if is_emission:
        out[:, :, :3] *= mask[:, :, None]
        out[:, :, 3] = 1.0
    else:
        out[:, :, 3] *= mask
        out[out[:, :, 3] < 0.01, :3] = 0.0
    return out


def slice_character(stem: str, cfg: dict, has_emission: bool = False) -> None:
    diff = load_png(os.path.join(SPR_DIR, f"{stem}.png"))
    norm = load_png(os.path.join(SPR_DIR, f"{stem}_normal.png"))
    em = load_png(os.path.join(SPR_DIR, f"{stem}_emission.png")) if has_emission else None

    h, w, _ = diff.shape
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    u = xx / float(w)
    v = yy / float(h)

    sh_y = cfg["shoulder_y"]
    sh_xl = cfg["shoulder_x_left"]
    sh_xr = cfg["shoulder_x_right"]
    hip_y = cfg["hip_y"]
    leg_split_x = 0.50

    # Arm separation diagonals (cleanly separates A-pose arms outside shoulders without clipping cloak/ribs)
    # Left arm: u < sh_xl + slope*(v - sh_y) AND v < hip_y + 0.08
    slope = cfg["arm_slope"]
    arm_l_line = sh_xl - slope * np.maximum(0.0, v - sh_y)
    arm_r_line = sh_xr + slope * np.maximum(0.0, v - sh_y)

    # Soft feathered masks with generous joint overlap so limbs never show gaps when rotating!
    feather = 0.018
    arm_l_mask = smooth_step(arm_l_line + 0.025, arm_l_line - feather, u) * smooth_step(sh_y - 0.09, sh_y - 0.05, v) * smooth_step(hip_y + 0.16, hip_y + 0.11, v)
    arm_r_mask = smooth_step(arm_r_line - 0.025, arm_r_line + feather, u) * smooth_step(sh_y - 0.09, sh_y - 0.05, v) * smooth_step(hip_y + 0.16, hip_y + 0.11, v)

    # Legs: below hip_y (with slight overlap upward into pelvis/tassets)
    leg_v = smooth_step(hip_y - 0.035, hip_y + 0.015, v)
    leg_l_mask = leg_v * smooth_step(leg_split_x + 0.015, leg_split_x - 0.015, u) * (1.0 - arm_l_mask)
    leg_r_mask = leg_v * smooth_step(leg_split_x - 0.015, leg_split_x + 0.015, u) * (1.0 - arm_r_mask)

    # Torso + Head (+ pauldrons + cloak): everything NOT exclusively arm or lower leg
    arm_l_cut = smooth_step(arm_l_line + 0.008, arm_l_line - 0.016, u) * smooth_step(sh_y - 0.04, sh_y, v) * smooth_step(hip_y + 0.16, hip_y + 0.11, v)
    arm_r_cut = smooth_step(arm_r_line - 0.008, arm_r_line + 0.016, u) * smooth_step(sh_y - 0.04, sh_y, v) * smooth_step(hip_y + 0.16, hip_y + 0.11, v)
    leg_cut = smooth_step(hip_y + 0.01, hip_y + 0.055, v)
    torso_mask = np.clip((1.0 - arm_l_cut) * (1.0 - arm_r_cut) * (1.0 - leg_cut), 0.0, 1.0)

    parts = {
        "torso": torso_mask,
        "arm_l": arm_l_mask,
        "arm_r": arm_r_mask,
        "leg_l": leg_l_mask,
        "leg_r": leg_r_mask,
    }

    for pname, pmask in parts.items():
        save_png(apply_mask(diff, pmask), os.path.join(OUT_DIR, f"{stem}_{pname}.png"))
        save_png(apply_mask(norm, pmask), os.path.join(OUT_DIR, f"{stem}_{pname}_normal.png"), non_color=True)
        if em is not None:
            save_png(apply_mask(em, pmask, is_emission=True), os.path.join(OUT_DIR, f"{stem}_{pname}_emission.png"))

    print(f"Sliced articulated parts for {stem}: {list(parts.keys())}")


def generate_lantern_sprite(size: int = 256) -> None:
    """Crisp weathered iron & glowing warm amber hip lantern sprite + emission."""
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32)
    u = (xx / float(size) - 0.5) * 2.0
    v = (yy / float(size) - 0.5) * 2.0

    diff = np.zeros((size, size, 4), dtype=np.float32)
    em = np.zeros((size, size, 4), dtype=np.float32)
    em[:, :, 3] = 1.0

    # Glowing amber glass chamber
    in_glass = (np.abs(u) < 0.34 - v * 0.05) & (v > -0.35) & (v < 0.42)
    r_core = np.sqrt((u / 0.30) ** 2 + ((v - 0.02) / 0.34) ** 2)
    glow = np.clip(1.0 - r_core * 0.72, 0.0, 1.0)
    diff[in_glass, 0] = 0.95 + 0.05 * glow[in_glass]
    diff[in_glass, 1] = 0.48 + 0.46 * glow[in_glass]
    diff[in_glass, 2] = 0.10 + 0.55 * (glow[in_glass] ** 2)
    diff[in_glass, 3] = 1.0

    em[in_glass, 0] = 1.0 * glow[in_glass]
    em[in_glass, 1] = 0.68 * glow[in_glass]
    em[in_glass, 2] = 0.22 * (glow[in_glass] ** 1.6)

    # Dark wrought-iron cap, base, hanging ring, and vertical cage bars
    in_cap = (np.abs(u) < 0.44 * np.clip((v + 0.64) / 0.30, 0.25, 1.0)) & (v >= -0.62) & (v <= -0.32)
    in_base = (np.abs(u) < 0.38) & (v >= 0.40) & (v <= 0.56)
    in_bars = ((np.abs(u) > 0.28) & (np.abs(u) < 0.38) | (np.abs(u) < 0.05)) & (v > -0.35) & (v < 0.44)
    ring_d = np.sqrt(u ** 2 + (v + 0.72) ** 2)
    in_ring = (ring_d > 0.09) & (ring_d < 0.16)
    iron = in_cap | in_base | in_bars | in_ring

    diff[iron, 0] = 0.22
    diff[iron, 1] = 0.19
    diff[iron, 2] = 0.16
    diff[iron, 3] = 1.0
    em[iron, :3] = 0.0

    save_png(diff, os.path.join(SPR_DIR, "lantern_hd.png"))
    save_png(em, os.path.join(SPR_DIR, "lantern_hd_emission.png"))
    print("Generated lantern_hd.png + emission")


if __name__ == "__main__":
    # Calibrated directly against our 768x768 inspected cutouts
    slice_character("delver_hd", {
        "shoulder_y": 0.24,
        "shoulder_x_left": 0.36,
        "shoulder_x_right": 0.64,
        "arm_slope": 0.18,
        "hip_y": 0.62,
    }, has_emission=False)

    slice_character("calcified_husk_hd", {
        "shoulder_y": 0.25,
        "shoulder_x_left": 0.38,
        "shoulder_x_right": 0.62,
        "arm_slope": 0.22,
        "hip_y": 0.55,
    }, has_emission=True)

    generate_lantern_sprite(256)
