#!/bin/bash
# Installe, pour Atelier PDF seulement, les outils de l'onglet « Vidéo » :
# yt-dlp, Deno, ffmpeg et Python, dans ~/Library/Application Support/Atelier PDF.
# Aucun mot de passe administrateur ; chaque fichier est vérifié (SHA-256) avant usage.
set -eu -o pipefail
SUPPORT="$HOME/Library/Application Support/Atelier PDF"
mkdir -p "$SUPPORT"
TMP="$(mktemp -d "$SUPPORT/installation.XXXXXX")"
trap 'rm -rf "${TMP:?}"' EXIT

note() { osascript -e "display notification \"$1\" with title \"Atelier PDF\"" >/dev/null 2>&1 || true; }
get()  { curl -fsSL --retry 3 --proto '=https' -o "$2" "$1"; }
check() {   # check FICHIER EMPREINTE
  [ -n "$2" ] && [ "$(shasum -a 256 "$1" | cut -d' ' -f1)" = "$2" ] || { echo "Fichier corrompu : $(basename "$1")" >&2; exit 1; }
}

if [ "$(uname -m)" = "arm64" ]; then
  DENO=aarch64; FF=arm64; FF_SUM=8923876afa8db5585022d7860ec7e589af192f441c56793971276d450ed3bbfa
  PY=aarch64;  PY_SUM=d48c41b0e03bb060c3a87e18b00e4b1947671fb0286fa6c9066e1637f40c82c8
else
  DENO=x86_64; FF=x64;   FF_SUM=929b375c1182d956c51f7ac25e0b2b0411fb01f6f407aa15c9758efeb4242106
  PY=x86_64;   PY_SUM=f42a1c210e73a27dcbecb5bafc0ef6733b5d9f2606c73fc714ecef3e3428cfc0
fi
mkdir -p "$TMP/bin"

note "Installation 1/4 : yt-dlp…"
U=https://github.com/yt-dlp/yt-dlp/releases/latest/download
get "$U/yt-dlp_macos" "$TMP/bin/yt-dlp"; get "$U/SHA2-256SUMS" "$TMP/sums"
check "$TMP/bin/yt-dlp" "$(awk '$2=="yt-dlp_macos"{print $1}' "$TMP/sums")"

note "Installation 2/4 : Deno…"
U=https://github.com/denoland/deno/releases/latest/download/deno-$DENO-apple-darwin.zip
get "$U" "$TMP/deno.zip"; get "$U.sha256sum" "$TMP/deno.sum"
check "$TMP/deno.zip" "$(grep -oE '[0-9a-fA-F]{64}' "$TMP/deno.sum" | head -n 1 | tr A-F a-f)"
unzip -q "$TMP/deno.zip" deno -d "$TMP/bin"

note "Installation 3/4 : ffmpeg…"
get "https://github.com/eugeneware/ffmpeg-static/releases/download/b6.1.1/ffmpeg-darwin-$FF.gz" "$TMP/ffmpeg.gz"
check "$TMP/ffmpeg.gz" "$FF_SUM"
gunzip -c "$TMP/ffmpeg.gz" > "$TMP/bin/ffmpeg"

note "Installation 4/4 : Python…"
get "https://github.com/astral-sh/python-build-standalone/releases/download/20261215/cpython-3.13.18%2B20261215-$PY-apple-darwin-install_only_stripped.tar.gz" "$TMP/python.tar.gz"
check "$TMP/python.tar.gz" "$PY_SUM"
tar -xzf "$TMP/python.tar.gz" -C "$TMP"

chmod 755 "$TMP/bin/"*
"$TMP/bin/yt-dlp" --version >/dev/null
# tout est bon : on met en place
rm -rf "${SUPPORT:?}/bin" "${SUPPORT:?}/python"
mv "$TMP/bin" "$SUPPORT/bin"
mv "$TMP/python" "$SUPPORT/python"
touch "$SUPPORT/installe"
