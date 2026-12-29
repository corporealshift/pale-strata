#!/usr/bin/env python3
"""
Procedural Acoustic DSP Audio Generator for Pale Strata.
Synthesizes organic dark-fantasy subterranean ARPG sound effects and seamless
cavern ambience using modal limestone/metal/crystal resonators, swept pink noise,
sub-bass impact envelopes, and FFT cavern convolution reverb.

Run:
    python3 tools/audio_gen/generate_sfx.py
"""

import math
import os
import wave
import numpy as np

SR = 22050
ROOT_DIR = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT_DIR = os.path.join(ROOT_DIR, "game", "assets", "audio")


def rng(seed: int) -> np.random.Generator:
    return np.random.default_rng(seed)


def fft_filter(sig: np.ndarray, lo: float = 0.0, hi: float = SR * 0.5, order: float = 2.0) -> np.ndarray:
    n = len(sig)
    freqs = np.fft.rfftfreq(n, 1.0 / SR)
    spec = np.fft.rfft(sig)
    mask = np.ones_like(freqs)
    if lo > 0.0:
        mask *= 1.0 / np.sqrt(1.0 + (lo / np.maximum(freqs, 1e-3)) ** (2.0 * order))
    if hi < SR * 0.49:
        mask *= 1.0 / np.sqrt(1.0 + (freqs / max(hi, 1.0)) ** (2.0 * order))
    return np.fft.irfft(spec * mask, n=n)


def pink_noise(n: int, seed: int) -> np.ndarray:
    g = rng(seed)
    white = g.standard_normal(n)
    freqs = np.fft.rfftfreq(n, 1.0 / SR)
    spec = np.fft.rfft(white)
    scale = 1.0 / np.maximum(freqs, 20.0) ** 0.55
    scale[0] = 0.0
    out = np.fft.irfft(spec * scale, n=n)
    return out / (np.max(np.abs(out)) + 1e-8)


def make_cavern_ir(dur: float = 0.85, decay: float = 4.2, seed: int = 901) -> np.ndarray:
    n = int(SR * dur)
    t = np.arange(n) / SR
    g = rng(seed)
    ir = g.standard_normal(n) * np.exp(-t * decay)
    # Early stone wall reflections
    for delay_s, amp in [(0.017, 0.55), (0.033, 0.42), (0.058, 0.34), (0.089, 0.25), (0.132, 0.18)]:
        idx = int(delay_s * SR)
        if idx < n:
            ir[idx] += amp
    ir = fft_filter(ir, lo=60.0, hi=2800.0, order=2.0)
    ir[0] = 1.0
    return ir / (np.sqrt(np.sum(ir ** 2)) + 1e-8)


CAVERN_IR = make_cavern_ir()


def add_reverb(sig: np.ndarray, wet: float = 0.0, tail_s: float = 0.05) -> np.ndarray:
    """Keep combat/skill SFX dry at asset level so Godot's live AudioEffectReverb bus
    applies cavernous echo ONLY inside underground dungeons and stays crisp outdoors!"""
    if wet <= 0.001:
        return sig
    pad = int(SR * tail_s)
    padded = np.concatenate([sig, np.zeros(pad)])
    n_fft = 1 << (len(padded) + len(CAVERN_IR) - 1).bit_length()
    conv = np.fft.irfft(np.fft.rfft(padded, n_fft) * np.fft.rfft(CAVERN_IR, n_fft), n_fft)[: len(padded)]
    return padded * (1.0 - wet) + conv * wet


def soft_clip(sig: np.ndarray, drive: float = 1.4, peak: float = 0.90) -> np.ndarray:
    y = np.tanh(sig * drive)
    m = np.max(np.abs(y)) + 1e-8
    return (y / m) * peak


def fade_edges(sig: np.ndarray, fade_in_s: float = 0.004, fade_out_s: float = 0.03) -> np.ndarray:
    y = sig.copy()
    ni = min(len(y) // 4, int(SR * fade_in_s))
    no = min(len(y) // 2, int(SR * fade_out_s))
    if ni > 1:
        y[:ni] *= np.linspace(0.0, 1.0, ni)
    if no > 1:
        y[-no:] *= np.linspace(1.0, 0.0, no) ** 1.6
    return y


def save_wav(name: str, sig: np.ndarray) -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    path = os.path.join(OUT_DIR, name)
    pcm = np.clip(sig, -1.0, 1.0)
    data = (pcm * 32767.0).astype(np.int16)
    with wave.open(path, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(data.tobytes())


def swept_noise(dur: float, f_start: float, f_end: float, bw: float, seed: int) -> np.ndarray:
    """Time-varying bandpass-swept whoosh by blending overlapping filtered slices."""
    n = int(SR * dur)
    base = pink_noise(n, seed)
    t = np.arange(n) / SR
    out = np.zeros(n)
    bands = 6
    for i in range(bands):
        u = i / float(bands - 1)
        fc = f_start * ((f_end / max(f_start, 10.0)) ** u)
        filtered = fft_filter(base, lo=max(30.0, fc * (1.0 - bw)), hi=min(SR * 0.48, fc * (1.0 + bw)), order=2.5)
        center = u * dur
        win = np.exp(-0.5 * ((t - center) / (dur / 3.2)) ** 2)
        out += filtered * win
    return out


def modal_ping(dur: float, partials: list, phase_seed: int = 1) -> np.ndarray:
    """partials = [(freq_hz, amp, decay_rate), ...]"""
    n = int(SR * dur)
    t = np.arange(n) / SR
    g = rng(phase_seed)
    out = np.zeros(n)
    for freq, amp, dec in partials:
        ph = g.uniform(0.0, math.tau)
        out += amp * np.sin(math.tau * freq * t + ph) * np.exp(-t * dec)
    return out


def pitch_drop_thump(dur: float, f0: float, f1: float, decay: float) -> np.ndarray:
    n = int(SR * dur)
    t = np.arange(n) / SR
    freq = f1 + (f0 - f1) * np.exp(-t * (decay * 2.2))
    phase = np.cumsum(math.tau * freq / SR)
    return np.sin(phase) * np.exp(-t * decay)


# --- 1. Player Combat SFX ---

def gen_swing_heavy() -> np.ndarray:
    dur = 0.34
    n = int(SR * dur)
    t = np.arange(n) / SR
    whoosh = swept_noise(dur, 880.0, 190.0, 0.45, seed=101)
    env = np.sin(np.pi * np.clip(t / dur, 0.0, 1.0)) ** 1.35
    iron = modal_ping(dur, [(165.0, 0.14, 12.0), (412.0, 0.09, 18.0)], phase_seed=102) * env
    y = whoosh * env * 0.95 + iron * 0.35
    return fade_edges(soft_clip(y, drive=1.25, peak=0.82))


def gen_hit_stone(seed: int, pitch_mul: float = 1.0) -> np.ndarray:
    dur = 0.30
    n = int(SR * dur)
    t = np.arange(n) / SR
    thump = pitch_drop_thump(dur, 175.0 * pitch_mul, 44.0, 16.0) * 0.85
    crack = fft_filter(pink_noise(n, seed), lo=550.0, hi=4800.0) * np.exp(-t * 36.0) * 1.15
    stone = modal_ping(dur, [
        (240.0 * pitch_mul, 0.42, 22.0),
        (535.0 * pitch_mul, 0.30, 28.0),
        (980.0 * pitch_mul, 0.20, 34.0),
        (1640.0 * pitch_mul, 0.12, 42.0),
    ], phase_seed=seed + 1)
    # Tiny secondary bone/gravel crunch 32ms later
    crunch = np.roll(fft_filter(pink_noise(n, seed + 5), lo=900.0, hi=5200.0) * np.exp(-t * 42.0), int(0.032 * SR)) * 0.45
    y = thump + crack + stone * 0.55 + crunch
    return fade_edges(soft_clip(y, drive=1.65, peak=0.90))


def gen_hit_crit() -> np.ndarray:
    dur = 0.42
    n = int(SR * dur)
    t = np.arange(n) / SR
    base = gen_hit_stone(209, 0.92)[:n] if len(gen_hit_stone(209, 0.92)) >= n else np.pad(gen_hit_stone(209, 0.92), (0, n - len(gen_hit_stone(209, 0.92))))
    shatter = fft_filter(pink_noise(n, 211), lo=1800.0, hi=7500.0) * np.exp(-t * 18.0) * 0.65
    ring = modal_ping(dur, [
        (690.0, 0.28, 8.5),
        (1385.0, 0.22, 11.0),
        (2140.0, 0.16, 14.0),
    ], phase_seed=212)
    y = base * 0.9 + shatter + ring * 0.6
    return fade_edges(soft_clip(y, drive=1.55, peak=0.92))


def gen_seismic_slam() -> np.ndarray:
    dur = 0.85
    n = int(SR * dur)
    t = np.arange(n) / SR
    # Huge tectonic sub-bass boom
    boom = pitch_drop_thump(dur, 118.0, 29.0, 4.6) * 1.35
    # Violent initial stone fracture crack
    crack = fft_filter(pink_noise(n, 301), lo=180.0, hi=4200.0) * np.exp(-t * 20.0) * 1.15
    # Deep rumbling fissure tail
    rumble = fft_filter(pink_noise(n, 302), lo=35.0, hi=260.0) * np.exp(-t * 3.2) * (1.0 - np.exp(-t * 40.0)) * 0.95
    # Cascading falling limestone debris clatter
    g = rng(303)
    debris = np.zeros(n)
    for _ in range(14):
        d_s = g.uniform(0.05, 0.52)
        idx = int(d_s * SR)
        cl = modal_ping(0.08, [(g.uniform(320, 950), 0.35, 38.0), (g.uniform(1100, 2400), 0.2, 48.0)], int(g.integers(1, 999)))
        end = min(n, idx + len(cl))
        debris[idx:end] += cl[: end - idx] * g.uniform(0.25, 0.65)
    y = boom + crack + rumble + debris * 0.55
    return fade_edges(soft_clip(y, drive=1.75, peak=0.95))


def gen_skill_guard() -> np.ndarray:
    dur = 0.55
    n = int(SR * dur)
    t = np.arange(n) / SR
    thud = pitch_drop_thump(dur, 140.0, 52.0, 14.0) * 0.55
    bell = modal_ping(dur, [
        (293.66, 0.36, 5.5),   # D4
        (440.00, 0.28, 6.2),   # A4
        (659.25, 0.18, 8.0),   # E5
        (1188.0, 0.12, 11.0),  # metallic overtone
    ], phase_seed=310) * (1.0 - np.exp(-t * 60.0))
    return fade_edges(soft_clip(thud + bell, drive=1.25, peak=0.85))


def gen_skill_cast_crystal() -> np.ndarray:
    dur = 0.48
    n = int(SR * dur)
    t = np.arange(n) / SR
    whoosh = swept_noise(dur, 420.0, 2200.0, 0.40, seed=320) * np.exp(-t * 4.5) * 0.65
    chime = modal_ping(dur, [
        (587.33, 0.34, 6.5),
        (880.00, 0.28, 7.2),
        (1318.5, 0.22, 8.5),
        (2349.3, 0.14, 11.0),
    ], phase_seed=321) * (1.0 - np.exp(-t * 45.0))
    return fade_edges(soft_clip(whoosh + chime, drive=1.2, peak=0.85))


def gen_skill_dash() -> np.ndarray:
    dur = 0.26
    n = int(SR * dur)
    t = np.arange(n) / SR
    whoosh = swept_noise(dur, 1600.0, 320.0, 0.50, seed=330)
    gravel = fft_filter(pink_noise(n, 331), lo=1200.0, hi=5500.0) * np.exp(-t * 16.0) * 0.55
    env = np.sin(np.pi * np.clip(t / dur, 0.0, 1.0)) ** 0.9
    return fade_edges(soft_clip((whoosh + gravel) * env, drive=1.3, peak=0.80))


def gen_player_hurt() -> np.ndarray:
    dur = 0.28
    n = int(SR * dur)
    t = np.arange(n) / SR
    thud = pitch_drop_thump(dur, 160.0, 48.0, 15.0) * 0.95
    plate = modal_ping(dur, [(320.0, 0.35, 16.0), (615.0, 0.25, 22.0), (1120.0, 0.15, 28.0)], phase_seed=340)
    grit = fft_filter(pink_noise(n, 341), lo=400.0, hi=2600.0) * np.exp(-t * 28.0) * 0.6
    return fade_edges(soft_clip(thud + plate * 0.55 + grit, drive=1.5, peak=0.86))


def gen_footstep(seed: int, pitch_mul: float = 1.0) -> np.ndarray:
    dur = 0.12
    n = int(SR * dur)
    t = np.arange(n) / SR
    tap = pitch_drop_thump(dur, 150.0 * pitch_mul, 60.0, 38.0) * 0.55
    grit = fft_filter(pink_noise(n, seed), lo=600.0, hi=3200.0) * np.exp(-t * 52.0) * 0.60
    clink = modal_ping(dur, [(420.0 * pitch_mul, 0.14, 48.0), (890.0 * pitch_mul, 0.08, 60.0)], seed + 2)
    return fade_edges(soft_clip(tap + grit + clink, drive=1.2, peak=0.62))


# --- 2. Enemy SFX ---

def gen_husk_swipe() -> np.ndarray:
    dur = 0.34
    n = int(SR * dur)
    t = np.arange(n) / SR
    slash = swept_noise(dur, 1450.0, 280.0, 0.42, seed=401)
    scrape = fft_filter(pink_noise(n, 402), lo=1800.0, hi=5400.0) * np.exp(-t * 14.0) * 0.50
    hollow = modal_ping(dur, [(190.0, 0.24, 10.0), (310.0, 0.16, 13.0)], phase_seed=403)
    env = np.sin(np.pi * np.clip(t / dur, 0.0, 1.0)) ** 1.1
    return fade_edges(soft_clip((slash + scrape) * env + hollow * 0.4, drive=1.4, peak=0.82))


def gen_husk_creak() -> np.ndarray:
    """Eerie dry calcified bone/limestone joint-seize creak."""
    dur = 0.22
    n = int(SR * dur)
    t = np.arange(n) / SR
    # Stick-slip impulse train (micro bone-grinding clicks)
    g = rng(410)
    clicks = np.zeros(n)
    for pos_s in np.linspace(0.015, 0.16, 7):
        idx = int((pos_s + g.uniform(-0.005, 0.005)) * SR)
        if 0 <= idx < n - 60:
            clicks[idx : idx + 60] += g.standard_normal(60) * np.exp(-np.arange(60) / 14.0)
    creak = fft_filter(clicks, lo=380.0, hi=2600.0, order=2.5)
    body = modal_ping(dur, [(295.0, 0.22, 18.0), (540.0, 0.18, 22.0), (880.0, 0.12, 28.0)], phase_seed=411)
    return fade_edges(soft_clip(creak * 1.1 + body * 0.35, drive=1.3, peak=0.68))


def gen_stalker_lunge() -> np.ndarray:
    dur = 0.26
    n = int(SR * dur)
    t = np.arange(n) / SR
    hiss = swept_noise(dur, 2600.0, 680.0, 0.38, seed=420)
    rip = fft_filter(pink_noise(n, 421), lo=1500.0, hi=6200.0) * np.exp(-t * 20.0) * 0.75
    env = np.sin(np.pi * np.clip(t / dur, 0.0, 1.0)) ** 0.9
    return fade_edges(soft_clip((hiss * 0.8 + rip) * env, drive=1.4, peak=0.80))


def gen_spitter_charge() -> np.ndarray:
    dur = 0.52
    n = int(SR * dur)
    t = np.arange(n) / SR
    # Rising phosphor-quartz shimmer
    f1 = 360.0 + 480.0 * (t / dur) ** 1.6
    f2 = f1 * 1.503
    ph1 = np.cumsum(math.tau * f1 / SR)
    ph2 = np.cumsum(math.tau * f2 / SR)
    env = (t / dur) ** 1.4 * np.exp(-np.maximum(0.0, t - dur * 0.88) * 30.0)
    y = (np.sin(ph1) * 0.55 + np.sin(ph2) * 0.32) * env
    air = swept_noise(dur, 600.0, 2800.0, 0.35, seed=430) * env * 0.35
    return fade_edges(soft_clip(y + air, drive=1.15, peak=0.72))


def gen_spitter_fire() -> np.ndarray:
    dur = 0.30
    n = int(SR * dur)
    t = np.arange(n) / SR
    snap = modal_ping(dur, [
        (1180.0, 0.42, 16.0),
        (1780.0, 0.32, 20.0),
        (2890.0, 0.22, 26.0),
    ], phase_seed=435)
    zip_n = swept_noise(dur, 2400.0, 480.0, 0.42, seed=436) * np.exp(-t * 14.0) * 0.65
    return fade_edges(soft_clip(snap + zip_n, drive=1.35, peak=0.84))


def gen_enemy_death() -> np.ndarray:
    dur = 0.72
    n = int(SR * dur)
    t = np.arange(n) / SR
    # Collapsing pile of shattered calcified bones & tumbling limestone
    collapse = pitch_drop_thump(dur, 130.0, 38.0, 9.0) * 0.75
    dust = fft_filter(pink_noise(n, 450), lo=220.0, hi=2600.0) * np.exp(-t * 5.0) * 0.55
    g = rng(451)
    clatter = np.zeros(n)
    for _ in range(18):
        d_s = g.uniform(0.02, 0.56)
        idx = int(d_s * SR)
        f = g.uniform(420.0, 1950.0)
        piece = modal_ping(0.09, [(f, 0.35, 36.0), (f * 1.62, 0.22, 48.0)], int(g.integers(1, 999)))
        end = min(n, idx + len(piece))
        clatter[idx:end] += piece[: end - idx] * g.uniform(0.22, 0.65)
    return fade_edges(soft_clip(collapse + dust + clatter * 0.75, drive=1.45, peak=0.88))


# --- 3. RPG Feedback & Subterranean Ambience ---

def gen_flask_drink() -> np.ndarray:
    dur = 0.42
    n = int(SR * dur)
    t = np.arange(n) / SR
    clink = modal_ping(0.16, [(1680.0, 0.30, 28.0), (3120.0, 0.18, 36.0)], phase_seed=501)
    clink_pad = np.pad(clink, (0, n - len(clink)))
    shimmer = modal_ping(dur, [
        (392.00, 0.26, 6.0),
        (587.33, 0.24, 6.5),
        (783.99, 0.18, 7.5),
    ], phase_seed=502) * (1.0 - np.exp(-t * 14.0))
    return fade_edges(soft_clip(add_reverb(clink_pad * 0.5 + shimmer * 0.75, wet=0.30, tail_s=0.32), drive=1.15, peak=0.78))


def gen_loot_drop() -> np.ndarray:
    """Crisp Diablo-style metallic/relic clink hitting stone flagstones."""
    dur = 0.34
    n = int(SR * dur)
    c1 = modal_ping(0.22, [(1420.0, 0.36, 22.0), (2290.0, 0.28, 26.0), (3640.0, 0.18, 34.0)], phase_seed=510)
    c2 = modal_ping(0.20, [(1540.0, 0.24, 24.0), (2490.0, 0.18, 28.0)], phase_seed=511)
    y = np.zeros(n)
    y[: len(c1)] += c1
    off = int(0.085 * SR)
    y[off : off + len(c2)] += c2 * 0.65
    return fade_edges(soft_clip(add_reverb(y, wet=0.28, tail_s=0.26), drive=1.2, peak=0.80))


def gen_tablet_pickup() -> np.ndarray:
    dur = 0.75
    n = int(SR * dur)
    t = np.arange(n) / SR
    # Deep resonant ancient stone chime (D3 + A3 + F4 + A4)
    chord = modal_ping(dur, [
        (146.83, 0.38, 3.2),
        (220.00, 0.32, 3.6),
        (349.23, 0.24, 4.2),
        (440.00, 0.22, 4.6),
        (659.25, 0.14, 5.5),
    ], phase_seed=520) * (1.0 - np.exp(-t * 25.0))
    return fade_edges(soft_clip(add_reverb(chord, wet=0.40, tail_s=0.55), drive=1.15, peak=0.84))


def gen_level_up() -> np.ndarray:
    """Solemn, dark-fantasy subterranean monolith resonance chord (D2-A2-D3-F3-A3-D4)."""
    dur = 1.35
    n = int(SR * dur)
    t = np.arange(n) / SR
    base = modal_ping(dur, [
        (73.42,  0.40, 1.8),
        (146.83, 0.36, 2.0),
        (220.00, 0.30, 2.2),
        (293.66, 0.26, 2.4),
        (349.23, 0.20, 2.8),
        (440.00, 0.18, 3.0),
        (587.33, 0.12, 3.5),
    ], phase_seed=530) * (1.0 - np.exp(-t * 8.0))
    shimmer = swept_noise(dur, 260.0, 1200.0, 0.45, seed=531) * np.exp(-t * 2.6) * 0.22
    return fade_edges(soft_clip(add_reverb(base + shimmer, wet=0.44, tail_s=0.75), drive=1.18, peak=0.88))


def gen_ambience_stratum1() -> np.ndarray:
    """14-second seamless dark subterranean cavern wind, chasm hum, and distant drips."""
    loop_s = 14.0
    xfade_s = 2.5
    total_s = loop_s + xfade_s
    n_tot = int(SR * total_s)
    t = np.arange(n_tot) / SR

    # 1. Deep subterranean cavern draft rumble (slow breathing modulation)
    wind = fft_filter(pink_noise(n_tot, 601), lo=28.0, hi=195.0, order=2.5)
    breath = 0.68 + 0.32 * np.sin(math.tau * t / 7.0) * np.cos(math.tau * t / 4.66)
    wind *= breath * 0.72

    # 2. Whispered ghostly crystalline mineral resonance far in the abyss (D2 + A2 + E3)
    drone = (
        0.16 * np.sin(math.tau * 73.42 * t + 0.3 * np.sin(math.tau * t / 7.0))
        + 0.11 * np.sin(math.tau * 110.00 * t + 0.5)
        + 0.05 * np.sin(math.tau * 164.81 * t + 1.2) * (0.6 + 0.4 * np.sin(math.tau * t / 4.66))
    )

    # 3. Occasional distant echoing chasm water/mineral drips
    g = rng(605)
    drips = np.zeros(n_tot)
    for d_time in [1.8, 4.9, 8.3, 11.7, 13.9]:
        idx = int(d_time * SR)
        d_n = int(0.14 * SR)
        dt = np.arange(d_n) / SR
        f0 = g.uniform(620.0, 980.0)
        f = f0 * (1.0 + 0.55 * (dt / 0.14))
        drip = np.sin(np.cumsum(math.tau * f / SR)) * np.exp(-dt * 28.0) * (1.0 - np.exp(-dt * 300.0))
        if idx + d_n < n_tot:
            drips[idx : idx + d_n] += drip * 0.24
    drips = add_reverb(drips, wet=0.65, tail_s=0.0)[:n_tot]

    raw = wind + drone + drips
    # Seamless equal-power overlap-add loop crossfade!
    n_loop = int(SR * loop_s)
    n_xf = int(SR * xfade_s)
    out = raw[:n_loop].copy()
    u = np.linspace(0.0, 1.0, n_xf)
    w_in = np.sin(u * math.pi * 0.5)
    w_out = np.cos(u * math.pi * 0.5)
    out[:n_xf] = out[:n_xf] * w_in + raw[n_loop : n_loop + n_xf] * w_out
    return soft_clip(out, drive=1.05, peak=0.58)


def _loop_crossfade(raw: np.ndarray, loop_s: float, xfade_s: float, peak: float = 0.50) -> np.ndarray:
    n_loop = int(SR * loop_s)
    n_xf = int(SR * xfade_s)
    out = raw[:n_loop].copy()
    u = np.linspace(0.0, 1.0, n_xf)
    out[:n_xf] = out[:n_xf] * np.sin(u * math.pi * 0.5) + raw[n_loop : n_loop + n_xf] * np.cos(u * math.pi * 0.5)
    return soft_clip(out, drive=1.05, peak=peak)


def gen_ambience_overworld() -> np.ndarray:
    """14-second crisp open-air Pale Shelf plateau breeze & dry rustling steppe grass (zero cave drips!)."""
    loop_s, xfade_s = 14.0, 2.5
    n_tot = int(SR * (loop_s + xfade_s))
    t = np.arange(n_tot) / SR

    # 1. Open airy highland breeze (mid-band sweeping gusts, clean & bright)
    gust_lfo = 0.52 + 0.34 * np.sin(math.tau * t / 7.0) + 0.14 * np.cos(math.tau * t / 3.5)
    breeze_mid = fft_filter(pink_noise(n_tot, 701), lo=220.0, hi=1450.0, order=2.0) * gust_lfo * 0.55
    breeze_air = fft_filter(pink_noise(n_tot, 702), lo=1200.0, hi=4200.0, order=2.0) * (gust_lfo ** 1.6) * 0.24

    # 2. Gentle dry steppe grass & cypress foliage rustle bursts
    g = rng(703)
    rustle = np.zeros(n_tot)
    for r_time in [1.1, 3.6, 6.4, 9.2, 12.1, 14.6]:
        dur_r = g.uniform(0.9, 1.8)
        rn = int(dur_r * SR)
        idx = int(r_time * SR)
        if idx + rn < n_tot:
            rt = np.arange(rn) / SR
            env = np.sin(np.pi * np.clip(rt / dur_r, 0.0, 1.0)) ** 1.5
            r_sig = fft_filter(pink_noise(rn, int(g.integers(1, 9999))), lo=2000.0, hi=6800.0, order=2.2) * env
            rustle[idx : idx + rn] += r_sig * 0.22

    # 3. Very faint distant canyon wind-whistle (high airy overtone, subtle outdoor depth)
    whistle = (
        0.025 * np.sin(math.tau * 520.0 * t + 1.8 * np.sin(math.tau * t / 7.0))
        * np.clip(np.sin(math.tau * t / 14.0 - 0.8), 0.0, 1.0) ** 2.0
    )

    return _loop_crossfade(breeze_mid + breeze_air + rustle + whistle, loop_s, xfade_s, peak=0.46)


def gen_ambience_town() -> np.ndarray:
    """14-second peaceful Chalkhead Settlement ambience: gentle warm breeze, hearth/forge crackle & soft village stillness."""
    loop_s, xfade_s = 14.0, 2.5
    n_tot = int(SR * (loop_s + xfade_s))
    t = np.arange(n_tot) / SR

    # 1. Mild sheltered courtyard breeze
    breeze = fft_filter(pink_noise(n_tot, 801), lo=180.0, hi=1100.0, order=2.0) * (0.55 + 0.25 * np.sin(math.tau * t / 7.0)) * 0.34

    # 2. Warm crackling hearth & forge embers
    g = rng(802)
    fire_bed = fft_filter(pink_noise(n_tot, 803), lo=90.0, hi=520.0, order=2.0) * 0.24
    crackles = np.zeros(n_tot)
    for _ in range(42):
        idx = int(g.uniform(0.1, loop_s + xfade_s - 0.1) * SR)
        cn = int(g.uniform(0.008, 0.024) * SR)
        if idx + cn < n_tot:
            ct = np.arange(cn) / SR
            pop = g.standard_normal(cn) * np.exp(-ct * g.uniform(140.0, 320.0))
            pop = fft_filter(pop, lo=1600.0, hi=7200.0, order=2.0)
            crackles[idx : idx + cn] += pop * g.uniform(0.12, 0.32)

    # 3. Occasional distant soft wooden wind-chime / town stillness harmonic (warm major-pentatonic)
    chimes = np.zeros(n_tot)
    for c_time, f0 in [(2.4, 587.33), (6.9, 659.25), (11.2, 880.00)]:
        idx = int(c_time * SR)
        ch = modal_ping(1.4, [(f0, 0.055, 2.4), (f0 * 2.01, 0.025, 3.6)], phase_seed=int(f0))
        end = min(n_tot, idx + len(ch))
        chimes[idx:end] += ch[: end - idx]

    return _loop_crossfade(breeze + fire_bed + crackles + chimes, loop_s, xfade_s, peak=0.42)


def gen_ambience_stratum2() -> np.ndarray:
    """14-second Stratum II (Copper Root) ambience: hollow oxidized-bronze pipe hum, hydraulic sluice rush & emerald resonance."""
    loop_s, xfade_s = 14.0, 2.5
    n_tot = int(SR * (loop_s + xfade_s))
    t = np.arange(n_tot) / SR

    # 1. Resonant hollow copper-aqueduct pipe air & rushing distant sluice water
    sluice = fft_filter(pink_noise(n_tot, 911), lo=110.0, hi=920.0, order=2.2)
    sluice *= (0.64 + 0.36 * np.sin(math.tau * t / 7.0) * np.cos(math.tau * t / 4.66)) * 0.56

    # 2. Deep metallic copper-tube harmonic drone (E2 + B2 + F#3)
    drone = (
        0.15 * np.sin(math.tau * 82.41 * t + 0.25 * np.sin(math.tau * t / 7.0))
        + 0.10 * np.sin(math.tau * 123.47 * t + 0.4)
        + 0.05 * np.sin(math.tau * 185.00 * t) * (0.55 + 0.45 * np.cos(math.tau * t / 3.5))
    )

    # 3. Occasional distant metallic pipe knocks / valve creaks & water splashes
    g = rng(915)
    clangs = np.zeros(n_tot)
    for c_time in [2.1, 6.3, 10.4, 13.8]:
        idx = int(c_time * SR)
        f0 = g.uniform(210.0, 340.0)
        ch = modal_ping(0.65, [(f0, 0.14, 4.8), (f0 * 2.38, 0.08, 7.2), (f0 * 3.9, 0.04, 11.0)], phase_seed=int(f0))
        end = min(n_tot, idx + len(ch))
        clangs[idx:end] += ch[: end - idx]
    clangs = add_reverb(clangs, wet=0.58, tail_s=0.0)[:n_tot]

    return _loop_crossfade(sluice + drone + clangs, loop_s, xfade_s, peak=0.54)


def gen_crucible_transmute() -> np.ndarray:
    """Deep anvil strike blooming into an ascending crystalline fusion chord."""
    dur = 0.95
    n = int(SR * dur)
    t = np.arange(n) / SR
    anvil = modal_ping(dur, [(520.0, 0.45, 7.5), (1048.0, 0.32, 9.0), (1860.0, 0.22, 12.0)], phase_seed=921)
    chord = modal_ping(dur, [
        (293.66, 0.30, 2.6),
        (440.00, 0.28, 2.8),
        (587.33, 0.24, 3.0),
        (880.00, 0.20, 3.6),
        (1174.66, 0.14, 4.4),
    ], phase_seed=922) * (1.0 - np.exp(-t * 14.0))
    sparkle = swept_noise(dur, 900.0, 3800.0, 0.38, seed=923) * np.exp(-t * 3.8) * 0.24
    return fade_edges(soft_clip(add_reverb(anvil * 0.75 + chord + sparkle, wet=0.22, tail_s=0.35), drive=1.22, peak=0.88))


def gen_colossus_slam() -> np.ndarray:
    """Gargantuan sub-bass obsidian magma-golem shockwave."""
    dur = 0.92
    n = int(SR * dur)
    t = np.arange(n) / SR
    sub = pitch_drop_thump(dur, 88.0, 24.0, 3.8) * 1.55
    crackle = fft_filter(pink_noise(n, 931), lo=120.0, hi=2600.0) * np.exp(-t * 12.0) * 1.05
    rumble = fft_filter(pink_noise(n, 932), lo=28.0, hi=180.0) * np.exp(-t * 2.8) * 1.10
    return fade_edges(soft_clip(sub + crackle + rumble, drive=1.85, peak=0.96))


def gen_acolyte_chant() -> np.ndarray:
    """Hollow ancient chalk-organ liturgical resonance cast."""
    dur = 0.56
    n = int(SR * dur)
    t = np.arange(n) / SR
    tone = modal_ping(dur, [(220.0, 0.36, 4.2), (329.63, 0.28, 4.6), (493.88, 0.20, 5.4), (659.25, 0.14, 6.2)], phase_seed=941)
    env = (1.0 - np.exp(-t * 16.0)) * np.exp(-t * 2.6)
    breath = swept_noise(dur, 380.0, 1400.0, 0.35, seed=942) * env * 0.38
    return fade_edges(soft_clip(tone * env + breath, drive=1.2, peak=0.82))


def gen_arbalest_snap() -> np.ndarray:
    """Crisp taut sinew crossbow twang & piercing bone-bolt zip."""
    dur = 0.24
    n = int(SR * dur)
    t = np.arange(n) / SR
    twang = pitch_drop_thump(dur, 420.0, 145.0, 22.0) * 0.78
    snap = fft_filter(pink_noise(n, 951), lo=1600.0, hi=6800.0) * np.exp(-t * 36.0) * 0.90
    zip_s = swept_noise(dur, 3200.0, 640.0, 0.36, seed=952) * np.exp(-t * 16.0) * 0.65
    return fade_edges(soft_clip(twang + snap + zip_s, drive=1.45, peak=0.86))


# --- 4. Act I Monster SFX & Dungeon Biome Ambience (overnight polish pass) ---

def gen_skitterer_scurry() -> np.ndarray:
    """Crisp chitinous click-burst: rapid leg-taps skittering over limestone."""
    dur = 0.26
    n = int(SR * dur)
    g = rng(1001)
    taps = np.zeros(n)
    for tap_s in np.linspace(0.01, 0.20, 9):
        idx = int((tap_s + g.uniform(-0.004, 0.004)) * SR)
        tn = int(0.012 * SR)
        if 0 <= idx < n - tn:
            tt = np.arange(tn) / SR
            f = g.uniform(2400.0, 4200.0)
            tap = np.sin(math.tau * f * tt) * np.exp(-tt * 380.0)
            tap += g.standard_normal(tn) * np.exp(-tt * 520.0) * 0.6
            taps[idx:idx + tn] += tap * g.uniform(0.5, 1.0)
    taps = fft_filter(taps, lo=1400.0, hi=7200.0, order=2.0)
    body = modal_ping(dur, [(820.0, 0.10, 40.0)], phase_seed=1002)
    return fade_edges(soft_clip(taps * 1.25 + body * 0.4, drive=1.35, peak=0.74))


def gen_skitterer_burst() -> np.ndarray:
    """Gritty chalk-dust pop with a scatter of chitin shards when a Skitterer dies."""
    dur = 0.42
    n = int(SR * dur)
    t = np.arange(n) / SR
    pop = pitch_drop_thump(dur, 210.0, 70.0, 26.0) * 0.7
    dust = fft_filter(pink_noise(n, 1011), lo=700.0, hi=5200.0) * np.exp(-t * 13.0) * 0.8
    g = rng(1012)
    clatter = np.zeros(n)
    for _ in range(9):
        idx = int(g.uniform(0.01, 0.24) * SR)
        piece = modal_ping(0.05, [(g.uniform(1500.0, 3600.0), 0.3, 60.0)], int(g.integers(1, 999)))
        end = min(n, idx + len(piece))
        clatter[idx:end] += piece[:end - idx] * g.uniform(0.3, 0.7)
    return fade_edges(soft_clip(pop + dust + clatter * 0.6, drive=1.45, peak=0.82))


def gen_wraith_drain() -> np.ndarray:
    """Eerie watery harmonic siphon sweep as a Cistern Wraith drinks Energy."""
    dur = 0.62
    n = int(SR * dur)
    t = np.arange(n) / SR
    f = 620.0 * (140.0 / 620.0) ** (t / dur)
    vib = 1.0 + 0.06 * np.sin(math.tau * 9.0 * t)
    ph = np.cumsum(math.tau * f * vib / SR)
    tone = np.sin(ph) * 0.5 + 0.25 * np.sin(2.01 * ph)
    env = np.sin(np.pi * np.clip(t / dur, 0.0, 1.0)) ** 1.2
    burble = swept_noise(dur, 1800.0, 300.0, 0.35, seed=1021) * env * 0.5
    return fade_edges(soft_clip(tone * env + burble, drive=1.2, peak=0.78))


def gen_cantor_chime() -> np.ndarray:
    """Resonant liturgical bell blooming into a soft lavender chord on Choir Ward."""
    dur = 0.95
    n = int(SR * dur)
    t = np.arange(n) / SR
    bell = modal_ping(dur, [
        (392.00, 0.34, 3.4),
        (587.33, 0.24, 4.2),
        (784.00, 0.16, 5.6),
        (1568.0, 0.08, 8.0),
    ], phase_seed=1031) * (1.0 - np.exp(-t * 90.0))
    chord = modal_ping(dur, [
        (293.66, 0.18, 2.2),
        (440.00, 0.14, 2.6),
        (587.33, 0.10, 3.0),
    ], phase_seed=1032) * (1.0 - np.exp(-t * 12.0))
    return fade_edges(soft_clip(add_reverb(bell * 0.8 + chord * 0.6, wet=0.30, tail_s=0.4), drive=1.15, peak=0.84))


def gen_hound_lunge() -> np.ndarray:
    """Low metallic bronze growl swelling into a furnace hiss on the Kiln Hound lunge."""
    dur = 0.55
    n = int(SR * dur)
    t = np.arange(n) / SR
    f0 = 96.0 * (1.0 + 0.25 * (t / dur))
    ph = np.cumsum(math.tau * f0 / SR)
    growl = np.sin(ph) + 0.55 * np.sin(1.5 * ph + 0.4) + 0.30 * np.sin(2.98 * ph)
    growl *= 0.75 + 0.25 * np.sin(math.tau * 23.0 * t)
    hiss = swept_noise(dur, 900.0, 3600.0, 0.4, seed=1041) * (t / dur) ** 1.3 * 0.5
    env = np.sin(np.pi * np.clip(t / dur, 0.0, 1.0)) ** 0.8
    return fade_edges(soft_clip(growl * env * 0.6 + hiss * env, drive=1.4, peak=0.84))


def gen_ambience_sluice() -> np.ndarray:
    """14-second Sluice biome bed: cavernous dripping water & distant aqueduct rush."""
    loop_s, xfade_s = 14.0, 2.5
    n_tot = int(SR * (loop_s + xfade_s))
    t = np.arange(n_tot) / SR

    rush = fft_filter(pink_noise(n_tot, 1101), lo=140.0, hi=1500.0, order=2.2)
    rush *= (0.6 + 0.4 * np.sin(math.tau * t / 6.3 + 0.8)) * 0.5

    hum = (
        0.10 * np.sin(math.tau * 58.27 * t + 0.4 * np.sin(math.tau * t / 7.0))
        + 0.06 * np.sin(math.tau * 87.31 * t)
    )

    g = rng(1105)
    drips = np.zeros(n_tot)
    for d_time in [1.2, 3.4, 5.6, 7.9, 9.8, 12.3, 14.8]:
        idx = int(d_time * SR)
        d_n = int(0.16 * SR)
        dt = np.arange(d_n) / SR
        f0 = g.uniform(500.0, 1100.0)
        f = f0 * (1.0 + 0.7 * (dt / 0.16))
        drip = np.sin(np.cumsum(math.tau * f / SR)) * np.exp(-dt * 24.0) * (1.0 - np.exp(-dt * 400.0))
        if idx + d_n < n_tot:
            drips[idx:idx + d_n] += drip * 0.26
    drips = add_reverb(drips, wet=0.7, tail_s=0.0)[:n_tot]

    return _loop_crossfade(rush + hum + drips, loop_s, xfade_s, peak=0.52)


def gen_ambience_ossuary() -> np.ndarray:
    """14-second Ossuary biome bed: hollow cathedral stone air & distant harmonic hum."""
    loop_s, xfade_s = 14.0, 2.5
    n_tot = int(SR * (loop_s + xfade_s))
    t = np.arange(n_tot) / SR

    air = fft_filter(pink_noise(n_tot, 1111), lo=40.0, hi=320.0, order=2.4) * 0.55
    air *= 0.7 + 0.3 * np.sin(math.tau * t / 9.0)

    chord = (
        0.09 * np.sin(math.tau * 73.42 * t + 0.2 * np.sin(math.tau * t / 7.0))
        + 0.07 * np.sin(math.tau * 110.00 * t + 0.9)
        + 0.055 * np.sin(math.tau * 146.83 * t + 2.1)
        + 0.04 * np.sin(math.tau * 220.00 * t + 0.5) * (0.5 + 0.5 * np.sin(math.tau * t / 7.0))
    )

    g = rng(1115)
    bells = np.zeros(n_tot)
    for b_time, f0 in [(2.8, 880.00), (8.6, 659.25), (12.9, 987.77)]:
        idx = int(b_time * SR)
        bl = modal_ping(1.8, [(f0, 0.04, 2.0), (f0 * 2.0, 0.018, 3.2)], phase_seed=int(f0))
        end = min(n_tot, idx + len(bl))
        bells[idx:end] += bl[:end - idx]
    bells = add_reverb(bells, wet=0.6, tail_s=0.0)[:n_tot]

    return _loop_crossfade(air + chord + bells, loop_s, xfade_s, peak=0.46)


def gen_ambience_kiln() -> np.ndarray:
    """14-second Kiln biome bed: warm underground stone rumble & soft furnace ember crackle."""
    loop_s, xfade_s = 14.0, 2.5
    n_tot = int(SR * (loop_s + xfade_s))
    t = np.arange(n_tot) / SR

    rumble = fft_filter(pink_noise(n_tot, 1121), lo=26.0, hi=170.0, order=2.5)
    rumble *= (0.65 + 0.35 * np.sin(math.tau * t / 8.2)) * 0.85
    warmth = fft_filter(pink_noise(n_tot, 1122), lo=90.0, hi=480.0, order=2.0) * 0.22

    g = rng(1123)
    crackles = np.zeros(n_tot)
    for _ in range(56):
        idx = int(g.uniform(0.1, loop_s + xfade_s - 0.1) * SR)
        cn = int(g.uniform(0.006, 0.02) * SR)
        if idx + cn < n_tot:
            ct = np.arange(cn) / SR
            pop = g.standard_normal(cn) * np.exp(-ct * g.uniform(160.0, 380.0))
            pop = fft_filter(pop, lo=1200.0, hi=6400.0, order=2.0)
            crackles[idx:idx + cn] += pop * g.uniform(0.10, 0.26)

    return _loop_crossfade(rumble + warmth + crackles, loop_s, xfade_s, peak=0.50)


def main() -> None:
    clips = {
        "swing_heavy.wav": gen_swing_heavy(),
        "hit_stone_1.wav": gen_hit_stone(201, 1.00),
        "hit_stone_2.wav": gen_hit_stone(204, 1.11),
        "hit_crit.wav": gen_hit_crit(),
        "seismic_slam.wav": gen_seismic_slam(),
        "skill_guard.wav": gen_skill_guard(),
        "skill_cast_crystal.wav": gen_skill_cast_crystal(),
        "skill_dash.wav": gen_skill_dash(),
        "player_hurt.wav": gen_player_hurt(),
        "player_footstep_1.wav": gen_footstep(350, 0.96),
        "player_footstep_2.wav": gen_footstep(355, 1.06),
        "husk_swipe.wav": gen_husk_swipe(),
        "husk_creak.wav": gen_husk_creak(),
        "stalker_lunge.wav": gen_stalker_lunge(),
        "spitter_charge.wav": gen_spitter_charge(),
        "spitter_fire.wav": gen_spitter_fire(),
        "enemy_death.wav": gen_enemy_death(),
        "flask_drink.wav": gen_flask_drink(),
        "loot_drop.wav": gen_loot_drop(),
        "tablet_pickup.wav": gen_tablet_pickup(),
        "level_up.wav": gen_level_up(),
        "ambience_stratum1.wav": gen_ambience_stratum1(),
        "ambience_stratum2.wav": gen_ambience_stratum2(),
        "ambience_overworld.wav": gen_ambience_overworld(),
        "ambience_town.wav": gen_ambience_town(),
        "crucible_transmute.wav": gen_crucible_transmute(),
        "colossus_slam.wav": gen_colossus_slam(),
        "acolyte_chant.wav": gen_acolyte_chant(),
        "arbalest_snap.wav": gen_arbalest_snap(),
        "skitterer_scurry.wav": gen_skitterer_scurry(),
        "skitterer_burst.wav": gen_skitterer_burst(),
        "wraith_drain.wav": gen_wraith_drain(),
        "cantor_chime.wav": gen_cantor_chime(),
        "hound_lunge.wav": gen_hound_lunge(),
        "ambience_sluice.wav": gen_ambience_sluice(),
        "ambience_ossuary.wav": gen_ambience_ossuary(),
        "ambience_kiln.wav": gen_ambience_kiln(),
    }
    total_bytes = 0
    for fname, audio in clips.items():
        save_wav(fname, audio)
        sz = os.path.getsize(os.path.join(OUT_DIR, fname))
        total_bytes += sz
        print(f"  {fname:24s} {len(audio)/SR:5.2f}s  ({sz/1024:6.1f} KB)")
    print(f"Generated {len(clips)} Stratum I audio files ({total_bytes / (1024*1024):.2f} MB) -> {OUT_DIR}")


if __name__ == "__main__":
    main()
