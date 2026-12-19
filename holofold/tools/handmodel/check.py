import sys, numpy as np, torch
from ai_edge_litert.interpreter import Interpreter
from tfl2torch import Net
for path in sys.argv[1:]:
    net = Net(path).eval()
    it = Interpreter(model_path=path); it.allocate_tensors()
    i0 = it.get_input_details()[0]; outs = it.get_output_details()
    rng = np.random.default_rng(1)
    worst = 0
    for trial in range(4):
        x = rng.random(i0['shape'], dtype=np.float32) if trial else np.full(i0['shape'], 0.5, np.float32)
        it.set_tensor(i0['index'], x); it.invoke()
        ref = [it.get_tensor(o['index']) for o in outs]
        with torch.no_grad():
            got = net(torch.from_numpy(x).permute(0, 3, 1, 2))
        for o, r, t in zip(outs, ref, got):
            d = float(np.abs(r - t.numpy()).max()); worst = max(worst, d / (1e-6 + float(np.abs(r).max())))
            if trial == 1: print(' ', o['name'], r.shape, 'écart max', f'{d:.2e}', 'amplitude', f'{float(np.abs(r).max()):.2f}')
    print(path, 'écart relatif max', f'{worst:.2e}', net.summary[:2], 'paramètres', len(net.params))
