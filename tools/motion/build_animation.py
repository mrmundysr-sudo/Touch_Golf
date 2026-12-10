#!/usr/bin/env python3
"""Turn a tracked reference video (tools/motion/track_video.py output) into Touch 2D animation data.

  python3 tools/motion/build_animation.py <video.mp4> <track.json> <manual_keys.json|-> <out_animation.json> [check_dir]

Output format "touch-motion2d/1" (docs/CHARACTER_SYSTEM.md): per frame, GLOBAL screen-space bone angles in degrees
(0 = pointing right, 90 = pointing down; face-on camera, the golfer faces the viewer, target to screen right) for the
shared humanoid2d skeleton, root (hip centre) offset and IK targets (ankles, normalised by the address leg length),
torso / pelvis turn ratios, the club angle, and events (impact). Angles are independent of body proportions, so any
character skeleton can play them.

Club: MediaPipe does not track the club; its angle is found per frame by searching rays from the hands for the
darkest straight line (the shaft), then smoothed. Frames where that is unreliable (motion blur through impact,
club hidden behind the body) are overridden or filled from manual keys (<manual_keys.json>: {"club": {"frame": deg}}).
"""
import json
import math
import os
import sys

import cv2
import numpy as np

L_SH, R_SH, L_EL, R_EL, L_WR, R_WR = 11, 12, 13, 14, 15, 16
L_HIP, R_HIP, L_KN, R_KN, L_AN, R_AN = 23, 24, 25, 26, 27, 28
L_HEEL, R_HEEL, L_TOE, R_TOE, NOSE = 29, 30, 31, 32, 0


def ang(a, b):
    return math.degrees(math.atan2(b[1] - a[1], b[0] - a[0]))


def unwrap(series):
    out = []
    prev = None
    for v in series:
        if v is None:
            out.append(None)
            continue
        if prev is not None:
            while v - prev > 180:
                v -= 360
            while v - prev < -180:
                v += 360
        out.append(v)
        prev = v
    return out


def smooth(series, k=5):
    arr = np.array([np.nan if v is None else v for v in series], dtype=float)
    idx = np.arange(len(arr))
    ok = ~np.isnan(arr)
    arr = np.interp(idx, idx[ok], arr[ok])
    kern = np.ones(k) / k
    pad = np.pad(arr, (k // 2, k // 2), mode="edge")
    return np.convolve(pad, kern, mode="valid")


def club_angle(frame, grip, prev):
    """Search rays from the grip for the shaft: grey, darker than the background, low saturation."""
    hsv = cv2.cvtColor(frame, cv2.COLOR_BGR2HSV)
    gray = cv2.cvtColor(frame, cv2.COLOR_BGR2GRAY).astype(np.float32)
    h, w = gray.shape
    best, best_score = None, -1e9
    for a in range(0, 360, 2):
        r = math.radians(a)
        score = 0.0
        n = 0
        for d in range(18, 150, 3):
            x = int(grip[0] + math.cos(r) * d)
            y = int(grip[1] + math.sin(r) * d)
            if x < 0 or y < 0 or x >= w or y >= h:
                break
            g = gray[y, x]
            s = hsv[y, x, 1]
            # shaft: neutral grey (low saturation) and clearly darker than the light background
            score += (190.0 - g) * (1.0 if s < 40 else 0.25)
            n += 1
        if n < 10:
            continue
        score /= n
        if prev is not None:
            dd = abs((a - prev + 180) % 360 - 180)
            score -= dd * 0.15          # temporal continuity
        if score > best_score:
            best, best_score = a, score
    return best, best_score


def main():
    video, track, manual, out = sys.argv[1:5]
    check = sys.argv[5] if len(sys.argv) > 5 else None
    T = json.load(open(track))
    keys = json.load(open(manual)) if manual != "-" else {}
    fr = T["frames"]
    cap = cv2.VideoCapture(video)
    clubs, scores = [], []
    prev = None
    for i, p in enumerate(fr):
        ok, img = cap.read()
        if not ok or not p:
            clubs.append(None)
            scores.append(0)
            continue
        grip = ((p[L_WR][0] + p[R_WR][0]) / 2, (p[L_WR][1] + p[R_WR][1]) / 2)
        a, s = club_angle(img, grip, prev)
        clubs.append(a)
        scores.append(s)
        prev = a
    # manual overrides / fills
    for k, v in keys.get("club", {}).items():
        clubs[int(k)] = float(v)
    for k in keys.get("club_unreliable", []):
        a, b = k
        for i in range(a, b + 1):
            if str(i) not in keys.get("club", {}):
                clubs[i] = None
    if keys.get("club"):
        clubs = smooth(clubs, 3)          # manual keys are already unwrapped; linear interpolation + light smoothing
    else:
        clubs = smooth(unwrap(clubs), 3)

    def P(p, i):
        return np.array(p[i][:2])

    a0 = fr[keys.get("address_frame", 0)]
    hip0 = (P(a0, L_HIP) + P(a0, R_HIP)) / 2
    leg0 = (np.linalg.norm(P(a0, L_HIP) - P(a0, L_KN)) + np.linalg.norm(P(a0, L_KN) - P(a0, L_AN)) +
            np.linalg.norm(P(a0, R_HIP) - P(a0, R_KN)) + np.linalg.norm(P(a0, R_KN) - P(a0, R_AN))) / 2
    sh_w0 = np.linalg.norm(P(a0, L_SH) - P(a0, R_SH))
    hip_w0 = np.linalg.norm(P(a0, L_HIP) - P(a0, R_HIP))
    ch = {k: [] for k in ["spine", "neck", "upper_arm_l", "forearm_l", "upper_arm_r", "forearm_r", "thigh_l", "shin_l",
                          "thigh_r", "shin_r"]}
    root, ank_l, ank_r, turn_t, turn_p, hands, hand_src = [], [], [], [], [], [], []
    segs = {"spine": (None, None), "neck": (None, NOSE), "upper_arm_l": (L_SH, L_EL), "forearm_l": (L_EL, L_WR),
            "upper_arm_r": (R_SH, R_EL), "forearm_r": (R_EL, R_WR), "thigh_l": (L_HIP, L_KN), "shin_l": (L_KN, L_AN),
            "thigh_r": (R_HIP, R_KN), "shin_r": (R_KN, R_AN)}
    seglen = {k: [] for k in segs}
    for p in fr:
        hip = (P(p, L_HIP) + P(p, R_HIP)) / 2
        sh = (P(p, L_SH) + P(p, R_SH)) / 2
        ch["spine"].append(ang(hip, sh))
        ch["neck"].append(ang(sh, P(p, NOSE)))
        ch["upper_arm_l"].append(ang(P(p, L_SH), P(p, L_EL)))
        ch["forearm_l"].append(ang(P(p, L_EL), P(p, L_WR)))
        ch["upper_arm_r"].append(ang(P(p, R_SH), P(p, R_EL)))
        ch["forearm_r"].append(ang(P(p, R_EL), P(p, R_WR)))
        ch["thigh_l"].append(ang(P(p, L_HIP), P(p, L_KN)))
        ch["shin_l"].append(ang(P(p, L_KN), P(p, L_AN)))
        ch["thigh_r"].append(ang(P(p, R_HIP), P(p, R_KN)))
        ch["shin_r"].append(ang(P(p, R_KN), P(p, R_AN)))
        for k, (a_, b_) in segs.items():
            if k == "spine":
                seglen[k].append(float(np.linalg.norm(sh - hip)))
            elif k == "neck":
                seglen[k].append(float(np.linalg.norm(P(p, NOSE) - sh)))
            else:
                seglen[k].append(float(np.linalg.norm(P(p, a_) - P(p, b_))))
        root.append(((hip - hip0) / leg0).round(4).tolist())
        # hands: both are on the club; the tracker often loses the arm that crosses the body and leaves it hanging
        # by the hips. When the two wrists disagree, trust the one further from the hips.
        wl, wr = P(p, L_WR), P(p, R_WR)
        prev_h = (hip0 + np.array(hands[-1]) * leg0) if hands else (wl + wr) / 2
        if np.linalg.norm(wl - wr) < leg0 * 0.18:
            hp, src = (wl + wr) / 2, "both"
        elif np.linalg.norm(wl - prev_h) < np.linalg.norm(wr - prev_h):
            hp, src = wl, "lead"           # continuity: the hands do not jump between frames
        else:
            hp, src = wr, "trail"
        hands.append(((hp - hip0) / leg0).round(4).tolist())
        hand_src.append(src)
        ank_l.append(((P(p, L_AN) - hip0) / leg0).round(4).tolist())
        ank_r.append(((P(p, R_AN) - hip0) / leg0).round(4).tolist())
        turn_t.append(round(float(np.linalg.norm(P(p, L_SH) - P(p, R_SH)) / sh_w0), 3))
        turn_p.append(round(float(np.linalg.norm(P(p, L_HIP) - P(p, R_HIP)) / hip_w0), 3))
    for k in ch:
        ch[k] = [round(float(v), 2) for v in smooth(unwrap(ch[k]), 3)]
    # manual hand keys (normalised, relative to the address hip centre) override frames where the choice is wrong
    for k, v in keys.get("hands", {}).items():
        hands[int(k)] = v
    for a_, b_ in keys.get("hands_interpolate", []):
        for i in range(a_ + 1, b_):
            t = (i - a_) / (b_ - a_)
            hands[i] = [round(hands[a_][0] * (1 - t) + hands[b_][0] * t, 4), round(hands[a_][1] * (1 - t) + hands[b_][1] * t, 4)]
    # feet: the reference's ankles wobble a little; a golfer's lead foot stays planted, the trail foot stays planted
    # until impact and then rolls up onto its toe (the reference's own motion, eased in)
    af = keys.get("address_frame", 0)
    imp_f = keys.get("impact_frame", len(fr) // 2)
    lead0, trail0 = list(ank_l[af]), list(ank_r[af])
    ank_l = [lead0 for _ in ank_l]
    for i in range(len(ank_r)):
        if i <= imp_f:
            ank_r[i] = trail0
        else:
            t = min(1.0, (i - imp_f) / 12.0)
            ank_r[i] = [round(trail0[0] * (1 - t) + ank_r[i][0] * t, 4), round(trail0[1] * (1 - t) + ank_r[i][1] * t, 4)]
    hx = smooth([h[0] for h in hands], 3)
    hy = smooth([h[1] for h in hands], 3)
    hands = [[round(float(x), 4), round(float(y), 4)] for x, y in zip(hx, hy)]
    # foreshortening: on-screen segment length / the segment's full length (95th percentile over the clip).
    # In a face-on view, limbs pointing at / away from the camera get shorter instead of bending sideways.
    lengths = {}
    for k, v in seglen.items():
        ref = float(np.percentile(v, 95))
        lengths[k] = [round(float(x), 3) for x in np.clip(smooth([x / ref for x in v], 3), 0.3, 1.05)]
    # impact: after the top of the backswing, the frame where the club points closest to straight down (90 deg)
    top = keys.get("top_frame")
    if top is None:
        top = int(np.argmin(clubs[: int(len(clubs) * 0.75)]))
    after = np.arange(top, len(clubs))
    impact = int(after[np.argmin(np.abs(((clubs[after] - 90 + 180) % 360) - 180))]) if keys.get("impact_frame") is None else keys["impact_frame"]
    # signed body yaw (degrees): magnitude from the measured width ratios (acos), direction from the swing phase
    # (MediaPipe's depth estimate proved too noisy): backswing turns away from the target (negative), the
    # follow-through towards it (positive), blending through the downswing. Used to pick front / 3/4 / side art.
    top_f = keys.get("top_frame", top)
    imp_f2 = keys.get("impact_frame", impact)
    def yaw_series(ratios):
        out = []
        for i, r in enumerate(ratios):
            mag = math.degrees(math.acos(max(-1.0, min(1.0, r))))
            if i <= top_f:
                sgn = -1.0
            elif i >= imp_f2:
                sgn = 1.0
            else:
                sgn = -1.0 + 2.0 * (i - top_f) / max(imp_f2 - top_f, 1)
            out.append(mag * sgn)
        sm = list(smooth(out, 5))
        # past side-on the projected width grows again: after impact the turn never unwinds
        peak = -1e9
        for i in range(len(sm)):
            if i >= imp_f2:
                peak = max(peak, sm[i])
                sm[i] = peak
        return [round(float(v), 1) for v in sm]
    yaw_t = yaw_series(turn_t)
    yaw_p = yaw_series(turn_p)
    anim = {
        "format": "touch-motion2d/1",
        "skeleton": "humanoid2d/1",
        "source": os.path.basename(video),
        "fps": T["fps"],
        "view": "face_on",
        "frames": len(fr),
        "angles": ch,
        "lengths": lengths,
        "club": [round(float(v), 2) for v in clubs],
        "root": root,
        "hands": hands,
        "ankle_l": ank_l,
        "ankle_r": ank_r,
        "turn_torso": turn_t,
        "turn_pelvis": turn_p,
        "yaw_torso": yaw_t,
        "yaw_pelvis": yaw_p,
        "markers": {"address": keys.get("address_frame", 0), "takeaway": keys.get("takeaway_frame", 0), "top": top,
                    "impact": impact, "finish": keys.get("finish_frame", len(fr) - 1)},
    }
    json.dump(anim, open(out, "w"))
    print("frames", len(fr), "top", top, "impact", impact, "club range", round(min(clubs), 1), round(max(clubs), 1))
    if check:
        os.makedirs(check, exist_ok=True)
        cap = cv2.VideoCapture(video)
        for i in range(len(fr)):
            ok, img = cap.read()
            if i % 8 and i not in (top, impact):
                continue
            p = fr[i]
            grip = ((p[L_WR][0] + p[R_WR][0]) / 2, (p[L_WR][1] + p[R_WR][1]) / 2)
            r = math.radians(clubs[i])
            hp = hip0 + np.array(hands[i]) * leg0
            cv2.circle(img, (int(hp[0]), int(hp[1])), 9, (0, 160, 0), 3)
            cv2.line(img, (int(hp[0]), int(hp[1])), (int(hp[0] + math.cos(r) * 140), int(hp[1] + math.sin(r) * 140)), (0, 0, 255), 3)
            cv2.putText(img, "%d %s" % (i, "IMPACT" if i == impact else ("TOP" if i == top else "")), (10, 30), cv2.FONT_HERSHEY_SIMPLEX, 1, (0, 0, 0), 2)
            cv2.imwrite(os.path.join(check, "c%03d.jpg" % i), img)


if __name__ == "__main__":
    main()
