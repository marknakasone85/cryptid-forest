"""Paints the mothman's wing (art/monsters/moth_wing.png): fore and hind wing on one picture, veins, dusty
scales, an eyespot like a staring eye, and a ragged edge with holes (transparent). numpy only."""
import sys
import os
import struct
import zlib
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from clay import fbm, smoothstep  # noqa: E402

N = 512
y, x = np.mgrid[0:N, 0:N] / (N - 1.0)          # x: body to wing tip, y: front edge to back
P = np.stack([x.ravel() * 8, y.ravel() * 8, np.zeros(N * N)], 1)


def nz(f, s=0.0):
    return fbm(P * f + s, 3).reshape(N, N)


th, r = np.arctan2(y - .3, x + .02), np.hypot(x + .02, (y - .3) * 1.1)
edge_f = 1.0 - .26 * np.clip(th + .1, 0, 1) ** 1.2 - .5 * np.clip(-th - .25, 0, 1)      # the forewing's outline
fore = (r < edge_f + .05 * nz(1.6) + .02 * nz(6, 3)) & (th < .62) & (y > .06 + .18 * x * (1 - x) - .02 * nz(3))
rh, tt = np.hypot(x, y - .42), np.arctan2(y - .42, x)
hind = (rh < .62 + .05 * np.sin(tt * 9) + .05 * nz(2, 7)) & (y > .38)
body = np.where(fore, 1, np.where(hind, 2, 0))
col = np.zeros((N, N, 3))
base = np.array([.19, .16, .13])
col[:] = base
band = smoothstep(.06, .0, np.abs(r - .72 - .03 * nz(2, 1))) * fore + smoothstep(.05, .0, np.abs(rh - .45 - .03 * nz(2, 2))) * (body == 2)
col *= (1 - .6 * band)[..., None]
col += (smoothstep(.03, .0, np.abs(r - .8 - .03 * nz(2, 1))) * fore * .13)[..., None] * np.array([1, .85, .6])
for a in np.linspace(-.28, .6, 9):                                                      # veins
    col *= 1 - .5 * (fore * smoothstep(.011, .003, np.abs(th - a - .02 * nz(1, a)) * r))[..., None]
for a in np.linspace(.0, 1.5, 7):
    col *= 1 - .5 * ((body == 2) * smoothstep(.011, .003, np.abs(tt - a) * rh))[..., None]


def eye(cx, cy, s):
    global col
    d = np.hypot(x - cx, (y - cy) * 1.15) / s + .05 * nz(4, 9)
    for lim, c in ((1.0, (.03, .025, .02)), (.8, (.42, .3, .13)), (.55, (.3, .05, .03)), (.36, (.01, .008, .008))):
        k = smoothstep(lim, lim - .08, d)[..., None]
        col = col * (1 - k) + np.array(c) * k
    k = smoothstep(.09, .04, np.hypot(x - cx + s * .12, y - cy + s * .14) / s)[..., None]
    col = col * (1 - k) + .7 * k


eye(.6, .32, .105)
eye(.3, .72, .07)
col *= (1 + .45 * nz(9, 4) + .3 * nz(2.5, 5))[..., None]
col *= (.55 + .45 * smoothstep(.0, .25, x))[..., None]
alpha = (body > 0) & ~((nz(2.1, 11) > .52) & (x > .3))
for cx, cy, s in ((.86, .5, .06), (.5, .56, .045), (.42, .86, .06), (.9, .2, .03)):      # torn
    alpha &= np.hypot(x - cx, y - cy) + .03 * nz(5, cx * 9) > s
img = (np.clip(np.dstack([col, alpha.astype(float)]), 0, 1) * 255).astype(np.uint8)
raw = b''.join(b'\0' + row.tobytes() for row in img[::2, ::2])


def chunk(t, d):
    return struct.pack('>I', len(d)) + t + d + struct.pack('>I', zlib.crc32(t + d))


h, w = img[::2, ::2].shape[:2]
open(sys.argv[1], 'wb').write(b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 6, 0, 0, 0)) + chunk(b'IDAT', zlib.compress(raw, 9)) + chunk(b'IEND', b''))
