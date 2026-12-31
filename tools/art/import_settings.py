"""Tells Godot to compress every texture for phones, with mipmaps and proper normal maps."""
import glob
import os

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../..")
for path in sorted(glob.glob(f"{ROOT}/assets/textures/*.webp") + glob.glob(f"{ROOT}/assets/props/*.webp")):
    name = os.path.basename(path)
    normal = name.endswith("_n.webp")
    params = {"compress/mode": 2, "compress/high_quality": "false", "compress/normal_map": 1 if normal else 2,
              "mipmaps/generate": "true", "detect_3d/compress_to": 0}
    if name == "noise.webp":
        params["compress/mode"] = 0
    with open(path + ".import", "w") as file:
        file.write('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[deps]\n\n'
                   f'source_file="res://{os.path.relpath(path, ROOT)}"\n\n[params]\n\n')
        file.writelines(f"{k}={v}\n" for k, v in params.items())
