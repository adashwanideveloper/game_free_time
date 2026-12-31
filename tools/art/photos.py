"""Fetches the photographed materials from Poly Haven (polyhaven.com, all CC0) and prepares them for the game.

Run: python3 tools/art/photos.py /some/cache/folder, then tools/art/import_settings.py
"""
import os
import subprocess
import sys

import numpy as np
from PIL import Image

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../assets/textures")
SITE = "https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k"
# our name: their name, average brightness wanted (0 to 1), colour strength
WANTED = {
    "brick": ("red_brick_03", 0.33, 1.0),
    "concrete": ("concrete_layers_02", 0.50, 1.0),
    "asphalt": ("asphalt_02", 0.27, 0.6),
    "paving": ("large_floor_tiles_02", 0.43, 0.6),
    "plaster": ("painted_plaster_wall", 0.70, 0.7),
    "tiles": ("floor_tiles_06", 0.50, 0.8),
    "planks": ("old_wood_floor", 0.34, 0.8),
    "shutter": ("painted_metal_shutter", 0.50, 0.7),
}


def fetch(name, kind, cache):
    path = os.path.join(cache, f"{name}_{kind}.jpg")
    if not os.path.exists(path):
        subprocess.run(["curl", "-sSf", "-m", "60", "-A", "texture-fetch", "-o", path, f"{SITE}/{name}/{name}_{kind}_1k.jpg"], check=True)
    return Image.open(path).convert("RGB")


if __name__ == "__main__":
    cache = sys.argv[1]
    os.makedirs(cache, exist_ok=True)
    for ours, (theirs, bright, strength) in WANTED.items():
        color = np.asarray(fetch(theirs, "diff", cache), float) / 255
        grey = color.mean(-1, keepdims=True)
        color = np.clip((grey + (color - grey) * strength) * bright / grey.mean(), 0, 1)
        Image.fromarray((color * 255 + 0.5).astype(np.uint8)).save(f"{OUT}/{ours}_a.webp", quality=88)
        fetch(theirs, "nor_gl", cache).save(f"{OUT}/{ours}_n.webp", quality=88)
        print(ours, theirs)
