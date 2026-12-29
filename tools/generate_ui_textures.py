#!/usr/bin/env python3
"""Generate crisp, pixel-exact carved-limestone & tarnished-brass 9-patch UI textures
for Pale Strata's dark-fantasy ARPG interface. Zero external deps beyond numpy.

Outputs to game/assets/ui/frames/:
  - panel_ornate.png   (256x256, 9-slice margin 36)
  - card_recessed.png  (160x160, 9-slice margin 22)
  - btn_stone.png      (160x96,  9-slice margin 20)
  - btn_brass.png      (160x96,  9-slice margin 20)
  - btn_pressed.png    (160x96,  9-slice margin 20)
  - btn_disabled.png   (160x96,  9-slice margin 20)
  - bar_well.png       (128x48,  9-slice margin 12)
  - bar_fill_gloss.png (128x48,  9-slice margin 10)
  - hud_plate.png      (256x128, 9-slice margin 24)
  - medallion_ring.png (256x256, circular brass-and-stone bezel overlay)
  - divider_brass.png  (512x16,  ornate horizontal brass rule with center diamond)
"""
from pathlib import Path
import struct
import zlib
import numpy as np

OUT_DIR = Path(__file__).resolve().parent.parent / "game" / "assets" / "ui" / "frames"
OUT_DIR.mkdir(parents=True, exist_ok=True)


def write_png_rgba(path: Path, rgba: np.ndarray) -> None:
    arr = np.ascontiguousarray(np.clip(rgba, 0, 255).astype(np.uint8))
    h, w, c = arr.shape
    assert c == 4
    raw = b"".join(b"\x00" + arr[y].tobytes() for y in range(h))

    def chunk(tag: bytes, data: bytes) -> bytes:
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    ihdr = struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(raw, 6)) + chunk(b"IEND", b"")
    path.write_bytes(png)


def bilinear_up(grid: np.ndarray, h: int, w: int) -> np.ndarray:
    gh, gw = grid.shape
    ys = np.linspace(0, gh - 1, h, dtype=np.float32)
    xs = np.linspace(0, gw - 1, w, dtype=np.float32)
    y0 = np.floor(ys).astype(np.int32)
    x0 = np.floor(xs).astype(np.int32)
    y1 = np.minimum(y0 + 1, gh - 1)
    x1 = np.minimum(x0 + 1, gw - 1)
    wy = (ys - y0)[:, None]
    wx = (xs - x0)[None, :]
    top = grid[y0][:, x0] * (1.0 - wx) + grid[y0][:, x1] * wx
    bot = grid[y1][:, x0] * (1.0 - wx) + grid[y1][:, x1] * wx
    return top * (1.0 - wy) + bot * wy


def make_stone_noise(w: int, h: int, seed: int = 42, amplitude: float = 10.0) -> np.ndarray:
    rng = np.random.default_rng(seed)
    acc = np.zeros((h, w), dtype=np.float32)
    for scale, weight in [(2, 0.22), (6, 0.43), (18, 0.35)]:
        gw = max(2, w // scale + 2)
        gh = max(2, h // scale + 2)
        grid = rng.uniform(-1.0, 1.0, (gh, gw)).astype(np.float32)
        acc += bilinear_up(grid, h, w) * weight
    return acc * amplitude


def rounded_rect_sdf(w: int, h: int, inset: float, radius: float) -> np.ndarray:
    """Signed distance to rounded rect: negative inside, positive outside."""
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    cx = (w - 1) * 0.5
    cy = (h - 1) * 0.5
    hx = (w - 1) * 0.5 - inset - radius
    hy = (h - 1) * 0.5 - inset - radius
    qx = np.abs(xx - cx) - hx
    qy = np.abs(yy - cy) - hy
    outside = np.sqrt(np.maximum(qx, 0.0) ** 2 + np.maximum(qy, 0.0) ** 2)
    inside = np.minimum(np.maximum(qx, qy), 0.0)
    return outside + inside - radius


def alpha_blend(dst: np.ndarray, color: tuple, mask: np.ndarray) -> None:
    """In-place Porter-Duff 'over' blend of solid RGBA color using float mask [0..1]."""
    sa = (color[3] / 255.0) * np.clip(mask, 0.0, 1.0)
    da = dst[..., 3] / 255.0
    out_a = sa + da * (1.0 - sa)
    safe = np.maximum(out_a, 1e-6)
    for ch in range(3):
        dst[..., ch] = (color[ch] * sa + dst[..., ch] * da * (1.0 - sa)) / safe
    dst[..., 3] = out_a * 255.0


def paint_corner_brackets(out: np.ndarray, pad: float, arm: float,
                          brass: tuple, bright: tuple, dark: tuple) -> None:
    h, w, _ = out.shape
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    corners = [
        (pad, pad, 1.0, 1.0),
        (w - 1.0 - pad, pad, -1.0, 1.0),
        (pad, h - 1.0 - pad, 1.0, -1.0),
        (w - 1.0 - pad, h - 1.0 - pad, -1.0, -1.0),
    ]
    for cx, cy, sx, sy in corners:
        lx = (xx - cx) * sx
        ly = (yy - cy) * sy
        # L-shaped tapered antique brass bracket
        in_h = (lx >= 0.0) & (lx <= arm) & (ly >= 0.0) & (ly <= 5.5) & (lx + ly * 0.55 <= arm + 1.5)
        in_v = (ly >= 0.0) & (ly <= arm) & (lx >= 0.0) & (lx <= 5.5) & (ly + lx * 0.55 <= arm + 1.5)
        plate = (in_h | in_v).astype(np.float32)
        # Dark outline 1px outside
        out_h = (lx >= -1.0) & (lx <= arm + 1.0) & (ly >= -1.0) & (ly <= 6.5) & (lx + ly * 0.55 <= arm + 2.5)
        out_v = (ly >= -1.0) & (ly <= arm + 1.0) & (lx >= -1.0) & (lx <= 6.5) & (ly + lx * 0.55 <= arm + 2.5)
        outline = ((out_h | out_v) & ~(in_h | in_v)).astype(np.float32)
        alpha_blend(out, dark, outline)
        alpha_blend(out, brass, plate)
        # Bright inner specular hairline
        hi = (((lx >= 1.0) & (lx <= arm - 2.0) & (ly >= 1.0) & (ly <= 2.2)) |
              ((ly >= 1.0) & (ly <= arm - 2.0) & (lx >= 1.0) & (lx <= 2.2))).astype(np.float32)
        alpha_blend(out, bright, hi * 0.85)
        # Corner brass rivet stud
        rd = np.sqrt((lx - 4.0) ** 2 + (ly - 4.0) ** 2)
        alpha_blend(out, dark, np.clip(3.4 - rd, 0.0, 1.0))
        alpha_blend(out, bright, np.clip(2.3 - rd, 0.0, 1.0))
        # Inner decorative diamond accent
        dd = np.abs(lx - 11.5) + np.abs(ly - 11.5)
        alpha_blend(out, dark, np.clip(4.3 - dd, 0.0, 1.0))
        alpha_blend(out, brass, np.clip(3.2 - dd, 0.0, 1.0))
        alpha_blend(out, bright, np.clip(1.6 - dd, 0.0, 1.0))


def build_panel_ornate() -> None:
    w, h = 256, 256
    noise = make_stone_noise(w, h, seed=101, amplitude=7.0)
    yy = np.linspace(0.0, 1.0, h, dtype=np.float32)[:, None]
    xx = np.linspace(-1.0, 1.0, w, dtype=np.float32)[None, :]
    yn = np.linspace(-1.0, 1.0, h, dtype=np.float32)[:, None]
    vig = np.clip((xx * xx + yn * yn) * 0.45, 0.0, 1.0)

    out = np.zeros((h, w, 4), dtype=np.float32)
    sdf = rounded_rect_sdf(w, h, inset=4.0, radius=11.0)
    # Soft outer drop shadow
    shadow_a = np.clip(1.0 - np.maximum(sdf, 0.0) / 4.5, 0.0, 1.0)
    alpha_blend(out, (4, 5, 8, 175), shadow_a)

    # Textured dark slate interior
    body_m = np.clip(0.5 - sdf, 0.0, 1.0)
    r = np.clip(21.0 + (1.0 - yy) * 10.0 - vig * 7.0 + noise * 0.85, 0, 255)
    g = np.clip(24.0 + (1.0 - yy) * 9.0 - vig * 8.0 + noise * 0.90, 0, 255)
    b = np.clip(32.0 + (1.0 - yy) * 8.0 - vig * 10.0 + noise * 1.00, 0, 255)
    body = np.stack([r, g, b, body_m * 246.0], axis=-1)
    # Composite body over shadow
    sa = body[..., 3] / 255.0
    da = out[..., 3] / 255.0
    oa = sa + da * (1.0 - sa)
    safe = np.maximum(oa, 1e-6)
    for ch in range(3):
        out[..., ch] = (body[..., ch] * sa + out[..., ch] * da * (1.0 - sa)) / safe
    out[..., 3] = oa * 255.0

    # Outer dark iron rim (-1.5..0.5), brass bevel (-3.5..-1.5), inner recessed trench (-6..-3.5), hairline (-8.5..-7.5)
    alpha_blend(out, (16, 15, 14, 255), ((sdf >= -1.4) & (sdf <= 0.6)).astype(np.float32))
    alpha_blend(out, (152, 124, 76, 255), ((sdf >= -3.4) & (sdf < -1.4)).astype(np.float32))
    # Bright top gold edge catchlight
    top_hi = ((sdf >= -2.4) & (sdf < -1.2) & (yy < 0.06)).astype(np.float32)
    alpha_blend(out, (224, 194, 130, 230), top_hi)
    alpha_blend(out, (9, 11, 15, 225), ((sdf >= -5.6) & (sdf < -3.4)).astype(np.float32))
    alpha_blend(out, (104, 88, 58, 165), ((sdf >= -7.4) & (sdf < -6.2)).astype(np.float32))

    paint_corner_brackets(out, pad=5.0, arm=24.0,
                          brass=(166, 136, 82, 255),
                          bright=(230, 202, 140, 255),
                          dark=(24, 20, 15, 255))
    write_png_rgba(OUT_DIR / "panel_ornate.png", out)


def build_card_recessed() -> None:
    w, h = 160, 160
    noise = make_stone_noise(w, h, seed=202, amplitude=5.0)
    yy = np.linspace(0.0, 1.0, h, dtype=np.float32)[:, None]
    out = np.zeros((h, w, 4), dtype=np.float32)
    sdf = rounded_rect_sdf(w, h, inset=2.0, radius=8.0)
    body_m = np.clip(0.5 - sdf, 0.0, 1.0)
    r = np.clip(14.0 + yy * 6.0 + noise * 0.85, 0, 255)
    g = np.clip(17.0 + yy * 6.0 + noise * 0.90, 0, 255)
    b = np.clip(24.0 + yy * 7.0 + noise * 1.00, 0, 255)
    out[..., 0] = r
    out[..., 1] = g
    out[..., 2] = b
    out[..., 3] = body_m * 238.0
    # Subtle brass rim + inner sunken top shadow
    alpha_blend(out, (118, 100, 68, 195), ((sdf >= -1.3) & (sdf <= 0.4)).astype(np.float32))
    alpha_blend(out, (6, 8, 12, 215), ((sdf >= -3.2) & (sdf < -1.3)).astype(np.float32))
    alpha_blend(out, (164, 140, 96, 145), ((sdf >= -1.2) & (sdf <= 0.2) & (yy > 0.94)).astype(np.float32))
    write_png_rgba(OUT_DIR / "card_recessed.png", out)


def build_button(name: str, top_rgb: tuple, bot_rgb: tuple, border_rgb: tuple,
                 hi_rgb: tuple, seed: int, studs: bool = True, alpha: int = 248) -> None:
    w, h = 160, 96
    noise = make_stone_noise(w, h, seed=seed, amplitude=6.0)
    yy = np.linspace(0.0, 1.0, h, dtype=np.float32)[:, None]
    xx = np.linspace(0.0, float(w - 1), w, dtype=np.float32)[None, :]
    ym = np.linspace(0.0, float(h - 1), h, dtype=np.float32)[:, None]

    out = np.zeros((h, w, 4), dtype=np.float32)
    sdf = rounded_rect_sdf(w, h, inset=2.5, radius=8.0)
    sh = np.clip(1.0 - np.maximum(sdf, 0.0) / 3.0, 0.0, 1.0)
    alpha_blend(out, (4, 5, 8, 145), sh)

    body_m = np.clip(0.5 - sdf, 0.0, 1.0)
    r = np.clip(top_rgb[0] * (1.0 - yy) + bot_rgb[0] * yy + noise * 0.85, 0, 255)
    g = np.clip(top_rgb[1] * (1.0 - yy) + bot_rgb[1] * yy + noise * 0.85, 0, 255)
    b = np.clip(top_rgb[2] * (1.0 - yy) + bot_rgb[2] * yy + noise * 0.95, 0, 255)
    sa = body_m * (alpha / 255.0)
    da = out[..., 3] / 255.0
    oa = sa + da * (1.0 - sa)
    safe = np.maximum(oa, 1e-6)
    for ch, val in enumerate([r, g, b]):
        out[..., ch] = (val * sa + out[..., ch] * da * (1.0 - sa)) / safe
    out[..., 3] = oa * 255.0

    alpha_blend(out, (14, 14, 16, 255), ((sdf >= -1.0) & (sdf <= 0.5)).astype(np.float32))
    alpha_blend(out, border_rgb + (255,), ((sdf >= -2.9) & (sdf < -1.0)).astype(np.float32))
    # Top bevel highlight & bottom shade
    alpha_blend(out, hi_rgb + (195,), ((sdf >= -3.8) & (sdf < -2.6) & (yy < 0.14)).astype(np.float32))
    alpha_blend(out, (8, 9, 12, 185), ((sdf >= -4.0) & (sdf < -2.8) & (yy > 0.86)).astype(np.float32))

    if studs:
        for sx, sy in [(9.0, 9.0), (w - 10.0, 9.0), (9.0, h - 10.0), (w - 10.0, h - 10.0)]:
            d = np.sqrt((xx - sx) ** 2 + (ym - sy) ** 2)
            alpha_blend(out, (16, 15, 13, 240), np.clip(3.2 - d, 0.0, 1.0))
            alpha_blend(out, hi_rgb + (220,), np.clip(2.0 - d, 0.0, 1.0))
    write_png_rgba(OUT_DIR / name, out)


def build_bars() -> None:
    w, h = 128, 48
    noise = make_stone_noise(w, h, seed=505, amplitude=3.5)
    yy = np.linspace(0.0, 1.0, h, dtype=np.float32)[:, None]

    # Recessed brass-rimmed trough
    well = np.zeros((h, w, 4), dtype=np.float32)
    sdf = rounded_rect_sdf(w, h, inset=1.5, radius=5.0)
    m = np.clip(0.5 - sdf, 0.0, 1.0)
    well[..., 0] = np.clip(10.0 + yy * 7.0 + noise * 0.5, 0, 255)
    well[..., 1] = np.clip(12.0 + yy * 7.0 + noise * 0.5, 0, 255)
    well[..., 2] = np.clip(17.0 + yy * 8.0 + noise * 0.6, 0, 255)
    well[..., 3] = m * 242.0
    alpha_blend(well, (132, 110, 72, 238), ((sdf >= -1.8) & (sdf <= 0.4)).astype(np.float32))
    alpha_blend(well, (5, 6, 9, 240), ((sdf >= -3.6) & (sdf < -1.8)).astype(np.float32))
    write_png_rgba(OUT_DIR / "bar_well.png", well)

    # White-base liquid-glass fill (tinted cleanly via StyleBoxTexture.modulate_color)
    fill = np.zeros((h, w, 4), dtype=np.float32)
    fsdf = rounded_rect_sdf(w, h, inset=2.0, radius=3.5)
    fm = np.clip(0.5 - fsdf, 0.0, 1.0)
    sheen = np.exp(-((yy - 0.25) ** 2) / 0.03) * 58.0
    val = np.clip(218.0 - yy * 74.0 + sheen + make_stone_noise(w, h, seed=606, amplitude=4.0), 0, 255)
    fill[..., 0] = val
    fill[..., 1] = val
    fill[..., 2] = val
    fill[..., 3] = fm * 255.0
    alpha_blend(fill, (255, 255, 255, 165), ((fsdf >= -2.0) & (fsdf < -0.5) & (yy < 0.20)).astype(np.float32))
    write_png_rgba(OUT_DIR / "bar_fill_gloss.png", fill)


def build_hud_plate() -> None:
    w, h = 256, 128
    noise = make_stone_noise(w, h, seed=707, amplitude=5.5)
    yy = np.linspace(0.0, 1.0, h, dtype=np.float32)[:, None]
    out = np.zeros((h, w, 4), dtype=np.float32)
    sdf = rounded_rect_sdf(w, h, inset=2.5, radius=10.0)
    m = np.clip(0.5 - sdf, 0.0, 1.0)
    out[..., 0] = np.clip(17.0 + (1.0 - yy) * 9.0 + noise * 0.8, 0, 255)
    out[..., 1] = np.clip(20.0 + (1.0 - yy) * 9.0 + noise * 0.85, 0, 255)
    out[..., 2] = np.clip(28.0 + (1.0 - yy) * 8.0 + noise * 0.9, 0, 255)
    out[..., 3] = m * 222.0
    alpha_blend(out, (16, 15, 14, 240), ((sdf >= -1.0) & (sdf <= 0.5)).astype(np.float32))
    alpha_blend(out, (150, 124, 78, 228), ((sdf >= -2.9) & (sdf < -1.0)).astype(np.float32))
    alpha_blend(out, (220, 192, 132, 185), ((sdf >= -2.2) & (sdf < -1.0) & (yy < 0.10)).astype(np.float32))
    paint_corner_brackets(out, pad=3.0, arm=15.0,
                          brass=(162, 134, 82, 240),
                          bright=(224, 198, 140, 240),
                          dark=(20, 18, 14, 240))
    write_png_rgba(OUT_DIR / "hud_plate.png", out)


def build_medallion_ring() -> None:
    sz = 256
    c = (sz - 1) * 0.5
    yy, xx = np.mgrid[0:sz, 0:sz].astype(np.float32)
    dx = xx - c
    dy = yy - c
    dist = np.sqrt(dx * dx + dy * dy)
    ang = np.arctan2(dy, dx)
    noise = make_stone_noise(sz, sz, seed=808, amplitude=11.0)
    light = np.cos(ang + 2.35) * 0.5 + 0.5

    out = np.zeros((sz, sz, 4), dtype=np.float32)
    # Outer soft shadow
    sh = np.clip((127.0 - dist) / 4.5, 0.0, 1.0) * np.clip((dist - 118.0) / 3.0, 0.0, 1.0)
    alpha_blend(out, (4, 5, 8, 175), sh)

    # Hammered antique brass circular bezel [103..122]
    profile = np.sin(np.clip((dist - 103.0) / 19.0, 0.0, 1.0) * np.pi)
    br = np.clip((122.0 + 74.0 * light) * (0.62 + 0.48 * profile) + noise, 0, 255)
    bg = np.clip((98.0 + 62.0 * light) * (0.62 + 0.48 * profile) + noise * 0.85, 0, 255)
    bb = np.clip((58.0 + 38.0 * light) * (0.62 + 0.48 * profile) + noise * 0.6, 0, 255)
    edge = ((dist >= 102.5) & (dist <= 105.5)) | ((dist >= 119.5) & (dist <= 122.5))
    br = np.where(edge, br * 0.32, br)
    bg = np.where(edge, bg * 0.32, bg)
    bb = np.where(edge, bb * 0.32, bb)

    ra = np.clip((122.5 - dist) * 1.6, 0.0, 1.0) * np.clip((dist - 102.5) * 1.6, 0.0, 1.0)
    sa = ra
    da = out[..., 3] / 255.0
    oa = sa + da * (1.0 - sa)
    safe = np.maximum(oa, 1e-6)
    for ch, val in enumerate([br, bg, bb]):
        out[..., ch] = (val * sa + out[..., ch] * da * (1.0 - sa)) / safe
    out[..., 3] = oa * 255.0

    # Inner recessed shadow vignette [94..103]
    in_sh = np.clip((dist - 94.0) / 9.0, 0.0, 1.0) * np.clip((103.5 - dist) * 1.5, 0.0, 1.0)
    alpha_blend(out, (4, 5, 8, 155), in_sh)

    # 4 cardinal brass compass diamonds
    for deg in [0.0, 90.0, 180.0, 270.0]:
        rad = np.deg2rad(deg)
        px = c + np.cos(rad) * 113.0
        py = c + np.sin(rad) * 113.0
        dd = np.abs(xx - px) + np.abs(yy - py)
        alpha_blend(out, (26, 21, 14, 255), np.clip(9.2 - dd, 0.0, 1.0))
        alpha_blend(out, (218, 188, 124, 255), np.clip(7.5 - dd, 0.0, 1.0))
        alpha_blend(out, (250, 232, 176, 255), np.clip(3.2 - dd, 0.0, 1.0))

    write_png_rgba(OUT_DIR / "medallion_ring.png", out)


def build_divider() -> None:
    w, h = 512, 16
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    out = np.zeros((h, w, 4), dtype=np.float32)
    t = 1.0 - np.abs((xx / (w - 1)) * 2.0 - 1.0)
    fade = np.power(np.clip(t, 0.0, 1.0), 0.7)
    alpha_blend(out, (214, 184, 122, 230), ((yy >= 6.5) & (yy < 7.5)).astype(np.float32) * fade)
    alpha_blend(out, (134, 108, 66, 230), ((yy >= 7.5) & (yy < 8.8)).astype(np.float32) * fade)
    alpha_blend(out, (20, 16, 12, 220), ((yy >= 8.8) & (yy < 10.0)).astype(np.float32) * fade)
    dd = np.abs(xx - w * 0.5) * 0.75 + np.abs(yy - 7.5)
    alpha_blend(out, (24, 20, 14, 255), np.clip(7.4 - dd, 0.0, 1.0))
    alpha_blend(out, (216, 186, 124, 255), np.clip(6.2 - dd, 0.0, 1.0))
    alpha_blend(out, (108, 226, 246, 255), np.clip(3.2 - dd, 0.0, 1.0))
    write_png_rgba(OUT_DIR / "divider_brass.png", out)


def main() -> None:
    build_panel_ornate()
    build_card_recessed()
    build_button("btn_stone.png", top_rgb=(46, 51, 63), bot_rgb=(25, 29, 37),
                 border_rgb=(132, 114, 84), hi_rgb=(194, 174, 134), seed=301)
    build_button("btn_brass.png", top_rgb=(104, 80, 40), bot_rgb=(58, 44, 22),
                 border_rgb=(220, 184, 104), hi_rgb=(252, 228, 154), seed=302)
    build_button("btn_pressed.png", top_rgb=(22, 25, 33), bot_rgb=(36, 40, 50),
                 border_rgb=(172, 146, 96), hi_rgb=(122, 108, 78), seed=303, studs=False)
    build_button("btn_disabled.png", top_rgb=(24, 26, 32), bot_rgb=(18, 20, 25),
                 border_rgb=(58, 60, 68), hi_rgb=(74, 76, 84), seed=304, studs=False, alpha=200)
    build_bars()
    build_hud_plate()
    build_medallion_ring()
    build_divider()
    print(f"Generated {len(list(OUT_DIR.glob('*.png')))} UI textures in {OUT_DIR}")


if __name__ == "__main__":
    main()
