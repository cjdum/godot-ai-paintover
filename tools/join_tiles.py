#!/usr/bin/env python3
"""Joins painted tiles into one painting the game projects back onto the place.

  join_tiles.py <capture dir with tiles.json> <painted dir> [--px-per-m 35] [--out <dir>]

Writes painting.png and painting.json (the painting's frame along the capture view's right and up axes, in metres) to the
painted dir, or --out. Tiles are laid down in the order tiles.json lists them, with soft edges, so where two overlap the
later one wins: put tiles that only fill in behind first. A tile with no painting yet uses its capture (so you see the gap).
Needs Pillow.
"""
import json
import os
import sys

from PIL import Image, ImageFilter


def main() -> None:
    args = sys.argv[1:]
    if len(args) < 2:
        sys.exit(__doc__)
    cap, painted = args[0], args[1]
    t = json.load(open(os.path.join(cap, "tiles.json")))
    lo, hi = t["min"], t["max"]
    if "--px-per-m" in args:
        ppm = float(args[args.index("--px-per-m") + 1])
    else:
        first = t["tiles"][0]
        ppm = t["px"][0] / first["w"]          # the capture's own resolution
    out = args[args.index("--out") + 1] if "--out" in args else painted
    W, H = int((hi[0] - lo[0]) * ppm), int((hi[1] - lo[1]) * ppm)
    acc = Image.new("RGB", (W, H), (10, 14, 22))
    for tile in t["tiles"]:
        f = os.path.join(painted, tile["name"] + ".png")
        if not os.path.exists(f):
            f = os.path.join(cap, tile["name"] + ".png")
            print("not painted yet:", tile["name"])
        w, h = int(tile["w"] * ppm), int(tile["h"] * ppm)
        im = Image.open(f).convert("RGB").resize((w, h), Image.LANCZOS)
        m = Image.new("L", (w, h), 0)            # a soft edge, so neighbours cross-fade over their overlap
        e = int(min(w, h) * 0.06) if len(t["tiles"]) > 1 else 0
        m.paste(255, (e, e, w - e, h - e))
        if e:
            m = m.filter(ImageFilter.GaussianBlur(e * 0.5))
        x = int((tile["cx"] - tile["w"] / 2 - lo[0]) * ppm)
        y = int((hi[1] - (tile["cy"] + tile["h"] / 2)) * ppm)
        acc.paste(im, (x, y), m)
    os.makedirs(out, exist_ok=True)
    acc.save(os.path.join(out, "painting.png"))
    json.dump({"x": t["x"], "y": t["y"], "min": lo, "size": [hi[0] - lo[0], hi[1] - lo[1]]},
              open(os.path.join(out, "painting.json"), "w"), indent=2)
    print("painting %dx%d -> %s" % (W, H, out))


if __name__ == "__main__":
    main()
