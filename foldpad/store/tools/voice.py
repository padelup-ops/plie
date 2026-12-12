#!/usr/bin/env python3
"""Foldpad : la voix de la vidéo des réseaux (promo.cjs).

    python store/tools/voice.py [langue] [dossier de sortie]

Les phrases sont dans promo-voice.json, une par plan. Chacune devient un fichier store/video/voice/<langue>/<nom>.wav
(24 kHz, mono), que promo.cjs pose à son instant dans la vidéo. La voix est celle de Kokoro-82M, un modèle libre
(Apache 2.0) qui tourne sur l'ordinateur, sans carte graphique : rien n'est envoyé à un service.

Il faut Python 3.12 au plus (pas 3.13) et :
    pip install --index-url https://download.pytorch.org/whl/cpu torch
    pip install kokoro soundfile
    pip install https://huggingface.co/spacy/en_core_web_sm/resolve/main/en_core_web_sm-any-py3-none-any.whl
Le modèle (330 Mo) est téléchargé de Hugging Face au premier lancement.

Dans une phrase, [Foldpad](/fˈOldpˌæd/) dit comment prononcer un mot que le modèle ne connaît pas.
Chaque fichier commence 20 ms avant le premier son et finit 150 ms après le dernier : promo.cjs n'a pas à deviner
où la phrase commence.
"""
import json, os, sys
import numpy as np
import soundfile as sf
from kokoro import KPipeline

HERE = os.path.dirname(os.path.abspath(__file__))
LANG = sys.argv[1] if len(sys.argv) > 1 else 'en'
OUT = sys.argv[2] if len(sys.argv) > 2 else os.path.join(HERE, '..', 'video', 'voice', LANG)
SPEC = json.load(open(os.path.join(HERE, 'promo-voice.json'), encoding='utf8'))[LANG]
RATE = 24000
# Le code de langue de Kokoro : a (anglais américain), b (britannique), f (français)…
pipe = KPipeline(lang_code={'en': 'a', 'fr': 'f'}[LANG], repo_id='hexgrad/Kokoro-82M')
os.makedirs(OUT, exist_ok=True)
for name, text in SPEC['lines'].items():
    audio = np.concatenate([r.audio.numpy() for r in pipe(text, voice=SPEC['voice'], speed=SPEC.get('speed', 1.0), split_pattern=None)])
    loud = np.where(np.abs(audio) > 0.01)[0]
    audio = audio[max(0, loud[0] - int(0.02 * RATE)):min(len(audio), loud[-1] + int(0.15 * RATE))].copy()
    # Un fondu de 10 ms à chaque bout : pas de clic au montage.
    ramp = int(0.01 * RATE)
    audio[:ramp] *= np.linspace(0, 1, ramp); audio[-ramp:] *= np.linspace(1, 0, ramp)
    sf.write(os.path.join(OUT, name + '.wav'), audio, RATE, subtype='PCM_16')
    print(f'{name:8s} {len(audio) / RATE:.2f} s  {text}')
