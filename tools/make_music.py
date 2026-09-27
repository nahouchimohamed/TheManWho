"""Procedural, loopable music for The Man Who.

Pure numpy synthesis (no samples):
  koto / shamisen   Karplus-Strong strings with exact (fractional-delay) tuning
  shakuhachi        additive flute with pitch scoop, delayed vibrato, breath noise
  taiko             membrane modes with pitch drop (odaiko, chu-daiko, shime, ka)
  pad / drone       slow overlapping chorus swells, filtered wind
  furin             small wind bell
  reverb            stereo synthetic impulse response, FFT convolution

Every track is rendered into a circular buffer whose length is a whole number of
bars, so notes ringing past the end wrap onto the start and the reverb is a
circular convolution: the loop point is seamless.

Pitches use the Japanese "in" (miyako-bushi) scale on D: D Eb G A Bb.
The credits move to the brighter "yo" scale (D E G A B) to resolve.

Output: assets/music/<name>.ogg (Vorbis q5), loudness normalised to about
-14 LUFS (calm tracks a little lower), sample peaks below -1 dBFS.

Run from the project root:   python tools/make_music.py [track ...]
"""
from __future__ import annotations

import subprocess
import sys
import tempfile
import zlib
import wave
from pathlib import Path

import numpy as np

SR = 44100
ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "music"

IN_SCALE = [0, 1, 5, 7, 8]     # D Eb G A Bb
YO_SCALE = [0, 2, 5, 7, 9]     # D E G A B
D4 = 62


def midi_hz(m: float) -> float:
    return 440.0 * 2.0 ** ((m - 69) / 12.0)


def deg(i: int, scale=IN_SCALE, base: int = D4) -> int:
    """Scale degree -> midi note. 0 = D4, 5 = D5, -5 = D3."""
    return base + 12 * (i // 5) + scale[i % 5]


# --- generic DSP ---------------------------------------------------------------

def fft_filter(x: np.ndarray, resp) -> np.ndarray:
    """Zero-phase filtering with magnitude response resp(freqs_hz). Circular."""
    n = len(x)
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(n, 1.0 / SR)
    return np.fft.irfft(X * resp(f), n)


def lp_resp(fc: float, order: int = 2):
    return lambda f: 1.0 / np.sqrt(1.0 + (f / fc) ** (2 * order))


def hp_resp(fc: float, order: int = 2):
    return lambda f: 1.0 / np.sqrt(1.0 + (fc / np.maximum(f, 1e-3)) ** (2 * order))


def bp_resp(lo: float, hi: float, order: int = 2):
    a, b = hp_resp(lo, order), lp_resp(hi, order)
    return lambda f: a(f) * b(f)


def peak_resp(fc: float, gain_db: float, width_oct: float = 1.0):
    g = 10 ** (gain_db / 20) - 1.0
    return lambda f: 1.0 + g * np.exp(-0.5 * (np.log2(np.maximum(f, 1e-3) / fc) / (width_oct / 2)) ** 2)


def env_adsr(n: int, a: float, d: float, s: float, r: float) -> np.ndarray:
    """Linear-in-dB-ish ADSR over n samples, release at the end. Smooth edges."""
    t = np.arange(n) / SR
    dur = n / SR
    e = np.ones(n) * s
    att = t < a
    e[att] = np.sin(0.5 * np.pi * t[att] / max(a, 1e-4)) ** 2
    dec = (t >= a) & (t < a + d)
    e[dec] = s + (1 - s) * np.exp(-5 * (t[dec] - a) / max(d, 1e-4))
    rel_start = max(dur - r, 0.0)
    rel = t >= rel_start
    e[rel] *= np.cos(0.5 * np.pi * np.clip((t[rel] - rel_start) / max(r, 1e-4), 0, 1)) ** 2
    return e


def pan_gains(p: float):
    """p in [-1, 1] -> constant-power (L, R)."""
    a = (p + 1) * np.pi / 4
    return np.cos(a), np.sin(a)


# --- instruments ---------------------------------------------------------------

class Rng:
    def __init__(self, seed: int):
        self.g = np.random.default_rng(seed)


def karplus(freq: float, dur: float, t60: float, bright: float, pos: float, rng, excite_len=None) -> np.ndarray:
    """Karplus-Strong with a 3-tap loop filter giving an exact fractional period.

    Loop: y[n] = rho * (c0 y[n-N] + c1 y[n-N-1] + c2 y[n-N-2]), with the taps the
    convolution of a 2-point average and a linear-interpolation delay, so the
    loop delay is N + 0.5 + d = SR / freq exactly (at low frequencies).
    """
    P = SR / freq
    N = int(np.floor(P - 0.5))
    d = P - 0.5 - N
    c0, c1, c2 = 0.5 * (1 - d), 0.5, 0.5 * d
    rho = 0.001 ** (1.0 / (freq * t60))
    total = int(dur * SR)
    buf = np.zeros(total + 2 + N)
    exc = rng.standard_normal(N)
    # brightness: smooth the excitation (one-pole, vectorised via cumulative EMA)
    if bright < 1.0:
        a = bright
        y = np.empty_like(exc)
        s = 0.0
        for i in range(N):
            s += a * (exc[i] - s)
            y[i] = s
        exc = y
    # pluck position comb
    k = max(1, int(pos * N))
    exc = exc - np.roll(exc, k)
    exc -= exc.mean()
    exc /= np.max(np.abs(exc)) + 1e-9
    buf[2:2 + N] = exc
    end_all = len(buf)
    start = 2 + N
    while start < end_all:
        end = min(start + N, end_all)
        buf[start:end] = rho * (c0 * buf[start - N:end - N]
                                + c1 * buf[start - N - 1:end - N - 1]
                                + c2 * buf[start - N - 2:end - N - 2])
        start = end
    out = buf[2:2 + total]
    # remove DC drift and fade the very end
    out = out - np.mean(out)
    fo = min(int(0.05 * SR), total // 4)
    out[-fo:] *= np.cos(np.linspace(0, np.pi / 2, fo)) ** 2
    return out


_cache: dict = {}


def koto(m: float, vel: float, rng, dur: float = 3.5, t60: float = 3.0) -> np.ndarray:
    key = ("koto", round(m, 2), int(rng.integers(0, 3)), dur, t60)
    if key not in _cache:
        f = midi_hz(m)
        x = karplus(f, dur, t60 * min(1.0, (400.0 / f) ** 0.7), 0.55, 0.13, np.random.default_rng(zlib.crc32(repr(key).encode())))
        # body resonance and a tiny pick click
        x = fft_filter(x, lambda fr: peak_resp(260, 4.0, 1.5)(fr) * peak_resp(1200, 2.0, 1.0)(fr) * lp_resp(7000, 2)(fr))
        _cache[key] = x / (np.max(np.abs(x)) + 1e-9)
    x = _cache[key]
    # velocity also darkens soft notes a little
    return x * vel


def shamisen(m: float, vel: float, rng, dur: float = 0.9) -> np.ndarray:
    key = ("sham", round(m, 2), int(rng.integers(0, 3)), dur)
    if key not in _cache:
        f = midi_hz(m)
        r = np.random.default_rng(zlib.crc32(repr(key).encode()))
        x = karplus(f, dur, 0.9, 0.85, 0.08, r)
        # sawari buzz: soft asymmetric saturation adds the bright "zing"
        x = x / (np.max(np.abs(x)) + 1e-9)
        x = x + 0.25 * np.tanh(3.0 * x + 0.3) - 0.25 * np.tanh(0.3)
        # bachi hitting the skin: short thump + slap
        n = len(x)
        t = np.arange(n) / SR
        thump = np.sin(2 * np.pi * 190 * t) * np.exp(-t / 0.018)
        slap = fft_filter(r.standard_normal(n), bp_resp(800, 4000)) * np.exp(-t / 0.006)
        x = x + 0.55 * thump + 0.35 * slap / (np.max(np.abs(slap)) + 1e-9)
        x = fft_filter(x, lambda fr: peak_resp(2500, 3.0, 1.5)(fr) * hp_resp(90, 2)(fr) * lp_resp(9000, 2)(fr))
        x = x - x.mean()
        fo = int(0.03 * SR)
        x[-fo:] *= np.cos(np.linspace(0, np.pi / 2, fo)) ** 2
        _cache[key] = x / (np.max(np.abs(x)) + 1e-9)
    return _cache[key] * vel


def shakuhachi(m: float, dur: float, vel: float, rng, scoop: float = -70.0, vib: float = 14.0,
               fall: float = 0.0, breath: float = 0.22, attack: float = 0.12, muraiki: float = 0.0) -> np.ndarray:
    tail = 0.25
    n = int((dur + tail) * SR)
    t = np.arange(n) / SR
    f0 = midi_hz(m)
    cents = scoop * np.exp(-t / 0.07)
    vib_amt = vib * np.clip((t - 0.35) / 0.6, 0, 1)
    vrate = 5.0 + 0.4 * np.sin(2 * np.pi * 0.3 * t)
    cents = cents + vib_amt * np.sin(2 * np.pi * np.cumsum(vrate) / SR)
    if fall:
        fs = max(dur - 0.35, 0.0)
        cents = cents + fall * np.clip((t - fs) / 0.45, 0, 1) ** 2
    f = f0 * 2.0 ** (cents / 1200.0)
    ph = 2 * np.pi * np.cumsum(f) / SR
    env = env_adsr(n, attack, 0.3, 0.8, tail + 0.15)
    # slow swell typical of the instrument
    env *= 0.85 + 0.15 * np.sin(np.pi * np.clip(t / max(dur, 0.1), 0, 1))
    # breath jitter on amplitude (narrow-band noise around each partial)
    jit = fft_filter(rng.standard_normal(n), lp_resp(60, 2))
    jit /= np.std(jit) + 1e-9
    amp = env * (1 + 0.08 * jit)
    bright = 0.6 + 0.4 * env
    tone = (np.sin(ph) + 0.32 * bright * np.sin(2 * ph + 0.3) + 0.16 * bright ** 2 * np.sin(3 * ph + 1.1)
            + 0.07 * bright ** 3 * np.sin(4 * ph) + 0.03 * bright ** 3 * np.sin(5 * ph))
    x = tone * amp
    # breath noise
    br = fft_filter(rng.standard_normal(n), bp_resp(f0 * 1.5, 6000, 2))
    br /= np.std(br) + 1e-9
    x += breath * 0.25 * br * env ** 1.5
    chiff = fft_filter(rng.standard_normal(n), bp_resp(1500, 7000, 2))
    chiff /= np.std(chiff) + 1e-9
    x += (0.18 + muraiki) * chiff * np.exp(-t / (0.04 + 0.08 * muraiki)) * np.clip(t / 0.01, 0, 1)
    x = fft_filter(x, lp_resp(8000, 2))
    return x * vel / 1.6


def taiko(kind: str, vel: float, rng) -> np.ndarray:
    key = (kind, int(rng.integers(0, 4)))
    if key not in _cache:
        r = np.random.default_rng(zlib.crc32(repr(key).encode()))
        if kind == "odaiko":
            f0, dur, decay, nmode, noise_lp = 58.0, 1.6, 0.38, 0.9, 600
        elif kind == "chu":
            f0, dur, decay, nmode, noise_lp = 88.0, 1.0, 0.28, 0.7, 900
        elif kind == "shime":
            f0, dur, decay, nmode, noise_lp = 330.0, 0.35, 0.07, 0.5, 3000
        else:  # ka: rim / wooden click
            f0, dur, decay, nmode, noise_lp = 1250.0, 0.12, 0.018, 0.0, 6000
        n = int(dur * SR)
        t = np.arange(n) / SR
        x = np.zeros(n)
        if kind == "ka":
            for ratio, a, dm in ((1.0, 1.0, 1.0), (1.73, 0.6, 0.7), (2.71, 0.4, 0.5), (3.9, 0.2, 0.4)):
                x += a * np.sin(2 * np.pi * f0 * ratio * t + r.uniform(0, 6)) * np.exp(-t / (decay * dm))
            x += 0.5 * fft_filter(r.standard_normal(n), bp_resp(2000, 8000)) * np.exp(-t / 0.003)
        else:
            drop = 1.0 + 0.5 * np.exp(-t / 0.025)
            for ratio, a, dm in ((1.0, 1.0, 1.0), (1.59, 0.45 * nmode, 0.5), (2.14, 0.3 * nmode, 0.35),
                                 (2.65, 0.18 * nmode, 0.25), (3.16, 0.1 * nmode, 0.2)):
                fr = f0 * ratio * drop
                x += a * np.sin(2 * np.pi * np.cumsum(fr) / SR) * np.exp(-t / (decay * dm))
            skin = fft_filter(r.standard_normal(n), lp_resp(noise_lp, 2))
            skin /= np.max(np.abs(skin)) + 1e-9
            x += 0.6 * skin * np.exp(-t / (decay * 0.18))
            stick = fft_filter(r.standard_normal(n), bp_resp(1500, 6000))
            stick /= np.max(np.abs(stick)) + 1e-9
            x += 0.35 * stick * np.exp(-t / 0.004)
            x = np.tanh(1.6 * x / (np.max(np.abs(x)) + 1e-9))
            x = fft_filter(x, hp_resp(42.0, 2))
        x *= np.clip(t / 0.0008, 0, 1)
        fo = int(0.02 * SR)
        x[-fo:] *= np.cos(np.linspace(0, np.pi / 2, fo)) ** 2
        _cache[key] = x / (np.max(np.abs(x)) + 1e-9)
    return _cache[key] * vel


def pad(ms, dur: float, vel: float, rng, bright: float = 1.0, attack: float = 2.5, release: float = 3.0) -> np.ndarray:
    """Soft chorus pad over a list of midi notes."""
    n = int(dur * SR)
    t = np.arange(n) / SR
    x = np.zeros(n)
    for m in ms:
        f = midi_hz(m)
        for k in range(1, 7):
            a = (1.0 / k ** 1.6) * (bright if k > 2 else 1.0)
            if f * k > 5000:
                break
            for det in (-4.0, 0.0, 4.5):
                fk = f * k * 2 ** (det / 1200)
                x += a * np.sin(2 * np.pi * fk * t + rng.uniform(0, 2 * np.pi))
    x *= env_adsr(n, attack, 0.1, 1.0, release)
    x *= 1 + 0.12 * np.sin(2 * np.pi * 0.17 * t + rng.uniform(0, 6))
    x = fft_filter(x, lp_resp(1800 * (0.5 + bright), 2))
    return x * vel / (np.max(np.abs(x)) + 1e-9)


def furin(m: float, vel: float, rng) -> np.ndarray:
    dur = 3.0
    n = int(dur * SR)
    t = np.arange(n) / SR
    f = midi_hz(m)
    x = np.zeros(n)
    for ratio, a, dec in ((1.0, 1.0, 1.6), (2.76, 0.45, 0.8), (5.40, 0.25, 0.4), (8.93, 0.12, 0.2)):
        x += a * np.sin(2 * np.pi * f * ratio * t + rng.uniform(0, 6)) * np.exp(-t / dec)
    x *= np.clip(t / 0.001, 0, 1)
    x[-2000:] *= np.linspace(1, 0, 2000)
    return x * vel / 1.8


# --- track buffer --------------------------------------------------------------

class Track:
    def __init__(self, name: str, bpm: float, bars: int, beats_per_bar: int = 4, seed: int = 1):
        self.name = name
        self.bpm = bpm
        self.beat = 60.0 / bpm
        self.length = bars * beats_per_bar * self.beat
        self.n = int(round(self.length * SR))
        self.dry = np.zeros((2, self.n))
        self.send = np.zeros((2, self.n))
        self.rng = np.random.default_rng(seed)
        self.reverb_time = 3.0
        self.reverb_mix = 0.35
        self.lufs = -14.0

    def at(self, beat: float, jitter: float = 0.006) -> float:
        return beat * self.beat + (self.rng.normal(0, jitter) if jitter else 0.0)

    def add(self, sig: np.ndarray, t: float, pan: float = 0.0, gain: float = 1.0, send: float = 0.3) -> None:
        i0 = int(round(t * SR)) % self.n
        gl, gr = pan_gains(pan)
        s = sig * gain
        pos = 0
        while pos < len(s):
            start = (i0 + pos) % self.n
            k = min(len(s) - pos, self.n - start)
            seg = s[pos:pos + k]
            self.dry[0, start:start + k] += gl * seg
            self.dry[1, start:start + k] += gr * seg
            if send:
                self.send[0, start:start + k] += gl * seg * send
                self.send[1, start:start + k] += gr * seg * send
            pos += k

    def add_stereo(self, lr: np.ndarray, gain: float = 1.0, send: float = 0.0) -> None:
        """Add a full-length circular stereo layer."""
        self.dry += lr * gain
        if send:
            self.send += lr * gain * send

    # --- convenience layers ---
    def wind(self, gain: float, lo: float = 200, hi: float = 900, lfo_cycles: int = 3) -> None:
        t = np.arange(self.n) / SR
        lr = np.zeros((2, self.n))
        for ch in range(2):
            w = fft_filter(self.rng.standard_normal(self.n), bp_resp(lo, hi, 1))
            w /= np.std(w) + 1e-9
            mod = 0.55 + 0.45 * np.sin(2 * np.pi * lfo_cycles * t / self.length + ch * 1.7 + self.rng.uniform(0, 6))
            mod2 = 0.8 + 0.2 * np.sin(2 * np.pi * (lfo_cycles * 3 + 1) * t / self.length + self.rng.uniform(0, 6))
            lr[ch] = w * mod * mod2
        self.add_stereo(lr, gain * 0.1, send=0.2)

    def drone(self, chords, gain: float, bright: float = 0.6, swell_beats: float = 16.0) -> None:
        """chords: list of (start_beat, [midi...]) covering the loop; swells overlap."""
        for i, (b, ms) in enumerate(chords):
            nb = chords[(i + 1) % len(chords)][0]
            if nb <= b:
                nb += self.length / self.beat
            span = (nb - b) * self.beat
            dur = span + 3.0
            sig = pad(ms, dur, 1.0, self.rng, bright=bright, attack=2.5, release=3.0)
            self.add(sig, b * self.beat - 1.5, pan=self.rng.uniform(-0.15, 0.15), gain=gain, send=0.5)

    # --- render ---
    def render(self) -> np.ndarray:
        ir = make_ir(self.reverb_time, seed=zlib.crc32(self.name.encode()))
        wet = np.zeros_like(self.send)
        L = self.n
        for ch in range(2):
            irc = np.zeros(L)
            m = min(L, ir.shape[1])
            irc[:m] = ir[ch, :m]
            wet[ch] = np.fft.irfft(np.fft.rfft(self.send[ch]) * np.fft.rfft(irc), L)
        wet = np.stack([fft_filter(w, bp_resp(120, 7000, 1)) for w in wet])
        mix = self.dry + self.reverb_mix * wet / (np.std(wet) + 1e-9) * (np.std(self.dry) + 1e-9) * 0.9
        mix = np.stack([fft_filter(c, hp_resp(28, 2)) for c in mix])
        # gentle stereo width check: keep the low end centred
        mid = 0.5 * (mix[0] + mix[1])
        side = 0.5 * (mix[0] - mix[1])
        side = fft_filter(side, hp_resp(150, 2))
        return np.stack([mid + side, mid - side])


def make_ir(t60: float, seed: int) -> np.ndarray:
    rng = np.random.default_rng(seed)
    dur = min(t60 * 1.2, 5.0)
    n = int(dur * SR)
    t = np.arange(n) / SR
    out = np.zeros((2, n))
    bands = [(20, 400, 1.15), (400, 2000, 1.0), (2000, 6000, 0.6), (6000, 16000, 0.3)]
    for ch in range(2):
        acc = np.zeros(n)
        for lo, hi, mult in bands:
            nz = fft_filter(rng.standard_normal(n), bp_resp(lo, hi, 2))
            acc += nz * np.exp(-6.91 * t / (t60 * mult))
        # soft onset, pre-delay
        acc *= np.clip((t - 0.018) / 0.02, 0, 1)
        # a few early reflections
        for d, g in ((0.011, 0.5), (0.019, 0.35), (0.027, 0.3), (0.041, 0.2)):
            i = int((d + 0.004 * ch) * SR)
            acc[i] += g * np.std(acc[int(0.05 * SR):int(0.1 * SR)]) * 8
        out[ch] = acc
    return out / np.max(np.abs(out))


# --- loudness / mastering ------------------------------------------------------

def _biquad_resp(b, a, f):
    w = 2 * np.pi * f / SR
    z = np.exp(-1j * w)
    return (b[0] + b[1] * z + b[2] * z * z) / (a[0] + a[1] * z + a[2] * z * z)


def k_weight_resp(f):
    G, Q, fc = 3.99984385397, 0.7071752369554193, 1681.9744509555319
    K = np.tan(np.pi * fc / SR)
    Vh = 10 ** (G / 20)
    Vb = Vh ** 0.499666774155
    a0 = 1 + K / Q + K * K
    b1 = [(Vh + Vb * K / Q + K * K) / a0, 2 * (K * K - Vh) / a0, (Vh - Vb * K / Q + K * K) / a0]
    a1 = [1.0, 2 * (K * K - 1) / a0, (1 - K / Q + K * K) / a0]
    fc2, Q2 = 38.13547087613982, 0.5003270373253953
    K = np.tan(np.pi * fc2 / SR)
    a0 = 1 + K / Q2 + K * K
    b2 = [1.0, -2.0, 1.0]
    a2 = [1.0, 2 * (K * K - 1) / a0, (1 - K / Q2 + K * K) / a0]
    return np.abs(_biquad_resp(b1, a1, f) * _biquad_resp(b2, a2, f))


def lufs(x: np.ndarray) -> float:
    """BS.1770 integrated loudness (gated) of a stereo signal."""
    kw = np.stack([fft_filter(c, k_weight_resp) for c in x])
    blk, hop = int(0.4 * SR), int(0.1 * SR)
    p = kw[0] ** 2 + kw[1] ** 2
    cs = np.concatenate([[0.0], np.cumsum(p)])
    starts = np.arange(0, len(p) - blk, hop)
    ms = (cs[starts + blk] - cs[starts]) / blk
    l = -0.691 + 10 * np.log10(ms + 1e-12)
    ms = ms[l > -70]
    if not len(ms):
        return -70.0
    rel = -0.691 + 10 * np.log10(np.mean(ms)) - 10
    ms2 = ms[(-0.691 + 10 * np.log10(ms + 1e-12)) > rel]
    return float(-0.691 + 10 * np.log10(np.mean(ms2)))


def limit(x: np.ndarray, ceiling_db: float) -> np.ndarray:
    """Look-ahead peak limiter (circular, so the loop stays seamless)."""
    c = 10 ** (ceiling_db / 20)
    pk = np.max(np.abs(x), axis=0)
    need = np.minimum(1.0, c / np.maximum(pk, 1e-9))
    if need.min() >= 1.0:
        return x
    blk = 64
    n = len(need)
    nb = int(np.ceil(n / blk))
    padn = np.ones(nb * blk)
    padn[:n] = need
    bmin = padn.reshape(nb, blk).min(axis=1)
    # spread each reduction over neighbours (attack ~3 ms look-ahead, release ~90 ms)
    spread = np.copy(bmin)
    for s in (1, 2):
        spread = np.minimum(spread, np.roll(bmin, -s))
        spread = np.minimum(spread, np.roll(bmin, s))
    rel = np.copy(spread)
    k = np.exp(-blk / (0.09 * SR))
    for _ in range(2):  # two passes for circular wrap
        for i in range(nb):
            prev = rel[i - 1]
            rel[i] = min(spread[i], prev * k + (1 - k) * 1.0 if prev < spread[i] else spread[i])
    g = np.interp(np.arange(n), np.arange(nb) * blk + blk / 2, rel, period=nb * blk)
    g = np.minimum(g, need)  # guarantee
    return x * g


def master(track: Track) -> np.ndarray:
    x = track.render()
    x = x - x.mean(axis=1, keepdims=True)
    for _ in range(3):
        cur = lufs(x)
        x = x * 10 ** ((track.lufs - cur) / 20)
        x = limit(x, -2.2)
    return x


def write_wav(path: Path, x: np.ndarray) -> None:
    data = (np.clip(x.T, -1, 1) * 32767).astype("<i2")
    with wave.open(str(path), "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())


def export(track: Track) -> None:
    x = master(track)
    OUT.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as td:
        wav = Path(td) / f"{track.name}.wav"
        write_wav(wav, x)
        ogg = OUT / f"{track.name}.ogg"
        subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-i", str(wav),
                        "-c:a", "libvorbis", "-q:a", "5", str(ogg)], check=True)
    # report
    pk = 20 * np.log10(np.max(np.abs(x)) + 1e-12)
    seam = np.max(np.abs(x[:, 0] - x[:, -1]))
    print(f"{track.name:8s} {track.length:6.2f}s  {lufs(x):6.2f} LUFS  peak {pk:6.2f} dBFS  "
          f"seam step {seam:.4f}  -> {ogg.relative_to(ROOT)}")


# --- compositions --------------------------------------------------------------

def koto_note(tr: Track, beat: float, d: int, vel: float = 0.6, pan: float = 0.0, scale=IN_SCALE,
              dur: float = 3.5, t60: float = 3.0, send: float = 0.35, gain: float = 1.0) -> None:
    v = vel * tr.rng.uniform(0.88, 1.0)
    tr.add(koto(deg(d, scale), v, tr.rng, dur, t60), tr.at(beat), pan + tr.rng.uniform(-0.05, 0.05), gain, send)


def flute(tr: Track, beat: float, d: int, beats: float, vel: float = 0.5, pan: float = 0.1, scale=IN_SCALE,
          send: float = 0.5, **kw) -> None:
    tr.add(shakuhachi(deg(d, scale), beats * tr.beat, vel, tr.rng, **kw), tr.at(beat, 0.01), pan, 1.0, send)


def drum(tr: Track, beat: float, kind: str, vel: float, pan: float = 0.0, send: float = 0.25) -> None:
    jitter = 0.003
    tr.add(taiko(kind, vel * tr.rng.uniform(0.9, 1.0), tr.rng), tr.at(beat, jitter), pan, 1.0, send)


def phrase(tr: Track, start_beat: float, notes, **kw) -> None:
    """notes: list of (degree or None, beats)."""
    b = start_beat
    for d, ln in notes:
        if d is not None:
            flute(tr, b, d, ln, **kw)
        b += ln


def title() -> Track:
    tr = Track("title", bpm=60, bars=20, seed=11)
    tr.reverb_time, tr.reverb_mix, tr.lufs = 3.6, 0.45, -16.0
    D2, A2, G2, Eb2, Bb1 = 38, 45, 43, 39, 34
    tr.drone([(0, [D2, A2]), (16, [G2, D2 + 12]), (32, [Eb2, Bb1 + 12]), (48, [G2, D2 + 12]), (64, [D2, A2])],
             gain=0.15, bright=0.5)
    tr.wind(0.5, 250, 1100, lfo_cycles=2)
    # koto arpeggios: one figure per bar, root follows the drone
    roots = {0: -5, 16: -3, 32: -4, 48: -3, 64: -5}
    figs = [[(0, 0), (1, 2), (1.5, 5), (2.5, 4)],
            [(0, 0), (1, 3), (2, 5), (3, 6)],
            [(0, 0), (0.5, 2), (1.5, 4), (3, 5)],
            [(0, 0), (1.5, 2), (2, 3), (3.5, 1)]]
    for bar in range(20):
        b0 = bar * 4
        r = roots[max(k for k in roots if k <= b0)]
        fig = figs[bar % 4]
        for off, step in fig:
            koto_note(tr, b0 + off, r + step, vel=0.55 if off == 0 else 0.4, pan=-0.35 + 0.1 * step / 6)
    # shakuhachi melody, bars 5-16
    phrase(tr, 16, [(3, 2), (4, 1), (3, 1), (2, 3), (None, 1), (5, 2), (6, 0.5), (5, 1.5), (3, 4)], vel=0.55, pan=0.25)
    phrase(tr, 32, [(4, 2), (3, 1), (2, 1), (1, 3), (0, 1), (2, 1.5), (3, 0.5), (4, 2), (3, 4)], vel=0.55, pan=0.25)
    phrase(tr, 48, [(5, 2), (6, 2), (5, 1), (4, 1), (3, 2), (2, 2), (3, 1), (2, 1), (0, 4)], vel=0.55, pan=0.25)
    # wind bells and a distant drum
    for b, d in ((6, 13), (27, 12), (43, 14), (58, 13), (71, 10)):
        tr.add(furin(deg(d), 0.18, tr.rng), tr.at(b), pan=0.6, send=0.6)
    for b in (0, 32, 64):
        drum(tr, b, "odaiko", 0.35, send=0.7)
    return tr


def path() -> Track:
    tr = Track("path", bpm=52, bars=16, seed=23)
    tr.reverb_time, tr.reverb_mix, tr.lufs = 4.2, 0.55, -17.0
    D2, A2, Eb2, Bb1 = 38, 45, 39, 34
    tr.drone([(0, [D2, A2]), (32, [Eb2, Bb1 + 12]), (48, [D2, A2])], gain=0.25, bright=0.35)
    tr.wind(0.9, 180, 800, lfo_cycles=3)
    # sparse koto motif, placed irregularly
    motif = [(0, 0), (1.5, 1), (3.5, -2)]
    for b0, shift in ((2, 0), (13, 2), (22, 0), (35, -1), (46, 3), (55, 0)):
        for off, d in motif:
            koto_note(tr, b0 + off, d + shift, vel=0.45, pan=-0.4, t60=3.5, send=0.5)
    for b, d in ((8, 5), (19, 7), (29, 4), (41, 6), (51, 8), (60, 5)):
        koto_note(tr, b, d, vel=0.25, pan=0.45, send=0.7)
    # distant shakuhachi
    phrase(tr, 17, [(3, 3), (4, 1), (3, 2), (2, 4)], vel=0.4, pan=0.35, send=0.8, vib=10)
    phrase(tr, 41, [(5, 2), (6, 1), (5, 1), (3, 3), (1, 1), (0, 5)], vel=0.4, pan=-0.2, send=0.8, vib=10)
    # heartbeat drum
    for bar in (3, 7, 11, 15):
        drum(tr, bar * 4, "odaiko", 0.45, send=0.6)
        drum(tr, bar * 4 + 0.75, "odaiko", 0.25, send=0.6)
    for b in (30.5, 62.5):
        drum(tr, b, "ka", 0.18, pan=0.5, send=0.8)
    return tr


SHAM_A = [0, None, 5, 0, 3, None, 4, 3, 0, None, 5, 6, 5, None, 3, 2]
SHAM_B = [0, 0, 5, 0, 4, 3, 4, 0, 1, 0, 5, 0, 3, 2, 1, 0]


def sham_bar(tr: Track, b0: float, pat, root: int, vel: float, sixteenth: bool = True, pan: float = -0.3,
             octave: bool = False) -> None:
    step = 0.25 if sixteenth else 0.5
    for i, d in enumerate(pat):
        if d is None:
            continue
        acc = 1.0 if i % 4 == 0 else 0.75
        m = deg(root + d - 5)
        tr.add(shamisen(m, vel * acc * tr.rng.uniform(0.9, 1.0), tr.rng), tr.at(b0 + i * step, 0.003), pan, 1.0, 0.2)
        if octave:
            tr.add(shamisen(m + 12, vel * acc * 0.45, tr.rng), tr.at(b0 + i * step, 0.003), -pan, 1.0, 0.2)


def battle() -> Track:
    tr = Track("battle", bpm=128, bars=32, seed=37)
    tr.reverb_time, tr.reverb_mix, tr.lufs = 2.2, 0.25, -14.0
    D1, D2, A2, Eb2, G2, Bb1 = 26, 38, 45, 39, 43, 34
    tr.drone([(0, [D2, A2]), (32, [G2, D2 + 12]), (48, [Bb1, D2 + 7]), (64, [D2, A2]), (96, [D2, Eb2])],
             gain=0.2, bright=0.8)
    big_a = [(0, 1.0), (0.75, 0.5), (1.5, 0.8), (2, 1.0), (2.75, 0.5), (3.5, 0.8)]
    big_b = [(0, 1.0), (1, 0.8), (2, 1.0), (2.5, 0.7), (3, 0.9), (3.5, 0.7)]
    roots_b = [0, 0, -2, -2, -1, -1, 0, 0]
    for bar in range(32):
        b0 = bar * 4
        sec = bar // 8  # 0 A, 1 B, 2 A', 3 C (build)
        pat = big_b if sec == 1 else big_a
        if sec == 3 and bar >= 30:
            pat = [(i * 0.25, 0.5 + 0.5 * i / 16) for i in range(16)] if bar == 31 else big_b
        for off, v in pat:
            big = off in (0, 2)
            drum(tr, b0 + off, "odaiko" if big else "chu", v * (0.75 if big else 0.8), pan=0.0 if big else 0.25)
        for k in (1, 3):
            drum(tr, b0 + k, "ka", 0.7, pan=0.5)
        if sec != 0 or bar >= 4:
            n = 16 if sec in (1, 3) else 8
            for i in range(n):
                acc = 0.55 if i % (n // 4) == 0 else 0.3
                drum(tr, b0 + i * 4 / n, "shime", acc * 1.2, pan=-0.5, send=0.15)
        root = roots_b[bar % 8] if sec == 1 else 0
        if sec == 3 and bar % 2 == 1:
            root = 1
        sham_bar(tr, b0, SHAM_B if sec in (1, 3) else SHAM_A, root, 0.85, octave=(sec == 2), pan=-0.4)
    # shakuhachi in B and A'
    phrase(tr, 32, [(5, 6), (None, 2), (6, 1.5), (5, 0.5), (3, 4), (None, 2), (3, 5), (None, 1), (4, 1), (3, 1),
                    (2, 0.5), (1, 0.5), (0, 6)], vel=0.6, pan=0.3, send=0.35, fall=-150, vib=18, muraiki=0.3)
    phrase(tr, 64 + 16, [(8, 3), (7, 1), (6, 4), (5, 2), (6, 1), (5, 1), (3, 6)], vel=0.5, pan=0.3, send=0.35,
           vib=16, muraiki=0.4)
    # build: rising koto tremolo in C
    for i in range(64):
        b = 96 + i * 0.5
        koto_note(tr, b, 5 + (i // 16), vel=0.15 + 0.25 * i / 64, pan=0.45, dur=1.0, t60=0.8, send=0.2)
    return tr


def boss() -> Track:
    tr = Track("boss", bpm=144, bars=32, seed=41)
    tr.reverb_time, tr.reverb_mix, tr.lufs = 2.4, 0.25, -13.5
    D2, Eb2, A2, Bb1, D1 = 38, 39, 45, 34, 26
    tr.drone([(0, [D2, A2, D2 + 13]), (32, [D2, Eb2 + 12]), (64, [Bb1, D2, Eb2 + 12]), (96, [D2, Eb2, A2])],
             gain=0.26, bright=1.0)
    for bar in range(32):
        b0 = bar * 4
        sec = bar // 8  # A, B, C (half-time), D
        if sec == 2:
            for off, v in ((0, 1.0), (2.5, 0.8), (3.0, 0.5)):
                drum(tr, b0 + off, "odaiko", v)
            drum(tr, b0 + 2, "ka", 0.8, pan=0.3)
            drum(tr, b0 + 2 + 0.03, "chu", 0.6, pan=-0.2)
        else:
            for off in (0, 0.75, 1.5, 2, 2.75, 3.25, 3.5):
                kind = "odaiko" if off in (0, 1.5, 2, 3.5) else "chu"
                drum(tr, b0 + off, kind, 0.75 if kind == "odaiko" else 0.65, pan=0.0 if kind == "odaiko" else 0.3)
            for k in range(8):
                drum(tr, b0 + k * 0.5 + 0.5 * (k % 2), "chu", 0.35, pan=-0.25)
            for k in (1, 3):
                drum(tr, b0 + k, "ka", 0.8, pan=0.5)
            if bar % 4 == 3:  # flam into the next phrase
                for i in range(8):
                    drum(tr, b0 + 2 + i * 0.25, "chu", 0.4 + 0.07 * i, pan=0.1)
        for i in range(16):
            acc = 0.55 if i % 4 == 0 else 0.3
            drum(tr, b0 + i * 0.25, "shime", acc * (0.7 if sec == 2 else 1.2), pan=-0.5, send=0.12)
        root = [0, 0, 1, 0, -2, -2, -1, 1][bar % 8]
        if sec != 2:
            sham_bar(tr, b0, SHAM_B, root, 0.9, octave=sec == 3, pan=-0.4)
        else:
            sham_bar(tr, b0, [0, None, None, None, 1, None, None, None, 0, None, 5, None, 6, None, 5, None], 0, 0.7)
    phrase(tr, 32, [(5, 4), (6, 2), (5, 2), (4, 3), (3, 1), (1, 4), (5, 2), (6, 1), (8, 1), (6, 4), (5, 8)],
           vel=0.65, pan=0.25, send=0.3, vib=22, muraiki=0.6, fall=-200)
    # C: koto tremolo against the cluster
    for i in range(128):
        b = 64 + i * 0.25
        d = [5, 6][(i // 16) % 2]
        koto_note(tr, b, d, vel=0.12 + 0.18 * (i % 16) / 16, pan=0.4, dur=0.8, t60=0.6, send=0.25)
    phrase(tr, 96, [(8, 2), (7, 1), (6, 1), (5, 4), (6, 2), (7, 2), (8, 6), (9, 2), (8, 4), (6, 4), (5, 4)],
           vel=0.6, pan=0.25, send=0.3, vib=24, muraiki=0.7, fall=-120)
    return tr


def credits() -> Track:
    tr = Track("credits", bpm=66, bars=24, seed=53)
    tr.reverb_time, tr.reverb_mix, tr.lufs = 3.4, 0.45, -16.0
    D2, A2, G2, Eb2, E2, B1 = 38, 45, 43, 39, 40, 35
    tr.drone([(0, [D2, A2]), (16, [G2, D2 + 12]), (32, [Eb2, G2]), (48, [D2, A2]),
              (64, [G2, D2 + 12]), (80, [D2, A2, D2 + 16])], gain=0.14, bright=0.6)
    tr.wind(0.25, 300, 1200, lfo_cycles=2)
    for bar in range(24):
        b0 = bar * 4
        scale = IN_SCALE if bar < 12 else YO_SCALE
        root = [-5, -5, -5, -5, -3, -3, -3, -3, -4, -4, -5, -5, -5, -5, -5, -5, -3, -3, -3, -3, -5, -5, -5, -5][bar]
        if scale is YO_SCALE and root == -4:
            root = -5
        for i, step in enumerate([0, 2, 4, 5, 7, 5, 4, 2]):
            koto_note(tr, b0 + i * 0.5, root + step, vel=0.45 if i == 0 else 0.3, pan=-0.3, scale=scale,
                      dur=2.5, t60=2.2)
    Y = dict(scale=YO_SCALE)
    phrase(tr, 16, [(3, 2), (2, 1), (3, 1), (4, 3), (3, 1), (2, 2), (1, 2), (0, 4)], vel=0.5, pan=0.25)
    phrase(tr, 32, [(5, 3), (4, 1), (3, 2), (2, 2), (3, 1.5), (4, 0.5), (3, 2), (2, 4)], vel=0.5, pan=0.25)
    phrase(tr, 48, [(3, 2), (4, 1), (5, 1), (6, 3), (5, 1), (4, 2), (3, 2), (2, 4)], vel=0.5, pan=0.25, **Y)
    phrase(tr, 64, [(5, 2), (4, 1), (3, 1), (2, 2), (3, 2), (4, 1), (3, 1), (2, 1), (1, 1), (0, 6)],
           vel=0.5, pan=0.25, **Y)
    for b, d in ((14, 12), (46, 13), (79, 12), (92, 10)):
        tr.add(furin(deg(d, YO_SCALE if b >= 48 else IN_SCALE), 0.15, tr.rng), tr.at(b), pan=0.6, send=0.6)
    for b in (0, 48):
        drum(tr, b, "odaiko", 0.3, send=0.7)
    return tr


TRACKS = {"title": title, "path": path, "battle": battle, "boss": boss, "credits": credits}


def main(names) -> None:
    for name in names or TRACKS:
        _cache.clear()
        export(TRACKS[name]())


if __name__ == "__main__":
    main(sys.argv[1:])
