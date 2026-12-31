"""Writes godot/estate/house_collision.tres: the floors, stairs and walls of the estate as an ordinary Godot collision shape.

Run it after tools/export-godot.cjs. Needs numpy, scipy and scikit-image.
The exported plan says where a person's middle can be (every 10 cm, floors above one another in layers). Stairs become slopes,
and walls stand where the plan ends.
"""
import gzip, json, os
from collections import deque
import numpy as np
from scipy.ndimage import distance_transform_edt
from scipy.sparse import coo_matrix
from skimage.measure import approximate_polygon, find_contours

HERE = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'godot', 'estate')
NONE, LINK = -32768, 900                 # mm; floors further apart than that are not joined
WALL, FLOOR = 2.3, 4.0                   # cells from the last place one can stand to the wall, and to the end of the floor
UP, DOWN = 2.0, .3                       # how far a wall goes above and below its floor
STEEP, FLAT = .085, .012                 # most rise from cell to cell; what counts as even


def load():
    d = json.load(open(os.path.join(HERE, 'world', 'estate.json')))
    raw = gzip.open(os.path.join(HERE, 'world', 'world.bin')).read()
    q = d['walk']
    return q, np.stack([np.frombuffer(raw[a:a + n], '<i2')[:q['w'] * q['h']].reshape(q['h'], q['w']) for a, n in q['layers']]).astype(int)


def sheets_of(G):
    """Parts of the floor that lie flat in the plan and whose neighbours are all joined."""
    L, h, w = G.shape
    left = G > NONE
    out = []
    while left.any():
        l, j, i = map(int, np.unravel_index(np.argmax(left), left.shape))
        H = np.full((h, w), NONE)
        H[j, i] = G[l, j, i]; left[l, j, i] = False
        todo = deque([(j, i)])
        while todo:
            j, i = todo.popleft()
            y = H[j, i]
            for a, b in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                m, n = j + a, i + b
                if not (0 <= m < h and 0 <= n < w) or H[m, n] != NONE:
                    continue
                for k in range(L):
                    z = G[k, m, n]
                    if left[k, m, n] and abs(z - y) <= LINK and fits(H, m, n, z):
                        H[m, n] = z; left[k, m, n] = False; todo.append((m, n))
                        break
        out.append(H)
    return out


def fits(H, m, n, z):
    around = H[max(m - 1, 0):m + 2, max(n - 1, 0):n + 2]
    return bool((np.abs(around[around != NONE] - z) <= LINK).all())


def reach_out(G, H, steps=9):
    """The sheet and a little of whatever it is joined to."""
    E = H.copy()
    rim = [tuple(p) for p in np.argwhere(H != NONE)]
    for _ in range(steps):
        new = []
        for j, i in rim:
            for a, b in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                m, n = j + a, i + b
                if 0 <= m < E.shape[0] and 0 <= n < E.shape[1] and E[m, n] == NONE:
                    for k in range(G.shape[0]):
                        z = G[k, m, n]
                        if z != NONE and abs(z - E[j, i]) <= LINK and fits(E, m, n, z):
                            E[m, n] = z; new.append((m, n))
                            break
        rim = new
    return E


def ease(G):
    """Turns steps into slopes, more where they are higher. All at once, so that the parts meet without a lip."""
    there = G > NONE
    number = np.cumsum(there.ravel()).reshape(G.shape) - 1
    rows, cols = [], []
    for ax in (1, 2):
        A, N = np.moveaxis(G, ax, 1), np.moveaxis(number, ax, 1)
        for k in range(len(G)):
            for l in range(len(G)):
                a, b = A[k, :-1], A[l, 1:]
                m = (a > NONE) & (b > NONE) & (np.abs(a - b) <= LINK)
                rows += [N[k, :-1][m]]; cols += [N[l, 1:][m]]
    a, b = np.concatenate(rows), np.concatenate(cols)
    y = G[there] / 1000
    links = coo_matrix((np.ones(2 * len(a)), (np.r_[a, b], np.r_[b, a])), (len(y),) * 2).tocsr()
    count = 1 + np.asarray(links.sum(1)).ravel()
    for _ in range(4):
        y = (y + links @ y) / count
    for _ in range(200):
        s = np.abs(y[a] - y[b]) > STEEP
        if not s.any():
            break
        hard = np.zeros(len(y)); hard[a[s]] = hard[b[s]] = 1
        for _ in range(2):
            hard = hard + links @ hard
        y = np.where(hard > 0, (y + links @ y) / count, y)
    out = np.zeros(G.shape)
    out[there] = y
    return out


def floor_faces(Y, keep, X0, Z0, S):
    """Squares as large as the ground is even."""
    h, w = Y.shape
    free = keep.copy()
    faces = []
    for size in (32, 16, 8, 4, 2, 1):
        t = np.linspace(0, 1, size + 1)
        for j in range(0, h - size, size):
            if not free[j:j + size].any():
                continue
            for i in range(0, w - size, size):
                if not free[j:j + size, i:i + size].all():
                    continue
                a, b, c, d = Y[j, i], Y[j, i + size], Y[j + size, i], Y[j + size, i + size]
                if size > 1:
                    even = (a * (1 - t) + b * t)[None] * (1 - t)[:, None] + (c * (1 - t) + d * t)[None] * t[:, None]
                    if np.abs(even - Y[j:j + size + 1, i:i + size + 1]).max() > FLAT:
                        continue
                free[j:j + size, i:i + size] = False
                x, z, X, Z = X0 + i * S, Z0 + j * S, X0 + (i + size) * S, Z0 + (j + size) * S
                faces += [(x, a, z), (X, b, z), (X, d, Z), (x, a, z), (X, d, Z), (x, c, Z)]
    return faces


def build():
    q, G = load()
    soft = ease(G)
    S, floors, walls = q['cell'], [], []
    for H in sheets_of(G):
        own = np.argwhere(H != NONE)
        lo, hi = np.maximum(own.min(0) - 16, 0), np.minimum(own.max(0) + 17, H.shape)
        cut = (slice(lo[0], hi[0]), slice(lo[1], hi[1]))
        E = reach_out(G[(slice(None),) + cut], H[cut])
        has, mine = E != NONE, H[cut] != NONE
        # the same place in the layer it came from
        which = np.argmax(G[(slice(None),) + cut] == E, axis=0)
        Y = np.take_along_axis(soft[(slice(None),) + cut], which[None], 0)[0]
        far, near = distance_transform_edt(~has, return_indices=True)
        Y, mine = Y[near[0], near[1]], mine[near[0], near[1]]
        X0, Z0 = q['x'] + lo[1] * S, q['z'] + lo[0] * S
        ok = (far <= FLOOR) & mine
        # a square belongs to the sheet that has its first corner, so that neighbours leave no gap
        keep = np.zeros_like(ok)
        within = far <= FLOOR
        keep[:-1, :-1] = ok[:-1, :-1] & within[1:, :-1] & within[:-1, 1:] & within[1:, 1:]
        for ax in (0, 1):      # no floor between places that are not joined
            jump = np.abs(np.diff(Y, axis=ax)) > LINK / 1000
            if ax == 0: keep[:-1] &= ~jump
            else: keep[:, :-1] &= ~jump
        floors += floor_faces(Y, keep, X0, Z0, S)
        for line in find_contours(np.pad(far, 1, constant_values=99.), WALL):
            line = approximate_polygon(line - 1, .2)
            for p, r in zip(line[:-1], line[1:]):
                n = max(1, int(np.ceil(np.hypot(*(r - p)) / 4)))
                for k in range(n):
                    a, b = p + (r - p) * k / n, p + (r - p) * (k + 1) / n
                    ends = [tuple(np.clip(np.round(e).astype(int), 0, np.array(far.shape) - 1)) for e in ((a + b) / 2, a, b)]
                    if not mine[ends[0]]:
                        continue
                    A, B = ((X0 + e[1] * S, Y[c], Z0 + e[0] * S) for e, c in ((a, ends[1]), (b, ends[2])))
                    P, Q, R, T = (A[0], A[1] - DOWN, A[2]), (B[0], B[1] - DOWN, B[2]), (B[0], B[1] + UP, B[2]), (A[0], A[1] + UP, A[2])
                    walls += [P, Q, R, P, R, T]
    return np.array(floors), np.array(walls)


if __name__ == '__main__':
    floors, walls = build()
    text = lambda v: ('%.3f' % v).rstrip('0').rstrip('.').replace('-0', '0') if abs(v) < .0005 else ('%.3f' % v).rstrip('0').rstrip('.')
    with open(os.path.join(HERE, 'house_collision.tres'), 'w') as f:
        f.write('[gd_resource type="ConcavePolygonShape3D" format=3]\n\n[resource]\nbackface_collision = true\ndata = PackedVector3Array(')
        f.write(', '.join(text(v) for v in np.concatenate([floors, walls]).ravel()))
        f.write(')\n')
    print('floor triangles', len(floors) // 3, 'wall triangles', len(walls) // 3)
