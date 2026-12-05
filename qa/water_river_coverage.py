"""Author a repeatable visual water mask from the TRR01 shoreline survey."""
from __future__ import annotations

import argparse
import base64
from io import BytesIO
import json
from pathlib import Path
import textwrap

import numpy as np
from PIL import Image, ImageDraw, ImageFilter


DEV = Path(__file__).resolve().parents[1]
EVIDENCE = DEV / "evidence"
MIN_X, MIN_Z = -27.0, -32.0
MAX_X, MAX_Z = 32.0, 33.0
RATE = 20
SIZE = (int((MAX_X - MIN_X) * RATE), int((MAX_Z - MIN_Z) * RATE))
# Survey points in the entrance, eastern reach, lake, and western switchbacks.
SEEDS = ((12.2, -26.0), (24.9, -7.0), (24.3, 15.0), (-2.0, 26.5), (-23.5, 17.5), (-13.8, -8.5), (-6.5, -26.0), (-12.9, 16.0))
DRY_POINTS = ((19.3, 20.3), (0.0, -10.0), (31.0, 20.0), (-26.5, 20.0))


def pixel(x: float, z: float) -> tuple[int, int]:
    return round((x - MIN_X) * RATE - 0.5), round((z - MIN_Z) * RATE - 0.5)


def load_survey() -> tuple[list, list, list]:
    survey = EVIDENCE / "water-river-complete-survey.json"
    if survey.is_file():
        record = json.loads(survey.read_text(encoding="utf-8"))
        return record["shore"], record["solid_at_water"], record["route"]
    # The earlier survey captured the same static shoreline, plus the opening.
    legacy = (EVIDENCE / "water-river-probe.log").read_text(encoding="utf-8-sig")
    record = json.loads(legacy.split("RIVER_PROBE_START", 1)[1])
    shore = []
    for batch in record["static"]:
        if batch["name"] != "world1/link214/2s":
            continue
        indices = batch["index_buffer"]
        for start in range(0, len(indices), 3):
            shore.append([batch["positions"][k] for k in indices[start : start + 3]])
    return shore, [], []


def draw_shore(shore: list) -> Image.Image:
    barrier = Image.new("L", SIZE)
    draw = ImageDraw.Draw(barrier)
    for triangle in shore:
        draw.polygon([pixel(x, z) for x, _, z in triangle], fill=255)
    # The scene's tunnel entrances end at authored world seams. Close those
    # convex reaches there before flood-filling the shoreline's interior.
    draw.line([pixel(10.3, -30.66), pixel(13.9, -30.66)], fill=255, width=5)
    draw.line([pixel(-19.23, -14.12), pixel(-18.13, -14.51)], fill=255, width=5)
    return barrier


def enclosed_regions(barrier: Image.Image, seeds: tuple) -> tuple[Image.Image, list]:
    zones = barrier.copy()
    ImageDraw.floodfill(zones, (1, 1), 1)
    regions = []
    for index, seed in enumerate(seeds, start=2):
        start = pixel(*seed)
        existing = zones.getpixel(start)
        if existing == 0:
            ImageDraw.floodfill(zones, start, index)
            existing = index
        regions.append([seed, existing])
    return zones, regions


def draw_receipt(zones: Image.Image, route: list, regions: list) -> None:
    palette = [
        (32, 39, 46),
        (15, 23, 31),
        (47, 124, 173),
        (70, 156, 168),
        (103, 155, 97),
        (123, 124, 184),
        (147, 98, 128),
        (171, 137, 60),
        (45, 145, 118),
        (87, 141, 188),
    ] + [(32, 39, 46)] * 245 + [(108, 171, 211)]
    image = zones.copy().convert("P")
    image.putpalette([channel for color in palette for channel in color])
    image = image.convert("RGB")
    image = image.transpose(Image.Transpose.FLIP_TOP_BOTTOM)
    draw = ImageDraw.Draw(image)
    for sample in route:
        x, _, z = sample["player"]
        ix, iz = pixel(x, z)
        iz = SIZE[1] - 1 - iz
        if not 0 <= ix < SIZE[0] or not 0 <= iz < SIZE[1]:
            continue
        draw.ellipse((ix - 2, iz - 2, ix + 2, iz + 2), fill="#f6c675")
        if sample["tick"] % 100 == 0:
            draw.text((ix + 3, iz + 1), str(sample["tick"]), fill="#f6c675")
    for seed, region in regions:
        ix, iz = pixel(*seed)
        iz = SIZE[1] - 1 - iz
        draw.ellipse((ix - 4, iz - 4, ix + 4, iz + 4), outline="#ff725c", width=2)
        draw.text((ix + 6, iz), str(region), fill="#ff725c")
    image.save(EVIDENCE / "water-river-complete-map.png")


def write_profile(coverage: Image.Image, resource: Path) -> None:
    stream = BytesIO()
    coverage.save(stream, format="PNG", optimize=True)
    encoded = base64.b64encode(stream.getvalue()).decode("ascii")
    chunks = textwrap.wrap(encoded, width=110)
    data = "\n".join([f'\t"{chunks[0]}"', *(f'\t+ "{chunk}"' for chunk in chunks[1:])])
    resource.write_text(
        "extends RefCounted\n"
        "## Baked visual shoreline coverage for the native TRR01 map.\n"
        "## Rebuild with qa/water_river_coverage.py after the native shoreline survey.\n\n"
        f"const BOUNDS := Rect2({MIN_X:.1f}, {MIN_Z:.1f}, {MAX_X - MIN_X:.1f}, {MAX_Z - MIN_Z:.1f})\n"
        "const COVERAGE_PNG := (\n" + data + "\n)\n\n"
        "static func texture() -> ImageTexture:\n"
        "\tvar image := Image.new()\n"
        "\tif image.load_png_from_buffer(Marshalls.base64_to_raw(COVERAGE_PNG)) != OK:\n"
        "\t\treturn null\n"
        "\treturn ImageTexture.create_from_image(image)\n",
        encoding="utf-8",
    )


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--bake", action="store_true")
    parser.add_argument("--output", type=Path, default=DEV / "project/remaster/visuals/water_river_coverage.gd")
    args = parser.parse_args()
    shore, _, route = load_survey()
    barrier = draw_shore(shore)
    closed = barrier.filter(ImageFilter.MaxFilter(13)).filter(ImageFilter.MinFilter(13))
    zones, regions = enclosed_regions(closed, SEEDS)
    draw_receipt(zones, route, regions)
    zone_pixels = np.asarray(zones)
    counts = np.bincount(zone_pixels.ravel(), minlength=256)
    selected = {region for _, region in regions if 1 < region < 255}
    # Native foam quads surround branches, rocks and the shoreline. Their UV
    # rectangles do not bound a dry patch of terrain. Bring water underneath
    # them and rely on the original opaque banks/roots to occlude the surface.
    land = zones.copy()
    for anchor in DRY_POINTS:
        start = pixel(*anchor)
        if land.getpixel(start) == 0:
            ImageDraw.floodfill(land, start, 1)
    domain = np.asarray(land)
    wet = (domain == 0) | (domain == 255) | np.isin(domain, list(selected))
    core = Image.fromarray(np.uint8(wet * 255))
    # The source ripple outline has short rectangular notches at bank joints.
    # Close only narrow notches, then tuck the sheet into the opaque bank toe.
    quarter = core.resize((SIZE[0] // 4, SIZE[1] // 4), Image.Resampling.NEAREST)
    closed = quarter.filter(ImageFilter.MaxFilter(7)).filter(ImageFilter.MinFilter(7))
    smooth = closed.resize(SIZE, Image.Resampling.BILINEAR)
    core = Image.fromarray(np.maximum(np.asarray(core), np.asarray(smooth)))
    coverage = core.filter(ImageFilter.MaxFilter(15)).filter(ImageFilter.GaussianBlur(0.8))
    raft_samples = [r for r in route if r["state"] == 491]
    uncovered = [r["tick"] for r in raft_samples if coverage.getpixel(pixel(r["player"][0], r["player"][2])) < 128]
    print(json.dumps({
        "regions": regions,
        "raster": SIZE,
        "cells_by_region": {i: int(n) for i, n in enumerate(counts) if n},
        "route_samples": len(route),
        "raft_samples": len(raft_samples),
        "uncovered_raft_ticks": uncovered,
        "dry_points": [[point, coverage.getpixel(pixel(*point))] for point in DRY_POINTS],
    }))
    if args.bake:
        assert len(selected) == 1 and all(region in selected for _, region in regions), "Wet seeds must share one enclosed river."
        assert all(coverage.getpixel(pixel(*point)) == 0 for point in DRY_POINTS), "Dry ground or outside area is wet."
        assert route and not uncovered, "Native in-raft route must remain within the river."
        assert coverage.getpixel(pixel(22.977, -8.371)) == 255, "Eastern raft contact must be fully covered."
        for point in ((15.10, 28.09), (14.31, 27.59), (29.60, 20.69), (27.86, 14.02)):
            assert coverage.getpixel(pixel(*point)) >= 240, f"Water missing around authored roots at {point}"
        write_profile(coverage, args.output)


if __name__ == "__main__":
    main()
