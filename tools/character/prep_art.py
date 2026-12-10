#!/usr/bin/env python3
"""Prepare generated character artwork for import: a reproducible, per-character RECIPE of corrections.

  python3 tools/character/prep_art.py <recipe.json> <raw_art_dir> <out_dir>      # apply -> PNGs + pivots.json
  python3 tools/character/prep_art.py --grid <image> <out.png> [step]             # measuring grid for pivots

Generated images rarely meet a spec exactly. Rather than hand-editing pixels, each fix is a recipe step, so the
whole character can be rebuilt from the raw art at any time, and the same steps work for the next character.

Recipe: {"joints": {...optional per-character rest joints...}, "z": {part: z}, "assets": {"front__torso": {"src": "front__torso.png", "ops": [...], "pivot": [x, y], "tip": [x, y]}}}
pivot / tip are in the coordinates of the image AFTER all ops (measure them on a --grid of the prepared image, or
give them in source coordinates with "pivot_src" - ops that move pixels (mirror, rotate, crop) transform them).

Ops (applied in order):
  {"op": "bg", "mode": "white"|"checker"|"keep", "tol": 28}  background -> transparent (border-connected flood fill;
        "checker" also removes the fake grey/white transparency checkerboard some generators paint in)
  {"op": "mirror"}                                  flip horizontally (e.g. a 3/4 view drawn facing the wrong way)
  {"op": "rotate", "deg": 90}                       counter-clockwise, canvas expands
  {"op": "crop", "box": [x0, y0, x1, y1]}            (a box past the image pads with transparency)
  {"op": "scale", "sx": 0.7, "sy": 1.0}             change proportions (e.g. slim an over-wide forearm)
  {"op": "erase", "poly": [[x, y], ...], "feather": 6}   make a region transparent (cuffs, watermarks, hems)
  {"op": "fade", "edge": "top"|"bottom"|"left"|"right", "px": 40}   soft alpha ramp at an edge (overlap ends)
  {"op": "match_color", "ref": "front__torso.png", "ref_box": [..], "box": [..] | null, "strength": 1.0}
        shift the mean / spread of the part's colour (Lab) to a reference region - consistent fabric colour
  {"op": "patch", "ellipse": [cx, cy, rx, ry], "from_offset": [dx, dy], "feather": 12}
        cover a region with texture from (x+dx, y+dy) of the same drawing (empty armholes, stray marks)
  {"op": "keep_largest"}                            drop stray specks / separate bits after background removal
"""
import json
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont
from scipy import ndimage


# ------------------------------------------------------------------------------------------------ background
def _flood(mask):
    lab, _ = ndimage.label(mask)
    edge = np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))
    return np.isin(lab, edge[edge > 0])


def remove_bg(im, mode="white", tol=28):
    a = np.array(im.convert("RGBA")).astype(np.float32)
    if mode == "keep":
        return Image.fromarray(a.astype(np.uint8))
    rgb = a[..., :3]
    if mode == "checker":
        mx, mn = rgb.max(axis=2), rgb.min(axis=2)
        cand = (mn > 255 - 3 * tol) & ((mx - mn) < 14)          # bright, neutral (white or light grey squares)
    else:
        border = np.concatenate([rgb[0], rgb[-1], rgb[:, 0], rgb[:, -1]])
        bg = np.median(border, axis=0)
        cand = np.abs(rgb - bg).max(axis=2) <= tol
    if a[..., 3].min() < 250:                                  # existing alpha: also treat transparent as bg
        cand |= a[..., 3] < 10
    bgm = _flood(cand)
    # close pin-holes in the figure, keep anti-aliased edge: alpha from distance to the background
    fig = ~bgm
    fig = ndimage.binary_fill_holes(fig) if mode != "keep" else fig
    dist = ndimage.distance_transform_edt(fig)
    alpha = np.clip(dist / 1.6, 0, 1)
    if a[..., 3].min() < 250:
        alpha = np.minimum(alpha, a[..., 3] / 255.0)
    # de-fringe edge colour (remove the light background mixed into anti-aliased pixels)
    edge = (alpha > 0) & (alpha < 1)
    light = np.array([250.0, 250.0, 250.0])
    for c in range(3):
        ch = rgb[..., c]
        ch[edge] = np.clip((ch[edge] - light[c] * (1 - alpha[edge])) / np.maximum(alpha[edge], 0.3), 0, 255)
    a[..., 3] = alpha * 255
    return Image.fromarray(a.astype(np.uint8))


def keep_largest(im):
    a = np.array(im)
    lab, n = ndimage.label(a[..., 3] > 40)
    if n > 1:
        sizes = ndimage.sum(np.ones_like(lab), lab, range(1, n + 1))
        keep = 1 + int(np.argmax(sizes))
        a[..., 3] = np.where(ndimage.binary_dilation(lab == keep, iterations=3), a[..., 3], 0)
    return Image.fromarray(a)


# ------------------------------------------------------------------------------------------------ colour
def _to_lab(rgb):
    import cv2
    return cv2.cvtColor(rgb.astype(np.uint8)[None], cv2.COLOR_RGB2LAB)[0].astype(np.float32)


def _from_lab(lab):
    import cv2
    return cv2.cvtColor(np.clip(lab, 0, 255).astype(np.uint8)[None], cv2.COLOR_LAB2RGB)[0]


def match_color(im, ref_im, ref_box, box, strength):
    a = np.array(im)
    r = np.array(ref_im.convert("RGBA"))
    if ref_box:
        x0, y0, x1, y1 = ref_box
        r = r[y0:y1, x0:x1]
    rp = r[..., :3][r[..., 3] > 200] if r.shape[-1] == 4 else r[..., :3].reshape(-1, 3)
    m = a[..., 3] > 200
    if box:
        bm = np.zeros_like(m)
        x0, y0, x1, y1 = box
        bm[y0:y1, x0:x1] = True
        m &= bm
    if m.sum() < 50 or len(rp) < 50:
        return im
    src = _to_lab(a[..., :3][m])
    ref = _to_lab(rp)
    out = (src - src.mean(0)) * (ref.std(0) / np.maximum(src.std(0), 1e-3)) + ref.mean(0)
    out = src + (out - src) * strength
    a[..., :3][m] = _from_lab(out)
    return Image.fromarray(a)


# ------------------------------------------------------------------------------------------------ ops
def apply(recipe_path, raw, out):
    R = json.load(open(recipe_path))
    os.makedirs(out, exist_ok=True)
    pivots = {}
    for name, spec in R["assets"].items():
        im = Image.open(os.path.join(raw, spec.get("src", name + ".png")))
        pts = {k: np.array(spec[k + "_src"], float) for k in ("pivot", "tip") if k + "_src" in spec}
        for op in spec.get("ops", []):
            o = op["op"]
            if o == "bg":
                im = remove_bg(im, op.get("mode", "white"), op.get("tol", 28))
            elif o == "mirror":
                im = im.transpose(Image.FLIP_LEFT_RIGHT)
                for k in pts:
                    pts[k][0] = im.width - 1 - pts[k][0]
            elif o == "rotate":
                w, h = im.size
                im = im.rotate(op["deg"], expand=True, resample=Image.BICUBIC)
                t = np.deg2rad(op["deg"])
                for k in pts:
                    x, y = pts[k] - (w / 2, h / 2)
                    pts[k] = np.array([x * np.cos(t) + y * np.sin(t), -x * np.sin(t) + y * np.cos(t)]) + \
                        (im.width / 2, im.height / 2)
            elif o == "scale":
                sx, sy = op.get("sx", 1.0), op.get("sy", 1.0)
                im = im.resize((max(1, round(im.width * sx)), max(1, round(im.height * sy))), Image.LANCZOS)
                for k in pts:
                    pts[k] = pts[k] * (sx, sy)
            elif o == "crop":
                im = im.crop(tuple(op["box"]))
                for k in pts:
                    pts[k] = pts[k] - op["box"][:2]
            elif o == "erase":
                m = Image.new("L", im.size, 0)
                ImageDraw.Draw(m).polygon([tuple(p) for p in op["poly"]], fill=255)
                if op.get("feather", 0):
                    m = m.filter(ImageFilter.GaussianBlur(op["feather"]))
                a = np.array(im.convert("RGBA"))
                a[..., 3] = (a[..., 3] * (1 - np.array(m) / 255.0)).astype(np.uint8)
                im = Image.fromarray(a)
            elif o == "fade":
                a = np.array(im.convert("RGBA")).astype(np.float32)
                al = a[..., 3]
                ys, xs = np.nonzero(al > 20)
                px = op["px"]
                if op["edge"] in ("top", "bottom"):
                    lim = ys.min() if op["edge"] == "top" else ys.max()
                    d = (np.arange(al.shape[0]) - lim) * (1 if op["edge"] == "top" else -1)
                    ramp = np.clip(d / px, 0, 1)[:, None]
                else:
                    lim = xs.min() if op["edge"] == "left" else xs.max()
                    d = (np.arange(al.shape[1]) - lim) * (1 if op["edge"] == "left" else -1)
                    ramp = np.clip(d / px, 0, 1)[None, :]
                a[..., 3] = al * ramp
                im = Image.fromarray(a.astype(np.uint8))
            elif o == "match_color":
                im = match_color(im.convert("RGBA"), Image.open(os.path.join(raw, op["ref"])),
                                 op.get("ref_box"), op.get("box"), op.get("strength", 1.0))
            elif o == "patch":
                # cover a region (e.g. an empty armhole) with texture copied from elsewhere in the same drawing
                a = np.array(im.convert("RGBA"))
                cx, cy, rx, ry = op["ellipse"]
                dx, dy = op["from_offset"]
                m = Image.new("L", im.size, 0)
                ImageDraw.Draw(m).ellipse([cx - rx, cy - ry, cx + rx, cy + ry], fill=255)
                m = np.array(m.filter(ImageFilter.GaussianBlur(op.get("feather", 12)))) / 255.0
                src = np.roll(np.roll(a, -dy, axis=0), -dx, axis=1)
                keep = a[..., 3:4] / 255.0          # only where the drawing is opaque
                w = (m[..., None] * keep)
                a[..., :3] = (a[..., :3] * (1 - w) + src[..., :3] * w).astype(np.uint8)
                im = Image.fromarray(a)
            elif o == "keep_largest":
                im = keep_largest(im.convert("RGBA"))
            else:
                raise ValueError(f"{name}: unknown op {o}")
        im = im.convert("RGBA")
        im.save(os.path.join(out, name + ".png"))
        p = {k: [round(float(v[0]), 1), round(float(v[1]), 1)] for k, v in pts.items()}
        p.update({k: spec[k] for k in ("pivot", "tip") if k in spec})
        if "pivot" in p and "tip" in p:
            pivots[name] = {"pivot": p["pivot"], "tip": p["tip"]}
        print(f"{name:30s} {im.width}x{im.height}  {pivots.get(name, '')}")
    json.dump(pivots, open(os.path.join(out, "pivots.json"), "w"), indent=1)
    # character-level overrides travel with the prepared art: joints (proportions), z (draw order), props
    ov = {k: R[k] for k in ("joints", "z", "prop_z", "props", "notes", "view_extra") if k in R}
    json.dump(ov, open(os.path.join(out, "character_overrides.json"), "w"), indent=1)


def grid(path, out, step=50):
    im = Image.open(path).convert("RGBA")
    bg = Image.new("RGBA", im.size, (190, 225, 190, 255))
    bg.alpha_composite(im)
    d = ImageDraw.Draw(bg)
    f = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", max(12, step // 3))
    for x in range(0, im.width, step):
        d.line([(x, 0), (x, im.height)], fill=(255, 0, 0, 255) if x % (step * 4) == 0 else (255, 120, 120, 255),
               width=1)
        if x % (step * 2) == 0:
            d.text((x + 2, 2), str(x), fill=(200, 0, 0), font=f)
    for y in range(0, im.height, step):
        d.line([(0, y), (im.width, y)], fill=(0, 0, 255, 255) if y % (step * 4) == 0 else (120, 120, 255, 255),
               width=1)
        if y % (step * 2) == 0:
            d.text((2, y + 2), str(y), fill=(0, 0, 200), font=f)
    bg.convert("RGB").save(out)


if __name__ == "__main__":
    if sys.argv[1] == "--grid":
        grid(sys.argv[2], sys.argv[3], int(sys.argv[4]) if len(sys.argv) > 4 else 50)
    else:
        apply(sys.argv[1], sys.argv[2], sys.argv[3])
