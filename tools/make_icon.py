#!/usr/bin/env python3
"""Draws the app icon: a 4x4 step grid lit in the groove pads' colours, on Rosewood, the
default theme (UI/Theme/Theme.swift's palette). One flat 1024-point square; iOS rounds it.

    python3 -I tools/make_icon.py      (needs Pillow)
"""
import json
import os

from PIL import Image, ImageDraw

SIZE = 1024
WOOD, WOOD2, WOOD3, GRAIN = "#231915", "#2E211B", "#3A2A22", "#4B382D"
PADS = ["#E9C85A", "#F08A6C", "#7FB2D9", "#9CCF83"]  # kick, snare, hi-hat, shaker
# Which steps are lit: kick on 1 and 3, snare on 2 and 4, hats on every one, a shaker figure.
GRID = [[1, 0, 1, 0],
        [0, 1, 0, 1],
        [1, 1, 1, 1],
        [0, 1, 1, 0]]
CELL, GAP, RADIUS = 150, 30, 26

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "ClickPocket", "Assets.xcassets", "AppIcon.appiconset")


def rgb(h):
    return tuple(int(h[i:i + 2], 16) for i in (1, 3, 5))


def main():
    im = Image.new("RGB", (SIZE, SIZE))
    d = ImageDraw.Draw(im)
    top, bottom = rgb(WOOD2), rgb(WOOD)
    for y in range(SIZE):
        t = y / (SIZE - 1)
        d.line([(0, y), (SIZE, y)], fill=tuple(round(top[i] * (1 - t) + bottom[i] * t) for i in range(3)))
    span = 4 * CELL + 3 * GAP
    x0 = (SIZE - span) // 2
    for r, row in enumerate(GRID):
        for c, on in enumerate(row):
            x, y = x0 + c * (CELL + GAP), x0 + r * (CELL + GAP)
            box = [x, y, x + CELL, y + CELL]
            if on:
                d.rounded_rectangle(box, radius=RADIUS, fill=rgb(PADS[r]))
            else:
                d.rounded_rectangle(box, radius=RADIUS, fill=rgb(WOOD3), outline=rgb(GRAIN), width=4)
    os.makedirs(OUT, exist_ok=True)
    im.save(os.path.join(OUT, "icon.png"))
    with open(os.path.join(OUT, "Contents.json"), "w") as f:
        json.dump({"images": [{"filename": "icon.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}],
                   "info": {"author": "xcode", "version": 1}}, f, indent=2)
        f.write("\n")
    print("Wrote", os.path.normpath(OUT))


if __name__ == "__main__":
    main()
