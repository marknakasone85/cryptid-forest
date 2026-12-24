"""The monsters' bodies, sculpted in clay.py. Each function returns {part: (clay, low corner, high corner,
cell size, triangles)}; every part is in the space of the joint that carries it in the game (scripts/game/
beasts.gd puts them together). Limbs are made once, for the creature's left (x > 0), and mirrored.
Run through bake.sh. All original shapes: nothing here is scanned, downloaded or copied."""
import sys
import os
import multiprocessing as mp
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from clay import Clay, ell, tube, slab, save, fbm, noise, smoothstep, v  # noqa: E402

BLOOD = '#3a0806'


def hand(c, w, palm=(.06, .075, .026), n=4, flen=.17, fr=.016, spread=.3, curl=1.0, claw=.05, col=None,
         claw_col='#2a221c', claw_root='#0d0a08', knuckle=1.3, thumb=True, claw_r=None, seed=1, thick=1.0):
    """A hand at the wrist `w`, hanging down (-y), palm to the back (-z) and thumb to the body (-x): with the arm
    raised in front of it, the palm faces down and the fingers hook over whatever is under them."""
    rng = np.random.default_rng(seed)
    w = v(*w)
    c.add(ell(w + v(0, -palm[1] * .85, -.004), (palm[0], palm[1], palm[2] * thick)), palm[2] * .8, col=col)
    c.add(ell(w + v(-palm[0] * .5, -palm[1] * .7, -palm[2] * .5), (palm[0] * .4, palm[1] * .6, palm[2] * .7)), palm[2] * .5, col=col)
    todo = [(2 * i / (n - 1) - 1, False) for i in range(n)] + ([(-1.25, True)] if thumb else [])
    for fx, is_thumb in todo:
        if is_thumb:
            p = w + v(-palm[0] * .8, -palm[1] * .5, -palm[2] * .3)
            L, side, a = flen * .72, -1.0, .35
        else:
            p = w + v(fx * palm[0] * .8, -palm[1] * 1.55, 0)
            L, side, a = flen * (1.04 - .14 * abs(fx - .15)) * rng.uniform(.95, 1.06), fx * spread, .02 + rng.uniform(-.08, .08)
        pts = [p]
        for j, part in enumerate((.45, .32, .23)):
            d = v(np.sin(side) * np.cos(a), -np.cos(side) * np.cos(a), -np.sin(a))
            p = p + d * L * part
            pts.append(p)
            a += curl * (.55 + .1 * j)
        rr = [fr * 1.1, fr, fr * .85, fr * .66]
        c.add(tube([pts[0] + (pts[0] - pts[1]) * .5] + pts, [fr * .9] + rr), fr * .45, col=col)
        for j in (0, 1, 2):
            c.add(ell(pts[j] + v(0, 0, fr * .12), fr * knuckle * (1 - .13 * j)), fr * .5, col=col)
        d = v(np.sin(side) * np.cos(a), -np.cos(side) * np.cos(a), -np.sin(a))
        if claw > 0:
            c.spike(pts[-1] - d * fr * .8, pts[-1] + d * claw * rng.uniform(.8, 1.15), (claw_r or fr * .72), claw_col, claw_root,
                    bend=v(0, 0, claw * .16), wet=.28)


def fangs(c, w, zf, dz, y, n, ln, r, down=True, big=(), miss=(), col='#b9a673', root='#4b2f1c', tilt=.12, seed=3, dy=0.0, jag=.35, lean=0.0):
    """A row of uneven teeth round a mouth: x from -w to w, the front at z = zf and the corners dz behind it."""
    rng = np.random.default_rng(seed)
    s = -1 if down else 1
    for i in range(n):
        if i in miss:
            continue
        t = 2 * i / (n - 1) - 1
        a = t * 1.35
        x, z = w * np.sin(a) / np.sin(1.35), zf - dz * (1 - np.cos(a)) / (1 - np.cos(1.35))
        k = big[i] if isinstance(big, dict) and i in big else rng.uniform(1 - jag, 1 + jag * .6)
        yy = y + dy * t * t
        b = v(x, yy - s * r * .5, z)
        tip = b + v(rng.uniform(-tilt, tilt) + t * .06, s, lean + rng.uniform(-tilt, tilt)) * (ln * k + r)
        c.spike(b, tip, r * (.85 + .3 * min(k, 1.6)) * rng.uniform(.85, 1.1), col, root, bend=v(0, 0, r * .4), flat=.8, wet=.22, sides=5)


# ------------------------------------------------------------------ Bigfoot
FUR, FACE = '#30211a', '#2f2622'


def bigfoot():
    out = {}
    h = Clay(FUR, .95).fur(.75)
    h.add(ell((0, .07, -.06), (.158, .175, .18)), .03)
    h.add(ell((0, .2, -.1), (.06, .1, .15)), .06)                         # the crest
    h.add(ell((0, -.13, -.13), (.17, .17, .13)), .07)                     # a neck like a bull's
    h.add(ell((0, -.0, .08), (.118, .1, .07)), .03, col=FACE)
    h.add(tube([(.06, -.045, .135), (.115, -.025, .085), (.14, .0, .0)], [.022, .03, .024]), .025, True, FACE)   # cheekbones
    h.add(tube([(0, .043, .18), (.04, .054, .182), (.09, .08, .15), (.135, .072, .08)], [.024, .03, .031, .022]), .016, True, FACE)   # a heavy, scowling brow
    h.add(ell((0, -.085, .13), (.098, .06, .1)), .03, col=FACE)           # the muzzle
    h.cut(ell((.118, -.085, .09), (.03, .035, .05)), .035, True)          # hollow cheeks
    h.add(tube([(0, .035, .17), (0, .0, .19), (0, -.026, .218)], [.016, .02, .026]), .014, col=FACE)
    h.add(ell((.034, -.032, .212), (.026, .019, .024)), .01, True, FACE)  # nostrils flared wide
    h.cut(ell((.027, -.043, .233), (.0135, .0105, .02), (25, 0, 20)), .006, True, '#060303', .3)
    h.cut(ell((.063, .014, .19), (.036, .02, .05), (0, 14, 14)), .014, True, '#120b09')   # sunken eyes
    h.add(tube([(.032, .02, .158), (.06, .035, .166), (.093, .032, .145)], [.008, .011, .008]), .006, True, '#1c1310')
    h.add(tube([(.032, .0, .156), (.062, -.006, .16), (.092, .014, .142)], [.006, .008, .006]), .006, True, '#241815')
    h.cut(ell((0, -.148, .12), (.084, .052, .12)), .014, col='#1c0506', wet=.15)                         # the open mouth
    h.cut(slab((0, -.27, .12), (.2, .12, .16), .03, (4, 0, 0)), .02, col='#1c0506', wet=.25)
    # the lip pulled up off the teeth
    h.add(tube([(0, -.098, .226), (.03, -.094, .218), (.062, -.092, .19), (.09, -.118, .135), (.1, -.15, .075)], [.011, .011, .012, .012, .012]), .008, True, '#1d1412', .4)
    h.add(tube([(0, -.108, .208), (.032, -.107, .2), (.06, -.106, .174), (.08, -.122, .12)], [.013, .013, .013, .01]), .006, True, '#4a1416', .15)   # gums
    h.crease((0, -.06, .21), (0, 1, .5), 105, .003, .06)
    h.crease((0, .045, .2), (1, .2, 0), 75, .0032, .045)
    h.crease((.085, -.03, .15), (.5, 1, 0), 85, .003, .06, True)
    h.crease((.07, -.08, .18), (1, -.7, 0), 70, .0032, .06, True)
    h.crease((.06, .1, .15), (0, 1, 0), 60, .0025, .06, True)
    h.rough(.004, 26, 3)
    # one eye was clawed, long ago
    h.cut(tube([(-.03, .11, .19), (-.055, .05, .2), (-.075, -.02, .17), (-.07, -.06, .16)], [.004, .006, .006, .003]), .006, col='#5a362f', wet=.4)
    h.cut(tube([(-.055, .11, .18), (-.08, .045, .18), (-.098, -.02, .14)], [.003, .005, .003]), .006, col='#5a362f', wet=.4)
    h.furry(ell((0, -.03, .17), (.125, .12, .11)), 0.0, .05)
    h.furry(ell((.1, -.03, .1), (.045, .06, .05)), 0.0, .04, True)
    h.furry(ell((0, -.24, -.12), (.2, .12, .16)), 1.25, .08)
    h.keep(ell((0, -.02, .16), (.11, .12, .09)), 14, .06)
    fangs(h, .078, .212, .1, -.116, 12, .026, .0092, big={2: 1.9, 9: 2.1, 5: 1.1, 6: 1.2}, miss=(4,), seed=5, dy=-.008)
    h.gore(tube([(-.07, -.12, .18), (0, -.105, .235), (.06, -.115, .19)], [.004, .01, .004]), .045, .9)
    out['bf_head'] = (h, (-.26, -.34, -.32), (.26, .36, .28), .006, 3300)

    j = Clay(FACE, .8)
    j.add(tube([(.108, .02, -.005), (.108, -.045, .05), (.078, -.075, .13), (0, -.08, .18)], [.034, .038, .034, .036]), .02, True)
    j.add(ell((0, -.095, .165), (.055, .038, .035)), .02)                               # a slab of a chin
    j.add(ell((0, -.08, .07), (.09, .03, .1)), .02, col='#2c0a0b', wet=.15)
    j.add(tube([(0, -.05, .205), (.045, -.047, .187), (.086, -.036, .125), (.104, -.014, .06)], [.012, .013, .012, .01]), .008, True, '#1d1412', .4)
    j.add(tube([(0, -.045, .187), (.042, -.042, .17), (.074, -.034, .112)], [.013, .013, .01]), .006, True, '#4a1416', .15)
    j.add(tube([(0, -.05, .03), (0, -.032, .08), (0, -.03, .145)], [.026, .028, .018], (1.3, .6, 1)), .008, col='#551a1a', wet=.12)
    j.crease((0, -.09, .2), (0, 1, .3), 90, .0026, .06)
    j.crease((.09, -.05, .1), (1, .3, .5), 80, .0026, .06, True)
    j.rough(.004, 26, 3)
    j.fur(0).furry(ell((0, -.14, .03), (.17, .075, .12)), 1.0, .06)
    fangs(j, .072, .188, .09, -.037, 11, .023, .0088, False, {2: 1.9, 8: 2.0}, (5,), seed=9)
    j.gore(tube([(0, -.04, .21), (.02, -.1, .21), (-.03, -.13, .17)], [.02, .012, .02]), .06, .95)
    out['bf_jaw'] = (j, (-.18, -.19, -.07), (.18, .07, .26), .0055, 1500)

    t = Clay(FUR, .95).fur(1.0)
    t.add(ell((0, 1.02, 0), (.27, .2, .2)), .05)
    t.add(ell((0, 1.3, .05), (.29, .32, .22)), .1)
    t.add(ell((0, 1.7, .05), (.4, .36, .27)), .1)
    t.add(ell((.17, 1.77, .23), (.18, .13, .09)), .06, True)
    t.add(ell((0, 2.08, -.1), (.33, .26, .23)), .1)          # the hump of its shoulders
    t.add(ell((.4, 1.97, .03), (.17, .18, .17)), .08, True)
    t.add(ell((.3, 1.55, -.04), (.13, .3, .17)), .08, True)
    t.add(tube([(0, 2.08, .02), (0, 2.25, .2)], [.21, .17]), .08)
    t.rough(.02, 7, 3)
    t.furry(ell((0, 2.08, -.12), (.46, .3, .3)), 1.55, .2)
    t.furry(ell((0, 1.68, .33), (.2, .22, .12)), .35, .14)
    t.furry(ell((0, 1.0, .0), (.36, .16, .3)), 1.3, .15)
    # old claw marks across its chest, where the hair never grew back
    for i in range(3):
        a = tube([(-.2 + i * .075, 1.9 - i * .02, .3), (-.08 + i * .07, 1.74, .36), (.02 + i * .06, 1.56, .34)], [.006, .013, .005])
        t.cut(a, .012, col='#7a5248', wet=.5)
        t.furry(tube([(-.2 + i * .075, 1.9 - i * .02, .3), (-.08 + i * .07, 1.74, .34), (.02 + i * .06, 1.56, .32)], [.02, .03, .02]), 0.0, .03)
    t.paint(ell((0, 2.0, -.2), (.4, .3, .2)), '#241710', .25, .8)
    t.paint(ell((.2, 1.3, .25), (.12, .1, .1)), '#4a3a2c', .12, .7, ragged=.02)
    t.gore(tube([(.02, 2.12, .34), (-.03, 1.9, .34), (.04, 1.66, .34)], [.05, .03, .01]), .1, .85)
    out['bf_torso'] = (t, (-.66, .74, -.42), (.66, 2.5, .46), .016, 2100)

    a = Clay(FUR, .95).fur(1.1)
    a.add(tube([(0, .05, 0), (.015, -.25, -.01), (.01, -.62, .01)], [.155, .14, .1]), .02)
    a.add(ell((.05, -.12, .0), (.11, .17, .13)), .05)
    a.add(ell((-.01, -.36, .06), (.085, .16, .07)), .05)
    a.rough(.012, 9, 3)
    a.furry(ell((.1, -.2, -.05), (.12, .35, .14)), 1.6, .15)
    out['bf_arm_u'] = (a, (-.22, -.78, -.22), (.26, .26, .22), .014, 560)
    f = Clay(FUR, .95).fur(1.5)
    f.add(tube([(0, .02, 0), (.01, -.2, .0), (0, -.5, .02)], [.105, .115, .062]), .02)
    f.rough(.01, 9, 3)
    hand(f, (0, -.5, .02), (.085, .105, .038), 4, .2, .023, .22, .75, .04, FACE, '#241d18', knuckle=1.25, seed=4)
    f.furry(ell((0, -.72, 0), (.2, .185, .2)), 0.0, .05)
    f.crease((0, -.62, .03), (0, 1, 0), 60, .003, .08)
    f.keep(ell((0, -.72, 0), (.16, .17, .16)), 9, .05)
    f.gore(ell((0, -.88, -.06), (.14, .08, .1)), .09, .85)
    out['bf_arm_l'] = (f, (-.24, -1.02, -.24), (.2, .16, .2), .0085, 1250)
    g = Clay(FUR, .95).fur(1.15)
    g.add(tube([(0, .06, -.02), (.01, -.2, .02), (0, -.5, .03)], [.2, .185, .12]), .02)
    g.add(ell((0, -.02, -.1), (.17, .18, .13)), .06)
    g.rough(.012, 9, 3)
    out['bf_leg_u'] = (g, (-.28, -.68, -.3), (.28, .3, .28), .015, 560)
    s = Clay(FUR, .95).fur(1.2)
    s.add(tube([(0, .02, 0), (0, -.2, -.03), (0, -.42, -.01)], [.125, .125, .078]), .02)
    s.add(tube([(0, -.44, -.06), (0, -.455, .08), (0, -.465, .2)], [.062, .072, .062], (1.35, .62, 1)), .04, col=FACE)
    for i in range(5):
        x = -.085 + i * .042
        s.add(tube([(x * .8, -.465, .18), (x, -.475, .265 - .012 * abs(i - 1.2))], [.022, .024 if i else .032]), .012, col=FACE)
        s.spike((x, -.462, .28 - .012 * abs(i - 1.2)), (x, -.474, .32 - .012 * abs(i - 1.2)), .014, '#2a221c', '#120e0b', flat=.6)
    s.rough(.006, 12, 3)
    s.furry(ell((0, -.5, .2), (.17, .08, .15)), 0.0, .05)
    out['bf_leg_l'] = (s, (-.2, -.56, -.2), (.2, .18, .36), .01, 900)
    return out


ALL = [bigfoot]


JOBS = {}


def _one(key):
    c, lo, hi, step, tris = JOBS[key]
    m = c.mesh(lo, hi, step, tris)
    save(os.path.join(sys.argv[1], key + '.bin'), m)
    return key, len(m[4])


if __name__ == '__main__':
    want = sys.argv[2:]
    for fn in ALL:
        for key, spec in fn().items():
            if not want or any(key.startswith(w) for w in want):
                JOBS[key] = spec
    with mp.get_context('fork').Pool(max(1, min(5, len(JOBS)))) as pool:   # (the copies already have JOBS)
        for key, n in pool.imap_unordered(_one, list(JOBS)):
            pass
