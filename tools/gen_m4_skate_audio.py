#!/usr/bin/env python3
"""Generate 5 seamless/crisp 44.1kHz 16-bit mono WAV assets for M4 skate audio."""
import math
import os
import random
import struct
import wave

SR = 44100
OUT_DIR = r"D:\godot\颐和园\assets\audio\skate"


def write_wav(path: str, samples: list[float]) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    peak = max((abs(s) for s in samples), default=1.0)
    scale = 0.88 / max(peak, 1e-6)
    with wave.open(path, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        frames = bytearray()
        for s in samples:
            v = int(max(-1.0, min(1.0, s * scale)) * 32767.0)
            frames += struct.pack("<h", v)
        wf.writeframes(frames)
    print(f"WROTE {path} ({len(samples)/SR:.2f}s, {len(samples)*2} bytes)")


def biquad_band_noise(n: int, rng: random.Random, lo_hz: float, hi_hz: float, periodic: bool = False) -> list[float]:
    raw = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    # 1-pole LP + 1-pole HP cascade for clean smooth noise shaping
    a_lp = math.exp(-2.0 * math.pi * hi_hz / SR)
    a_hp = math.exp(-2.0 * math.pi * lo_hz / SR)
    passes = 2 if periodic else 1
    out = raw[:]
    for _ in range(passes):
        lp = 0.0
        hp_y = 0.0
        prev_x = 0.0
        buf = [0.0] * n
        for i, x in enumerate(out):
            lp = (1.0 - a_lp) * x + a_lp * lp
            hp_y = a_hp * (hp_y + lp - prev_x)
            prev_x = lp
            buf[i] = hp_y
        out = buf
    return out


def make_seamless_loop(samples: list[float], xfade_s: float = 0.25) -> list[float]:
    xf = min(int(xfade_s * SR), len(samples) // 4)
    n = len(samples) - xf
    out = samples[:n]
    for i in range(xf):
        t = i / float(xf)
        # Equal-power crossfade between tail and head
        w_head = math.sin(t * math.pi * 0.5)
        w_tail = math.cos(t * math.pi * 0.5)
        out[i] = samples[i] * w_head + samples[n + i] * w_tail
    return out


def gen_snow_glide_loop() -> None:
    rng = random.Random(401)
    dur_n = int(3.25 * SR)
    low_body = biquad_band_noise(dur_n, rng, 120.0, 720.0, periodic=True)
    mid_swish = biquad_band_noise(dur_n, rng, 420.0, 1650.0, periodic=True)
    samples = []
    for i in range(dur_n):
        t = i / SR
        mod = 0.88 + 0.12 * math.sin(2.0 * math.pi * t / 3.0)
        s = (low_body[i] * 0.78 + mid_swish[i] * 0.42) * mod
        samples.append(s)
    write_wav(os.path.join(OUT_DIR, "snow_glide_loop.wav"), make_seamless_loop(samples, 0.25))


def gen_edge_carve_loop() -> None:
    rng = random.Random(402)
    dur_n = int(3.25 * SR)
    crisp_hi = biquad_band_noise(dur_n, rng, 1900.0, 7800.0, periodic=True)
    ice_mid = biquad_band_noise(dur_n, rng, 950.0, 2900.0, periodic=True)
    sparkle = biquad_band_noise(dur_n, rng, 4500.0, 11000.0, periodic=True)
    samples = []
    for i in range(dur_n):
        t = i / SR
        grain = 0.78 + 0.22 * math.sin(2.0 * math.pi * 7.0 * t) * math.sin(2.0 * math.pi * 1.5 * t)
        s = (crisp_hi[i] * 0.75 + ice_mid[i] * 0.34 + sparkle[i] * 0.28) * grain
        samples.append(s)
    write_wav(os.path.join(OUT_DIR, "edge_carve_loop.wav"), make_seamless_loop(samples, 0.25))


def gen_grind_marble_loop() -> None:
    rng = random.Random(403)
    dur_n = int(2.75 * SR)
    scrape = biquad_band_noise(dur_n, rng, 1200.0, 6200.0, periodic=True)
    stone_low = biquad_band_noise(dur_n, rng, 280.0, 1100.0, periodic=True)
    samples = []
    for i in range(dur_n):
        t = i / SR
        # Subtle harmonic marble resonance underneath clean stone scrape
        ring = 0.08 * math.sin(2.0 * math.pi * 540.0 * t) + 0.05 * math.sin(2.0 * math.pi * 920.0 * t)
        rough = 0.85 + 0.15 * math.sin(2.0 * math.pi * 14.0 * t)
        samples.append((scrape[i] * 0.72 + stone_low[i] * 0.38) * rough + ring * abs(stone_low[i]) * 2.0)
    write_wav(os.path.join(OUT_DIR, "grind_marble_loop.wav"), make_seamless_loop(samples, 0.25))


def gen_double_jump_whoosh() -> None:
    rng = random.Random(404)
    n = int(0.38 * SR)
    wind = biquad_band_noise(n, rng, 650.0, 4800.0)
    samples = []
    phase = 0.0
    for i in range(n):
        u = i / float(n)
        env = math.sin(min(1.0, u / 0.24) * math.pi * 0.5) * math.exp(-3.4 * max(0.0, u - 0.18))
        freq = 320.0 + 980.0 * (u ** 1.35)
        phase += 2.0 * math.pi * freq / SR
        tone = math.sin(phase) * 0.16 * math.exp(-5.0 * max(0.0, u - 0.10))
        samples.append((wind[i] * 0.90 + tone) * env)
    write_wav(os.path.join(OUT_DIR, "double_jump_whoosh.wav"), samples)


def gen_land_snow_thud() -> None:
    rng = random.Random(405)
    n = int(0.34 * SR)
    puff = biquad_band_noise(n, rng, 280.0, 2600.0)
    samples = []
    phase = 0.0
    for i in range(n):
        u = i / float(n)
        thud_env = math.exp(-16.0 * u) * (1.0 - math.exp(-140.0 * u))
        puff_env = math.exp(-7.5 * u) * (1.0 - math.exp(-60.0 * u))
        freq = 128.0 * math.exp(-3.2 * u) + 38.0
        phase += 2.0 * math.pi * freq / SR
        thud = math.sin(phase) * 0.95 * thud_env
        samples.append(thud + puff[i] * 0.65 * puff_env)
    write_wav(os.path.join(OUT_DIR, "land_snow_thud.wav"), samples)


if __name__ == "__main__":
    gen_snow_glide_loop()
    gen_edge_carve_loop()
    gen_grind_marble_loop()
    gen_double_jump_whoosh()
    gen_land_snow_thud()
