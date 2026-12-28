# Petit serveur local d'Atelier PDF : sert l'application et pilote yt-dlp pour l'onglet « Vidéo ».
# Il n'écoute que sur ce Mac (127.0.0.1) et s'arrête tout seul après 10 minutes d'inactivité.
import json, os, re, secrets, shutil, subprocess, sys, threading, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlparse, parse_qs

PORT = int(os.environ.get("ATELIER_PORT", "47821"))
HERE = os.path.dirname(os.path.abspath(__file__))
DEST = os.path.join(os.path.expanduser("~"), "Downloads")
TOKEN = secrets.token_urlsafe(24)
try:
    with open(os.path.join(HERE, "version.txt")) as _f:
        VERSION = _f.read().strip()
except OSError:
    VERSION = "0"
JOBS, last_seen = {}, time.time()

def youtube_url(u):
    p = urlparse(u)
    host = (p.hostname or "").lower()
    return p.scheme in ("http", "https") and (host == "youtu.be" or host == "youtube.com" or host.endswith(".youtube.com"))

def command(url, quality, playlist):
    cmd = [shutil.which("yt-dlp") or "yt-dlp", "--ignore-config", "--newline", "--progress", "--no-simulate",
           "--progress-template", "download:PROG|%(progress._percent_str)s|%(progress._speed_str)s|%(progress._eta_str)s",
           "--print", "after_move:FILE|%(filepath)s", "-P", DEST,
           # un nom différent par format : le MP3 ne doit jamais écraser ni supprimer la vidéo
           "-o", "%(title).150B [%(id)s] " + {"mp3": "audio", "max": "max"}.get(quality, quality + "p") + ".%(ext)s",
           "--yes-playlist" if playlist else "--no-playlist"]
    if quality == "mp3":
        cmd += ["-f", "ba/b", "-x", "--audio-format", "mp3", "--audio-quality", "0"]
    else:
        limit = "" if quality == "max" else "[height<=?%d]" % int(quality)
        # H.264 + AAC en priorité : lisible par QuickTime et l'iPhone
        cmd += ["-f", "bv*{0}+ba/b{0}".format(limit), "--merge-output-format", "mp4"]
        cmd += ["-S", "res,fps" if quality == "max" else "vcodec:h264,res,acodec:aac"]
    return cmd + ["--", url]

def run(job, url, quality, playlist):
    errors = []
    try:
        p = subprocess.Popen(command(url, quality, playlist), stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                             text=True, errors="replace")
        for line in p.stdout:
            line = line.strip()
            if line.startswith("PROG|"):
                _, pct, speed, eta = (line.split("|") + ["", "", ""])[:4]
                job["progress"] = "%s · %s · reste %s" % (pct.strip(), speed.strip(), eta.strip())
            elif line.startswith("FILE|"):
                job["files"].append(line[5:])
            elif line.startswith("ERROR"):
                errors.append(line)
            elif line.startswith(("[Merger]", "[ExtractAudio]")):
                job["progress"] = "Assemblage du fichier…"
        code = p.wait()
        job["error"] = "" if code == 0 else (errors[-1] if errors else "yt-dlp a échoué (code %d)" % code)
    except Exception as e:
        job["error"] = str(e)
    job["done"] = True

class Handler(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def send(self, code, body, kind="application/json"):
        if not isinstance(body, bytes):
            body = json.dumps(body).encode()
        self.send_response(code)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Frame-Options", "DENY")
        self.end_headers()
        self.wfile.write(body)

    def local(self):
        # refuse toute requête adressée à un autre nom que ce Mac (protection « DNS rebinding »)
        return self.headers.get("Host") in ("127.0.0.1:%d" % PORT, "localhost:%d" % PORT)

    def do_GET(self):
        global last_seen
        u = urlparse(self.path)
        if not self.local():
            return self.send(403, {})
        if u.path == "/":
            with open(os.path.join(HERE, "atelier-pdf.html"), "rb") as f:
                page = f.read()
            page = page.replace(b"<head>", b'<head><script>window.VIDEO_TOKEN="%s"</script>' % TOKEN.encode(), 1)
            last_seen = time.time()
            return self.send(200, page, "text/html; charset=utf-8")
        if u.path == "/api/ping":
            return self.send(200, {"app": "atelier-pdf", "version": VERSION})
        if self.headers.get("X-Token") != TOKEN:
            return self.send(403, {"error": "Accès refusé : recharge la page."})
        last_seen = time.time()
        if u.path == "/api/status":
            job = JOBS.get(parse_qs(u.query).get("id", [""])[0])
            return self.send(200, job) if job else self.send(404, {"error": "Téléchargement inconnu."})
        if u.path == "/api/alive":
            return self.send(200, {})
        self.send(404, {})

    def do_POST(self):
        global last_seen
        if not self.local() or self.headers.get("X-Token") != TOKEN:
            return self.send(403, {"error": "Accès refusé : recharge la page."})
        last_seen = time.time()
        try:
            data = json.loads(self.rfile.read(min(int(self.headers.get("Content-Length", 0)), 10000)))
            if self.path == "/api/reveal":
                files = JOBS[data["id"]]["files"]
                if files and sys.platform == "darwin":
                    subprocess.run(["open", "-R", files[-1]])
                return self.send(200, {})
            if self.path != "/api/download":
                return self.send(404, {})
            url, quality = str(data["url"]).strip(), str(data["quality"])
            if not youtube_url(url):
                return self.send(400, {"error": "Ce n'est pas un lien YouTube : " + url[:100]})
            if quality not in ("720", "1080", "max", "mp3"):
                raise ValueError(quality)
            jid = secrets.token_hex(8)
            JOBS[jid] = job = {"id": jid, "progress": "Démarrage…", "files": [], "done": False, "error": ""}
            threading.Thread(target=run, args=(job, url, quality, bool(data.get("playlist"))), daemon=True).start()
            self.send(200, {"id": jid})
        except (KeyError, ValueError, TypeError):
            self.send(400, {"error": "Demande incorrecte."})

def watchdog(server):
    global last_seen
    while True:
        before = time.time()
        time.sleep(30)
        if time.time() - before > 90:      # le Mac était en veille : on repart de zéro
            last_seen = time.time()
        if time.time() - last_seen > 600 and all(j["done"] for j in JOBS.values()):
            server.shutdown()
            return

def detach():
    # relance le serveur dans sa propre session, pour que macOS ne le ferme pas avec le lanceur de l'app
    log = os.path.join(os.path.expanduser("~"), "Library", "Application Support", "Atelier PDF")
    os.makedirs(log, exist_ok=True)
    with open(os.path.join(log, "serveur.log"), "w") as out:
        subprocess.Popen([sys.executable, "-I", "-B", os.path.abspath(__file__)], start_new_session=True,
                         stdin=subprocess.DEVNULL, stdout=out, stderr=out)

def main():
    server = ThreadingHTTPServer(("127.0.0.1", PORT), Handler)
    threading.Thread(target=watchdog, args=(server,), daemon=True).start()
    server.serve_forever()

if __name__ == "__main__":
    detach() if "--detach" in sys.argv else main()
