# Le film de présentation (35 s, vertical, 1080 × 1920)

D'abord le problème (un prix trop beau, essence ou diesel, le compteur, l'acompte), puis Tacot. Les mots bougent sur un rythme de 120 à la minute : un temps = 0,5 s. Le décor et la voiture sont ceux de l'appli (`Tacot/Road.swift`), les écrans sont de vraies captures, l'annonce est inventée. La musique et les bruitages sont fabriqués par `son.py` : aucun son emprunté.

- `film.html` : les scènes (`window.FIN` : la phrase de fin, à changer quand l'appli est en vente) ;
- `decor.swift` : dessine le décor, une image SVG par image du film ;
- `rendu.cjs` : photographie le film, 60 images par seconde ;
- `son.py` : la musique.

Fabriquer, sur Linux ou Mac : `tools/film.sh <dossier de travail>` (il faut swiftc, Node avec Playwright, Python avec numpy, ffmpeg).
