"""Makes everybody (folk.py) for the game: shaped, dressed, dyed and tied to the game's joints.
    bake.py OUT [names...]     then pack.gd turns OUT into art/people/*.res   (see bake.sh)"""
import json
import os
import sys
import multiprocessing as mp
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import mh  # noqa: E402
import dress  # noqa: E402
import rig  # noqa: E402
import outfits  # noqa: E402
from folk import FOLK  # noqa: E402

TURN = np.array([-1.0, 1.0, -1.0])      # people in the game face -z
# how a face moves: each is a push for every corner of the head
MOVES = {'blink': ['eye-left-closure', 'eye-right-closure'], 'open': ['mouth-open'], 'smile': ['mouth-corner-puller'], 'brows': ['eyebrows-left-up', 'eyebrows-right-up']}
SIZE = 1.055                            # the game's doors and guns fit people a touch taller


def surface(f, name, V, N, uv, T, W, tex, shapes=(), tang=False, col=None):
    """One piece of a person, straight into the file. Where a limb could be torn off (death_scene.gd) the corners are
    doubled, and a second set of weights ties each triangle to its own limb alone."""
    cut = not name.startswith('eye')
    if cut:
        GW = np.stack([W[:, [rig.BONES.index(b) for b in g]].sum(1) for g in LIMBS], 1)
        tg = GW[T].sum(1).argmax(1)
        key = T.ravel().astype(np.int64) * 16 + np.repeat(tg, 3)
        u, inv = np.unique(key, return_inverse=True)
        vi, vg = u // 16, u % 16
        V, N, uv, W, T = V[vi], N[vi], np.asarray(uv)[vi], W[vi], inv.reshape(-1, 3)
        shapes = [q[vi] for q in shapes]
        col = None if col is None else col[vi]
        R = np.zeros_like(W)
        for g, names in enumerate(LIMBS):
            k = [rig.BONES.index(b) for b in names]
            m = vg == g
            sub = W[m][:, k]
            sub[sub.sum(1) < 1e-4, 0] = 1
            block = np.zeros((m.sum(), W.shape[1]))
            block[:, k] = sub / sub.sum(1, keepdims=True)
            R[m] = block
        RI, RX = rig.top4(R)
    I, X = rig.top4(W)
    head = dict(name=name, corners=len(V), tris=len(T), tex=tex, shapes=len(shapes), tang=tang, col=col is not None, cut=cut)
    h = json.dumps(head).encode()
    np.array([len(h)], '<i4').tofile(f)
    f.write(h)
    (V * TURN).astype('<f4').tofile(f)
    (N * TURN).astype('<f4').tofile(f)
    np.asarray(uv, '<f4').tofile(f)
    I.astype('<i4').tofile(f)
    X.astype('<f4').tofile(f)
    T.astype('<i4').tofile(f)
    if col is not None:
        np.asarray(col, '<f4').tofile(f)
    for P in shapes:
        (P * TURN).astype('<f4').tofile(f)
    if cut:
        RI.astype(np.uint8).tofile(f)
        (np.clip(RX, 0, 1) * 255 + .5).astype(np.uint8).tofile(f)


# what can come off, and what it takes with it (the first one is what stays)
LIMBS = [['chest', 'hips', 'neck'], ['arm_l', 'fore_l', 'hand_l'], ['arm_r', 'fore_r', 'hand_r'], ['thigh_l', 'calf_l'], ['thigh_r', 'calf_r'], ['head']]


def pic(out, a, name, size):
    path = '%s/%s.pic' % (out, name)
    if os.path.exists(path):
        return name
    im = Image.open(a).convert('RGBA') if isinstance(a, str) else Image.fromarray((np.clip(a, 0, 1) * 255 + .5).astype(np.uint8), 'RGBA')
    im.thumbnail((size, size), Image.LANCZOS)
    tmp = path + '.%d' % os.getpid()
    with open(tmp, 'wb') as f:
        np.array([im.width, im.height], '<i4').tofile(f)
        np.asarray(im).tofile(f)
    os.replace(tmp, path)
    return name


def beard(f, V, S, UV, W0, nrm, moved, lift, p):
    """A beard: the skin of the jaw again, for the game to grow hairs on in layers (folk.gd). Its corners say how
    thick the beard is there and how much longer it hangs (the chin)."""
    eye = (mh.joint(V, 'joint-l-eye') + mh.joint(V, 'joint-r-eye')) / 2
    D = np.linalg.norm(mh.expression(V, 'mouth-open'), axis=1)
    lip = np.nonzero((D > D.max() * .55) & (np.abs(V[:, 0]) < .004) & (V[:, 2] > eye[2] - .02))[0]      # what drops when the mouth opens
    m = np.array([0, V[lip][:, 1].max(), V[lip][:, 2].max()])                                       # ...starts at the lower lip
    u = eye[1] - m[1]                                      # eyes to mouth: the size of a face
    x, y, z = np.abs(V[:, 0]) / u, (V[:, 1] - m[1]) / u, (V[:, 2] - m[2]) / u
    st = lambda a, b, t: np.clip((t - a) / (b - a), 0, 1) ** 2 * (3 - 2 * np.clip((t - a) / (b - a), 0, 1))
    side = np.clip((x - .42) / .5, 0, 1)
    top = st(.16 + .75 * side, -.02 + .55 * side, y)                       # along the jaw, up in front of the ears
    low = st(-1.12, -.86, y)
    back = st(-1.5, -1.2, z)
    lips = 1 - np.exp(-((x / .43) ** 4 + ((y - .02) / .135) ** 2))
    must = np.exp(-((y - .235) / .085) ** 2) * st(.62, .42, x) * st(-.5, -.15, z)
    k = np.clip(np.maximum(top * low * back * lips, must), 0, 1)
    k = k * (W0[:, rig.BONES.index('head')] + W0[:, rig.BONES.index('neck')] > .5)
    chin = st(-.2, -.7, y) * st(.7, .15, x)
    _, _, F, FT, G = mh.base()
    keep = [i for i in range(len(F)) if G[i] == 'body' and max(k[q] for q in F[i]) > .04]
    A, B = dress.tris([F[i] for i in keep], [FT[i] for i in keep])
    Q, _, uv, T, ex = dress.weld(S, UV, A, B, [W0, nrm, k, chin] + [moved[q] + lift for q in MOVES])
    surface(f, 'beard', Q, ex[1], uv, T, ex[0], '', ex[4:], False, np.column_stack([ex[2], ex[3], np.zeros(len(Q)), np.ones(len(Q))]))


def one(job):
    who, out = job
    p = FOLK[who]
    V = mh.shape(**p['body'])
    body = sorted({i for f, g in zip(mh.base()[2], mh.base()[4]) if g == 'body' for i in f})
    V = (V - [0, V[body][:, 1].min(), 0]) * SIZE
    W0 = rig.weights()
    pose, J = rig.stand(V)
    wear = [p['wear']] + ([p['shoes']] if p['shoes'] else [])
    G = [dress.garment('clothes', w) for w in wear]
    moved = {}
    for m, units in MOVES.items():
        D = np.zeros_like(V)
        for u in units:
            D += mh.expression(V, u) * SIZE
        moved[m] = pose(V + D, W0)
    # the soles stand on the ground
    S = pose(V, W0)
    low = min([S[body][:, 1].min()] + [pose(dress.fit(g, V), dress.weights_of(g, W0))[:, 1].min() for g in G])
    lift = np.array([0, -low, 0])
    JJ = {k: ((v + lift) * TURN).tolist() for k, v in J.items()}
    eyes = {s: ((mh.joint(V, 'joint-%s-eye' % s) + lift) * TURN).tolist() for s in 'lr'}      # (their left)
    top = float(S[body][:, 1].max() + lift[1])
    with open('%s/pp_%s.who' % (out, who), 'wb') as f:
        A, B, UV = dress.skin(V, set().union(*[g['hide'] for g in G]))
        d = dress.ASSETS + '/skins/' + p['skin']
        png = [q for q in sorted(os.listdir(d)) if q.endswith('.png')][0]
        # only the head moves by itself: the rest of the skin (hands, a neck, bare arms) goes with the clothes
        hw = (W0[:, rig.BONES.index('head')] + W0[:, rig.BONES.index('neck')])[A].mean(1) > .02
        nrm = dress.normals(S, dress.tris([q for q, g in zip(mh.base()[2], mh.base()[4]) if g == 'body'], [q for q, g in zip(mh.base()[3], mh.base()[4]) if g == 'body'])[0])
        sk = pic(out, d + '/' + png, 'sk_' + p['skin'], 1024)
        Q, N, uv, T, ex = dress.weld(S + lift, UV, A[hw], B[hw], [W0, nrm] + [moved[m] + lift for m in MOVES])
        surface(f, 'skin', Q, ex[1], uv, T, ex[0], sk, ex[2:])
        Q, N, uv, T, ex = dress.weld(S + lift, UV, A[~hw], B[~hw], [W0, nrm])
        surface(f, 'hands', Q, ex[1], uv, T, ex[0], sk)
        if p.get('beard'):
            beard(f, V, S + lift, UV, W0, nrm, moved, lift, p)
        for name, kind, g in (('brow', 'eyebrows', p['brow']), ('lash', 'eyelashes', 'eyelashes01')):
            g = dress.garment(kind, g)
            w = dress.weights_of(g, W0)
            A, B = dress.tris(g['F'], g['FT'])
            shp = []
            for m, units in MOVES.items():
                D = np.zeros_like(V)
                for u in units:
                    D += mh.expression(V, u) * SIZE
                shp.append(pose(dress.fit(g, V + D), w) + lift)
            Q, N, uv, T, ex = dress.weld(pose(dress.fit(g, V), w) + lift, g['uv'], A, B, [w] + shp)
            surface(f, name, Q, N, uv, T, ex[0], pic(out, g['tex']['diffuse'], ('br_' if name == 'brow' else 'la_') + os.path.basename(g['folder']), 256), ex[1:])
        g = dress.garment('eyes', 'high-poly')
        E_ = pose(dress.fit(g, V), dress.weights_of(g, W0)) + lift
        A, B = dress.tris(g['F'], g['FT'])
        for s, side in (('l', 1), ('r', -1)):
            keep = (E_[A][:, :, 0].mean(1) * side) > 0
            Q, N, uv, T, ex = dress.weld(E_, g['uv'], A[keep], B[keep], [dress.weights_of(g, W0)])
            c = np.array(eyes[s]) * TURN
            surface(f, 'eye_' + s, Q - c, N, uv, T, ex[0], pic(out, '%s/eyes/materials/%s_eye.png' % (dress.ASSETS, p['eye']), 'ey_' + p['eye'], 256))
        g = dress.garment('hair', p['hair'])
        w = dress.weights_of(g, W0)
        A, B = dress.tris(g['F'], g['FT'])
        hp = pose(dress.fit(g, V), w) + lift
        if p.get('hat'):      # nothing sticks through a hat
            ey = (eyes['l'][1] + eyes['r'][1]) / 2
            ez = -(eyes['l'][2] + eyes['r'][2]) / 2
            under = hp[:, 1] < ey + (.05 if p['hat'] == 'sheriff' else .036 if p['hat'] != 'fur' else .03) - .12 * (hp[:, 2] - ez + .09)
            keep = under[A].any(1)
            A, B = A[keep], B[keep]
        Q, N, uv, T, ex = dress.weld(hp, g['uv'], A, B, [w])
        surface(f, 'hair', Q, N, uv, T, ex[0], pic(out, outfits.hair(g['tex']['diffuse'], p['hcol']), 'ha_%s_%s' % (p['hair'], p['hcol'].strip('#')), 512))
        if p.get('hat') == 'sheriff':      # a felt hat with a wide, flat ranger's brim
            g = dress.garment('clothes', 'fedora01')
            w = np.zeros((len(g['map']), len(rig.BONES)))
            w[:, rig.BONES.index('head')] = 1
            H = dress.fit(g, V) @ np.eye(3)
            H = pose(H, w) + lift
            c = np.array([0, 0, (H[:, 2].min() + H[:, 2].max()) / 2])
            r = np.hypot(H[:, 0], H[:, 2] - c[2])
            rim = np.clip((r - .098) / .04, 0, 1)
            H[:, [0, 2]] = c[[0, 2]] + (H[:, [0, 2]] - c[[0, 2]]) * (1 + .42 * rim)[:, None]
            flat = np.median(H[rim > .8][:, 1])
            H[:, 1] += (flat - H[:, 1]) * .75 * rim + .018 * np.clip(np.abs(H[:, 0]) / .17, 0, 1) ** 2 * rim      # flat, a little up at the sides
            H[:, 1] += .012 * np.clip((H[:, 1] - flat - .05) / .06, 0, 1)
            A, B = dress.tris(g['F'], g['FT'])
            Q, N, uv, T, ex = dress.weld(H, g['uv'], A, B, [w])
            surface(f, 'hat', Q, N, uv, T, ex[0], pic(out, outfits.felt(g['tex']['diffuse'], '#9a7a4e'), 'hat_ranger', 256))
        for i, g in enumerate(G):
            w = dress.weights_of(g, W0)
            A, B = dress.tris(g['F'], g['FT'])
            Q, N, uv, T, ex = dress.weld(pose(dress.fit(g, V), w) + lift, g['uv'], A, B, [w])
            n = g['tex'].get('normalmap')
            if i == 0:
                tex = pic(out, outfits.dye(p['wear'], **p['dye']), 'we_' + who, 768)
                if n:
                    pic(out, n, 'wn_' + p['wear'], 512)
            else:
                tex = pic(out, g['tex']['diffuse'], 'sh_' + p['shoes'], 512)
            surface(f, 'wear' if i == 0 else 'shoes', Q, N, uv, T, ex[0], tex, (), bool(n) and i == 0)
    keep = {k: p[k] for k in ('hat', 'cap', 'badge', 'beard', 'beard_len', 'stubble', 'tan', 'granny', 'hcol', 'age') if k in p}
    keep.update(joints=JJ, eyes=eyes, top=top, bones=rig.BONES, normal='wn_' + p['wear'], girl=p['body']['gender'] == 0)
    json.dump(keep, open('%s/pp_%s.json' % (out, who), 'w'))
    return who


if __name__ == '__main__':
    out = sys.argv[1]
    names = sys.argv[2:] or list(FOLK)
    with mp.get_context('spawn').Pool(min(3, len(names))) as pool:
        for w in pool.imap_unordered(one, [(n, out) for n in names]):
            print(w, 'made', flush=True)
