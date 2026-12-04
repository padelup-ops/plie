# Deskbread : voix de la pub, une phrase par fichier : anglais dans voice/, japonais dans voice-ja/. Modèle Kokoro v1.0 (Apache-2.0) via kokoro-onnx :
#   pip install kokoro-onnx soundfile ; télécharger kokoro-v1.0.onnx et voices-v1.0.bin (github.com/thewh1teagle/kokoro-onnx, releases)
#   KOKORO_DIR=dossier_des_modèles python3 voice.py [en|ja] [voix] [vitesse]      (japonais : pip install "misaki[ja]")
import sys, os, json, numpy as np, soundfile as sf
from kokoro_onnx import Kokoro
MODELS = os.environ.get('KOKORO_DIR', '.')
k = Kokoro(f'{MODELS}/kokoro-v1.0.onnx', f'{MODELS}/voices-v1.0.bin')
LANG = sys.argv[1] if len(sys.argv) > 1 else 'en'
VOICE = sys.argv[2] if len(sys.argv) > 2 else {'en': 'af_heart', 'ja': 'jf_alpha'}[LANG]
SPEED = float(sys.argv[3]) if len(sys.argv) > 3 else {'en': 1.0, 'ja': 1.1}[LANG]
OUT = 'voice' if LANG == 'en' else f'voice-{LANG}'
SCRIPTS = {
  'en': [
    ('l1', 'Does your iPhone Duo wobble on the desk?'),
    ('l2', 'Blame the camera bump. Lying flat, one corner hangs in the air.'),
    ('l3', 'Meet Deskbread. A small rubber foot that sticks on below the cameras.'),
    ('l4', 'Now you tap, and it stays put.'),
    ('l5', 'Pick your color.'),
    ('l6', 'Pre-orders are open, at deskbread dot com.'),
  ],
  # Japonais : mêmes phrases que les titres de la vidéo. Les noms de marque sont écrits en katakana pour la prononciation.
  'ja': [
    ('l1', 'アイフォン デュオ、ガタつきませんか？'),
    ('l2', '原因は、カメラの出っ張り。片方の角が浮くんです。'),
    ('l3', 'これが、デスクブレッド。カメラの下に貼る、小さなゴム足です。'),
    ('l4', 'タップしても、もう動きません。'),
    ('l5', 'どの色にしますか？'),
    ('l6', 'ご予約は、デスクブレッド ドットコムで受付中です。'),
  ],
}
LINES = SCRIPTS[LANG]
if LANG == 'ja':
    from misaki import ja          # pip install "misaki[ja]" : lecture des kanji puis phonèmes
    G2P = ja.JAG2P()
os.makedirs(OUT, exist_ok=True)
info = {}
for name, text in LINES:
    if LANG == 'ja': ph = G2P(text); x, sr = k.create(ph, voice=VOICE, speed=SPEED, is_phonemes=True)
    else: ph = k.tokenizer.phonemize(text, 'en-us'); x, sr = k.create(text, voice=VOICE, speed=SPEED, lang='en-us')
    # coupe les silences de début et de fin
    a = np.abs(x); idx = np.where(a > 0.01)[0]; x = x[max(0, idx[0] - int(0.02*sr)): idx[-1] + int(0.12*sr)]
    sf.write(f'{OUT}/{name}.wav', x, sr, subtype='PCM_16')
    info[name] = round(len(x)/sr, 2)
    print(name, info[name], 's', ph)
json.dump(info, open(f'{OUT}/durations.json', 'w'))
