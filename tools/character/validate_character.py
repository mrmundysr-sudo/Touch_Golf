#!/usr/bin/env python3
"""Validate a Touch character package (touch-character2d/1 or /2) against docs/CHARACTER_STANDARD.md.

  python3 tools/character/validate_character.py assets/characters2d/<id> [--strict]

Exit code 0 = no errors. Warnings do not fail unless --strict. The runtime checks (hands on the club, feet planted,
views / expressions switching) are in tests/test_rig2d.gd; this checks the files.
"""
import json
import math
import os
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import standard as S  # noqa: E402

REQUIRED_JOINTS_V2 = set(S.JOINTS)
REQUIRED_PARTS_V2 = set(S.PARTS)


class Report:
    def __init__(self):
        self.errors, self.warnings, self.ok = [], [], []

    def err(self, m):
        self.errors.append(m)

    def warn(self, m):
        self.warnings.append(m)


def check_image(r, path, label, piv, tip, bone_len, fixture=False):
    if not os.path.exists(path):
        r.err(f"{label}: missing file {path}")
        return
    im = Image.open(path)
    if im.mode != "RGBA":
        r.err(f"{label}: not RGBA ({im.mode}) - needs a transparent background")
        return
    a = np.array(im)
    alpha = a[..., 3]
    if (alpha > 8).mean() < 0.02:
        r.err(f"{label}: image is (almost) empty")
    border = np.concatenate([alpha[0], alpha[-1], alpha[:, 0], alpha[:, -1]])
    if (border > 200).mean() > 0.10:
        r.err(f"{label}: drawing touches the image border ({(border > 200).mean():.0%} of the edge is opaque) - "
              "cropped art or an unremoved background")
    for name, (x, y) in (("pivot", piv), ("tip", tip)):
        if not (-2 <= x <= im.width + 2 and -2 <= y <= im.height + 2):
            r.err(f"{label}: {name} {x},{y} outside the {im.width}x{im.height} image")
        elif not (0 <= x < im.width and 0 <= y < im.height):
            r.warn(f"{label}: {name} {x},{y} on the image edge - no overlap margin past this joint")
        else:
            # the joint must be ON the drawing (or within its overlap margin), not in empty space
            x0, y0 = int(max(0, x - 12)), int(max(0, y - 12))
            if alpha[y0:int(y) + 13, x0:int(x) + 13].max() < 128:
                r.warn(f"{label}: {name} {x},{y} is not on the drawing (no paint within 12 px)")
    seg = math.dist(piv, tip)
    if bone_len and abs(seg - bone_len) / bone_len > 0.04:
        r.warn(f"{label}: pivot->tip {seg:.0f}px vs bone {bone_len:.0f}px ({(seg / bone_len - 1):+.0%}); the part "
               "will be stretched to fit")
    # light halo: semi-transparent edge pixels that are near white
    edge = (alpha > 10) & (alpha < 200)
    if edge.sum() > 50:
        light = (a[..., :3][edge].min(axis=1) > 235).mean()
        if light > 0.5:
            r.warn(f"{label}: light fringe on {light:.0%} of the edge pixels (background not fully removed)")
    # joint-marker detection: small saturated pure-colour blobs are not part of a graphite drawing
    rgb = a[..., :3].astype(int)
    # marker colours: strongly saturated AND not a skin / hair / leather hue (orange-yellow, about 8-60 deg)
    import colorsys  # noqa: F401  (documentation: hue in degrees below)
    mx, mn = rgb.max(axis=2), rgb.min(axis=2)
    r_, g_, b_ = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    d = np.maximum(mx - mn, 1)
    hue = np.where(mx == r_, ((g_ - b_) / d) % 6, np.where(mx == g_, (b_ - r_) / d + 2, (r_ - g_) / d + 4)) * 60
    sat = ((mx - mn) > 150) & ~((hue >= 8) & (hue <= 60))
    if (sat & (alpha > 200)).sum() > 0.01 * (alpha > 200).sum() and not fixture:
        r.warn(f"{label}: strongly saturated pixels ({(sat & (alpha > 200)).mean():.1%}) - joint markers or "
               "off-palette colour?")
    r.ok.append(f"{label}: {im.width}x{im.height}")


def bone_len_for(joints, part):
    if part not in S.PARTS:
        return None
    a, b = S.PARTS[part]["joints"]
    if a not in joints or b not in joints:
        return None
    return math.dist(joints[a], joints[b])


def validate(pkg, strict=False):
    r = Report()
    mpath = os.path.join(pkg, "character.json")
    if not os.path.exists(mpath):
        r.err("no character.json")
        return r
    m = json.load(open(mpath))
    fmt = m.get("format")
    if fmt not in ("touch-character2d/1", "touch-character2d/2"):
        r.err(f"unknown format {fmt}")
        return r
    if m.get("skeleton") != "humanoid2d/1":
        r.err("skeleton must be humanoid2d/1")
    for k in ("id", "name", "pixels_per_metre", "joints", "parts"):
        if k not in m:
            r.err(f"missing '{k}'")
    if r.errors:
        return r
    joints = {k: tuple(v) for k, v in m["joints"].items()}
    fixture = "TEST fixture" in str(m.get("notes", ""))
    v2 = fmt.endswith("/2")
    if v2:
        miss = REQUIRED_JOINTS_V2 - set(joints)
        if miss:
            r.err(f"missing joints {sorted(miss)}")
        h = joints.get("sole_l", (0, 0))[1] - joints.get("head_top", (0, 0))[1]
        if abs(h / (m["pixels_per_metre"] * m.get("height_m", 1.8)) - 1) > 0.05:
            r.warn(f"height {h}px does not match pixels_per_metre x height_m")
        if h < S.HEIGHT_PX * 0.9:
            r.warn(f"figure is {h}px tall; the standard is {S.HEIGHT_PX}px (lower resolution than the standard)")
        missp = REQUIRED_PARTS_V2 - set(m["parts"])
        if missp:
            r.err(f"missing parts {sorted(missp)}")
    for p, e in m["parts"].items():
        views = e["views"] if "views" in e else {"front": e}
        if "front" not in views:
            r.err(f"{p}: no front view")
        for v, ve in views.items():
            check_image(r, os.path.join(pkg, ve["texture"]), f"{v}/{p}", ve["pivot"], ve["tip"],
                        bone_len_for(joints, p) if v2 else None, fixture)
        if v2 and p in S.PARTS:
            for v in S.PARTS[p]["views"]:
                if v not in views:
                    r.warn(f"{p}: no {v} view (the runtime falls back to the nearest drawn view)")
    if v2:
        ex = m.get("expressions", {})
        for e in S.EXPRESSIONS:
            if e not in ex:
                r.warn(f"expression '{e}' missing")
        for e, ee in ex.items():
            check_image(r, os.path.join(pkg, ee["texture"]), f"expression/{e}", ee["pivot"], ee["tip"],
                        bone_len_for(joints, "head"), fixture)
    club = m.get("club", m.get("props", {}).get("club"))
    if club:
        cp = os.path.normpath(os.path.join(pkg, club))
        if not os.path.exists(cp):
            r.err(f"club {club} not found")
        else:
            c = json.load(open(cp))
            check_image(r, os.path.join(os.path.dirname(cp), c["texture"]), f"club/{c.get('id', 'club')}",
                        c["pivot"], c["tip"], None, fixture)
    return r


def main():
    pkg = sys.argv[1]
    strict = "--strict" in sys.argv
    r = validate(pkg, strict)
    for m in r.ok:
        print("  ok   ", m)
    for m in r.warnings:
        print("  WARN ", m)
    for m in r.errors:
        print("  ERROR", m)
    bad = len(r.errors) + (len(r.warnings) if strict else 0)
    print(f"{pkg}: {len(r.errors)} errors, {len(r.warnings)} warnings -> {'FAIL' if bad else 'PASS'}")
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
