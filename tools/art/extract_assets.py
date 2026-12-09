#!/usr/bin/env python3
"""Derive game assets from the owner's Touch Golf art packs (source art is never modified).

  python3 tools/art/extract_assets.py <art_source_dir> <project_dir>

<art_source_dir> holds the two packs extracted side by side (see tools/art/unpack_packs.sh):
  environment/trees_clean.png            -> assets/env/trees/tree_XX.png      (paper removed -> alpha, trimmed)
  environment/vegetation_clean.png       -> assets/env/vegetation/veg_XX.png
  environment/terrain_texture_swatches.png -> assets/env/terrain/{fairway,rough,green,light_rough,sand,dirt}.png
                                                (square crops made seamless by mirrored cross-fade, 512 px)
  environment/water_and_shoreline.png    -> assets/env/water/water.png         (seamless 512 px)
Prints a JSON report (sprite sizes, alpha coverage). Requires numpy, scipy, pillow.
"""
import json
import os
import sys

import numpy as np
from PIL import Image
from scipy import ndimage


def paper_alpha(rgb, lo=18.0, hi=60.0):
    """Alpha from the distance to the paper colour (median of the image border)."""
    border = np.concatenate([rgb[:8].reshape(-1, 3), rgb[-8:].reshape(-1, 3), rgb[:, :8].reshape(-1, 3), rgb[:, -8:].reshape(-1, 3)])
    paper = np.median(border, axis=0)
    d = np.sqrt(((rgb - paper) ** 2).sum(axis=2))
    a = np.clip((d - lo) / (hi - lo), 0.0, 1.0)
    return a, paper


def split_grid(path, out_dir, prefix, cols, rows, pad=0.14):
    """Sheets laid out on a regular grid: one drawing per cell (drawings may overflow their cell a little).
    Paper -> alpha, the silhouette is filled solid (paper showing between strokes stays as drawn), trimmed."""
    img = np.asarray(Image.open(path).convert("RGB")).astype(np.float32)
    a, paper = paper_alpha(img, lo=26.0, hi=70.0)
    H, W = img.shape[:2]
    os.makedirs(out_dir, exist_ok=True)
    report = []
    k = 0
    for r in range(rows):
        for c in range(cols):
            cy0, cy1 = H * r / rows, H * (r + 1) / rows
            cx0, cx1 = W * c / cols, W * (c + 1) / cols
            py, px = (cy1 - cy0) * pad, (cx1 - cx0) * pad
            y0, y1 = int(cy0), int(cy1)        # rows: no padding (neighbours above / below bleed in)
            x0, x1 = int(max(0, cx0 - px)), int(min(W, cx1 + px))
            ca = a[y0:y1, x0:x1]
            m = ndimage.binary_closing(ca > 0.3, iterations=3)
            lab, n = ndimage.label(ndimage.binary_dilation(m, iterations=4))
            if n == 0:
                continue
            keep = np.zeros_like(m)
            sizes = ndimage.sum(m, lab, range(1, n + 1))
            cents = ndimage.center_of_mass(m, lab, range(1, n + 1))
            big = sizes.max()
            main = int(np.argmax(sizes)) + 1
            mys, mxs = np.nonzero(lab == main)
            for i, (sz, ce) in enumerate(zip(sizes, cents)):
                cy, cx = ce[0] + y0, ce[1] + x0
                if i + 1 == main:
                    keep |= lab == i + 1
                elif sz > big * 0.02 and cx0 <= cx < cx1 and mys.min() - 10 <= ce[0] <= mys.max() + 25:
                    cy_, cx_ = np.nonzero(lab == i + 1)
                    if cx_.min() > 1 and cx_.max() < lab.shape[1] - 2:   # pieces cut by the window belong to a neighbour
                        keep |= lab == i + 1          # detached bits of the same drawing (ground strokes, grass)
            keep &= ndimage.binary_dilation(m, iterations=2)
            ys, xs = np.nonzero(keep)
            if len(ys) == 0:
                continue
            by0, by1, bx0, bx1 = ys.min(), ys.max() + 1, xs.min(), xs.max() + 1
            rgb = img[y0 + by0:y0 + by1, x0 + bx0:x0 + bx1]
            fill = ndimage.binary_fill_holes(ndimage.binary_closing(keep, iterations=6))
            solid = ndimage.binary_erosion(fill, iterations=3)[by0:by1, bx0:bx1].astype(np.float32)
            edge = ca[by0:by1, bx0:bx1] * ndimage.binary_dilation(keep, iterations=2)[by0:by1, bx0:bx1]
            alpha = np.maximum(edge, ndimage.gaussian_filter(solid, 1.2))
            eps = np.maximum(alpha, 1e-3)[..., None]
            col = np.where(solid[..., None] > 0.5, rgb, np.clip((rgb - paper * (1.0 - eps)) / eps, 0, 255))
            out = np.dstack([col, np.clip(alpha, 0, 1) * 255.0]).astype(np.uint8)
            name = "%s_%02d.png" % (prefix, k)
            Image.fromarray(out, "RGBA").save(os.path.join(out_dir, name), optimize=True)
            report.append({"file": name, "w": int(bx1 - bx0), "h": int(by1 - by0), "coverage": round(float(alpha.mean()), 3)})
            k += 1
    return report


def split_sprites(path, out_dir, prefix, min_area=1500, grid=None):
    img = np.asarray(Image.open(path).convert("RGB")).astype(np.float32)
    a, paper = paper_alpha(img)
    mask = a > 0.25
    mask = ndimage.binary_closing(mask, iterations=6)       # join strokes of one drawing
    mask = ndimage.binary_fill_holes(mask)
    lab, n = ndimage.label(ndimage.binary_dilation(mask, iterations=10))
    objs = ndimage.find_objects(lab)
    items = []
    for i, sl in enumerate(objs):
        if sl is None:
            continue
        h = sl[0].stop - sl[0].start
        w = sl[1].stop - sl[1].start
        if h * w < min_area * 4:
            continue
        comp = (lab[sl] == i + 1)
        area = int((mask[sl] & comp).sum())
        if area < min_area:
            continue
        items.append((sl, comp))
    # row-major order (rows by vertical centre bands)
    items.sort(key=lambda it: (round(((it[0][0].start + it[0][0].stop) / 2) / (img.shape[0] / 3.0)), it[0][1].start))
    os.makedirs(out_dir, exist_ok=True)
    report = []
    for k, (sl, comp) in enumerate(items):
        y0, y1 = sl[0].start, sl[0].stop
        x0, x1 = sl[1].start, sl[1].stop
        rgb = img[y0:y1, x0:x1]
        alpha = a[y0:y1, x0:x1] * comp
        # keep the drawing's own light interior (e.g. sunlit leaves): inside the filled silhouette alpha is solid
        solid = ndimage.binary_erosion(mask[y0:y1, x0:x1] & comp, iterations=3)
        alpha = np.maximum(alpha, solid.astype(np.float32))
        # un-blend the paper from the semi-transparent edge pixels so the sprite sits on any background
        eps = np.maximum(alpha, 1e-3)[..., None]
        col = np.clip((rgb - paper * (1.0 - eps)) / eps, 0, 255)
        out = np.dstack([col, alpha * 255.0]).astype(np.uint8)
        name = "%s_%02d.png" % (prefix, k)
        Image.fromarray(out, "RGBA").save(os.path.join(out_dir, name), optimize=True)
        report.append({"file": name, "w": int(x1 - x0), "h": int(y1 - y0), "coverage": round(float(alpha.mean()), 3)})
    return report


def seamless(tile):
    """Mirror-free seamless tile: cross-fade the tile with itself shifted by half (offset blend)."""
    t = tile.astype(np.float32)
    h, w = t.shape[:2]
    shifted = np.roll(np.roll(t, h // 2, axis=0), w // 2, axis=1)
    yy, xx = np.mgrid[0:h, 0:w]
    # weight 1 in the centre of the original tile, 0 at its edges (where the shifted copy is seamless)
    wy = 1.0 - np.abs((yy + 0.5) / h * 2.0 - 1.0)
    wx = 1.0 - np.abs((xx + 0.5) / w * 2.0 - 1.0)
    m = np.clip(np.minimum(wx, wy) * 3.0, 0.0, 1.0)[..., None]
    return (t * m + shifted * (1.0 - m)).astype(np.uint8)


def swatches(path, out_dir, names, cols=3, rows=2, size=512):
    img = np.asarray(Image.open(path).convert("RGB"))
    a, _ = paper_alpha(img.astype(np.float32), lo=10, hi=30)
    # locate the swatch squares: columns / rows of mostly non-paper pixels
    colsum = (a > 0.5).mean(axis=0)
    rowsum = (a > 0.5).mean(axis=1)
    def bands(s, k):
        on = s > 0.3
        lab, n = ndimage.label(on)
        b = [ndimage.find_objects(lab)[i][0] for i in range(n)]
        b = sorted(b, key=lambda sl: sl.stop - sl.start, reverse=True)[:k]
        return sorted(b, key=lambda sl: sl.start)
    H, W = img.shape[:2]
    xs = [slice(int(W * c / cols), int(W * (c + 1) / cols)) for c in range(cols)]
    ys = [slice(int(H * r / rows), int(H * (r + 1) / rows)) for r in range(rows)]
    os.makedirs(out_dir, exist_ok=True)
    report = []
    k = 0
    for yb in ys:
        for xb in xs:
            inset = int(min(H / rows, W / cols) * 0.16)
            crop = img[yb.start + inset:yb.stop - inset, xb.start + inset:xb.stop - inset]
            s = min(crop.shape[0], crop.shape[1])
            crop = crop[:s, :s]
            tile = seamless(np.asarray(Image.fromarray(crop).resize((size, size), Image.LANCZOS)))
            Image.fromarray(tile).save(os.path.join(out_dir, names[k] + ".png"), optimize=True)
            report.append({"file": names[k] + ".png", "src_box": [int(xb.start), int(yb.start), int(xb.stop), int(yb.stop)]})
            k += 1
    return report


def water(path, out_dir, size=512):
    img = np.asarray(Image.open(path).convert("RGB"))
    h, w = img.shape[:2]
    # top-left panel of the sheet is an open-water texture
    crop = img[int(h * 0.04):int(h * 0.30), int(w * 0.03):int(w * 0.24)]
    s = min(crop.shape[:2])
    tile = seamless(np.asarray(Image.fromarray(crop[:s, :s]).resize((size, size), Image.LANCZOS)))
    os.makedirs(out_dir, exist_ok=True)
    Image.fromarray(tile).save(os.path.join(out_dir, "water.png"), optimize=True)
    return [{"file": "water.png"}]


def atlas(sprite_dir, prefix, out_path, cols, rows, cell=512):
    """Pack sprites bottom-centred into a cols x rows atlas (one draw call for all instances).
    Returns per-cell aspect (h / w of the drawing) for sizing in the game."""
    files = sorted(f for f in os.listdir(sprite_dir) if f.startswith(prefix))[:cols * rows]
    at = Image.new("RGBA", (cols * cell, rows * cell), (0, 0, 0, 0))
    info = []
    for i, f in enumerate(files):
        im = Image.open(os.path.join(sprite_dir, f)).convert("RGBA")
        sc = min((cell - 8) / im.width, (cell - 8) / im.height)
        im = im.resize((max(1, int(im.width * sc)), max(1, int(im.height * sc))), Image.LANCZOS)
        cx, cy = (i % cols) * cell, (i // cols) * cell
        at.paste(im, (cx + (cell - im.width) // 2, cy + cell - 4 - im.height), im)
        info.append({"file": f, "w_frac": round(im.width / cell, 4), "h_frac": round(im.height / cell, 4)})
    at.save(out_path, optimize=True)
    return info


def main():
    src, proj = sys.argv[1], sys.argv[2]
    rep = {}
    rep["trees"] = split_grid(os.path.join(src, "environment/trees_clean.png"), os.path.join(proj, "assets/env/trees"), "tree", 4, 3)
    rep["vegetation"] = split_grid(os.path.join(src, "environment/vegetation_clean.png"), os.path.join(proj, "assets/env/vegetation"), "veg", 4, 4)
    rep["terrain"] = swatches(os.path.join(src, "environment/terrain_texture_swatches.png"), os.path.join(proj, "assets/env/terrain"),
                              ["fairway", "rough", "green", "light_rough", "sand", "dirt"])
    rep["water"] = water(os.path.join(src, "environment/water_and_shoreline.png"), os.path.join(proj, "assets/env/water"))
    # graphite ground: the four swatches as greyscale in one RGBA texture (R fairway, G rough, B green, A sand)
    chans = [np.asarray(Image.open(os.path.join(proj, "assets/env/terrain/%s.png" % n)).convert("L")) for n in ["fairway", "rough", "green", "sand"]]
    Image.fromarray(np.dstack(chans).astype(np.uint8), "RGBA").save(os.path.join(proj, "assets/env/ground_packed.png"), optimize=True)
    rep["tree_atlas"] = atlas(os.path.join(proj, "assets/env/trees"), "tree", os.path.join(proj, "assets/env/trees_atlas.png"), 4, 3)
    rep["veg_atlas"] = atlas(os.path.join(proj, "assets/env/vegetation"), "veg", os.path.join(proj, "assets/env/vegetation_atlas.png"), 4, 4, cell=256)
    with open(os.path.join(proj, "assets/env/atlas_info.json"), "w") as fh:
        json.dump({"trees": rep["tree_atlas"], "vegetation": rep["veg_atlas"]}, fh, indent=1)
    print(json.dumps(rep, indent=1))


if __name__ == "__main__":
    main()
