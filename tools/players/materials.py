"""Packs ambientCG surface pictures for the game: bumps in red and green, shine in blue and shading in alpha. Colour is left out,
because the game gives each part its team colour.

blender-launcher --background --factory-startup --python tools/players/materials.py -- <folder with the unzipped 1K-JPG downloads>
"""
import glob
import os
import sys

import bpy
import numpy as np

OUTPUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "players", "materials")
PICTURES = {"leather": "Leather025", "nylon": "Fabric081A", "mesh": "Fabric070", "plastic": "Plastic013B", "rubber": "Rubber004"}


def load(source, name, kind):
    image = bpy.data.images.load(glob.glob(os.path.join(source, name, "*_%s.jpg" % kind))[0])
    image.colorspace_settings.name = "Non-Color"
    pixels = np.empty(image.size[0] * image.size[1] * 4, dtype=np.float32)
    image.pixels.foreach_get(pixels)
    return pixels.reshape(image.size[1], image.size[0], 4)[:, :, :3]


source = os.path.abspath(sys.argv[sys.argv.index("--") + 1])
os.makedirs(OUTPUT, exist_ok=True)
for name, picture in PICTURES.items():
    bumps, shine = load(source, picture, "NormalGL"), load(source, picture, "Roughness")[:, :, 0]
    shade = load(source, picture, "Color").mean(axis=2)
    # Every picture is made equally bumpy, so the game only has to choose how strong each part is.
    slopes = bumps[:, :, :2] - bumps[:, :, :2].mean(axis=(0, 1))
    slopes = 0.5 + slopes * 0.10 / slopes.std()
    # Shine and shading are kept as differences from the average, which sits at one half.
    packed = np.dstack([slopes[:, :, 0], slopes[:, :, 1], shine - shine.mean() + 0.5, 0.5 * shade / shade.mean()]).clip(0, 1).astype(np.float32)
    image = bpy.data.images.new(name, packed.shape[1], packed.shape[0], alpha=True)
    image.colorspace_settings.name = "Non-Color"
    image.alpha_mode = "CHANNEL_PACKED"
    image.pixels.foreach_set(packed.ravel())
    image.file_format = "PNG"
    image.filepath_raw = os.path.join(OUTPUT, name + ".png")
    image.save()
    with open(image.filepath_raw + ".import", "w", newline="\n") as file:
        file.write('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\n\ncompress/mode=2\ncompress/high_quality=true\ncompress/normal_map=2\nmipmaps/generate=true\nprocess/fix_alpha_border=false\n')
    print(name, packed.shape, "slope", float(bumps[:, :, :2].std()), "shade", float(packed[:, :, 3].std()))