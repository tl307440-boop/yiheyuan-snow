import json
import struct
from pathlib import Path

def inspect(path):
    data = Path(path).read_bytes()
    print("FILE", path, "bytes", len(data), "magic", data[:4])
    if data[:4] != b"glTF":
        print(data[:200])
        return
    length = struct.unpack_from("<I", data, 8)[0]
    off = 12
    js = None
    blob = b""
    while off < length:
        clen, ctype = struct.unpack_from("<I4s", data, off)
        off += 8
        chunk = data[off:off+clen]
        off += clen
        if ctype == b"JSON":
            js = json.loads(chunk.decode("utf-8"))
        elif ctype == b"BIN\x00":
            blob = chunk
    print(" meshes", len(js.get("meshes", [])), "materials", len(js.get("materials", [])), "images", len(js.get("images", [])), "nodes", len(js.get("nodes", [])))
    print(" accessors", len(js.get("accessors", [])))
    for i, m in enumerate(js.get("meshes", [])):
        prims = m.get("primitives", [])
        print("  mesh", i, m.get("name"), "prims", len(prims))
        for p in prims:
            attrs = p.get("attributes", {})
            pos = js["accessors"][attrs["POSITION"]]
            print("    verts", pos.get("count"), "min", pos.get("min"), "max", pos.get("max"), "mat", p.get("material"), "attrs", list(attrs))
    for i, mat in enumerate(js.get("materials", [])):
        print("  mat", i, mat.get("name"), json.dumps(mat.get("pbrMetallicRoughness", {}))[:300], "normal", mat.get("normalTexture"))
    for i, im in enumerate(js.get("images", [])):
        print("  img", i, im.get("mimeType"), im.get("name"), "bv", im.get("bufferView"), "uri", im.get("uri"))
        if "bufferView" in im and blob:
            bv = js["bufferViews"][im["bufferView"]]
            print("    imgbytes", bv.get("byteLength"))

inspect(r"D:\godot\颐和园\assets\models\creatures\_candidates\innerscene_urban_pigeon.glb")
inspect(r"D:\godot\颐和园\assets\models\creatures\city_pigeon.glb")
inspect(r"D:\godot\颐和园\assets\models\props\street_skateboard.glb")
