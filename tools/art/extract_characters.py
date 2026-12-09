#!/usr/bin/env python3
"""Derive drawn-golfer frames from the owner's character sheets (source art never modified).

  python3 tools/art/extract_characters.py <art_source_dir> <project_dir>

Writes assets/characters/<set>/<clip>_<NN>.png (trimmed RGBA, bottom-aligned on a common baseline per clip) and
assets/characters/characters.json describing every clip: frame files, pixel size, the foot baseline and the
horizontal anchor (ball / feet centre), so the game can place frames consistently.

Sources (characters/):
  full_swing_sequence.png          12 frames, face-on         -> matthew/swing_XX
  putting_chipping_sequences.png   row 1: 8 putting frames    -> matthew/putt_XX
                                   row 2: 8 chip frames (a second golfer, blue shirt) -> blue/chip_XX
  matthew_turnaround_rig_reference.png top row: 8 standing views -> matthew/view_XX (front, 3/4 L, L, rear 3/4 L,
                                   back, rear 3/4 R, R, 3/4 R)
  reactions_graphite.png           2 rows x 6 half-body reactions -> matthew/react_XX
"""
import json
import os
import sys

import numpy as np
from PIL import Image
from scipy import ndimage


def load(path):
    im = Image.open(path)
    rgba = np.asarray(im.convert("RGBA")).astype(np.float32)
    return rgba[..., :3], rgba[..., 3] / 255.0


def paper_colour(rgb, alpha, box):
    """Median colour of a clean paper area (box = y0, y1, x0, x1 as fractions)."""
    h, w = rgb.shape[:2]
    y0, y1, x0, x1 = int(box[0] * h), int(box[1] * h), int(box[2] * w), int(box[3] * w)
    patch = rgb[y0:y1, x0:x1].reshape(-1, 3)
    ok = alpha[y0:y1, x0:x1].reshape(-1) > 0.9
    return np.median(patch[ok] if ok.sum() > 50 else patch, axis=0)


def cut(rgb, alpha, paper, win, cell, lo=24.0, hi=60.0, use_alpha_only=False, cell_only_below=None):
    """Cut one figure from window `win` (y0, y1, x0, x1); keep components whose centroid lies in `cell` (x0, x1)."""
    y0, y1, x0, x1 = win
    r = rgb[y0:y1, x0:x1]
    sa = alpha[y0:y1, x0:x1]
    if use_alpha_only:
        a = np.clip((sa - 0.35) / 0.4, 0, 1)
    else:
        d = np.sqrt(((r - paper) ** 2).sum(axis=2))
        a = np.clip((d - lo) / (hi - lo), 0, 1) * np.clip(sa * 1.5, 0, 1)
    if cell_only_below is not None:
        # below this height only the frame's own column counts (the drawn ground strip joins neighbouring frames)
        yb = int((y1 - y0) * cell_only_below)
        cx0 = int(cell[0]) - x0
        cx1 = int(cell[1]) - x0
        a[yb:, :max(cx0, 0)] = 0
        a[yb:, max(cx1, 0):] = 0
    m = ndimage.binary_opening(a > 0.35, iterations=1)
    m = ndimage.binary_closing(m, iterations=3)
    lab, n = ndimage.label(ndimage.binary_dilation(m, iterations=3))
    if n == 0:
        return None
    sizes = ndimage.sum(m, lab, range(1, n + 1))
    cents = ndimage.center_of_mass(m, lab, range(1, n + 1))
    main = int(np.argmax(sizes)) + 1
    keep = lab == main
    for i, (sz, ce) in enumerate(zip(sizes, cents)):
        if i + 1 != main and sz > sizes.max() * 0.004 and cell[0] <= ce[1] + x0 < cell[1]:
            cy, cx = np.nonzero(lab == i + 1)
            if cx.min() > 1 and cx.max() < lab.shape[1] - 2:
                keep |= lab == i + 1                      # club head, ball, detached strokes of this frame
    keep &= ndimage.binary_dilation(m, iterations=2)
    # solid core = confidently drawn pixels only (no hole filling: paper between club and legs must stay clear)
    solid = ndimage.binary_erosion(ndimage.binary_closing(keep & (a > 0.6), iterations=2), iterations=1)
    # pale areas inside the figure (tan trousers, skin highlights) are close to the paper colour: fill enclosed
    # holes that are small relative to the figure; large ones (club / leg gaps) stay open
    body = ndimage.binary_closing(keep, iterations=4)
    holes = ndimage.binary_fill_holes(body) & ~body
    hl, hn = ndimage.label(holes)
    if hn:
        hs = ndimage.sum(holes, hl, range(1, hn + 1))
        limit = max(400.0, body.sum() * 0.035)
        small = np.isin(hl, [i + 1 for i, v in enumerate(hs) if v < limit])
        body = body | small
    keep = keep | (body & ndimage.binary_erosion(body, iterations=1))
    solid = (solid | ndimage.binary_erosion(body, iterations=2)).astype(np.float32)
    alpha_out = np.maximum(a * ndimage.binary_dilation(keep, iterations=1), ndimage.gaussian_filter(solid, 0.8))
    if not use_alpha_only:
        eps = np.maximum(alpha_out, 1e-3)[..., None]
        r = np.where(solid[..., None] > 0.5, r, np.clip((r - paper * (1.0 - eps)) / eps, 0, 255))
    ys, xs = np.nonzero(alpha_out > 0.05)
    by0, by1, bx0, bx1 = ys.min(), ys.max() + 1, xs.min(), xs.max() + 1
    out = np.dstack([r, np.clip(alpha_out, 0, 1) * 255.0])[by0:by1, bx0:bx1].astype(np.uint8)
    return out, (y0 + by0, y0 + by1, x0 + bx0, x0 + bx1)


def clip_row(rgb, alpha, paper, out_dir, name, n, yrange, xrange, pad=0.45, **kw):
    """n frames evenly spread across xrange (fractions) within yrange (fractions); common baseline per clip."""
    h, w = rgb.shape[:2]
    Y0, Y1 = int(yrange[0] * h), int(yrange[1] * h)
    X0, X1 = xrange[0] * w, xrange[1] * w
    cw = (X1 - X0) / n
    frames = []
    for i in range(n):
        cx0, cx1 = X0 + i * cw, X0 + (i + 1) * cw
        win = (Y0, Y1, int(max(0, cx0 - cw * pad)), int(min(w, cx1 + cw * pad)))
        res = cut(rgb, alpha, paper, win, (cx0, cx1), **kw)
        if res is None:
            continue
        img, box = res
        frames.append((img, box, (cx0 + cx1) / 2))
    # common canvas: same height (baseline = lowest foot of the clip), each frame keeps its cell centre as anchor
    base = max(b[1] for _, b, _ in frames)
    top = min(b[0] for _, b, _ in frames)
    meta = []
    os.makedirs(out_dir, exist_ok=True)
    for k, (img, box, cc) in enumerate(frames):
        left = min(box[2], cc - cw * 0.5 - cw * pad)
        half = max(cc - box[2], box[3] - cc) + 2
        W = int(half * 2)
        H = base - top
        canvas = np.zeros((H, W, 4), np.uint8)
        ox = int(box[2] - (cc - half))
        oy = int(box[0] - top)
        canvas[oy:oy + img.shape[0], ox:ox + img.shape[1]] = img
        fn = "%s_%02d.png" % (name, k)
        Image.fromarray(canvas, "RGBA").save(os.path.join(out_dir, fn), optimize=True)
        meta.append({"file": fn, "w": int(W), "h": int(H)})
    return meta


def main():
    src, proj = sys.argv[1], sys.argv[2]
    C = os.path.join(src, "characters")
    out = os.path.join(proj, "assets/characters")
    info = {"matthew": {}, "blue": {}}
    rgb, a = load(os.path.join(C, "full_swing_sequence.png"))
    paper = paper_colour(rgb, a, (0.12, 0.22, 0.30, 0.70))
    info["matthew"]["swing"] = clip_row(rgb, a, paper, os.path.join(out, "matthew"), "swing", 12, (0.12, 0.88), (0.005, 0.995),
                                        pad=0.6, lo=34.0, hi=70.0, cell_only_below=0.38)
    rgb, a = load(os.path.join(C, "putting_chipping_sequences.png"))
    paper = paper_colour(rgb, a, (0.02, 0.06, 0.30, 0.70))
    info["matthew"]["putt"] = clip_row(rgb, a, paper, os.path.join(out, "matthew"), "putt", 8, (0.0, 0.5), (0.0, 1.0), pad=0.25, use_alpha_only=True, cell_only_below=0.3)
    info["blue"]["chip"] = clip_row(rgb, a, paper, os.path.join(out, "blue"), "chip", 8, (0.5, 1.0), (0.0, 1.0), pad=0.45, use_alpha_only=True, cell_only_below=0.45)
    rgb, a = load(os.path.join(C, "matthew_turnaround_rig_reference.png"))
    paper = paper_colour(rgb, a, (0.01, 0.04, 0.05, 0.95))
    info["matthew"]["view"] = clip_row(rgb, a, paper, os.path.join(out, "matthew"), "view", 8, (0.02, 0.462), (0.01, 0.99), pad=0.0, lo=48.0, hi=90.0)
    rgb, a = load(os.path.join(C, "reactions_graphite.png"))
    react = []
    for row in range(2):
        react += clip_row(rgb, a, None, os.path.join(out, "matthew"), "react_r%d" % row, 6, (row * 0.5, row * 0.5 + 0.5), (0.0, 1.0),
                          pad=0.05, use_alpha_only=True)
    info["matthew"]["react"] = react
    with open(os.path.join(out, "characters.json"), "w") as fh:
        json.dump(info, fh, indent=1)
    print(json.dumps({k: {c: len(v) for c, v in d.items()} for k, d in info.items()}))


if __name__ == "__main__" and len(sys.argv) == 3:
    main()


def recolor_shirt(src_png, dst_png, target_hue=0.58, belt=0.46):
    """Second golfer from the same drawings: shift the red-brown shirt (upper body, darker and more saturated than
    skin / tan trousers) to another hue. Offline, so the game shader stays simple."""
    import colorsys
    im = np.asarray(Image.open(src_png).convert("RGBA")).astype(np.float32) / 255.0
    rgb, a = im[..., :3], im[..., 3]
    mx = rgb.max(axis=2)
    mn = rgb.min(axis=2)
    v = mx
    s = (mx - mn) / np.maximum(mx, 1e-4)
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    # hue in 0..1 (vectorised)
    d = np.maximum(mx - mn, 1e-4)
    h = np.where(mx == r, ((g - b) / d) % 6, np.where(mx == g, (b - r) / d + 2, (r - g) / d + 4)) / 6.0
    ys, xs = np.nonzero(a > 0.5)
    top, bottom = ys.min(), ys.max()
    yy = np.arange(a.shape[0])[:, None] * np.ones((1, a.shape[1]))
    upper = yy < top + (bottom - top) * belt
    shirt = upper & (a > 0.5) & (s > 0.36) & (h < 0.08) & (v < 0.84)
    shirt = ndimage.binary_opening(shirt, iterations=1)
    shirt = ndimage.binary_closing(shirt, iterations=3) & (a > 0.5) & (s > 0.28) & (h < 0.085) & (v < 0.86)
    soft = ndimage.gaussian_filter(shirt.astype(np.float32), 0.8)
    hv = np.stack([np.full_like(v, target_hue), s * 0.55, v * 0.92], axis=-1)
    # hsv -> rgb (vectorised)
    i = np.floor(hv[..., 0] * 6).astype(int) % 6
    f = hv[..., 0] * 6 - np.floor(hv[..., 0] * 6)
    p = hv[..., 2] * (1 - hv[..., 1])
    q = hv[..., 2] * (1 - f * hv[..., 1])
    t = hv[..., 2] * (1 - (1 - f) * hv[..., 1])
    V = hv[..., 2]
    choices = [np.stack(c, -1) for c in [(V, t, p), (q, V, p), (p, V, t), (p, q, V), (t, p, V), (V, p, q)]]
    blue = np.zeros_like(rgb)
    for k in range(6):
        blue = np.where((i == k)[..., None], choices[k], blue)
    out = rgb * (1 - soft[..., None]) + blue * soft[..., None]
    Image.fromarray((np.dstack([out, a]) * 255).astype(np.uint8), "RGBA").save(dst_png, optimize=True)
    return float(shirt.mean())


def make_second_golfer(proj):
    out = os.path.join(proj, "assets/characters")
    with open(os.path.join(out, "characters.json")) as fh:
        info = json.load(fh)
    for clip, belt in (("swing", 0.47), ("putt", 0.50)):
        lst = []
        for e in info["matthew"][clip]:
            fn = e["file"]
            recolor_shirt(os.path.join(out, "matthew", fn), os.path.join(out, "blue", fn), belt=belt)
            lst.append(dict(e))
        info["blue"][clip] = lst
    with open(os.path.join(out, "characters.json"), "w") as fh:
        json.dump(info, fh, indent=1)


if __name__ == "__main__" and len(sys.argv) > 3 and sys.argv[3] == "--second":
    make_second_golfer(sys.argv[2])


if __name__ == "__main__" and len(sys.argv) == 3:
    make_second_golfer(sys.argv[2])
