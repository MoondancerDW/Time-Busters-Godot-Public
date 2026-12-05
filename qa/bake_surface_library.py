"""Build the portable RGBA bank using validated learned colour and original coverage."""
from __future__ import annotations

import argparse
import io
import json
from functools import lru_cache
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

from inset_ground_tiles import GROUND_KEY, restore_inset_ground, restore_marked_ground
from paint_material_features import FAMILIES, apply as paint_features
from outfall_paint import OUTFALLS, paint_rim
from paint_palace_window import WINDOW_KEY, paint_window
from paint_viking_door import DOOR_KEY, paint_door
from reconstruct_surface_bank import CACHE_VERSION, MODEL_SHA, PAD, predict, source_pixels


def reconstruct_coverage(src, size):
    alpha = src.getchannel("A")
    minimum, maximum = alpha.getextrema()
    if minimum == maximum:
        return alpha.resize(size, Image.Resampling.NEAREST)
    # Smooth a continuous coverage field to remove stair-steps along broad curves.
    scale = size[0] / src.width
    nearest = alpha.resize(size, Image.Resampling.NEAREST)
    broad = np.asarray(nearest.filter(ImageFilter.GaussianBlur(.85 * scale)), dtype=np.float64) / 255
    narrow = np.asarray(nearest.filter(ImageFilter.GaussianBlur(.42 * scale)), dtype=np.float64) / 255
    solid = np.asarray(alpha) > 127
    padded = np.pad(solid, 1, mode="edge")
    up, down = padded[:-2, 1:-1], padded[2:, 1:-1]
    left, right = padded[1:-1, :-2], padded[1:-1, 2:]
    # Use less smoothing on single-texel branches, serifs or gaps in railings.
    thin_ink = solid & ((~up & ~down) | (~left & ~right))
    thin_gap = ~solid & ((up & down) | (left & right))
    guard = Image.fromarray(np.uint8(thin_ink | thin_gap) * 255).resize(size, Image.Resampling.BICUBIC)
    weight = np.asarray(guard.filter(ImageFilter.GaussianBlur(.30 * scale)), dtype=np.float64) / 255
    field = narrow * weight + broad * (1 - weight)
    desired = solid.mean() * field.size

    def coverage(threshold):
        edge = np.clip((field - threshold) / .18 + .5, 0, 1)
        return edge * edge * (3 - 2 * edge)

    low, high = .1, .9
    for _ in range(16):
        mid = (low + high) * .5
        if coverage(mid).sum() > desired:
            low = mid
        else:
            high = mid
    return Image.fromarray(np.uint8(np.rint(coverage((low + high) * .5) * 255)))



def reconstruct(src, key, cache, route):
    scale = 4 if max(src.size) <= 256 else 2
    size = (src.width * scale, src.height * scale)
    alpha = reconstruct_coverage(src, size)
    if route == "constant_albedo":
        arr = np.asarray(src)
        visible = arr[:, :, 3] > 0
        color = arr[:, :, :3][visible][0] if visible.any() else arr[0, 0, :3]
        output = Image.new("RGB", size, tuple(int(c) for c in color))
    elif route == "sr":
        border = PAD * 4
        crop = (border, border, (PAD + src.width)*4, (PAD + src.height)*4)
        with Image.open(cache / "padded-input" / (key + ".png")) as padded:
            native = padded.convert("RGB")
        with Image.open(cache / "padded-prediction" / (key + ".png")) as predicted:
            hi = predicted.convert("RGB")
        if hi.size != (native.width*4, native.height*4):
            raise ValueError(f"Incorrect upscale dimensions: {key}")
        # Restore the original broad hue, palette and lighting, while keeping
        # the model's reconstruction of painted linework at fine scales.
        ref = native.resize(hi.size, Image.Resampling.LANCZOS)
        model = np.asarray(hi.crop(crop), dtype=np.float32)
        target = np.asarray(ref.crop(crop), dtype=np.float32)
        tone_ref = np.asarray(ref.filter(ImageFilter.GaussianBlur(4.0)).crop(crop), dtype=np.float32)
        tone_model = np.asarray(hi.filter(ImageFilter.GaussianBlur(4.0)).crop(crop), dtype=np.float32)
        detail = model - target + tone_ref - tone_model
        # Limit large excursions near fine lettering or strong outlines. This
        # keeps the source legible without forcing colours to a 5-bit palette.
        # PC uses grayscale textures tinted by vertex colours. Only transfer
        # predicted luminance, keeping the native chroma even along outlines
        # in a multicolour sprite. Neural ringing cannot introduce a hue.
        luma = detail @ np.asarray([.2126, .7152, .0722], dtype=np.float32)
        corrected = target + (.92 * 68.0 * np.tanh(luma / 68.0))[:, :, None]
        output = Image.fromarray(np.uint8(np.rint(np.clip(corrected, 0, 255))))
        if output.size != size:
            output = output.resize(size, Image.Resampling.LANCZOS)
    else:
        raise ValueError(f"Unknown reconstruction policy: {key} {route}")
    output.putalpha(alpha)
    return output


def limit_palette_chroma(image, limit):
    arr = np.asarray(image).copy()
    rgb = arr[:, :, :3].astype(np.float32)
    luma = rgb @ np.asarray([.2126, .7152, .0722], dtype=np.float32)
    extent = np.ptp(rgb, axis=2)
    gain = np.minimum(1.0, limit / np.maximum(extent, 1.0))
    corrected = luma[:, :, None] + (rgb - luma[:, :, None]) * gain[:, :, None]
    arr[:, :, :3] = np.uint8(np.rint(np.clip(corrected, 0, 255)))
    return Image.fromarray(arr)


def preserve_native_coverage(image, src):
    """Keep the original occupancy at each native texel and its total area.

    Very fine raster hatching and punctuation can contain single-texel islands or
    holes. Only move coverage where the reconstructed contour would change their
    classification when filtered back to the original grid.
    """
    src_alpha = np.asarray(src.getchannel("A"))
    if src_alpha.min() == src_alpha.max():
        return image
    alpha = image.getchannel("A")
    solid = src_alpha > 127
    samples = np.asarray(alpha.resize(src.size, Image.Resampling.BOX)) >= 128
    if np.array_equal(samples, solid):
        return image

    # Artistic overrides can have non-integer scale; use a temporary integer
    # grid to express the same per-cell coverage constraints if one has a mask.
    scale = max(1, round(image.width / src.width))
    grid = (src.width * scale, src.height * scale)
    if alpha.size != grid:
        alpha = alpha.resize(grid, Image.Resampling.LANCZOS)
    tex = np.asarray(alpha, dtype=np.float64).reshape(src.height, scale, src.width, scale) / 255
    mean = tex.mean(axis=(1, 3))
    lower = solid.astype(np.float64) * .58
    upper = np.where(solid, 1.0, .42)
    # Distribute any infinitesimal coverage correction over existing contour
    # cells. Opaque paint and open background away from the contour stay exact.
    boundary = np.abs(mean - solid) > .00001
    mobility = np.maximum(.25, 4 * mean * (1 - mean)) * boundary
    desired = float(solid.sum())
    low, high = -4.0, 4.0
    for _ in range(24):
        mid = (low + high) / 2
        if np.clip(mean + mid * mobility, lower, upper).sum() < desired:
            low = mid
        else:
            high = mid
    target = np.clip(mean + (low + high) / 2 * mobility, lower, upper)
    add = np.maximum(target - mean, 0) / np.maximum(1 - mean, 1e-8)
    remove = np.maximum(mean - target, 0) / np.maximum(mean, 1e-8)
    corrected = tex * (1 - remove[:, None, :, None]) + (1 - tex) * add[:, None, :, None]
    pixels = np.uint8(np.rint(255 * corrected.reshape(grid[1], grid[0])))
    shaped = Image.fromarray(pixels)
    if shaped.size != image.size:
        shaped = shaped.resize(image.size, Image.Resampling.LANCZOS)
    if not np.array_equal(np.asarray(shaped.resize(src.size, Image.Resampling.BOX)) >= 128, solid):
        raise ValueError(f"Unable to retain native coverage at {src.size} -> {image.size}")
    result = image.copy()
    result.putalpha(shaped)
    return result



def painted_artwork(src, key, cache, route):
    emission = None
    image = reconstruct(src, key, cache, route)
    image = paint_features(key, src, image)
    if key == WINDOW_KEY:
        image, emission = paint_window(image)
    if key == DOOR_KEY:
        image = paint_door(image)
    if key in OUTFALLS:
        image = paint_rim(image, key)
    # Some nominally gray PSX surfaces decode to 8 or 9 levels of
    # chroma in RGB565. Cap ringing on these limited palettes after
    # material painting and the final resize as well.
    pixels = np.asarray(src)
    visible = pixels[:, :, 3] > 0
    if visible.any():
        original = pixels[:, :, :3][visible].astype(np.int16)
        chroma_limit = int(np.ptp(original, axis=1).max())
        if chroma_limit <= 17:
            image = limit_palette_chroma(image, chroma_limit)
    return preserve_native_coverage(image, src), emission


@lru_cache(maxsize=1)
def shared_ground_tile(cache):
    source, pixels = source_pixels(Path(__file__).with_name("ground_reference.png"), GROUND_KEY)
    image, _ = painted_artwork(source, GROUND_KEY, cache, "sr")
    shared = restore_inset_ground(image, source.width)
    limit = int(np.ptp(pixels[:, :, :3].astype(np.int16), axis=2).max())
    return source, limit_palette_chroma(shared, limit)


def restored_image(src, key, cache, route):
    if key == GROUND_KEY:
        return shared_ground_tile(cache)[1], None
    image, emission = painted_artwork(src, key, cache, route)
    if FAMILIES.get(key) == "ground_marking":
        reference, shared = shared_ground_tile(cache)
        image = restore_marked_ground(src, image, reference, shared)
    return image, emission


def bake(source, output, cache, emission_path=None):
    catalog = json.loads((source / "catalog.json").read_text())
    keys = sorted({key for scene in catalog.values() for key in scene["bank"]})
    predictions = json.loads((cache / "predictions.json").read_text())
    routes = predictions["processing"]
    if (set(routes) != set(keys) or predictions["version"] != CACHE_VERSION
            or predictions["weights"] != MODEL_SHA or predictions["pad"] != PAD):
        raise ValueError("Prediction cache is stale or covers a different bank")
    output.mkdir(exist_ok=True, parents=True)
    pack = output / "painted_surfaces.tbpack"
    index_path = output / "painted_surfaces.json"
    emission_path = emission_path or output / "palace_window_emission.webp"
    if WINDOW_KEY in keys:
        emission_path.parent.mkdir(exist_ok=True, parents=True)
    index = {}
    with pack.with_suffix(".tbpack.pending").open("wb") as archive:
        for key in keys:
            src, _ = source_pixels(source / "originals" / (key + ".png"), key)
            image, emission = restored_image(src, key, cache, routes[key])
            if emission is not None:
                emission.save(emission_path.with_suffix(".webp.pending"), "WEBP", lossless=True, method=1)
            buffer = io.BytesIO()
            image.save(buffer, "WEBP", lossless=True, method=1, exact=True)
            encoded = buffer.getvalue()
            index[key] = [archive.tell(), len(encoded), image.width, image.height]
            archive.write(encoded)
    index_path.with_suffix(".json.pending").write_text(json.dumps(index, separators=(",", ":"))+"\n")
    pack.with_suffix(".tbpack.pending").replace(pack)
    if WINDOW_KEY in index:
        emission_path.with_suffix(".webp.pending").replace(emission_path)
    index_path.with_suffix(".json.pending").replace(index_path)
    print(f"{len(catalog)} banks, {len(index)} unique images, {pack.stat().st_size} bytes")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--predictions", type=Path, help="directory for checked intermediate model output")
    parser.add_argument("--engine", type=Path, help="path to the upstream NCNN portable executable")
    parser.add_argument("--emission", type=Path, help="destination of the separate Arabian window emission map")
    args = parser.parse_args()
    cache = args.predictions or args.source / "predictions"
    if not (cache / "predictions.json").is_file():
        if not args.engine:
            parser.error("Pass --engine for the first bake, or --predictions for a validated cache")
        predict(args.source, cache, args.engine.resolve())
    bake(args.source, args.output, cache, args.emission)


if __name__ == "__main__":
    main()
