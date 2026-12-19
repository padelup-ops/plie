import json, math, numpy as np
from PIL import Image
import refpipe as R
out = {}
for name in ['thumb_up', 'pointing_up']:
    img = np.asarray(Image.open(f'testdata/{name}.jpg').convert('RGB'), np.float32) / 255
    h, w, _ = img.shape
    (rect, score) = R.palms(img)[0]
    pts, presence, handed, world, mat = R.points(img, rect)
    nxt = R.next_rect(pts)
    p2, pr2, _, w2, _ = R.points(img, nxt)
    exp = R.expected(f'testdata/{name}_landmarks.pbtxt')
    out[name] = dict(size=[w, h], rect=[round(float(v), 3) for v in rect], score=round(score, 4), presence=round(presence, 4), handed=round(handed, 4),
                     points=[[round(float(v), 2) for v in p] for p in pts], next=[round(float(v), 3) for v in nxt],
                     second=[[round(float(v), 2) for v in p] for p in p2], world=[[round(float(v), 4) for v in p] for p in world],
                     official=[[round(float(e[0] * w), 2), round(float(e[1] * h), 2)] for e in exp],
                     pinch3=round(float(np.linalg.norm(world[4] - world[8]) / np.linalg.norm(world[0] - world[9])), 4),
                     pinch2=round(float(np.linalg.norm(pts[4, :2] - pts[8, :2]) / np.linalg.norm(pts[0, :2] - pts[9, :2])), 4))
json.dump(out, open('ref.json', 'w'))
for k, v in out.items():
    print(k, v['size'], 'rect', v['rect'], 'next', v['next'], 'score', v['score'], 'presence', v['presence'], 'pinch3', v['pinch3'], 'pinch2', v['pinch2'])
    print('  wrist', v['points'][0], 'index tip', v['points'][8], 'world wrist', v['world'][0], 'world tip', v['world'][8])
print(R.ANCHORS[0], R.ANCHORS[1], R.ANCHORS[2], R.ANCHORS[1151], R.ANCHORS[1152], R.ANCHORS[-1])
