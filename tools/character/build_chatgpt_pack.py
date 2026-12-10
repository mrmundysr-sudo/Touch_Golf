#!/usr/bin/env python3
"""Build the artwork-production ZIP for ChatGPT / Grok: docs, one numbered template per prompt (00-32) in the
order the art should be produced, the original Matthew reference art, the assembly guide and an exact spec sheet.

  python3 tools/character/build_chatgpt_pack.py <out_dir> [art_source_dir]
"""
import csv
import json
import os
import shutil
import sys
import zipfile

from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import standard as S  # noqa: E402
from make_templates import font, make_guide, template_image  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
NAME = "touch_golf_matthew_artwork_pack"

# production order = the prompt numbers in docs/ART_GENERATION_PROMPTS.md
ORDER = [
    (0, "style_lock", None, None, "Style and character lock - send first with the reference images (no image to save)"),
    (1, "front__torso.png", "torso", "front", "armless torso, front"),
    (2, "three_quarter__torso.png", "torso", "three_quarter", "armless torso, 3/4 facing screen right"),
    (3, "side__torso.png", "torso", "side", "armless torso, profile facing screen right"),
    (4, "front__pelvis.png", "pelvis", "front", "belt + trousers waist to top of thighs, front"),
    (5, "three_quarter__pelvis.png", "pelvis", "three_quarter", "pelvis, 3/4 facing screen right"),
    (6, "side__pelvis.png", "pelvis", "side", "pelvis, profile facing screen right"),
    (7, "front__head.png", "head", "front", "head + neck, front, neutral"),
    (8, "three_quarter__head.png", "head", "three_quarter", "head, 3/4 facing screen right"),
    (9, "side__head.png", "head", "side", "head, profile facing screen right"),
    (10, "expression__neutral.png", "head", "front", "expression: neutral (= #7)"),
    (11, "expression__focused.png", "head", "front", "expression: focused, eyes down at the ball"),
    (12, "expression__happy.png", "head", "front", "expression: happy, warm smile"),
    (13, "expression__cheering.png", "head", "front", "expression: cheering, big grin"),
    (14, "expression__disappointed.png", "head", "front", "expression: disappointed"),
    (15, "expression__surprised.png", "head", "front", "expression: surprised"),
    (16, "front__upper_arm_l.png", "upper_arm_l", "front", "LEFT upper arm (sleeve), hanging"),
    (17, "front__upper_arm_r.png", "upper_arm_r", "front", "RIGHT upper arm (sleeve), hanging"),
    (18, "front__forearm_l.png", "forearm_l", "front", "LEFT forearm, rolled cuff to wrist, no hand"),
    (19, "front__forearm_r.png", "forearm_r", "front", "RIGHT forearm, no hand"),
    (20, "front__hand_l.png", "hand_l", "front", "LEFT gloved hand closed on an invisible vertical grip"),
    (21, "front__hand_r.png", "hand_r", "front", "RIGHT bare hand closed on an invisible vertical grip"),
    (22, "front__thigh_l.png", "thigh_l", "front", "LEFT thigh (trousers), hip to below knee"),
    (23, "front__thigh_r.png", "thigh_r", "front", "RIGHT thigh"),
    (24, "front__shin_l.png", "shin_l", "front", "LEFT shin (trousers), knee to hem"),
    (25, "front__shin_r.png", "shin_r", "front", "RIGHT shin"),
    (26, "front__foot_l.png", "foot_l", "front", "LEFT golf shoe, front, toe out to screen right"),
    (27, "front__foot_r.png", "foot_r", "front", "RIGHT golf shoe, front, toe out to screen left"),
    (28, "club__iron7.png", "club:iron7", None, "7-iron, straight, vertical, grip up, face to screen right"),
    (29, "club__driver.png", "club:driver", None, "driver, same rules"),
    (30, "club__wedge.png", "club:wedge", None, "sand wedge, same rules"),
    (31, "club__putter.png", "club:putter", None, "blade putter, same rules"),
    (32, "front__aposes.png", "figure", None, "OPTIONAL full figure in the standard pose (consistency check)"),
]

REFERENCES = [
    ("R1_matthew_turnaround.png", "characters/matthew_turnaround_rig_reference.png"),
    ("R2_matthew_face_likeness.jpg", "reference/matthew_touch_chess_original.jpg"),
    ("R3_matthew_swing_sequence_style.png", "characters/full_swing_sequence.png"),
]


def club_template(kind):
    c = S.CLUBS[kind]
    w, h = c["canvas"]
    im = Image.new("RGB", (w, h), (255, 255, 255))
    d = ImageDraw.Draw(im)
    for y in range(0, h, 20):
        d.line([(0, y), (w, y)], fill=(238, 238, 238))
    for x in range(0, w, 20):
        d.line([(x, 0), (x, h)], fill=(238, 238, 238))
    cx = c["pivot"][0]
    d.rectangle([cx - 12, 0, cx + 12, 260], fill=(205, 225, 245))
    d.rectangle([cx - 4, 260, cx + 4, c["tip"][1] - 60], fill=(205, 225, 245))
    d.polygon([(cx - 6, c["tip"][1] - 70), (cx + w * 0.4, c["tip"][1] - 20), (cx + w * 0.4, c["tip"][1]),
               (cx - 10, c["tip"][1])], fill=(205, 225, 245))
    for (x, y), col, nm in ((c["pivot"], (220, 40, 40), "pivot (lead hand)"), (c["tip"], (40, 120, 220), "tip")):
        d.ellipse([x - 8, y - 8, x + 8, y + 8], outline=col, width=3)
        d.text((x + 12, y - 8), nm, fill=col, font=font(12))
    d.rectangle([0, 0, w - 1, h - 1], outline=(120, 120, 120))
    d.text((4, 4), f"club {kind} {w}x{h}", fill=(60, 60, 60), font=font(12))
    d.text((4, 20), f"1 px = 1 mm ({c['length_mm']} mm)", fill=(60, 60, 60), font=font(11))
    return im


def number_banner(im, n, title):
    """Put the prompt number on a copy of the template, above it (outside the drawing area)."""
    W = max(im.width, 360)
    out = Image.new("RGB", (W, im.height + 46), (250, 248, 243))
    out.paste(im, ((W - im.width) // 2, 46))
    d = ImageDraw.Draw(out)
    d.text((6, 4), f"#{n:02d}", fill=(200, 40, 40), font=font(22))
    d.text((62, 8), title[:46], fill=(40, 40, 40), font=font(12))
    d.text((62, 26), "template - do not copy grid / dots / labels", fill=(130, 130, 130), font=font(10))
    return out


def spec_rows():
    rows = []
    for n, fname, part, view, desc in ORDER:
        if part is None:
            rows.append(dict(n=n, file=fname, canvas="-", min_generate="-", pivot="-", tip="-", bone_px="-",
                             facing="-", description=desc))
        elif part.startswith("club:"):
            c = S.CLUBS[part[5:]]
            rows.append(dict(n=n, file=fname, canvas=f"{c['canvas'][0]}x{c['canvas'][1]}",
                             min_generate=f"{c['canvas'][0]}x{c['canvas'][1]} (shaft vertical)",
                             pivot=f"{c['pivot'][0]},{c['pivot'][1]}", tip=f"{c['tip'][0]},{c['tip'][1]}",
                             bone_px=c["length_mm"], facing="face to screen right", description=desc))
        elif part == "figure":
            rows.append(dict(n=n, file=fname, canvas=f"~900x{S.HEIGHT_PX + 100}", min_generate="1024x1792",
                             pivot="see assembly guide", tip="-", bone_px=f"{S.HEIGHT_PX} tall",
                             facing="front", description=desc))
        else:
            sp = S.PARTS[part]
            rows.append(dict(n=n, file=fname, canvas=f"{sp['canvas'][0]}x{sp['canvas'][1]}",
                             min_generate=f"{sp['canvas'][0] * 2}x{sp['canvas'][1] * 2} (same aspect, white bg)",
                             pivot=f"{sp['pivot'][0]},{sp['pivot'][1]}", tip=f"{sp['tip'][0]},{sp['tip'][1]}",
                             bone_px=round(S.bone_length(part)),
                             facing="screen right" if view in ("three_quarter", "side") else "front",
                             description=desc))
    return rows


def main():
    out = os.path.abspath(sys.argv[1])
    art = sys.argv[2] if len(sys.argv) > 2 else os.path.join(ROOT, "art_source")
    stage = os.path.join(out, NAME)
    shutil.rmtree(stage, ignore_errors=True)
    for sub in ("1_read_first", "2_reference_art", "3_templates_in_order", "4_return_your_images_here"):
        os.makedirs(os.path.join(stage, sub), exist_ok=True)
    for doc in ("ART_GENERATION_PROMPTS.md", "CHARACTER_STANDARD.md", "ART_ASSET_REQUESTS.md", "CHARACTER_SYSTEM.md"):
        shutil.copy(os.path.join(ROOT, "docs", doc), os.path.join(stage, "1_read_first", doc))
    make_guide(os.path.join(stage, "1_read_first", "assembly_guide.png"))
    missing_refs = []
    for dst, src in REFERENCES:
        p = os.path.join(art, src)
        if os.path.exists(p):
            shutil.copy(p, os.path.join(stage, "2_reference_art", dst))
        else:
            missing_refs.append(src)
    tdir = os.path.join(stage, "3_templates_in_order")
    count = 0
    for n, fname, part, view, desc in ORDER:
        if part is None:
            im = Image.open(os.path.join(stage, "1_read_first", "assembly_guide.png")).convert("RGB")
            im.thumbnail((1300, 1300))
            name = f"{n:02d}_style_lock__attach_R1_R2_R3.png"
        elif part.startswith("club:"):
            im = club_template(part[5:])
            name = f"{n:02d}_{fname[:-4]}__template.png"
        elif part == "figure":
            im = Image.open(os.path.join(stage, "1_read_first", "assembly_guide.png")).convert("RGB")
            im = im.crop((0, 90, 800, 1180))
            name = f"{n:02d}_{fname[:-4]}__template.png"
        else:
            im = template_image(part, view)
            name = f"{n:02d}_{fname[:-4]}__template.png"
        number_banner(im, n, desc).save(os.path.join(tdir, name))
        count += 1
    rows = spec_rows()
    with open(os.path.join(stage, "SPEC_dimensions_pivots_naming.csv"), "w", newline="") as fh:
        w = csv.DictWriter(fh, fieldnames=list(rows[0]))
        w.writeheader()
        w.writerows(rows)
    lines = ["# Exact dimensions, pivot locations and naming (in production order)", "",
             f"Reference figure {S.HEIGHT_PX} px sole to head top ({S.HEIGHT_M} m). Pivot = joint the part rotates about "
             "(red dot on the template), tip = the next joint (blue dot), both in template pixels (x right, y down). "
             "Generate at least 2x the template size, same aspect ratio, plain white background; the part fills the "
             "frame top to bottom like the template.", "",
             "| # | save as | template canvas | generate at least | pivot | tip | bone px | facing | what |",
             "|---|---|---|---|---|---|---|---|---|"]
    for r in rows:
        lines.append(f"| {r['n']:02d} | `{r['file']}` | {r['canvas']} | {r['min_generate']} | {r['pivot']} | "
                     f"{r['tip']} | {r['bone_px']} | {r['facing']} | {r['description']} |")
    lines += ["", "Joints of the assembled figure (px from the hip centre, y down): " +
              ", ".join(f"{k} {v}" for k, v in S.JOINTS.items())]
    open(os.path.join(stage, "SPEC_dimensions_pivots_naming.md"), "w").write("\n".join(lines) + "\n")
    json.dump({"order": [dict(r) for r in rows], "joints": S.JOINTS,
               "parts": {k: {kk: vv for kk, vv in v.items()} for k, v in S.PARTS.items()}, "clubs": S.CLUBS},
              open(os.path.join(stage, "SPEC.json"), "w"), indent=1, default=list)
    open(os.path.join(stage, "4_return_your_images_here", "PUT_IMAGES_HERE.txt"), "w").write(
        "Save every generated image here with the exact 'save as' name from SPEC (e.g. front__torso.png).\n"
        "Zip this folder and send it back; it is imported with tools/character/import_parts.py.\n")
    refs_txt = "\n".join(f"* `2_reference_art/{d}` - from `art_source/{s}`" for d, s in REFERENCES)
    open(os.path.join(stage, "00_START_HERE.md"), "w").write(f"""# Touch Golf - Matthew artwork pack (for ChatGPT)

Produce the 32 images of the high-quality Matthew character for the Touch Golf 2D skeletal rig, **in the numbered
order**. Everything needed is in this ZIP.

1. Open one ChatGPT conversation for the whole set (keeps the style and the character consistent).
2. Attach the three reference images in `2_reference_art/` and paste **Prompt 0** from
   `1_read_first/ART_GENERATION_PROMPTS.md`. Wait for "ready".
3. For #01 to #32: attach `3_templates_in_order/NN_..._template.png` and paste prompt NN
   ("Using the attached template for framing: draw ..." + the description in the prompts table).
4. Save each result with the exact name in `SPEC_dimensions_pivots_naming.md` (column "save as") into
   `4_return_your_images_here/`. #10 is a copy of #07. #32 is optional.
5. Reject and regenerate any image with text, a frame, dots, a ground shadow, extra objects, colour beyond muted
   sepia, or a different shirt / hair from the earlier images.

Files
* `1_read_first/` - ART_GENERATION_PROMPTS.md (the prompts), CHARACTER_STANDARD.md (the standard),
  ART_ASSET_REQUESTS.md, CHARACTER_SYSTEM.md, assembly_guide.png (how the parts fit together, every joint)
* `2_reference_art/` - original Matthew reference artwork:
{refs_txt}
* `3_templates_in_order/` - {count} numbered templates (00-32): exact canvas, pivot (red), tip (blue), overlap
  area, facing. #00 is the style-lock overview.
* `SPEC_dimensions_pivots_naming.md` / `.csv` / `SPEC.json` - exact dimensions, pivot locations and file names.
""")
    zpath = os.path.join(out, NAME + ".zip")
    if os.path.exists(zpath):
        os.remove(zpath)
    with zipfile.ZipFile(zpath, "w", zipfile.ZIP_DEFLATED) as z:
        for base, _, files in os.walk(stage):
            for f in sorted(files):
                p = os.path.join(base, f)
                z.write(p, os.path.relpath(p, out))
    print(zpath, f"templates={count}", "missing refs: " + (", ".join(missing_refs) or "none"))


if __name__ == "__main__":
    main()
