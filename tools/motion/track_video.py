#!/usr/bin/env python3
"""Track a reference video with MediaPipe Pose (analysis tool only; nothing here ships in the game).

  python3 tools/motion/track_video.py <video.mp4> <pose_landmarker.task> <out.json> [overlay_dir]

Writes per-frame image-space landmarks (x, y in pixels, visibility) for the 33 MediaPipe joints, and optional
overlay images every 8 frames so the tracking can be checked by eye before any keyframe is trusted.
"""
import json
import os
import sys

import cv2
import mediapipe as mp
from mediapipe.tasks import python as mpt
from mediapipe.tasks.python import vision

EDGES = [(11, 12), (11, 13), (13, 15), (12, 14), (14, 16), (11, 23), (12, 24), (23, 24), (23, 25), (25, 27), (24, 26),
         (26, 28), (27, 31), (28, 32), (15, 19), (16, 20), (0, 11), (0, 12)]


def main():
    video, model, out = sys.argv[1], sys.argv[2], sys.argv[3]
    ov = sys.argv[4] if len(sys.argv) > 4 else None
    opt = vision.PoseLandmarkerOptions(base_options=mpt.BaseOptions(model_asset_path=model), running_mode=vision.RunningMode.VIDEO,
                                       min_pose_detection_confidence=0.2, min_tracking_confidence=0.2)
    lm = vision.PoseLandmarker.create_from_options(opt)
    cap = cv2.VideoCapture(video)
    fps = cap.get(cv2.CAP_PROP_FPS)
    frames = []
    n = 0
    if ov:
        os.makedirs(ov, exist_ok=True)
    while True:
        ok, f = cap.read()
        if not ok:
            break
        h, w = f.shape[:2]
        r = lm.detect_for_video(mp.Image(image_format=mp.ImageFormat.SRGB, data=cv2.cvtColor(f, cv2.COLOR_BGR2RGB)), int(n * 1000 / fps))
        pts = []
        if r.pose_landmarks:
            pts = [[round(p.x * w, 1), round(p.y * h, 1), round(p.visibility, 3), round(p.z * w, 1)] for p in r.pose_landmarks[0]]   # z: depth, same scale as x
        frames.append(pts)
        if ov and n % 8 == 0 and pts:
            for a, b in EDGES:
                cv2.line(f, (int(pts[a][0]), int(pts[a][1])), (int(pts[b][0]), int(pts[b][1])), (0, 0, 255), 2)
            for i, p in enumerate(pts):
                cv2.circle(f, (int(p[0]), int(p[1])), 3, (255, 0, 0) if i % 2 else (0, 160, 0), -1)
            cv2.putText(f, str(n), (10, 30), cv2.FONT_HERSHEY_SIMPLEX, 1, (0, 0, 0), 2)
            cv2.imwrite(os.path.join(ov, "f%03d.jpg" % n), f)
        n += 1
    with open(out, "w") as fh:
        json.dump({"video": os.path.basename(video), "fps": fps, "size": [w, h], "frames": frames}, fh)
    print("tracked", n, "frames,", sum(1 for f in frames if f), "with a pose")


if __name__ == "__main__":
    main()
