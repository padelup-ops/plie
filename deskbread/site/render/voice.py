# Deskbread : voix anglaise de la pub, une phrase par fichier dans voice/. Modèle Kokoro v1.0 (Apache-2.0) via kokoro-onnx :
#   pip install kokoro-onnx soundfile ; télécharger kokoro-v1.0.onnx et voices-v1.0.bin (github.com/thewh1teagle/kokoro-onnx, releases)
#   KOKORO_DIR=dossier_des_modèles python3 voice.py [voix] [vitesse]
import sys, os, json, numpy as np, soundfile as sf
from kokoro_onnx import Kokoro
MODELS = os.environ.get('KOKORO_DIR', '.')
k = Kokoro(f'{MODELS}/kokoro-v1.0.onnx', f'{MODELS}/voices-v1.0.bin')
VOICE = sys.argv[1] if len(sys.argv) > 1 else 'af_heart'
SPEED = float(sys.argv[2]) if len(sys.argv) > 2 else 1.0
LINES = [
  ('l1', 'Does your iPhone Duo wobble on the desk?'),
  ('l2', 'Blame the camera bump. Lying flat, one corner hangs in the air.'),
  ('l3', 'Meet Deskbread. A small rubber foot that sticks on below the cameras.'),
  ('l4', 'Now you tap, and it stays put.'),
  ('l5', 'Pick your color.'),
  ('l6', 'Pre-orders are open, at deskbread dot netlify dot app.'),
]
os.makedirs(f'voice', exist_ok=True)
info = {}
for name, text in LINES:
    x, sr = k.create(text, voice=VOICE, speed=SPEED, lang='en-us')
    # coupe les silences de début et de fin
    a = np.abs(x); idx = np.where(a > 0.01)[0]; x = x[max(0, idx[0] - int(0.02*sr)): idx[-1] + int(0.12*sr)]
    sf.write(f'voice/{name}.wav', x, sr, subtype='PCM_16')
    info[name] = round(len(x)/sr, 2)
    try: print(name, info[name], 's', k.tokenizer.phonemize(text, 'en-us'))
    except Exception as e: print(name, info[name], 's')
json.dump(info, open(f'voice/durations.json', 'w'))
