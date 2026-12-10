#!/usr/bin/env python3
"""Generate the Touch Character Standard v2 reference material from standard.py.

  python3 tools/character/make_templates.py fixture  <out_dir>   # flat-shape TEST character (runtime tests)
  python3 tools/character/make_templates.py templates <out_dir>  # one guide PNG per part / view (pivot, tip, overlap)
  python3 tools/character/make_templates.py guide <out_png> [<package_dir>]
                                                       # illustrated assembly guide (fixture shapes, or a package)

Fixture art is deliberately crude flat colour with "TEST" on it: it proves views, expressions, hands and feet in the
runtime and must never ship as character art.
"""
import json
import math
import os
import sys

from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import standard as S  # noqa: E402

WIDTHS = {  # (width at the pivot end, width at the tip end) of the fixture shapes, px
    "torso": (300, 370), "pelvis": (300, 250), "upper_arm": (120, 100), "forearm": (100, 80), "hand": (95, 85),
    "thigh": (165, 125), "shin": (120, 95), "foot": (150, 150),
}
COLORS = {"head": (226, 190, 160), "torso": (70, 110, 160), "pelvis": (150, 130, 95), "upper_arm": (70, 110, 160),
          "forearm": (226, 190, 160), "hand": (240, 240, 235), "thigh": (150, 130, 95), "shin": (150, 130, 95),
          "foot": (60, 60, 60)}
VIEW_SQUASH = {"front": 1.0, "three_quarter": 0.8, "side": 0.55}


def font(size):
    for f in ("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", "/usr/share/fonts/TTF/DejaVuSans-Bold.ttf"):
        if os.path.exists(f):
            return ImageFont.truetype(f, size)
    return ImageFont.load_default()


def base(part):
    return part[:-2] if part[-2:] in ("_l", "_r") else part


def fixture_part(part, view, expression=None):
    spec = S.PARTS[part]
    w, h = spec["canvas"]
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    b = base(part)
    col = COLORS[b]
    px, py = spec["pivot"]
    tx, ty = spec["tip"]
    sq = VIEW_SQUASH[view]
    if b == "head":
        rx, ry = 120 * sq + 15, 135
        cy = ty + ry
        d.rectangle([px - 45, cy, px + 45, py + 40], fill=col)                     # neck
        d.ellipse([px - rx, cy - ry, px + rx, cy + ry], fill=col, outline=(40, 30, 20), width=4)
        if view != "front":                                                         # nose shows the facing
            d.polygon([(px + rx - 10, cy - 10), (px + rx + 30, cy + 20), (px + rx - 10, cy + 30)], fill=col)
        label = (expression or "head")[:7]
    else:
        w0, w1 = WIDTHS[b]
        w0, w1 = w0 * (sq if b in ("torso", "pelvis") else 1), w1 * (sq if b in ("torso", "pelvis") else 1)
        y0 = min(py, ty) - (30 if b != "foot" else 20)
        y1 = max(py, ty) + (30 if b != "foot" else 45)
        top_w, bot_w = (w1, w0) if py > ty else (w0, w1)
        d.rounded_rectangle([px - max(top_w, bot_w) / 2, y0, px + max(top_w, bot_w) / 2, y1], radius=28, fill=col,
                            outline=(30, 30, 30), width=4)
        if view != "front":                                                         # arrow towards the facing side
            mid = (y0 + y1) / 2
            d.polygon([(px + 20, mid - 30), (px + max(top_w, bot_w) / 2 - 6, mid), (px + 20, mid + 30)],
                      fill=(255, 220, 0))
        label = b
    f = font(22)
    d.text((px, (py + ty) / 2 - 14), "TEST", fill=(255, 0, 0), font=f, anchor="mm")
    d.text((px, (py + ty) / 2 + 12), label + ("" if view == "front" else " " + view[:2]), fill=(255, 255, 255),
           font=font(16), anchor="mm")
    return im


IMPORT_TEMPLATE = """[remap]

importer="texture"
type="CompressedTexture2D"

[params]

compress/mode=0
mipmaps/generate=true
process/fix_alpha_border=true
"""


def write_import(png_path):
    """Godot keeps the params of an existing .import file: parts are drawn large and scaled down, so mipmaps on."""
    with open(png_path + ".import", "w") as fh:
        fh.write(IMPORT_TEMPLATE)


def make_fixture(out):
    os.makedirs(out, exist_ok=True)
    for p, spec in S.PARTS.items():
        for v in spec["views"]:
            path = os.path.join(out, S.texture_path(p, v))
            os.makedirs(os.path.dirname(path), exist_ok=True)
            fixture_part(p, v).save(path)
            write_import(path)
    os.makedirs(os.path.join(out, "expressions"), exist_ok=True)
    for e in S.EXPRESSIONS:
        path = os.path.join(out, "expressions", e + ".png")
        fixture_part("head", "front", e).save(path)
        write_import(path)
    club = S.CLUBS["iron7"]
    im = Image.new("RGBA", club["canvas"], (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    cx = club["pivot"][0]
    d.rectangle([cx - 14, 0, cx + 14, 260], fill=(30, 30, 30))
    d.rectangle([cx - 5, 260, cx + 5, club["tip"][1] - 60], fill=(180, 180, 185))
    d.polygon([(cx - 6, club["tip"][1] - 70), (cx + 70, club["tip"][1] - 20), (cx + 70, club["tip"][1]),
               (cx - 10, club["tip"][1])], fill=(150, 150, 160))
    d.text((cx, 500), "T", fill=(255, 0, 0), font=font(30), anchor="mm")
    im.save(os.path.join(out, "club_iron7.png"))
    write_import(os.path.join(out, "club_iron7.png"))
    with open(os.path.join(out, "club_iron7.json"), "w") as fh:
        json.dump(S.club_manifest("iron7", "club_iron7.png"), fh, indent=1)
    m = S.manifest("test_v2", "TEST fixture", club="club_iron7.json",
                   extra={"notes": "Flat-shape TEST fixture generated by tools/character/make_templates.py. Not art."})
    with open(os.path.join(out, "character.json"), "w") as fh:
        json.dump(m, fh, indent=1)
    print("fixture ->", out)


def template_image(part, view):
    """Guide for an illustrator / image generator: the exact canvas, pivot and tip, overlap zones, facing."""
    spec = S.PARTS[part]
    w, h = spec["canvas"]
    im = Image.new("RGB", (w, h), (255, 255, 255))
    d = ImageDraw.Draw(im)
    for x in range(0, w, 20):
        d.line([(x, 0), (x, h)], fill=(238, 238, 238))
    for y in range(0, h, 20):
        d.line([(0, y), (w, y)], fill=(238, 238, 238))
    sil = fixture_part(part, view)
    ghost = Image.new("RGB", (w, h), (205, 225, 245))
    im.paste(ghost, (0, 0), sil.split()[3].point(lambda a: 90 if a else 0))
    for (x, y), col, name in ((spec["pivot"], (220, 40, 40), "pivot"), (spec["tip"], (40, 120, 220), "tip")):
        d.ellipse([x - 9, y - 9, x + 9, y + 9], outline=col, width=3)
        d.line([(x - 16, y), (x + 16, y)], fill=col, width=2)
        d.line([(x, y - 16), (x, y + 16)], fill=col, width=2)
        d.text((x + 14, y - 22), name, fill=col, font=font(14))
    d.rectangle([0, 0, w - 1, h - 1], outline=(120, 120, 120))
    d.text((6, 4), f"{part} / {view}  {w}x{h}", fill=(60, 60, 60), font=font(13))
    if view != "front":
        d.text((w - 6, h - 6), "faces RIGHT ->", fill=(200, 120, 0), font=font(13), anchor="rd")
    return im


def make_templates(out):
    os.makedirs(out, exist_ok=True)
    for p, spec in S.PARTS.items():
        for v in spec["views"]:
            template_image(p, v).save(os.path.join(out, f"{v}__{p}.png"))
    print("templates ->", out)


# ------------------------------------------------------------------------------------------- assembly guide
def part_image(pkg, part, view):
    """(image, pivot, tip) - the fixture shape, or the package's own art and pivots."""
    spec = S.PARTS[part]
    if pkg is None:
        return fixture_part(part, view), spec["pivot"], spec["tip"]
    m = json.load(open(os.path.join(pkg, "character.json")))
    e = m["parts"].get(part, {}).get("views", {}).get(view)
    if not e:
        return None, None, None
    return Image.open(os.path.join(pkg, e["texture"])).convert("RGBA"), e["pivot"], e["tip"]


def assemble(pkg, view_body="front", scale=0.5):
    """The rest pose, assembled exactly as the runtime does it (part pivot on its joint, pivot->tip along the bone)."""
    joints, zs = dict(S.JOINTS), {p: S.PARTS[p]["z"] for p in S.PARTS}
    if pkg is not None:
        m = json.load(open(os.path.join(pkg, "character.json")))
        joints.update({k: tuple(v) for k, v in m["joints"].items()})
        for p, e in m["parts"].items():
            if p in zs:
                zs[p] = list(e["views"].values())[0]["z"] if "views" in e else e["z"]
    W, H = int(900 * scale * 2), int(1800 * scale)
    canvas = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    origin = (W / 2, H - 60 * scale - joints["sole_l"][1] * scale)
    order = sorted(S.PARTS, key=lambda p: zs[p])
    for p in order:
        spec = S.PARTS[p]
        v = view_body if view_body in spec["views"] else "front"
        im, piv, tip = part_image(pkg, p, v)
        if im is None:
            continue
        a, b = spec["joints"]
        ja, jb = joints[a], joints[b]
        bone_ang = math.atan2(jb[1] - ja[1], jb[0] - ja[0])
        img_ang = math.atan2(tip[1] - piv[1], tip[0] - piv[0])
        rot = math.degrees(bone_ang - img_ang)
        im = im.resize((max(1, int(im.width * scale)), max(1, int(im.height * scale))), Image.LANCZOS)
        pv = (piv[0] * scale, piv[1] * scale)
        # rotate about the pivot: pad so the pivot is the centre, then rotate
        R = int(math.hypot(im.width, im.height)) + 2
        pad = Image.new("RGBA", (2 * R, 2 * R), (0, 0, 0, 0))
        pad.paste(im, (int(R - pv[0]), int(R - pv[1])))
        pad = pad.rotate(-rot, resample=Image.BICUBIC)
        x = origin[0] + ja[0] * scale - R
        y = origin[1] + ja[1] * scale - R
        canvas.alpha_composite(pad, (int(x), int(y)))
    canvas.joints = joints
    canvas.zs = zs
    return canvas, origin


def make_guide(out_png, pkg=None):
    sc = 0.42
    fig, origin = assemble(pkg, "front", sc)
    W = 2600
    H = 1180
    im = Image.new("RGB", (W, H), (250, 248, 243))
    d = ImageDraw.Draw(im)
    title = "Touch Character Standard v2 - assembly guide"
    if pkg is not None:
        title = json.load(open(os.path.join(pkg, "character.json"))).get("name", "") + " - reference sheet (v2)"
    d.text((30, 20), title, fill=(30, 30, 30), font=font(34))
    d.text((30, 64), f"Reference figure {S.HEIGHT_PX} px sole-to-head ({S.HEIGHT_M} m, {S.PX_PER_M} px/m). "
           "Joint pixels relative to the hip centre, y down. _l = character's left (screen right).",
           fill=(80, 80, 80), font=font(17))
    im.paste(fig, (20, 100), fig)
    d = ImageDraw.Draw(im)
    ox, oy = 20 + origin[0], 100 + origin[1]
    for j, (x, y) in getattr(fig, "joints", S.JOINTS).items():
        px, py = ox + x * sc, oy + y * sc
        d.ellipse([px - 5, py - 5, px + 5, py + 5], fill=(220, 30, 30))
        if not j.endswith("_r") and j not in ("hip_c",):
            d.text((px + 8, py - 8), j, fill=(160, 20, 20), font=font(12))
    d.text((ox, oy + 6), "hip_c (0,0)", fill=(160, 20, 20), font=font(12), anchor="mt")
    # exploded parts with their canvases
    x0, y0, x, y, row_h = 820, 110, 820, 110, 0
    for p, spec in S.PARTS.items():
        if p.endswith("_r"):
            continue
        for v in spec["views"]:
            pim, piv, tip = part_image(pkg, p, v)
            if pim is None:
                continue
            s = 0.38
            t = pim.resize((int(pim.width * s), int(pim.height * s)), Image.LANCZOS)
            if x + t.width > W - 30:
                x, y, row_h = x0, y + row_h + 50, 0
            d.rectangle([x - 1, y - 1, x + t.width, y + t.height], outline=(170, 170, 170))
            im.paste(t, (x, y), t)
            for (qx, qy), col in ((piv, (220, 30, 30)), (tip, (30, 100, 220))):
                d.ellipse([x + qx * s - 4, y + qy * s - 4, x + qx * s + 4, y + qy * s + 4], fill=col)
            d.text((x, y + t.height + 4), f"{v}/{p}", fill=(50, 50, 50), font=font(12))
            d.text((x, y + t.height + 20), f"{pim.width}x{pim.height} z{getattr(fig, 'zs', {}).get(p, spec['z'])}",
                   fill=(120, 120, 120), font=font(11))
            x += t.width + 24
            row_h = max(row_h, t.height)
    ly = H - 120
    d.text((820, ly), "red = pivot (joint the part rotates about), blue = tip (next joint). Parts drawn upright; "
           "the runtime turns pivot->tip onto the bone.", fill=(60, 60, 60), font=font(15))
    d.text((820, ly + 24), "3/4 and side views face SCREEN RIGHT (the target); mirrored automatically. "
           "Right-side parts (_r) use the same canvases as _l.", fill=(60, 60, 60), font=font(15))
    d.text((820, ly + 48), "Overlap: every part extends past its joints (the margins in the canvas) so rotation "
           "never opens a gap. No joint markers on the art.", fill=(60, 60, 60), font=font(15))
    im.save(out_png)
    print("guide ->", out_png)


if __name__ == "__main__":
    cmd = sys.argv[1]
    if cmd == "fixture":
        make_fixture(sys.argv[2])
    elif cmd == "templates":
        make_templates(sys.argv[2])
    elif cmd == "guide":
        make_guide(sys.argv[2], sys.argv[3] if len(sys.argv) > 3 else None)
