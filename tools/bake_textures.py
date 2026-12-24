"""Bakes the woods' textures into art/woods/: bark, leaf litter, soil, rock, boards, shingles and the leaves.

Everything is drawn here from random numbers: original art, nothing downloaded. Run it only to change the
look (the game uses the baked files), with any Python that has numpy and Pillow:
    python3 tools/bake_textures.py [name ...]     (names: bark_pine bark_oak litter soil rock boards shingles leaves)
then let Godot import them:  godot --headless --path . --import

Each surface is a pair: NAME_c.webp (colour) and NAME_n.webp (red, green: the bumps, OpenGL style;
blue: how open to the sky each point is, for the dark in the cracks). All of them tile, except leaves.
"""
import os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "art", "woods")
N = 512


# ------------------------------------------------------------------ tiling noise
def lerp(a, b, t):
    return a + (b - a) * t


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def noise(fx, fy, seed, n=N, m=None):
    """Tiling gradient noise, about -1..1, with fx by fy cells across the tile."""
    m = m or n
    r = np.random.default_rng(seed)
    ang = r.random((fy, fx)) * 2 * np.pi
    gx, gy = np.cos(ang), np.sin(ang)
    x = np.arange(n) * fx / n
    y = np.arange(m) * fy / m
    x, y = np.meshgrid(x, y)
    return _grad(x, y, gx, gy, fx, fy)


def _grad(x, y, gx, gy, fx, fy):
    x0, y0 = np.floor(x).astype(int), np.floor(y).astype(int)
    tx, ty = x - x0, y - y0
    sx, sy = tx * tx * tx * (tx * (tx * 6 - 15) + 10), ty * ty * ty * (ty * (ty * 6 - 15) + 10)

    def g(ix, iy, dx, dy):
        return gx[iy % fy, ix % fx] * dx + gy[iy % fy, ix % fx] * dy
    a = lerp(g(x0, y0, tx, ty), g(x0 + 1, y0, tx - 1, ty), sx)
    b = lerp(g(x0, y0 + 1, tx, ty - 1), g(x0 + 1, y0 + 1, tx - 1, ty - 1), sx)
    return lerp(a, b, sy) * 1.5


def fbm(fx, fy, seed, oct=5, gain=0.5, n=N, m=None):
    v, a, s = 0.0, 1.0, 0.0
    for o in range(oct):
        v = v + noise(fx << o, fy << o, seed + o * 17, n, m) * a
        s += a
        a *= gain
    return v / s * 1.4


def cells(fx, fy, seed, warp=(0, 0), jitter=0.9, n=N):
    """Tiling cellular noise: distances to the nearest and second nearest points, and the nearest's number."""
    r = np.random.default_rng(seed)
    px, py = r.random((fy, fx)) * jitter + (1 - jitter) / 2, r.random((fy, fx)) * jitter + (1 - jitter) / 2
    ids = r.random((fy, fx))
    x, y = np.meshgrid(np.arange(n) * fx / n, np.arange(n) * fy / n)
    x, y = x + warp[0], y + warp[1]
    ix, iy = np.floor(x).astype(int), np.floor(y).astype(int)
    f1, f2, who = np.full(x.shape, 9.0), np.full(x.shape, 9.0), np.zeros(x.shape)
    for dy in (-2, -1, 0, 1, 2):
        for dx in (-2, -1, 0, 1, 2):
            cx, cy = ix + dx, iy + dy
            d = np.hypot(cx + px[cy % fy, cx % fx] - x, cy + py[cy % fy, cx % fx] - y)
            near = d < f1
            f2 = np.where(near, f1, np.minimum(f2, d))
            who = np.where(near, ids[cy % fy, cx % fx], who)
            f1 = np.minimum(f1, d)
    return f1, f2, who


def blur(a, r):
    """Tiling blur (a Gaussian, through the Fourier transform)."""
    fy = np.fft.fftfreq(a.shape[0])[:, None]
    fx = np.fft.fftfreq(a.shape[1])[None, :]
    return np.real(np.fft.ifft2(np.fft.fft2(a) * np.exp(-2 * (np.pi * r) ** 2 * (fx * fx + fy * fy))))


def rgb(c, v):
    return np.stack([c[0] * v, c[1] * v, c[2] * v], -1)


def mix(a, b, t):
    return a + (b - a) * t[..., None]


def save(name, col, h, depth):
    """`h` 0..1 is the height; `depth`: how many pixels tall 1.0 is."""
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5 * depth
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5 * depth
    inv = 1.0 / np.sqrt(dx * dx + dy * dy + 1.0)
    occ = np.zeros_like(h)
    for r, w in ((2.0, 0.35), (6.0, 0.35), (16.0, 0.3)):
        occ += np.clip((blur(h, r) - h) * depth / r, 0, 1.5) * w
    ao = np.clip(1.0 - occ * 1.1, 0.0, 1.0)
    nrm = np.stack([-dx * inv * 0.5 + 0.5, dy * inv * 0.5 + 0.5, ao], -1)   # (green up: rows run down)
    # a little of the shade goes into the colour too, so far-off mip levels keep the pattern
    col = np.clip(col * (0.55 + 0.45 * ao)[..., None], 0, 1)
    write(name + "_c", col)
    write(name + "_n", nrm)
    print("%-10s mean colour %s" % (name, np.round(col.reshape(-1, 3).mean(0), 3)))


def write(name, a):
    im = Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8))
    im.save(os.path.join(OUT, name + ".webp"), quality=90, method=6, exact=True)


# ------------------------------------------------------------------ surfaces
def bark(name, fx, fy, seed, crack, plate, inner, moss, flake):
    """Plates of bark split by furrows. u goes round the trunk, v up it."""
    wx = fbm(4, 3, seed, 4) * 0.55
    wy = fbm(5, 3, seed + 90, 4) * 0.4
    f1, f2, who = cells(fx, fy, seed + 1, (wx, wy))
    f1b, f2b, whob = cells(fx * 2, fy * 3, seed + 2, (wx * 2.3, wy * 1.7))
    ridge = smooth(0.0, crack, f2 - f1)
    small = smooth(0.0, 0.25, f2b - f1b)
    fibre = fbm(48, 5, seed + 5, 3)
    grit = fbm(40, 40, seed + 6, 3)
    layers = fbm(10, 7, seed + 8, 4)
    h = ridge * (0.62 + 0.14 * who) + ridge * small * 0.16 + fibre * 0.07 * (0.4 + ridge) + grit * 0.05
    # flaky plates: thin layers lifting at their edges
    step = np.floor((layers * 0.5 + 0.5) * 5) / 5
    h = h + step * flake * ridge
    h = (h - h.min()) / (h.max() - h.min())
    tone = 0.8 + 0.28 * who + 0.16 * fibre + 0.14 * grit + 0.16 * (small - 0.5) + step * 0.2
    col = mix(rgb(inner, 0.75 + 0.3 * fibre), rgb(plate, tone), smooth(0.1, 0.75, ridge))
    grey = smooth(0.1, 0.7, fbm(5, 4, seed + 11, 4)) * ridge      # weathered, lichen-pale patches
    col = mix(col, rgb((0.62, 0.63, 0.58), tone), grey * 0.4)
    m = smooth(0.25, 0.7, fbm(4, 3, seed + 12, 5)) * moss
    col = mix(col, rgb((0.3, 0.36, 0.17), 0.8 + 0.4 * grit), m)
    save(name, col, h, 15.0)


def bark_pine():
    bark("bark_pine", 9, 8, 100, 0.3, (0.5, 0.42, 0.36), (0.3, 0.215, 0.165), 0.4, 0.34)


def bark_oak():
    bark("bark_oak", 13, 3, 200, 0.5, (0.54, 0.5, 0.45), (0.25, 0.21, 0.175), 0.55, 0.12)


def leaf_shape(kind, x, y):
    """How far inside a leaf (x across, y along, both about -1..1) each point is; > 0 is leaf."""
    if kind == 0:      # beech, birch: a plain oval with a point
        w = 0.55 * np.sqrt(np.clip(1 - y * y, 0, 1)) * (1 - 0.25 * y)
        return w - np.abs(x)
    a = np.arctan2(x, y + 0.45)
    r = np.hypot(x, y + 0.45)
    if kind == 1:      # maple: five pointed lobes
        lob = 0.62 + 0.42 * np.abs(np.cos(a * 2.5)) ** 1.6 + 0.07 * np.abs(np.sin(a * 11))
        return lob * (1.0 - 0.28 * np.abs(a) / np.pi * 1.6) * 1.15 - r
    w = (0.42 + 0.2 * np.sin(y * 10.5 + 0.6)) * np.sqrt(np.clip(1 - y * y, 0, 1)) * (1.05 + 0.25 * y)   # oak
    return w - np.abs(x)


def litter():
    """The forest floor in the fall: hundreds of dead leaves over dark humus, with twigs and needles."""
    r = np.random.default_rng(300)
    base = fbm(12, 12, 301, 5)
    h = 0.12 + base * 0.06
    col = rgb((0.17, 0.115, 0.075), 0.8 + 0.5 * fbm(40, 40, 302, 3))
    pal = [(0.4, 0.28, 0.18), (0.34, 0.24, 0.16), (0.47, 0.35, 0.23), (0.27, 0.19, 0.135), (0.46, 0.29, 0.16),
           (0.37, 0.19, 0.13), (0.5, 0.41, 0.25), (0.31, 0.24, 0.18), (0.38, 0.3, 0.215), (0.43, 0.34, 0.25), (0.29, 0.22, 0.17)]
    count = 950
    for i in range(count):
        k = i / count
        size = r.uniform(13, 25) * (1.0 if r.random() < 0.85 else 1.35)
        cx, cy, ang = r.random() * N, r.random() * N, r.random() * 2 * np.pi
        kind = r.choice([0, 1, 2], p=[0.38, 0.3, 0.32])
        R = int(size * 1.6) + 2
        ys, xs = np.mgrid[-R:R + 1, -R:R + 1]
        xs, ys = xs + int(cx) - cx, ys + int(cy) - cy
        c, s = np.cos(ang), np.sin(ang)
        lx, ly = (xs * c + ys * s) / size, (-xs * s + ys * c) / size
        ins = leaf_shape(kind, lx * r.uniform(0.95, 1.25), ly)
        a = smooth(0.0, 0.07, ins)
        ix, iy = (int(cx) + np.arange(-R, R + 1)) % N, (int(cy) + np.arange(-R, R + 1)) % N
        g = np.ix_(iy, ix)
        # curled: one side and the tip lift, the vein is a crease
        curl = r.uniform(0.0, 0.22) * lx * r.choice([-1, 1]) + r.uniform(0.0, 0.18) * ly * ly
        vein = np.exp(-(lx / 0.045) ** 2)
        side = np.abs(np.sin((ly * 1.0 - np.abs(lx) * 0.9) * 15.0)) ** 8 * (np.abs(lx) < 0.6)
        lh = 0.2 + 0.6 * k + curl - vein * 0.05 - side * 0.025
        p = np.array(pal[r.integers(len(pal))]) * r.uniform(0.65, 1.2) * (0.62 + 0.45 * k)
        shade = 1.0 + 0.55 * curl + 0.22 * vein + 0.1 * side - 0.25 * smooth(0.12, 0.0, ins)
        spots = 1.0 - 0.35 * (np.random.default_rng(i).random(lx.shape) > 0.965)
        # the leaf darkens what it lies on
        sh = smooth(-0.28, 0.05, ins) * 0.38
        col[g] = col[g] * (1 - sh[..., None])
        col[g] = mix(col[g], np.clip(p[None, None, :] * (shade * spots)[..., None], 0, 1), a)
        h[g] = lerp(h[g], np.maximum(lh, h[g] * 0.6), a)
    for i in range(70):      # twigs
        x, y, ang, ln, w = r.random() * N, r.random() * N, r.random() * np.pi, r.uniform(20, 90), r.uniform(0.9, 2.2)
        bend = r.uniform(-0.012, 0.012)
        tone = np.array((0.3, 0.22, 0.16)) * r.uniform(0.6, 1.4)
        for t in np.arange(0, ln, 0.7):
            aa = ang + bend * t
            x, y = x + np.cos(aa) * 0.7, y + np.sin(aa) * 0.7
            for o in np.arange(-w, w + 0.1, 0.6):
                px, py = int(x - np.sin(aa) * o) % N, int(y + np.cos(aa) * o) % N
                k = 1 - (o / (w + 0.4)) ** 2
                col[py, px] = tone * (0.55 + 0.6 * k)
                h[py, px] = 0.75 + 0.2 * k
    save("litter", col, np.clip(h, 0, 1.2), 11.0)


def stones(h, col, seed, count, lo, hi, tones, sink=0.35):
    r = np.random.default_rng(seed)
    for i in range(count):
        size = lo * (hi / lo) ** (r.random() ** 2.0)
        cx, cy, ang, sq = r.random() * N, r.random() * N, r.random() * np.pi, r.uniform(0.55, 1.0)
        R = int(size * 1.5) + 2
        ys, xs = np.mgrid[-R:R + 1, -R:R + 1]
        c, s = np.cos(ang), np.sin(ang)
        lx, ly = (xs * c + ys * s) / size, (-xs * s + ys * c) / size / sq
        th = np.arctan2(ly, lx)
        ph = r.random(3) * 6.28
        rad = 1 + 0.12 * np.sin(th * 2 + ph[0]) + 0.08 * np.sin(th * 3 + ph[1]) + 0.05 * np.sin(th * 5 + ph[2])
        d = np.hypot(lx, ly) / rad
        a = smooth(1.0, 0.9, d)
        dome = np.sqrt(np.clip(1 - d * d, 0, 1))
        ix, iy = (int(cx) + np.arange(-R, R + 1)) % N, (int(cy) + np.arange(-R, R + 1)) % N
        g = np.ix_(iy, ix)
        tone = np.array(tones[r.integers(len(tones))]) * r.uniform(0.75, 1.2)
        speck = 0.9 + 0.2 * np.random.default_rng(seed + i).random(lx.shape)
        col[g] = col[g] * (1 - (smooth(1.35, 0.95, d) * 0.4)[..., None])
        col[g] = mix(col[g], tone[None, None, :] * ((0.72 + 0.35 * dome) * speck)[..., None], a)
        h[g] = lerp(h[g], h[g] * sink + min(0.9, 0.28 + size * 0.028) * (0.35 + 0.65 * dome), a)
    return h, col


def soil():
    """Bare dirt and small stones: roads, the railway's edges, worn ground."""
    base = fbm(6, 6, 400, 6)
    fine = fbm(48, 48, 401, 3)
    f1, f2, who = cells(26, 26, 402, (fbm(8, 8, 403, 3) * 0.5, fbm(8, 8, 404, 3) * 0.5))
    crumb = smooth(0.0, 0.35, f2 - f1)
    h = 0.25 + base * 0.12 + fine * 0.05 + crumb * 0.08
    col = rgb((0.5, 0.42, 0.33), 0.82 + 0.22 * base + 0.2 * fine + 0.12 * (crumb - 0.5))
    col = mix(col, rgb((0.36, 0.29, 0.22), 0.9 + 0.2 * fine), smooth(0.0, 0.5, fbm(5, 5, 405, 4)) * 0.6)
    tones = [(0.55, 0.52, 0.47), (0.46, 0.43, 0.39), (0.62, 0.58, 0.5), (0.42, 0.36, 0.31), (0.5, 0.45, 0.4)]
    h, col = stones(h, col, 410, 900, 2.0, 13.0, tones)
    save("soil", col, np.clip(h, 0, 1), 12.0)


def rock():
    """Weathered sandstone: beds, cracks, lichen. Pale enough to be tinted (Cinder Gap's limestone)."""
    wx, wy = fbm(3, 3, 500, 4, 0.42) * 0.5, fbm(3, 3, 501, 4, 0.42) * 0.5
    f1, f2, who = cells(4, 5, 502, (wx * 1.3, wy * 1.3))
    f1b, f2b, whob = cells(11, 12, 503, (wx * 2.2, wy * 2.2))
    big = smooth(0.0, 0.09, f2 - f1)
    small = smooth(0.0, 0.12, f2b - f1b)
    beds = np.sin((np.arange(N)[:, None] / N * 9 + wy * 1.3 + who * 0.6) * 2 * np.pi)
    rough = fbm(9, 9, 504, 6, 0.6)
    grit = fbm(60, 60, 505, 3)
    keep = smooth(-0.2, 0.25, fbm(4, 4, 506, 3))      # small cracks only here and there
    h = 0.45 + rough * 0.3 + who * 0.22 + beds * 0.05 + whob * 0.09 * keep
    h = h * (0.55 + 0.45 * big) * (1 - 0.22 * (1 - small) * keep) + grit * 0.035
    h = (h - h.min()) / (h.max() - h.min())
    tone = 0.8 + 0.3 * rough + 0.14 * grit + 0.1 * beds + 0.16 * (who - 0.5)
    col = rgb((0.6, 0.575, 0.53), tone)
    col = mix(col, rgb((0.55, 0.45, 0.34), tone), smooth(0.15, 0.8, fbm(4, 4, 507, 4)) * 0.5)    # iron stains
    f1c, _, whoc = cells(9, 9, 508, (rough * 0.4, grit * 0.15))
    lich = smooth(0.33, 0.24, f1c + grit * 0.07) * (whoc > 0.62)
    col = mix(col, rgb((0.68, 0.71, 0.62), 0.95 + 0.25 * grit), lich * 0.6)
    save("rock", col, h, 20.0)


ROWS = 10      # boards across the tile (2 m: 20 cm each)


def boards():
    """Ten rows of weathered boards, grain along u. Grey-brown and pale: the game tints it."""
    r = np.random.default_rng(600)
    v = np.arange(N) / N * ROWS
    row = np.floor(v).astype(int)
    fy = v - row
    h, col = np.zeros((N, N)), np.zeros((N, N, 3))
    warp = fbm(4, 10, 601, 4)
    fine = fbm(6, 128, 602, 2)
    med = fbm(4, 48, 603, 3)
    speck = fbm(64, 64, 604, 2)
    x = np.arange(N) / N
    for k in range(ROWS):
        ys = np.where(row == k)[0]
        t = fy[ys][:, None]
        shift = r.integers(N)
        w = np.roll(warp[ys], shift, 1)
        g1 = np.roll(fine[ys], shift, 1)
        g2 = np.roll(med[ys], shift, 1)
        # the growth rings: long, wandering lines, bent round the knots
        yy = t + w * 0.09
        kn = np.zeros((len(ys), N))
        for j in range(r.integers(1, 4)):
            kx, ky, kr = r.random(), r.uniform(0.25, 0.75), r.uniform(0.06, 0.13)
            dx = (x[None, :] - kx + 0.5) % 1.0 - 0.5
            d = np.hypot(dx * ROWS * 0.62, t - ky) / kr
            yy = yy + (t - ky) * 1.5 * np.exp(-d * d / 9.0)
            kn = np.maximum(kn, smooth(1.0, 0.55, d))
            kn = np.maximum(kn, np.abs(np.sin(d * 5.0)) * 0.35 * smooth(1.7, 1.0, d))
        rings = 0.5 + 0.5 * np.sin(yy * r.uniform(24, 40) + r.random() * 6)
        # checks: thin splits along the grain, darkest near the board's ends
        split = smooth(0.62, 0.85, g1 * 0.8 + g2 * 0.7)
        edge = smooth(0.0, 0.035, t) * smooth(1.0, 0.965, t)
        rnd = 1 - (np.abs(t - 0.5) * 2) ** 7 * 0.35
        jx = r.random()
        dj = np.abs((x[None, :] - jx + 0.5) % 1.0 - 0.5) * N
        joint = smooth(0.4, 1.6, dj)
        hh = (0.72 + 0.1 * r.random() + 0.05 * rings + 0.05 * g1 + 0.05 * g2 - split * 0.22 - kn * 0.06) * rnd
        hh = hh * edge * joint
        tone = r.uniform(0.82, 1.14) * (0.86 + 0.13 * rings + 0.14 * g2 + 0.1 * g1 + 0.05 * speck[ys])
        tone = tone * (1 - 0.45 * split) * (1 - 0.42 * kn)
        c = np.array((0.68, 0.645, 0.6)) * np.array((1.0, r.uniform(0.96, 1.02), r.uniform(0.92, 1.03)))
        cc = tone[..., None] * c
        # rain has greyed it from the bottom edge up
        grey = smooth(0.35, 1.0, t + w * 0.35) * 0.35
        cc = mix(cc, tone[..., None] * np.array((0.62, 0.635, 0.63)), np.broadcast_to(grey, tone.shape))
        for sx in (jx + 0.018, jx - 0.018, jx + 0.33, jx + 0.67):      # nails, with a streak of rust below
            for sy in (0.24, 0.76):
                px = (x[None, :] - sx + 0.5) % 1.0 - 0.5
                dn = np.hypot(px * N, (t - sy) * N / ROWS)
                streak = np.exp(-(px * N / 1.6) ** 2) * smooth(sy, sy + 0.05, t) * smooth(sy + 0.45, sy, t)
                cc = mix(cc, tone[..., None] * np.array((0.42, 0.25, 0.15)), streak * 0.55)
                cc = mix(cc, np.full_like(cc, 0.13), smooth(2.1, 1.2, dn))
                hh = hh - 0.14 * smooth(2.6, 1.4, dn)
        cc = cc * (0.28 + 0.72 * (edge * joint))[..., None]
        h[ys], col[ys] = hh, cc
    save("boards", col, np.clip(h, 0, 1), 9.0)


def shingles():
    """Split cedar shakes in overlapping courses, curling and mossy."""
    r = np.random.default_rng(700)
    courses = 8
    h, col = np.zeros((N, N)), np.zeros((N, N, 3))
    grain = fbm(100, 5, 701, 3)
    grit = fbm(48, 48, 702, 3)
    ch = N // courses
    x = np.arange(N)
    for c in range(courses):
        ys = np.arange(c * ch, (c + 1) * ch)
        ed = [0]
        while ed[-1] < N - 26:
            ed.append(ed[-1] + int(r.uniform(24, 58)))
        ed[-1] = N
        off = r.integers(N)
        for j in range(len(ed) - 1):
            a, b = ed[j], ed[j + 1]
            if b - a < 6:
                continue
            xs = np.arange(a, b)
            drop = r.uniform(-4.5, 1.0)      # ragged butts: some shakes end short
            t = (np.arange(ch + 6)[:, None]) / ch
            ln = 1 + drop / ch
            u = (xs - a) / (b - a)
            e = smooth(0, 0.07, u) * smooth(1, 0.93, u)
            lift = r.uniform(0.8, 1.15)
            tone = r.uniform(0.62, 1.2)
            hue = np.array((0.6, 0.575, 0.54)) * np.array((1.0, r.uniform(0.95, 1.03), r.uniform(0.9, 1.05)))
            gx = np.ix_((ys[0] + np.arange(ch + 6)) % N, (xs + off) % N)
            inside = (t < ln)
            hh = (0.22 + 0.62 * t * lift + 0.1 * (np.abs(u - 0.5) * 2) ** 2 * t) * (0.45 + 0.55 * e) + grain[gx] * 0.07
            cc = (tone * (0.78 + 0.28 * t + 0.22 * grain[gx] + 0.1 * grit[gx]) * (0.45 + 0.55 * e))[..., None] * hue
            cc = cc * (1 - 0.55 * smooth(0.22, 0.0, t))[..., None]      # shade under the course above
            cc = cc * (1 - 0.35 * smooth(ln - 0.05, ln, t))[..., None]
            h[gx] = np.where(inside, hh, h[gx])
            col[gx] = np.where(inside[..., None], cc, col[gx])
    m = smooth(0.12, 0.6, fbm(4, 4, 703, 5) + 0.25 * grit)
    col = mix(col, rgb((0.27, 0.33, 0.15), 0.75 + 0.5 * (grit * 0.5 + 0.5)), m * 0.6)
    h = h + m * 0.06 * (1 + grit)
    save("shingles", col, np.clip(h, 0, 1), 11.0)


# ------------------------------------------------------------------ leaves (one picture, cut into cards)
SS = 3      # drawn three times too big, then shrunk


class Card:
    """A picture of leaves with a clear background; its stem starts at the bottom middle."""
    def __init__(self, w, h):
        self.w, self.h = w * SS, h * SS
        self.im = Image.new("RGBA", (self.w, self.h), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.im)

    def line(self, a, b, w, c):
        self.d.line([(a[0] * SS, a[1] * SS), (b[0] * SS, b[1] * SS)], fill=tone(c), width=max(1, int(round(w * SS))))

    def leaf(self, at, ang, ln, wd, c, kind=0, fold=0.25):
        """A leaf from `at` pointing along `ang`, lighter on one side of its vein."""
        pts = {0: [(0, 0), (0.14, 0.32), (0.38, 0.5), (0.65, 0.4), (0.86, 0.18), (1, 0)],
               1: [(0, 0), (0.02, 0.28), (0.16, 0.42), (0.1, 0.66), (0.3, 0.52), (0.42, 0.9), (0.52, 0.5), (0.68, 0.56), (0.72, 0.28), (1, 0)],
               2: [(0, 0), (0.1, 0.2), (0.2, 0.42), (0.3, 0.2), (0.42, 0.5), (0.52, 0.22), (0.64, 0.5), (0.74, 0.2), (0.86, 0.3), (1, 0)]}[kind]
        ca, sa = np.cos(ang), np.sin(ang)

        def w2(p, s):
            x, y = p[0] * ln, p[1] * wd * s
            return ((at[0] + x * ca - y * sa) * SS, (at[1] + x * sa + y * ca) * SS)
        for s, k in ((1, 1 + fold), (-1, 1 - fold)):
            self.d.polygon([w2(p, s) for p in pts], fill=tone([q * k for q in c]))
        self.d.line([w2((0, 0), 1), w2((0.92, 0), 1)], fill=tone([q * 1.35 for q in c]), width=max(1, SS // 2))

    def done(self):
        im = self.im.resize((self.w // SS, self.h // SS), Image.LANCZOS)
        a = np.asarray(im).astype(float) / 255
        al = a[..., 3]
        # spread the leaves' colour into the clear part, so small, far-off copies don't get dark rims
        col, wt = a[..., :3] * al[..., None], al.copy()
        out, got = np.zeros_like(col), np.zeros_like(al)
        for r in (0.6, 1.5, 4, 12, 40, 120):
            c2 = np.stack([blur(col[..., k], r) for k in range(3)], -1)
            w2 = blur(wt, r)
            new = (w2 > 0.002) & (got < 1)
            out[new] = np.clip(c2[new] / w2[new][:, None], 0, 1)
            got[new] = 1
        out = np.where(al[..., None] > 0.6, a[..., :3], out)
        return np.concatenate([out, al[..., None]], -1)


def tone(c):
    return tuple(int(np.clip(q, 0, 1) * 255) for q in c) + (255,)


def masonry():
    """Six courses of rough-dressed stone blocks, the mortar washed out between them."""
    r = np.random.default_rng(900)
    rows = 6
    wx, wy = (fbm(8, 8, 901, 4) - 0.5) * 9, (fbm(8, 8, 902, 4) - 0.5) * 9
    yy, xx = np.mgrid[0:N, 0:N].astype(float)
    x, y = (xx + wx) % N, (yy + wy) % N
    hrow = N / rows
    row = np.floor(y / hrow).astype(int) % rows
    grain, big, fine = fbm(10, 10, 903, 5), fbm(4, 4, 904, 3), fbm(48, 48, 905, 3)
    h, col = np.zeros((N, N)), np.zeros((N, N, 3))
    for k in range(rows):
        cuts, at = [], r.uniform(0, 60)
        start = at
        while at < start + N - 55:
            cuts.append(at)
            at += r.uniform(80, 175)
        m = row == k
        for i, c0 in enumerate(cuts):
            c1 = cuts[i + 1] if i + 1 < len(cuts) else cuts[0] + N
            lx = (x - c0) % N
            inside = m & (lx < c1 - c0)
            ly = y - k * hrow
            e = np.minimum(np.minimum(lx, c1 - c0 - lx), np.minimum(ly, hrow - ly))
            round_ = smooth(2.0, 13.0, e + (grain - 0.5) * 9)
            tilt = (lx / (c1 - c0) - 0.5) * r.uniform(-0.12, 0.12) + (ly / hrow - 0.5) * r.uniform(-0.1, 0.1)
            hh = round_ * (0.62 + r.uniform(-0.08, 0.1) + tilt + 0.26 * (grain - 0.5) + 0.07 * fine)
            v = r.uniform(0.74, 1.16)
            c = np.array((0.5, 0.48, 0.44)) * v * np.array((r.uniform(0.96, 1.07), 1.0, r.uniform(0.92, 1.05)))
            cc = c[None, None] * (0.72 + 0.4 * grain + 0.22 * (fine - 0.5))[..., None]
            cc = mix(cc, np.full_like(cc, 1.0) * np.array((0.2, 0.18, 0.155)), 1 - smooth(1.0, 6.0, e + (grain - 0.5) * 6))
            h[inside], col[inside] = hh[inside], cc[inside]
    damp = smooth(0.52, 0.75, big)
    col = col * (1 - 0.35 * damp)[..., None]
    save("masonry", col, np.clip(h, 0, 1), 11.0)


def bough():
    """A hemlock's flat spray: side twigs off a drooping stem, both thick with short needles."""
    r = np.random.default_rng(800)
    k = Card(512, 512)
    wood = (0.33, 0.24, 0.18)

    def needles(a, b, ln, dens, base):
        L = np.hypot(b[0] - a[0], b[1] - a[1])
        ang = np.arctan2(b[1] - a[1], b[0] - a[0])
        for t in np.arange(0, L, dens):
            p = (a[0] + np.cos(ang) * t, a[1] + np.sin(ang) * t)
            for s in (-1, 1):
                aa = ang + s * r.uniform(0.75, 1.25)
                l2 = ln * r.uniform(0.7, 1.15) * (1 - 0.35 * t / L)
                v = base * r.uniform(0.62, 1.38)
                c = (0.5 * v * r.uniform(0.8, 1.15), 0.56 * v, 0.37 * v * r.uniform(0.8, 1.1))
                k.line(p, (p[0] + np.cos(aa) * l2, p[1] + np.sin(aa) * l2), r.uniform(1.9, 3.0), c)
        k.line(a, b, 1.5, wood)

    stem = [(256 + 7 * np.sin(t * 5), 508 - t * 488) for t in np.linspace(0, 1, 40)]
    twigs = []
    for i in range(2, 39):
        t = i / 39
        reach = 238 * np.sin(np.clip((t * 0.94 + 0.1), 0, 1) * np.pi) ** 0.75 * r.uniform(0.72, 1.08)
        for s in (-1, 1):
            if r.random() < 0.07:
                continue
            a = -np.pi / 2 + s * (1.0 - 0.45 * t) * r.uniform(0.85, 1.12)
            twigs.append((r.random(), stem[i], a, reach * r.uniform(0.75, 1.05), s))
    twigs.sort(key=lambda q: q[0])
    for lay, p, a, L, s in twigs:
        base = 0.62 + 0.5 * lay
        q = p
        seg = max(3, int(L / 26))
        for j in range(seg):
            a2 = a + s * 0.06 * j
            n2 = (q[0] + np.cos(a2) * L / seg, q[1] + np.sin(a2) * L / seg)
            needles(q, n2, 15 * (1 - 0.35 * j / seg), 2.7, base)
            if j > 0 and L > 55:
                for s2 in (-1, 1):
                    l3 = L * 0.34 * (1 - j / seg) * r.uniform(0.6, 1.2)
                    if l3 > 9:
                        a3 = a2 + s2 * r.uniform(0.6, 0.95)
                        needles(q, (q[0] + np.cos(a3) * l3, q[1] + np.sin(a3) * l3), 11, 2.9, base * 1.06)
            q = n2
    for i in range(len(stem) - 1):
        needles(stem[i], stem[i + 1], 14, 3.0, 1.0)
        k.line(stem[i], stem[i + 1], 5.0 * (1 - i / 42) + 1, wood)
    return k.done()


def cluster():
    """The end of a hardwood limb: forking twigs and a couple of hundred leaves, every which way."""
    r = np.random.default_rng(810)
    k = Card(512, 512)
    wood = (0.32, 0.26, 0.21)
    for i in range(15):      # twigs fanning out from the bottom middle
        a = -np.pi / 2 + (i - 7) * 0.115 + r.uniform(-0.05, 0.05)
        q, L, w = (256, 508), r.uniform(330, 455) * (1 - 0.28 * abs(i - 7) / 7), 5.0
        for j in range(9):
            a += r.uniform(-0.13, 0.13)
            n2 = (q[0] + np.cos(a) * L / 9, q[1] + np.sin(a) * L / 9)
            k.line(q, n2, w, wood)
            q, w = n2, w * 0.86
    n = 235
    for i in range(n):
        lay = i / n
        # an uneven, ragged outline: denser in the middle, gaps showing sky
        while True:
            a, d = r.random() * 6.283, np.sqrt(r.random())
            edge = 0.82 + 0.13 * np.sin(a * 5 + 1.0) + 0.1 * np.sin(a * 9 + 2.2)
            x, y = 256 + np.cos(a) * d * 215 * edge, 238 + np.sin(a) * d * 205 * edge
            if 44 < x < 468 and 40 < y < 462:
                break
        ln = r.uniform(34, 54)
        v = (0.52 + 0.5 * lay) * r.uniform(0.84, 1.18)
        c = (0.56 * v * r.uniform(0.92, 1.1), 0.55 * v * r.uniform(0.9, 1.06), 0.5 * v * r.uniform(0.85, 1.05))
        an = np.arctan2(y - 420, x - 256) + r.uniform(-1.3, 1.3)
        k.leaf((x - np.cos(an) * ln / 2, y - np.sin(an) * ln / 2), an, ln, ln * r.uniform(0.62, 0.95), c,
               int(r.choice([0, 1, 2], p=[0.35, 0.45, 0.2])), r.uniform(0.05, 0.2))
    return k.done()


def laurel():
    """Rhododendron: whorls of long, leathery leaves."""
    r = np.random.default_rng(820)
    k = Card(512, 512)
    wood = (0.3, 0.22, 0.16)
    hubs = []
    for i in range(17):
        a = -np.pi / 2 + r.uniform(-1.15, 1.15)
        L = r.uniform(150, 420)
        p = (256 + np.cos(a) * L * 0.62, 500 + np.sin(a) * L)
        p = (float(np.clip(p[0], 78, 434)), float(np.clip(p[1], 76, 440)))
        hubs.append(p)
    hubs.sort(key=lambda q: q[1])
    for p in hubs:
        k.line((256, 508), ((256 + p[0]) / 2, (508 + p[1]) / 2 + 18), 5, wood)
        k.line(((256 + p[0]) / 2, (508 + p[1]) / 2 + 18), p, 3.4, wood)
    for i, p in enumerate(hubs):
        lay = i / len(hubs)
        n = r.integers(9, 13)
        o = r.random() * 6.28
        for j in range(n):
            a = o + j / n * 6.283 + r.uniform(-0.16, 0.16)
            ln = r.uniform(56, 82) * (0.75 + 0.25 * abs(np.cos(a)))
            v = (0.66 + 0.4 * lay) * r.uniform(0.75, 1.25)
            c = (0.42 * v, 0.55 * v, 0.43 * v)
            k.leaf(p, a, ln, ln * 0.34, c, 0, r.uniform(0.12, 0.3))
    return k.done()


def frond():
    """A fern's frond: tapering leaflets either side of the stalk, each cut into teeth, with air between them."""
    r = np.random.default_rng(830)
    k = Card(256, 512)
    stem = [(128 + 6 * np.sin(t * 4), 508 - t * 500) for t in np.linspace(0, 1, 60)]
    pairs = 21
    for i in range(pairs):
        t = 0.1 + 0.88 * (i / (pairs - 1)) ** 0.92
        si = min(int(t * 59), 58)
        L = 116 * np.sin(np.clip(0.2 + t * 0.8, 0, 1) * np.pi) ** 0.75 + 4
        wide = 15.5 * (1 - t * 0.62)
        for s in (-1, 1):
            a = -np.pi / 2 + s * (1.36 - 0.42 * t) + r.uniform(-0.05, 0.05)
            v = r.uniform(0.8, 1.15)
            y0 = stem[si][1] + (3 if s > 0 else -3)
            n = max(4, int(L / 5))
            for j in range(n):
                u = j / n
                q = (stem[si][0] + np.cos(a) * L * u, y0 + np.sin(a) * L * u + 0.0012 * (L * u) ** 2)
                l2 = wide * (1 - u) ** 0.7 * (0.72 + 0.28 * np.sin(min(u * 6, 1.57))) + 1.5
                shade = v * r.uniform(0.82, 1.12)
                for s2 in (-1, 1):
                    k.leaf(q, a + s2 * 1.12, l2, 5.4, (0.5 * shade, 0.55 * shade, 0.33 * shade), 0, 0.14)
            k.line((stem[si][0], y0), (stem[si][0] + np.cos(a) * L * 0.95, y0 + np.sin(a) * L * 0.95 + 0.0011 * L * L), 1.6, (0.4, 0.42, 0.24))
    for i in range(59):
        k.line(stem[i], stem[i + 1], 3.6 * (1 - i / 70), (0.4, 0.34, 0.2))
    return k.done()


def twigs():
    """A bare branch: grey twigs forking."""
    r = np.random.default_rng(840)
    k = Card(256, 512)

    def grow(p, a, L, w, d):
        q = p
        for j in range(5):
            a += r.uniform(-0.2, 0.2)
            n2 = (q[0] + np.cos(a) * L / 5, q[1] + np.sin(a) * L / 5)
            if not (6 < n2[0] < 250 and 6 < n2[1]):
                return
            v = r.uniform(0.8, 1.15)
            k.line(q, n2, w, (0.5 * v, 0.44 * v, 0.39 * v))
            q = n2
            w *= 0.86
            if d > 0 and j > 0:
                for s in (-1, 1):
                    if r.random() < 0.72:
                        grow(q, a + s * r.uniform(0.35, 0.85), L * r.uniform(0.4, 0.62), max(w * 0.62, 2.0), d - 1)
    grow((128, 508), -np.pi / 2, 440, 9.0, 3)
    return k.done()


def leaves():
    a = np.zeros((1024, 1024, 4))
    a[0:512, 0:512] = bough()
    a[0:512, 512:1024] = cluster()
    a[512:1024, 0:512] = laurel()
    a[512:1024, 512:768] = frond()
    a[512:1024, 768:1024] = twigs()
    for x, y, w in ((0, 0, 512), (512, 0, 512), (0, 512, 512), (512, 512, 256), (768, 512, 256)):   # clear edges: nothing leaks between cards
        for e in (0, 1, 2, 3):
            a[y + e, x:x + w, 3] = 0
            a[y:y + 512, x + e, 3] = 0
            a[y:y + 512, x + w - 1 - e, 3] = 0
    write("leaves", a)
    print("leaves     covered", [round(float(a[y:y + 512, x:x + w, 3].mean()), 2) for x, y, w in ((0, 0, 512), (512, 0, 512), (0, 512, 512), (512, 512, 256), (768, 512, 256))])


if __name__ == "__main__":
    todo = sys.argv[1:] or ["bark_pine", "bark_oak", "litter", "soil", "rock", "boards", "shingles", "masonry", "leaves"]
    os.makedirs(OUT, exist_ok=True)
    for t in todo:
        globals()[t]()
