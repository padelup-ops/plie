# Modèles de main (MediaPipe vers Core ML)

Les deux modèles du « Hand Landmarker » de MediaPipe (Apache 2.0) sont convertis en Core ML pour tourner dans
l'app sans la bibliothèque MediaPipe, dont les binaires iOS savent envoyer des statistiques d'usage à Google
(`play.googleapis.com/log`) : l'app promet que rien ne quitte l'appareil.

Refaire la conversion (Linux ou macOS, Python 3.11) :

    python -m venv venv && . venv/bin/activate
    pip install numpy pillow tflite ai-edge-litert coremltools==9.0 torch==2.7.0
    mkdir dl models out
    curl -L -o dl/hand_landmarker.task https://storage.googleapis.com/mediapipe-models/hand_landmarker/hand_landmarker/float16/latest/hand_landmarker.task
    unzip -o dl/hand_landmarker.task -d models
    python check.py                  # la copie PyTorch rend-elle la même chose que TFLite ?
    python convert.py out mlprogram  # écrit out/HandPalm.mlpackage et out/HandPoints.mlpackage

- `tfl2torch.py` : relit un fichier TFLite et rejoue ses opérations dans PyTorch.
- `check.py` : compare cette copie au moteur TFLite sur des entrées au hasard. Écart relatif maximal relevé le
  19 décembre 2026 : 1,7e-6 (paume) et 3,0e-5 (points).
- `convert.py` : conversion en Core ML (poids en 16 bits, sorties en 32 bits).
- `refpipe.py` : le suivi complet rejoué en numpy avec le moteur TFLite (ancres, décodage, fusion des doublons,
  carré tourné, points, carré de l'image suivante). C'est l'étalon du code Swift (`Holofold/HandLandmarks.swift`).
  Il lui faut `testdata/thumb_up.jpg`, `testdata/pointing_up.jpg` et leurs `*_landmarks.pbtxt`, tirés de
  `mediapipe/tasks/testdata/vision` (les deux images sont aussi dans `HolofoldTests/Fixtures`).
- `refdump.py` : écrit `ref.json`, les valeurs de référence reprises dans `HolofoldTests/HandLandmarkTests.swift`.

Écart voulu avec MediaPipe Tasks 1.5 : à la première image, MediaPipe Tasks calcule le sens de la main avec un
angle cible de « 90 » lu en radians. Ici c'est 90°, comme dans le suivi des images suivantes. Écart mesuré avec les
points attendus de MediaPipe sur les deux images de test (en part de la taille de l'image) : 0,027 et 0,007 au plus
à la première image, contre 0,005 et 0,003 en reproduisant la bizarrerie.
