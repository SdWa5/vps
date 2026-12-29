#!/usr/bin/env python3
"""Cuts the 5 with its dark rim out of the header logo and turns its red into green, on the canvas of the logo.

Needs NumPy, Pillow and SciPy. docs/shopware/theme.md has the whole way to the picture of the theme:

    tools/shopware/theme-art/five.py sdwa5-logo.webp five.png
"""

import sys

import numpy as np
from PIL import Image
from scipy import ndimage

# Any pixel within the 5, as row and column of the logo with 213 × 88 pixels.
INSIDE = 50, 192

source, target = sys.argv[1:3]
logo = np.asarray(Image.open(source).convert("RGBA")).astype(float)
red, green, blue, alpha = np.moveaxis(logo, -1, 0)

letters = (np.maximum(red, np.maximum(green, blue)) > 95) & (alpha > 128)
labels, _ = ndimage.label(letters)
if not labels[INSIDE]:
    sys.exit("The 5 is not where it was, so INSIDE needs another pixel.")
five = labels == labels[INSIDE]

# The rim goes to the nearer letter and ends 6 pixels away from the 5.
to_five = ndimage.distance_transform_edt(~five)
to_others = ndimage.distance_transform_edt(~letters | five)
share = np.clip((to_others - to_five) / 1.5 + 0.5, 0, 1) * np.clip((6.5 - to_five) / 2.5, 0, 1)
share[ndimage.binary_fill_holes(five)] = 1

# Red and green change places, which keeps the white edge and the texture. The brand green is a little lighter.
picture = np.stack([green, np.minimum(red * 1.09, 255), blue, alpha * share], axis=-1)
Image.fromarray(np.round(picture).astype(np.uint8), "RGBA").save(target)
