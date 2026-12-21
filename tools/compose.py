"""Original calm background music for The Tenth Seal.

Soft felt piano with a quiet pad and a long reverb, in a slow, wandering, peaceful mood
(the kind of sparse ambient piano heard in sandbox games). Every melody and chord sequence is
generated here from a seed, so the music is original to this project.

Usage: python compose.py out_dir
Writes music_1.ogg ... music_4.ogg (needs numpy, scipy and ffmpeg).
"""
import os, subprocess, sys
import numpy as np
from scipy.signal import fftconvolve, butter, sosfilt

SR = 32000


def midi_hz(m):
    return 440.0 * 2 ** ((m - 69) / 12)


def piano(m, vel, dur):
    """One felt-piano note: slightly inharmonic partials, soft hammer, natural decay."""
    f = midi_hz(m)
    length = dur + 3.5
    t = np.arange(int(length * SR)) / SR
    B = 0.00035
    out = np.zeros_like(t)
    t60 = np.interp(m, [36, 60, 96], [7.0, 4.2, 1.4])
    rng = np.random.default_rng(int(m * 977 + vel * 1000))
    for n in range(1, 10):
        fn = n * f * np.sqrt(1 + B * n * n)
        if fn > SR * 0.45:
            break
        amp = vel / n ** 1.55 * (0.55 + 0.45 * vel) ** (n - 1)  # softer touch = darker tone
        decay = np.exp(-t * 6.9 / (t60 / (1 + 0.45 * (n - 1))))
        detune = 1 + rng.normal(0, 0.0004)
        out += amp * decay * np.sin(2 * np.pi * fn * detune * t + rng.uniform(0, 6.28))
    # two strings per note, very slightly apart, give a gentle beating
    out += 0.35 * vel * np.exp(-t * 6.9 / t60) * np.sin(2 * np.pi * f * 1.0013 * t)
    attack = np.clip(t / 0.006, 0, 1)
    release = np.clip(1 - (t - dur) / 0.9, 0, 1) ** 2 if dur < length else 1
    thump = rng.normal(0, 1, len(t)) * np.exp(-t * 90) * 0.02 * vel
    return (out * attack * np.where(t > dur, release, 1) + thump) * 0.22


def pad(midis, dur, level=0.05):
    t = np.arange(int((dur + 2.0) * SR)) / SR
    out = np.zeros_like(t)
    for m in midis:
        f = midi_hz(m)
        for d in (0.997, 1.003):
            out += np.sin(2 * np.pi * f * d * t) + 0.18 * np.sin(2 * np.pi * 2 * f * d * t)
    env = np.clip(t / 2.2, 0, 1) * np.clip((dur + 2.0 - t) / 2.0, 0, 1)
    return out * env * level / max(1, len(midis))


SCALES = {
    "major": [0, 2, 4, 5, 7, 9, 11],
    "lydian": [0, 2, 4, 6, 7, 9, 11],
    "dorian": [0, 2, 3, 5, 7, 9, 10],
    "mixolydian": [0, 2, 4, 5, 7, 9, 10],
}


def chord_on(scale, root_deg, size=4):
    """Stacked thirds from a scale degree, as semitone offsets."""
    return [scale[(root_deg + 2 * k) % 7] + 12 * ((root_deg + 2 * k) // 7) for k in range(size)]


def compose(seed, tonic, mode, bpm, prog, minutes=2.1):
    rng = np.random.default_rng(seed)
    scale = SCALES[mode]
    beat = 60.0 / bpm
    bar = beat * 4
    total = minutes * 60
    mix = np.zeros(int((total + 8) * SR))

    def put(sig, at, pan=0.0):
        i = int(at * SR)
        if i >= len(mix):
            return
        n = min(len(sig), len(mix) - i)
        mix[i:i + n] += sig[:n] * (1 - 0.0 * pan)

    # A motif: a few scale steps with a rhythm, reused and varied through the piece.
    def motif():
        steps = rng.choice([-2, -1, 1, 2, 3, -3, 0], size=rng.integers(3, 6), p=[.14, .22, .22, .14, .08, .08, .12])
        rhythm = rng.choice([1, 1, 2, 2, 3, 4], size=len(steps))
        return list(zip(steps, rhythm))

    motifs = [motif(), motif()]
    t = 2.0 + rng.uniform(0, 1.5)
    section = 0
    melody_deg = 9 + rng.integers(0, 3)  # starting scale degree (about an octave above tonic)
    bar_i = 0
    while t < total - 10:
        deg = prog[bar_i % len(prog)]
        ch = chord_on(scale, deg)
        root = tonic - 12 + ch[0]
        # left hand: slow broken chord (root, fifth, tenth), sometimes held
        lh = [root, root + 7, tonic + ch[1] + (12 if ch[1] < 5 else 0)]
        if rng.random() < 0.75:
            for k, m in enumerate(lh):
                put(piano(m, 0.32 + 0.08 * rng.random(), bar * 0.9), t + k * beat * rng.choice([0.5, 1.0]))
        else:
            for m in lh:
                put(piano(m, 0.26, bar * 1.6), t + rng.uniform(0, 0.03))
        put(pad([tonic + c for c in ch[:3]], bar * 2, 0.035), t)
        # right hand: a motif phrase, or a rest (silence is part of the mood)
        phrase_on = (section % 4 != 0 or bar_i % 2 == 1) and rng.random() < 0.72
        if phrase_on:
            mot = motifs[(bar_i // 4) % 2]
            pos = t + beat * rng.choice([0, 0.5, 1])
            for step, length in mot:
                melody_deg = int(np.clip(melody_deg + step, 7, 16))
                # lean melody notes onto chord tones on strong beats
                if rng.random() < 0.4:
                    melody_deg = min(range(7, 17), key=lambda d: (abs(d - melody_deg), (d - deg) % 2))
                m = tonic + scale[melody_deg % 7] + 12 * (melody_deg // 7)
                if pos > t + bar * 1.9:
                    break
                put(piano(m, 0.38 + 0.18 * rng.random(), beat * length * 1.4), pos)
                if rng.random() < 0.12:  # an octave-doubled note now and then
                    put(piano(m + 12, 0.18, beat * length), pos + 0.012)
                pos += beat * length * 0.5 * rng.choice([1, 1, 2])
        elif rng.random() < 0.35:  # a single high bell-like note in the space
            m = tonic + 24 + scale[rng.integers(0, 7)]
            put(piano(m, 0.2, beat * 3), t + beat * rng.integers(1, 4))
        t += bar * 2
        bar_i += 1
        if bar_i % 4 == 0:
            section += 1
            if rng.random() < 0.5:
                motifs[rng.integers(0, 2)] = motif()
    # final chord
    ch = chord_on(scale, 0)
    for k, c in enumerate(ch[:3]):
        put(piano(tonic - 12 + c if k == 0 else tonic + c, 0.3, 6.0), t + k * 0.35)
    put(pad([tonic + c for c in ch[:3]], 8.0, 0.03), t)
    return mix[: int((t + 8) * SR)]


def reverb(x):
    n = int(3.2 * SR)
    t = np.arange(n) / SR
    rng = np.random.default_rng(7)
    out = []
    for ch in range(2):
        ir = rng.normal(0, 1, n) * np.exp(-t / 0.75)
        ir = sosfilt(butter(2, 4200, fs=SR, output="sos"), ir)
        ir[: int(0.012 * SR)] *= 0.2
        ir /= np.sqrt(np.sum(ir ** 2))
        wet = fftconvolve(x, ir)[: len(x)]
        out.append(0.72 * x + 0.55 * wet)
    st = np.stack(out, 1)
    st = sosfilt(butter(2, 9000, fs=SR, output="sos"), st, axis=0)
    st = sosfilt(butter(1, 45, btype="high", fs=SR, output="sos"), st, axis=0)
    fade = np.clip((len(st) - np.arange(len(st))) / (4 * SR), 0, 1)[:, None]
    return st * fade


PIECES = [
    # seed, tonic (MIDI), mode, bpm, chord degrees per two bars
    (11, 60, "major", 66, [0, 5, 3, 4, 0, 3, 5, 4]),       # morning on the beach
    (23, 62, "lydian", 60, [0, 1, 0, 4, 5, 1, 0, 4]),      # drifting through the jungle
    (37, 57, "dorian", 62, [0, 3, 6, 4, 0, 3, 2, 4]),      # old stones and quiet water
    (51, 65, "mixolydian", 70, [0, 6, 3, 0, 4, 6, 3, 4]),  # campfire at dusk
]

if __name__ == "__main__":
    out_dir = sys.argv[1] if len(sys.argv) > 1 else "."
    os.makedirs(out_dir, exist_ok=True)
    for i, (seed, tonic, mode, bpm, prog) in enumerate(PIECES, 1):
        dry = compose(seed, tonic, mode, bpm, prog)
        st = reverb(dry)
        st *= 10 ** (-16.5 / 20) / np.sqrt(np.mean(st ** 2))          # even loudness across pieces
        if np.max(np.abs(st)) > 0.89:
            st = np.tanh(st * 1.3) / np.tanh(1.3) * 0.89                 # gently limit the loudest notes
        st /= max(1.0, np.max(np.abs(st)) / 0.95)
        wav = os.path.join(out_dir, f"_music_{i}.wav")
        from scipy.io import wavfile
        wavfile.write(wav, SR, (st * 32767).astype(np.int16))
        ogg = os.path.join(out_dir, f"music_{i}.ogg")
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-c:a", "libvorbis", "-q:a", "4", ogg], check=True)
        os.remove(wav)
        print(ogg, round(len(st) / SR, 1), "s")
