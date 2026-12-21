#!/bin/bash
# Ajoute au paquet GBCore le décodeur Zstandard (Meta, licence BSD) : il sert à rouvrir les jeux Switch compressés
# (.nsz), voir GBCore/Sources/GBCore/nsz.c. Version fixée (1.5.7). Le décodeur est assemblé en un seul fichier par
# le script du projet lui-même (build/single_file_libs), sans la compression ni les anciens formats.
set -euo pipefail
REV=f8745da6ff1ad1e7bab384bd1f9d742439278e99
HERE=$(cd "$(dirname "$0")/.." && pwd)
DEST="$HERE/GBCore/Sources/GBCore/zstd"
TMP=$(mktemp -d)
git init -q "$TMP/zstd"
git -C "$TMP/zstd" fetch -q --depth 1 https://github.com/facebook/zstd.git "$REV"
git -C "$TMP/zstd" checkout -q FETCH_HEAD
(cd "$TMP/zstd/build/single_file_libs" && python3 combine.py -r ../../lib -x legacy/zstd_legacy.h -o zstddeclib.c zstddeclib-in.c > /dev/null)
rm -rf "$DEST"
mkdir -p "$DEST"
cp "$TMP/zstd/build/single_file_libs/zstddeclib.c" "$TMP/zstd/lib/zstd.h" "$TMP/zstd/lib/zstd_errors.h" "$DEST/"
echo "zstd $(wc -l < "$DEST/zstddeclib.c") lignes"
