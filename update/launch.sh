#!/bin/bash
# Ouvre Atelier PDF dans sa propre fenêtre et démarre le petit serveur local de l'onglet « Vidéo ».
# Au premier lancement, propose d'installer les outils nécessaires. Tout reste sur ce Mac.
RES="$1"   # dossier de la version à utiliser (choisi par le démarreur)
SUPPORT="$HOME/Library/Application Support/Atelier PDF"
export PATH="$SUPPORT/bin:/usr/bin:/bin:/usr/sbin:/sbin"
PORT=47821
URL="file://$RES/atelier-pdf.html"
mkdir -p "$SUPPORT"

running() { curl -fs -m 1 "http://127.0.0.1:$PORT/api/ping" 2>/dev/null | grep -q atelier-pdf; }
dialog()  { osascript -e "display dialog \"$1\" with title \"Atelier PDF\" buttons {$2} default button $3" 2>/dev/null; }

if [ ! -f "$SUPPORT/installe" ]; then
  ANSWER="$(dialog "Activer le téléchargement de vidéos ?

L'app va télécharger environ 150 Mo d'outils (yt-dlp, Deno, ffmpeg, Python), une seule fois. Cela prend quelques minutes ; la fenêtre s'ouvrira ensuite." '"Plus tard", "Installer"' 2)"
  case "$ANSWER" in
    *Installer*)
      # un verrou de plus de 30 minutes vient d'une installation interrompue
      find "$SUPPORT/verrou" -maxdepth 0 -mmin +30 -exec rmdir {} \; 2>/dev/null
      # une seule installation à la fois
      if mkdir "$SUPPORT/verrou" 2>/dev/null; then
        if ! ERR="$(/bin/bash "$RES/installer.sh" 2>&1)"; then
          ERR="$(printf '%s' "$ERR" | tail -n 3 | tr -d '"\\')"
          dialog "L'installation a échoué. Vérifie ta connexion internet, puis relance l'app.

$ERR" '"OK"' 1 >/dev/null
        fi
        rmdir "$SUPPORT/verrou"
      else
        dialog "Une installation est déjà en cours. Patiente quelques minutes puis rouvre l'app." '"OK"' 1 >/dev/null
        exit 0
      fi ;;
  esac
fi

if [ -f "$SUPPORT/installe" ]; then
  # YouTube change souvent : mise à jour de yt-dlp en arrière-plan tous les 7 jours
  if [ -z "$(find "$SUPPORT/maj" -mtime -7 2>/dev/null)" ]; then
    touch "$SUPPORT/maj"
    nohup "$SUPPORT/bin/yt-dlp" -U >/dev/null 2>&1 &
  fi
  # après une mise à jour, l'ancien programme local est remplacé
  if running && ! curl -fs -m 1 "http://127.0.0.1:$PORT/api/ping" | grep -q "\"version\": \"$(cat "$RES/version.txt")\""; then
    pkill -f "Atelier PDF.*server\.py"; sleep 0.5
  fi
  if ! running; then
    "$SUPPORT/python/bin/python3" -I -B "$RES/server.py" --detach
    for _ in $(seq 1 50); do running && break; sleep 0.2; done
  fi
  running && URL="http://127.0.0.1:$PORT/"
fi

for B in "Google Chrome" "Microsoft Edge" "Brave Browser" "Chromium"; do
  if open -Ra "$B" 2>/dev/null; then
    exec open -na "$B" --args --app="$URL" --window-size=1200,900
  fi
done
exec open "$URL"
