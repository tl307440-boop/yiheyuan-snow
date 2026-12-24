import json
import struct
from pathlib import Path


def extract(glb: str, outdir: str) -> None:
    data = Path(glb).read_bytes()
    clen, _ctype = struct.unpack_from("<I4s", data, 12)
    js = json.loads(data[20 : 20 + clen])
    bin_off = 20 + clen
    blen, _btype = struct.unpack_from("<I4s", data, bin_off)
    blob = data[bin_off + 8 : bin_off + 8 + blen]
    Path(outdir).mkdir(parents=True, exist_ok=True)
    views = js.get("bufferViews", [])
    print("FILE", glb, "images", js.get("images"), "materials", js.get("materials"))
    print("meshes", len(js.get("meshes", [])), "skins", len(js.get("skins", [])), "anims", [a.get("name") for a in js.get("animations", [])])
    for i, img in enumerate(js.get("images", [])):
        if "bufferView" not in img:
            print("image", i, "uri", img.get("uri"))
            continue
        bv = views[img["bufferView"]]
        start = bv.get("byteOffset", 0)
        chunk = blob[start : start + bv["byteLength"]]
        name = img.get("name", f"img{i}")
        mime = img.get("mimeType", "")
        ext = "jpg" if "jpeg" in mime else "png"
        path = Path(outdir) / f"{name}.{ext}"
        path.write_bytes(chunk)
        print("WROTE", path, len(chunk), chunk[:8])


if __name__ == "__main__":
    root = Path(r"d:\godot\颐和园")
    extract(str(root / "assets/models/creatures/city_pigeon.glb"), str(root / "assets/models/creatures/_extract_pigeon"))
    extract(str(root / "assets/models/creatures/_candidates/city_pigeon_redownload.glb"), str(root / "assets/models/creatures/_extract_pigeon_re"))
    extract(str(root / "assets/models/creatures/_candidates/innerscene_urban_pigeon.glb"), str(root / "assets/models/creatures/_extract_inner"))
    extract(str(root / "assets/models/props/street_skateboard.glb"), str(root / "assets/models/props/_extract_board"))
