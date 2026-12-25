"""Reads MakeHuman's human shapes (CC0: the base body and its adjustments) and shapes a person from them. Only its
data files are read, none of its code is run. Not part of the game: see bake.sh for where the data comes from.

Space: as the game wants it, in metres, y up, with the person facing +z until the very end (bake.py turns them)."""
import functools
import gzip
import os
import numpy as np

HOME = os.environ.get('MH_DATA', os.path.expanduser('~/cryptid-tools/makehuman'))
DATA = HOME + '/addon/data'
AGES = {'baby': 0.0, 'child': .1875, 'young': .5, 'old': 1.0}


@functools.lru_cache(None)
def base():
    """Corners, picture coordinates, faces (corner, picture) and which group each belongs to."""
    V, UV, F, FT, G, name = [], [], [], [], [], ''
    for line in open(DATA + '/3dobjs/base.obj'):
        p = line.split()
        if not p:
            continue
        if p[0] == 'v':
            V.append([float(x) for x in p[1:4]])
        elif p[0] == 'vt':
            UV.append([float(x) for x in p[1:3]])
        elif p[0] == 'g':
            name = p[1]
        elif p[0] == 'f':
            q = [x.split('/') for x in p[1:]]
            F.append([int(x[0]) - 1 for x in q])
            FT.append([int(x[1]) - 1 if len(x) > 1 and x[1] else 0 for x in q])
            G.append(name)
    return np.array(V), np.array(UV), F, FT, np.array(G)


@functools.lru_cache(None)
def target(path):
    """One adjustment: which corners move, and by how much."""
    f = DATA + '/targets/' + path + '.target.gz'
    I, D = [], []
    with gzip.open(f, 'rt') as h:
        for line in h:
            p = line.split()
            if len(p) == 4 and not p[0].startswith('#'):
                I.append(int(p[0]))
                D.append([float(x) for x in p[1:]])
    return np.array(I, int), np.array(D, float).reshape(-1, 3)


def _parts(x, stops):
    """How much of each neighbouring stop: {'child': .4, 'young': .6}."""
    names = list(stops)
    at = [stops[n] for n in names]
    x = min(max(x, at[0]), at[-1])
    for i in range(len(at) - 1):
        if x <= at[i + 1]:
            t = (x - at[i]) / (at[i + 1] - at[i])
            return {names[i]: 1 - t, names[i + 1]: t}
    return {names[-1]: 1.0}


def years(y):
    """An age in years -> MakeHuman's 0..1 (1, 10, 25 and 90 years are its stops)."""
    return float(np.interp(y, [1, 10, 25, 90], [0, .1875, .5, 1.0]))


def shape(gender, age, muscle=.5, weight=.5, height=.5, prop=.5, race=None, tweaks=None):
    """gender 0 a woman .. 1 a man; age 0..1 (see years()); race {'caucasian': 1, ...}; tweaks {'nose/nose-hump-incr': .5}."""
    V = base()[0].copy()

    def put(path, w):
        if abs(w) > 1e-4:
            I, D = target(path)
            V[I] += D * w
    G = {'female': 1 - gender, 'male': gender}
    A = _parts(age, AGES)
    M = _parts(muscle, {'minmuscle': 0, 'averagemuscle': .5, 'maxmuscle': 1})
    W = _parts(weight, {'minweight': 0, 'averageweight': .5, 'maxweight': 1})
    H = _parts(height, {'minheight': 0, '': .5, 'maxheight': 1})
    P = _parts(prop, {'uncommonproportions': 0, '': .5, 'idealproportions': 1})
    race = race or {'caucasian': 1.0}
    tot = sum(race.values())
    for g, wg in G.items():
        for a, wa in A.items():
            for r, wr in race.items():
                put('macrodetails/%s-%s-%s' % (r, g, a), wg * wa * wr / tot)
            for m, wm in M.items():
                for k, wk in W.items():
                    w = wg * wa * wm * wk
                    put('macrodetails/universal-%s-%s-%s-%s' % (g, a, m, k), w)
                    for h, wh in H.items():
                        if h:
                            put('macrodetails/height/%s-%s-%s-%s-%s' % (g, a, m, k, h), w * wh)
                    for q, wq in P.items():
                        if q:
                            put('macrodetails/proportions/%s-%s-%s-%s-%s' % (g, a, m, k, q), w * wq)
    for path, w in (tweaks or {}).items():
        d, n = path.split('/', 1)
        for side in (('l-', 'r-') if os.path.exists('%s/targets/%s/l-%s.target.gz' % (DATA, d, n)) else ('',)):
            put('%s/%s%s' % (d, side, n), w)
    return V * .1


def joint(V, name):
    """The middle of a marker cube: 'joint-l-eye', 'joint-neck'..."""
    _, _, F, _, G = base()
    idx = sorted({i for f, g in zip(F, G) if g == name for i in f})
    return V[idx].mean(0)


def expression(V0, name, who='caucasian'):
    """How the face moves for one expression (a push for every corner), at the size of V0's own face."""
    I, D = target('expression/units/%s/%s' % (who, name))
    out = np.zeros_like(V0)
    out[I] = D * .1
    return out
