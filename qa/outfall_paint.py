"""Paint the vault stones around the native UV opening shared by each culvert."""
import numpy as np
from PIL import Image

from paint_material_features import periodic_paint

OUTFALLS = {
    "64x16-a9f10214259926dd9ed1c0ed": ((.288,.665,.308,.79), (.10,.23), 9),
    "96x48-3ad3a90041226aaa25aeda7f": ((.366,.663,.733,.95), (.043,.077), 9),
}


def ease(value):
    value = np.clip(value, 0, 1)
    return value * value * (3 - 2 * value)


def sample(family, u, v):
    tile = np.asarray(periodic_paint(family), dtype=np.float32)
    return (tile[np.floor(v).astype(int) % 512, np.floor(u).astype(int) % 512] - 128) / 125


def paint_rim(image, key):
    (left, right, top, shoulder), (thick_x, thick_y), blocks = OUTFALLS[key]
    # At player distance the mouth occupies most of the view but only a small
    # rectangle of this UV island. Reserve actual texels for the masonry.
    width = max(image.width, 2048)
    height = width * image.height // image.width
    base = np.array(image.resize((width, height), Image.Resampling.LANCZOS), dtype=np.float32)
    yy, xx = np.mgrid[:height, :width].astype(np.float32)
    x, y = (xx + .5) / width, (yy + .5) / height
    nx = (x - (left + right) * .5) / ((right - left) * .5)
    ny = np.minimum(y - shoulder, 0) / (shoulder - top)
    radius = np.maximum(np.hypot(nx, ny), 1e-5)
    thickness = (np.abs(nx) * thick_x / ((right-left)*.5) + np.abs(ny) * thick_y / (shoulder-top)) / radius
    depth = np.clip((radius - 1) / np.maximum(thickness, 1e-5), -1, 2)
    phase = np.arctan2(-ny, nx) / np.pi * blocks
    phase = np.where(y > shoulder, np.floor(phase + .5) + (y-shoulder) / (thick_y*.95), phase)
    stone_id = np.floor(phase).astype(int)
    # The grain rotates with the wedges and continues down the straight jambs.
    material = sample("stone", phase * 171 + stone_id * 47, depth * 159 + stone_id * 71)
    fine = sample("stone", phase * 516, depth * 420)
    joint = np.minimum(phase % 1, 1 - phase % 1) + material * .022
    bevel = ease((joint - .012) / .052)
    inset = ease((depth + .012 + fine*.008) / .055) * ease((1 - depth + material*.012) / .08)
    tone = 113 + 9*np.sin(stone_id * 13.62) + material * 27 + fine * 7
    tone += 16*np.exp(-((depth-.08)/.05)**2) + 10*np.exp(-((joint-.085)/.035)**2)
    tone -= 19*ease((depth-.76)/.24)
    tone = (31 + (tone - 31) * bevel) * (.93 + .07*(1-y))
    tint = np.stack((tone*.99, tone*1.005, tone*1.02), axis=-1)

    rgb = base[:, :, :3]
    if key.startswith("64x16-"):
        red, green, blue = rgb.transpose(2, 0, 1)
        turf = ease((green - np.maximum(red, blue) - 2) / 13)
        ground = sample("ground", x * 1024, y * 256)
        rgb += np.minimum(rgb, 255-rgb) * (ground * turf * .39)[:, :, None]
    else:
        rock = sample("stone", x * 1024, y * 512)
        rgb += np.minimum(rgb, 255-rgb) * (rock * .21)[:, :, None]
    rim = ease((depth + .02) / .024) * ease((1.04 - depth) / .035)
    shade = (.72 + .28 * inset)[:, :, None]
    base[:, :, :3] = rgb * (1-rim[:, :, None]) + tint * shade * rim[:, :, None]
    return Image.fromarray(np.uint8(np.clip(base.round(), 0, 255)))
