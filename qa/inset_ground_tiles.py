"""Make one shared native ground material continuous across half-texel inset UVs."""
import numpy as np
from PIL import Image, ImageFilter

GROUND_KEY = "64x64-61bff5f532d1122f02d2d7c0"
# A cut in flat terrain beside the Viking culvert splits one shared physical
# edge between U=.0078125 and a diverging UV rail. V is the same on both faces.
CULVERT_V_END = 0.40928
CULVERT_U_END = 0.15836


def smoothstep(t):
    x = np.clip(t, 0, 1)
    return x * x * (3 - 2 * x)


def restore_inset_ground(image, native_side):
    rgb = np.asarray(image.convert("RGB"), np.float32)
    height, width = rgb.shape[:2]
    if height != width or width % (2 * native_side):
        raise ValueError(f"Expected an even scaled square ground tile, got {image.size}")
    y, x = np.mgrid[:height, :width]
    u, v = (x + .5) / width, (y + .5) / height
    core = rgb
    # Continue both the original baked colour and the fine painting through the
    # seam. Opposite outside edges share an uninterrupted patch from the middle.
    for axis, phase in ((1, u), (0, v)):
        weight = smoothstep(1 - np.minimum(phase, 1 - phase) / .065)[..., None]
        core = core * (1 - weight) + np.roll(core, width // 2, axis=axis) * weight

    inset = .5 / native_side
    span = 1 - 2 * inset
    end = (CULVERT_V_END - inset) / span
    reach = (CULVERT_U_END - inset) / span
    rail = np.where(v <= end, reach * (1 - v / end), reach * smoothstep((v - .93) / .07))
    distance = np.abs((u - rail + .5) % 1 - .5)
    radius = np.minimum(.063, rail * .84)
    patch = smoothstep(1 - distance / np.maximum(radius, 1.e-8))[..., None]
    # At the conflicting rail, sample the same local neighbours as at U=0.
    # This leaves most texture detail unfiltered, including the main seam.
    peer = (u - rail) * width - .5
    i = np.floor(peer).astype(int)
    fraction = (peer - i)[..., None]
    continuation = core[y, i % width] * (1 - fraction) + core[y, (i + 1) % width] * fraction
    core = np.uint8(np.rint(np.clip(core + (continuation - core) * patch, 0, 255)))

    # UV [.5/N, 1-.5/N] spans one complete period. Resample in a wrapped
    # halo so the Lanczos kernel has the same neighbours at either endpoint.
    scale = width // native_side
    pad = native_side
    period = width - scale
    wrapped = Image.fromarray(np.pad(core, ((pad, pad), (pad, pad), (0, 0)), mode="wrap"))
    output_pad = native_side - 1
    full = period + 2 * output_pad
    inset_px = scale // 2
    start = output_pad - inset_px
    tile = wrapped.resize((full, full), Image.Resampling.LANCZOS).crop((start, start, start + width, start + height))
    tile.putalpha(image.getchannel("A"))
    return tile


def restore_marked_ground(source, painted, reference, shared):
    """Keep the original marking and a native texel around its outline."""
    a = np.asarray(source.convert("RGB"), np.int16)
    b = np.asarray(reference.convert("RGB"), np.int16)
    difference = np.max(np.abs(a - b), axis=2)
    protected = Image.fromarray(np.uint8(difference > 4) * 255).filter(ImageFilter.MaxFilter(3))
    mask = protected.resize(painted.size, Image.Resampling.BILINEAR)
    result = Image.composite(painted, shared, mask)
    result.putalpha(painted.getchannel("A"))
    return result
