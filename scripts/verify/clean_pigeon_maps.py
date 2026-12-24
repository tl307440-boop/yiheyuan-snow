from PIL import Image
import math
import os

ROOT = r"D:\godot\颐和园\assets\models\creatures"
src = os.path.join(ROOT, "city_pigeon_diffuse.jpg")
img = Image.open(src).convert("RGB")
w, h = img.size
px = img.load()


def is_gutter(c):
    r, g, b = c
    pink = r > 88 and r > g * 1.08 and r > b * 1.06 and (r - max(g, b)) > 8
    hole = r < 18 and g < 18 and b < 18
    return pink or hole


filled = img.copy()
fp = filled.load()
known = [[not is_gutter(px[x, y]) for x in range(w)] for y in range(h)]
for _pass in range(16):
    updates = []
    for y in range(h):
        for x in range(w):
            if known[y][x]:
                continue
            acc = [0, 0, 0]
            n = 0
            for oy in (-1, 0, 1):
                sy = y + oy
                if sy < 0 or sy >= h:
                    continue
                for ox in (-1, 0, 1):
                    sx = x + ox
                    if sx < 0 or sx >= w or (ox == 0 and oy == 0) or not known[sy][sx]:
                        continue
                    c = fp[sx, sy]
                    acc[0] += c[0]
                    acc[1] += c[1]
                    acc[2] += c[2]
                    n += 1
            if n > 0:
                updates.append((x, y, (acc[0] // n, acc[1] // n, acc[2] // n)))
    if not updates:
        break
    for x, y, c in updates:
        fp[x, y] = c
        known[y][x] = True

for y in range(h):
    for x in range(w):
        if not known[y][x]:
            fp[x, y] = (92, 104, 118)

clean_path = os.path.join(ROOT, "city_pigeon_diffuse_clean.png")
filled.save(clean_path)


def luma(c):
    return (c[0] * 0.299 + c[1] * 0.587 + c[2] * 0.114) / 255.0


src_n_path = os.path.join(ROOT, "city_pigeon_normal.jpg")
src_n = Image.open(src_n_path).convert("RGB") if os.path.exists(src_n_path) else None
if src_n is not None and src_n.size != (w, h):
    src_n = src_n.resize((w, h), Image.Resampling.BILINEAR)
nimg = Image.new("RGB", (w, h))
npix = nimg.load()
sp = src_n.load() if src_n is not None else None
for y in range(h):
    for x in range(w):
        l = luma(fp[x, y])
        lx = luma(fp[min(w - 1, x + 1), y]) - luma(fp[max(0, x - 1), y])
        ly = luma(fp[x, min(h - 1, y + 1)]) - luma(fp[x, max(0, y - 1)])
        vane = math.sin(x * 0.41 + y * 0.13 + l * 7.2) * 0.08
        nx = max(-1.0, min(1.0, -lx * 3.4 + vane))
        ny = max(-1.0, min(1.0, -ly * 3.4))
        if sp is not None:
            sr, sg, sb = sp[x, y]
            nx = nx * 0.42 + ((sr / 255.0) * 2.0 - 1.0) * 0.58
            ny = ny * 0.42 + ((sg / 255.0) * 2.0 - 1.0) * 0.58
        nz = math.sqrt(max(0.08, 1.0 - nx * nx * 0.62 - ny * ny * 0.62))
        npix[x, y] = (
            int((nx * 0.5 + 0.5) * 255),
            int((ny * 0.5 + 0.5) * 255),
            int((nz * 0.5 + 0.5) * 255),
        )
n_path = os.path.join(ROOT, "city_pigeon_normal_feather.png")
nimg.save(n_path)
print("WROTE", clean_path)
print("WROTE", n_path)
