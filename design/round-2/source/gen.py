"""Tunnel logo round: turns hand-placed centre lines into brush strokes.

Each stroke is a centre line (an SVG path of M and C commands, or a list of
points). The brush outline is built around it: the width swells on
downstrokes, tapers where the pen lands and lifts, and wavers a little, so the
line reads as drawn by hand. The same centre line later drives the drawing
animation (a mask that follows the pen).
"""
import math, re, sys, json

def parse(d):
    nums = [float(v) for v in re.findall(r"-?\d+(?:\.\d+)?", d)]
    cmds = re.findall(r"[MC]", d)
    i = 0; pts = []; segs = []; cur = None
    for c in cmds:
        if c == "M":
            cur = (nums[i], nums[i + 1]); i += 2
        else:
            p1 = (nums[i], nums[i + 1]); p2 = (nums[i + 2], nums[i + 3]); p3 = (nums[i + 4], nums[i + 5]); i += 6
            segs.append((cur, p1, p2, p3)); cur = p3
    return segs

def bez(s, t):
    (a, b, c, d) = s; m = 1 - t
    return (m**3*a[0] + 3*m*m*t*b[0] + 3*m*t*t*c[0] + t**3*d[0],
            m**3*a[1] + 3*m*m*t*b[1] + 3*m*t*t*c[1] + t**3*d[1])

def polyline(d, step=0.35):
    out = []
    for s_ in parse(d):
        approx = sum(math.dist(bez(s_, k / 20), bez(s_, (k + 1) / 20)) for k in range(20))
        n = max(8, int(approx / step))
        for k in range(0 if not out else 1, n + 1):
            out.append(bez(s_, k / n))
    return out

def resample(pts, step):
    L = [0.0]
    for a, b in zip(pts, pts[1:]): L.append(L[-1] + math.dist(a, b))
    total = L[-1]; n = max(2, int(total / step)); res = []; j = 0
    for k in range(n + 1):
        target = total * k / n
        while j < len(L) - 2 and L[j + 1] < target: j += 1
        seg = L[j + 1] - L[j] or 1e-9; u = (target - L[j]) / seg
        a, b = pts[j], pts[j + 1]
        res.append((a[0] + (b[0] - a[0]) * u, a[1] + (b[1] - a[1]) * u))
    return res, total

def brush(pts, width, seed=1, land=0.07, lift=0.14, lift_to=0.3, down=0.32, waver=0.09, step=1.15, drift_k=0.12, land_from=0.25, cycles=1.0):
    """Outline of a brush stroke along pts (a fine polyline)."""
    pts, total = resample(pts, step)
    n = len(pts); left = []; right = []
    ph = [seed * 1.7, seed * 2.9, seed * 4.1]
    for i, p in enumerate(pts):
        a = pts[max(0, i - 1)]; b = pts[min(n - 1, i + 1)]
        tx, ty = b[0] - a[0], b[1] - a[1]; l = math.hypot(tx, ty) or 1e-9
        tx, ty = tx / l, ty / l; nx, ny = -ty, tx
        s = i / (n - 1)
        w = width
        w *= min(1.0, land_from + (1 - land_from) * s / land) if s < land else 1.0  # the pen lands
        if s > 1 - lift: w *= 1 - (1 - lift_to) * ((s - (1 - lift)) / lift) ** 1.4  # and lifts
        w *= 1 + down * max(0.0, ty)                                              # downstrokes swell
        w *= 1 + waver * math.sin(2 * math.pi * (2.3 * cycles * s + ph[0])) + 0.5 * waver * math.sin(2 * math.pi * (6.1 * cycles * s + ph[1]))
        drift = drift_k * min(width, 3.6) * math.sin(2 * math.pi * (3.7 * cycles * s + ph[2]))  # the hand isn't a ruler
        cx, cy = p[0] + nx * drift, p[1] + ny * drift
        left.append((cx + nx * w / 2, cy + ny * w / 2)); right.append((cx - nx * w / 2, cy - ny * w / 2))
    end_c = ((left[-1][0] + right[-1][0]) / 2, (left[-1][1] + right[-1][1]) / 2)
    start_c = ((left[0][0] + right[0][0]) / 2, (left[0][1] + right[0][1]) / 2)
    ring = left + rounded(left[-1], right[-1], end_c, pts[-1], pts[-2]) + right[::-1] + rounded(right[0], left[0], start_c, pts[0], pts[1])
    return smooth_path(ring), total

def rounded(p_from, p_to, centre, tip, before, steps=7):
    # a half circle from p_from to p_to that bulges away from `before` (round pen tip)
    r = math.dist(p_from, centre)
    ax, ay = tip[0] - before[0], tip[1] - before[1]; l = math.hypot(ax, ay) or 1e-9; ax, ay = ax / l, ay / l
    a0 = math.atan2(p_from[1] - centre[1], p_from[0] - centre[0])
    out = []
    for k in range(1, steps):
        ang = a0 + math.pi * k / steps
        q = (centre[0] + r * math.cos(ang), centre[1] + r * math.sin(ang))
        out.append(q)
    # pick the direction that bulges forward
    mid = out[len(out) // 2]
    if (mid[0] - centre[0]) * ax + (mid[1] - centre[1]) * ay < 0:
        out = []
        for k in range(1, steps):
            ang = a0 - math.pi * k / steps
            out.append((centre[0] + r * math.cos(ang), centre[1] + r * math.sin(ang)))
    return out

def smooth_path(ring):
    # quadratic smoothing through midpoints: soft, compact outline
    f = lambda v: f"{v:.1f}".rstrip("0").rstrip(".")
    mids = [((ring[i][0] + ring[(i + 1) % len(ring)][0]) / 2, (ring[i][1] + ring[(i + 1) % len(ring)][1]) / 2) for i in range(len(ring))]
    d = [f"M{f(mids[-1][0])} {f(mids[-1][1])}"]
    for i, p in enumerate(ring):
        d.append(f"Q{f(p[0])} {f(p[1])} {f(mids[i][0])} {f(mids[i][1])}")
    return "".join(d) + "Z"

def spiral(cx, cy, r0, r1, turns, start_deg, stretch=1.1, drift=(0, 0), wobble=0.9, seed=2):
    pts = []; n = 900
    for k in range(n + 1):
        u = k / n
        th = math.radians(start_deg) + 2 * math.pi * turns * u
        r = r0 + (r1 - r0) * (u ** 0.85)
        r += wobble * math.sin(7.3 * u * math.pi * 2 + seed) * (1 - u) + 0.5 * wobble * math.sin(13.1 * u * math.pi + seed * 2)
        x = cx + drift[0] * u + r * math.cos(th) * stretch
        y = cy + drift[1] * u + r * math.sin(th)
        pts.append((x, y))
    return pts

def pts_to_d(pts):
    f = lambda v: f"{v:.1f}".rstrip("0").rstrip(".")
    return "M" + " L".join(f"{f(x)} {f(y)}" for x, y in pts[::6] + [pts[-1]])
