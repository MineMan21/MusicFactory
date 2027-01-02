"""Draws the painting guides in assets/sky/templates. Needs Pillow.

Run: python3 tools/draw_sky_templates.py
"""
import configparser
import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets/sky/templates"
INK, FAINT, BLUE, RED, GOLD = (60, 55, 80), (205, 205, 218), (120, 160, 225), (215, 70, 80), (235, 165, 30)
TOP_REACH = 40  # Matches game/sky.gdshader

config = configparser.ConfigParser(comment_prefixes=(";",))
config.read(ROOT / "data/sky.cfg")
SUN_SIDE, SUN_HEIGHT, SUN_SIZE = (float(config["sun"][key]) for key in ("side", "height", "size"))
NAMES = {0: "FRONT", 90: "RIGHT", 180: "BACK", -90: "LEFT"}


def font(size):
    return ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", size)


def text(draw, at, words, size, color=INK, anchor="mm"):
    draw.text(at, words, font=font(size), fill=color, anchor=anchor, stroke_width=size // 5, stroke_fill="white")


def circle_around(side, height, radius):
    """Points on a circle in the sky, as (side, height) in degrees."""
    a, h, r = (math.radians(v) for v in (side, height, radius))
    for i in range(73):
        t = i * math.tau / 72
        up = math.asin(math.sin(h) * math.cos(r) + math.cos(h) * math.sin(r) * math.cos(t))
        around = a + math.atan2(math.sin(t) * math.sin(r) * math.cos(h), math.cos(r) - math.sin(h) * math.sin(up))
        yield math.degrees(around), math.degrees(up)


def panorama(title, notes, width=4096):
    """The whole sky unrolled: all the way round, and from straight up to straight down."""
    height = width // 2
    image = Image.new("RGB", (width, height), "white")
    draw = ImageDraw.Draw(image)
    spot = lambda side, up: ((side + 180) / 360 * width, (90 - up) / 180 * height)
    draw.rectangle([0, height / 2, width, height], fill=(236, 246, 236))
    for side in range(-180, 181, 15):
        draw.line([spot(side, 90), spot(side, -90)], fill=FAINT, width=3)
    for up in range(-75, 90, 15):
        draw.line([spot(-180, up), spot(180, up)], fill=FAINT, width=3)
        if up > 0:
            text(draw, (spot(-172, up)[0], spot(0, up)[1]), f"{up}", 30)
    # All of these look the same size and perfectly round in the game.
    for up in (0, 30, 60):
        for side in range(-180, 181, 30):
            for shift in (-360, 0, 360):
                draw.line([spot(s + shift, u) for s, u in circle_around(side, up, 5)], fill=BLUE, width=5)
    for shift in (-360, 0, 360):
        ring = [spot(s + shift, u) for s, u in circle_around(SUN_SIDE, SUN_HEIGHT, SUN_SIZE / 2)]
        draw.line(ring, fill=GOLD, width=10)
        text(draw, spot(SUN_SIDE + shift, SUN_HEIGHT), "SUN", 44, GOLD)
    draw.line([spot(-180, 0), spot(180, 0)], fill=RED, width=10)
    text(draw, spot(-45, -4), "HORIZON: paint a little below this line too", 44, RED)
    top = spot(0, 90 - TOP_REACH)[1]
    for x in range(0, width, 60):
        draw.line([(x, top), (x + 30, top)], fill=INK, width=5)
    text(draw, (width / 2, top + 36), "above the dashes: sky_top.png can cover this part", 36)
    for side, name in {**NAMES, -180: "BACK"}.items():
        x = min(max(spot(side, 0)[0], 130), width - 130)
        text(draw, (x, spot(0, 8)[1]), name, 64)
    for x, anchor in ((16, "lm"), (width - 16, "rm")):
        text(draw, (x, spot(0, 20)[1]), "these edges meet", 30, RED, anchor)
    draw.rectangle([2, 2, width - 3, height - 3], outline=RED, width=8)
    text(draw, (width / 2, spot(0, -22)[1]), title, 90)
    for i, note in enumerate(notes):
        text(draw, (width / 2, spot(0, -32 - i * 7)[1]), note, 44)
    return image


def overhead(size=2048):
    image = Image.new("RGB", (size, size), "white")
    draw = ImageDraw.Draw(image)
    half = size / 2
    spot = lambda side, up: (half + math.sin(math.radians(side)) * (90 - up) / TOP_REACH * half,
                             half + math.cos(math.radians(side)) * (90 - up) / TOP_REACH * half)
    ring = lambda up, color, line: draw.ellipse([half - (r := (90 - up) / TOP_REACH * half), half - r, half + r, half + r], outline=color, width=line)
    for side in range(0, 360, 15):
        draw.line([(half, half), spot(side, 50)], fill=FAINT, width=3)
    for up in (80, 70, 60):
        ring(up, FAINT, 3)
        text(draw, spot(45, up), f"{up}", 30)
    ring(50, RED, 10)
    if SUN_HEIGHT + SUN_SIZE / 2 > 50:
        draw.line([spot(s, u) for s, u in circle_around(SUN_SIDE, SUN_HEIGHT, SUN_SIZE / 2)], fill=GOLD, width=10)
        text(draw, spot(SUN_SIDE, SUN_HEIGHT), "SUN", 44, GOLD)
    for side, name in NAMES.items():
        text(draw, spot(side, 58), name, 56)
    text(draw, (half, half - 90), "STRAIGHT UP", 64)
    text(draw, (half, half + 10), "sky_top.png", 50)
    text(draw, (half, half + 90), "fade to see-through before the red circle", 36, RED)
    return image


def sun(size=1024):
    image = Image.new("RGB", (size, size), "white")
    draw = ImageDraw.Draw(image)
    draw.rectangle([2, 2, size - 3, size - 3], outline=RED, width=6)
    draw.ellipse([size * 0.2, size * 0.2, size * 0.8, size * 0.8], outline=GOLD, width=8)
    draw.ellipse([size * 0.03, size * 0.03, size * 0.97, size * 0.97], outline=FAINT, width=6)
    text(draw, (size / 2, size * 0.45), "sun.png", 60)
    text(draw, (size / 2, size * 0.54), "the sun", 36, GOLD)
    text(draw, (size / 2, size * 0.13), "rays or glow", 32)
    text(draw, (size / 2, size * 0.87), "see-through around the edge", 32, RED)
    return image


OUT.mkdir(parents=True, exist_ok=True)
panorama("sky.png", ["The blue shapes all look like equal, round circles in the game.",
                     "So stretch things sideways as you go up.", "You rarely see this lower half."]).save(OUT / "sky_template.png", optimize=True)
panorama("clouds.png", ["Only clouds. Everything else see-through.", "They drift sideways, so they also pass over the edges."]).save(OUT / "clouds_template.png", optimize=True)
overhead().save(OUT / "sky_top_template.png", optimize=True)
sun().save(OUT / "sun_template.png", optimize=True)
