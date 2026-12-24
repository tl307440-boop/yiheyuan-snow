import json
import struct
from pathlib import Path
import io

try:
    from PIL import Image
except ImportError:
    Image = None

glb = Path(r"D:\godot\颐和园\assets\models\creatures\city_pigeon.glb")
outdir = Path(r"D:\godot\颐和园\screenshots\realism\_pigeon_extract")
outdir.mkdir(parents=True, exist_ok=True)

data = glb.read_bytes()
length = struct.unpack_from("<I", data, 8)[0]
off = 12
js = None
blob = None
while off < length:
    clen, ctype = struct.unpack_from("<I4s", data, off)
    off += 8
    chunk = data[off : off + clen]
    off += clen
    if ctype == b"JSON":
        js = json.loads(chunk.decode("utf-8"))
    elif ctype == b"BIN\x00":
        blob = chunk

for i, im in enumerate(js.get("images", [])):
    bv = js["bufferViews"][im["bufferView"]]
    start = bv.get("byteOffset", 0)
    raw = blob[start : start + bv["byteLength"]]
    name = im.get("name", "img")
    path = outdir / f"{i}_{name}.jpg"
    path.write_bytes(raw)
    print("wrote", path, len(raw))
    if Image is not None:
        img = Image.open(io.BytesIO(raw))
        print(" ", img.size, img.mode)
        img.save(outdir / f"{i}_{name}_preview.png")
