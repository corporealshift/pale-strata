#!/usr/bin/env python3
"""
Zero-dependency starter asset generator for Pale Strata (Milestone 0).
Generates crisp isometric 2:1 pixel art AND matching tangent-space normal maps
so Godot 4 CanvasTexture + PointLight2D dynamic lighting works out of the box.
"""

import math
import os
import random
import struct
import zlib

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT_DIR = os.path.join(ROOT, "game", "assets", "sprites")
os.makedirs(OUT_DIR, exist_ok=True)


def write_png(path: str, width: int, height: int, pixels: bytearray) -> None:
    """Write RGBA8 bytearray (width * height * 4) to a PNG file."""
    def chunk(tag: bytes, data: bytes) -> bytes:
        crc = zlib.crc32(tag + data) & 0xFFFFFFFF
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", crc)

    raw = bytearray()
    stride = width * 4
    for y in range(height):
        raw.append(0)  # Filter type 0 (None)
        raw.extend(pixels[y * stride : (y + 1) * stride])

    ihdr = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    png = (
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", ihdr)
        + chunk(b"IDAT", zlib.compress(bytes(raw), 9))
        + chunk(b"IEND", b"")
    )
    with open(path, "wb") as f:
        f.write(png)


class Canvas:
    def __init__(self, w: int, h: int):
        self.w = w
        self.h = h
        self.buf = bytearray(w * h * 4)

    def set_px(self, x: int, y: int, r: int, g: int, b: int, a: int = 255) -> None:
        if 0 <= x < self.w and 0 <= y < self.h:
            i = (y * self.w + x) * 4
            self.buf[i] = max(0, min(255, int(r)))
            self.buf[i + 1] = max(0, min(255, int(g)))
            self.buf[i + 2] = max(0, min(255, int(b)))
            self.buf[i + 3] = max(0, min(255, int(a)))

    def get_px(self, x: int, y: int):
        if 0 <= x < self.w and 0 <= y < self.h:
            i = (y * self.w + x) * 4
            return self.buf[i], self.buf[i + 1], self.buf[i + 2], self.buf[i + 3]
        return 0, 0, 0, 0

    def save(self, filename: str) -> None:
        write_png(os.path.join(OUT_DIR, filename), self.w, self.h, self.buf)


def normal_to_rgb(nx: float, ny: float, nz: float):
    length = math.sqrt(nx * nx + ny * ny + nz * nz)
    if length < 1e-6:
        return 128, 128, 255
    nx /= length
    ny /= length
    nz /= length
    # Godot 2D normal map convention: R=+X (right), G=+Y (down or up depending on flip; Godot expects +Y down -> green up/down works cleanly)
    return (
        int((nx * 0.5 + 0.5) * 255),
        int((ny * 0.5 + 0.5) * 255),
        int((nz * 0.5 + 0.5) * 255),
    )


def in_iso_diamond(x: int, y: int, cx: float, cy: float, hw: float, hh: float) -> bool:
    return abs(x + 0.5 - cx) / hw + abs(y + 0.5 - cy) / hh <= 1.0


def generate_floor_tiles():
    """Generate 3 weathered pale-chalk isometric 64x32 floor tiles + normal maps."""
    w, h = 64, 32
    base_palette = [
        (134, 129, 118),
        (124, 119, 108),
        (144, 138, 125),
        (112, 108, 99),
        (95, 92, 85),
    ]
    for variant in range(3):
        rng = random.Random(101 + variant * 37)
        diff = Canvas(w, h)
        norm = Canvas(w, h)
        heights = [[0.0 for _ in range(w)] for _ in range(h)]
        mask = [[False for _ in range(w)] for _ in range(h)]

        for y in range(h):
            for x in range(w):
                if not in_iso_diamond(x, y, 32.0, 16.0, 32.0, 16.0):
                    continue
                mask[y][x] = True
                # Compute isometric UV coordinates inside tile
                dx = (x + 0.5 - 32.0) / 32.0
                dy = (y + 0.5 - 16.0) / 16.0
                u = (dx + dy) * 0.5 + 0.5
                v = (dy - dx) * 0.5 + 0.5

                # Stratified mineral grain + subtle flagstone seam
                seam_u = abs((u * 2.0) % 1.0 - 0.5) > 0.45
                seam_v = abs((v * 2.0) % 1.0 - 0.5) > 0.45
                edge_dist = 1.0 - (abs(dx) + abs(dy))
                is_border = edge_dist < 0.08

                grain = math.sin(u * 19.0 + variant * 2.1) * math.cos(v * 13.0)
                noise = rng.uniform(-1.0, 1.0)
                hval = 0.65 + grain * 0.12 + noise * 0.08

                col = list(base_palette[int((u * 3 + v * 2 + variant) % len(base_palette))])
                if variant == 2 and abs(u - v) < 0.07:
                    # Pale mineral vein / fracture
                    col = [156, 154, 144]
                    hval -= 0.18
                if seam_u or seam_v:
                    col = [int(c * 0.72) for c in col]
                    hval -= 0.32
                elif is_border:
                    col = [int(c * 0.84) for c in col]
                    hval -= 0.14
                else:
                    jitter = int(noise * 7 + grain * 5)
                    col = [c + jitter for c in col]

                # Slight pale dust specks on variant 1
                if variant == 1 and rng.random() < 0.04:
                    col = [min(255, c + 18) for c in col]
                    hval += 0.15

                heights[y][x] = hval
                diff.set_px(x, y, col[0], col[1], col[2], 255)

        # Derive normal map from tile heightfield
        for y in range(h):
            for x in range(w):
                if not mask[y][x]:
                    continue
                hl = heights[y][max(0, x - 1)] if mask[y][max(0, x - 1)] else heights[y][x]
                hr = heights[y][min(w - 1, x + 1)] if mask[y][min(w - 1, x + 1)] else heights[y][x]
                hu = heights[max(0, y - 1)][x] if mask[max(0, y - 1)][x] else heights[y][x]
                hd = heights[min(h - 1, y + 1)][x] if mask[min(h - 1, y + 1)][x] else heights[y][x]
                nx = (hl - hr) * 2.2
                ny = (hu - hd) * 2.2
                nz = 1.0
                nr, ng, nb = normal_to_rgb(nx, ny, nz)
                norm.set_px(x, y, nr, ng, nb, 255)

        diff.save(f"floor_chalk_{variant}.png")
        norm.save(f"floor_chalk_{variant}_n.png")


def generate_wall_block():
    """Generate a 64x64 stratified ancient stone isometric wall block + normal map."""
    w, h = 64, 64
    diff = Canvas(w, h)
    norm = Canvas(w, h)
    rng = random.Random(404)

    # Top face diamond centered at (32, 16), extruded down 32px to base diamond at (32, 48)
    for y in range(h):
        for x in range(w):
            # 1) Top face
            if in_iso_diamond(x, y, 32.0, 16.0, 32.0, 16.0):
                dx = (x + 0.5 - 32.0) / 32.0
                dy = (y + 0.5 - 16.0) / 16.0
                edge = 1.0 - (abs(dx) + abs(dy))
                n = rng.uniform(-7, 7)
                c = 152 + n - (18 if edge < 0.09 else 0)
                diff.set_px(x, y, c + 4, c, c - 8, 255)
                nr, ng, nb = normal_to_rgb(rng.uniform(-0.08, 0.08), -0.25 + rng.uniform(-0.06, 0.06), 0.95)
                norm.set_px(x, y, nr, ng, nb, 255)
                continue

            # 2) Left vertical face (x in [0, 32), top edge y = 16 + x/2, bottom edge y = 48 + x/2)
            if 0 <= x < 32:
                y_top = 16.0 + x * 0.5
                y_bot = 48.0 + x * 0.5
                if y_top <= y + 0.5 <= y_bot:
                    rel_y = (y + 0.5 - y_top) / 32.0
                    # Stratified geological bands!
                    band = int(rel_y * 6)
                    band_shade = [108, 96, 118, 88, 104, 82][band % 6]
                    seam = abs((rel_y * 6) % 1.0) < 0.10 or (x % 16 == 0)
                    val = band_shade * (0.76 if seam else 1.0) + rng.uniform(-5, 5)
                    # Slight ochre/mineral band in stratum 2
                    r_tint = 10 if band == 2 else 3
                    diff.set_px(x, y, val + r_tint, val, val - 6, 255)
                    nr, ng, nb = normal_to_rgb(-0.78, 0.25 + (0.2 if seam else 0.0), 0.55)
                    norm.set_px(x, y, nr, ng, nb, 255)
                    continue

            # 3) Right vertical face (x in [32, 64), top edge y = 32 - (x-32)/2, bottom edge y = 64 - (x-32)/2)
            if 32 <= x < 64:
                y_top = 32.0 - (x - 32) * 0.5
                y_bot = 64.0 - (x - 32) * 0.5
                if y_top <= y + 0.5 <= y_bot:
                    rel_y = (y + 0.5 - y_top) / 32.0
                    band = int(rel_y * 6)
                    band_shade = [126, 114, 136, 102, 120, 96][band % 6]
                    seam = abs((rel_y * 6) % 1.0) < 0.10 or ((x - 32) % 16 == 0)
                    val = band_shade * (0.76 if seam else 1.0) + rng.uniform(-5, 5)
                    r_tint = 10 if band == 2 else 4
                    diff.set_px(x, y, val + r_tint, val + 1, val - 5, 255)
                    nr, ng, nb = normal_to_rgb(0.78, 0.25 + (0.2 if seam else 0.0), 0.55)
                    norm.set_px(x, y, nr, ng, nb, 255)

    diff.save("wall_stratum.png")
    norm.save("wall_stratum_n.png")


def generate_crystal_cluster():
    """Generate an ancient glowing phosphor-cyan mineral cluster (48x48) + normal map."""
    w, h = 48, 48
    diff = Canvas(w, h)
    norm = Canvas(w, h)

    # Three angled crystal spires: (base_x, base_y, tip_x, tip_y, half_width)
    spires = [
        (19, 39, 13, 14, 4.5),
        (28, 40, 35, 16, 4.2),
        (24, 41, 24, 6, 5.5),
    ]

    # Chalk rock base
    for y in range(34, 45):
        for x in range(11, 37):
            dx = (x - 24.0) / 12.5
            dy = (y - 39.5) / 5.0
            if dx * dx + dy * dy <= 1.0:
                shade = 105 - int(dy * 18)
                diff.set_px(x, y, shade + 4, shade + 2, shade - 4, 255)
                nr, ng, nb = normal_to_rgb(dx * 0.6, dy * 0.5 - 0.2, 0.75)
                norm.set_px(x, y, nr, ng, nb, 255)

    for bx, by, tx, ty, hw in spires:
        vx, vy = tx - bx, ty - by
        length = math.hypot(vx, vy)
        ux, uy = vx / length, vy / length
        px, py = -uy, ux  # perpendicular
        for y in range(h):
            for x in range(w):
                rx, ry = x - bx, y - by
                t = (rx * ux + ry * uy) / length
                if 0.0 <= t <= 1.0:
                    side = rx * px + ry * py
                    max_w = hw * (1.0 - 0.85 * (t ** 1.3))
                    if abs(side) <= max_w:
                        facet = -1.0 if side < 0 else 1.0
                        glow = 0.65 + 0.35 * t
                        if facet < 0:
                            r, g, b = int(78 * glow), int(185 * glow), int(205 * glow)
                            nr, ng, nb = normal_to_rgb(-0.65, -0.25, 0.70)
                        else:
                            r, g, b = int(140 * glow), int(238 * glow), int(246 * glow)
                            nr, ng, nb = normal_to_rgb(0.65, -0.25, 0.70)
                        # Bright crystal ridge
                        if abs(side) < 0.9:
                            r, g, b = min(255, r + 55), min(255, g + 35), min(255, b + 20)
                        diff.set_px(x, y, r, g, b, 255)
                        norm.set_px(x, y, nr, ng, nb, 255)

    diff.save("crystal_cluster.png")
    norm.save("crystal_cluster_n.png")


def generate_delver_sprite():
    """Generate a crisp 48x64 isometric Delver hero sprite + normal map."""
    w, h = 48, 64
    diff = Canvas(w, h)
    norm = Canvas(w, h)

    def paint_ellipse(cx, cy, rx, ry, col, z_scale=1.0, rim=True):
        for y in range(max(0, int(cy - ry - 1)), min(h, int(cy + ry + 2))):
            for x in range(max(0, int(cx - rx - 1)), min(w, int(cx + rx + 2))):
                nx = (x + 0.5 - cx) / rx
                ny = (y + 0.5 - cy) / ry
                d2 = nx * nx + ny * ny
                if d2 <= 1.0:
                    nz = math.sqrt(max(0.0, 1.0 - d2)) * z_scale
                    # Subtle directional pixel shading baked slightly, plus real normal map
                    shade = 0.78 + 0.25 * (-nx * 0.35 - ny * 0.35 + nz * 0.6)
                    if rim and d2 > 0.78:
                        shade *= 0.72
                    diff.set_px(x, y, col[0] * shade, col[1] * shade, col[2] * shade, 255)
                    nr, ng, nb = normal_to_rgb(nx, ny, nz)
                    norm.set_px(x, y, nr, ng, nb, 255)

    # Ground shadow (soft dark oval at feet)
    for y in range(50, 61):
        for x in range(11, 37):
            dx = (x - 24.0) / 12.0
            dy = (y - 55.5) / 4.8
            d = dx * dx + dy * dy
            if d <= 1.0:
                alpha = int((1.0 - d) * 125)
                diff.set_px(x, y, 10, 12, 16, alpha)
                norm.set_px(x, y, 128, 128, 255, alpha)

    # Heavy weathered ochre cloak / mantle behind torso
    paint_ellipse(24, 37, 11.5, 13.5, (118, 92, 66))

    # Armored greaves / boots
    paint_ellipse(19.5, 50, 3.6, 6.2, (88, 92, 98))
    paint_ellipse(28.5, 50, 3.6, 6.2, (82, 86, 92))

    # Torso relic plate
    paint_ellipse(24, 34, 8.8, 10.5, (124, 128, 132))
    # Broad layered pauldrons (distinct Delver silhouette)
    paint_ellipse(15.5, 29, 5.8, 5.2, (138, 134, 126))
    paint_ellipse(32.5, 29, 5.8, 5.2, (132, 128, 120))

    # Helmet / weathered kettle-visor helm
    paint_ellipse(24, 19, 6.2, 6.8, (142, 138, 130))
    # Dark visor slit
    for x in range(20, 29):
        diff.set_px(x, 20, 26, 28, 34, 255)
        norm.set_px(x, 20, 128, 128, 255, 255)

    # Heavy monolith pick / hammer held across right side
    for t in range(28):
        hx = int(31 + t * 0.35)
        hy = int(42 - t * 0.95)
        for ox in (-1, 0):
            diff.set_px(hx + ox, hy, 98, 76, 56, 255)
            norm.set_px(hx + ox, hy, 160, 128, 220, 255)
    # Stone-iron pick head
    for ox in range(-6, 6):
        for oy in range(-2, 2):
            px, py = 40 + ox, 16 + oy + abs(ox) // 3
            diff.set_px(px, py, 152, 156, 162, 255)
            norm.set_px(px, py, 128 + ox * 14, 128 + oy * 24, 230, 255)

    # Strapped warm amber furnace/lantern core on hip/chest
    paint_ellipse(16.5, 38, 3.0, 3.4, (255, 186, 78), rim=False)
    paint_ellipse(16.5, 38, 1.5, 1.7, (255, 240, 195), rim=False)

    diff.save("delver_idle.png")
    norm.save("delver_idle_n.png")


def generate_radial_light():
    """Generate a smooth 256x256 radial gradient for Godot PointLight2D."""
    size = 256
    c = Canvas(size, size)
    half = size / 2.0
    for y in range(size):
        for x in range(size):
            dx = (x + 0.5 - half) / half
            dy = (y + 0.5 - half) / half
            dist = math.hypot(dx, dy)
            if dist >= 1.0:
                val = 0
            else:
                # Smooth quadratic-cubic falloff for atmospheric D1 light radius
                f = (1.0 - dist) ** 2.1
                val = int(f * 255)
            c.set_px(x, y, val, val, val, 255 if val > 0 else 0)
    c.save("light_radial.png")


def generate_app_icon():
    """Generate a 128x128 Pale Strata app icon."""
    size = 128
    c = Canvas(size, size)
    strata_colors = [
        (30, 32, 38),
        (72, 68, 62),
        (114, 108, 96),
        (154, 148, 134),
        (88, 94, 98),
        (46, 56, 66),
        (24, 30, 38),
    ]
    for y in range(size):
        for x in range(size):
            wave = math.sin(x * 0.08 + y * 0.03) * 4.0
            idx = int(((y + wave) / size) * len(strata_colors))
            idx = max(0, min(len(strata_colors) - 1, idx))
            r, g, b = strata_colors[idx]

            # Descending glowing fissure / shaft down the center
            shaft_w = 5.0 + (1.0 - y / size) * 14.0
            dist_center = abs(x - size * 0.5 + math.sin(y * 0.09) * 3.0)
            if dist_center < shaft_w:
                t = 1.0 - dist_center / shaft_w
                if y < size * 0.52:
                    # Warm lantern amber near top
                    r = int(r * (1 - t) + 245 * t)
                    g = int(g * (1 - t) + 178 * t)
                    b = int(b * (1 - t) + 84 * t)
                else:
                    # Deep phosphor cyan below
                    r = int(r * (1 - t) + 96 * t)
                    g = int(g * (1 - t) + 225 * t)
                    b = int(b * (1 - t) + 235 * t)

            # Dark border frame
            if x < 5 or x >= size - 5 or y < 5 or y >= size - 5:
                r, g, b = 16, 18, 22
            c.set_px(x, y, r, g, b, 255)
    c.save("icon.png")


if __name__ == "__main__":
    generate_floor_tiles()
    generate_wall_block()
    generate_crystal_cluster()
    generate_delver_sprite()
    generate_radial_light()
    generate_app_icon()
    print(f"Generated M0 starter pixel-art + normal maps in {OUT_DIR}")
