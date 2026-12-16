"""Procedural sound effects, version 2 (game-ready, punchy).

Writes 44.1 kHz mono 16-bit WAVs into assets/sfx/, keeping the original names:
  swing, parry, hit, deathblow, jump, telegraph, ally_death
plus new ones for later use:
  footstep, land, sheathe, ui_select, ui_move

The first run backs up the original sfx to assets/sfx/_old/ (with a .gdignore so
Godot does not import them).

Run from the project root:  python tools/make_sfx_v2.py
"""
from __future__ import annotations

import shutil
import wave
from pathlib import Path

import numpy as np

SR = 44100
ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "sfx"
OLD = OUT / "_old"
RNG = np.random.default_rng(7)
PEAK_DB = -1.5


# --- helpers -------------------------------------------------------------------

def t_axis(dur: float) -> np.ndarray:
    return np.arange(int(dur * SR)) / SR


def noise(dur: float) -> np.ndarray:
    return RNG.standard_normal(int(dur * SR))


def onepole_lp(x: np.ndarray, cutoff) -> np.ndarray:
    """One-pole low-pass; cutoff may be a scalar or a per-sample array (Hz)."""
    c = np.broadcast_to(np.asarray(cutoff, dtype=float), x.shape)
    a = 1.0 - np.exp(-2.0 * np.pi * np.clip(c, 5.0, SR * 0.45) / SR)
    y = np.empty_like(x)
    s = 0.0
    for i in range(len(x)):
        s += a[i] * (x[i] - s)
        y[i] = s
    return y


def svf_bp(x: np.ndarray, freq, q: float = 2.0) -> np.ndarray:
    """Chamberlin state-variable band-pass, freq may sweep (array in Hz)."""
    f = np.broadcast_to(np.asarray(freq, dtype=float), x.shape)
    fc = 2.0 * np.sin(np.pi * np.clip(f, 20.0, SR * 0.2) / SR)
    damp = 1.0 / q
    lo = bp = 0.0
    y = np.empty_like(x)
    for i in range(len(x)):
        hi = x[i] - lo - damp * bp
        bp += fc[i] * hi
        lo += fc[i] * bp
        y[i] = bp
    return y


def hp(x: np.ndarray, cutoff: float) -> np.ndarray:
    return x - onepole_lp(x, cutoff)


def env_ad(n: int, attack: float, decay: float, curve: float = 4.0) -> np.ndarray:
    t = np.arange(n) / SR
    a = np.clip(t / max(attack, 1e-4), 0.0, 1.0)
    d = np.exp(-np.maximum(t - attack, 0.0) * curve / max(decay, 1e-4))
    return a * d


def fade_edges(x: np.ndarray, fin: float = 0.002, fout: float = 0.02) -> np.ndarray:
    x = x.copy()
    ni, no = max(1, int(fin * SR)), max(1, int(fout * SR))
    x[:ni] *= np.linspace(0.0, 1.0, ni)
    x[-no:] *= np.cos(np.linspace(0.0, np.pi / 2, no)) ** 2
    return x


def bell(t: np.ndarray, f0: float, partials, decay: float) -> np.ndarray:
    """Inharmonic metal ring: list of (ratio, amp, decay_mult)."""
    out = np.zeros_like(t)
    for ratio, amp, dm in partials:
        ph = RNG.uniform(0, 2 * np.pi)
        out += amp * np.sin(2 * np.pi * f0 * ratio * t + ph) * np.exp(-t / (decay * dm))
    return out


def soft_clip(x: np.ndarray, drive: float = 1.5) -> np.ndarray:
    return np.tanh(x * drive) / np.tanh(drive)


def place(dst: np.ndarray, src: np.ndarray, at: float, gain: float = 1.0) -> None:
    i = int(at * SR)
    n = min(len(src), len(dst) - i)
    if n > 0:
        dst[i:i + n] += gain * src[:n]


def small_room(x: np.ndarray, mix: float = 0.18, size: float = 1.0) -> np.ndarray:
    """Short feedback-comb reverb for a bit of air."""
    out = x.copy()
    for d_ms, g in ((23.1, 0.55), (29.7, 0.5), (37.3, 0.45), (41.9, 0.4)):
        d = int(d_ms * size * SR / 1000)
        y = np.zeros(len(x) + 0)
        buf = x.copy()
        for k in range(1, 12):
            off = d * k
            if off >= len(x):
                break
            y[off:] += buf[: len(x) - off] * (g ** k)
        out += mix * 0.25 * onepole_lp(y, 5000.0)
    return out


def finish(x: np.ndarray, peak_db: float = PEAK_DB) -> np.ndarray:
    x = x - np.mean(x)
    x = fade_edges(x)
    pk = np.max(np.abs(x)) + 1e-12
    return x * (10 ** (peak_db / 20) / pk)


def write(name: str, x: np.ndarray, peak_db: float = PEAK_DB) -> None:
    x = finish(x, peak_db)
    data = (np.clip(x, -1, 1) * 32767).astype("<i2")
    with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())
    pk = 20 * np.log10(np.max(np.abs(x)) + 1e-12)
    rms = 20 * np.log10(np.sqrt(np.mean(x ** 2)) + 1e-12)
    print(f"{name:12s} {len(x) / SR:5.2f}s  peak {pk:6.2f} dBFS  rms {rms:6.2f} dBFS")


# --- sounds --------------------------------------------------------------------

def whoosh(dur: float, f_lo: float, f_hi: float, peak_at: float = 0.45, q: float = 3.0) -> np.ndarray:
    n = int(dur * SR)
    t = np.arange(n) / SR
    u = t / dur
    # sweep up then down, amplitude bell-shaped and skewed toward a sharp cut
    shape = np.where(u < peak_at, (u / peak_at) ** 2.2, np.exp(-(u - peak_at) * 9.0))
    freq = f_lo + (f_hi - f_lo) * np.where(u < peak_at, u / peak_at, np.exp(-(u - peak_at) * 5.0))
    src = noise(dur)
    a = svf_bp(src, freq, q)
    b = svf_bp(src, freq * 1.9, q * 1.5) * 0.5
    return (a + b) * shape


def make_swing() -> np.ndarray:
    dur = 0.24
    w = whoosh(dur, 500.0, 4200.0, peak_at=0.38, q=4.0)
    # thin edge "zing" riding the sweep
    t = t_axis(dur)
    edge = hp(noise(dur), 5000.0) * env_ad(len(t), 0.06, 0.08, 5.0) * 0.25
    return w + edge


def make_parry() -> np.ndarray:
    dur = 0.65
    t = t_axis(dur)
    n = len(t)
    click = hp(noise(0.006), 2000.0) * np.hanning(int(0.006 * SR))
    hitn = svf_bp(noise(dur), 3500.0, 1.2) * env_ad(n, 0.0005, 0.03, 5.0)
    ring = bell(t, 1870.0, [(1.0, 1.0, 1.0), (1.47, 0.7, 0.7), (2.09, 0.55, 0.55),
                            (2.76, 0.4, 0.4), (3.91, 0.25, 0.3), (5.4, 0.18, 0.2)], 0.22)
    ring *= env_ad(n, 0.001, 1.0, 0.0001)  # no extra decay, just attack
    low = np.sin(2 * np.pi * 420 * t) * np.exp(-t / 0.05) * 0.4
    x = 0.9 * hitn + 0.55 * ring + low
    place(x, click, 0.0, 1.2)
    x = soft_clip(x, 1.4)
    return small_room(x, 0.25)


def make_hit() -> np.ndarray:
    dur = 0.26
    t = t_axis(dur)
    n = len(t)
    # flesh/cloth cut: band noise burst + low thump with pitch drop
    cut = svf_bp(noise(dur), np.linspace(2600, 900, n), 1.1) * env_ad(n, 0.001, 0.07, 5.0)
    f = 140 * np.exp(-t * 18) + 55
    thump = np.sin(2 * np.pi * np.cumsum(f) / SR) * env_ad(n, 0.002, 0.14, 4.5)
    crack = hp(noise(dur), 3000.0) * env_ad(n, 0.0003, 0.012, 5.0)
    slice_ = whoosh(0.06, 2000, 6000, peak_at=0.8, q=3.0)
    x = 1.0 * cut + 1.1 * thump + 0.5 * crack
    place(x, slice_, 0.0, 0.35)
    return soft_clip(x, 2.0)


def make_deathblow() -> np.ndarray:
    dur = 1.15
    x = np.zeros(int(dur * SR))
    # 1) long heavy whoosh
    place(x, whoosh(0.22, 300.0, 3800.0, peak_at=0.85, q=3.0), 0.0, 1.0)
    # 2) impact at 0.2 s
    ti = 0.2
    tt = t_axis(dur - ti)
    n = len(tt)
    f = 110 * np.exp(-tt * 12) + 38
    boom = np.sin(2 * np.pi * np.cumsum(f) / SR) * env_ad(n, 0.003, 0.65, 4.0)
    sub = np.sin(2 * np.pi * 42 * tt) * env_ad(n, 0.01, 0.9, 4.0) * 0.6
    smack = svf_bp(noise(dur - ti), np.linspace(3000, 600, n), 0.9) * env_ad(n, 0.0005, 0.12, 5.0)
    crack = hp(noise(dur - ti), 2500.0) * env_ad(n, 0.0003, 0.02, 5.0)
    ring = bell(tt, 1320.0, [(1.0, 1.0, 1.0), (1.51, 0.6, 0.7), (2.13, 0.5, 0.5),
                             (2.98, 0.35, 0.35), (4.07, 0.2, 0.25)], 0.45)
    ring *= env_ad(n, 0.002, 1.0, 0.0001)
    imp = 1.3 * boom + 0.9 * sub + 1.0 * smack + 0.6 * crack + 0.32 * ring
    place(x, soft_clip(imp, 1.8), ti, 1.0)
    # 3) low rumble tail
    rum = onepole_lp(noise(dur - ti), 180.0) * env_ad(n, 0.05, 0.8, 3.0) * 2.5
    place(x, rum, ti, 1.0)
    return small_room(x, 0.35, 1.6)


def make_telegraph() -> np.ndarray:
    dur = 0.34
    t = t_axis(dur)
    n = len(t)
    # quick "shing": rising bright noise into a short high ring
    rise = svf_bp(noise(dur), np.linspace(3000, 9000, n), 5.0)
    rise *= np.where(t < 0.06, (t / 0.06) ** 2, np.exp(-(t - 0.06) * 30))
    ring = bell(t, 2640.0, [(1.0, 1.0, 1.0), (1.5, 0.5, 0.6), (2.4, 0.35, 0.4), (3.3, 0.2, 0.3)], 0.12)
    ring *= np.clip((t - 0.05) / 0.005, 0, 1)
    return small_room(0.8 * rise + 0.45 * ring, 0.3)


def make_jump() -> np.ndarray:
    dur = 0.16
    t = t_axis(dur)
    n = len(t)
    cloth = svf_bp(noise(dur), np.linspace(900, 2200, n), 0.8) * env_ad(n, 0.015, 0.1, 4.0)
    push = onepole_lp(noise(dur), 300.0) * env_ad(n, 0.002, 0.04, 5.0) * 3.0
    return cloth + push


def make_footstep() -> np.ndarray:
    dur = 0.14
    t = t_axis(dur)
    n = len(t)
    thud = np.sin(2 * np.pi * np.cumsum(90 * np.exp(-t * 20) + 60) / SR) * env_ad(n, 0.001, 0.05, 5.0)
    grit = svf_bp(noise(dur), 1800.0, 0.9) * env_ad(n, 0.001, 0.03, 5.0) * 0.6
    gravel = hp(noise(dur), 3500.0) * env_ad(n, 0.004, 0.05, 5.0) * 0.2
    return thud + grit + gravel


def make_land() -> np.ndarray:
    dur = 0.28
    t = t_axis(dur)
    n = len(t)
    thud = np.sin(2 * np.pi * np.cumsum(120 * np.exp(-t * 16) + 50) / SR) * env_ad(n, 0.001, 0.12, 4.5)
    dust = svf_bp(noise(dur), np.linspace(1500, 600, n), 0.7) * env_ad(n, 0.002, 0.15, 4.0) * 0.6
    cloth = svf_bp(noise(dur), 2500, 1.0) * env_ad(n, 0.01, 0.06, 4.0) * 0.3
    return soft_clip(thud + dust + cloth, 1.5)


def make_sheathe() -> np.ndarray:
    dur = 0.6
    x = np.zeros(int(dur * SR))
    # blade sliding into the saya: filtered noise with gentle sweep down
    sl = 0.42
    ts = t_axis(sl)
    slide = svf_bp(noise(sl), np.linspace(5500, 2500, len(ts)), 6.0)
    slide *= np.sin(np.pi * np.clip(ts / sl, 0, 1)) ** 0.7
    slide += hp(noise(sl), 6000) * 0.15 * np.sin(np.pi * ts / sl)
    place(x, slide, 0.0, 0.7)
    # tsuba click at the end
    tc = t_axis(dur - sl)
    click = bell(tc, 3100.0, [(1.0, 1.0, 1.0), (1.73, 0.6, 0.6), (2.6, 0.4, 0.4)], 0.04)
    click += svf_bp(noise(dur - sl), 2000, 1.5) * env_ad(len(tc), 0.0005, 0.015, 5.0) * 1.5
    click += np.sin(2 * np.pi * 300 * tc) * np.exp(-tc / 0.02) * 0.5
    place(x, click, sl, 1.0)
    return small_room(x, 0.2)


def make_ui_select() -> np.ndarray:
    dur = 0.45
    t = t_axis(dur)
    # two soft koto-ish notes, D5 then A5 (in-scale)
    def pluck(f, d):
        tt = t_axis(d)
        s = np.zeros_like(tt)
        for k, a in ((1, 1.0), (2, 0.45), (3, 0.25), (4, 0.12)):
            s += a * np.sin(2 * np.pi * f * k * tt) * np.exp(-tt * (6 + 5 * k))
        return s * np.clip(tt / 0.002, 0, 1)
    x = np.zeros(len(t))
    place(x, pluck(587.33, 0.45), 0.0, 0.8)
    place(x, pluck(880.0, 0.4), 0.07, 1.0)
    return small_room(x, 0.3)


def make_ui_move() -> np.ndarray:
    dur = 0.12
    t = t_axis(dur)
    s = np.zeros_like(t)
    for k, a in ((1, 1.0), (2, 0.3), (3, 0.15)):
        s += a * np.sin(2 * np.pi * 1174.66 * k * t) * np.exp(-t * (30 + 10 * k))
    s *= np.clip(t / 0.002, 0, 1)
    tick = hp(noise(dur), 4000) * env_ad(len(t), 0.0003, 0.006, 5.0) * 0.3
    return s + tick


def make_ally_death() -> np.ndarray:
    dur = 0.7
    t = t_axis(dur)
    n = len(t)
    # low, falling minor tone with a soft breathy layer
    f = 146.83 * (1.0 - 0.06 * np.clip(t / dur, 0, 1))
    ph = 2 * np.pi * np.cumsum(f) / SR
    tone = np.sin(ph) + 0.35 * np.sin(2 * ph) + 0.15 * np.sin(3 * ph) + 0.5 * np.sin(ph * 1.2)  # m3 above
    vib = 1 + 0.003 * np.sin(2 * np.pi * 5 * t)
    tone *= vib
    env = np.clip(t / 0.05, 0, 1) * np.exp(-t * 4.5)
    breath = onepole_lp(svf_bp(noise(dur), 600, 1.0), 1500) * env * 0.4
    thud = np.sin(2 * np.pi * np.cumsum(80 * np.exp(-t * 10) + 40) / SR) * env_ad(n, 0.002, 0.2, 4.0)
    return small_room(tone * env + breath + 0.7 * thud, 0.4, 1.4)


SOUNDS = {
    "swing": make_swing,
    "parry": make_parry,
    "hit": make_hit,
    "deathblow": make_deathblow,
    "telegraph": make_telegraph,
    "jump": make_jump,
    "ally_death": make_ally_death,
    "footstep": make_footstep,
    "land": make_land,
    "sheathe": make_sheathe,
    "ui_select": make_ui_select,
    "ui_move": make_ui_move,
}


def backup_originals() -> None:
    OLD.mkdir(parents=True, exist_ok=True)
    (OLD / ".gdignore").write_text("", encoding="utf-8")
    for name in ("swing", "parry", "hit", "deathblow", "jump", "telegraph", "ally_death"):
        src = OUT / f"{name}.wav"
        dst = OLD / f"{name}.wav"
        if src.exists() and not dst.exists():
            shutil.copy2(src, dst)


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    backup_originals()
    for name, fn in SOUNDS.items():
        write(name, fn())


if __name__ == "__main__":
    main()
