"""Bake hand-painted material detail into the native albedo, before mip generation.

The native palette and vertex lighting carry the hue. Only band-limited luminance
from a material tile is transferred. Shared keys receive identical artwork across
languages, levels, material blends and animated aliases.
"""
from functools import lru_cache
import argparse
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

ROOT = Path(__file__).parent
LAYOUT = {"ground": (0, 0), "stone": (1, 0), "leaves": (0, 1), "wood": (1, 1)}
FAMILIES = json.loads((ROOT / "world_material_families.json").read_text())


@lru_cache(maxsize=4)
def periodic_paint(family):
    """Overlap opposite half-tiles with cosine windows, keeping the join periodic."""
    with Image.open(ROOT / "material_paint_atlas.webp") as atlas:
        col, row = LAYOUT[family]
        side = min(atlas.size) // 2
        left = col * side
        top = row * side
        tile = atlas.crop((left + 5, top + 5, left + side - 5, top + side - 5))
        light = np.asarray(tile.convert("L").resize((512, 512), Image.Resampling.LANCZOS), dtype=np.float32)
    weight = (0.5 - 0.5 * np.cos(np.arange(512, dtype=np.float32) * (2 * np.pi / 512))) ** 0.65
    horizontal = light * weight + np.roll(light, 256, axis=1) * (1 - weight)
    stitched = horizontal * weight[:, None] + np.roll(horizontal, 256, axis=0) * (1 - weight[:, None])
    # Suppress the macro lighting of the reference painting without trimming its strokes.
    padded = np.pad(stitched, 48, mode="wrap")
    diffuse = Image.fromarray(padded.round().astype(np.uint8)).filter(ImageFilter.GaussianBlur(14))
    band = stitched - np.asarray(diffuse, dtype=np.float32)[48:-48, 48:-48]
    extent = max(10, float(np.percentile(np.abs(band), 92)))
    normalized = np.tanh(band / extent)
    return Image.fromarray(np.uint8(np.clip(128 + normalized * 125, 0, 255)))


@lru_cache(maxsize=48)
def strokes(family, size):
    source = periodic_paint(family)
    return (np.asarray(source.resize(size, Image.Resampling.LANCZOS), dtype=np.float32) - 128) / 125


# The inset texture coordinates on either side of the cottage facade are different.
# Each pair gives U at the top/bottom of the painted quad, from the native mesh.
TIMBER_JOINS = {
    "64x64-338c0c31570240c9d7028b56": ((0.050276, 0.050276), (0.930423, 0.961305)),
}


def match_timber_join(rgb, rails):
    """Continue the same fine plank strokes across the two native UV boundaries."""
    h, w = rgb.shape[:2]
    v = (np.arange(h, dtype=np.float32) + 0.5) / h
    t = np.clip((v - 0.5 / 64) / (1 - 1 / 64), 0, 1)
    centers = [(top + (bottom - top) * t) * w - 0.5 for top, bottom in rails]
    row = np.arange(h)[:, None]
    col = np.arange(w, dtype=np.float32)[None, :]
    painted = rgb.copy()
    for own, other in (centers, centers[::-1]):
        distance = col - own[:, None]
        near = np.clip(1 - np.abs(distance) / (0.065 * w), 0, 1)
        weight = (0.5 * near**2 * (3 - 2 * near))[:, :, None]
        # Sample at the same signed distance to the joint. The edge and its
        # first derivative then agree on both faces without blurring the grain.
        peer = np.clip(other[:, None] + distance, 0, w - 1)
        a = np.floor(peer).astype(np.int32)
        f = (peer - a)[:, :, None]
        grain = rgb[row, a] * (1 - f) + rgb[row, np.minimum(a + 1, w - 1)] * f
        painted += (grain - rgb) * weight
    return painted


def apply(key, src, image):
    family = FAMILIES.get(key)
    if family is None:
        return image
    # Room-spanning surfaces can expose one small TIM across an entire player's height.
    # Eight output texels per native texel give the painted marks independent samples.
    factor = min(8, max(1, 512 // max(src.size)))
    size = tuple(max(original * factor, current) for original, current in zip(src.size, image.size))
    rgba = image.convert("RGBA")
    if rgba.size != size:
        rgba = rgba.resize(size, Image.Resampling.LANCZOS)
    texels = np.array(rgba, dtype=np.float32)
    rgb = texels[:, :, :3]
    if family == "leaf_on_stone":
        # Place leaves only in the painted moss/ivy, including strongly shadowed greens.
        red, green, blue = rgb.transpose(2, 0, 1)
        foliage = np.clip((green - np.maximum(red, blue) - 2) / 13, 0, 1)
        field = (strokes("leaves", size) * 0.34 * foliage
                 + strokes("stone", size) * 0.22 * (1 - foliage))
    elif family == "ground_marking":
        # These native tiles share the common ground pixels underneath flowers,
        # stepping stones and quest signs. Paint only the shared substrate.
        with Image.open(ROOT / "ground_reference.png") as original:
            ref = np.asarray(original.convert("RGB"), dtype=np.int16)
        diff = np.abs(np.asarray(src.convert("RGB"), dtype=np.int16) - ref).max(axis=2)
        coverage = Image.fromarray(np.uint8(255 * np.clip((22 - diff) / 17, 0, 1)))
        mask = np.asarray(coverage.resize(size, Image.Resampling.BILINEAR), dtype=np.float32) / 255
        field = strokes("ground", size) * 0.39 * mask
    elif family in ("upright_wood", "wood"):
        grain = strokes("wood", size[::-1]).T if family == "upright_wood" else strokes("wood", size)
        red, green, blue = rgb.transpose(2, 0, 1)
        # Native cottage facades, doors and chests combine planks, painted glazing
        # and bright brass hardware in one UV cell.
        glass = np.clip((blue - red - 3) / 16, 0, 1)
        brass = np.clip((green - blue - 21) / 30, 0, 1) * np.clip((green - red * 0.7) / 22, 0, 1)
        field = grain * 0.26 * (1 - glass) * (1 - brass)
    else:
        tile, strength = {
            "ground": ("ground", 0.39), "leaves": ("leaves", 0.38),
            "needles": ("ground", 0.31), "stone": ("stone", 0.24), "snow": ("stone", 0.095),
        }[family]
        field = strokes(tile, size) * strength

    # Modulate by local brightness; pure blacks, pure whites and cutout alpha stay intact.
    headroom = np.minimum(rgb, 255 - rgb)
    texels[:, :, :3] = rgb + headroom * field[:, :, None]
    if key in TIMBER_JOINS:
        texels[:, :, :3] = match_timber_join(texels[:, :, :3], TIMBER_JOINS[key])
    return Image.fromarray(texels.round().astype(np.uint8))


def bake_props(output):
    """Ready-to-sample seamless albedos for the three vertex-tinted scenery materials."""
    output.mkdir(parents=True, exist_ok=True)
    size = (512, 512)
    v, u = np.mgrid[:512, :512] * (2 * np.pi / 512)
    wood = strokes("wood", size)
    stone = strokes("stone", size)
    grain = np.sin(11 * v + 1.7 * np.sin(2 * u) + 0.65 * np.sin(3 * u + v))
    brush = np.sin(15 * v + 0.32 * np.sin(3 * u))
    weave = np.sin(28 * v + 0.9 * np.sin(u)) * np.cos(24 * u)
    materials = {
        "wood": 222 - 17 * np.clip((grain - 0.66) / 0.32, 0, 1) + 29 * wood,
        "workshop": 226 + 8 * weave + 15 * wood + 6 * stone,
        "ceramic": 235 + 5 * brush + 9 * stone,
    }
    for family, value in materials.items():
        tile = Image.fromarray(np.uint8(np.clip(value.round(), 0, 255))).convert("RGB")
        tile.save(output / ("prop_" + family + ".webp"), "WEBP", lossless=True, method=4)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Bake painted wood, ceramic and workshop surfaces.")
    parser.add_argument("--props", type=Path, required=True)
    bake_props(parser.parse_args().props)
