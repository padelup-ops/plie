import json, sys, subprocess, wave, os
import numpy as np, soundfile as sf
from kokoro_onnx import Kokoro
K = sys.argv[1]
k = Kokoro(os.path.join(K, "kokoro-v1.0.onnx"), os.path.join(K, "voices-v1.0.bin"))
segs = json.load(open("script.json"))["segs"]
for voice in sys.argv[2:]:
    os.makedirs(voice, exist_ok=True); d = {}
    for s in segs:
        a, sr = k.create(s["dit"], voice=voice, speed=1.05, lang="en-us")
        sf.write(f"{voice}/raw.wav", a, sr)
        subprocess.run(["ffmpeg","-y","-loglevel","error","-i",f"{voice}/raw.wav","-af","silenceremove=start_periods=1:start_threshold=-45dB,areverse,silenceremove=start_periods=1:start_threshold=-45dB,areverse","-ar","44100","-ac","1","-sample_fmt","s16",f"{voice}/{s['id']}.wav"],check=True)
        with wave.open(f"{voice}/{s['id']}.wav") as w: d[s["id"]] = round(w.getnframes()/w.getframerate(),3)
    json.dump(d, open(f"{voice}/durees.json","w"), indent=1); print(voice, d, round(sum(d.values()),2))
    lst = "".join(f"file '{s['id']}.wav'\n" for s in segs); open(f"{voice}/l.txt","w").write(lst)
    subprocess.run(["ffmpeg","-y","-loglevel","error","-f","concat","-i",f"{voice}/l.txt",f"{voice}/tout.wav"],check=True)
