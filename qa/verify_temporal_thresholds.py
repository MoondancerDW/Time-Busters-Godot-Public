"""Measure the garden's localized refraction against identically framed controls."""
from pathlib import Path
import argparse
import json
import numpy as np
from PIL import Image

def main():
    p = argparse.ArgumentParser()
    p.add_argument("directory", type=Path)
    args = p.parse_args()
    report = {}
    failures = []
    for era in ("AZ","VI","AR","TR"):
        def diff(left, right):
            def pixels(tag):
                return np.asarray(Image.open(args.directory / f"{era}-{tag}.png").convert("RGB"), dtype="int16")
            mask = np.max(np.abs(pixels(left)-pixels(right)), axis=2) > 4
            h,w = mask.shape
            middle = mask[int(.12*h):int(.88*h), int(.16*w):int(.84*w)].sum()
            return {"pixels":int(mask.sum()), "fraction":round(float(mask.mean()),6),
                    "outside_center":int(mask.sum()-middle)}
        values = {
            "approach":diff("garden-plain","garden-wave"),
            "return":diff("return-plain","return-wave"),
            "animation":diff("garden-wave","garden-later"),
            "crossing":diff("cross-plain","cross-wave")
        }
        for test in ("approach","return","animation"):
            result = values[test]
            if not .001 < result["fraction"] < .28:
                failures.append(f"{era} {test}: visible footprint {result}")
        if values["crossing"]["fraction"]>.002:
            failures.append(f"{era}: effect remained while crossing the plane")
        report[era] = values
    (args.directory / "pixel-check.json").write_text(json.dumps({"views":report,"failures":failures},indent=2))
    print(json.dumps(report,indent=2),failures)
    return int(bool(failures))
if __name__=="__main__":
    raise SystemExit(main())
