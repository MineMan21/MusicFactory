#!/usr/bin/env python3
"""Draws placeholder inventory icons in assets/icons. Never replaces a file that
exists, so your own icons are safe. Needs:  pip install pillow"""
import math
from pathlib import Path

from PIL import Image, ImageDraw

FOLDER = Path(__file__).resolve().parents[1] / "assets/icons"
S = 512
INK = (69, 61, 84, 255)


def fuzzy(draw, cx, cy, r, color):
    points = [(cx + math.cos(a) * r * k, cy + math.sin(a) * r * k)
              for i in range(44) for a, k in [(2 * math.pi * i / 44, 1.1 if i % 2 else 0.96)]]
    draw.polygon(points, fill=color, outline=INK, width=12)
    for side in (-1, 1):
        x = cx + side * r * 0.36
        draw.ellipse([x - r * 0.15, cy - r * 0.32, x + r * 0.15, cy + r * 0.12], fill=INK)
        draw.ellipse([x, cy - r * 0.26, x + r * 0.1, cy - r * 0.14], fill="white")
    draw.arc([cx - r * 0.25, cy, cx + r * 0.25, cy + r * 0.4], 20, 160, fill=INK, width=12)


def scanner(draw):
    draw.line([(390, 150), (390, 400), (130, 400), (130, 250)], fill=INK, width=34, joint="curve")
    draw.line([(390, 150), (390, 400), (130, 400), (130, 250)], fill=(150, 140, 165, 255), width=12, joint="curve")
    draw.ellipse([310, 50, 470, 210], fill=(255, 168, 190, 255), outline=INK, width=14)
    draw.rounded_rectangle([50, 70, 210, 310], 24, fill=(196, 150, 120, 255), outline=INK, width=14)
    draw.rounded_rectangle([84, 104, 176, 220], 10, fill=(158, 226, 190, 255), outline=INK, width=10)


def build_tool(draw):
    draw.line([(130, 440), (330, 190)], fill=INK, width=72)
    draw.line([(138, 430), (330, 190)], fill=(196, 150, 120, 255), width=44)
    draw.polygon([(190, 110), (300, 50), (460, 210), (400, 300)], fill=(150, 206, 245, 255), outline=INK, width=14)
    draw.polygon([(140, 160), (205, 100), (265, 165), (200, 225)], fill=(255, 226, 130, 255), outline=INK, width=14)


def greys(draw):
    fuzzy(draw, 180, 210, 120, (235, 232, 238, 255))
    fuzzy(draw, 320, 310, 130, (175, 170, 182, 255))


def colorfuls(draw):
    fuzzy(draw, 180, 210, 120, (150, 220, 255, 255))
    fuzzy(draw, 320, 310, 130, (255, 170, 205, 255))


FOLDER.mkdir(parents=True, exist_ok=True)
for icon in (scanner, build_tool, greys, colorfuls):
    path = FOLDER / f"{icon.__name__}.png"
    if not path.exists():
        image = Image.new("RGBA", (S, S))
        icon(ImageDraw.Draw(image))
        image.resize((128, 128), Image.LANCZOS).save(path)
        print("drew", path.name)
