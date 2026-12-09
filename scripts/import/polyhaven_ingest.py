#!/usr/bin/env python3
"""Pull a Poly Haven model at 1k and report what it costs, so the pipeline can decimate it to the
project's ceiling. 6.1's ingest step, used by 6.2.

    python3 scripts/import/polyhaven_ingest.py <asset id> [<asset id> ...]

Downloads the .gltf, its .bin and the textures it names into /tmp/ingest/<id>/, and prints the
triangle count, the materials and the texture pixels, which is what the ceiling and the size check
are decided on. Poly Haven is CC0; the credit line still goes in CREDITS.md with the source URL.
"""
import json
import os
import struct
import subprocess
import sys
import urllib.request

API = "https://api.polyhaven.com/files/"
OUT = "/tmp/ingest"


UA = "mashwar-asset-pipeline/1.0 (+CC0 ingest)"


def get(url: str) -> bytes:
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=90) as r:
        return r.read()


def fetch(asset: str) -> dict:
    files = json.loads(get(API + asset))
    root = os.path.join(OUT, asset)
    os.makedirs(os.path.join(root, "textures"), exist_ok=True)
    gltf_url = files["gltf"]["1k"]["gltf"]["url"]
    name = gltf_url.rsplit("/", 1)[-1]
    prefix = name[:-len("_1k.gltf")]
    path = os.path.join(root, name)
    with open(path, "wb") as f:
        f.write(get(gltf_url))
    doc = json.load(open(path))
    for buf in doc.get("buffers", []):
        if buf.get("uri") and not buf["uri"].startswith("data:"):
            with open(os.path.join(root, buf["uri"]), "wb") as f:
                f.write(get(gltf_url.rsplit("/", 1)[0] + "/" + buf["uri"]))
    # The texture files sit under a per-slot path in the files API, not beside the gltf.
    wanted = {}
    for image in doc.get("images", []):
        wanted[os.path.basename(image["uri"])] = image["uri"]
    slots = {"diff": "Diffuse", "nor_gl": "nor_gl", "arm": "arm", "nor_dx": "nor_dx",
             "rough": "Rough", "metal": "Metal", "ao": "AO", "opacity": "opacity",
             "disp": "Displacement"}
    for base, rel in wanted.items():
        slot = next((v for k, v in slots.items() if "_%s_1k" % k in base), None)
        url = files.get(slot, {}).get("1k", {}).get("jpg", {}).get("url") if slot else None
        if not url:
            return {"asset": asset, "error": "no 1k jpg for %s" % base}
        url = url.replace(asset, prefix)
        dest = os.path.join(root, rel)
        os.makedirs(os.path.dirname(dest), exist_ok=True)
        with open(dest, "wb") as f:
            f.write(get(url))
    tri = 0
    for mesh in doc.get("meshes", []):
        for prim in mesh["primitives"]:
            if "indices" in prim:
                tri += doc["accessors"][prim["indices"]]["count"] // 3
            else:
                tri += doc["accessors"][prim["attributes"]["POSITION"]]["count"] // 3
    textures = []
    for image in doc.get("images", []):
        textures.append(image["uri"])
    return {"asset": asset, "gltf": path, "triangles": tri,
            "materials": len(doc.get("materials", [])), "textures": len(textures)}


def count_glb(path: str) -> tuple:
    data = open(path, "rb").read()
    off, tri, imgs = 12, 0, 0
    while off < len(data):
        clen, ctype = struct.unpack("<II", data[off:off + 8])
        off += 8
        chunk = data[off:off + clen]
        off += clen
        if ctype == 0x4E4F534A:
            j = json.loads(chunk.decode("utf-8"))
            for m in j.get("meshes", []):
                for p in m["primitives"]:
                    if "indices" in p:
                        tri += j["accessors"][p["indices"]]["count"] // 3
                    else:
                        tri += j["accessors"][p["attributes"]["POSITION"]]["count"] // 3
            imgs = len(j.get("images", []))
    return tri, imgs


if __name__ == "__main__":
    for asset in sys.argv[1:]:
        try:
            print(json.dumps(fetch(asset)))
        except Exception as exc:                     # noqa: BLE001 - report and carry on
            print(json.dumps({"asset": asset, "error": str(exc)}))
