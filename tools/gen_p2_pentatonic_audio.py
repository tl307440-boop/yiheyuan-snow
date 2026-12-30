#!/usr/bin/env python3
"""Generate 9 clean 44.1kHz 16-bit mono WAV assets for P2 healing tour loop."""
import math
import os
import random
import struct
import wave

SR = 44100
OUT_DIR = r"D:\godot\颐和园\assets\audio\p2"


def write_wav(path: str, samples: list[float], target_peak: float = 0.86) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    peak = max((abs(s) for s in samples), default=1.0)
    scale = target_peak / max(peak, 1e-6)
    with wave.open(path, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        buf = bytearray()
        for s in samples:
            v = int(max(-1.0, min(1.0, s * scale)) * 32767.0)
            buf += struct.pack("<h", v)
        wf.writeframes(buf)
    print(f"WROTE {path} ({len(samples)/SR:.2f}s)")


def synth_guzheng_bell(freq: float, dur: float, bright: float = 1.0, seed: int = 1) -> list[float]:
    rng = random.Random(seed)
    n = int(dur * SR)
    out = [0.0] * n
    partials = [
        (1.0, 1.00, 2.3),
        (2.0, 0.42 * bright, 3.8),
        (3.0, 0.22 * bright, 5.4),
        (2.756, 0.14 * bright, 4.6), # Subtle bronze bianzhong chime overtone
        (4.0, 0.10 * bright, 7.2),
    ]
    for i in range(n):
        t = i / SR
        attack = 1.0 - math.exp(-t * 280.0)
        s = 0.0
        for ratio, amp, decay in partials:
            s += math.sin(2.0 * math.pi * freq * ratio * t) * amp * math.exp(-t * decay)
        # Tiny silk pluck transient
        pluck = rng.uniform(-1.0, 1.0) * math.exp(-t * 95.0) * 0.10
        out[i] = (s + pluck) * attack
    return out


def gen_pentatonic_notes() -> None:
    notes = [
        ("penta_0_C5.wav", 523.25, 1.35, 0.95, 11),
        ("penta_1_D5.wav", 587.33, 1.35, 1.00, 12),
        ("penta_2_E5.wav", 659.25, 1.35, 1.05, 13),
        ("penta_3_G5.wav", 783.99, 1.35, 1.10, 14),
        ("penta_4_A5.wav", 880.00, 1.35, 1.15, 15),
        ("penta_5_C6_harmonic.wav", 1046.50, 1.20, 1.35, 16),
    ]
    for fname, freq, dur, bright, seed in notes:
        write_wav(os.path.join(OUT_DIR, fname), synth_guzheng_bell(freq, dur, bright, seed), 0.80)


def gen_landmark_chord() -> None:
    dur = 2.20
    n = int(dur * SR)
    chord = [0.0] * n
    freqs = [(261.63, 0.00), (392.00, 0.06), (587.33, 0.12), (659.25, 0.18), (880.00, 0.25)]
    for idx, (f, delay) in enumerate(freqs):
        note = synth_guzheng_bell(f, dur - delay, 1.05, 100 + idx)
        d_i = int(delay * SR)
        for j, val in enumerate(note):
            if d_i + j < n:
                chord[d_i + j] += val * 0.45
    write_wav(os.path.join(OUT_DIR, "landmark_chord.wav"), chord, 0.85)


def gen_finale_swell() -> None:
    dur = 3.20
    n = int(dur * SR)
    out = [0.0] * n
    freqs = [130.81, 196.00, 261.63, 392.00, 523.25, 659.25, 783.99]
    for i in range(n):
        t = i / SR
        swell_env = (1.0 - math.exp(-t * 1.45)) * math.exp(-max(0.0, t - 1.15) * 1.05)
        pad = 0.0
        for k, f in enumerate(freqs):
            pad += math.sin(2.0 * math.pi * f * t + k * 0.4) * (0.28 / (1.0 + k * 0.35))
        out[i] = pad * swell_env
    # Overlay shimmering staggered bronze chimes across the swell
    for idx, (f, delay) in enumerate([(523.25, 0.15), (659.25, 0.55), (783.99, 0.95), (1046.50, 1.35)]):
        note = synth_guzheng_bell(f, dur - delay, 1.15, 200 + idx)
        d_i = int(delay * SR)
        for j, val in enumerate(note):
            if d_i + j < n:
                out[d_i + j] += val * 0.36
    write_wav(os.path.join(OUT_DIR, "finale_swell.wav"), out, 0.88)


def gen_lantern_release() -> None:
    rng = random.Random(301)
    dur = 1.40
    n = int(dur * SR)
    chime = synth_guzheng_bell(659.25, dur, 0.88, 302)
    chime2 = synth_guzheng_bell(987.77, dur - 0.14, 0.92, 303)
    out = [0.0] * n
    lp = 0.0
    a_lp = math.exp(-2.0 * math.pi * 920.0 / SR)
    for i in range(n):
        t = i / SR
        u = t / dur
        lp = (1.0 - a_lp) * rng.uniform(-1.0, 1.0) + a_lp * lp
        flutter = lp * math.sin(min(1.0, u / 0.25) * math.pi * 0.5) * math.exp(-u * 2.8) * 0.32
        c2 = chime2[i - int(0.14 * SR)] * 0.34 if i >= int(0.14 * SR) else 0.0
        out[i] = flutter + chime[i] * 0.42 + c2
    write_wav(os.path.join(OUT_DIR, "lantern_release.wav"), out, 0.82)


if __name__ == "__main__":
    gen_pentatonic_notes()
    gen_landmark_chord()
    gen_finale_swell()
    gen_lantern_release()
