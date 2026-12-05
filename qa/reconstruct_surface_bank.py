"""Precompute the portable Real-ESRGAN AnimeVideo v3 4x pass for both game languages.

Tool release: https://github.com/xinntao/Real-ESRGAN/releases/tag/v0.2.5.0
Use the upstream 20220424 Windows distribution. Never send inputs to a service.
Cached predictions use RGB only. The runtime pack baker restores alpha independently.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import subprocess
from pathlib import Path

import numpy as np
from PIL import Image

MODEL = "realesr-animevideov3"
MODEL_SHA = {
    "realesr-animevideov3-x4.bin": "548a36f9c3f4ab8da56cd3b13badf23968bee207b396dad14d04b830e5f2ab2d",
    "realesr-animevideov3-x4.param": "850a248e7c14c27e5bd8cf7265113a9441036a7db63963bb8aa5169d788a435e",
}
# All 18 convolutions see the correct periodic or clamped neighbours.
PAD = 20
CACHE_VERSION = 1


def fill_outside(rgba):
    """Continue the paint across cutout edges for RGB inference and mip filtering."""
    rgb = rgba[:, :, :3].copy()
    known = rgba[:, :, 3] > 0
    if not known.any() or known.all():
        return rgb
    # Reflecting/clamping is applied by the caller before this expansion.
    for _ in range(PAD):
        h, w = known.shape
        data = np.pad(rgb, ((1, 1), (1, 1), (0, 0)), mode="edge")
        mask = np.pad(known, 1, mode="edge")
        count = np.zeros((h, w), np.uint8)
        sums = np.zeros((h, w, 3), np.uint16)
        for dy, dx in ((0, 1), (1, 0), (1, 2), (2, 1),
                       (0, 0), (0, 2), (2, 0), (2, 2)):
            valid = mask[dy:dy+h, dx:dx+w]
            count += valid
            sums += data[dy:dy+h, dx:dx+w] * valid[:, :, None]
        edge = ~known & (count > 0)
        if not edge.any():
            break
        rgb[edge] = (sums[edge] + count[edge, None] // 2) // count[edge, None]
        known |= edge
    return rgb


def source_pixels(path, key):
    with Image.open(path) as image:
        src = image.convert("RGBA")
    if f"{src.width}x{src.height}-{hashlib.sha256(src.tobytes()).hexdigest()[:24]}" != key:
        raise ValueError(f"Source digest differs: {key}")
    return src, np.asarray(src)


def periodic_axis(pixels, axis):
    # Only use a wrap at a plausible tile boundary. A face or a UV island ending
    # in a different colour on the opposite edge must keep its own contour.
    a = pixels.astype(np.int16)
    edge = np.abs(a.take(0, axis) - a.take(-1, axis)).mean()
    inside = np.abs(np.diff(a, axis=axis)).mean()
    return edge <= max(7.5, inside * 1.8)


def prepare_input(pixels, world):
    result = pixels
    for axis in (0, 1):
        widths = [(0, 0)] * 3
        widths[axis] = (PAD, PAD)
        mode = "wrap" if world and periodic_axis(pixels, axis) else "edge"
        result = np.pad(result, widths, mode)
    return Image.fromarray(fill_outside(result))


def predict(source, cache, engine):
    catalog = json.loads((source / "catalog.json").read_text())
    keys = sorted({key for scene in catalog.values() for key in scene["bank"]})
    world = {sc["bank"][int(i)] for sc in catalog.values() for i in sc["world"]
             if 0 <= int(i) < len(sc["bank"])}
    model_dir = engine.parent / "models"
    for filename, digest in MODEL_SHA.items():
        if hashlib.sha256((model_dir / filename).read_bytes()).hexdigest() != digest:
            raise ValueError("Unexpected upstream model " + filename)
    in_dir = cache / "padded-input"
    out_dir = cache / "padded-prediction"
    in_dir.mkdir(mode=0o755, parents=True, exist_ok=True)
    out_dir.mkdir(mode=0o755, parents=True, exist_ok=True)
    report = {"version": CACHE_VERSION, "model": MODEL, "weights": MODEL_SHA,
              "pad": PAD, "bank_count": len(catalog), "keys": len(keys),
              "processing": {}, "upstream_release": "v0.2.5.0"}
    for key in keys:
        src, rgba = source_pixels(source / "originals" / (key + ".png"), key)
        rgb = rgba[:, :, :3]
        valid = rgba[:, :, 3] > 0
        # A single RGB colour (or an empty image) carries no albedo detail.
        # Independently reconstruct any informative alpha mask in the baker.
        if not valid.any() or np.all(rgb[valid] == rgb[valid][0]):
            report["processing"][key] = "constant_albedo"
            continue
        prepare_input(rgba, key in world).save(in_dir / (key + ".png"), compress_level=1)
        report["processing"][key] = "sr"
    expected = {key for key, route in report["processing"].items() if route == "sr"}
    if {p.stem for p in in_dir.glob("*.png")} != expected:
        raise ValueError("Stale predictions directory; use a fresh cache")
    # Keep one process and one inference queue to avoid VRAM spikes at level transitions.
    cmd = [str(engine), "-i", str(in_dir.resolve()), "-o", str(out_dir.resolve()),
           "-m", str(model_dir), "-n", MODEL, "-s", "4", "-t", "256", "-j", "1:1:1", "-f", "png"]
    print(f"Upscaling {len(expected)} texture albedos with {MODEL}", flush=True)
    with (cache / "inference.log").open("w") as log:
        subprocess.run(cmd, check=True, stdout=log, stderr=subprocess.STDOUT, timeout=3600)
    if {p.stem for p in out_dir.glob("*.png")} != expected:
        raise ValueError("Missing or unexpected model predictions")
    for key in expected:
        w, h = map(int, key.split("-")[0].split("x"))
        with Image.open(out_dir / (key + ".png")) as predicted:
            if predicted.size != ((w+2*PAD)*4, (h+2*PAD)*4):
                raise ValueError("Prediction dimensions: " + key)
            predicted.verify()
    (cache / "predictions.json").write_text(json.dumps(report, indent=2))
    print("Validated all predictions.", flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("cache", type=Path)
    parser.add_argument("engine", type=Path)
    a = parser.parse_args()
    predict(a.source, a.cache, a.engine.resolve())
