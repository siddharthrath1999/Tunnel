#!/usr/bin/env python3
"""A pretend FTP server, on this Mac alone (127.0.0.1), for scripts/check-servers.sh (decision D98). It only reads out
what's in one folder, and writes down every order it gets, so the check can see that a password never went out in the
open before the viewer agreed, and that Tunnel never asks for anything but reading.

  pretend-ftp.py <folder> <port> <log> [--cert file --key file] [--implicit] [--list] [--windows] [--most n]
                 [--user name --word-file file] [--slow seconds] [--shut-passive] [--no-sizes] [--same] [--idle seconds] [--no-rest]

--cert: offers protected connections (and takes no password without); --implicit: protected from the first word on;
--list: knows only the old way of listing folders, as vsftpd; --windows: lists them as Windows does; --most: how many
connections it lets in at once; --same: the second connection has to go on with the first one's protection, as strict
servers want; --idle: hangs up on who says nothing for that long; without --user, it lets anybody in. While <log>.down exists, it's switched off."""
import argparse, os, socket, ssl, sys, threading, time

ask = argparse.ArgumentParser()
ask.add_argument("folder"), ask.add_argument("port", type=int), ask.add_argument("log")
for name in ["--cert", "--key", "--user", "--word-file"]: ask.add_argument(name)
ask.add_argument("--idle", type=float)
for name in ["--implicit", "--list", "--windows", "--shut-passive", "--no-sizes", "--same", "--no-rest"]: ask.add_argument(name, action="store_true")
ask.add_argument("--most", type=int, default=100), ask.add_argument("--slow", type=float, default=0)
given = ask.parse_args()
root, guard, here = os.path.realpath(given.folder), threading.Lock(), set()
tls = None
if given.cert:
    tls = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    tls.load_cert_chain(given.cert, given.key)


def note(text):
    with guard, open(given.log, "a") as log: log.write(text + "\n")


class One(threading.Thread):
    """Somebody who's connected. Paths are the Mac's own: the server's top is the disk's, but only `folder` is shown."""

    def __init__(self, line):
        super().__init__(daemon=True)
        self.line, self.isSafe, self.isIn, self.user = line, False, False, ""
        self.at, self.place, self.passive, self.protects, self.rest = root, 0, None, False, b""

    def say(self, text): self.line.sendall((text + "\r\n").encode())

    def hear(self):
        self.line.settimeout(given.idle)
        while b"\n" not in self.rest:
            try: some = self.line.recv(4096)
            except socket.timeout: self.say("421 Timeout."); return None
            if not some: return None
            self.rest += some
        row, self.rest = self.rest.split(b"\n", 1)
        return row.rstrip(b"\r").decode("utf-8", "replace")

    def where(self, name):
        path = os.path.normpath(os.path.join(self.at, name)) if name else self.at
        return path if path == "/" or (path + "/").startswith(root + "/") or (root + "/").startswith(path + "/") else None

    def bring(self, parts):
        """Opens the second connection, and sends what `parts` gives."""
        desk, self.passive = self.passive, None
        if not desk: return self.say("425 Use PASV or EPSV first.")
        self.say("150 Here it comes.")
        desk.settimeout(10)
        try:
            line, _ = desk.accept()
        except OSError:
            return self.say("425 Nobody came.")
        finally: desk.close()
        try:
            self.line.settimeout(None)
            if self.protects: line = tls.wrap_socket(line, server_side=True)
            if self.protects and given.same and not line.session_reused:
                line.close()
                return self.say("522 SSL connection failed; session reuse required.")
            for part in parts:
                line.sendall(part)
                if os.path.exists(given.log + ".down"): return self.line.close()
            if self.protects: line.unwrap()
            line.close()
            self.say("226 That's all.")
        except OSError:
            line.close()
            self.say("426 It broke off.")

    def listing(self, folder, exactly):
        rows = []
        if exactly: rows.append("type=cdir;unique=%d;modify=20260101000000; %s" % (os.stat(folder).st_ino, folder))
        for name in sorted(os.listdir(folder)):
            path = os.path.join(folder, name)
            try: facts = os.lstat(path)
            except OSError: continue
            isLink, isFolder, when = os.path.islink(path), os.path.isdir(path), time.gmtime(facts.st_mtime)
            if exactly:
                # (As Pure-FTPd does: a link to a folder looks like the folder.)
                if isLink and isFolder: facts = os.stat(path)
                kind = "dir" if isFolder else "OS.unix=slink" if isLink else "file"
                rows.append("type=%s;size=%d;modify=%s;unique=%d; %s" % (kind, facts.st_size, time.strftime("%Y%m%d%H%M%S", when), facts.st_ino, name))
            elif given.windows:
                rows.append("%s  %20s %s" % (time.strftime("%m-%d-%y  %I:%M%p", when), "<DIR>         " if isFolder else facts.st_size, name))
            else:
                date = time.strftime("%b %d %H:%M" if time.time() - facts.st_mtime < 15e6 else "%b %d  %Y", when)
                rows.append("%s    1 %-8s %-8s %12d %s %s" % ("lrwxrwxrwx" if isLink else "drwxr-xr-x" if isFolder else "-rw-r--r--", "me", "some group", facts.st_size, date, name + (" -> " + os.readlink(path) if isLink else "")))
        return ("".join(row + "\r\n" for row in rows)).encode()

    def run(self):
        with guard:
            isFull = len(here) >= given.most
            if not isFull: here.add(self)
        try:
            if given.implicit: self.line, self.isSafe = tls.wrap_socket(self.line, server_side=True), True
            if isFull: return self.say("421 There are too many connections from your address.")
            self.say("220 A pretend server.")
            self.serve()
        except (OSError, ValueError) as error: note("(gone: %s)" % type(error).__name__)
        finally:
            with guard: here.discard(self)
            self.line.close()

    def serve(self):
        while True:
            row = self.hear()
            if row is None: return
            order, _, what = row.partition(" ")
            order = order.upper()
            # (Never the password itself: only whether it came in the open.)
            note("%s %s %s" % ("safe" if self.isSafe else "OPEN", order, "…" if order == "PASS" else what))
            if given.slow: time.sleep(given.slow)
            if order == "QUIT": return self.say("221 Goodbye.")
            if order == "AUTH":
                if not tls: self.say("502 I don't know that."); continue
                self.say("234 Go on.")
                self.line, self.isSafe = tls.wrap_socket(self.line, server_side=True), True
            elif order == "USER":
                self.user = what
                self.say("331 And the password?" if self.isSafe or not tls else "530 Only on a protected connection.")
            elif order == "PASS":
                word = open(given.word_file).read() if given.word_file else None
                self.isIn = (self.isSafe or not tls) and (what == word and self.user == given.user if given.user else self.user == "anonymous")
                self.say("230 Come in." if self.isIn else "530 Login incorrect.")
            elif not self.isIn: self.say("530 Please log in.")
            elif order == "PBSZ": self.say("200 Fine.")
            elif order == "PROT": self.protects = what == "P"; self.say("200 Fine.")
            elif order == "PWD": self.say('257 "%s" is where you are' % self.at)
            elif order in ("TYPE", "OPTS", "NOOP"): self.say("200 Fine.")
            elif order == "SYST": self.say("215 UNIX Type: L8")
            elif order == "CWD":
                path = self.where(what)
                if path and os.path.isdir(path) and os.access(path, os.R_OK | os.X_OK): self.at = path; self.say("250 You're there.")
                else: self.say("550 Failed to change directory.")
            elif order in ("EPSV", "PASV"):
                self.passive = socket.create_server(("127.0.0.1", 0))
                port = self.passive.getsockname()[1]
                if given.shut_passive: self.passive.close(); self.passive = None
                self.say("229 Go to (|||%d|)" % port if order == "EPSV" else "227 Go to (127,0,0,1,%d,%d)" % divmod(port, 256))
            elif order in ("MLSD", "LIST"):
                if order == "MLSD" and given.list: self.say("500 Unknown command."); continue
                self.bring([self.listing(self.where(what) or self.at, order == "MLSD")])
            elif order in ("SIZE", "MDTM"):
                path = self.where(what)
                if given.no_sizes: self.say("502 I don't know that.")
                elif not path or not os.path.isfile(path): self.say("550 Could not get file size.")
                elif order == "SIZE": self.say("213 %d" % os.path.getsize(path))
                else: self.say("213 " + time.strftime("%Y%m%d%H%M%S", time.gmtime(os.path.getmtime(path))))
            elif order == "REST" and given.no_rest: self.say("502 I don't know that.")
            elif order == "REST": self.place = int(what); self.say("350 From there.")
            elif order == "RETR":
                path, start, self.place = self.where(what), self.place, 0
                if not path or not os.path.isfile(path): self.say("550 Failed to open file."); continue
                with open(path, "rb") as film:
                    film.seek(start)
                    self.bring(iter(lambda: film.read(65536), b""))
            else: self.say("502 I don't know that.")


desk = socket.create_server(("127.0.0.1", given.port))
print("ready", flush=True)
while True:
    if os.path.exists(given.log + ".down"):
        # Switched off: everybody's connection is gone, and nobody gets a new one.
        desk.close()
        with guard:
            for one in here:
                try: one.line.shutdown(socket.SHUT_RDWR)
                except OSError: pass
        while os.path.exists(given.log + ".down"): time.sleep(0.05)
        desk = socket.create_server(("127.0.0.1", given.port))
    desk.settimeout(0.1)
    try: line, _ = desk.accept()
    except socket.timeout: continue
    line.settimeout(None)
    line.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
    One(line).start()
