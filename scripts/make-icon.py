#!/usr/bin/env python3
"""Programėlės piktograma: 1024x1024 PNG be alfa kanalo (App Store alfa atmeta).

Paleisti iš repo šaknies: python scripts/make-icon.py   (reikia Pillow)
Piešinys: mėlynas fonas, du balti kelio kraštai, susieinantys tolyje, ir gintarinė punktyrinė ašinė linija.
"""
from pathlib import Path

from PIL import Image, ImageDraw

SIZE = 1024
SCALE = 4  # piešiama 4x didesnė ir sumažinama — lygūs kraštai
BLUE = (0x26, 0x47, 0x8B)
WHITE = (0xFF, 0xFF, 0xFF)
AMBER = (0xFB, 0xBF, 0x24)

CX = 512  # kelio ašis
VANISH_Y = 80  # taškas, kuriame kraštai susieitų
TOP_Y, BOTTOM_Y = 230, 1024  # kelias nuo–iki (apačioje išeina už krašto)
EDGE_OUT, EDGE_IN = 400, 285  # krašto juostos išorė ir vidus nuo ašies, kai y = BOTTOM_Y
DASH_HALF = 52  # ašinės linijos pusplotis, kai y = BOTTOM_Y
DASHES = [(250, 300), (355, 440), (530, 670), (810, 1024)]  # brūkšniai tolyn trumpėja


def at(y: float, offset: float) -> float:
    """Atstumas nuo ašies aukštyje y, jei apačioje jis lygus offset (perspektyva)."""
    return offset * (y - VANISH_Y) / (BOTTOM_Y - VANISH_Y)


def quad(draw: ImageDraw.ImageDraw, y1: float, y2: float, a: float, b: float, color) -> None:
    """Trapecija tarp aukščių y1 ir y2, nuo ašies nutolusi a..b (su ženklu)."""
    pts = [(CX + at(y1, a), y1), (CX + at(y1, b), y1), (CX + at(y2, b), y2), (CX + at(y2, a), y2)]
    draw.polygon([(x * SCALE, y * SCALE) for x, y in pts], fill=color)


def main() -> None:
    img = Image.new("RGB", (SIZE * SCALE, SIZE * SCALE), BLUE)
    draw = ImageDraw.Draw(img)
    for side in (-1, 1):
        quad(draw, TOP_Y, BOTTOM_Y, side * EDGE_OUT, side * EDGE_IN, WHITE)
    for y1, y2 in DASHES:
        quad(draw, y1, y2, -DASH_HALF, DASH_HALF, AMBER)
    out = Path(__file__).resolve().parent.parent / "Keliai/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png"
    img.resize((SIZE, SIZE), Image.LANCZOS).save(out, "PNG", optimize=True)
    print(out, Image.open(out).mode)


if __name__ == "__main__":
    main()
