"""Gives a dressed person (dress.py) the game's own joints: arms hanging, legs straight, every corner tied to the
bones it follows. The game turns the joints (scripts/game/people.gd); the skin and cloth bend with them."""
import functools
import json
import numpy as np
import mh

# the game's bones, and which of MakeHuman's each one gathers up
BONES = ['hips', 'chest', 'neck', 'head', 'arm_l', 'fore_l', 'hand_l', 'arm_r', 'fore_r', 'hand_r', 'thigh_l', 'calf_l', 'thigh_r', 'calf_r']
FINGERS = [f + '_0%d' % k for f in ('thumb', 'index', 'middle', 'ring', 'pinky') for k in (1, 2, 3)]
INTO = {'hips': ['Root', 'pelvis', 'spine_01'], 'chest': ['spine_02', 'spine_03', 'clavicle_l', 'clavicle_r'], 'neck': ['neck_01'], 'head': ['head']}
for s in 'lr':
    INTO['arm_' + s] = ['upperarm_' + s]
    INTO['fore_' + s] = ['lowerarm_' + s]
    INTO['hand_' + s] = ['hand_' + s] + [f + '_' + s for f in FINGERS]
    INTO['thigh_' + s] = ['thigh_' + s]
    INTO['calf_' + s] = ['calf_' + s, 'foot_' + s, 'ball_' + s]


@functools.lru_cache(None)
def weights():
    """How much each corner of the base body follows each of the game's bones."""
    w = json.load(open(mh.DATA + '/rigs/standard/weights.game_engine.json'))['weights']
    n = len(mh.base()[0])
    W = np.zeros((n, len(BONES)))
    for i, b in enumerate(BONES):
        for src in INTO[b]:
            for v, x in w.get(src, []):
                W[int(v), i] += x
    s = W.sum(1)
    lost = s < 1e-6
    if lost.any():      # a helper corner nobody owns: as the nearest one that has an owner
        V = mh.base()[0]
        from scipy.spatial import cKDTree
        k = cKDTree(V[~lost]).query(V[lost])[1]
        W[lost] = W[~lost][k]
        s = W.sum(1)
    return W / s[:, None]


def turn(a, b):
    """The rotation that takes direction a to direction b."""
    a, b = a / np.linalg.norm(a), b / np.linalg.norm(b)
    v, c = np.cross(a, b), a @ b
    K = np.array([[0, -v[2], v[1]], [v[2], 0, -v[0]], [-v[1], v[0], 0]])
    return np.eye(3) + K + K @ K / (1 + c)


def joints(V):
    """Where this person's joints are, as they were made (their left is +x)."""
    J = {'neck': mh.joint(V, 'joint-neck'), 'head': mh.joint(V, 'joint-head')}
    for s in 'lr':
        for a, b in (('arm', 'shoulder'), ('fore', 'elbow'), ('wrist', 'hand'), ('thigh', 'upper-leg'), ('calf', 'knee'), ('ankle', 'ankle')):
            J['%s_%s' % (a, s)] = mh.joint(V, 'joint-%s-%s' % (s, b))
    return J


def stand(V, splay=.05):
    """Arms down, legs straight. Returns a function that poses any corners (given their weights) and the new joints."""
    J = joints(V)
    down = np.array([0, -1.0, 0])
    M = {b: (np.eye(3), np.zeros(3)) for b in BONES}      # x -> R x + t
    N = dict(J)
    for s, sx in (('l', 1), ('r', -1)):
        for top, low, end in (('arm', 'fore', 'wrist'), ('thigh', 'calf', 'ankle')):
            a, b, c = J['%s_%s' % (top, s)], J['%s_%s' % (low, s)], J['%s_%s' % (end, s)]
            to = np.array([sx * (splay if top == 'arm' else 0.0), -1, 0]) if top == 'arm' else down
            R1 = turn(b - a, to)
            M['%s_%s' % (top, s)] = (R1, a - R1 @ a)
            b2 = a + R1 @ (b - a)
            R2 = turn(c - b, down)
            M['%s_%s' % (low, s)] = (R2, b2 - R2 @ b)
            N['%s_%s' % (low, s)] = b2
            N['%s_%s' % (end, s)] = b2 + R2 @ (c - b)
            if top == 'arm':
                M['hand_' + s] = M['%s_%s' % (low, s)]
    Rs = np.stack([M[b][0] for b in BONES])
    Ts = np.stack([M[b][1] for b in BONES])

    def pose(P, W):
        Q = np.einsum('bij,nj->nbi', Rs, P) + Ts[None]
        return (Q * W[:, :, None]).sum(1)
    return pose, N


def top4(W):
    """The four bones that matter most to each corner."""
    I = np.argsort(-W, axis=1)[:, :4]
    X = np.take_along_axis(W, I, 1)
    return I, X / X.sum(1, keepdims=True)
