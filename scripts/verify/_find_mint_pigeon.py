import re
import urllib.request

html = urllib.request.urlopen("https://mint.gg/free-3d-models/city-pigeon", timeout=30).read().decode("utf-8", "replace")
print("len", len(html))
for pat in [r"https?://[^\"']+\.glb", r"/[^\"']+\.glb", r"download[^\"']{0,80}"]:
    found = re.findall(pat, html, flags=re.I)
    print("PAT", pat, "n=", len(found))
    for item in found[:20]:
        print(" ", item[:200])
for m in re.findall(r'href="([^"]+)"', html):
    low = m.lower()
    if "glb" in low or "download" in low or "city-pigeon" in low or "cdn" in low:
        print("href", m)
