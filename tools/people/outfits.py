"""Cloth for everybody: MakeHuman's clothes (CC0), dyed and patterned for each person. The folds come from each
garment's own shading; colour and pattern (plain, plaid, check, knit, leather) are ours, and the logos are gone."""
import functools
import numpy as np
from PIL import Image, ImageFilter
import dress

N = 1024


def rgb(h):
    h = h.lstrip('#')
    return np.array([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)])


def _open(f, mode='RGB'):
    return np.asarray(Image.open(f).convert(mode).resize((N, N), Image.LANCZOS), float) / 255


@functools.lru_cache(None)
def sheet(name):
    """A garment's picture, its own shading (1 = fully lit) and which part of it each spot belongs to."""
    t = dress.garment('clothes', name)['tex']
    C = _open(t['diffuse'], 'RGBA')
    A = _open(t['aomap'], 'L') if 'aomap' in t else np.ones((N, N))
    c = C[..., :3]
    y, x = np.mgrid[0:N, 0:N] / N
    r, g, b = c[..., 0], c[..., 1], c[..., 2]

    def box(*bs):
        m = np.zeros((N, N), bool)
        for x0, y0, x1, y1 in bs:
            m |= (x >= x0) & (x <= x1) & (y >= y0) & (y <= y1)
        return m
    parts = {}
    if name == 'male_casualsuit03':
        parts['legs'] = box((0, 0, .44, .6), (.44, 0, .82, .59)) & (b >= r - .02) & ~box((.0, .25, .1, .52))
        parts['top'] = ~parts['legs']
    elif name == 'male_casualsuit05':
        parts['legs'] = box((0, .55, .59, 1))
        red = np.asarray(Image.fromarray((np.clip((r - g) * 6, 0, 1) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(7)), float) / 255
        parts['top'] = box((0, .1, .21, .22), (.57, 0, .69, .31), (.83, .25, .97, .56), (.6, .54, .81, .64)) & (red > .06)      # (its stripes give it away)
        parts['coat'] = ~parts['legs'] & ~parts['top']
    elif name == 'male_casualsuit02':
        parts['legs'] = box((0, .412, .775, 1))
        parts['top'] = ~parts['legs']
    elif name == 'male_casualsuit06':
        parts['legs'] = box((0, .43, .76, 1))
        parts['top'] = ~parts['legs']
    elif name == 'male_casualsuit01':
        parts['shoe'] = box((0, .06, .31, .31), (.72, .11, .88, .2))
        parts['legs'] = box((.36, 0, .71, .5), (.36, .48, .71, 1)) & ~parts['shoe']
        parts['top'] = ~parts['legs'] & ~parts['shoe']
    elif name == 'male_worksuit01':
        parts['top'] = box((.3, .04, .69, .34))
        parts['metal'] = box((0, 0, .29, .2), (.19, .78, .25, .87), (.4, .82, .55, 1)) & ((c.max(-1) - c.min(-1)) < .25)
        parts['legs'] = ~parts['top'] & ~parts['metal']
    elif name == 'female_elegantsuit01':
        parts['skirt'] = box((0, 0, .775, .555))
        parts['top'] = ~parts['skirt']
    elif name == 'female_casualsuit01':
        parts['legs'] = box((0, .43, .76, 1))
        parts['top'] = ~parts['legs']
    return C, A, parts


def _noise(seed, cells):
    r = np.random.default_rng(seed)
    a = Image.fromarray((r.random((cells, cells)) * 255).astype(np.uint8)).resize((N, N), Image.BICUBIC)
    return np.asarray(a, float) / 255 - .5


def cloth(kind, *cols):
    """A square of cloth: ('plain', c) ('plaid', a, b, line) ('check', a, b) ('knit', c) ('leather', c) ('stripe', a, b)."""
    y, x = np.mgrid[0:N, 0:N]
    c = [rgb(h) for h in cols]
    weave = 1 + .05 * (np.sin(x * 2.2) * np.sin(y * 2.2)) + .06 * _noise(3, 300) + .1 * _noise(4, 24)
    if kind == 'plaid':
        p = 58
        u, v = (x % p) / p, (y % p) / p
        su, sv = (u < .5).astype(float), (v < .5).astype(float)
        k = (su + sv) / 2
        out = c[0] * (1 - k[..., None]) + c[1] * k[..., None]
        if len(c) > 2:
            ln = np.maximum(np.abs(u - .75) < .025, np.abs(v - .75) < .025) * .6
            out = out * (1 - ln[..., None]) + c[2] * ln[..., None]
        twill = 1 + .05 * np.sin((x + y) * 1.6)
        return out * (weave * twill)[..., None]
    if kind == 'check':
        p = 16
        k = (((x % p) < p / 2).astype(float) + ((y % p) < p / 2)) / 2
        return (c[0] * (1 - k[..., None]) + c[1] * k[..., None]) * weave[..., None]
    if kind == 'stripe':
        k = ((x % 26) < 8).astype(float)
        return (c[0] * (1 - k[..., None]) + c[1] * k[..., None]) * weave[..., None]
    if kind == 'knit':
        rib = .82 + .25 * np.abs(np.sin(x * .55))
        return c[0] * (rib * (1 + .12 * _noise(7, 200)))[..., None]
    if kind == 'leather':
        w = np.clip(_noise(9, 90) + .5 * _noise(10, 30), -1, 1)
        return c[0] * (1 + .5 * np.clip(w, 0, 1) - .15 * np.clip(-w, 0, 1))[..., None]
    return c[0] * weave[..., None]


def dye(name, **how):
    """The garment's picture with each part dyed: top=('plaid', ...), legs='keep' or ('tint', colour, how much), coat=..."""
    C, A, parts = sheet(name)
    out = C[..., :3].copy()
    lum = out.mean(-1)
    tint = np.zeros((N, N))
    for part, m in parts.items():
        h = how.get(part, 'keep')
        if h == 'keep':
            continue
        if h[0] == 'tint':        # keeps the picture (worn denim) and shifts its colour
            t = lum / max(lum[m].mean(), .05)
            col = rgb(h[1]) * t[..., None]
            k = h[2] if len(h) > 2 else 1.0
            out[m] = (out * (1 - k) + col * k)[m]
        elif h[0] == 'armor':     # dyed in the game, by what you're wearing (the alpha says where)
            t = np.clip(lum / max(lum[m].mean(), .05), .5, 1.5)
            out[m] = (np.ones(3) * .8 * (t * (.55 + .45 * A) * (1 + .1 * _noise(4, 40)))[..., None])[m]
            tint[m] = 1
        else:
            fold = np.clip(.42 + .62 * A, 0, 1.05)
            d = cloth(*h) * fold[..., None]
            g_ = d.mean(-1, keepdims=True)
            d = (g_ + (d - g_) * .78) * .86        # (washed and worn, not fresh from the shop)
            if part == 'coat' and name == 'male_casualsuit05':    # its own seams show through
                d = d * np.clip(lum / max(lum[m].mean(), .05), .55, 1.4)[..., None] ** .8
            out[m] = d[m]
    return np.clip(np.dstack([out, 1 - .5 * tint]), 0, 1)      # (half: a picture forgets the colour of what can't be seen at all)


def hair(folder_tex, colour, keep=.25):
    """Somebody's hair in another colour: the strands stay, the colour changes."""
    C = _open(folder_tex, 'RGBA')
    l = C[..., :3].mean(-1)
    on = C[..., 3] > .4
    t = l / max(l[on].mean(), .02)
    t = np.clip(.35 + .65 * t, .15, 2.0)
    out = rgb(colour) * t[..., None] * (1 - keep) + C[..., :3] * keep * 0 + rgb(colour) * t[..., None] * keep
    return np.clip(np.dstack([out, C[..., 3]]), 0, 1)


def felt(tex, colour):
    """A hat in another colour, its band left dark."""
    C = _open(tex, 'RGBA')
    l = C[..., :3].mean(-1)
    t = l / max(np.median(l), .02)
    out = rgb(colour) * np.clip(.3 + .7 * t, .12, 1.5)[..., None]
    return np.clip(np.dstack([out, np.ones((N, N))]), 0, 1)
