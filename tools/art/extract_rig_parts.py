#!/usr/bin/env python3
"""Cut interchangeable body parts for the 2D skeletal golfer from the studio's T-pose drawing, and write
touch-character2d/1 assets (docs/CHARACTER_SYSTEM.md).

  python3 tools/art/extract_rig_parts.py <art_source_dir> <project_dir>

Character "matthew": all parts from matthew_turnaround_rig_reference.png (front T-pose panel); the drawn white joint
markers on that panel are painted out (OpenCV inpainting). Character "riley": the SAME part layout with a different
head (golfer_heads_and_hats.png), different clothing colours and different proportions - i.e. what Touch Character
Studio would export, with no new animation frames.

Coordinates below were read from a 2x gridded crop of the T-pose panel (tools: captures/motion/tpose_grid.png) and
are in ORIGINAL sheet pixels. Each part: crop box, pivot (joint it rotates about) and tip (next joint / grip),
draw order. Parts overlap at joints so rotations never open gaps.
"""
import json
import os
import sys

import cv2
import numpy as np
from PIL import Image
from scipy import ndimage

UPSCALE = 2.0          # the T-pose is small; parts are stored at 2x (Lanczos) to suit the swing camera

# name: (crop x0, y0, x1, y1), pivot (x, y), tip (x, y), z
PARTS = {
    "pelvis":      ((133, 852, 197, 905), (165, 867), (165, 905), 2),
    "torso":       ((128, 790, 202, 870), (165, 867), (165, 803), 3),
    "head":        ((141, 740, 189, 803), (165, 799), (165, 746), 6),
    "thigh_r":     ((124, 860, 168, 930), (150, 871), (141, 922), 1),
    "shin_r":      ((106, 914, 158, 993), (141, 922), (131, 967), 0),
    "thigh_l":     ((162, 860, 208, 930), (180, 871), (188, 923), 1),
    "shin_l":      ((172, 914, 224, 993), (188, 923), (197, 969), 0),
    "upper_arm_r": ((94, 790, 141, 818), (134, 803), (102, 803), 4),
    "forearm_r":   ((12, 792, 110, 820), (102, 803), (30, 806), 5),
    "upper_arm_l": ((189, 790, 236, 818), (195, 803), (227, 803), 7),
    "forearm_l":   ((220, 792, 318, 820), (227, 803), (300, 806), 8),
}
# rest-pose joints in sheet pixels (front T-pose); stored relative to the hip centre, x UPSCALE, per character
JOINTS = {"hip_c": (165, 867), "shoulder_c": (165, 803), "neck": (165, 799), "head_top": (165, 746),
          "shoulder_r": (134, 803), "elbow_r": (102, 803), "hand_r": (36, 806),
          "shoulder_l": (195, 803), "elbow_l": (227, 803), "hand_l": (294, 806),
          "hip_r": (150, 871), "knee_r": (141, 922), "ankle_r": (131, 967), "sole_r": (131, 990),
          "hip_l": (180, 871), "knee_l": (188, 923), "ankle_l": (197, 969), "sole_l": (197, 991)}
SHIRT = ["torso", "upper_arm_r", "upper_arm_l"]
TROUSERS = ["pelvis", "thigh_r", "thigh_l", "shin_r", "shin_l"]


def paper_alpha(rgb, paper, lo=30.0, hi=70.0):
    d = np.sqrt(((rgb - paper) ** 2).sum(axis=2))
    return np.clip((d - lo) / (hi - lo), 0, 1)


def figure_from_tpose(sheet):
    img = np.asarray(Image.open(sheet).convert("RGB"))
    panel = img[730:1000, 0:330].copy()                       # the T-pose panel (front figure)
    # paint out the white joint markers / bone lines drawn over the figure
    hsv = cv2.cvtColor(panel, cv2.COLOR_RGB2HSV)
    white = ((hsv[..., 2] > 214) & (hsv[..., 1] < 45)).astype(np.uint8)
    paper = np.median(panel[5:20, 5:60].reshape(-1, 3), axis=0)
    a0 = paper_alpha(panel.astype(np.float32), paper)
    body = ndimage.binary_closing(a0 > 0.4, iterations=3)
    body = ndimage.binary_fill_holes(body)
    marks = (white.astype(bool) & ndimage.binary_dilation(body, iterations=2)).astype(np.uint8)
    marks = cv2.dilate(marks, np.ones((3, 3), np.uint8), iterations=1)
    clean = cv2.inpaint(panel, marks * 255, 4, cv2.INPAINT_TELEA)
    a = paper_alpha(clean.astype(np.float32), paper, 40.0, 80.0)
    # the figure = the largest connected drawn region (drops the panel's paper hatching); no hole filling, so the
    # paper between the legs stays clear
    m = ndimage.binary_closing(a > 0.40, iterations=3)
    lab, n = ndimage.label(m)
    fig = lab == (1 + int(np.argmax(ndimage.sum(m, lab, range(1, n + 1)))))
    # light skin (face, hands) is close to the paper colour: fill the figure's interior, then clear the paper
    # between the legs with a hand-placed polygon (sheet coordinates, read from the gridded crop)
    fig = ndimage.binary_fill_holes(fig)
    gap = np.zeros(fig.shape, np.uint8)
    poly = np.array([[158, 898], [172, 898], [183, 992], [147, 992]], np.int32) - np.array([0, 730])
    cv2.fillPoly(gap, [poly], 1)
    fig &= ~gap.astype(bool)
    # forearms and hands: light skin that is not enclosed by an outline; inside hand-placed bands along each arm a
    # lower threshold counts as skin (sheet coordinates)
    band = np.zeros(fig.shape, np.uint8)
    for poly in ([[18, 796], [130, 795], [130, 815], [18, 818]], [[200, 795], [312, 796], [312, 818], [200, 815]]):
        cv2.fillPoly(band, [np.array(poly, np.int32) - np.array([0, 730])], 1)
    skin = ndimage.binary_closing((a > 0.12) & band.astype(bool), iterations=2)
    skin = ndimage.binary_fill_holes(skin)
    fig |= skin
    alpha = np.maximum(a, ndimage.binary_erosion(fig, iterations=1).astype(np.float32)) * ndimage.binary_dilation(fig, iterations=1)
    return clean, alpha, (0, 730), paper


def cut_parts(clean, alpha, off, out_dir, recolor=None, scale=None, head_img=None):
    os.makedirs(out_dir, exist_ok=True)
    meta = {}
    scale = scale or {}
    for name, (box, pivot, tip, z) in PARTS.items():
        x0, y0, x1, y1 = box
        sx0, sy0 = x0 - off[0], y0 - off[1]
        rgb = clean[sy0:sy0 + (y1 - y0), sx0:sx0 + (x1 - x0)].astype(np.float32)
        a = alpha[sy0:sy0 + (y1 - y0), sx0:sx0 + (x1 - x0)].copy()
        # feather the cut edges a little (they sit under neighbouring parts at the joints)
        fe = np.ones_like(a)
        for k in range(3):
            w = (k + 1) / 4.0
            fe[k, :] = np.minimum(fe[k, :], w)
            fe[-1 - k, :] = np.minimum(fe[-1 - k, :], w)
            fe[:, k] = np.minimum(fe[:, k], w)
            fe[:, -1 - k] = np.minimum(fe[:, -1 - k], w)
        a *= fe
        piv = [pivot[0] - x0, pivot[1] - y0]
        tp = [tip[0] - x0, tip[1] - y0]
        if recolor:
            for group, colour in recolor.items():
                if name in (SHIRT if group == "shirt" else TROUSERS):
                    lum = rgb.mean(axis=2, keepdims=True)
                    ref = max(float(np.median(lum[a > 0.6])) if (a > 0.6).any() else 128.0, 1.0)
                    target = np.array(colour, np.float32)
                    # keep the graphite drawing (relative luminance), replace the cloth colour
                    rgb = np.clip(target * np.power(lum / ref, 1.15), 0, 255)
        if name == "head" and head_img is not None:
            rgb, a, piv, tp = head_img
        img = Image.fromarray(np.dstack([rgb, a * 255]).astype(np.uint8), "RGBA")
        s = UPSCALE * scale.get(name, 1.0)
        img = img.resize((max(1, round(img.width * s)), max(1, round(img.height * s))), Image.LANCZOS)
        img.save(os.path.join(out_dir, name + ".png"), optimize=True)
        meta[name] = {"texture": name + ".png", "pivot": [round(piv[0] * s, 1), round(piv[1] * s, 1)],
                      "tip": [round(tp[0] * s, 1), round(tp[1] * s, 1)], "z": z}
    return meta


def head_from_sheet(sheet, cell, target_h):
    """A head from the heads sheet (8 x N grid of 192 px cells): paper -> alpha, pivot at the chin / neck."""
    img = np.asarray(Image.open(sheet).convert("RGB")).astype(np.float32)
    c, r = cell
    crop = img[r * 192:(r + 1) * 192, c * 192:(c + 1) * 192]
    paper = np.median(crop[2:8, 2:40].reshape(-1, 3), axis=0)
    a = paper_alpha(crop, paper, 26, 60)
    m = ndimage.binary_fill_holes(ndimage.binary_closing(a > 0.4, iterations=3))
    lab, n = ndimage.label(m)
    keep = lab == (1 + int(np.argmax(ndimage.sum(m, lab, range(1, n + 1)))))
    ys, xs = np.nonzero(keep)
    # drop the shirt collar at the bottom of the portrait: keep down to the chin line
    y_top, y_bot = ys.min(), int(ys.min() + (ys.max() - ys.min()) * 0.86)
    x0, x1 = xs.min(), xs.max() + 1
    crop = crop[y_top:y_bot, x0:x1]
    a = (a * keep)[y_top:y_bot, x0:x1]
    a = np.maximum(a, ndimage.binary_erosion(keep[y_top:y_bot, x0:x1], iterations=2).astype(np.float32))
    h = crop.shape[0]
    k = target_h / h
    img = Image.fromarray(np.dstack([crop, a * 255]).astype(np.uint8), "RGBA").resize(
        (max(1, round(crop.shape[1] * k)), max(1, round(h * k))), Image.LANCZOS)
    arr = np.asarray(img).astype(np.float32)
    # pivot: neck at the bottom centre of the face; tip: top of the head
    piv = [arr.shape[1] * 0.45, arr.shape[0] * 0.96]
    tip = [arr.shape[1] * 0.45, 0.0]
    return arr[..., :3], arr[..., 3] / 255.0, piv, tip


def joints(shoulder_scale=1.0, hip_scale=1.0):
    hc = np.array(JOINTS["hip_c"], float)
    out = {}
    for k, v in JOINTS.items():
        d = (np.array(v, float) - hc) * UPSCALE
        if k.startswith(("shoulder_", "elbow_", "hand_")) and k != "shoulder_c":
            d[0] *= shoulder_scale
        if k.startswith(("hip_", "knee_", "ankle_", "sole_")) and k != "hip_c":
            d[0] *= hip_scale
        out[k] = [round(float(d[0]), 1), round(float(d[1]), 1)]
    return out


def write_character(out_dir, cid, name, meta, notes, j):
    h_px = j["sole_l"][1] - j["head_top"][1]
    doc = {"format": "touch-character2d/1", "id": cid, "name": name, "skeleton": "humanoid2d/1",
           "height_m": 1.80, "pixels_per_metre": round(h_px / 1.80, 2), "view": "front", "joints": j, "parts": meta,
           "club": "../shared/club_iron.json", "notes": notes}
    with open(os.path.join(out_dir, "character.json"), "w") as fh:
        json.dump(doc, fh, indent=1)


def club_from_sheet(sheet, out_png):
    """The 7-iron (7th club, top row) from the equipment sheet, rotated so grip -> clubhead points right (+x).
    Returns pivot (hands) and tip (clubface contact) in the output image's pixels."""
    arr = np.asarray(Image.open(sheet).convert("RGB")).astype(np.float32)
    box = (853, 40, 1062, 600)
    crop = arr[box[1]:box[3], box[0]:box[2]]
    paper = np.median(arr[5:15, 5:200].reshape(-1, 3), axis=0)
    a = paper_alpha(crop, paper, 30, 65)
    m = ndimage.binary_closing(a > 0.35, iterations=2)
    lab, n = ndimage.label(m)
    # the club whose head is in the top part of the box
    best, best_sz = 0, 0
    for i in range(1, n + 1):
        ys, xs = np.nonzero(lab == i)
        if ys.min() < 80 and len(ys) > best_sz:
            best, best_sz = i, len(ys)
    keep = lab == best
    a = a * ndimage.binary_dilation(keep, iterations=1)
    ys, xs = np.nonzero(keep)
    grip = np.array([xs[ys.argmax()], ys.max()], float)
    headtop = np.array([np.median(xs[ys < ys.min() + 8]), ys.min()], float)
    ang = np.degrees(np.arctan2(headtop[1] - grip[1], headtop[0] - grip[0]))   # grip -> head direction
    im = Image.fromarray(np.dstack([crop, a * 255]).astype(np.uint8), "RGBA")
    W, H = im.size
    rot = im.rotate(ang, resample=Image.BICUBIC, expand=True)     # PIL rotates counter-clockwise by ang
    # map the grip / head points through the rotation
    c0 = np.array([W / 2, H / 2])
    c1 = np.array([rot.width / 2, rot.height / 2])
    th = np.radians(-ang)
    def mp(p):
        v = p - c0
        return c1 + np.array([v[0] * np.cos(th) - v[1] * np.sin(th), v[0] * np.sin(th) + v[1] * np.cos(th)])
    g2, h2 = mp(grip), mp(headtop)
    bb = rot.getbbox()
    rot = rot.crop(bb)
    g2 -= bb[:2]
    h2 -= bb[:2]
    rot.save(out_png, optimize=True)
    pivot = g2 + (h2 - g2) * 0.07          # hands a little below the grip end
    return {"texture": "club_iron.png", "pivot": [round(pivot[0], 1), round(pivot[1], 1)],
            "tip": [round(rot.width - 4.0, 1), round(h2[1] + rot.height * 0.0, 1)], "grip_trail": 0.06}


def main():
    src, proj = sys.argv[1], sys.argv[2]
    base = os.path.join(proj, "assets/characters2d")
    clean, alpha, off, paper = figure_from_tpose(os.path.join(src, "characters/matthew_turnaround_rig_reference.png"))
    os.makedirs(os.path.join(base, "shared"), exist_ok=True)
    Image.fromarray(np.dstack([clean, alpha * 255]).astype(np.uint8), "RGBA").save(os.path.join(proj, "captures/motion/tpose_clean.png"))
    m1 = cut_parts(clean, alpha, off, os.path.join(base, "matthew"))
    write_character(os.path.join(base, "matthew"), "matthew", "Matthew", m1, "Parts cut from the studio T-pose reference.", joints())
    head = head_from_sheet(os.path.join(src, "characters/golfer_heads_and_hats.png"), (1, 1), target_h=54.0)
    m2 = cut_parts(clean, alpha, off, os.path.join(base, "riley"),
                   recolor={"shirt": (92, 128, 160), "trousers": (196, 176, 132)},
                   scale={"torso": 1.08, "pelvis": 1.06, "upper_arm_r": 0.96, "upper_arm_l": 0.96},
                   head_img=head)
    write_character(os.path.join(base, "riley"), "riley", "Riley", m2,
                    "Same part layout as Matthew: different head (heads sheet), clothing colours and proportions.",
                    joints(shoulder_scale=1.08, hip_scale=1.06))
    club = club_from_sheet(os.path.join(src, "equipment/clubs_balls_tees_flags.png"), os.path.join(base, "shared/club_iron.png"))
    with open(os.path.join(base, "shared/club_iron.json"), "w") as fh:
        json.dump(club, fh, indent=1)
    print("parts written; club", club)


if __name__ == "__main__":
    main()
