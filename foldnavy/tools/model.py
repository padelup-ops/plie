#!/usr/bin/env python3
"""FOLDNAVY : prépare le modèle 3D de l'iPhone Duo que montre l'accueil de l'écran extérieur.

    python3 foldnavy/tools/model.py [duo.glb] [sortie.glb]

Le modèle articulé (duo.glb) n'est pas dans main : il vit dans la branche ci-foldboard-video-src. Sans argument, ce
script va l'y chercher et écrit foldnavy/Web/models/duo.glb, que l'app embarque et qui n'est pas suivi par git.

Le fichier d'origine contient trois fois le téléphone (écrans d'origine, écrans éteints, écrans à remplacer) et les
images de ses écrans. L'accueil dessine ses propres écrans : on ne garde que la troisième version, sans ces images,
soit 3 Mo au lieu de 12. Rien d'autre n'est touché (formes, matières, articulation).
"""

import json
import pathlib
import struct
import subprocess
import sys

BRANCH = "ci-foldboard-video-src"
KEEP_ROOT = "Armature_screen"          # la version dont on remplace les écrans
KEEP_ANIMATION = "ArmatureAction_screen"
HERE = pathlib.Path(__file__).resolve().parent


def source(path):
    if path:
        return pathlib.Path(path).read_bytes()
    repo = HERE.parents[1]
    subprocess.run(["git", "fetch", "-q", "--depth", "1", "origin", BRANCH], cwd=repo, check=True)
    return subprocess.run(["git", "show", "FETCH_HEAD:duo.glb"], cwd=repo, check=True, capture_output=True).stdout


def read(blob):
    magic, version, _ = struct.unpack("<4sII", blob[:12])
    if magic != b"glTF" or version != 2:
        raise SystemExit("Ce fichier n'est pas un modèle glTF 2 binaire.")
    size, kind = struct.unpack("<I4s", blob[12:20])
    doc = json.loads(blob[20:20 + size])
    at = 20 + size
    size, kind = struct.unpack("<I4s", blob[at:at + 8])
    return doc, blob[at + 8:at + 8 + size]


def trim(doc, data):
    nodes = doc["nodes"]
    scene = doc["scenes"][doc.get("scene", 0)]
    scene["nodes"] = [n for n in scene["nodes"] if nodes[n].get("name") == KEEP_ROOT]
    if not scene["nodes"]:
        raise SystemExit("Le modèle n'a pas de version « " + KEEP_ROOT + " ».")
    doc["scenes"] = [scene]
    doc["scene"] = 0
    doc["animations"] = [a for a in doc.get("animations", []) if a.get("name") == KEEP_ANIMATION]
    for material in doc["materials"]:       # les écrans : leur image vient de l'app
        if "screen" in material.get("name", ""):
            material.pop("emissiveTexture", None)

    # Ce qui sert encore, en partant de la scène.
    used = {k: [] for k in ("nodes", "meshes", "skins", "materials", "textures", "images", "samplers", "accessors", "bufferViews")}

    def use(kind, index):
        if index is None:
            return
        if index not in used[kind]:
            used[kind].append(index)
            visit[kind](doc[kind][index])

    def texture_of(holder):
        for value in holder.values():
            if isinstance(value, dict):
                if "index" in value and len(value) <= 4 and all(k in ("index", "texCoord", "scale", "strength", "extensions") for k in value):
                    use("textures", value["index"])
                else:
                    texture_of(value)

    visit = {
        "nodes": lambda n: ([use("nodes", c) for c in n.get("children", [])], use("meshes", n.get("mesh")), use("skins", n.get("skin"))),
        "meshes": lambda m: [([use("accessors", a) for a in p["attributes"].values()], use("accessors", p.get("indices")),
                              use("materials", p.get("material")),
                              [use("accessors", a) for t in p.get("targets", []) for a in t.values()]) for p in m["primitives"]],
        "skins": lambda s: ([use("nodes", j) for j in s["joints"]], use("nodes", s.get("skeleton")), use("accessors", s.get("inverseBindMatrices"))),
        "materials": texture_of,
        "textures": lambda t: (use("images", t.get("source")), use("samplers", t.get("sampler"))),
        "images": lambda i: use("bufferViews", i.get("bufferView")),
        "samplers": lambda s: None,
        "accessors": lambda a: use("bufferViews", a.get("bufferView")),
        "bufferViews": lambda v: None,
    }
    for n in scene["nodes"]:
        use("nodes", n)
    for animation in doc["animations"]:
        for channel in animation["channels"]:
            use("nodes", channel["target"].get("node"))
        for sampler in animation["samplers"]:
            use("accessors", sampler["input"])
            use("accessors", sampler["output"])

    # Nouvelle numérotation, dans l'ordre d'origine.
    new = {kind: {old: i for i, old in enumerate(sorted(indices))} for kind, indices in used.items()}

    def retexture(holder):
        for value in holder.values():
            if isinstance(value, dict):
                if "index" in value and value["index"] in new["textures"] and all(k in ("index", "texCoord", "scale", "strength", "extensions") for k in value):
                    value["index"] = new["textures"][value["index"]]
                else:
                    retexture(value)

    for n in (doc["nodes"][i] for i in used["nodes"]):
        if "children" in n: n["children"] = [new["nodes"][c] for c in n["children"]]
        if "mesh" in n: n["mesh"] = new["meshes"][n["mesh"]]
        if "skin" in n: n["skin"] = new["skins"][n["skin"]]
    for m in (doc["meshes"][i] for i in used["meshes"]):
        for p in m["primitives"]:
            p["attributes"] = {k: new["accessors"][a] for k, a in p["attributes"].items()}
            if "indices" in p: p["indices"] = new["accessors"][p["indices"]]
            if "material" in p: p["material"] = new["materials"][p["material"]]
    for s in (doc["skins"][i] for i in used["skins"]):
        s["joints"] = [new["nodes"][j] for j in s["joints"]]
        if "skeleton" in s: s["skeleton"] = new["nodes"][s["skeleton"]]
        if "inverseBindMatrices" in s: s["inverseBindMatrices"] = new["accessors"][s["inverseBindMatrices"]]
    for material in (doc["materials"][i] for i in used["materials"]):
        retexture(material)
    for t in (doc["textures"][i] for i in used["textures"]):
        if "source" in t: t["source"] = new["images"][t["source"]]
        if "sampler" in t: t["sampler"] = new["samplers"][t["sampler"]]
    for animation in doc["animations"]:
        for channel in animation["channels"]:
            channel["target"]["node"] = new["nodes"][channel["target"]["node"]]
        for sampler in animation["samplers"]:
            sampler["input"] = new["accessors"][sampler["input"]]
            sampler["output"] = new["accessors"][sampler["output"]]
    scene["nodes"] = [new["nodes"][n] for n in scene["nodes"]]

    # Les données, recopiées bout à bout.
    out = bytearray()
    views = []
    for old in sorted(used["bufferViews"]):
        view = dict(doc["bufferViews"][old])
        start = view.get("byteOffset", 0)
        while len(out) % 4:
            out.append(0)
        view["byteOffset"] = len(out)
        view["buffer"] = 0
        out += data[start:start + view["byteLength"]]
        views.append(view)
    while len(out) % 4:
        out.append(0)
    for a in (doc["accessors"][i] for i in used["accessors"]):
        if "bufferView" in a: a["bufferView"] = new["bufferViews"][a["bufferView"]]
    for image in (doc["images"][i] for i in used["images"]):
        if "bufferView" in image: image["bufferView"] = new["bufferViews"][image["bufferView"]]
    for kind in used:
        if kind == "bufferViews":
            doc[kind] = views
        elif kind in doc:
            doc[kind] = [doc[kind][i] for i in sorted(used[kind])]
            if not doc[kind]: del doc[kind]
    doc["buffers"] = [{"byteLength": len(out)}]
    return doc, bytes(out)


def write(doc, data, path):
    text = json.dumps(doc, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    total = 12 + 8 + len(text) + 8 + len(data)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(struct.pack("<4sII", b"glTF", 2, total) + struct.pack("<I4s", len(text), b"JSON") + text
                     + struct.pack("<I4s", len(data), b"BIN\0") + data)
    return total


if __name__ == "__main__":
    args = sys.argv[1:]
    blob = source(args[0] if args else None)
    target = pathlib.Path(args[1]) if len(args) > 1 else HERE.parent / "Web" / "models" / "duo.glb"
    doc, data = trim(*read(blob))
    size = write(doc, data, target)
    print("MODELE  %s : %.1f Mo (origine %.1f Mo), %d formes, %d images" % (target.name, size / 1e6, len(blob) / 1e6, len(doc["meshes"]), len(doc.get("images", []))))
