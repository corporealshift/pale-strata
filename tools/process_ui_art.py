#!/usr/bin/env python3
"""Process generated Nano Banana UI art into clean game-ready PNGs in game/assets/."""
from pathlib import Path
import subprocess
import struct
import zlib
import numpy as np

BRAIN = Path("/home/kyle/.gemini/antigravity/brain/9e01bc95-5351-4a9b-a6f9-9f9d2a575fc0")
ROOT = Path(__file__).resolve().parent.parent
PORTRAITS_DIR = ROOT / "game" / "assets" / "ui" / "portraits"
UI_ICONS_DIR = ROOT / "game" / "assets" / "icons" / "ui"
SKILL_ICONS_DIR = ROOT / "game" / "assets" / "icons" / "skills"
UI_DIR = ROOT / "game" / "assets" / "ui"

for d in [PORTRAITS_DIR, UI_ICONS_DIR, SKILL_ICONS_DIR, UI_DIR]:
    d.mkdir(parents=True, exist_ok=True)


def run_magick(args: list[str]) -> None:
    subprocess.run(["magick"] + args, check=True)


def read_rgba(path: Path) -> np.ndarray:
    """Decode any image via ImageMagick to raw RGBA uint8 numpy array."""
    probe = subprocess.check_output(["magick", "identify", "-format", "%w %h", str(path)], text=True).strip()
    w, h = map(int, probe.split())
    raw = subprocess.check_output(["magick", str(path), "-depth", "8", "rgba:-"])
    return np.frombuffer(raw, dtype=np.uint8).reshape((h, w, 4)).copy()


def write_png_rgba(path: Path, rgba: np.ndarray) -> None:
    arr = np.ascontiguousarray(np.clip(rgba, 0, 255).astype(np.uint8))
    h, w, _ = arr.shape
    raw = b"".join(b"\x00" + arr[y].tobytes() for y in range(h))

    def chunk(tag: bytes, data: bytes) -> bytes:
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    ihdr = struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(raw, 6)) + chunk(b"IEND", b"")
    path.write_bytes(png)


def key_black_floodfill(rgba: np.ndarray, threshold: float = 22.0, feather: float = 16.0) -> np.ndarray:
    """Remove exterior pure-black background using flood-fill from borders so dark interior shadows stay opaque!"""
    h, w, _ = rgba.shape
    rgb = rgba[..., :3].astype(np.float32)
    luma = 0.299 * rgb[..., 0] + 0.587 * rgb[..., 1] + 0.114 * rgb[..., 2]
    maxc = np.max(rgb, axis=-1)
    is_bg_cand = maxc < threshold

    # BFS flood fill from all 4 outer edges
    visited = np.zeros((h, w), dtype=bool)
    q = []
    for x in range(w):
        for y in (0, h - 1):
            if is_bg_cand[y, x] and not visited[y, x]:
                visited[y, x] = True
                q.append((y, x))
    for y in range(h):
        for x in (0, w - 1):
            if is_bg_cand[y, x] and not visited[y, x]:
                visited[y, x] = True
                q.append((y, x))
    idx = 0
    while idx < len(q):
        cy, cx = q[idx]
        idx += 1
        for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
            ny, nx = cy + dy, cx + dx
            if 0 <= ny < h and 0 <= nx < w and not visited[ny, nx] and is_bg_cand[ny, nx]:
                visited[ny, nx] = True
                q.append((ny, nx))

    # Soft 2px feather fringe around background edge
    edge = np.zeros((h, w), dtype=bool)
    for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1), (-1, -1), (1, 1), (-1, 1), (1, -1)):
        shifted = np.zeros((h, w), dtype=bool)
        sy0, sy1 = max(0, -dy), min(h, h - dy)
        sx0, sx1 = max(0, -dx), min(w, w - dx)
        shifted[sy0:sy1, sx0:sx1] = visited[sy0 + dy:sy1 + dy, sx0 + dx:sx1 + dx]
        edge |= shifted & ~visited

    out = rgba.astype(np.float32)
    out[visited, 3] = 0.0
    fringe_alpha = np.clip((luma - (threshold * 0.45)) / max(1.0, feather), 0.0, 1.0) * 255.0
    out[edge, 3] = np.minimum(out[edge, 3], fringe_alpha[edge])
    return np.clip(out, 0, 255).astype(np.uint8)


def crop_to_alpha(rgba: np.ndarray, pad: int = 8) -> np.ndarray:
    ys, xs = np.where(rgba[..., 3] > 10)
    if len(ys) == 0:
        return rgba
    h, w, _ = rgba.shape
    y0 = max(0, int(ys.min()) - pad)
    y1 = min(h, int(ys.max()) + pad + 1)
    x0 = max(0, int(xs.min()) - pad)
    x1 = min(w, int(xs.max()) + pad + 1)
    return rgba[y0:y1, x0:x1]


def recolor_crimson_liquid(rgba: np.ndarray, target_rgb: tuple[float, float, float]) -> np.ndarray:
    """Shift ONLY crimson-red liquid pixels inside the glass flask to target_rgb, preserving antique bronze bands."""
    out = rgba.astype(np.float32).copy()
    r, g, b, a = out[..., 0], out[..., 1], out[..., 2], out[..., 3]
    # Crimson liquid has strong red dominance over green & blue (bronze has green ~0.75*red)
    redness = np.clip((r - np.maximum(g, b) * 1.18) / 70.0, 0.0, 1.0)
    mask = redness * (a > 20).astype(np.float32)
    # Luminance of liquid drives brightness of target color
    lum = np.clip((0.55 * r + 0.30 * g + 0.15 * b) / 185.0, 0.15, 1.35)
    tr, tg, tb = target_rgb
    nr = np.clip(tr * lum, 0, 255)
    ng = np.clip(tg * lum, 0, 255)
    nb = np.clip(tb * lum, 0, 255)
    out[..., 0] = r * (1.0 - mask) + nr * mask
    out[..., 1] = g * (1.0 - mask) + ng * mask
    out[..., 2] = b * (1.0 - mask) + nb * mask
    return np.clip(out, 0, 255).astype(np.uint8)


def process_portraits() -> None:
    mapping = {
        "delver": "delver_portrait_1798556912167.jpg",
        "surveyor": "surveyor_portrait_1798556921719.jpg",
        "resonant": "resonant_portrait_1798556982597.jpg",
        "orin": "orin_portrait_1798556921719.jpg",
        "mira": "portrait_mira_1798556914355.jpg",
        "maren": "portrait_maren_tolliver_1798556925870.jpg",
        "innkeeper": "innkeeper_portrait_1798556977857.jpg",
    }
    for name, fname in mapping.items():
        src = BRAIN / fname
        if src.exists():
            dst = PORTRAITS_DIR / f"{name}.png"
            run_magick([str(src), "-resize", "256x256^", "-gravity", "center", "-extent", "256x256", str(dst)])
            print("Portrait:", dst.name)


def process_title_crest() -> None:
    src = BRAIN / "title_crest_1798556912109.jpg"
    rgba = read_rgba(src)
    keyed = key_black_floodfill(rgba, threshold=20.0, feather=18.0)
    cropped = crop_to_alpha(keyed, pad=12)
    tmp = UI_DIR / "_tmp_crest.png"
    write_png_rgba(tmp, cropped)
    dst = UI_DIR / "title_crest.png"
    run_magick([str(tmp), "-resize", "520x360>", str(dst)])
    tmp.unlink()
    print("Title crest:", dst.name)


def process_flasks_and_tonics() -> None:
    src = BRAIN / "health_flask_1798556922807.jpg"
    rgba = read_rgba(src)
    keyed = key_black_floodfill(rgba, threshold=20.0, feather=18.0)
    cropped = crop_to_alpha(keyed, pad=10)
    # Pad to square centered
    h, w, _ = cropped.shape
    side = max(h, w)
    sq = np.zeros((side, side, 4), dtype=np.uint8)
    sq[(side - h) // 2:(side - h) // 2 + h, (side - w) // 2:(side - w) // 2 + w] = cropped

    variants = {
        "flask_hp": None,
        "flask_en": (46.0, 198.0, 245.0),
        "tonic_stone_skin": (218.0, 148.0, 62.0),
        "tonic_resonance_surge": (72.0, 232.0, 252.0),
        "tonic_piercing_sight": (118.0, 224.0, 96.0),
        "tonic_grand_elixir": (248.0, 206.0, 82.0),
    }
    for name, tint in variants.items():
        img = sq if tint is None else recolor_crimson_liquid(sq, tint)
        tmp = UI_ICONS_DIR / f"_tmp_{name}.png"
        dst = UI_ICONS_DIR / f"{name}.png"
        write_png_rgba(tmp, img)
        run_magick([str(tmp), "-resize", "128x128", str(dst)])
        tmp.unlink()
        print("Icon:", dst.name)


def process_skills() -> None:
    grid_src = BRAIN / "skill_icon_grid_1_1798556921732.jpg"
    rgba = read_rgba(grid_src)
    H, W, _ = rgba.shape
    cw, ch = W // 3, H // 3
    # Trim 3.5% inset inside each cell so black grid dividers never appear
    mx, my = int(cw * 0.04), int(ch * 0.04)

    base_map = [
        (0, 0, "rending_cleave"),
        (0, 1, "seismic_slam"),
        (0, 2, "iron_brace"),
        (1, 0, "quartz_lance"),
        (1, 1, "fault_line"),
        (1, 2, "harmonic_ward"),
        (2, 0, "barbed_bolt"),
        (2, 1, "fissure_snare"),
        (2, 2, "chalk_step"),
    ]
    for r, c, sid in base_map:
        cell = rgba[r * ch + my:(r + 1) * ch - my, c * cw + mx:(c + 1) * cw - mx]
        tmp = SKILL_ICONS_DIR / f"_tmp_{sid}.png"
        dst = SKILL_ICONS_DIR / f"{sid}.png"
        write_png_rgba(tmp, cell)
        run_magick([str(tmp), "-resize", "192x192!", str(dst)])
        tmp.unlink()
        print("Skill base:", dst.name)

    # Derive crisp hue/flip variants for the other 19 unlockable skills so every skill has rich painted art!
    derived = {
        "hollow_bell":      ("harmonic_ward", ["-modulate", "105,115,112"]),
        "marrow_spike":     ("fault_line",    ["-modulate", "102,85,155", "-flop"]),
        "whirlwind_cleave": ("rending_cleave",["-modulate", "108,125,94", "-flop"]),
        "tectonic_spire":   ("seismic_slam",  ["-modulate", "106,120,90", "-flop"]),
        "resonance_nova":   ("harmonic_ward", ["-modulate", "112,130,96"]),
        "crystal_aegis":    ("iron_brace",    ["-modulate", "106,115,175"]),
        "phase_blink":      ("chalk_step",    ["-modulate", "110,130,108", "-flop"]),
        "volley_shot":      ("barbed_bolt",   ["-modulate", "106,120,115", "-flop"]),
        "caltrop_trap":     ("fissure_snare", ["-modulate", "104,115,92", "-flop"]),
        "shatter_lance":    ("quartz_lance",  ["-modulate", "110,125,118", "-flop"]),
        "battering_charge": ("iron_brace",    ["-modulate", "108,125,92", "-flop"]),
        "shatterbrand":     ("rending_cleave",["-modulate", "108,118,168"]),
        "aftershock_totem": ("fault_line",    ["-modulate", "105,120,86"]),
        "chain_resonance":  ("quartz_lance",  ["-modulate", "106,130,88"]),
        "void_cadence":     ("harmonic_ward", ["-modulate", "95,125,132", "-flop"]),
        "monolith_beacon":  ("seismic_slam",  ["-modulate", "105,110,175"]),
        "shale_mine":       ("fissure_snare", ["-modulate", "106,125,84"]),
        "grapple_vault":    ("chalk_step",    ["-modulate", "104,115,82"]),
        "piercing_barrage": ("barbed_bolt",   ["-modulate", "108,125,148"]),
    }
    for sid, (base_id, fx) in derived.items():
        src = SKILL_ICONS_DIR / f"{base_id}.png"
        dst = SKILL_ICONS_DIR / f"{sid}.png"
        run_magick([str(src)] + fx + [str(dst)])
    print(f"Total skill icons: {len(list(SKILL_ICONS_DIR.glob('*.png')))}")


def main() -> None:
    process_portraits()
    process_title_crest()
    process_flasks_and_tonics()
    process_skills()


if __name__ == "__main__":
    main()
