"""Dresses a person shaped by mh.py: skin, eyes, lashes, brows, hair, clothes and shoes (MakeHuman's CC0 assets),
each fitted to that person's own body. Only data is read."""
import functools
import os
import numpy as np
import mh

ASSETS = mh.HOME + '/assets'


@functools.lru_cache(None)
def garment(kind, name):
    """A piece of clothing (or hair, eyes...): how each corner hangs on the body, its faces, what skin it hides."""
    folder = '%s/%s/%s' % (ASSETS, kind, name)
    clo = [f for f in sorted(os.listdir(folder)) if f.endswith('.mhclo')][0]
    R = dict(scale={}, map=[], hide=set(), mat=None)
    mode = None
    for line in open(folder + '/' + clo):
        p = line.split()
        if not p or p[0].startswith('#'):
            continue
        if p[0] in ('x_scale', 'y_scale', 'z_scale'):
            R['scale'][p[0][0]] = (int(p[1]), int(p[2]), float(p[3]))
        elif p[0] == 'obj_file':
            obj = p[1]
        elif p[0] == 'material':
            R['mat'] = p[1]
        elif p[0] == 'verts':
            mode = 'verts'
        elif mode is None and len(p) in (1, 9) and p[0].isdigit() and not R['hide']:      # (shoes05 has no heading)
            mode = 'verts'
            R['map'].append((int(p[0]),) * 3 + (1., 0., 0., 0., 0., 0.) if len(p) == 1 else tuple(int(x) for x in p[:3]) + tuple(float(x) for x in p[3:9]))
        elif p[0] == 'delete_verts':
            mode = 'hide'
        elif mode == 'verts' and (p[0].lstrip('-').isdigit()):
            if len(p) == 1:
                R['map'].append((int(p[0]),) * 3 + (1., 0., 0., 0., 0., 0.))
            else:
                R['map'].append(tuple(int(x) for x in p[:3]) + tuple(float(x) for x in p[3:9]))
        elif mode == 'hide':
            i = 0
            while i < len(p):
                a = int(p[i])
                if i + 2 < len(p) and p[i + 1] == '-':
                    R['hide'].update(range(a, int(p[i + 2]) + 1))
                    i += 3
                else:
                    R['hide'].add(a)
                    i += 1
        else:
            mode = None
    UV, F, FT = [], [], []
    for line in open(folder + '/' + obj):
        p = line.split()
        if p and p[0] == 'vt':
            UV.append([float(x) for x in p[1:3]])
        elif p and p[0] == 'f':
            q = [x.split('/') for x in p[1:]]
            F.append([int(x[0]) - 1 for x in q])
            FT.append([int(x[1]) - 1 if len(x) > 1 and x[1] else 0 for x in q])
    R.update(uv=np.array(UV), F=F, FT=FT, folder=folder)
    R['map'] = np.array(R['map'], float)
    R['tex'] = texture(folder, R['mat'])
    return R


def texture(folder, mat):
    if not mat or not os.path.exists(folder + '/' + mat):
        return {}
    out = {}
    for line in open(folder + '/' + mat):
        p = line.split()
        if len(p) == 2 and p[0] in ('diffuseTexture', 'normalmapTexture', 'aomapTexture'):
            f = os.path.normpath(folder + '/' + p[1])
            if os.path.exists(f):
                out[p[0][:-7]] = f
    return out


def fit(g, V):
    """Where the garment's corners are on this body (V in metres)."""
    m, D = g['map'], V * 10
    I = m[:, :3].astype(int)
    s = np.ones(3)
    for i, ax in enumerate('xyz'):
        if ax in g['scale']:
            a, b, den = g['scale'][ax]
            s[i] = abs(D[a][i] - D[b][i]) / den
    return ((D[I] * m[:, 3:6, None]).sum(1) + m[:, 6:9] * s) * .1


def weights_of(g, W):
    I = g['map'][:, :3].astype(int)
    return (W[I] * g['map'][:, 3:6, None]).sum(1)


def tris(F, FT):
    """Faces -> triangles of (corner, picture) pairs."""
    A, B = [], []
    for f, t in zip(F, FT):
        for i in range(1, len(f) - 1):
            A.append((f[0], f[i], f[i + 1]))
            B.append((t[0], t[i], t[i + 1]))
    return np.array(A), np.array(B)


def normals(V, T):
    n = np.zeros_like(V)
    fn = np.cross(V[T[:, 1]] - V[T[:, 0]], V[T[:, 2]] - V[T[:, 0]])
    for a in range(3):
        np.add.at(n, T[:, a], fn)
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)


def weld(V, UV, A, B, extra=()):
    """One corner for each (place, picture) pair, as the engine wants. `extra`: more things per place."""
    N = normals(V, A)
    key = A.ravel().astype(np.int64) * 1000000 + B.ravel()
    u, inv = np.unique(key, return_inverse=True)
    vi, ti = u // 1000000, u % 1000000
    uv = UV[ti].copy()
    uv[:, 1] = 1 - uv[:, 1]
    return V[vi], N[vi], uv, inv.reshape(-1, 3)[:, ::-1], [e[vi] for e in extra]


def skin(V, hide=()):
    """The body itself, without what the clothes cover."""
    _, UV, F, FT, G = mh.base()
    hide = set(hide)
    keep = [i for i in range(len(F)) if G[i] == 'body' and not all(q in hide for q in F[i])]
    A, B = tris([F[i] for i in keep], [FT[i] for i in keep])
    return A, B, UV
