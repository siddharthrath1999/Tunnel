#!/usr/bin/env python3
"""A pretend network drive, for checking Tunnel with one: serves a folder, read-only, to this Mac
alone (NFS version 3, on 127.0.0.1). It can be slow, stop answering, or fail, as Wi-Fi and a NAS do.

    scripts/pretend-nas.py <folder> <port>
    mount_nfs -o vers=3,tcp,nolocks,rdonly,port=<port>,mountport=<port> localhost:/Films <empty folder>

Commands come from <port> + 1, a line each: "speed 5000" (KB a second, 0: as fast as it goes),
"stall" (no answers), "go", "fail" (every read is an error), "count" (says how much has been read)."""
import asyncio, os, stat, struct, sys

root, port = os.path.realpath(sys.argv[1]), int(sys.argv[2])
state = {"speed": 0, "stall": False, "fail": False, "read": 0, "free_at": 0.0}
paths, handles = {}, {}  # a file's handle is its number here


def handle(path):
    if path not in handles:
        handles[path] = len(handles) + 1
        paths[handles[path]] = path
    return struct.pack(">IQ", 8, handles[path])


class Args:
    def __init__(self, data): self.data, self.at = data, 0
    def u32(self): self.at += 4; return struct.unpack_from(">I", self.data, self.at - 4)[0]
    def u64(self): self.at += 8; return struct.unpack_from(">Q", self.data, self.at - 8)[0]
    def opaque(self):
        size = self.u32(); start = self.at; self.at += (size + 3) & ~3
        return self.data[start:start + size]
    def path(self): return paths.get(struct.unpack(">Q", self.opaque())[0])


u32 = lambda *v: struct.pack(">%dI" % len(v), *v)
u64 = lambda *v: struct.pack(">%dQ" % len(v), *v)
opaque = lambda b: u32(len(b)) + b + b"\0" * (-len(b) % 4)


def attributes(path):
    s = os.lstat(path)
    times = b"".join(u32(int(t) & 0xffffffff, int(t % 1 * 1e9)) for t in (s.st_atime, s.st_mtime, s.st_ctime))
    return (u32(2 if stat.S_ISDIR(s.st_mode) else 1, s.st_mode & 0o777, s.st_nlink, os.getuid(), os.getgid())
            + u64(s.st_size, s.st_blocks * 512) + u32(0, 0) + u64(77, s.st_ino) + times)


def maybe(path):
    try: return u32(1) + attributes(path)
    except OSError: return u32(0)


def nfs(proc, a):
    if proc == 0: return b""
    path = a.path()
    if path is None or not os.path.lexists(path): return u32(70) + (b"" if proc == 1 else u32(0))  # stale
    if proc == 1: return u32(0) + attributes(path)
    if proc == 3:
        name = a.opaque().decode()
        child = os.path.join(path, name)
        if name in (".", ".."): child = path if name == "." or path == root else os.path.dirname(path)
        if not os.path.exists(child): return u32(2) + maybe(path)
        return u32(0) + handle(child) + maybe(child) + maybe(path)
    if proc == 4: return u32(0) + maybe(path) + u32(a.u32() & 0x23)  # read, look up, open
    if proc == 6:
        if state["fail"]: return u32(5) + maybe(path)
        offset, count = a.u64(), a.u32()
        with open(path, "rb") as f:
            data = os.pread(f.fileno(), count, offset)
            state["read"] += len(data)
            return u32(0) + maybe(path) + u32(len(data), int(offset + len(data) >= os.fstat(f.fileno()).st_size)) + opaque(data)
    if proc in (16, 17):
        cookie, _, limit = a.u64(), a.u64(), a.u32()
        if proc == 17: limit = a.u32()
        names, out, end = sorted(os.listdir(path)), b"", 1
        for i, name in enumerate(names[cookie:], cookie + 1):
            child = os.path.join(path, name)
            try: entry = u32(1) + u64(os.lstat(child).st_ino) + opaque(name.encode()) + u64(i)
            except OSError: continue
            if proc == 17: entry += maybe(child) + u32(1) + handle(child)
            if len(out) + len(entry) > limit - 200: end = 0; break
            out += entry
        return u32(0) + maybe(path) + u64(0) + out + u32(0, end)
    if proc == 18:
        s = os.statvfs(path)
        return u32(0) + maybe(path) + u64(s.f_blocks * s.f_frsize, s.f_bavail * s.f_frsize, s.f_bavail * s.f_frsize, 9999, 999, 999) + u32(0)
    if proc == 19: return u32(0) + maybe(path) + u32(1 << 20, 1 << 18, 512, 1 << 20, 1 << 18, 512, 1 << 16) + u64(1 << 62) + u32(0, 1, 0x18)
    if proc == 20: return u32(0) + maybe(path) + u32(1, 255, 1, 1, 0, 1)
    return u32(30) + u32(0) * 4  # anything that writes: a read-only drive


def mount(proc, a):
    return u32(0) + handle(root) + u32(1, 1) if proc == 1 else b""


async def serve(reader, writer):
    async def answer(call):
        a = Args(call)
        xid, _, _, program, _, proc = (a.u32() for _ in range(6))
        for _ in range(2): a.u32(); a.opaque()
        while state["stall"]: await asyncio.sleep(0.05)
        body = (nfs if program == 100003 else mount)(proc, a)
        if state["speed"] and program == 100003 and proc == 6:
            now = asyncio.get_running_loop().time()
            state["free_at"] = max(now, state["free_at"]) + len(body) / 1000 / state["speed"]
            await asyncio.sleep(state["free_at"] - now)
        reply = u32(xid, 1, 0, 0, 0, 0) + body
        writer.write(u32(0x80000000 | len(reply)) + reply)
    try:
        while True:
            call, last = b"", False
            while not last:
                mark = struct.unpack(">I", await reader.readexactly(4))[0]
                last = mark >> 31
                call += await reader.readexactly(mark & 0x7fffffff)
            asyncio.ensure_future(answer(call))
    except (asyncio.IncompleteReadError, ConnectionError):
        writer.close()


async def command(reader, writer):
    word, *rest = (await reader.readline()).decode().split() or [""]
    if word == "speed": state["speed"] = int(rest[0])
    elif word in ("stall", "go"): state["stall"] = word == "stall"; state["fail"] = False
    elif word == "fail": state["fail"] = True
    writer.write(f"{state['read']}\n".encode())
    await writer.drain()
    writer.close()


async def main():
    handle(root)
    await asyncio.start_server(serve, "127.0.0.1", port, limit=1 << 22)
    await asyncio.start_server(command, "127.0.0.1", port + 1)
    print(f"serving {root} on {port}", flush=True)
    await asyncio.Event().wait()

asyncio.run(main())
