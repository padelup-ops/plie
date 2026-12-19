"""Convertit les deux modèles de main de MediaPipe (TFLite, Apache-2.0) en Core ML, en passant par PyTorch."""
import sys, warnings
import numpy as np, torch
warnings.filterwarnings('ignore')
import coremltools as ct
from tfl2torch import Net

out_dir = sys.argv[1]
JOBS = [('models/hand_detector.tflite', 'HandPalm', 192, ['boxes', 'scores']),
        ('models/hand_landmarks_detector.tflite', 'HandPoints', 224, ['points', 'presence', 'handedness', 'world'])]
for path, name, size, outs in JOBS:
    net = Net(path).eval()
    x = torch.rand(1, 3, size, size)
    with torch.no_grad():
        net(x)
        traced = torch.jit.trace(net, x, strict=False)
    model = ct.convert(traced, convert_to=sys.argv[2],
                       inputs=[ct.ImageType(name='image', shape=(1, 3, size, size), scale=1 / 255.0,
                                            color_layout=ct.colorlayout.RGB)],
                       outputs=[ct.TensorType(name=n, dtype=np.float32) for n in outs],
                       minimum_deployment_target=ct.target.iOS16 if sys.argv[2] == 'mlprogram' else None)
    model.author = 'MediaPipe Authors (Google), converti pour Fold Holo'
    model.license = 'Apache-2.0'
    model.short_description = f'MediaPipe {name} : modèle {path.split("/")[-1]} du Hand Landmarker (float16), rejoué sans la bibliothèque MediaPipe.'
    ext = 'mlpackage' if sys.argv[2] == 'mlprogram' else 'mlmodel'
    model.save(f'{out_dir}/{name}.{ext}')
    spec = model.get_spec()
    print(name, [(o.name, list(o.type.multiArrayType.shape)) for o in spec.description.output])
