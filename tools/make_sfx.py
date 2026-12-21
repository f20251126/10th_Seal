#!/usr/bin/env python3
"""Synthesises the creature sounds for The Tenth Seal into assets/sfx/*.wav.

Big-cat roars and the six giants' voices are built like a real throat: a pulse train
(the vocal folds) with pitch wobble, rasp (period doubling) and breath, shaped by moving
mouth resonances (formants), then given a little room. Footsteps, cracks, crackles and
sloshes are layered noise and grains. Run: python3 tools/make_sfx.py
"""
import os
import numpy as np
from scipy import signal
from scipy.io import wavfile

SR = 32000
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "sfx")
rng = np.random.default_rng(10)


# ------------------------------------------------------------------ helpers
def n_(d):
    return int(d * SR)


def tt(d):
    return np.arange(n_(d)) / SR


def curve(d, pts):
    """Piecewise-linear curve over d seconds from (time, value) points."""
    t = tt(d)
    xs, ys = zip(*pts)
    return np.interp(t, xs, ys)


def smooth_noise(n, rate_hz):
    """Slowly wandering noise in -1..1 (for jitter / wobble)."""
    k = max(2, int(n * rate_hz / SR) + 2)
    pts = rng.uniform(-1, 1, k)
    return np.interp(np.linspace(0, k - 1, n), np.arange(k), pts)


def bandpass(x, lo, hi, order=2):
    sos = signal.butter(order, [lo, min(hi, SR / 2 - 100)], btype="band", fs=SR, output="sos")
    return signal.sosfilt(sos, x)


def lowpass(x, f, order=2):
    sos = signal.butter(order, min(f, SR / 2 - 100), btype="low", fs=SR, output="sos")
    return signal.sosfilt(sos, x)


def highpass(x, f, order=2):
    sos = signal.butter(order, f, btype="high", fs=SR, output="sos")
    return signal.sosfilt(sos, x)


def tv_reson(x, freq, bw):
    """Resonator whose centre frequency follows an array (block-wise biquad)."""
    y = np.zeros_like(x)
    zi = np.zeros(2)
    blk = 64
    freq = np.broadcast_to(freq, x.shape)
    for i in range(0, len(x), blk):
        f = float(np.clip(freq[i], 40, SR / 2 - 200))
        w0 = 2 * np.pi * f / SR
        q = f / bw
        alpha = np.sin(w0) / (2 * q)
        b = np.array([alpha, 0, -alpha])
        a = np.array([1 + alpha, -2 * np.cos(w0), 1 - alpha])
        b /= a[0]; a /= a[0]
        y[i:i + blk], zi = signal.lfilter(b, a, x[i:i + blk], zi=zi)
    return y


def env(d, attack, release, hold_shape=1.0):
    t = tt(d)
    e = np.minimum(1.0, t / max(attack, 1e-4))
    e *= np.clip((d - t) / max(release, 1e-4), 0, 1)
    return e ** hold_shape


def reverb(x, mix=0.25, size=1.0):
    """Small Schroeder reverb: four combs, two allpasses."""
    out = np.zeros(len(x) + n_(1.2 * size))
    xp = np.concatenate([x, np.zeros(len(out) - len(x))])
    for d, g in [(0.0297, 0.77), (0.0371, 0.74), (0.0411, 0.72), (0.0437, 0.70)]:
        D = max(1, int(d * size * SR))
        a = np.zeros(D + 1); a[0] = 1; a[D] = -g
        out += signal.lfilter([1], a, xp)
    out /= 4
    for d, g in [(0.005, 0.7), (0.0017, 0.7)]:
        D = max(1, int(d * SR))
        b = np.zeros(D + 1); b[0] = -g; b[D] = 1
        a = np.zeros(D + 1); a[0] = 1; a[D] = -g
        out = signal.lfilter(b, a, out)
    wet = lowpass(out, 3500)
    return xp * (1 - mix) + wet * mix


def echo(x, delay, fb, times=4):
    D = n_(delay)
    out = np.concatenate([x, np.zeros(D * times)])
    for k in range(1, times + 1):
        out[k * D:k * D + len(x)] += x * (fb ** k)
    return out


def mix(*layers):
    n = max(len(l) + n_(at) for l, at in layers)
    out = np.zeros(n)
    for l, at in layers:
        s = n_(at)
        e = min(n, s + len(l))
        out[s:e] += l[:e - s]
    return out


def thud(d, f_hi, f_lo, decay, gain=1.0):
    t = tt(d)
    f = f_lo + (f_hi - f_lo) * np.exp(-t * 9)
    ph = 2 * np.pi * np.cumsum(f) / SR
    body = np.sin(ph) * np.exp(-t * decay)
    knock = lowpass(rng.uniform(-1, 1, len(t)), 180) * np.exp(-t * 30) * 3.0
    return (body + knock) * gain


def grains(d, count, lo, hi, gain, density_decay=4.0, click_ms=2.5):
    """Many tiny clicks: gravel, snow crunch, ice."""
    out = np.zeros(n_(d) + n_(0.02))
    L = n_(click_ms / 1000)
    shape = np.exp(-np.arange(L) / (L / 4))
    for _ in range(count):
        at = rng.exponential(1 / density_decay)
        if at >= d: continue
        s = n_(at)
        out[s:s + L] += rng.uniform(-1, 1, L) * shape * rng.uniform(0.3, 1.0)
    return bandpass(out, lo, hi)[:n_(d)] * gain


def crack(d=0.35, gain=1.0):
    """A sharp ice / stone crack with a short ringing tail."""
    t = tt(d)
    click = rng.uniform(-1, 1, len(t)) * np.exp(-t * 400)
    ring = sum(np.sin(2 * np.pi * f * t + rng.uniform(0, 6)) * np.exp(-t * rng.uniform(12, 25)) * a
               for f, a in [(rng.uniform(1800, 2600), 0.3), (rng.uniform(3000, 4200), 0.2), (rng.uniform(4800, 6500), 0.12)])
    return (highpass(click, 900) * 1.4 + ring) * gain


def crackle(d, rate, gain):
    out = np.zeros(n_(d) + n_(0.01))
    t = 0.0
    while True:
        t += rng.exponential(1 / rate)
        if t >= d: break
        s = n_(t); L = n_(rng.uniform(0.001, 0.004))
        out[s:s + L] += rng.uniform(-1, 1, L) * rng.uniform(0.3, 1.0)
    return bandpass(out, 1200, 7000)[:n_(d)] * gain


def bubbles(d, count, lo, hi, gain):
    out = np.zeros(n_(d) + n_(0.1))
    for _ in range(count):
        s = n_(rng.uniform(0, d)); L = n_(rng.uniform(0.03, 0.08)); t = np.arange(L) / SR
        f = rng.uniform(lo, hi) * (1 + 6 * t)
        out[s:s + L] += np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 45) * rng.uniform(0.4, 1.0)
    return out[:n_(d)] * gain


def wind(d, f_pts, q_bw, gain, swell_pts=None):
    x = rng.uniform(-1, 1, n_(d))
    y = tv_reson(x, curve(d, f_pts), q_bw)
    y /= (np.percentile(np.abs(y), 99.5) or 1.0)
    e = curve(d, swell_pts) if swell_pts else env(d, d * 0.3, d * 0.4)
    return y * e * gain


def voice(d, f0_pts, formants, rough=0.3, breath=0.25, jitter=0.02, amp_pts=None, tremolo=0.0, trem_hz=20.0, chest=0.35):
    """A throat. formants: list of (freq_pts or float, bandwidth, gain)."""
    n = n_(d)
    f0 = curve(d, f0_pts) * (1 + jitter * smooth_noise(n, 30) + jitter * 0.5 * rng.uniform(-1, 1, n))
    ph = np.cumsum(f0) / SR
    frac = ph % 1.0
    # glottal pulse: quick open, sharper close (rich in harmonics, less buzzy than a saw)
    pulse = np.where(frac < 0.6, np.sin(np.pi * frac / 0.6) ** 2, 0.0)
    pulse = np.diff(pulse, prepend=0) * 40
    # rasp: every other cycle louder (period doubling), plus cycle-to-cycle shimmer
    cyc = np.floor(ph).astype(int)
    shimmer = rng.uniform(1 - rough * 0.5, 1, cyc.max() + 2)[cyc]
    sub = 1 + rough * np.where(cyc % 2 == 0, 0.6, -0.4)
    src = pulse * shimmer * sub
    src += rng.uniform(-1, 1, n) * breath * (0.6 + 0.4 * np.abs(np.sin(np.pi * frac)))
    out = np.zeros(n)
    for fpts, bw, g in formants:
        fr = curve(d, fpts) if isinstance(fpts, list) else np.full(n, float(fpts))
        out += tv_reson(src, fr, bw) * g
    out += lowpass(src, 220) * chest
    out /= (np.percentile(np.abs(out), 99.5) or 1.0)
    a = curve(d, amp_pts) if amp_pts else env(d, 0.12, d * 0.35)
    if tremolo > 0:
        a = a * (1 - tremolo * (0.5 + 0.5 * np.sin(2 * np.pi * trem_hz * tt(d) + smooth_noise(n, 5) * 2)))
    return out * a


def finish(x, peak=0.9, fade=0.01):
    x = np.asarray(x, dtype=float)
    x = highpass(x, 25)
    loud = np.where(np.abs(x) > np.max(np.abs(x)) * 0.004)[0]
    if len(loud): x = x[:min(len(x), loud[-1] + n_(0.08))]
    f = n_(fade)
    x[:f] *= np.linspace(0, 1, f)
    x[-n_(0.04):] *= np.linspace(1, 0, n_(0.04))
    m = np.max(np.abs(x)) or 1.0
    return x / m * peak


def save(name, x, peak=0.9):
    os.makedirs(OUT, exist_ok=True)
    y = finish(x, peak)
    wavfile.write(os.path.join(OUT, name + ".wav"), SR, (y * 32000).astype(np.int16))
    return y


# ------------------------------------------------------------------ big cats
def lion_roar():
    d = 2.1
    main = voice(d, [(0, 78), (0.35, 140), (0.75, 178), (1.3, 160), (2.1, 92)],
                 [([(0, 330), (0.6, 640), (1.4, 560), (2.1, 360)], 160, 1.0),
                  ([(0, 950), (0.7, 1150), (2.1, 900)], 220, 0.55),
                  (2450, 380, 0.22)],
                 rough=0.38, breath=0.2, jitter=0.025,
                 amp_pts=[(0, 0), (0.3, 0.8), (0.7, 1.0), (1.5, 0.9), (2.1, 0)])
    grunts = []
    for k, (at, a) in enumerate([(2.25, 0.8), (2.62, 0.66), (2.96, 0.52), (3.27, 0.4), (3.55, 0.3)]):
        g = voice(0.26, [(0, 120 - k * 5), (0.26, 88 - k * 4)],
                  [([(0, 520), (0.26, 380)], 160, 1.0), (1050, 220, 0.5), (2400, 380, 0.15)],
                  rough=0.45, breath=0.35, amp_pts=[(0, 0), (0.03, 1), (0.12, 0.8), (0.26, 0)])
        grunts.append((g * a, at))
    return reverb(mix((main, 0), *grunts), 0.2, 1.4)


def tiger_roar():
    d = 1.7
    v = voice(d, [(0, 125), (0.3, 250), (0.7, 215), (1.25, 160), (1.7, 105)],
              [([(0, 480), (0.35, 820), (1.1, 700), (1.7, 300)], 190, 1.0),
               ([(0, 1200), (0.4, 1550), (1.7, 1000)], 260, 0.6),
               (2750, 420, 0.3)],
              rough=0.6, breath=0.42, jitter=0.035,
              amp_pts=[(0, 0), (0.07, 0.9), (0.3, 1.0), (1.1, 0.75), (1.7, 0)])
    chuff = bandpass(rng.uniform(-1, 1, n_(0.18)), 300, 2500) * env(0.18, 0.01, 0.15) * 0.6
    return reverb(mix((chuff, 0), (v, 0.08)), 0.16, 1.1)


def lion_snarl():
    d = 0.8
    v = voice(d, [(0, 190), (0.15, 165), (0.8, 120)],
              [(620, 200, 1.0), (1350, 280, 0.6), (2600, 420, 0.35)],
              rough=0.85, breath=0.6, jitter=0.08,
              amp_pts=[(0, 0), (0.03, 1.0), (0.2, 0.75), (0.8, 0)], tremolo=0.5, trem_hz=17)
    return reverb(v, 0.12)


def tiger_snarl():
    hiss = highpass(rng.uniform(-1, 1, n_(0.2)), 1800) * env(0.2, 0.01, 0.12) * 0.5
    v = voice(0.55, [(0, 240), (0.12, 215), (0.55, 150)],
              [(720, 210, 1.0), (1650, 300, 0.6), (2900, 450, 0.35)],
              rough=0.75, breath=0.55, jitter=0.07,
              amp_pts=[(0, 0), (0.025, 1.0), (0.18, 0.8), (0.55, 0)], tremolo=0.45, trem_hz=21)
    return reverb(mix((hiss, 0), (v, 0.1)), 0.12)


# ------------------------------------------------------------------ giants
def giant_voice(d, base, form, rough, breath, shape, **kw):
    """shape: list of (time fraction, pitch factor) applied to base."""
    pts = [(d * a, base * b) for a, b in shape]
    return voice(d, pts, form, rough=rough, breath=breath, **kw)


STONE_F = [([(0, 260), (0.8, 520), (2.6, 300)], 120, 1.0), (760, 180, 0.5), (1600, 260, 0.2)]
STORM_F = [(420, 180, 1.0), (1000, 260, 0.45), (2200, 380, 0.2)]
FIRE_F = [([(0, 360), (0.8, 760), (2.6, 380)], 150, 1.0), (980, 220, 0.55), (1750, 300, 0.25)]
ICE_A = [(300, 120, 1.0), (800, 180, 0.5), (1500, 260, 0.2)]
ICE_B = [(430, 150, 1.0), (1150, 220, 0.5), (2300, 320, 0.25)]
GHOST_F = [(330, 90, 1.0), (820, 160, 0.45), (2300, 300, 0.15)]
GHOST_A = [(760, 140, 1.0), (1250, 200, 0.6), (2600, 320, 0.25)]
RIVER_F = [(300, 140, 1.0), (760, 200, 0.5), (1450, 260, 0.2)]


def gurgle(x, depth=0.6):
    n = len(x)
    am = 1 - depth * (0.5 + 0.5 * np.sign(np.sin(2 * np.pi * np.cumsum(18 + 12 * smooth_noise(n, 8)) / SR)))
    return x * lowpass(am, 60)


def stone():
    s = {}
    step = mix((thud(1.0, 75, 33, 5.5), 0), (grains(0.45, 160, 700, 4000, 0.5, 6.0), 0.01),
               (lowpass(rng.uniform(-1, 1, n_(0.6)), 120) * env(0.6, 0.01, 0.5) * 1.5, 0))
    s["step"] = reverb(step, 0.25, 1.5)
    grind = grains(1.0, 900, 300, 1800, 0.35, 1.2) * curve(1.0, [(0, 0.2), (0.75, 1), (1.0, 0.2)])
    s["attack"] = reverb(mix((giant_voice(1.0, 62, STONE_F, 0.7, 0.35, [(0, 0.9), (0.7, 1.3), (1, 1.0)],
                                          amp_pts=[(0, 0), (0.6, 1), (0.85, 0.9), (1.0, 0)]), 0), (grind, 0)), 0.3, 1.5)
    rumble = grains(2.6, 1400, 200, 1400, 0.25, 0.6) * env(2.6, 0.4, 1.0)
    s["roar"] = reverb(mix((giant_voice(2.6, 46, STONE_F, 0.75, 0.35, [(0, 0.85), (0.25, 1.35), (0.6, 1.25), (1, 0.75)],
                                        amp_pts=[(0, 0), (0.35, 0.9), (0.8, 1), (1.9, 0.8), (2.6, 0)]), 0), (rumble, 0)), 0.35, 1.8)
    s["hurt"] = reverb(mix((giant_voice(0.5, 80, STONE_F, 0.7, 0.4, [(0, 1.3), (1, 0.9)],
                                        amp_pts=[(0, 0), (0.03, 1), (0.5, 0)]), 0), (crack(0.3, 0.5), 0)), 0.25)
    rubble = grains(3.0, 2200, 150, 3000, 0.35, 0.9) * curve(3.0, [(0, 0), (1.0, 1), (3.0, 0)])
    s["death"] = reverb(mix((giant_voice(2.4, 58, STONE_F, 0.7, 0.4, [(0, 1.1), (1, 0.5)],
                                         amp_pts=[(0, 0), (0.2, 1), (2.4, 0)]), 0), (rubble, 0.8), (thud(1.5, 60, 28, 2.5, 1.2), 1.6)), 0.4, 2.0)
    return s


def storm():
    s = {}
    gust = wind(0.9, [(0, 300), (0.4, 900), (0.9, 500)], 350, 1.0, [(0, 0), (0.25, 1), (0.9, 0)])
    s["step"] = reverb(mix((thud(0.6, 85, 42, 7, 0.9), 0), (gust * 0.55, 0)), 0.2)
    s["attack"] = reverb(mix((wind(1.0, [(0, 250), (0.75, 1700), (1.0, 900)], 420, 0.6, [(0, 0.1), (0.75, 1), (1, 0)]), 0),
                             (giant_voice(1.0, 90, STORM_F, 0.4, 0.7, [(0, 0.9), (0.7, 1.2), (1, 1)],
                                          amp_pts=[(0, 0), (0.6, 0.7), (1, 0)]) * 0.7, 0)), 0.3, 1.4)
    t = tt(2.6)
    whistle = np.sin(2 * np.pi * np.cumsum(curve(2.6, [(0, 480), (0.9, 880), (2.6, 560)]) * (1 + 0.01 * smooth_noise(len(t), 12))) / SR)
    whistle *= env(2.6, 0.6, 1.0) * 0.18
    s["roar"] = reverb(mix((giant_voice(2.6, 72, STORM_F, 0.45, 0.65, [(0, 0.85), (0.3, 1.3), (1, 0.8)],
                                        amp_pts=[(0, 0), (0.4, 1), (1.9, 0.8), (2.6, 0)]), 0),
                           (wind(2.6, [(0, 300), (1.0, 1200), (2.6, 400)], 500, 0.45), 0), (whistle, 0)), 0.35, 1.8)
    s["hurt"] = reverb(mix((giant_voice(0.45, 110, STORM_F, 0.4, 0.6, [(0, 1.25), (1, 0.9)], amp_pts=[(0, 0), (0.03, 1), (0.45, 0)]), 0),
                           (wind(0.45, [(0, 1200), (0.45, 400)], 500, 0.6, [(0, 1), (0.45, 0)]), 0)), 0.25)
    s["death"] = reverb(mix((giant_voice(2.6, 80, STORM_F, 0.45, 0.65, [(0, 1.1), (1, 0.45)], amp_pts=[(0, 0), (0.2, 1), (2.6, 0)]), 0),
                            (wind(3.2, [(0, 1400), (3.2, 180)], 400, 1.0, [(0, 1), (3.2, 0)]), 0)), 0.4, 2.0)
    return s


def fire():
    s = {}
    sizzle = highpass(rng.uniform(-1, 1, n_(0.6)), 3000) * env(0.6, 0.01, 0.5) * 0.25
    s["step"] = reverb(mix((thud(0.8, 70, 30, 5.5), 0), (crackle(0.6, 60, 0.9), 0.02), (sizzle, 0.02)), 0.22, 1.4)
    woof = lowpass(rng.uniform(-1, 1, n_(1.1)), 1) * 0
    flame = wind(1.1, [(0, 400), (0.8, 2600), (1.1, 1200)], 900, 1.0, [(0, 0.1), (0.75, 1), (1.1, 0)])
    s["attack"] = reverb(mix((giant_voice(1.1, 82, FIRE_F, 0.6, 0.4, [(0, 0.9), (0.65, 1.35), (1, 1.0)],
                                          amp_pts=[(0, 0), (0.6, 1), (0.9, 0.8), (1.1, 0)]), 0), (flame * 0.45, 0), (crackle(1.1, 50, 0.25), 0), (woof, 0)), 0.3, 1.5)
    s["roar"] = reverb(mix((giant_voice(2.7, 56, FIRE_F, 0.62, 0.38, [(0, 0.85), (0.3, 1.75), (0.6, 1.55), (1, 0.85)],
                                        amp_pts=[(0, 0), (0.35, 1), (1.9, 0.85), (2.7, 0)]), 0),
                           (crackle(2.7, 50, 0.25) * env(2.7, 0.3, 0.8), 0),
                           (wind(0.8, [(0, 300), (0.8, 1800)], 900, 0.7, [(0, 0), (0.15, 1), (0.8, 0)]), 0)), 0.35, 1.8)
    hiss = highpass(rng.uniform(-1, 1, n_(0.5)), 2500) * env(0.5, 0.01, 0.45) * 0.4
    s["hurt"] = reverb(mix((giant_voice(0.5, 95, FIRE_F, 0.6, 0.4, [(0, 1.3), (1, 0.9)], amp_pts=[(0, 0), (0.03, 1), (0.5, 0)]), 0), (hiss, 0)), 0.25)
    steam = highpass(rng.uniform(-1, 1, n_(3.0)), 1500) * curve(3.0, [(0, 0), (0.6, 0.5), (3.0, 0)])
    s["death"] = reverb(mix((giant_voice(2.6, 70, FIRE_F, 0.6, 0.4, [(0, 1.2), (1, 0.45)], amp_pts=[(0, 0), (0.2, 1), (2.6, 0)]), 0),
                            (steam, 0.4), (crackle(3.0, 40, 0.6), 0)), 0.4, 2.0)
    return s


def ice():
    s = {}
    step = mix((thud(0.75, 72, 34, 6, 0.9), 0), (grains(0.3, 420, 1500, 7000, 0.55, 10.0, 1.5), 0), (crack(0.3, 0.25), 0.03))
    s["step"] = reverb(step, 0.25, 1.4)
    cracks = [(crack(0.4, 0.7 + 0.1 * k), 0.1 + k * 0.16) for k in range(5)]
    a = giant_voice(1.0, 64, ICE_A, 0.6, 0.35, [(0, 0.9), (0.7, 1.25), (1, 1)], amp_pts=[(0, 0), (0.6, 1), (1, 0)])
    b = giant_voice(1.0, 98, ICE_B, 0.6, 0.35, [(0, 0.9), (0.7, 1.25), (1, 1)], amp_pts=[(0, 0), (0.6, 1), (1, 0)])
    s["attack"] = reverb(mix((a, 0), (b * 0.7, 0.05), *cracks), 0.32, 1.6)
    # two heads roaring, the second a beat later and higher
    ha = giant_voice(2.6, 50, ICE_A, 0.7, 0.35, [(0, 0.85), (0.3, 1.45), (0.65, 1.35), (1, 0.8)], amp_pts=[(0, 0), (0.4, 1), (1.9, 0.85), (2.6, 0)])
    hb = giant_voice(2.4, 78, ICE_B, 0.65, 0.35, [(0, 0.85), (0.3, 1.4), (0.65, 1.3), (1, 0.8)], amp_pts=[(0, 0), (0.4, 1), (1.7, 0.85), (2.4, 0)])
    t = tt(2.8)
    shimmer = sum(np.sin(2 * np.pi * rng.uniform(3000, 6000) * t) * np.exp(-((t - rng.uniform(0.2, 2.6)) ** 2) / 0.002) for _ in range(30)) * 0.05
    s["roar"] = reverb(mix((ha, 0), (hb * 0.8, 0.28), (shimmer, 0)), 0.4, 1.9)
    s["hurt"] = reverb(mix((giant_voice(0.45, 82, ICE_A, 0.6, 0.4, [(0, 1.3), (1, 0.9)], amp_pts=[(0, 0), (0.03, 1), (0.45, 0)]), 0),
                           (giant_voice(0.4, 122, ICE_B, 0.6, 0.4, [(0, 1.3), (1, 0.9)], amp_pts=[(0, 0), (0.03, 1), (0.4, 0)]) * 0.6, 0.06),
                           (crack(0.35, 0.6), 0)), 0.25)
    shatter = [(crack(0.5, rng.uniform(0.4, 1.0)), rng.uniform(0.5, 2.2)) for _ in range(22)]
    s["death"] = reverb(mix((giant_voice(2.4, 60, ICE_A, 0.65, 0.4, [(0, 1.1), (1, 0.45)], amp_pts=[(0, 0), (0.2, 1), (2.4, 0)]), 0),
                            (giant_voice(2.2, 92, ICE_B, 0.65, 0.4, [(0, 1.1), (1, 0.45)], amp_pts=[(0, 0), (0.2, 1), (2.2, 0)]) * 0.7, 0.2),
                            (grains(2.6, 1500, 2000, 8000, 0.5, 0.8, 1.5), 0.6), *shatter), 0.4, 2.0)
    return s


def ghost():
    s = {}
    t = tt(1.1)
    shimmer = np.sin(2 * np.pi * 1250 * t + 0.6 * np.sin(2 * np.pi * 5 * t)) * env(1.1, 0.4, 0.6) * 0.08
    s["step"] = reverb(mix((wind(1.1, [(0, 300), (0.5, 520), (1.1, 300)], 160, 0.7), 0), (shimmer, 0)), 0.5, 1.6)
    s["attack"] = echo(reverb(voice(1.1, [(0, 330), (0.35, 540), (0.8, 470), (1.1, 300)], GHOST_F, rough=0.0, breath=0.35, jitter=0.01,
                                    amp_pts=[(0, 0), (0.25, 0.9), (0.75, 1), (1.1, 0)], tremolo=0.25, trem_hz=6), 0.45, 1.8), 0.24, 0.3, 3)
    # the giggle: "he-he-he-ha-ha-ha  hoo-hoo"
    syl = []
    for k in range(7):
        f = 360 - k * 14
        g = voice(0.16, [(0, f * 0.92), (0.06, f * 1.08), (0.16, f * 0.9)], GHOST_A, rough=0.1, breath=0.45, jitter=0.02,
                  amp_pts=[(0, 0), (0.015, 1), (0.08, 0.7), (0.16, 0)])
        syl.append((g * (1 - k * 0.07), 0.05 + k * 0.2))
    for k in range(2):
        g = voice(0.35, [(0, 300), (0.12, 380), (0.35, 260)], GHOST_F, rough=0.05, breath=0.4, amp_pts=[(0, 0), (0.04, 1), (0.35, 0)])
        syl.append((g * 0.8, 1.55 + k * 0.42))
    s["roar"] = echo(reverb(mix(*syl), 0.45, 1.6), 0.3, 0.33, 3)
    s["hurt"] = reverb(voice(0.4, [(0, 560), (0.12, 820), (0.4, 600)], GHOST_A, rough=0.05, breath=0.4,
                             amp_pts=[(0, 0), (0.02, 1), (0.4, 0)]), 0.45, 1.4)
    t3 = tt(3.2)
    sparkle = sum(np.sin(2 * np.pi * rng.uniform(1500, 4000) * t3) * np.exp(-((t3 - rng.uniform(0.4, 3.0)) ** 2) / 0.004) for _ in range(20)) * 0.06
    s["death"] = echo(reverb(mix((voice(3.0, [(0, 520), (0.5, 620), (3.0, 160)], GHOST_F, rough=0.0, breath=0.4, jitter=0.015,
                                        amp_pts=[(0, 0), (0.3, 1), (3.0, 0)], tremolo=0.3, trem_hz=5), 0), (sparkle, 0)), 0.5, 1.8), 0.3, 0.3, 3)
    return s


def river():
    s = {}
    slosh = gurgle(bandpass(rng.uniform(-1, 1, n_(0.7)), 300, 1100), 0.5) * env(0.7, 0.03, 0.55) * 0.8
    s["step"] = reverb(mix((thud(0.6, 70, 36, 7, 0.8), 0), (slosh, 0), (bubbles(0.6, 7, 300, 900, 0.35), 0.05)), 0.25)
    surge = wind(1.0, [(0, 300), (0.8, 2400), (1.0, 900)], 1200, 1.0, [(0, 0.1), (0.75, 1), (1.0, 0)])
    s["attack"] = reverb(mix((gurgle(giant_voice(1.0, 72, RIVER_F, 0.5, 0.4, [(0, 0.9), (0.7, 1.25), (1, 1)],
                                                 amp_pts=[(0, 0), (0.6, 1), (1, 0)]), 0.45), 0), (surge * 0.45, 0), (bubbles(1.0, 14, 200, 700, 0.3), 0)), 0.3, 1.5)
    rush = lowpass(rng.uniform(-1, 1, n_(2.7)), 900) * env(2.7, 0.4, 1.0) * 0.5
    s["roar"] = reverb(mix((gurgle(giant_voice(2.7, 52, RIVER_F, 0.55, 0.4, [(0, 0.85), (0.3, 1.6), (0.65, 1.45), (1, 0.85)],
                                               amp_pts=[(0, 0), (0.4, 1), (1.9, 0.85), (2.7, 0)]), 0.4), 0),
                           (rush * 0.5, 0), (bubbles(2.7, 30, 150, 600, 0.25), 0)), 0.35, 1.8)
    s["hurt"] = reverb(mix((gurgle(giant_voice(0.5, 90, RIVER_F, 0.55, 0.4, [(0, 1.3), (1, 0.9)], amp_pts=[(0, 0), (0.03, 1), (0.5, 0)]), 0.4), 0),
                           (bubbles(0.4, 6, 300, 900, 0.4), 0)), 0.25)
    splash = lowpass(rng.uniform(-1, 1, n_(1.6)), 2500) * env(1.6, 0.01, 1.4) * 0.9
    s["death"] = reverb(mix((gurgle(giant_voice(2.6, 64, RIVER_F, 0.55, 0.4, [(0, 1.15), (1, 0.45)], amp_pts=[(0, 0), (0.2, 1), (2.6, 0)]), 0.5), 0),
                            (splash, 1.4), (bubbles(3.0, 50, 120, 700, 0.4), 1.2)), 0.4, 2.0)
    return s


DRAGON_F = [([(0, 280), (0.8, 620), (3.4, 320)], 140, 1.0), ([(0, 820), (1.0, 1050), (3.4, 760)], 220, 0.55), (1900, 320, 0.25)]


def dragon():
    """Vritra: a huge two-layer roar (a deep chest growl under a ragged howl), with fire in it."""
    s = {}
    step = mix((thud(1.2, 60, 26, 4.0, 1.2), 0), (grains(0.5, 260, 400, 3000, 0.4, 5.0), 0.02),
               (lowpass(rng.uniform(-1, 1, n_(0.8)), 100) * env(0.8, 0.01, 0.7) * 1.8, 0))
    s["step"] = reverb(step, 0.3, 1.8)
    a1 = giant_voice(1.2, 70, DRAGON_F, 0.75, 0.45, [(0, 0.9), (0.5, 1.5), (1, 1.1)], amp_pts=[(0, 0), (0.15, 1), (0.9, 0.8), (1.2, 0)], tremolo=0.3, trem_hz=22)
    s["attack"] = reverb(mix((a1, 0), (crackle(1.2, 40, 0.2), 0)), 0.3, 1.6)
    low = giant_voice(3.4, 38, DRAGON_F, 0.8, 0.4, [(0, 0.8), (0.25, 1.35), (0.7, 1.2), (1, 0.7)], amp_pts=[(0, 0), (0.5, 1), (2.6, 0.85), (3.4, 0)], tremolo=0.2, trem_hz=16)
    high = giant_voice(3.0, 115, [(700, 200, 1.0), (1400, 300, 0.6), (2600, 420, 0.3)], 0.6, 0.55, [(0, 0.8), (0.3, 1.4), (0.75, 1.25), (1, 0.75)],
                       amp_pts=[(0, 0), (0.6, 1), (2.2, 0.8), (3.0, 0)])
    s["roar"] = reverb(mix((low, 0), (high * 0.55, 0.25), (crackle(3.4, 35, 0.15) * env(3.4, 0.5, 1.0), 0)), 0.4, 2.2)
    s["hurt"] = reverb(giant_voice(0.6, 95, DRAGON_F, 0.7, 0.5, [(0, 1.4), (1, 0.9)], amp_pts=[(0, 0), (0.03, 1), (0.6, 0)]), 0.3)
    s["death"] = reverb(mix((giant_voice(3.6, 60, DRAGON_F, 0.7, 0.5, [(0, 1.3), (0.3, 1.1), (1, 0.4)], amp_pts=[(0, 0), (0.15, 1), (3.6, 0)]), 0),
                            (thud(2.0, 55, 24, 2.0, 1.4), 2.6), (grains(1.8, 900, 200, 2500, 0.4, 1.0), 2.6)), 0.45, 2.4)
    return s


def spooky():
    out = {}
    # the castle's breath: a low detuned drone that swells and sinks, wind in the halls, a far-off moan. Loops.
    d = 16.0
    t = tt(d)
    drone = (np.sin(2 * np.pi * 55.0 * t) + 0.8 * np.sin(2 * np.pi * 55.6 * t) + 0.35 * np.sin(2 * np.pi * 82.4 * t + 1.0)
             + 0.25 * np.sin(2 * np.pi * 116.5 * t)) * (0.6 + 0.4 * np.sin(2 * np.pi * t / d * 2))
    halls = wind(d, [(0, 260), (d * 0.3, 420), (d * 0.6, 220), (d, 260)], 120, 1.0, [(0, 0.5), (d * 0.25, 1.0), (d * 0.55, 0.3), (d * 0.8, 0.9), (d, 0.5)])
    moan = voice(4.0, [(0, 180), (1.5, 240), (4.0, 150)], GHOST_F, rough=0.0, breath=0.5, jitter=0.01, amp_pts=[(0, 0), (1.5, 1), (4.0, 0)], tremolo=0.2, trem_hz=5)
    x = lowpass(drone, 300) * 0.5 + halls * 0.35
    x[n_(9.0):n_(9.0) + len(moan)] += lowpass(moan, 1200) * 0.18
    x = reverb(x, 0.4, 2.0)[:n_(d)]
    xf = n_(1.5)
    x[:xf] = x[:xf] * np.linspace(0, 1, xf) + x[-xf:] * np.linspace(1, 0, xf)       # seamless loop
    x = x[:-xf]
    out["castle_drone"] = x
    # a whisper: breathy syllables you can't quite make out
    d2 = 2.2
    w = bandpass(rng.uniform(-1, 1, n_(d2)), 1800, 6500)
    syl = np.clip(np.sin(2 * np.pi * np.cumsum(5.5 + 2.0 * smooth_noise(n_(d2), 3)) / SR), 0, 1) ** 2
    out["whisper"] = reverb(w * syl * env(d2, 0.3, 0.6) + tv_reson(rng.uniform(-1, 1, n_(d2)), curve(d2, [(0, 900), (1.1, 1500), (d2, 700)]), 200) * syl * 0.3, 0.5, 1.8)
    # thunder: a sharp crack and a long rolling rumble
    d3 = 5.0
    crack = highpass(rng.uniform(-1, 1, n_(0.25)), 800) * np.exp(-tt(0.25) * 18)
    roll = lowpass(rng.uniform(-1, 1, n_(d3)), 160) * curve(d3, [(0, 0), (0.15, 1), (0.8, 0.6), (1.5, 0.9), (2.6, 0.5), (d3, 0)]) * 3.0
    out["thunder"] = reverb(mix((crack, 0), (roll, 0.05)), 0.35, 2.2)
    # chains: rattling iron links ringing against stone
    d4 = 1.4
    t4 = tt(d4)
    clinks = grains(d4, 60, 2500, 9000, 1.0, 2.5, 3.0)
    ring = sum(np.sin(2 * np.pi * f * t4) * np.exp(-t4 * 6) * a for f, a in [(1830, 0.08), (2710, 0.06), (4100, 0.04)])
    out["chains"] = reverb(clinks + ring * (clinks != 0).cumsum().clip(0, 1), 0.3)
    return out


def extras():
    out = {}
    # one great wingbeat: a low whump of air
    out["wing"] = reverb(mix((lowpass(rng.uniform(-1, 1, n_(0.7)), 400) * curve(0.7, [(0, 0), (0.18, 1), (0.7, 0)]) * 1.5, 0),
                             (thud(0.5, 70, 40, 8, 0.6), 0.12)), 0.2)
    # a roaring jet of fire, about 3 s
    d = 3.0
    jet = wind(d, [(0, 600), (0.4, 1400), (d, 900)], 1600, 1.0, [(0, 0), (0.25, 1), (2.6, 0.9), (d, 0)])
    rumble = lowpass(rng.uniform(-1, 1, n_(d)), 180) * env(d, 0.2, 0.5) * 1.4
    out["fire_breath"] = reverb(mix((jet * 0.7, 0), (rumble, 0), (crackle(d, 90, 0.5), 0)), 0.25, 1.6)
    # the talwar: a fast swish with a bright steel ring after it
    t = tt(0.6)
    swish = bandpass(rng.uniform(-1, 1, n_(0.28)), 900, 6000) * curve(0.28, [(0, 0), (0.12, 1), (0.28, 0)])
    ring = sum(np.sin(2 * np.pi * f * t) * np.exp(-t * dec) * a for f, dec, a in [(2350, 9, 0.12), (3720, 12, 0.08), (5310, 15, 0.05)])
    out["sword"] = mix((swish, 0), (ring, 0.1))
    # rattling bones
    out["rattle"] = reverb(grains(0.7, 140, 1200, 6000, 1.0, 3.0, 4.0) * (0.6 + 0.4 * np.sign(np.sin(2 * np.pi * 9 * tt(0.7)))), 0.25)
    return out


if __name__ == "__main__":
    for what, x in dragon().items():
        save("g_dragon_%s" % what, x)
    for name, x in extras().items():
        save(name, x)
    for name, x in spooky().items():
        save(name, x, 0.7 if name == "castle_drone" else 0.9)
    if len(__import__("sys").argv) > 1 and __import__("sys").argv[1] == "--new-only":
        raise SystemExit
    save("roar_lion", lion_roar())
    save("roar_tiger", tiger_roar())
    save("snarl_lion", lion_snarl())
    save("snarl_tiger", tiger_snarl())
    for who, fn in [("stone", stone), ("storm", storm), ("fire", fire), ("ice", ice), ("ghost", ghost), ("river", river)]:
        for what, x in fn().items():
            save("g_%s_%s" % (who, what), x)
    print("wrote", len(os.listdir(OUT)), "sounds to", os.path.abspath(OUT))
