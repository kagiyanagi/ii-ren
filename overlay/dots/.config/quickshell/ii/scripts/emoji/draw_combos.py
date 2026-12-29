#!/usr/bin/env python3
"""Draws text combinations as pictures: draw_combos.py DIR COLOUR FONT TEXTS_JSON

Their rare characters come from dozens of fonts. Qt looks those up on the interface thread and
forgets them again, 20-600 ms at a time, so scrolling them as text stutters. Prints a JSON object
{text: file} per batch; a picture made before is only named.
"""
import hashlib
import json
import os
import sys

SIZE = 48
BATCH = 24
MOST_KEPT = 4000


def trim(folder):
    files = [entry for entry in os.scandir(folder) if entry.name.endswith(".png")]
    if len(files) > MOST_KEPT:
        files.sort(key=lambda entry: entry.stat().st_mtime)
        for entry in files[:-MOST_KEPT // 2]:
            os.unlink(entry.path)


def painter(colour, font):
    import cairo
    import gi
    gi.require_version("Pango", "1.0")
    gi.require_version("PangoCairo", "1.0")
    from gi.repository import Pango, PangoCairo

    context = PangoCairo.FontMap.get_default().create_context()
    description = Pango.FontDescription(font)
    description.set_absolute_size(SIZE * Pango.SCALE)
    red, green, blue = (int(colour[i:i + 2], 16) / 255 for i in (1, 3, 5))

    def paint(text, path):
        layout = Pango.Layout.new(context)
        layout.set_font_description(description)
        layout.set_single_paragraph_mode(True)
        layout.set_text(text, -1)
        ink, _ = layout.get_pixel_extents()
        surface = cairo.ImageSurface(cairo.FORMAT_ARGB32, max(1, ink.width), max(1, ink.height))
        canvas = cairo.Context(surface)
        canvas.set_source_rgb(red, green, blue)
        canvas.move_to(-ink.x, -ink.y)
        PangoCairo.show_layout(canvas, layout)
        surface.write_to_png(path + ".part")
        os.replace(path + ".part", path)

    return paint


def main():
    folder, colour, font, texts = sys.argv[1:5]
    colour = "#" + colour.lstrip("#")[-6:]
    os.makedirs(folder, exist_ok=True)
    os.nice(5)
    paint = None
    known, missing = {}, []
    for text in json.loads(texts):
        name = hashlib.md5(f"{colour} {font} {text}".encode()).hexdigest()
        path = os.path.join(folder, name + ".png")
        if os.path.exists(path):
            known[text] = path
        else:
            missing.append((text, path))
    if known:
        print(json.dumps(known), flush=True)
    for start in range(0, len(missing), BATCH):
        paint = paint or painter(colour, font)
        drawn = {}
        for text, path in missing[start:start + BATCH]:
            paint(text, path)
            drawn[text] = path
        print(json.dumps(drawn), flush=True)
    trim(folder)


main()
