"""Digital clay for the monsters: shapes that melt into each other (signed distance fields), turned into
light meshes with their own shading painted in. Needs Python 3 with numpy and scipy; the game itself
doesn't use this file, only the finished meshes in art/monsters/ (see bake.sh).

A Clay is a list of steps: add a shape, cut one away, or crease and roughen the surface. x is the creature's
side to side, y up, z the way it faces. Shapes marked sym appear on both sides. `mesh()` finds the surface,
thins it to `tris` triangles (keeping more where `keep` says so) and paints every corner: its colour, darker
in hollows and folds and lighter on ridges (a flashlight comes from your eyes, so without that a face looks
flat), how wet it is, and how long the fur grows there."""
import numpy as np
from scipy import sparse
from scipy.sparse.csgraph import connected_components

_rng = np.random.default_rng(7)
_LAT = _rng.random((64, 64, 64)).astype(np.float32)


def v(*a):
    return np.array(a, dtype=np.float64)


def noise(P):
    """Smooth value noise, about -1..1, one bump a unit."""
    q = np.floor(P).astype(np.int64)
    f = P - q
    f = f * f * (3 - 2 * f)
    out = 0
    for dx in (0, 1):
        wx = f[:, 0] if dx else 1 - f[:, 0]
        for dy in (0, 1):
            wy = f[:, 1] if dy else 1 - f[:, 1]
            for dz in (0, 1):
                wz = f[:, 2] if dz else 1 - f[:, 2]
                out = out + wx * wy * wz * _LAT[(q[:, 0] + dx) & 63, (q[:, 1] + dy) & 63, (q[:, 2] + dz) & 63]
    return out * 2 - 1


def fbm(P, octaves=3):
    s, a = 0, 0.5
    for i in range(octaves):
        s = s + a * noise(P * 2.0 ** i + 17.3 * i)
        a *= 0.5
    return s


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def rot(deg):
    """A turn of (x, y, z) degrees: what it does to a shape, applied x first, then y, then z."""
    a, b, c = np.radians(np.asarray(deg, dtype=float))
    X = np.array([[1, 0, 0], [0, np.cos(a), -np.sin(a)], [0, np.sin(a), np.cos(a)]])
    Y = np.array([[np.cos(b), 0, np.sin(b)], [0, 1, 0], [-np.sin(b), 0, np.cos(b)]])
    Z = np.array([[np.cos(c), -np.sin(c), 0], [np.sin(c), np.cos(c), 0], [0, 0, 1]])
    return Z @ Y @ X


# ---- shapes: each returns a function of points -> distance to its surface (less than 0 inside)
def ell(c, r, turn=(0, 0, 0)):
    c, r, R = v(*c), v(*r) if np.ndim(r) else v(r, r, r), rot(turn)

    def f(P):
        q = (P - c) @ R
        k0 = np.linalg.norm(q / r, axis=1)
        k1 = np.linalg.norm(q / (r * r), axis=1)
        return k0 * (k0 - 1) / np.maximum(k1, 1e-9)
    return f


def tube(pts, rad, flat=(1, 1, 1), turn=(0, 0, 0)):
    """A bent sausage through `pts` with a radius at each; `flat` squashes it (e.g. (1, 1, .5): half as deep)."""
    A = np.asarray(pts, dtype=float).reshape(-1, 3)
    R0 = np.asarray(rad, dtype=float)
    # smooth the path (Catmull-Rom)
    out, rr = [], []
    n = len(A)
    for i in range(n - 1):
        p0, p1, p2, p3 = A[max(i - 1, 0)], A[i], A[i + 1], A[min(i + 2, n - 1)]
        for t in ((0, .33, .67) if n > 2 else (0,)):
            out.append(.5 * (2 * p1 + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t + (3 * p1 - p0 - 3 * p2 + p3) * t ** 3))
            rr.append(R0[i] + (R0[i + 1] - R0[i]) * t)
    out.append(A[-1])
    rr.append(R0[-1])
    S = np.asarray(flat, dtype=float)
    A, R0, T = np.array(out), np.array(rr), rot(turn)

    def f(P):
        best = np.full(len(P), 1e9)
        for i in range(len(A) - 1):
            a, b = A[i], A[i + 1]
            ab = b - a
            t = np.clip(((P - a) @ ab) / max(ab @ ab, 1e-12), 0, 1)
            q = (P - a - t[:, None] * ab) @ T / S
            best = np.minimum(best, (np.linalg.norm(q, axis=1) - (R0[i] + (R0[i + 1] - R0[i]) * t)) * S.min() ** .5)
        return best
    return f


def slab(c, half, r=0.01, turn=(0, 0, 0)):
    c, h, R = v(*c), v(*half), rot(turn)

    def f(P):
        q = np.abs((P - c) @ R) - (h - r)
        return np.linalg.norm(np.maximum(q, 0), axis=1) + np.minimum(q.max(axis=1), 0) - r
    return f


def hexc(s):
    s = s.lstrip('#')
    return np.array([int(s[i:i + 2], 16) / 255 for i in (0, 2, 4)])


class Clay:
    def __init__(self, base, wet=0.75):
        """`base`: the colour ('#rrggbb'); `wet`: roughness of the skin (1 dry, 0.1 dripping)."""
        self.steps = []
        self.paints = []
        self.base, self.wet = hexc(base), wet
        self.furs = []
        self.fur0 = 0.0
        self.keeps = []
        self.gores = []
        self.hard = []
        self.cavity = 1.0

    # building
    def add(self, shape, k=0.02, sym=False, col=None, wet=None):
        self.steps.append(('add', shape, k, sym, None if col is None else hexc(col), wet))
        return self

    def cut(self, shape, k=0.01, sym=False, col=None, wet=None):
        self.steps.append(('cut', shape, k, sym, None if col is None else hexc(col), wet))
        return self

    def rough(self, amp, freq, octaves=3, where=None, ridge=False, stretch=(1, 1, 1)):
        """Lumps (or, with ridge, sinews and folds) of `amp` metres; `stretch` < 1 draws them out that way."""
        self.steps.append(('rough', amp, freq, octaves, where, ridge, np.array(stretch, float)))
        return self

    def relief(self, fn, amp):
        """Raised where fn(points) is above 0, by up to `amp` metres (the rings on a horn)."""
        self.steps.append(('relief', fn, amp))
        return self

    def crease(self, c, axis, n, amp, r, sym=False, wob=0.6):
        """A patch of wrinkles round `c` (radius r), `n` of them to the metre along `axis`."""
        self.steps.append(('crease', v(*c), v(*axis) / np.linalg.norm(axis), n, amp, r, sym, wob))
        return self

    def paint(self, shape, col, soft=0.02, amount=1.0, sym=False, wet=None, ragged=0.0):
        self.paints.append((shape, hexc(col), soft, amount, sym, wet, ragged))
        return self

    def fur(self, all=1.0):
        self.fur0 = all
        return self

    def furry(self, shape, length, soft=0.03, sym=False):
        self.furs.append((shape, length, soft, sym))
        return self

    def keep(self, shape, more=6.0, soft=0.03, sym=False):
        self.keeps.append((shape, more, soft, sym))
        return self

    def gore(self, shape, soft=0.02, amount=1.0, sym=False, ragged=0.5):
        """Where old blood goes (only drawn when the game's Blood setting is on)."""
        self.gores.append((shape, soft, amount, sym, ragged))
        return self

    def spike(self, base, tip, r, col='#c9bd98', root='#5b4326', bend=(0, 0, 0), flat=1.0, wet=0.3, sym=False, sides=6, rings=3, dark=0.45):
        """A tooth, a claw or a thorn: a bent cone, darker at the root. Cheap, and part of the same mesh."""
        self.hard.append((v(*base), v(*tip), r, hexc(col), hexc(root), v(*bend), flat, wet, sides, rings, dark))
        if sym:
            m = v(-1, 1, 1)
            self.hard.append((v(*base) * m, v(*tip) * m, r, hexc(col), hexc(root), v(*bend) * m, flat, wet, sides, rings, dark))
        return self

    # measuring
    @staticmethod
    def _m(P, sym):
        if not sym:
            return P
        Q = P.copy()
        Q[:, 0] = np.abs(Q[:, 0])
        return Q

    def field(self, P, colour=False):
        d = np.full(len(P), 1e3)
        C = np.tile(self.base, (len(P), 1)) if colour else None
        W = np.full(len(P), self.wet) if colour else None
        for s in self.steps:
            if s[0] in ('add', 'cut'):
                _, shape, k, sym, col, wet = s
                e = shape(self._m(P, sym))
                if s[0] == 'add':
                    h = np.clip(.5 + .5 * (d - e) / k, 0, 1)
                    d = d + (e - d) * h - k * h * (1 - h)
                else:
                    h = np.clip(.5 - .5 * (d + e) / k, 0, 1)
                    d = d + (-e - d) * h + k * h * (1 - h)
                if colour:
                    if col is not None:
                        C += (col - C) * h[:, None]
                    elif s[0] == 'add':
                        C += (self.base - C) * h[:, None]
                    if wet is not None:
                        W += (wet - W) * h
            elif s[0] == 'rough':
                _, amp, freq, octv, where, ridge, st = s
                near = np.abs(d) < amp * 4 + .02
                if near.any():
                    Q = P[near]
                    nz = fbm(Q * freq * st, octv)
                    if ridge:
                        nz = 1 - 2.4 * np.abs(nz)
                    if where is not None:
                        nz = nz * where(Q)
                    d[near] += amp * nz * (1 - smoothstep(amp * 2.5, amp * 4 + .02, np.abs(d[near])))
            elif s[0] == 'relief':
                near = np.abs(d) < .04
                if near.any():
                    d[near] -= s[2] * s[1](P[near])
            else:
                _, c, ax, n, amp, r, sym, wob = s
                Q = self._m(P, sym)
                rr = np.linalg.norm(Q - c, axis=1)
                near = (rr < r) & (np.abs(d) < .03)
                if near.any():
                    q = Q[near] - c
                    w = np.sin(2 * np.pi * n * (q @ ax) + wob * 3 * noise(Q[near] * n * .35))
                    d[near] += amp * w * (1 - smoothstep(r * .45, r, rr[near]))
        return (d, C, W) if colour else d

    def grad(self, P, e=0.0015):
        G = np.zeros_like(P)
        for a in range(3):
            o = np.zeros(3)
            o[a] = e
            G[:, a] = self.field(P + o) - self.field(P - o)
        return G / np.maximum(np.linalg.norm(G, axis=1, keepdims=True), 1e-12), G / (2 * e)

    # meshing
    def mesh(self, lo, hi, step, tris, clip=None):
        lo, hi = v(*lo), v(*hi)
        B = 4
        nb = np.ceil((hi - lo) / (step * B)).astype(int)
        n = nb * B
        cen = [lo[a] + (np.arange(nb[a]) + .5) * B * step for a in range(3)]
        X = np.stack(np.meshgrid(*cen, indexing='ij'), -1).reshape(-1, 3)
        dc = self.field(X)
        near = np.abs(dc) < step * B * 1.7 + .012
        F = np.repeat(np.repeat(np.repeat(np.sign(dc).reshape(nb), B, 0), B, 1), B, 2).astype(np.float32)
        bi = np.stack(np.unravel_index(np.nonzero(near)[0], nb), -1) * B
        off = np.stack(np.meshgrid(*[np.arange(B)] * 3, indexing='ij'), -1).reshape(-1, 3)
        I = (bi[:, None] + off[None]).reshape(-1, 3)
        for q in range(0, len(I), 400000):
            J = I[q:q + 400000]
            F[J[:, 0], J[:, 1], J[:, 2]] = self.field(lo + J * step)
        F[0], F[-1], F[:, 0], F[:, -1], F[:, :, 0], F[:, :, -1] = 1, 1, 1, 1, 1, 1
        V, T = _nets(F, lo, step)
        for _ in range(2):
            u, g = self.grad(V)
            d = self.field(V)
            V = V - u * np.clip(d / np.maximum(np.linalg.norm(g, axis=1), .3), -step * .6, step * .6)[:, None]
        V, T = _biggest(V, T)
        # a claw or a tooth whose clay was cut off by the box, or too thin for the grid, would float in the air
        # (a barb may grow from another spike, as on the mothman's feelers)
        def rooted(h):
            deep = max(0., -float(self.field(h[0][None])[0]))   # (well inside the flesh is fine, if that flesh is there)
            if np.min(np.linalg.norm(V - h[0], axis=1)) < h[2] * 2.5 + step * 2 + deep * 1.5:
                return True
            for g in self.hard:
                if g is not h:
                    u = g[1] - g[0]
                    k = np.clip(np.dot(h[0] - g[0], u) / max(np.dot(u, u), 1e-9), 0, 1)
                    if np.linalg.norm(g[0] + u * k - h[0]) < g[2] + h[2] + step * 2:
                        return True
            return False
        self.loose = [h[0] for h in self.hard if not rooted(h)]
        W = np.ones(len(V))
        for shape, more, soft, sym in self.keeps:
            W = np.maximum(W, 1 + (more - 1) * (1 - smoothstep(0, soft, shape(self._m(V, sym)))))
        V, T = _thin(V, T, tris, W)
        N, _ = self.grad(V, max(.0015, step * .5))
        fn = np.cross(V[T[:, 1]] - V[T[:, 0]], V[T[:, 2]] - V[T[:, 0]])
        # a corner's shading mustn't fight the faces round it (thin edges)
        vn = np.zeros_like(V)
        for a in range(3):
            np.add.at(vn, T[:, a], fn)
        vn /= np.maximum(np.linalg.norm(vn, axis=1, keepdims=True), 1e-12)
        bad = (N * vn).sum(1) < .3
        N[bad] = vn[bad]
        d, C, R = self.field(V, True)
        for shape, col, soft, amount, sym, wet, ragged in self.paints:
            Q = self._m(V, sym)
            e = shape(Q)
            if ragged:
                e = e + ragged * fbm(V * 30, 3) * 2
            h = (1 - smoothstep(0, soft, e)) * amount
            C += (col - C) * h[:, None]
            if wet is not None:
                R += (wet - R) * h
        # light and shade: how open the surface is, near and wide
        ao = np.zeros(len(V))
        for t, w in ((.006, .3), (.014, .3), (.03, .25), (.06, .15)):
            ao += w * np.clip(1 - self.field(V + N * t) / t, 0, 1.3)
        curv = np.zeros(len(V))
        e = .007
        for s in (v(1, 0, 0), v(0, 1, 0), v(0, 0, 1)):
            curv += self.field(V + s * e) + self.field(V - s * e) - 2 * d
        curv = np.clip(curv / e * .8, -1, 1)
        shade = np.clip(1 - 1.05 * self.cavity * ao, .06, 1) * (1 + .35 * self.cavity * curv)
        mot = 1 + .16 * fbm(V * 22, 3) + .1 * fbm(V * 6 + 5, 2)
        C = np.clip(C * (shade * mot)[:, None], 0, 1)
        fl = np.full(len(V), float(self.fur0))
        for shape, length, soft, sym in self.furs:
            h = 1 - smoothstep(-soft * .5, soft * .5, shape(self._m(V, sym)) + .25 * soft * fbm(V * 25, 2))
            fl += (length - fl) * h
        gr = np.zeros(len(V))
        for shape, soft, amount, sym, ragged in self.gores:
            e = shape(self._m(V, sym)) + ragged * soft * 2 * fbm(V * 40, 3)
            gr = np.maximum(gr, (1 - smoothstep(0, soft, e)) * amount)
        col = np.column_stack([C, np.clip(R, .05, 1)])
        for h in self.hard:
            v2, n2, c2, g2, t2 = _cone(*h)
            T = np.concatenate([T, t2 + len(V)])
            V, N, col = np.concatenate([V, v2]), np.concatenate([N, n2]), np.concatenate([col, c2])
            fl, gr = np.r_[fl, np.zeros(len(v2))], np.r_[gr, g2 * (1.0 if self.gores else 0.0)]
        return V, N, col, np.column_stack([fl, gr]), _sorted(V, T)


def _cone(a, b, r, col, root, bend, flat, wet, sides, rings, dark):
    ax = b - a
    L = np.linalg.norm(ax)
    ax = ax / L
    ref = v(1, 0, 0) if abs(ax[0]) < .8 else v(0, 0, 1)
    s = np.cross(ax, ref)
    s /= np.linalg.norm(s)
    u = np.cross(s, ax)
    V, N, C, G, T = [], [], [], [], []
    for i in range(rings + 1):
        t = i / rings
        rr = r * (1 - t) ** .62 if i < rings else 0
        cen = a + ax * L * t + bend * np.sin(np.pi * t)
        for j in range(sides):
            an = 2 * np.pi * j / sides
            o = s * np.cos(an) + u * np.sin(an) * flat
            V.append(cen + o * rr)
            n = o + ax * (r / L) * (.6 + t)
            N.append(n / np.linalg.norm(n))
            C.append(np.r_[(root + (col - root) * min(1, t * 1.8)) * (dark + (1 - dark) * min(1, t * 2.2)), wet])
            G.append(max(0, .8 - t))
    for i in range(rings):
        for j in range(sides):
            p, q = i * sides + j, i * sides + (j + 1) % sides
            T += [(p, q, p + sides)] + ([(q, q + sides, p + sides)] if i < rings - 1 else [])
    V, T = np.array(V), np.array(T)
    f = np.cross(V[T[0, 1]] - V[T[0, 0]], V[T[0, 2]] - V[T[0, 0]])
    if f @ np.array(N[0]) < 0:
        T = T[:, ::-1]
    return V, np.array(N), np.array(C), np.array(G), T


def _nets(F, lo, step):
    S = F < 0
    n = F.shape
    c = [slice(0, -1), slice(1, None)]
    cnt = np.zeros([k - 1 for k in n], dtype=np.int32)
    pos = np.zeros([k - 1 for k in n] + [3])
    for a in range(3):
        b1, b2 = [q for q in range(3) if q != a]
        for u in (0, 1):
            for w in (0, 1):
                s0, s1 = [None] * 3, [None] * 3
                s0[a], s1[a] = c[0], c[1]
                s0[b1] = s1[b1] = c[u]
                s0[b2] = s1[b2] = c[w]
                f0, f1 = F[tuple(s0)], F[tuple(s1)]
                x = (f0 < 0) != (f1 < 0)
                t = np.where(x, f0 / np.where(x, f0 - f1, 1), 0)
                cnt += x
                pos[..., a] += t
                pos[..., b1] += x * u
                pos[..., b2] += x * w
    has = cnt > 0
    ids = np.full(cnt.shape, -1)
    ids[has] = np.arange(has.sum())
    G = np.stack(np.nonzero(has), -1)
    V = lo + (G + pos[has] / cnt[has][:, None]) * step
    T = []
    for a in range(3):
        b1, b2 = (a + 1) % 3, (a + 2) % 3
        s0, s1 = [slice(1, -1)] * 3, [slice(1, -1)] * 3
        s0[a], s1[a] = slice(0, -1), slice(1, None)
        x0, x1 = S[tuple(s0)], S[tuple(s1)]
        for sg in (0, 1):
            m = (x0 & ~x1) if sg == 0 else (~x0 & x1)
            E = np.stack(np.nonzero(m), -1)
            E[:, b1] += 1
            E[:, b2] += 1

            def at(i, j):
                q = E.copy()
                q[:, b1] -= 1 - i
                q[:, b2] -= 1 - j
                return ids[q[:, 0], q[:, 1], q[:, 2]]
            A, B_, C_, D = at(0, 0), at(1, 0), at(1, 1), at(0, 1)
            if sg == 0:
                T += [np.stack([A, B_, C_], 1), np.stack([A, C_, D], 1)]
            else:
                T += [np.stack([A, C_, B_], 1), np.stack([A, D, C_], 1)]
    return V, np.concatenate(T)


def _pack(V, T, *more):
    u, inv = np.unique(T, return_inverse=True)
    return (V[u], inv.reshape(-1, 3)) + tuple(m[u] for m in more)


def _biggest(V, T):
    g = sparse.coo_matrix((np.ones(len(T) * 2), (np.r_[T[:, 0], T[:, 1]], np.r_[T[:, 1], T[:, 2]])), shape=(len(V),) * 2)
    _, lab = connected_components(g, False)
    cnt = np.bincount(lab[T[:, 0]])
    return _pack(V, T[cnt[lab[T[:, 0]]] > cnt.max() * .02])


def _thin(V, T, want, W):
    """Edge collapse by quadric error, many separate edges a round."""
    V = V.copy()

    def quad(V, T, w):
        nn = np.cross(V[T[:, 1]] - V[T[:, 0]], V[T[:, 2]] - V[T[:, 0]])
        ar = np.linalg.norm(nn, axis=1)
        nn = nn / np.maximum(ar, 1e-14)[:, None]
        p = np.column_stack([nn, -(nn * V[T[:, 0]]).sum(1)])
        K = p[:, :, None] * p[:, None, :] * ar[:, None, None]
        Q = np.zeros((len(V), 4, 4))
        for a in range(3):
            np.add.at(Q, T[:, a], K)
        return Q * w[:, None, None]
    Q = quad(V, T, W)
    pen = np.ones(len(V))   # corners whose collapse was turned down wait a while
    idle = 0
    for it in range(500):
        if len(T) <= want:
            break
        nv = len(V)
        E = np.sort(np.concatenate([T[:, [0, 1]], T[:, [1, 2]], T[:, [2, 0]]]), 1)
        E = np.unique(E[:, 0].astype(np.int64) * nv + E[:, 1])
        a, b = E // nv, E % nv
        q = Q[a] + Q[b]
        L = np.linalg.norm(V[a] - V[b], axis=1)
        M = q[:, :3, :3] + np.eye(3)[None] * (1e-3 * np.trace(q[:, :3, :3], axis1=1, axis2=2) + 1e-14)[:, None, None]
        mid = (V[a] + V[b]) * .5
        rhs = -(q[:, :3, 3] + (q[:, :3, :3] @ mid[:, :, None])[:, :, 0])
        dv = np.linalg.solve(M, rhs[:, :, None])[:, :, 0]
        ln = np.linalg.norm(dv, axis=1)
        dv *= np.minimum(1, .7 * L / np.maximum(ln, 1e-12))[:, None]
        p = mid + dv
        ph = np.column_stack([p, np.ones(len(p))])
        cost = np.einsum('ij,ijk,ik->i', ph, q, ph) + 1e-7 * L ** 2 * np.maximum(W[a], W[b]) * L ** 2
        cost = (np.maximum(cost, 0) + 1e-16) * (pen[a] + pen[b])
        order = np.argsort(cost)
        rank = np.empty(len(E), int)
        rank[order] = np.arange(len(E))
        rv = np.full(nv, len(E))
        np.minimum.at(rv, a, rank)
        np.minimum.at(rv, b, rank)
        r2 = rv.copy()
        np.minimum.at(r2, a, rv[b])
        np.minimum.at(r2, b, rv[a])
        ok = (rank == r2[a]) & (rank == r2[b]) & (rank < max(len(E) * .5, 50))
        A = sparse.coo_matrix((np.ones(len(E) * 2, np.int32), (np.r_[a, b], np.r_[b, a])), shape=(nv, nv)).tocsr()
        s = np.nonzero(ok)[0]
        common = np.asarray(A[a[s]].multiply(A[b[s]]).sum(1)).ravel()
        no = s[common != 2]
        s = s[common == 2]
        s = s[np.argsort(rank[s])][:max(1, (len(T) - want + 1) // 2)]
        for _ in range(6):   # drop the ones that would fold a face over
            NV = V.copy()
            NV[a[s]] = p[s]
            NV[b[s]] = p[s]
            n0 = np.cross(V[T[:, 1]] - V[T[:, 0]], V[T[:, 2]] - V[T[:, 0]])
            n1 = np.cross(NV[T[:, 1]] - NV[T[:, 0]], NV[T[:, 2]] - NV[T[:, 0]])
            gone = np.zeros(nv, bool)
            own = np.full(nv, -1)
            own[a[s]] = own[b[s]] = s
            tri = own[T]
            dead = ((tri[:, 0] == tri[:, 1]) & (tri[:, 0] >= 0)) | ((tri[:, 1] == tri[:, 2]) & (tri[:, 1] >= 0)) | ((tri[:, 2] == tri[:, 0]) & (tri[:, 0] >= 0))
            flip = ~dead & ((n0 * n1).sum(1) < .25 * np.linalg.norm(n0, axis=1) * np.linalg.norm(n1, axis=1))
            if not flip.any():
                break
            badc = np.unique(tri[flip])
            no = np.r_[no, s[np.isin(s, badc)]]
            s = s[~np.isin(s, badc)]
            if len(s) == 0:
                break
        pen = 1 + (pen - 1) * .97
        pen[a[no]] *= 30
        pen[b[no]] *= 30
        if len(s) == 0:
            idle += 1
            if idle > 25:
                break
            continue
        idle = 0
        m = np.arange(nv)
        m[b[s]] = a[s]
        V[a[s]] = p[s]
        Q[a[s]] = q[s]
        W[a[s]] = np.maximum(W[a[s]], W[b[s]])
        T = m[T]
        T = T[(T[:, 0] != T[:, 1]) & (T[:, 1] != T[:, 2]) & (T[:, 2] != T[:, 0])]
        V, T, Q, W, pen = _pack(V, T, Q, W, pen)
    return V, T


def _sorted(V, T):
    """Triangles near each other in space next to each other in the list (shots test them in bunches)."""
    c = V[T].mean(1)
    q = ((c - c.min(0)) / max(np.ptp(c, axis=0).max(), 1e-9) * 63).astype(int)
    k = np.zeros(len(T), int)
    for bit in range(6):
        for a in range(3):
            k |= ((q[:, a] >> bit) & 1) << (3 * bit + a)
    return T[np.argsort(k, kind='stable')]


def save(path, m):
    V, N, C, fl, T = m
    with open(path, 'wb') as f:
        f.write(np.array([len(V), len(T)], '<i4').tobytes())
        for x in (V, N, C, fl):
            f.write(np.asarray(x, '<f4').tobytes())
        f.write(np.asarray(T[:, ::-1], '<i4').tobytes())   # (Godot's front faces go the other way round)
