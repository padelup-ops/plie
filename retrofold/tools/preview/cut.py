"""The App Store preview's picture: the app's own screen only, cut to the music. python cut.py CONFIG.json OUT.mp4

CONFIG: {"size": [W, H], "fit": true (the whole screen inside the frame, not cropped to fill it), "shelf": {"dir", "moves": [four move starts, recording seconds], "pace"},
         "games": [{"dir", "start", "pace"} x3]}   (dirs as written by footage.py)
The recordings are slow (the shelf eight times, the games twice): each film frame takes the last picture the
recording held at that moment, at real speed. 30 frames a second, no drawn device, no text over the app.
"""
import bisect
import json
import subprocess as sp
import sys
from pathlib import Path

import cv2 as cv
import numpy as np

FPS, TOTAL = 30, 18.5
TURNS = [1.0, 2.0, 3.0]            # the row turns to the next cartridge, on the beat
GAMES = [4.0, 8.0, 12.0]           # three games, four seconds each, cut on the bar
BACK = 16.0                        # the shelf again: it is leafed through to its last pick
REST = 0.1                         # the still before a move sits this long ahead of it (film time): the name under the row changes just before

cfg = json.load(open(sys.argv[1]))
W, H = cfg["size"]


def load(d):
    d = Path(d)
    return d, json.load(open(d / "times.json"))["times"]


shelf_dir, shelf_t = load(cfg["shelf"]["dir"])
games = [load(g["dir"]) for g in cfg["games"]]
cache = {}


def frame(d, times, tau):
    i = max(0, bisect.bisect_right(times, tau) - 1)
    key = (d, i)
    if key not in cache:
        if len(cache) > 8:
            cache.clear()
        im = cv.imread(str(d / f"{i:06d}.jpg"))
        h, w = im.shape[:2]
        if cfg.get("fit"):                         # the whole screen inside the frame, black on the sides
            k = min(W / w, H / h)
            im = cv.resize(im, (round(w * k) // 2 * 2, round(h * k) // 2 * 2), interpolation=cv.INTER_AREA)
            y, x = (H - im.shape[0]) // 2, (W - im.shape[1]) // 2
            out = np.zeros((H, W, 3), np.uint8)
            out[y:y + im.shape[0], x:x + im.shape[1]] = im
            cache[key] = out
            return out
        k = max(W / w, H / h)                      # fill the frame; what little overflows is cropped evenly
        im = cv.resize(im, (round(w * k), round(h * k)), interpolation=cv.INTER_AREA if k < 1 else cv.INTER_CUBIC)
        y, x = (im.shape[0] - H) // 2, (im.shape[1] - W) // 2
        cache[key] = im[y:y + H, x:x + W]
    return cache[key]


def shelf_time(t):
    moves, pace = cfg["shelf"]["moves"], cfg["shelf"]["pace"]
    events = TURNS + [BACK]
    k = sum(1 for e in events if t >= e)
    if k == 0:
        return moves[0] - REST * pace
    tau = moves[k - 1] + pace * (t - events[k - 1])
    return min(tau, moves[k] - REST * pace) if k < len(moves) else tau


def picture(t):
    for n in (2, 1, 0):
        if GAMES[n] <= t < (GAMES[n + 1] if n < 2 else BACK):
            g = cfg["games"][n]
            d, times = games[n]
            return frame(d, times, g["start"] + g["pace"] * (t - GAMES[n]))
    return frame(shelf_dir, shelf_t, shelf_time(t))


if __name__ == "__main__":
    out = sys.argv[2]
    n = round(TOTAL * FPS)
    enc = sp.Popen(["ffmpeg", "-hide_banner", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "bgr24", "-s", f"{W}x{H}",
                    "-r", str(FPS), "-i", "-", "-c:v", "libx264", "-profile:v", "high", "-pix_fmt", "yuv420p",
                    "-crf", "16", "-maxrate", "11M", "-bufsize", "22M", "-preset", "slow", "-g", str(FPS), "-movflags", "+faststart",
                    out], stdin=sp.PIPE)
    for i in range(n):
        enc.stdin.write(picture(i / FPS).tobytes())
    enc.stdin.close()
    assert enc.wait() == 0
    print("picture", out, n, "frames")
