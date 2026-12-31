# Sisyfold

Sisyphe pousse son rocher vers le sommet. **Toi, tu es la colline.**

Un jeu pour l'iPhone Duo : la charnière est le pied de la colline. À plat, Sisyphe monte. Plie le téléphone, le
versant se dresse, et Sisyphe dévale avec son rocher jusqu'au bord de l'écran. Le décor est peint comme un vase grec
à figures noires ; tout est dessiné par le code, rien n'est téléchargé.

- **Défi** : plus Sisyphe tombe de haut, plus tu marques. Par surprise ×2, tout près du sommet ×3. À chaque chute il
  pousse plus vite et tient des pentes plus fortes. S'il atteint le sommet, il est libre et la partie s'arrête.
- **Éternité** : ni score ni fin. Au sommet, le rocher repart tout seul, comme dans le mythe.

Sur un iPhone sans charnière, le jeu reste jouable : on glisse le doigt vers le haut et la colline se lève à l'image.
L'App Store ne permet pas de réserver une app au seul iPhone Duo.

## Le code

| Dossier | Contenu |
| --- | --- |
| `Sisyfold/Core` | Le cœur, sans interface (Foundation seulement) : `World` (physique, chutes, points), `Figure` (les attitudes de Sisyphe), `Draw` (formes et encres), `Art` (le décor et la scène). |
| `Sisyfold` | L'app SwiftUI : `Stage` (chef d'orchestre), `Views` (toile et écrans), `Duo` (charnière), `Feel` (sons, vibrations). |
| `Tests` | Les essais du cœur : `swiftc -O -o essais Sisyfold/Core/*.swift Tests/main.swift && ./essais`. |
| `tools` | `apercu` (images SVG de la scène, sans iPhone), `sons.py` (fabrique les sons), `icon.py` (l'icône), et les outils de la fiche App Store. |
| `store` | La fiche App Store : textes, captures, réglages de sortie. |

Les affiches de la fiche (`store/<langue>/*.png` pour l'iPhone, `store/<langue>/duo/*.png` pour l'iPhone Duo) sont
fabriquées par `tools/affiches.py` à partir des captures du flux : une phrase, et la vraie capture du jeu, à plat ou
posée sur un iPhone Duo plié.

    git fetch origin ci-sisyfold-shots && git worktree add /tmp/shots FETCH_HEAD
    python3 sisyfold/tools/affiches.py /tmp/shots

Le projet Xcode est généré par XcodeGen : `xcodegen generate` dans ce dossier.

## Les flux

- **Sisyfold - captures** (`claude/**`) : essais du cœur, compilation, captures sur les simulateurs, et une vraie
  partie pendant qu'on plie le simulateur de l'iPhone Duo. Résultats : branche `ci-sisyfold-shots`.
- **Sisyfold - TestFlight** : archive, signe et envoie le build quand la fiche existe sur App Store Connect.
- **Sisyfold - fiche** : complète la fiche App Store ; n'envoie à Apple que si `store/release.json` dit `"submit": true`.
