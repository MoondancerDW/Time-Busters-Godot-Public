"""Audit every distinct texture, every RU/EN slot and the complete packed byte range."""
import argparse
import hashlib
import io
import json
from collections import Counter
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter


def erased_components(source, result):
    """Count original outlined islands/holes with no remaining covered cell."""
    height, width = source.shape
    total = 0
    for opaque in (True, False):
        affected = (source == opaque) & (result != source)
        seen = np.zeros_like(affected)
        directions = ((-1, 0), (1, 0), (0, -1), (0, 1))
        if opaque:
            directions += ((-1, -1), (-1, 1), (1, -1), (1, 1))
        for y, x in zip(*np.nonzero(affected)):
            if seen[y, x]:
                continue
            seen[y, x] = True
            stack = [(y, x)]
            touches_survivor = False
            while stack:
                cy, cx = stack.pop()
                for dy, dx in directions:
                    ny, nx = cy+dy, cx+dx
                    if not (0 <= ny < height and 0 <= nx < width) or source[ny, nx] != opaque:
                        continue
                    if not affected[ny, nx]:
                        touches_survivor = True
                    elif not seen[ny, nx]:
                        seen[ny, nx] = True
                        stack.append((ny, nx))
            if not touches_survivor:
                total += 1
    return total


def custom_albedos():
    # These four authored recolours intentionally add hues to their UV patches.
    from outfall_paint import OUTFALLS
    from paint_viking_door import DOOR_KEY
    from paint_palace_window import WINDOW_KEY
    return {WINDOW_KEY, DOOR_KEY, *OUTFALLS}


def unpack(archive, record):
    offset, length, width, height = record
    archive.seek(offset)
    encoded = archive.read(length)
    with Image.open(io.BytesIO(encoded)) as image:
        if image.format != "WEBP" or image.size != (width, height):
            raise ValueError(f"Bad record at {offset}")
        rgba = image.convert("RGBA")
    return rgba, encoded


def audit(source, library, output, previous=None, predictions=None, exact_native_coverage=False):
    catalog = json.loads((source / "catalog.json").read_text())
    index = json.loads((library / "painted_surfaces.json").read_text())
    used = {key for scene in catalog.values() for key in scene["bank"]}
    assert set(index) == used and len(catalog) == 116
    rows = {}
    deltas = []
    baseline_deltas = []
    changed = masked = uniform = before = after = 0
    worst = {"error": 0}
    grayscale = limited = core_tested = 0
    irregular = []
    erased = []
    core_pixels = 0
    baseline_index = {}
    old = None
    if previous:
        baseline_index = json.loads((previous / "painted_surfaces.json").read_text())
        assert set(baseline_index) == used
        old = (previous / "painted_surfaces.tbpack").open("rb")
    routes = {}
    if predictions:
        routes = json.loads((predictions / "predictions.json").read_text())["processing"]
        assert set(routes) == used
    with (library / "painted_surfaces.tbpack").open("rb") as archive:
        for key, record in index.items():
            assert record[0] == archive.tell(), key
            with Image.open(source/"originals"/(key+".png")) as src_image:
                src = src_image.convert("RGBA")
            assert key == f"{src.width}x{src.height}-{hashlib.sha256(src.tobytes()).hexdigest()[:24]}"
            hi, encoded = unpack(archive, record)
            w, h = hi.size
            assert w >= src.width*2 and h >= src.height*2 and w*src.height == h*src.width, key
            before += src.width * src.height
            after += w * h
            arr = np.asarray(src)
            tex = np.asarray(hi)
            original_alpha = arr[:, :, 3]
            output_alpha = tex[:, :, 3]
            coverage = float(abs(original_alpha.mean() - output_alpha.mean()) / 255)
            if np.any(original_alpha < 255):
                masked += 1
                if coverage > worst["error"]:
                    worst = {"key": key, "error": coverage}
                assert coverage < .015, (key, coverage)
            else:
                assert output_alpha.min() == 255, key
            flat = bool(np.all(arr == arr[0, 0]))
            if flat:
                uniform += 1
                if arr[0, 0, 3] != 0:
                    assert np.all(tex == arr[0, 0]), ("flat fill changed", key)
            else:
                changed += 1
            row = {"size": [w, h], "flat_source": flat, "alpha_coverage_error": coverage,
                   "pixel_sha256": hashlib.sha256(hi.tobytes()).hexdigest(),
                   "webp_sha256": hashlib.sha256(encoded).hexdigest()}
            visible_native = original_alpha > 0
            visible_output = output_alpha > 0
            if visible_native.any():
                native_chroma = np.ptp(arr[:, :, :3].astype(np.int16), axis=2)
                max_chroma = int(native_chroma[visible_native].max())
                output_chroma = np.ptp(tex[:, :, :3].astype(np.int16), axis=2)
                peak = int(output_chroma[visible_output].max()) if visible_output.any() else 0
                row["source_chroma"] = max_chroma
                row["output_chroma"] = peak
                if max_chroma == 0:
                    assert peak == 0, ("grayscale gained colour", key, peak)
                    grayscale += 1
                elif max_chroma <= 17:
                    # At fractional gamut bounds one output-LSB can round up.
                    assert peak <= max_chroma + 1, ("limited palette gained chroma", key, peak)
                    limited += 1
                elif key not in custom_albedos():
                    # Inside broad gray strokes, surrounded by at least four
                    # native gray samples, input colour cannot enter the filter.
                    gray_mask = (native_chroma == 0) & (original_alpha == 255)
                    # At a UV edge the tile may repeat into a coloured neighbour.
                    gray_mask[[0, -1], :] = False
                    gray_mask[:, [0, -1]] = False
                    gray = Image.fromarray(np.uint8(gray_mask)*255)
                    core = gray.filter(ImageFilter.MinFilter(9))
                    if core.getbbox():
                        interior = np.asarray(core.resize(hi.size, Image.Resampling.NEAREST)) > 0
                        core_peak = int(output_chroma[interior].max())
                        # One neutral quantization level is visually irrelevant.
                        assert core_peak <= 2, ("gray interior gained colour", key, core_peak)
                        core_tested += 1
                        core_pixels += int(np.count_nonzero(interior))
            if np.any(original_alpha == 0) and np.any(original_alpha == 255):
                # Record thresholded silhouette topology at the native sampling grid.
                avg = np.asarray(hi.getchannel("A").resize(src.size, Image.Resampling.BOX))
                flips = int(np.count_nonzero((avg >= 128) != (original_alpha >= 128)))
                row["native_silhouette_cell_changes"] = flips
                if flips:
                    lost = erased_components(original_alpha >= 128, avg >= 128)
                    if lost:
                        erased.append((key, lost))
                    irregular.append((flips / src.width / src.height, key, flips))
            if routes:
                row["reconstruction"] = routes[key]
            if not flat and (original_alpha > 128).any():
                sample = np.asarray(hi.resize(src.size, Image.Resampling.BOX), dtype=float)
                row["mean_roundtrip_color_error_255"] = float(
                    np.abs(sample[:, :, :3] - arr[:, :, :3])[original_alpha > 128].mean())
                deltas.append(row["mean_roundtrip_color_error_255"])
            if old:
                old_image, _ = unpack(old, baseline_index[key])
                if old_image.size != hi.size:
                    old_image = old_image.resize(hi.size, Image.Resampling.LANCZOS)
                old_pixels = np.asarray(old_image, dtype=np.int16)
                visible = np.maximum(tex[:, :, 3], old_pixels[:, :, 3]) > 128
                # A changed hidden RGB value under a fully transparent sprite does
                # not count as a visible improvement.
                row["changed_visible_pixels"] = int(np.count_nonzero(
                    np.any(tex != old_pixels, axis=2) & visible))
                if visible.any() and not flat:
                    delta = np.abs(tex.astype(np.int16) - old_pixels)
                    row["baseline_rgb_mae_255"] = float(delta[:, :, :3][visible].mean())
                    baseline_deltas.append(row["baseline_rgb_mae_255"])
            rows[key] = row
        assert not archive.read(1)
    if exact_native_coverage:
        assert not irregular, ("native alpha cell classification", sorted(irregular, reverse=True)[:5])
        assert not erased, ("erased native islands", erased[:5])
    if old:
        old.close()
    slot_banks = {}
    for lang in ("RU", "EN"):
        banks = {location: [rows[key]["size"] for key in scene["bank"]]
                 for location, scene in catalog.items() if location.endswith("/"+lang)}
        assert len(banks) == 58
        slot_banks[lang] = {level.split("/")[0]: len(slots) for level, slots in banks.items()}
    report = {
        "scene_language_banks": len(catalog), "slots": sum(len(scene["bank"]) for scene in catalog.values()),
        "unique": len(index), "nonuniform_source": changed, "flat_source": uniform,
        "with_alpha": masked, "worst_alpha_coverage_change": worst, "source_texels": before,
        "painted_texels": after, "median_roundtrip_rgb_change_255": float(np.median(deltas)),
        "strict_grayscale_checked": grayscale, "limited_chroma_checked": limited,
        "multicolor_with_gray_interiors_checked": core_tested,
        "gray_interior_texels_checked": core_pixels,
        "silhouette_components_lost": erased,
        "five_highest_silhouette_cell_changes_fraction": sorted(irregular, reverse=True)[:5],
        "pack_bytes": (library / "painted_surfaces.tbpack").stat().st_size,
    }
    if previous:
        report["nonuniform_with_visible_changes"] = sum(bool(row["changed_visible_pixels"])
                                                         for row in rows.values() if not row["flat_source"])
        report["nonuniform_without_visible_changes"] = [
            key for key, row in rows.items() if not row["flat_source"] and not row["changed_visible_pixels"]]
        report["median_difference_to_previous_rgb_255"] = float(np.median(baseline_deltas))
    if routes:
        report["reconstruction_routes"] = dict(Counter(routes.values()))
    print(json.dumps(report, indent=2))
    report.update({"banks": slot_banks, "images": rows})
    output.parent.mkdir(exist_ok=True, parents=True)
    output.write_text(json.dumps(report, indent=2)+"\n")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("library", type=Path)
    parser.add_argument("--out", type=Path)
    parser.add_argument("--previous", type=Path)
    parser.add_argument("--predictions", type=Path)
    parser.add_argument("--exact-native-coverage", action="store_true", help="require every original transparent/opaque texel to agree after reducing the output")
    args = parser.parse_args()
    audit(args.source, args.library, args.out or args.source/"verified.json",
          args.previous, args.predictions, args.exact_native_coverage)
