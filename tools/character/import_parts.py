#!/usr/bin/env python3
"""Artwork -> Touch character package (touch-character2d/2), following tools/character/standard.py.

  python3 tools/character/import_parts.py <art_dir> <out_dir> --id matthew --name Matthew

<art_dir> holds one image per part, named   <view>__<part>.png   (e.g. front__torso.png, side__head.png,
front__hand_l.png), expressions as   expression__<name>.png   and clubs as   club__<kind>.png   (any of
driver / iron7 / wedge / putter). JPG works too. Background: transparent, or plain white / light paper (removed by a
flood fill from the image border, so white inside the drawing - a white glove, a collar - is kept).

Alignment, per image, in order of precision:
 1. <art_dir>/pivots.json  {"front__torso": {"pivot": [x, y], "tip": [x, y]}, ...} in the SOURCE image's pixels:
    scaled so pivot->tip equals the standard bone length exactly;
 2. otherwise the drawing is assumed to follow the part's template (docs/character_standard/templates): its height is
    fitted to the template canvas and it is centred on the template's pivot line.

Never upscales: if a source is smaller than the standard needs, the import fails for that part (ask for a larger
image instead - upscaled art looks soft). Writes PNGs, character.json, .import files (mipmaps), and a report.
Run validate_character.py on the result.
"""
import argparse
import glob
import json
import os
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import standard as S  # noqa: E402
from make_templates import write_import  # noqa: E402

PAD = 6


def remove_background(im, tol=28):
    """RGBA with the border-connected light background made transparent (soft 2 px edge)."""
    im = im.convert("RGBA")
    a = np.array(im)
    if a[..., 3].min() < 250:            # already has transparency
        return im
    from scipy import ndimage
    rgb = a[..., :3].astype(np.int16)
    # background colour = median of the border
    border = np.concatenate([rgb[0], rgb[-1], rgb[:, 0], rgb[:, -1]])
    bg = np.median(border, axis=0)
    close = np.abs(rgb - bg).max(axis=2) <= tol
    lab, _ = ndimage.label(close)
    edge_labels = np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))
    bgmask = np.isin(lab, edge_labels[edge_labels > 0])
    alpha = (~bgmask).astype(np.float32)
    # soften: distance-based feather 1.5 px
    dist_in = ndimage.distance_transform_edt(alpha)
    alpha = np.clip(dist_in / 1.5, 0, 1)
    a[..., 3] = (alpha * 255).astype(np.uint8)
    # de-fringe: pull edge pixels' colour away from the background
    edge = (alpha > 0) & (alpha < 1)
    for c in range(3):
        ch = a[..., c].astype(np.float32)
        ch[edge] = np.clip((ch[edge] - bg[c] * (1 - alpha[edge])) / np.maximum(alpha[edge], 0.35), 0, 255)
        a[..., c] = ch.astype(np.uint8)
    return Image.fromarray(a)


def trim(im):
    bbox = im.split()[3].point(lambda v: 255 if v > 8 else 0).getbbox()
    return im.crop(bbox) if bbox else im, bbox


def place_by_template(src, part):
    spec = S.PARTS[part]
    cw, ch = spec["canvas"]
    img, _ = trim(src)
    scale = (ch - 2 * PAD) / img.height
    if scale > 1.0:
        raise ValueError(f"source is {img.height}px tall, needs >= {ch - 2 * PAD}px (would upscale x{scale:.2f})")
    w = round(img.width * scale)
    img = img.resize((w, ch - 2 * PAD), Image.LANCZOS)
    W = max(cw, w + 2 * PAD)
    out = Image.new("RGBA", (W, ch), (0, 0, 0, 0))
    dx = (W - cw) // 2
    out.alpha_composite(img, (spec["pivot"][0] + dx - w // 2, PAD))
    piv = [spec["pivot"][0] + dx, spec["pivot"][1]]
    tip = [spec["tip"][0] + dx, spec["tip"][1]]
    return out, piv, tip, scale


JOINTS = dict(S.JOINTS)      # replaced by the character's own joints (character_overrides.json) when given


def bone_len(part):
    a, b = S.PARTS[part]["joints"]
    return float(np.hypot(*(np.array(JOINTS[a], float) - np.array(JOINTS[b], float))))


def place_by_pivots(src, part, piv_src, tip_src):
    piv_src, tip_src = np.array(piv_src, float), np.array(tip_src, float)
    scale = bone_len(part) / np.linalg.norm(tip_src - piv_src)
    if scale > 1.0:
        raise ValueError(f"pivot->tip is {np.linalg.norm(tip_src - piv_src):.0f}px, needs >= "
                         f"{bone_len(part):.0f}px (would upscale x{scale:.2f})")
    img = src.resize((round(src.width * scale), round(src.height * scale)), Image.LANCZOS)
    img, bbox = trim(img)
    # keep pivot and tip inside the image (pad), so a joint just past the drawing (e.g. a hip below the belt) is valid
    pts = [p * scale - np.array(bbox[:2], float) for p in (piv_src, tip_src)]
    padl = max(0, max(-int(np.floor(p[0])) for p in pts))
    padt = max(0, max(-int(np.floor(p[1])) for p in pts))
    padr = max(0, max(int(np.ceil(p[0])) - img.width + 1 for p in pts))
    padb = max(0, max(int(np.ceil(p[1])) - img.height + 1 for p in pts))
    if padl or padt or padr or padb:
        big = Image.new("RGBA", (img.width + padl + padr, img.height + padt + padb), (0, 0, 0, 0))
        big.alpha_composite(img, (padl, padt))
        img, bbox = big, (bbox[0] - padl, bbox[1] - padt, bbox[2] + padr, bbox[3] + padb)
    off = np.array(bbox[:2], float)
    piv = piv_src * scale - off + PAD
    tip = tip_src * scale - off + PAD
    out = Image.new("RGBA", (img.width + 2 * PAD, img.height + 2 * PAD), (0, 0, 0, 0))
    out.alpha_composite(img, (PAD, PAD))
    return out, [round(piv[0], 1), round(piv[1], 1)], [round(tip[0], 1), round(tip[1], 1)], scale


def load(path):
    return remove_background(Image.open(path))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("art_dir")
    ap.add_argument("out_dir")
    ap.add_argument("--id", required=True)
    ap.add_argument("--name", required=True)
    ap.add_argument("--club", default="../shared/clubs/iron7.json")
    ap.add_argument("--clubs-out", default=None, help="where club PNG/JSON go (default <out_dir>/../shared/clubs)")
    a = ap.parse_args()
    pivots = {}
    pj = os.path.join(a.art_dir, "pivots.json")
    if os.path.exists(pj):
        pivots = json.load(open(pj))
    overrides = {}
    oj = os.path.join(a.art_dir, "character_overrides.json")
    if os.path.exists(oj):
        overrides = json.load(open(oj))
        JOINTS.update({k: tuple(v) for k, v in overrides.get("joints", {}).items()})
    files = {os.path.splitext(os.path.basename(f))[0]: f for f in glob.glob(os.path.join(a.art_dir, "*"))
             if f.lower().endswith((".png", ".jpg", ".jpeg", ".webp"))}
    os.makedirs(a.out_dir, exist_ok=True)
    report, present, exprs, errors = [], set(), set(), []
    entries = {}

    def do(key, part, rel):
        src = load(files[key])
        if key in pivots:
            out, piv, tip, sc = place_by_pivots(src, part, pivots[key]["pivot"], pivots[key]["tip"])
            how = "pivots.json"
        else:
            out, piv, tip, sc = place_by_template(src, part)
            how = "template fit"
        dst = os.path.join(a.out_dir, rel)
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        out.save(dst)
        write_import(dst)
        report.append(f"{rel:32s} {out.width}x{out.height}  scale {sc:.3f}  ({how})")
        return piv, tip

    for p, spec in S.PARTS.items():
        for v in spec["views"]:
            key = f"{v}__{p}"
            if key not in files:
                continue
            try:
                entries[(p, v)] = do(key, p, S.texture_path(p, v))
                present.add((p, v))
            except ValueError as e:
                errors.append(f"{key}: {e}")
    for e in S.EXPRESSIONS:
        key = f"expression__{e}"
        if key in files:
            try:
                entries[("expr", e)] = do(key, "head", f"expressions/{e}.png")
                exprs.add(e)
            except ValueError as err:
                errors.append(f"{key}: {err}")
    m = S.manifest(a.id, a.name, present, exprs, club=a.club)
    m["joints"] = {k: list(v) for k, v in JOINTS.items()}
    h = JOINTS["sole_l"][1] - JOINTS["head_top"][1]
    m["pixels_per_metre"] = round(h / m["height_m"], 2)
    for p, z in overrides.get("z", {}).items():
        for v in m["parts"].get(p, {}).get("views", {}).values():
            v["z"] = z
    for p, views in overrides.get("view_extra", {}).items():
        for v, extra in views.items():
            if v in m["parts"].get(p, {}).get("views", {}):
                m["parts"][p]["views"][v].update(extra)
    if overrides.get("props"):
        m["props"] = overrides["props"]
    if overrides.get("notes"):
        m["notes"] = overrides["notes"]
    for (p, v), (piv, tip) in entries.items():
        if p == "expr":
            m["expressions"][v]["pivot"], m["expressions"][v]["tip"] = piv, tip
        else:
            m["parts"][p]["views"][v]["pivot"], m["parts"][p]["views"][v]["tip"] = piv, tip
    with open(os.path.join(a.out_dir, "character.json"), "w") as fh:
        json.dump(m, fh, indent=1)
    clubs_out = a.clubs_out or os.path.join(os.path.dirname(os.path.abspath(a.out_dir)), "shared", "clubs")
    for kind, c in S.CLUBS.items():
        key = f"club__{kind}"
        if key not in files:
            continue
        src = load(files[key])
        if key in pivots:
            # the drawing's own pivot / tip; the runtime scales the club to its real length (length_m)
            piv = np.array(pivots[key]["pivot"], float)
            tip = np.array(pivots[key]["tip"], float)
            sc = min(1.0, (c["tip"][1] - c["pivot"][1]) / np.linalg.norm(tip - piv))
            img = src.resize((round(src.width * sc), round(src.height * sc)), Image.LANCZOS)
            img, bb = trim(img)
            os.makedirs(clubs_out, exist_ok=True)
            img.save(os.path.join(clubs_out, kind + ".png"))
            write_import(os.path.join(clubs_out, kind + ".png"))
            cm = S.club_manifest(kind)
            cm["z"] = overrides.get("prop_z", cm["z"])
            cm["pivot"] = [round(piv[0] * sc - bb[0], 1), round(piv[1] * sc - bb[1], 1)]
            cm["tip"] = [round(tip[0] * sc - bb[0], 1), round(tip[1] * sc - bb[1], 1)]
            json.dump(cm, open(os.path.join(clubs_out, kind + ".json"), "w"), indent=1)
            report.append(f"club {kind:10s} {img.width}x{img.height}  scale {sc:.3f}  (pivots.json)")
            continue
        img, _ = trim(src)
        need = c["tip"][1] - c["pivot"][1] + 50
        sc = c["canvas"][1] / img.height
        if sc > 1.0 and img.height < need:
            errors.append(f"{key}: {img.height}px tall, needs >= {c['canvas'][1]}px")
            continue
        img = img.resize((round(img.width * sc), c["canvas"][1]), Image.LANCZOS)
        W = max(c["canvas"][0], img.width + 2 * PAD)
        out = Image.new("RGBA", (W, c["canvas"][1]), (0, 0, 0, 0))
        out.alpha_composite(img, (c["pivot"][0] + (W - c["canvas"][0]) // 2 - img.width // 2, 0))
        os.makedirs(clubs_out, exist_ok=True)
        out.save(os.path.join(clubs_out, kind + ".png"))
        write_import(os.path.join(clubs_out, kind + ".png"))
        cm = S.club_manifest(kind)
        dx = (W - c["canvas"][0]) // 2
        cm["pivot"][0] += dx
        cm["tip"][0] += dx
        json.dump(cm, open(os.path.join(clubs_out, kind + ".json"), "w"), indent=1)
        report.append(f"club {kind:10s} {out.width}x{out.height}")
    missing = [f"{v}__{p}" for p, s in S.PARTS.items() for v in s["views"] if (p, v) not in present]
    missing += [f"expression__{e}" for e in S.EXPRESSIONS if e not in exprs]
    txt = "\n".join(report + ["", "MISSING (falls back to front / neutral): " + (", ".join(missing) or "none"),
                              "ERRORS: " + ("; ".join(errors) or "none")])
    open(os.path.join(a.out_dir, "import_report.txt"), "w").write(txt + "\n")
    print(txt)
    sys.exit(1 if errors else 0)


if __name__ == "__main__":
    main()
