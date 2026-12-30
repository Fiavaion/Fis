#!/usr/bin/env python3
"""Builds the starter content that ships inside the app, in App/Fis/Starter/:

  Models/<id>.glb, Models/<id>.png   13 models with redistributable licences
                                     (CC0, or CC-BY with credit), and thumbnails
  Templates/<id>.arhunt              three starting points: a treasure hunt, an
                                     art installation, a product at true scale
  catalogue.json                     what the app lists, with each credit

Models come from Poly Haven (every asset CC0) and the Khronos glTF sample set
(per-model licences, checked in its metadata). Poly Haven models are glTF with
separate textures; they are packed here into one GLB each, unchanged
otherwise. Every packed GLB is checked against a pinned SHA-256, so a changed
upstream file stops the build instead of slipping in. Downloads are untrusted
data: hashed and parsed, never executed.

Template media other than the models (chime, bell, video, poster) is copied
from the two demo bundles in this folder, which are generated and CC0. Marker
images use the MarkerPattern port in make_sample.py.

    python3 -I Samples/make_starter_content.py
    swift run fis validate App/Fis/Starter/Templates/treasure-hunt.arhunt
"""

import hashlib
import json
import os
import shutil
import struct
import subprocess
import sys
import tempfile
import urllib.request
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)  # python3 -I does not put the script directory on the path
import make_sample as ms  # noqa: E402  (marker_png, MarkerPattern port)

OUT = os.path.join(HERE, "..", "App", "Fis", "Starter")
UA = {"User-Agent": "fis-starter-content-build"}
POLYHAVEN = "https://polyhaven.com/a/"
KHRONOS = "https://raw.githubusercontent.com/KhronosGroup/glTF-Sample-Assets/main/Models/"
CC0, CCBY = "CC0-1.0", "CC-BY-4.0"

# id, Poly Haven asset or Khronos model, name, category, alt text, pinned GLB SHA-256.
# Categories: hunt, art, product, animated.
MODELS = [
    ("pocket-watch", "ph:vintage_pocket_watch", "Pocket watch", "hunt",
     "A brass pocket watch with a white face, about 8 centimetres across.",
     "ae7bf44ad0033066c9e34240cac5eb792d40ccfa83e574e8bbdeb85ff9f2b0ef"),
    ("rubber-duck", "ph:rubber_duck_toy", "Rubber duck", "hunt",
     "A yellow rubber duck with an orange beak, about 30 centimetres long.",
     "d88aae938b8619fb1c18c55488461759aefa9cfba9faa3d2fe3b8c0942b7e35b"),
    ("apple", "ph:food_apple_01", "Apple", "hunt",
     "A red and yellow apple, life size.",
     "28b29cef98e0668a78db890860c7c2a1b6933187280b17fee40e8258839670f5"),
    ("lantern", "ph:wooden_lantern_01", "Wooden lantern", "hunt",
     "A wooden lantern with glass panes and a carry handle, about half a metre tall.",
     "68d5c8d9fabfcf83092850a4e52d7a638e58ea83b6f71b8de5cbd71816b67b97"),
    ("crate", "ph:wooden_crate_01", "Wooden crate", "hunt",
     "A worn wooden chest with metal handles, about 80 centimetres long.",
     "7708c30c6839976fd3394285827d570f0300e002e96f628ebd15c7380d8e58e0"),
    ("marble-bust", "ph:marble_bust_01", "Marble bust", "art",
     "A white marble bust of a man, about half a metre tall.",
     "77f1ecf2a3d3e4ed31b0a9c9c07c31d02093f735ced6216b64369fadb8ad478d"),
    ("bronze-whale", "ph:bronze_whale_statue", "Bronze whale", "art",
     "A bronze statue of a whale diving, its tail raised, on a base, about 1.4 metres tall.",
     "59df8bb66a74f9ac5af7997cffdc13008788084018dc6e20ab7d9ca8904abc92"),
    ("horse-statue", "ph:horse_statue_01", "Horse statue", "art",
     "A small white statue of a rearing horse on a round base, about 22 centimetres long.",
     "c75ff7be760928cadd7380073f3a2aa753ebcebff72aeb842771e9c974d1594e"),
    ("ceramic-vase", "ph:ceramic_vase_01", "Ceramic vase", "art",
     "A tall glazed ceramic vase, about 40 centimetres high.",
     "87084135ff033291b7f2958d00e5a4f963706d393eed1b2039a8712ed7de2f71"),
    ("lounge-chair", "ph:mid_century_lounge_chair", "Lounge chair", "product",
     "A mid-century lounge chair in wood and leather, at its real size.",
     "0758be30dd704bd61d2e3d1d3005048aee8247df05b135b2942a0d0fefaef8e1"),
    ("painted-chair", "ph:painted_wooden_chair_01", "Painted chair", "product",
     "A simple painted wooden chair, at its real size.",
     "f2eee6c67258e58addfc438e9928250c54a3983087a1f0bdae0149f13e23cc0d"),
    ("video-camera", "ph:vintage_video_camera", "Video camera", "product",
     "A vintage handheld video camera, about 15 centimetres long.",
     "66b2c57f2df34f32869176d6de6920a4c9d9207b41e4290121e8feebd9fa91da"),
    ("fox", "kh:Fox", "Fox", "animated",
     "A low-poly orange fox that walks on the spot, about 45 centimetres long.",
     "932bfb2465a4c3645e7e5b6cd59130168a96269c1de6a3827d80a68491a0ff94"),
]

# The Khronos Fox is modelled in centimetres; this scale gives its real size.
ROOT_SCALE = {"fox": 0.003}

# Material refinements the on-device loader ignores. Removing them leaves the
# base PBR material, which is what the app draws anyway, and keeps the import
# review free of "may look wrong" warnings. Must match GLBInspector's list.
DROPPED_EXTENSIONS = {"KHR_materials_ior", "KHR_materials_specular"}

# What was changed, for the CC-BY credit.
CHANGES = {"Fox": "Changed: scaled to its real size; on import, Fís keeps one of its three animations."}


# --- Downloads ------------------------------------------------------------------

def fetch(url):
    req = urllib.request.Request(url, headers=UA)
    with urllib.request.urlopen(req, timeout=120) as r:
        return r.read()


def fetch_json(url):
    return json.loads(fetch(url))


# --- glTF -> GLB packer -------------------------------------------------------------

def pad(b, fill):
    return b + fill * (-len(b) % 4)


def to_glb(gltf, files, root_scale=None):
    """gltf: parsed JSON; files: {uri: bytes}. Moves every buffer and image
    into one binary chunk. root_scale wraps the scene's roots in a scaled node."""
    j = json.loads(json.dumps(gltf))
    blob = bytearray()
    offsets = []
    for buf in j.get("buffers", []):
        data = files[buf["uri"]] if "uri" in buf else b""
        offsets.append(len(blob))
        blob += pad(data, b"\0")
    for bv in j.get("bufferViews", []):
        bv["byteOffset"] = bv.get("byteOffset", 0) + offsets[bv.get("buffer", 0)]
        bv["buffer"] = 0
    for img in j.get("images", []):
        if "uri" not in img:
            continue
        data = files[img.pop("uri")]
        img["mimeType"] = "image/png" if data[:8] == b"\x89PNG\r\n\x1a\n" else "image/jpeg"
        j["bufferViews"].append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(data)})
        img["bufferView"] = len(j["bufferViews"]) - 1
        blob += pad(data, b"\0")
    j["buffers"] = [{"byteLength": len(blob)}]
    dropped = set()
    for mat in j.get("materials", []):
        ext = mat.get("extensions", {})
        dropped |= DROPPED_EXTENSIONS & ext.keys()
        for e in DROPPED_EXTENSIONS:
            ext.pop(e, None)
        if "extensions" in mat and not ext:
            del mat["extensions"]
    for key in ("extensionsUsed", "extensionsRequired"):
        if key in j:
            j[key] = [e for e in j[key] if e not in DROPPED_EXTENSIONS]
            if not j[key]:
                del j[key]
    if root_scale:
        scene = j["scenes"][j.get("scene", 0)]
        j["nodes"].append({"name": "RealSize", "scale": [root_scale] * 3, "children": scene["nodes"]})
        scene["nodes"] = [len(j["nodes"]) - 1]
    return glb_bytes(j, bytes(blob)), sorted(dropped)


def glb_bytes(j, blob):
    js = pad(json.dumps(j, separators=(",", ":")).encode(), b" ")
    blob = pad(blob, b"\0")
    total = 12 + 8 + len(js) + 8 + len(blob)
    return (struct.pack("<4sII", b"glTF", 2, total) + struct.pack("<I4s", len(js), b"JSON") + js
            + struct.pack("<I4s", len(blob), b"BIN\0") + blob)


def read_glb(data):
    magic, version, _ = struct.unpack_from("<4sII", data)
    if magic != b"glTF" or version != 2:
        raise SystemExit("not a glTF 2.0 binary")
    jlen, _ = struct.unpack_from("<I4s", data, 12)
    j = json.loads(data[20:20 + jlen])
    blen, _ = struct.unpack_from("<I4s", data, 20 + jlen)
    return j, data[28 + jlen:28 + jlen + blen]


# --- Sources ------------------------------------------------------------------------

def polyhaven(asset):
    info = fetch_json(f"https://api.polyhaven.com/info/{asset}")
    g = fetch_json(f"https://api.polyhaven.com/files/{asset}")["gltf"]["1k"]["gltf"]
    gltf = json.loads(fetch(g["url"]))
    files = {}
    for uri, f in g["include"].items():
        data = fetch(f["url"])
        if hashlib.md5(data).hexdigest() != f["md5"]:
            raise SystemExit(f"{asset}/{uri}: download does not match Poly Haven's checksum")
        files[uri] = data
    thumb = fetch(f"https://cdn.polyhaven.com/asset_img/thumbs/{asset}.png?width=256&height=256")
    authors = ", ".join(info["authors"])
    credit = {"creator": authors, "source": f"Poly Haven, {info['name']} (packed as GLB)",
              "licence": CC0, "url": POLYHAVEN + asset,
              "notes": "Licence: https://creativecommons.org/publicdomain/zero/1.0/"}
    size = [round(d / 1000, 3) for d in info["dimensions"]]  # millimetres -> metres
    return gltf, files, thumb, credit, size


def khronos(model):
    meta = fetch_json(f"{KHRONOS}{model}/metadata.json")
    licences = {l.get("spdx") for l in meta["legal"]}
    if not licences <= {CC0, CCBY}:
        raise SystemExit(f"{model}: licence {licences} is not redistributable")
    glb = fetch(f"{KHRONOS}{model}/glTF-Binary/{model}.glb")
    gltf, blob = read_glb(glb)
    thumb = fetch(f"{KHRONOS}{model}/screenshot/screenshot.jpg")
    # CC-BY attribution: creators, copyright notices, licence links and changes.
    notices = "; ".join(f"© {l['year']} {l['artist']} ({l['what'].lower()}, {l['spdx']})" for l in meta["legal"])
    credit = {"creator": "; ".join(l["artist"] for l in meta["legal"]),
              "source": f"Khronos glTF-Sample-Assets, {model}. {notices}. {CHANGES.get(model, '')}".strip(),
              "licence": CCBY if CCBY in licences else CC0,
              "url": f"https://github.com/KhronosGroup/glTF-Sample-Assets/tree/main/Models/{model}",
              "notes": "Licences: " + ", ".join(sorted({l["licenseUrl"] for l in meta["legal"]}))}
    gltf["buffers"] = [{"uri": "blob.bin", "byteLength": len(blob)}]
    return gltf, {"blob.bin": blob}, thumb, credit, None


def png_thumbnail(data, workdir, name):
    """Thumbnails as 256 px PNG (sips ships with macOS)."""
    src = os.path.join(workdir, name + ".src")
    dst = os.path.join(workdir, name + ".png")
    with open(src, "wb") as f:
        f.write(data)
    subprocess.run(["sips", "-s", "format", "png", "-Z", "256", src, "--out", dst], check=True, capture_output=True)
    return open(dst, "rb").read()


def bounds_size(glb, scale=1.0):
    """Axis-aligned size of the meshes' POSITION accessors (ignores node
    transforms; only used to state the Fox's size)."""
    j, _ = read_glb(glb)
    lo, hi = [1e9] * 3, [-1e9] * 3
    for mesh in j["meshes"]:
        for p in mesh["primitives"]:
            a = j["accessors"][p["attributes"]["POSITION"]]
            lo = [min(x, y) for x, y in zip(lo, a["min"])]
            hi = [max(x, y) for x, y in zip(hi, a["max"])]
    return [round((h - l) * scale, 3) for l, h in zip(lo, hi)]


# --- Models ------------------------------------------------------------------------

def build_models(models_dir, workdir):
    os.makedirs(models_dir)
    catalogue, new_pins = [], {}
    for mid, src, name, category, alt, pin in MODELS:
        kind, ref = src.split(":", 1)
        gltf, files, thumb, credit, size = polyhaven(ref) if kind == "ph" else khronos(ref)
        glb, dropped = to_glb(gltf, files, ROOT_SCALE.get(mid))
        if dropped:
            credit["source"] += f"; removed {', '.join(dropped)}, which the app does not draw"
        digest = hashlib.sha256(glb).hexdigest()
        if pin and digest != pin:
            raise SystemExit(f"{mid}: packed GLB SHA-256 {digest} does not match the pinned {pin}")
        new_pins[mid] = digest
        with open(os.path.join(models_dir, f"{mid}.glb"), "wb") as f:
            f.write(glb)
        with open(os.path.join(models_dir, f"{mid}.png"), "wb") as f:
            f.write(png_thumbnail(thumb, workdir, mid))
        if size is None:
            size = bounds_size(glb, ROOT_SCALE.get(mid, 1.0))
        animated = bool(read_glb(glb)[0].get("animations"))
        catalogue.append({"id": mid, "name": name, "category": category, "file": f"Models/{mid}.glb",
                          "thumbnail": f"Models/{mid}.png", "animated": animated,
                          "sizeM": size, "altText": alt, "credit": credit})
        print(f"  {mid}: {len(glb) / 1e6:.2f} MB, {credit['licence']}")
    unpinned = {m: d for m, d in new_pins.items() if not next(x for x in MODELS if x[0] == m)[5]}
    if unpinned:
        print("Unpinned models (paste these SHA-256 values into MODELS):")
        for m, d in unpinned.items():
            print(f"  {m}: {d}")
    return catalogue


# --- Templates ---------------------------------------------------------------------

def ident(pos=(0, 0, 0), scale=1):
    return {"position": list(pos), "rotation": [0, 0, 0, 1], "scale": [scale] * 3}


def marker(aid, name):
    return {"id": aid, "tier": "image", "priority": 1, "imageFile": f"markers/{name}.png",
            "physicalWidthM": 0.18, "transform": ident()}


OWN = {"creator": "Fís contributors", "source": "Generated for the Fís demos", "licence": CC0}


def model_el(cat, mid, eid, marker_name, pos=(0, 0, 0), scale=1, **extra):
    m = cat[mid]
    el = {"id": eid, "name": m["name"], "kind": "model", "asset": f"assets/{mid}.glb",
          "transform": ident(pos, scale), "anchors": [marker(f"{eid}-marker", marker_name)],
          "label": {"title": m["name"], "altText": m["altText"]}, "credit": m["credit"]}
    el.update(extra)
    return el


def text_el(eid, name, text, marker_name, y, state=None, behaviours=None):
    el = {"id": eid, "name": name, "kind": "text", "text": text, "faceViewer": True,
          "transform": ident((0, y, 0), 0.5), "anchors": [marker(f"{eid}-marker", marker_name)],
          "behaviours": behaviours or [], "label": {"altText": text}}
    if state:
        el["state"] = state
    return el


def found_spin(eid, reveal, clues=(), sound="assets/chime.wav"):
    """Tap: spin with a sound and mark found, then show the next things. Clue
    texts are marked found as they appear, so finishing never waits on them."""
    return [{"id": f"{eid}-tap", "trigger": "tap", "retrigger": "never", "actions": [
        [{"type": "rotate", "degrees": 360, "duration": 1.5}, {"type": "playAudio", "asset": sound}],
        [{"type": "setState", "value": "found"}],
        [{"type": "setState", "target": t, "value": "visible"} for t in (*reveal, *clues)],
        [{"type": "setState", "target": t, "value": "found"} for t in clues],
    ]}]


def treasure_hunt(cat):
    hunt = ("treasure-1", "treasure-2", "treasure-3")
    els = [
        text_el("start", "Start here", "Treasure hunt: tap the watch to begin.", hunt[0], 0.35),
        model_el(cat, "pocket-watch", "watch", hunt[0], scale=2,
                 behaviours=found_spin("watch", ["duck"], clues=["start", "clue-1"])),
        text_el("clue-1", "Clue 1", "Well spotted. Next, find the second marker.", hunt[0], 0.5, state="hidden"),
        model_el(cat, "rubber-duck", "duck", hunt[1], state="hidden",
                 behaviours=found_spin("duck", ["apple"], clues=["clue-2"])),
        text_el("clue-2", "Clue 2", "Two found. The last one is at the third marker.", hunt[1], 0.5, state="hidden"),
        model_el(cat, "apple", "apple", hunt[2], scale=1.5, state="hidden",
                 behaviours=found_spin("apple", ["crate"], sound="assets/bell.wav")),
        model_el(cat, "crate", "crate", hunt[2], pos=(0.5, 0, 0), state="hidden",
                 behaviours=[{"id": "crate-tap", "trigger": "tap", "retrigger": "never", "actions": [
                     [{"type": "scale", "factor": 1.15, "duration": 0.3}, {"type": "playAudio", "asset": "assets/bell.wav"}],
                     [{"type": "scale", "factor": 1.0, "duration": 0.3}],
                     [{"type": "setState", "value": "found"}]]}]),
    ]
    return {
        "id": "template-treasure-hunt", "title": "Treasure Hunt",
        "completionMessage": "You found all the treasure.",
        "label": {"title": "Treasure Hunt", "medium": "Augmented reality: 3D models, sound, text, printed markers",
                  "statement": "A three-marker hunt. Tapping the watch shows the first clue and the duck at the second "
                               "marker; the duck shows the apple at the third; the apple shows the crate.\n\n"
                               "Print the three markers (Share and export > Make marker sheets), hide them, and change the clues "
                               "to point at your own hiding places.",
                  "altText": "A hunt for four objects, a watch, a duck, an apple and a crate, each found at a printed marker."},
        "elements": els,
    }, ["pocket-watch", "rubber-duck", "apple", "crate"], ["chime.wav", "bell.wav"], hunt


def art_installation(cat):
    art = ("art-sculpture", "art-screen")
    els = [
        model_el(cat, "marble-bust", "bust", art[0],
                 behaviours=[{"id": "bust-tap", "trigger": "tap", "retrigger": "afterComplete",
                              "actions": [[{"type": "rotate", "degrees": 360, "duration": 8}]]}]),
        text_el("statement", "Statement", "Thank you for staying. Replace this with your statement.", art[0], 0.7,
                state="hidden"),
        {"id": "hum", "name": "Room tone", "kind": "audio", "asset": "assets/bell.wav",
         "transform": ident((0, 0.3, 0)), "anchors": [marker("hum-marker", art[0])],
         "playback": {"loop": False, "speed": 1, "muted": False, "audioFalloffM": 2},
         "behaviours": [{"id": "hum-near", "trigger": "proximityEnter", "retrigger": "afterComplete",
                         "proximityM": 1.5, "actions": [[{"type": "playAudio"}], [{"type": "delay", "seconds": 4}]]}],
         "label": {"title": "Room tone", "medium": "Spatial sound",
                   "altText": "A low bell that sounds when you come within a metre and a half of the bust."},
         "credit": OWN},
        {"id": "screen", "name": "Video", "kind": "video", "asset": "assets/clip.mp4",
         "transform": ident((0, 0.02, 0), 0.45), "anchors": [marker("screen-marker", art[1])],
         "playback": {"loop": True, "muted": False, "speed": 1, "autoplay": True},
         "label": {"title": "Video", "medium": "Video, looping",
                   "altText": "A flat video panel with moving colour and a drifting white bar."},
         "credit": OWN},
        {"id": "poster", "name": "Image", "kind": "image", "asset": "assets/poster.png", "faceViewer": False,
         "transform": ident((0.45, 0.02, 0), 0.3), "anchors": [marker("poster-marker", art[1])],
         "label": {"title": "Image", "altText": "A square poster fading from navy to orange and yellow."},
         "credit": OWN},
    ]
    # Dwell on the bust: the statement appears.
    els[0]["behaviours"].append({"id": "bust-dwell", "trigger": "dwell", "retrigger": "never", "dwellS": 6,
                                 "proximityM": 2, "actions": [[{"type": "setState", "target": "statement",
                                                                "value": "visible"}]]})
    return {
        "id": "template-art-installation", "title": "Art Installation",
        "label": {"title": "Art Installation", "medium": "Augmented reality: sculpture, video, image, sound, text",
                  "statement": "Two printed markers: a plinth and a wall. A sculpture turns when tapped and, if you "
                               "stay with it for six seconds, shows a statement; a bell sounds as you approach. "
                               "On the wall, a looping video sits beside an image.\n\n"
                               "Replace the bust, video and image with your own work (Add > From Files), and "
                               "rewrite the statement.",
                  "altText": "An installation of a marble bust with a sound and a statement, and a video beside an image."},
        "elements": els,
    }, ["marble-bust"], ["bell.wav", "clip.mp4", "poster.png"], art


def product_true_scale(cat):
    prod = ("product-floor", "product-table")
    chair, painted, camera = cat["lounge-chair"], cat["painted-chair"], cat["video-camera"]

    def design(m):
        w, h, d = m["sizeM"]
        return {"widthM": w, "heightM": h, "depthM": d, "lockScale": True}

    def mm(m):
        return " × ".join(str(round(x * 1000)) for x in m["sizeM"]) + " mm"

    els = [
        model_el(cat, "lounge-chair", "chair", prod[0], designSize=design(chair),
                 variants=[{"id": "lounge", "name": "Lounge chair", "asset": "assets/lounge-chair.glb",
                            "note": "Iteration 1: low and wide."},
                           {"id": "painted", "name": "Painted chair", "asset": "assets/painted-chair.glb",
                            "note": "Iteration 2: upright and light."}],
                 behaviours=[{"id": "chair-tap", "trigger": "tap", "retrigger": "immediately",
                              "actions": [[{"type": "cycleVariant"}]]}]),
        model_el(cat, "video-camera", "camera", prod[1], designSize=design(camera),
                 behaviours=[{"id": "camera-tap", "trigger": "tap", "retrigger": "afterComplete",
                              "actions": [[{"type": "rotate", "degrees": 360, "duration": 3}]]}]),
        text_el("scale-note", "Scale note", "Shown at 1:1. Walk around it.", prod[1], 0.3),
    ]
    els[0]["label"].update({"medium": "Product study at 1:1, two iterations", "dimensions": mm(chair),
                            "statement": "Tap to compare iterations in place."})
    els[0]["credit"] = {**chair["credit"], "notes": f"Variant: {painted['name']}, {painted['credit']['creator']}, "
                                                    f"{painted['credit']['url']} ({painted['credit']['licence']})"}
    els[1]["label"].update({"medium": "Product study at 1:1", "dimensions": mm(camera)})
    return {
        "id": "template-product-true-scale", "title": "Product at True Scale",
        "label": {"title": "Product at True Scale", "medium": "Augmented reality: product models at 1:1",
                  "statement": "Two printed markers: one on the floor for a chair, one on a table for a camera. Both "
                               "are locked at their real size. Tap the chair to switch between two design "
                               "iterations.\n\n"
                               "Import your own model, set its real dimensions (Label, credit and variants > "
                               "True size), and add your iterations as variants.",
                  "altText": "A lounge chair on the floor and a video camera on a table, both at their real size."},
        "elements": els,
    }, ["lounge-chair", "painted-chair", "video-camera"], [], prod


TEMPLATES = [
    ("treasure-hunt", treasure_hunt, "Three printed markers, things to find, clues that lead on.", "map"),
    ("art-installation", art_installation, "A sculpture, video, image and sound, with a statement for slow lookers.", "photo.artframe"),
    ("product-true-scale", product_true_scale, "Products locked at their real size, with iterations to compare.", "ruler"),
]

MEDIA = {
    "chime.wav": os.path.join(HERE, "courtyard-hunt.arhunt", "assets", "chime.wav"),
    "bell.wav": os.path.join(HERE, "courtyard-hunt.arhunt", "assets", "bell.wav"),
    "clip.mp4": os.path.join(HERE, "studio-demo.arhunt", "assets", "clip.mp4"),
    "poster.png": os.path.join(HERE, "studio-demo.arhunt", "assets", "poster.png"),
}


def build_templates(templates_dir, models_dir, catalogue, workdir):
    os.makedirs(templates_dir)
    cat = {m["id"]: m for m in catalogue}
    entries = []
    for tid, build, summary, symbol in TEMPLATES:
        manifest, models, media, markers = build(cat)
        manifest.update({"schemaVersion": 1, "author": "Fís template", "created": "2026-12-08T09:00:00Z",
                         "cover": "thumbnail.png"})
        folder = os.path.join(workdir, f"{tid}.arhunt")
        os.makedirs(os.path.join(folder, "assets"))
        os.makedirs(os.path.join(folder, "markers"))
        for mid in models:
            shutil.copy(os.path.join(models_dir, f"{mid}.glb"), os.path.join(folder, "assets"))
        for name in media:
            shutil.copy(MEDIA[name], os.path.join(folder, "assets", name))
        for name in markers:
            ms.marker_png(os.path.join(folder, "markers", f"{name}.png"), name)
        shutil.copy(os.path.join(models_dir, f"{models[0]}.png"), os.path.join(folder, "thumbnail.png"))
        with open(os.path.join(folder, "manifest.json"), "w") as f:
            json.dump(manifest, f, indent=2, sort_keys=True, ensure_ascii=False)
            f.write("\n")
        archive = os.path.join(templates_dir, f"{tid}.arhunt")
        rels = sorted(os.path.relpath(os.path.join(root, n), folder) for root, _, ns in os.walk(folder) for n in ns)
        with zipfile.ZipFile(archive, "w", zipfile.ZIP_STORED) as z:
            # Manifest first, fixed timestamps: the same input gives the same archive.
            for rel in ["manifest.json"] + [r for r in rels if r != "manifest.json"]:
                info = zipfile.ZipInfo(rel, date_time=(2026, 12, 8, 0, 0, 0))
                info.external_attr = 0o644 << 16
                with open(os.path.join(folder, rel), "rb") as f:
                    z.writestr(info, f.read())
        entries.append({"id": tid, "title": manifest["title"], "summary": summary, "systemImage": symbol,
                        "file": f"Templates/{tid}.arhunt"})
        print(f"  {tid}: {os.path.getsize(archive) / 1e6:.2f} MB")
    return entries


def write_credits(path, catalogue):
    lines = ["# Starter content credits", "",
             "Generated by `Samples/make_starter_content.py`. The templates reuse these models and the",
             "generated CC0 media of the demo bundles.", ""]
    for m in catalogue:
        c = m["credit"]
        lines.append(f"- **{m['name']}** (`{m['file']}`): {c['creator']}. {c['source'].rstrip('.')}. "
                     f"Licence {c['licence']}. <{c['url']}>. {c['notes']}")
    with open(path, "w") as f:
        f.write("\n".join(lines) + "\n")


def main():
    out = os.path.normpath(OUT)
    if os.path.exists(out):
        shutil.rmtree(out)
    os.makedirs(out)
    models_dir = os.path.join(out, "Models")
    with tempfile.TemporaryDirectory(prefix="fis-starter-") as work:
        print("Models")
        catalogue = build_models(models_dir, work)
        print("Templates")
        templates = build_templates(os.path.join(out, "Templates"), models_dir, catalogue, work)
    with open(os.path.join(out, "catalogue.json"), "w") as f:
        json.dump({"version": 1, "models": catalogue, "templates": templates}, f, indent=2, ensure_ascii=False)
        f.write("\n")
    write_credits(os.path.join(out, "CREDITS.md"), catalogue)
    total = sum(os.path.getsize(os.path.join(d, n)) for d, _, ns in os.walk(out) for n in ns)
    print(f"wrote {out} ({total / 1e6:.1f} MB)")


if __name__ == "__main__":
    main()
