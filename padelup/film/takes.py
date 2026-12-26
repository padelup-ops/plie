"""Lecture des séquences capturées dans l'app (images brutes RGBA à la suite)."""
import json
from pathlib import Path
import numpy as np

ROOT = Path(__file__).parent / "takes"


class Take:
    def __init__(self, name):
        meta = json.loads((ROOT / f"{name}.json").read_text())
        self.w, self.h, self.n = meta["width"], meta["height"], meta["frames"]
        self.events = meta["events"]
        self.data = np.memmap(ROOT / f"{name}.rgba", dtype=np.uint8, mode="r", shape=(self.n, self.h, self.w, 4))

    def rgb(self, i):
        return self.data[int(np.clip(i, 0, self.n - 1)), :, :, :3]

    def rgba(self, i):
        return self.data[int(np.clip(i, 0, self.n - 1))]

    def event(self, what, nth=0):
        return [e for e in self.events if e["what"] == what][nth]
