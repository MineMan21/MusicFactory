#!/usr/bin/env python3
"""Makes the placeholder models and their placeholder crayon textures.

usage: build_models.py [model_id ...]      (default: all)

Needs Python 3.13 with:  pip install bpy==5.3.1 pillow
Writes assets/models/<id>.glb and assets/textures/<id>/albedo.png.

Files that already exist are always kept, so nobody's own models or crayon art
are ever overwritten. Delete a file first to get its placeholder back. Models
listed in assets/locked_uvs.txt are never made again, even if the file is gone.

Every part is a rectangle (or disc) in the texture, laid out in the order it's
listed here. So unwraps never overlap, and stay the same between runs.
Coordinates are Godot's: x right, y up, z back. Pipes attach at y = 1.
"""
import math
import random
import sys
from pathlib import Path

import bpy
import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
SIZE = 1024
GAP = 12  # Pixels between parts, so colors don't bleed into each other.

PINK, PEACH, YELLOW = (255, 168, 190), (255, 196, 150), (255, 226, 130)
MINT, SKY, LILAC = (158, 226, 190), (150, 206, 245), (200, 178, 245)
CREAM, BROWN, DARK = (255, 244, 220), (196, 150, 120), (70, 60, 80)


class Part:
    """A piece of surface with its own patch of texture. uv is 0..1 in the patch."""

    def __init__(self, name, color, width, height):
        self.name, self.color, self.width, self.height = name, color, width, height
        self.verts, self.faces, self.uvs = [], [], []
        self.smooth = True
        self.disc = False


def lathe(name, color, profile, segments=20, at=(0, 0, 0), axis="y", bump=0.0, seed=0):
    """Spins (radius, height) points around an axis. List them bottom to top."""
    lengths = [0.0]
    for (r0, h0), (r1, h1) in zip(profile, profile[1:]):
        lengths.append(lengths[-1] + math.hypot(r1 - r0, h1 - h0))
    part = Part(name, color, 2 * math.pi * max(r for r, _ in profile), lengths[-1])
    rng = random.Random(seed)
    rows = [[1 + rng.uniform(-bump, bump) for _ in range(segments)] for _ in profile]
    for (r, h), row in zip(profile, rows):
        for i in range(segments + 1):
            a = 2 * math.pi * i / segments
            x, z = math.sin(a) * r * row[i % segments], math.cos(a) * r * row[i % segments]
            p = {"y": (x, h, z), "z": (x, -z, h), "-z": (-x, -z, -h), "x": (h, -z, -x), "-x": (-h, -z, x)}[axis]
            part.verts.append(tuple(c + o for c, o in zip(p, at)))
    n = segments + 1
    for j in range(len(profile) - 1):
        for i in range(segments):
            corners = [(j, i), (j, i + 1), (j + 1, i + 1), (j + 1, i)]
            if profile[j][0] == 0:
                corners.pop(1)
            elif profile[j + 1][0] == 0:
                corners.pop(2)
            part.faces.append([a * n + b for a, b in corners])
            part.uvs.append([(b / segments, lengths[a] / lengths[-1]) for a, b in corners])
    return part


def box(name, color, size, at):
    """Unfolds as one strip of four sides, with the top and bottom at the end."""
    w, h, d = size
    part = Part(name, color, 2 * (w + d) + 2 * w, max(h, d))
    part.smooth = False
    x, y, z = w / 2, h / 2, d / 2
    sides = [
        (w, h, [(-x, -y, z), (x, -y, z), (x, y, z), (-x, y, z)]),
        (d, h, [(x, -y, z), (x, -y, -z), (x, y, -z), (x, y, z)]),
        (w, h, [(x, -y, -z), (-x, -y, -z), (-x, y, -z), (x, y, -z)]),
        (d, h, [(-x, -y, -z), (-x, -y, z), (-x, y, z), (-x, y, -z)]),
        (w, d, [(-x, y, z), (x, y, z), (x, y, -z), (-x, y, -z)]),
        (w, d, [(-x, -y, -z), (x, -y, -z), (x, -y, z), (-x, -y, z)]),
    ]
    left = 0.0
    for fw, fh, corners in sides:
        base = len(part.verts)
        part.verts += [tuple(c + o for c, o in zip(v, at)) for v in corners]
        part.faces.append([base, base + 1, base + 2, base + 3])
        u0, u1, v1 = left / part.width, (left + fw) / part.width, fh / part.height
        part.uvs.append([(u0, 0), (u1, 0), (u1, v1), (u0, v1)])
        left += fw
    return part


def fuzzy_half(name, radius, front, seed):
    """Half a fuzzy ball, unwrapped as a disc. The front half gets the face."""
    part = Part(name, (225, 222, 226), radius * 3, radius * 3)
    part.disc = True
    sign = 1 if front else -1
    rings, segments = 5, 16
    ring_start = []
    for j in range(rings + 1):
        tilt = math.pi / 2 * j / rings
        ring_start.append(len(part.verts))
        for i in range(segments if j else 1):
            a = 2 * math.pi * i / segments
            # Alternating bumps make the fuzz. The seam between halves has to match.
            fluff = 1.0 if j == 0 or (front and j < 3) else 1.0 + (0.13 if (i + j) % 2 else -0.05)
            x, y, z = math.sin(tilt) * math.cos(a), math.sin(tilt) * math.sin(a), math.cos(tilt)
            part.verts.append((sign * x * radius * fluff, y * radius * fluff, sign * z * radius * fluff))
    if not front:  # Mirrored around, so shift the last ring's bumps to line up.
        for i in range(segments):
            a = 2 * math.pi * i / segments
            k = (segments // 2 - i) % segments
            fluff = 1.0 + (0.13 if (k + rings) % 2 else -0.05)
            part.verts[ring_start[rings] + i] = (-math.cos(a) * radius * fluff, math.sin(a) * radius * fluff, 0.0)

    def uv(j, i):
        a, r = 2 * math.pi * i / segments, 0.5 * j / rings
        return (0.5 + math.cos(a) * r, 0.5 + math.sin(a) * r)

    for j in range(rings):
        for i in range(segments):
            k = (i + 1) % segments
            if j == 0:
                part.faces.append([ring_start[0], ring_start[1] + i, ring_start[1] + k])
                part.uvs.append([(0.5, 0.5), uv(1, i), uv(1, k)])
            else:
                part.faces.append([ring_start[j] + i, ring_start[j + 1] + i, ring_start[j + 1] + k, ring_start[j] + k])
                part.uvs.append([uv(j, i), uv(j + 1, i), uv(j + 1, k), uv(j, k)])
    return part


def stub(name, color, reach, axis):
    """Where a pipe attaches: a short neck with a rim, ending at `reach`."""
    return lathe(name, color, [(0.24, 0.0), (0.24, reach - 0.12), (0.36, reach - 0.12), (0.36, reach), (0.27, reach), (0.27, reach - 0.1)],
                 16, (0, 1, 0), axis)


def rod(name, color, radius, bottom, top, x, z):
    return lathe(name, color, [(radius, bottom), (radius, top)], 10, (x, 0, z))


def strings(main, accent, top, string_radius):
    """A one-note string machine. A Murmur is shot across to pluck the string.

    The clear supply line (z = -0.65) and exit line (z = 0.65) are drawn by the
    game, and so is the string at x = 0, z = 0.
    """
    ring = [(0.27, 0.9), (0.33, 0.9), (0.33, 1.0), (0.27, 1.0), (0.27, 0.9)]
    return [
        box("base", main, (1.9, 0.25, 1.9), (0, 0.125, 0)),
        box("spine", main, (0.24, top - 0.2, 0.16), (0, 0.25 + (top - 0.2) / 2, -0.26)),
        box("arm", accent, (0.4, 0.2, 0.6), (0, top + 0.1, -0.06)),
        lathe("foot of string", accent, [(0.2, 0.25), (0.2, 0.35), (string_radius * 2, 0.45), (0.0, 0.45)], 14),
        lathe("tube", YELLOW, [(0.0, 0.0), (0.26, 0.02), (0.26, 0.4), (0.32, 0.42), (0.32, 0.5), (0.22, 0.5), (0.2, 0.3), (0.0, 0.25)], 18, (-0.92, 1.75, 0), "x"),
        lathe("hopper", CREAM, [(0.1, 1.98), (0.3, 2.08), (0.42, 2.36), (0.38, 2.36), (0.26, 2.12), (0.0, 2.05)], 18, (-0.62, 0, 0)),
        lathe("catcher", LILAC, [(0.18, 1.0), (0.18, 1.2), (0.38, 1.5), (0.34, 1.5), (0.14, 1.2), (0.14, 1.0)], 18, (0.62, 0, 0.1)),
        box("sign", CREAM, (1.7, 0.4, 0.06), (0, 0.5, 0.94)),
        rod("tube post", BROWN, 0.07, 0.25, 1.52, -0.68, 0),
        rod("catcher post", BROWN, 0.07, 0.25, 1.02, 0.62, 0.1),
        *[lathe(f"ring {i + 1}", MINT if z < 0 else PINK, ring, 14, (0, 1, z), axis)
          for i, (axis, z) in enumerate([("x", -0.65), ("-x", -0.65), ("x", 0.65), ("-x", 0.65)])],
        *[rod(f"line post {i + 1}", BROWN, 0.05, 0.25, 0.73, x, z)
          for i, (x, z) in enumerate([(-0.75, -0.65), (0.75, -0.65), (-0.75, 0.65), (0.75, 0.65)])],
    ]


def models():
    return {
        # Held items. A vibraslap: a ball and a wooden box joined by a bent rod.
        "scanner": [
            lathe("ball", PINK, [(0.0, -0.05), (0.035, -0.035), (0.05, 0.0), (0.035, 0.035), (0.0, 0.05)], 14, (0.13, 0.2, 0)),
            lathe("rod to ball", DARK, [(0.008, 0.0), (0.008, 0.17)], 8, (0.13, 0.0, 0)),
            lathe("rod across", DARK, [(0.008, -0.13), (0.008, 0.138)], 8, (0, 0, 0), "x"),
            lathe("rod to box", DARK, [(0.008, 0.0), (0.008, 0.12)], 8, (-0.13, 0.0, 0)),
            box("box", BROWN, (0.09, 0.15, 0.08), (-0.13, 0.19, 0)),
            box("screen", MINT, (0.07, 0.09, 0.01), (-0.13, 0.2, 0.045)),
        ],
        "build_tool": [
            lathe("handle", BROWN, [(0.0, 0.0), (0.02, 0.0), (0.016, 0.25), (0.0, 0.25)], 10),
            box("head", SKY, (0.17, 0.075, 0.075), (0, 0.27, 0)),
            box("tip", YELLOW, (0.03, 0.095, 0.095), (0.1, 0.27, 0)),
        ],
        "strings_alto": strings(PEACH, PINK, 2.7, 0.02),
        "strings_bass": strings(SKY, LILAC, 3.4, 0.045),
        "murmur": [fuzzy_half("face", 0.17, True, 1), fuzzy_half("back", 0.17, False, 1)],
        "nest": [
            lathe("mound", PEACH, [(2.0, 0.0), (1.95, 0.35), (1.6, 0.8), (1.25, 1.05), (1.0, 1.1), (0.8, 0.95), (0.6, 0.6), (0.0, 0.5)], 28, bump=0.05, seed=3),
            *[lathe(f"petal {i + 1}", [PINK, YELLOW, LILAC][i % 3], [(0.0, 0.0), (0.2, 0.12), (0.24, 0.35), (0.12, 0.6), (0.0, 0.72)], 10,
                    (math.sin(a) * 1.45, 0.62, math.cos(a) * 1.45)) for i, a in enumerate(2 * math.pi * k / 9 for k in range(9))],
        ],
        "vacuum": [
            lathe("body", SKY, [(0.0, 0.12), (0.62, 0.12), (0.72, 0.3), (0.72, 1.25), (0.66, 1.38)], 24),
            lathe("lid", PINK, [(0.74, 1.32), (0.74, 1.42), (0.5, 1.6), (0.12, 1.68), (0.0, 1.68)], 24),
            lathe("nozzle", YELLOW, [(0.26, 0.6), (0.24, 0.72), (0.42, 0.92), (0.58, 1.05), (0.5, 1.05), (0.32, 0.88), (0.0, 0.8)], 20, (0, 0.85, 0), "-z"),
            stub("exit", MINT, 1.0, "z"),
            box("sign", CREAM, (0.12, 0.5, 1.0), (0.78, 0.9, 0)),
            box("other sign", CREAM, (0.12, 0.5, 1.0), (-0.78, 0.9, 0)),
            *[lathe(f"foot {i + 1}", LILAC, [(0.0, 0.0), (0.14, 0.02), (0.14, 0.16), (0.0, 0.2)], 10, (sx * 0.5, 0, sz * 0.5))
              for i, (sx, sz) in enumerate([(1, 1), (1, -1), (-1, -1), (-1, 1)])],
        ],
        "junction": [
            lathe("hub", LILAC, [(0.0, 0.58), (0.3, 0.66), (0.42, 0.88), (0.42, 1.12), (0.3, 1.34), (0.0, 1.42)], 20),
            lathe("leg", BROWN, [(0.0, 0.0), (0.4, 0.0), (0.4, 0.08), (0.12, 0.16), (0.1, 0.64)], 16),
            stub("port 1", MINT, 0.7, "z"), stub("port 2", MINT, 0.7, "x"),
            stub("port 3", MINT, 0.7, "-z"), stub("port 4", MINT, 0.7, "-x"),
        ],
        # The lid, glass, sauce and bottle are separate, so the game can move them.
        "vat": [
            lathe("base", SKY, [(2.6, 0.0), (2.6, 0.45), (2.4, 0.6), (0.0, 0.6)], 36),
            lathe("rim", YELLOW, [(2.17, 4.0), (2.32, 4.0), (2.32, 4.2), (2.17, 4.2), (2.17, 4.0)], 36),
            *[lathe(f"post {i + 1}", LILAC, [(0.07, 0.6), (0.07, 5.3), (0.16, 5.35), (0.16, 5.5), (0.0, 5.6)], 10,
                    (math.sin(a) * 2.42, 0, math.cos(a) * 2.42)) for i, a in enumerate(math.pi / 4 + math.pi / 2 * k for k in range(4))],
            *[lathe(f"entrance {i + 1}", MINT, [(0.27, 2.16), (0.27, 2.88), (0.36, 2.88), (0.36, 3.0), (0.27, 3.0)], 16, (0, 1, 0), axis)
              for i, axis in enumerate(["-z", "-x", "x", "z"])],
        ],
        "vat_lid": [
            lathe("underside", CREAM, [(0.0, 0.0), (2.0, 0.0)], 32),
            lathe("edge", YELLOW, [(2.0, 0.0), (2.08, 0.05), (2.08, 0.25), (1.95, 0.3)], 32),
            lathe("lower roof", PINK, [(1.95, 0.3), (1.25, 0.65)], 32),
            lathe("upper roof", CREAM, [(1.25, 0.65), (0.6, 0.95)], 32),
            lathe("top", PINK, [(0.6, 0.95), (0.55, 1.0), (0.0, 1.0)], 24),
        ],
        "sauce_bottle": [
            lathe("body", (140, 78, 48), [(0.0, 0.0), (0.4, 0.0), (0.44, 0.08), (0.44, 1.0), (0.36, 1.2), (0.16, 1.42), (0.15, 1.65)], 20),
            lathe("label", CREAM, [(0.45, 0.25), (0.455, 0.27), (0.455, 0.83), (0.45, 0.85)], 20),
            lathe("cap", (226, 88, 88), [(0.2, 1.62), (0.2, 1.85), (0.1, 1.95), (0.0, 1.95)], 16),
        ],
        "bin": [
            lathe("tub", MINT, [(0.0, 0.05), (0.75, 0.05), (0.85, 1.2), (0.93, 1.25), (0.93, 1.35), (0.82, 1.35), (0.74, 0.4), (0.0, 0.4)], 24),
            stub("entrance", YELLOW, 1.0, "-z"),
        ],
    }


def layout(parts):
    """Finds the largest scale where every patch fits, in rows. Returns pixel boxes."""
    order = sorted(range(len(parts)), key=lambda i: -parts[i].height)
    scale = 2000.0
    while True:
        boxes, x, y, row = {}, GAP, GAP, 0
        for i in order:
            w, h = parts[i].width * scale, parts[i].height * scale
            if x + w + GAP > SIZE:
                x, y, row = GAP, y + row + GAP, 0
            boxes[i] = (x, y, w, h)
            x, row = x + w + GAP, max(row, h)
        if y + row + GAP <= SIZE and all(b[0] + b[2] + GAP <= SIZE for b in boxes.values()):
            return boxes
        scale *= 0.98


def crayon(color, w, h, rng):
    """A patch of slanted wax strokes with paper showing through."""
    y, x = np.mgrid[0:h, 0:w]
    slant = x * 0.35 + y
    strokes = np.interp(slant.ravel() % 997, np.arange(998), np.convolve(rng.random(1000), np.ones(3) / 3, "valid")).reshape(h, w)
    grain = rng.random((h, w))
    wax = 0.72 + 0.5 * strokes - 0.42 * grain ** 3
    wax = np.clip(wax, 0.35, 1.0)[..., None]
    paper = np.array([255, 252, 244.0])
    shade = np.array(color, float) * (0.93 + 0.1 * strokes[..., None])
    return np.clip(paper * (1 - wax) + shade * wax, 0, 255).astype(np.uint8)


def paint(model_id, parts, boxes, path):
    rng = np.random.default_rng(abs(hash_text(model_id)))
    image = Image.fromarray(crayon((235, 232, 228), SIZE, SIZE, rng))
    pad = GAP // 2
    for i, (x, y, w, h) in boxes.items():
        x0, y0 = int(x) - pad, int(y) - pad
        x1, y1 = math.ceil(x + w) + pad, math.ceil(y + h) + pad
        image.paste(Image.fromarray(crayon(parts[i].color, x1 - x0, y1 - y0, rng)), (x0, y0))
    if model_id == "murmur":
        draw_face(image, boxes[0])
    path.parent.mkdir(parents=True, exist_ok=True)
    image.save(path, optimize=True)


def draw_face(image, patch):
    x, y, w, h = patch
    draw = ImageDraw.Draw(image)

    def oval(u, v, r, stretch, color):
        cx, cy = x + u * w, y + (1 - v) * h
        draw.ellipse([cx - r * w, cy - r * w * stretch, cx + r * w, cy + r * w * stretch], fill=color)

    for u in (0.36, 0.64):
        oval(u, 0.56, 0.075, 1.35, DARK)
        oval(u + 0.022, 0.6, 0.026, 1.0, (255, 255, 255))
    cx, cy = x + 0.5 * w, y + 0.55 * h
    draw.arc([cx - 0.07 * w, cy - 0.05 * h, cx + 0.07 * w, cy + 0.05 * h], 20, 160, fill=DARK, width=int(0.02 * w))


def hash_text(text):
    value = 0
    for c in text:
        value = (value * 131 + ord(c)) % (1 << 31)
    return value


def export(model_id, parts, boxes, path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    verts, faces, uvs, smooth = [], [], [], []
    for i, part in enumerate(parts):
        base = len(verts)
        verts += [(x, -z, y) for x, y, z in part.verts]  # Blender's z points up.
        x, y, w, h = boxes[i]
        for face, corner_uvs in zip(part.faces, part.uvs):
            faces.append([base + v for v in face])
            uvs += [((x + u * w) / SIZE, 1 - (y + (1 - v) * h) / SIZE) for u, v in corner_uvs]
            smooth.append(part.smooth)
    mesh = bpy.data.meshes.new(model_id)
    mesh.from_pydata(verts, [], faces)
    layer = mesh.uv_layers.new(name="UVMap")
    for loop, uv in zip(layer.data, uvs):
        loop.uv = uv
    for polygon, value in zip(mesh.polygons, smooth):
        polygon.use_smooth = value
    assert not mesh.validate(verbose=True), f"{model_id} has bad geometry"
    bpy.context.collection.objects.link(bpy.data.objects.new(model_id, mesh))
    path.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", export_yup=True, export_materials="NONE")


def main():
    everything = models()
    locked_file = ROOT / "assets/locked_uvs.txt"
    locked = {line.split("#")[0].strip() for line in locked_file.read_text().splitlines()}
    for model_id in sys.argv[1:] or everything:
        model = ROOT / f"assets/models/{model_id}.glb"
        texture = ROOT / f"assets/textures/{model_id}/albedo.png"
        parts = everything[model_id]
        boxes = layout(parts)
        if not model.exists() and model_id not in locked:
            export(model_id, parts, boxes, model)
            print(f"{model_id}: made a placeholder model")
        if not texture.exists() and model_id not in locked:
            paint(model_id, parts, boxes, texture)
            print(f"{model_id}: painted a placeholder albedo.png")


main()
