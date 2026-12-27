"""Cut a simulator recording into dated frames: python footage.py VIDEO OUT_DIR

Writes OUT_DIR/000000.jpg ... and OUT_DIR/times.json: each frame's time in the recording, the moments the row of
spines starts to move (found by how much the rack's band changes), and when the app's own screen arrives after
the launch. The recording keeps a picture only when the screen changes, so the times are uneven.
"""
import json
import subprocess as sp
import sys
from pathlib import Path

import cv2 as cv
import numpy as np

video, out = sys.argv[1], Path(sys.argv[2])
out.mkdir(parents=True, exist_ok=True)
for old in out.glob("*.jpg"):
    old.unlink()
probe = sp.run(["ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries", "frame=pts_time",
                "-of", "csv=p=0", video], capture_output=True, text=True, check=True).stdout.split()
times = [float(x.strip(",")) for x in probe if x.strip(",")]
cap = cv.VideoCapture(video)
n = 0
prev, change, app = None, [], None
while True:
    ok, im = cap.read()
    if not ok:
        break
    cv.imwrite(str(out / f"{n:06d}.jpg"), im, [cv.IMWRITE_JPEG_QUALITY, 95])
    small = cv.cvtColor(cv.resize(im, (im.shape[1] // 8, im.shape[0] // 8), interpolation=cv.INTER_AREA), cv.COLOR_BGR2GRAY).astype(np.float32)
    h, w = small.shape
    band = small[int(h * .26):int(h * .68)]
    change.append(0.0 if prev is None else float(np.abs(band - prev).mean()))
    prev = band
    # not the white launch screen, not the plain dark one: the app has drawn something
    if app is None and n and small.mean() < 150 and small[h // 2:, w // 2:].std() > 12:
        app = n
    n += 1
assert n == len(times), (n, len(times))
moves, quiet = [], 1e9
for i, c in enumerate(change):
    if c > .5 and quiet > 1.0:                 # motion after at least a second of rest: a move begins
        moves.append(times[i - 1] if i else times[i])
    quiet = 0.0 if c > .5 else quiet + (times[i] - times[i - 1] if i else 0)
json.dump({"times": times, "moves": moves, "change": change, "app": None if app is None else times[app]}, open(out / "times.json", "w"))
print(Path(video).name, n, "frames", "%.2f s" % times[-1], "| app screen at", None if app is None else round(times[app], 2),
      "| moves at", [round(m, 2) for m in moves])
