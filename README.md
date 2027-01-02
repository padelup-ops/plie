# Le moteur Switch sans JIT de RetroFold

RetroFold fait tourner la Switch sans JIT, avec le moteur de **Texel** (logiciel libre, GNU GPL v3) : MeloNX
(fork de Ryujinx) à une version fixée, compilé d'avance (.NET NativeAOT), avec un interpréteur AArch64 en C à la
place du JIT. Rien n'est généré pendant la partie : c'est ce qui permet de distribuer l'app sur l'App Store.

Ce dossier reprend tel quel les outils de compilation et les correctifs de Texel (`Tools/`), pris dans la copie
publique https://github.com/kestrellab/switch-interp-lab (commit dans `UPSTREAM`). Modifications de RetroFold : le nom et
l'identifiant du framework produit (`RFSwitchCore`, `com.padelup.retrofold.core.switch`), les correctifs
`0058` à `0064` de `Tools/patches/melonx/` (synchronisation verticale et fréquence d'images du jeu, deux à quatre
joueurs, mouvement, version du firmware et des mises à jour, compteur des jeux 32 bits), la lecture du compteur
système des jeux 32 bits et le rapport d'arrêt détaillé dans `Tools/switch-core/`, et l'échantillonneur de
`host_sampler.c`, compilé seulement avec `-DRF_HOST_SAMPLER` (jamais dans l'app publiée).

Version reprise le 2 janvier 2027 : branche `exp/iphone-share` de la copie publique (commit dans `UPSTREAM`), soit
les correctifs `0001` à `0057` et l'interpréteur du 9 décembre 2026 (paires et enregistrements de 16 octets,
adresses de chargement devinées, cache de blocs de 64 Mio).

RetroFold est basé sur Texel pour ce moteur ; il n'est ni fait, ni approuvé, ni soutenu par les auteurs de Texel
(IntraPixel), et n'utilise ni le nom ni le logo de Texel.

Licences : le code de ce dossier, GNU GPL v3 (`LICENSE`) ; MeloNX (GPL v3) et Ryujinx (MIT) ; Unicorn (GPL v2) ;
FFmpeg (LGPL v3) ; MoltenVK (Apache 2.0) ; .NET (MIT). Les licences de chacun sont copiées dans les frameworks.

Aucune clé, aucun firmware, aucun jeu : chaque joueur importe les siens, tirés de sa propre console.

Compilation : le flux GitHub « RetroFold - moteur Switch sans JIT » (`.github/workflows/retrofold-switch-core.yml`),
sur un Mac, publie `RFSwitchCore.xcframework`, les trois frameworks FFmpeg et `MoltenVK.xcframework` dans la
branche `ci-retrofold-switchcore`.
