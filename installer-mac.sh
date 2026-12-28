#!/bin/bash
# Installe (ou remplace) « Atelier PDF.app » dans Applications à partir de ce dépôt.
set -eu
BASE=https://raw.githubusercontent.com/tristanparent95-boop/atelier-pdf/main
DEST="${ATELIER_DEST:-/Applications}"
TMP="$(mktemp -d)"
trap 'rm -rf "${TMP:?}"' EXIT
C="$TMP/Atelier PDF.app/Contents"
mkdir -p "$C/MacOS" "$C/Resources"
get() { curl -fsSL --retry 3 --proto '=https' -o "$2" "$BASE/$1"; }

echo "Téléchargement…"
for f in SHA256SUMS version.txt atelier-pdf.html server.py installer.sh launch.sh; do get "update/$f" "$C/Resources/$f"; done
(cd "$C/Resources" && shasum -a 256 -c SHA256SUMS >/dev/null) || { echo "Fichiers corrompus : réessaie dans 5 minutes."; exit 1; }
get mac/Info.plist "$C/Info.plist"
get mac/AppIcon.icns "$C/Resources/AppIcon.icns"
get mac/atelier-pdf "$C/MacOS/atelier-pdf"
chmod 755 "$C/MacOS/atelier-pdf"

rm -rf "${DEST:?}/Atelier PDF.app"
mv "$TMP/Atelier PDF.app" "$DEST/"
echo "INSTALLÉ : version $(cat "$DEST/Atelier PDF.app/Contents/Resources/version.txt")"
