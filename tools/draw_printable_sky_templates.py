"""Draws assets/sky/templates/printable_sky_templates.pdf: letter pages to draw on by
hand and scan. Pages: sky, clouds, overhead, sun. No words, only a grey
grid, a dotted horizon and a thick black outline. The grey is 60%, picked from a test
print: lighter greys vanished on an HP Envy 5640, and black was hard to colour over. The outline sits just outside the drawing, so cropping inside it gives
the whole picture.

Run: python3 tools/draw_printable_sky_templates.py
"""
import math
from pathlib import Path

OUT = Path(__file__).resolve().parent.parent / "assets/sky/templates/printable_sky_templates.pdf"
INCH = 72
THICK = 3.0
GRID = "0.4 G 0.75 w 0 J [] 0 d"
HORIZON = "0.4 G 1.8 w 1 J [0 5] 0 d"
TOP_REACH = 40  # Matches game/sky.gdshader


def line(x1, y1, x2, y2):
    return f"{x1:.3f} {y1:.3f} m {x2:.3f} {y2:.3f} l S"


def circle(x, y, r):
    k = r * 0.5522847
    return (f"{x + r:.3f} {y:.3f} m {x + r:.3f} {y + k:.3f} {x + k:.3f} {y + r:.3f} {x:.3f} {y + r:.3f} c "
            f"{x - k:.3f} {y + r:.3f} {x - r:.3f} {y + k:.3f} {x - r:.3f} {y:.3f} c "
            f"{x - r:.3f} {y - k:.3f} {x - k:.3f} {y - r:.3f} {x:.3f} {y - r:.3f} c "
            f"{x + k:.3f} {y - r:.3f} {x + r:.3f} {y - k:.3f} {x + r:.3f} {y:.3f} c S")


def solid(width):
    return f"0 G {width} w 0 J [] 0 d"


def panorama():
    """Twice as wide as tall, with a line every 15 degrees. The dotted one is the horizon."""
    page = (11 * INCH, 8.5 * INCH)
    w, h = 10 * INCH, 5 * INCH
    x, y = (page[0] - w) / 2, (page[1] - h) / 2
    ops = [GRID]
    ops += [line(x + w * i / 24, y, x + w * i / 24, y + h) for i in range(1, 24)]
    ops += [line(x, y + h * i / 12, x + w, y + h * i / 12) for i in range(1, 12) if i != 6]
    ops += [HORIZON, line(x + 2.5, y + h / 2, x + w, y + h / 2)]
    ops += [solid(THICK), f"{x - THICK / 2} {y - THICK / 2} {w + THICK} {h + THICK} re S"]
    return page, ops


def disc(rings):
    page = (8.5 * INCH, 11 * INCH)
    x, y, r = page[0] / 2, page[1] / 2, 3.75 * INCH
    ops = [GRID]
    ops += [circle(x, y, r * ring) for ring in rings]
    for i in range(24):
        a = i * math.tau / 24
        # Only every sixth line goes all the way in, so the middle stays clear.
        start = 0 if i % 6 == 0 else r * rings[0]
        ops.append(line(x + math.cos(a) * start, y + math.sin(a) * start, x + math.cos(a) * r, y + math.sin(a) * r))
    ops += [solid(THICK), circle(x, y, r + THICK / 2)]
    return page, ops


pages = [panorama(), panorama(), disc([i * 10 / TOP_REACH for i in range(1, 4)]), disc([0.2, 0.4, 0.6, 0.8])]
objects = ["<< /Type /Catalog /Pages 2 0 R /ViewerPreferences << /PrintScaling /None >> >>",
           f"<< /Type /Pages /Count {len(pages)} /Kids [{' '.join(f'{3 + i * 2} 0 R' for i in range(len(pages)))}] >>"]
for i, (size, ops) in enumerate(pages):
    body = "\n".join(ops)
    objects.append(f"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 {size[0]} {size[1]}] /Resources << >> /Contents {4 + i * 2} 0 R >>")
    objects.append(f"<< /Length {len(body)} >>\nstream\n{body}\nendstream")
pdf = "%PDF-1.4\n"
places = []
for i, body in enumerate(objects):
    places.append(len(pdf))
    pdf += f"{i + 1} 0 obj\n{body}\nendobj\n"
table = len(pdf)
pdf += f"xref\n0 {len(objects) + 1}\n0000000000 65535 f \n" + "".join(f"{place:010} 00000 n \n" for place in places)
pdf += f"trailer\n<< /Size {len(objects) + 1} /Root 1 0 R >>\nstartxref\n{table}\n%%EOF\n"
OUT.write_bytes(pdf.encode("ascii"))
