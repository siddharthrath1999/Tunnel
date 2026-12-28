#!/usr/bin/env python3
"""A pretend web server with films on it, for checking Tunnel's web links: serves a folder,
read-only, to this Mac alone (127.0.0.1).

    scripts/pretend-web.py <folder> <port>

  /film/<name>    the file, any stretch of it          /short/<number>  leads to the first, second… file
  /locked/<name>  the same, for anna with "lantern"    /get?id=<number> the same, named only in its headers
  /whole/<name>   the file, only from the beginning    /page.html, /page.mkv, /live.m3u8, /hidden.mkv, /empty.mkv

/do/<word> tells it to be a bad one: "stall" (no answers), "go", "fail" (every answer is an error),
"cut" (each answer breaks off after 300 KB), "speed-500" (KB a second, 0: as fast as it goes),
"change" (the files are others now), "expire" (links that /short led to have run out), "count" (says
how many bytes it has sent, and how often it was asked)."""
import base64, http.server, os, re, sys, threading, time, urllib.parse

root, port = os.path.realpath(sys.argv[1]), int(sys.argv[2])
files = sorted(f for f in os.listdir(root) if not f.startswith("."))
state = {"stall": False, "fail": False, "cut": False, "change": False, "speed": 0, "sent": 0, "asked": 0, "key": 1, "free_at": 0.0}
lock = threading.Lock()


class Handler(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *_): pass

    def answer(self, code, body=b"", **headers):
        self.send_response(code)
        for name, value in headers.items(): self.send_header(name.replace("_", "-"), value)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        try: self.serve()
        except (BrokenPipeError, ConnectionResetError): self.close_connection = True

    def serve(self):
        place = urllib.parse.urlsplit(self.path)
        parts = [urllib.parse.unquote(p) for p in place.path.strip("/").split("/")]
        if parts[0] == "do": return self.obey(parts[1])
        with lock: state["asked"] += 1
        self.wait()
        if state["fail"]: return self.answer(503, b"busy", Content_Type="text/plain")
        page = b"<!DOCTYPE html><html><body>Watch now</body></html>"
        if parts[0] == "page.html": return self.answer(200, page, Content_Type="text/html; charset=utf-8")
        if parts[0] == "page.mkv": return self.answer(200, page, Content_Type="application/octet-stream")
        if parts[0] == "live.m3u8": return self.answer(200, b"#EXTM3U\n#EXT-X-VERSION:3\n", Content_Type="application/vnd.apple.mpegurl")
        if parts[0] == "hidden.mkv": return self.answer(403, b"no")
        if parts[0] == "empty.mkv": return self.answer(416, b"", Content_Range="bytes */0")
        if parts[0] == "short":
            name = urllib.parse.quote(files[int(parts[1]) - 1])
            return self.answer(302, b"", Location=f"/film/{name}?key={state['key']}")
        if parts[0] == "get":
            name = files[int(urllib.parse.parse_qs(place.query)["id"][0]) - 1]
            return self.film(name, Content_Disposition=f'attachment; filename="{urllib.parse.quote(name)}"')  # (as some really do)
        if parts[0] == "locked":
            wanted = "Basic " + base64.b64encode(b"anna:lantern").decode()
            if self.headers.get("Authorization") != wanted: return self.answer(401, b"who?", WWW_Authenticate='Basic realm="Films"')
        if parts[0] in ("film", "locked", "whole") and len(parts) == 2 and parts[1] in files:
            key = urllib.parse.parse_qs(place.query).get("key")
            if key and int(key[0]) != state["key"]: return self.answer(403, b"run out")
            return self.film(parts[1], whole=parts[0] == "whole")
        self.answer(404, b"nothing here")

    def film(self, name, whole=False, **headers):
        size = os.path.getsize(os.path.join(root, name)) + (1000 if state["change"] else 0)
        asked = None if whole else re.fullmatch(r"bytes=(\d+)-(\d*)", self.headers.get("Range") or "")
        start, end = (int(asked[1]), min(int(asked[2] or size - 1), size - 1)) if asked else (0, size - 1)
        self.send_response(206 if asked else 200)
        if asked: self.send_header("Content-Range", f"bytes {start}-{end}/{size}")
        self.send_header("Content-Length", str(end - start + 1))
        self.send_header("Content-Type", "video/mp4" if name.endswith(".mp4") else "video/x-matroska")
        for key, value in headers.items(): self.send_header(key.replace("_", "-"), value)
        self.end_headers()
        with open(os.path.join(root, name), "rb") as f:
            f.seek(start)
            left, sent = end - start + 1, 0
            while left > 0:
                self.wait()
                if state["fail"] or (state["cut"] and sent >= 300_000):
                    self.close_connection = True
                    return
                piece = f.read(min(left, 32768)) or bytes(min(left, 32768))
                self.pace(len(piece))
                self.wfile.write(piece)
                left, sent = left - len(piece), sent + len(piece)
                with lock: state["sent"] += len(piece)

    def wait(self):
        while state["stall"]: time.sleep(0.02)

    def pace(self, count):
        if not state["speed"]: return
        with lock:
            state["free_at"] = max(state["free_at"], time.time()) + count / (state["speed"] * 1000)
            until = state["free_at"]
        time.sleep(max(0, until - time.time()))

    def obey(self, word):
        said = b"%d %d" % (state["sent"], state["asked"])
        if word in ("stall", "fail", "cut", "change"): state[word] = True
        elif word == "go": state.update(stall=False, fail=False, cut=False, change=False, speed=0)
        elif word == "expire": state["key"] += 1
        elif word.startswith("speed-"): state["speed"] = int(word[6:])
        self.answer(200, said, Content_Type="text/plain")


class Server(http.server.ThreadingHTTPServer):
    daemon_threads = True
    allow_reuse_address = True
    def handle_error(self, *_): pass


Server(("127.0.0.1", port), Handler).serve_forever()
