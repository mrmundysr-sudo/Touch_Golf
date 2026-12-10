"""Touch Character Standard v2 (docs/CHARACTER_STANDARD.md) - the single source of the numbers.

Used by: make_templates.py (templates, assembly guide, test fixture), import_parts.py (artwork -> package) and
validate_character.py (checks). The Godot runtime reads the generated character.json, never this file.

Conventions
* Reference figure: 1600 px from the sole to the top of the head (1.80 m -> 888.9 px per metre), standing straight,
  arms hanging at the sides a little away from the body, feet hip-width apart.
* Joint coordinates: pixels relative to the hip centre, y down. `_l` = the character's LEFT (screen right in a front
  view). A right-handed golfer's left side leads.
* Every part image is drawn UPRIGHT as it hangs on the standing figure (head up, arms and legs hanging down), on a
  canvas of exactly the listed size, with the joint it rotates about (pivot) and the joint it points to (tip) at the
  listed pixels. The runtime aligns pivot -> tip with the bone; overlap margins hide the joints when bones rotate.
* Three-quarter and side views face SCREEN RIGHT (the target in the face-on golf view); the runtime mirrors them.
"""

HEIGHT_PX = 1600
HEIGHT_M = 1.80
PX_PER_M = round(HEIGHT_PX / HEIGHT_M, 2)

JOINTS = {
    "hip_c": (0, 0), "crotch": (0, 95),
    "shoulder_c": (0, -560), "neck": (0, -600), "head_top": (0, -850),
    "shoulder_l": (180, -545), "elbow_l": (200, -265), "wrist_l": (215, -25), "grip_l": (220, 70),
    "shoulder_r": (-180, -545), "elbow_r": (-200, -265), "wrist_r": (-215, -25), "grip_r": (-220, 70),
    "hip_l": (85, 15), "knee_l": (95, 375), "ankle_l": (100, 700), "toe_l": (100, 745), "sole_l": (100, 750),
    "hip_r": (-85, 15), "knee_r": (-95, 375), "ankle_r": (-100, 700), "toe_r": (-100, 745), "sole_r": (-100, 750),
}

# part: bone joints (pivot -> tip), canvas (w, h), pivot/tip pixels in the canvas, z (draw order, higher = in front),
# views, what the drawing contains.
PARTS = {
    "head":        dict(joints=("neck", "head_top"), canvas=(340, 400), pivot=(170, 330), tip=(170, 80), z=12,
                        views=("front", "three_quarter", "side"),
                        desc="head, hair and neck down to the collar line; ears; no hat unless the character wears one"),
    "torso":       dict(joints=("hip_c", "shoulder_c"), canvas=(460, 720), pivot=(230, 640), tip=(230, 80), z=4,
                        views=("front", "three_quarter", "side"),
                        desc="shirt from the collar to just below the belt line, NO ARMS; rounded shoulder caps"),
    "pelvis":      dict(joints=("hip_c", "crotch"), canvas=(360, 260), pivot=(180, 70), tip=(180, 165), z=3,
                        views=("front", "three_quarter", "side"),
                        desc="belt and trousers from the waist to the top of the thighs"),
    "upper_arm_l": dict(joints=("shoulder_l", "elbow_l"), canvas=(170, 400), pivot=(85, 60), tip=(85, 341), z=7,
                        views=("front",), desc="left sleeve and upper arm, rounded at both ends"),
    "forearm_l":   dict(joints=("elbow_l", "wrist_l"), canvas=(150, 340), pivot=(75, 50), tip=(75, 290), z=8,
                        views=("front",), desc="left forearm (sleeve end / bare skin) to the wrist, NO HAND"),
    "hand_l":      dict(joints=("wrist_l", "grip_l"), canvas=(150, 200), pivot=(75, 45), tip=(75, 140), z=10,
                        views=("front",), desc="left hand (glove) CLOSED around a vertical club grip, grip not drawn"),
    "upper_arm_r": dict(joints=("shoulder_r", "elbow_r"), canvas=(170, 400), pivot=(85, 60), tip=(85, 341), z=5,
                        views=("front",), desc="right sleeve and upper arm"),
    "forearm_r":   dict(joints=("elbow_r", "wrist_r"), canvas=(150, 340), pivot=(75, 50), tip=(75, 290), z=6,
                        views=("front",), desc="right forearm to the wrist, NO HAND"),
    "hand_r":      dict(joints=("wrist_r", "grip_r"), canvas=(150, 200), pivot=(75, 45), tip=(75, 140), z=11,
                        views=("front",), desc="right hand (bare) CLOSED around a vertical club grip, grip not drawn"),
    "thigh_l":     dict(joints=("hip_l", "knee_l"), canvas=(220, 470), pivot=(110, 55), tip=(110, 415), z=2,
                        views=("front",), desc="left trouser leg from the hip to just below the knee"),
    "shin_l":      dict(joints=("knee_l", "ankle_l"), canvas=(180, 420), pivot=(90, 50), tip=(90, 375), z=1,
                        views=("front",), desc="left trouser leg from the knee to the hem over the shoe"),
    "foot_l":      dict(joints=("ankle_l", "toe_l"), canvas=(220, 160), pivot=(110, 40), tip=(110, 85), z=0,
                        views=("front",), desc="left golf shoe seen from the front, toe turned out slightly"),
    "thigh_r":     dict(joints=("hip_r", "knee_r"), canvas=(220, 470), pivot=(110, 55), tip=(110, 415), z=2,
                        views=("front",), desc="right trouser leg from the hip to just below the knee"),
    "shin_r":      dict(joints=("knee_r", "ankle_r"), canvas=(180, 420), pivot=(90, 50), tip=(90, 375), z=1,
                        views=("front",), desc="right trouser leg from the knee to the hem"),
    "foot_r":      dict(joints=("ankle_r", "toe_r"), canvas=(220, 160), pivot=(110, 40), tip=(110, 85), z=0,
                        views=("front",), desc="right golf shoe seen from the front"),
}

EXPRESSIONS = {
    "neutral": "relaxed, mouth closed",
    "focused": "eyes down at the ball, brows slightly lowered, lips pressed",
    "happy": "warm open smile",
    "cheering": "big open-mouthed grin, eyebrows up",
    "disappointed": "brows up in the middle, mouth turned down, eyes down",
    "surprised": "eyes wide, brows high, small open 'o' mouth",
}
# expressions are front-view heads on the head canvas, same pivot / tip as head/front

# clubs: drawn shaft vertical, grip at the top, 1 px = 1 mm; pivot = lead-hand grip point (40 mm below the butt),
# tip = the bottom of the club head (leading edge)
CLUBS = {
    "driver": dict(length_mm=1145, canvas=(200, 1200), pivot=(100, 40), tip=(100, 1185)),
    "iron7":  dict(length_mm=950, canvas=(170, 1000), pivot=(85, 40), tip=(85, 990)),
    "wedge":  dict(length_mm=905, canvas=(170, 960), pivot=(85, 40), tip=(85, 945)),
    "putter": dict(length_mm=870, canvas=(200, 920), pivot=(100, 40), tip=(100, 910)),
}

VIEW_YAW = {"front": "|yaw| < 22 deg", "three_quarter": "22-60 deg", "side": "> 60 deg"}


def bone_length(part):
    a, b = PARTS[part]["joints"]
    (ax, ay), (bx, by) = JOINTS[a], JOINTS[b]
    return ((ax - bx) ** 2 + (ay - by) ** 2) ** 0.5


def canvas_length(part):
    p = PARTS[part]
    return ((p["pivot"][0] - p["tip"][0]) ** 2 + (p["pivot"][1] - p["tip"][1]) ** 2) ** 0.5


def texture_path(part, view):
    return f"{view}/{part}.png"


def manifest(char_id, name, views_present=None, expressions_present=None, club="../shared/clubs/iron7.json",
             extra=None):
    """character.json (touch-character2d/2) for a package laid out per the standard."""
    parts = {}
    for p, spec in PARTS.items():
        views = {}
        for v in spec["views"]:
            if views_present is not None and (p, v) not in views_present:
                continue
            views[v] = {"texture": texture_path(p, v), "pivot": list(spec["pivot"]), "tip": list(spec["tip"]),
                        "z": spec["z"]}
        if views:
            parts[p] = {"views": views}
    hp = PARTS["head"]
    exprs = {e: {"texture": f"expressions/{e}.png", "pivot": list(hp["pivot"]), "tip": list(hp["tip"])}
             for e in EXPRESSIONS if expressions_present is None or e in expressions_present}
    d = {"format": "touch-character2d/2", "id": char_id, "name": name, "skeleton": "humanoid2d/1",
         "height_m": HEIGHT_M, "pixels_per_metre": PX_PER_M,
         "joints": {k: list(v) for k, v in JOINTS.items()}, "parts": parts, "expressions": exprs,
         "props": {"club": club}}
    if extra:
        d.update(extra)
    return d


def club_manifest(kind, texture=None):
    c = CLUBS[kind]
    return {"format": "touch-prop2d/1", "id": kind, "texture": texture or f"{kind}.png", "pivot": list(c["pivot"]),
            "tip": list(c["tip"]), "length_m": c["length_mm"] / 1000.0, "z": 9}
