#!/bin/bash
# RetroFold : les deux moteurs repris d'autres projets sont-ils à jour ?
# À lancer avant chaque nouvelle version de l'app (voir CLAUDE.md à la racine du dépôt).
#
#   bash retrofold/tools/check_upstream.sh
#
# - 3DS : le cœur libretro officiel d'Azahar (retrofold/tools/fetch_azaharcore.sh, VERSION) comparé à la
#   dernière étiquette de https://github.com/azahar-emu/azahar.
# - Switch : le moteur sans JIT (retrofold/switch-core/UPSTREAM) comparé aux branches de
#   https://github.com/kestrellab/switch-interp-lab.
# Sortie 0 : tout est à jour. Sortie 1 : une version plus récente existe. Sortie 2 : un projet n'a pas répondu.
set -u
cd "$(dirname "$0")/../.."
ETAT=0

AZ_ICI=$(sed -n 's/^VERSION=//p' retrofold/tools/fetch_azaharcore.sh | head -1)
AZ_TAGS=$(git ls-remote --tags --refs https://github.com/azahar-emu/azahar 2>/dev/null | sed 's|.*refs/tags/||')
if [ -z "$AZ_TAGS" ]; then
  echo "3DS (Azahar) : le projet n'a pas répondu"; ETAT=2
else
  # Une version finale (2128.0) passe après ses préversions (2128.0-alpha2, 2128.0-rc1).
  AZ_DERNIER=$(echo "$AZ_TAGS" | sed '/-/!s/$/-zzz/' | sort -V | tail -1 | sed 's/-zzz$//')
  if [ "$AZ_ICI" = "$AZ_DERNIER" ]; then
    echo "3DS (Azahar) : à jour ($AZ_ICI)"
  else
    echo "3DS (Azahar) : ici $AZ_ICI, dernière version $AZ_DERNIER"
    echo "  -> https://github.com/azahar-emu/azahar/releases/tag/$AZ_DERNIER"
    echo "  -> s'il y a un fichier azahar-libretro-ios-arm64-$AZ_DERNIER.zip : mettre VERSION et SHA256 dans"
    echo "     retrofold/tools/fetch_azaharcore.sh, puis la ligne Azahar de retrofold/NOTICE.md"
    [ $ETAT -eq 0 ] && ETAT=1
  fi
fi

SW_ICI=$(awk '{print $1}' retrofold/switch-core/UPSTREAM | head -1)
SW_DATE=$(awk '{print $2}' retrofold/switch-core/UPSTREAM | head -1)
SW_BRANCHES=$(git ls-remote --heads https://github.com/kestrellab/switch-interp-lab 2>/dev/null)
if [ -z "$SW_BRANCHES" ]; then
  echo "Switch (switch-interp-lab) : le projet n'a pas répondu"; [ $ETAT -eq 0 ] && ETAT=2
else
  # La branche suivie : exp/iphone-share (celle dont vient le moteur actuel).
  SW_SUIVIE=$(echo "$SW_BRANCHES" | awk '$2=="refs/heads/exp/iphone-share"{print $1}')
  if [ "$SW_SUIVIE" = "$SW_ICI" ]; then
    echo "Switch (switch-interp-lab) : à jour (exp/iphone-share, $SW_DATE)"
  else
    echo "Switch (switch-interp-lab) : ici ${SW_ICI:0:8} du $SW_DATE, exp/iphone-share est à ${SW_SUIVIE:0:8}"
    echo "  -> voir les changements : git clone --filter=blob:none https://github.com/kestrellab/switch-interp-lab"
    echo "     puis git log $SW_ICI..origin/exp/iphone-share -- Tools"
    echo "  -> reprendre Tools/patches/melonx et Tools/switch-core, reposer nos patches (0058 et suivants),"
    echo "     puis mettre retrofold/switch-core/UPSTREAM et README.md à jour"
    [ $ETAT -eq 0 ] && ETAT=1
  fi
  echo "  ($(echo "$SW_BRANCHES" | wc -l | tr -d ' ') branches en amont ; une autre peut porter du travail plus récent : git ls-remote --heads)"
fi
exit $ETAT
