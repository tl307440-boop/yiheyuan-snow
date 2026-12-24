"""Fill pink/gray UV gutters from neighbouring plumage and bake a feather normal."""
from __future__ import annotations

from collections import deque
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(r"D:\godot\颐和园\assets\models\creatures")
SRC = ROOT / "city_pigeon_diffuse.jpg"
OUT_DIFF = ROOT / "city_pigeon_diffuse_gutter.png"
OUT_NOR = ROOT / "city_pigeon_normal_gutter.png"


def gutter_mask(rgb: np.ndarray) -> np.ndarray:
    r = rgb[:, :, 0].astype(np.int16)
    g = rgb[:, :, 1].astype(np.int16)
    b = rgb[:, :, 2].astype(np.int16)
    pink = (r > 97) & (r > (g * 1.12)) & (r > (b * 1.10)) & ((r - np.maximum(g, b)) > 15)
    mx = np.maximum(np.maximum(r, g), b)
    mn = np.minimum(np.minimum(r, g), b)
    # Dark atlas gutters are flat gray blocks. Keep textured dark feathers.
    gray_block = (mx < 52) & ((mx - mn) < 14)
    return pink | gray_block


def dilate_fill(rgb: np.ndarray, mask: np.ndarray) -> np.ndarray:
    filled = rgb.copy()
    remaining = mask.copy()
    h, w = remaining.shape
    q: deque[tuple[int, int]] = deque()
    ys, xs = np.where(~remaining)
    for y, x in zip(ys.tolist(), xs.tolist()):
        q.append((int(x), int(y)))
    filled_n = 0
    while q:
        x, y = q.popleft()
        col = filled[y, x]
        for nx, ny in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)):
            if nx < 0 or ny < 0 or nx >= w or ny >= h:
                continue
            if not remaining[ny, nx]:
                continue
            remaining[ny, nx] = False
            filled[ny, nx] = col
            filled_n += 1
            q.append((nx, ny))
    print(f"FILLED {filled_n} leftover={int(remaining.sum())}", flush=True)
    if remaining.any():
        filled[remaining] = np.array([96, 108, 120], dtype=np.uint8)
    return filled


def bake_normal(rgb: np.ndarray) -> np.ndarray:
    luma = rgb[:, :, 0] * 0.299 + rgb[:, :, 1] * 0.587 + rgb[:, :, 2] * 0.114
    lx = np.zeros_like(luma)
    ly = np.zeros_like(luma)
    lx[:, 1:-1] = (luma[:, 2:] - luma[:, :-2]) / 255.0
    ly[1:-1, :] = (luma[2:, :] - luma[:-2, :]) / 255.0
    h, w = luma.shape
    yy, xx = np.mgrid[0:h, 0:w]
    vane = np.sin(xx * 0.37 + yy * 0.11 + (luma / 255.0) * 8.0) * 0.10
    nx = np.clip(-lx * 2.8 + vane, -1.0, 1.0)
    ny = np.clip(-ly * 2.8, -1.0, 1.0)
    nz = np.sqrt(np.clip(1.0 - nx * nx * 0.50 - ny * ny * 0.50, 0.12, 1.0))
    out = np.zeros_like(rgb)
    out[:, :, 0] = ((nx * 0.5 + 0.5) * 255.0).astype(np.uint8)
    out[:, :, 1] = ((ny * 0.5 + 0.5) * 255.0).astype(np.uint8)
    out[:, :, 2] = ((nz * 0.5 + 0.5) * 255.0).astype(np.uint8)
    return out


def main() -> None:
    src = np.array(Image.open(SRC).convert("RGB"))
    mask = gutter_mask(src)
    print(f"SRC {src.shape[1]}x{src.shape[0]} gutters={int(mask.sum())}", flush=True)
    filled = dilate_fill(src, mask)
    Image.fromarray(filled, "RGB").save(OUT_DIFF)
    Image.fromarray(bake_normal(filled), "RGB").save(OUT_NOR)
    print(f"WROTE {OUT_DIFF}", flush=True)
    print(f"WROTE {OUT_NOR}", flush=True)


if __name__ == "__main__":
    main()
