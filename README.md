# Atelier PDF

Outils PDF (conversion, découpage, fusion…) qui tournent en local dans le navigateur, et app Mac
avec un onglet de téléchargement vidéo (yt-dlp).

- `app.html` : l'application (interface et logique). `build.py` y intègre les bibliothèques.
- `mac/` : démarreur, lanceur, serveur local et installateur de l'app Mac.
- `update/` : la version publiée, que l'app Mac récupère à l'ouverture. Généré par `publier.sh`.

## Publier une version

    npm install
    ./publier.sh
    git add -A && git commit && git push
