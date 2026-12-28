#!/bin/bash
# Publie une nouvelle version : reconstruit l'app et remplit update/. Ensuite : commit + push.
#   npm install && ./publier.sh
set -eu
cd "$(dirname "$0")"
python3 build.py
N=$(( $(cat update/version.txt 2>/dev/null || echo 3) + 1 ))
mkdir -p update
cp "dist/Atelier PDF.html" update/atelier-pdf.html
cp mac/server.py mac/installer.sh mac/launch.sh update/
echo "$N" > update/version.txt
(cd update && shasum -a 256 version.txt atelier-pdf.html server.py installer.sh launch.sh > SHA256SUMS)
echo "Version $N prête."
