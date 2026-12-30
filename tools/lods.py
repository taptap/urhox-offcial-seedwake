"""Add coarser detail levels to baked models that appear many times.

Run python -B tools/lods.py after rebuilding one of the models below. Every level
is a shorter index list into the vertices that are there already, so materials
that look up data by vertex number, hinge ids and vertex colours keep working.
--check only reports what the shipped files contain. Needs NumPy.
"""
from pathlib import Path
import argparse
import heapq
import struct
import numpy as np

ROOT = Path(__file__).resolve().parents[1]
# Camera distance where a level starts and the largest shift of the surface it may
# cause, both in metres. At 1080 lines a level is about a pixel off where it starts.
LEVELS = {
    'Puffer': [(4.6, .0035), (10.5, .009), (22., .022)],
}
SIZES = {0: 4, 1: 4, 2: 8, 3: 12, 4: 16, 5: 4, 6: 4}


class Model:
    """The parts of a UMD2 file that matter here. Everything else is kept byte for byte."""
    def __init__(self, path):
        self.path = path
        raw = self.raw = path.read_bytes()
        magic, buffers = struct.unpack_from('<4sI', raw)
        assert magic == b'UMD2' and buffers == 1, f'{path.name}: expected one vertex buffer'
        count, elements = struct.unpack_from('<2I', raw, 8)
        layout = struct.unpack_from(f'<{elements}I', raw, 16)
        at = 16 + 4 * elements + 8
        stride = sum(SIZES[e & 255] for e in layout)
        assert layout[0] == 3, f'{path.name}: positions come first'
        self.points = np.ndarray((count, 3), '<f4', raw, at, (stride, 4)).astype(float)
        at += count * stride
        self.index_at = at
        lists, size, width = struct.unpack_from('<3I', raw, at)
        assert lists == 1 and width in (2, 4), f'{path.name}: expected one index buffer'
        self.width = width
        self.indices = np.frombuffer(raw, f'<u{width}', size, at + 12).astype(np.int64)
        self.slot_at = at + 12 + size * width
        at = self.slot_at
        slots, = struct.unpack_from('<I', raw, at)
        at += 4
        self.slots = []
        for _ in range(slots):
            bones, = struct.unpack_from('<I', raw, at)
            remap = raw[at:at + 4 + 4 * bones]
            at += 4 + 4 * bones
            levels, = struct.unpack_from('<I', raw, at)
            at += 4
            rows = [struct.unpack_from('<f5I', raw, at + 24 * i) for i in range(levels)]
            at += 24 * levels
            assert all(r[1:4] == (0, 0, 0) for r in rows), f'{path.name}: triangle lists only'
            self.slots.append((remap, rows))
        self.tail_at = at

    def triangles(self, slot, level=0):
        start, length = self.slots[slot][1][level][4:]
        return self.indices[start:start + length].reshape(-1, 3)

    def save(self, lists):
        """lists[slot] = [(distance, triangles), ...] with the full mesh first."""
        flat, table = [], bytearray(struct.pack('<I', len(lists)))
        start = 0
        for (remap, _), rows in zip(self.slots, lists):
            table += remap + struct.pack('<I', len(rows))
            for distance, tris in rows:
                flat.append(tris.reshape(-1))
                table += struct.pack('<f5I', distance, 0, 0, 0, start, tris.size)
                start += tris.size
        data = np.concatenate(flat).astype(f'<u{self.width}')
        self.path.write_bytes(self.raw[:self.index_at] + struct.pack('<3I', 1, data.size, self.width) +
                              data.tobytes() + bytes(table) + self.raw[self.tail_at:])


def plane(a, b, c):
    n = np.cross(b - a, c - a)
    length = float(np.sqrt(n @ n))
    if length < 1e-14:
        return None
    n /= length
    return n[0], n[1], n[2], -float(n @ a), length * .5


def quadric(a, b, c, d, w):
    return [w*a*a, w*a*b, w*a*c, w*a*d, w*b*b, w*b*c, w*b*d, w*c*c, w*c*d, w*d*d, w]


def shift(q, p):
    """Root of the mean squared distance between p and the planes behind q."""
    x, y, z = p
    e = (q[0]*x*x + 2*q[1]*x*y + 2*q[2]*x*z + 2*q[3]*x + q[4]*y*y + 2*q[5]*y*z + 2*q[6]*y + q[7]*z*z + 2*q[8]*z + q[9])
    return (max(e, 0.) / q[10]) ** .5


def simplify(points, tris, stages):
    """Collapse edges onto existing vertices, cheapest first. A vertex that exists
    several times at one place, for a hard edge or a texture seam, moves only when
    each copy has a partner across the same edge. Returns one list per stage."""
    _, where = np.unique(points.round(7), axis=0, return_inverse=True)
    where = where.reshape(-1).tolist()
    n = max(where) + 1
    place = np.zeros((n, 3))
    place[where] = points
    pts = [tuple(p) for p in place.tolist()]
    faces = [list(map(int, t)) for t in tris]
    around = [set() for _ in range(n)]
    planes = [[0.] * 11 for _ in range(n)]
    edges = {}
    for i, t in enumerate(faces):
        w = [where[v] for v in t]
        if len(set(w)) < 3:
            faces[i] = None
            continue
        face = plane(*(place[k] for k in w))
        for k in w:
            around[k].add(i)
        for a, b, va, vb in ((w[0], w[1], t[0], t[1]), (w[1], w[2], t[1], t[2]), (w[2], w[0], t[2], t[0])):
            edges.setdefault((min(a, b), max(a, b)), []).append((i, va if a < b else vb, vb if a < b else va))
        if face:
            q = quadric(*face)
            for k in w:
                planes[k] = [x + y for x, y in zip(planes[k], q)]
    # An open rim or a seam holds its line: add a wall through the edge.
    for (a, b), users in edges.items():
        open_rim = len(users) == 1
        if not open_rim and len({u[1:] for u in users}) == 1:
            continue
        for i, _, _ in users:
            t = [where[v] for v in faces[i]]
            face = plane(*(place[k] for k in t))
            if not face:
                continue
            along = place[b] - place[a]
            wall = np.cross(along, face[:3])
            length = float(np.sqrt(wall @ wall))
            if length < 1e-14:
                continue
            wall /= length
            q = quadric(*wall, -float(wall @ place[a]), float(along @ along) * (3. if open_rim else .6))
            for k in (a, b):
                weight = planes[k][10]
                planes[k] = [x + y for x, y in zip(planes[k], q)]
                planes[k][10] = weight + q[10] * .2
    age = [0] * n
    alive = sum(f is not None for f in faces)

    def partners(u, v):
        """Vertex at u -> vertex at v for each copy, or None when a copy would tear."""
        pairs = {}
        for i in around[u]:
            a = b = None
            for x in faces[i]:
                if where[x] == u:
                    a = x
                elif where[x] == v:
                    b = x
            if b is not None:
                if pairs.setdefault(a, b) != b:
                    return None
        for i in around[u]:
            for x in faces[i]:
                if where[x] == u and x not in pairs:
                    return None
        return pairs

    def fits(u, v):
        x1, y1, z1 = pts[v]
        for i in around[u]:
            w = [where[x] for x in faces[i]]
            if v in w:
                continue
            k = w.index(u)
            ax, ay, az = pts[w[(k + 1) % 3]]
            bx, by, bz = pts[w[(k + 2) % 3]]
            ux, uy, uz = pts[u]
            ex, ey, ez = bx - ax, by - ay, bz - az
            px, py, pz = ux - ax, uy - ay, uz - az
            qx, qy, qz = x1 - ax, y1 - ay, z1 - az
            nx, ny, nz = ey*pz - ez*py, ez*px - ex*pz, ex*py - ey*px
            mx, my, mz = ey*qz - ez*qy, ez*qx - ex*qz, ex*qy - ey*qx
            a, b = nx*nx + ny*ny + nz*nz, mx*mx + my*my + mz*mz
            if nx*mx + ny*my + nz*mz < .35 * (a * b) ** .5 or b < 1e-18:
                return False
        return True

    heap = []

    def offer(u, v):
        q = [x + y for x, y in zip(planes[u], planes[v])]
        heapq.heappush(heap, (shift(q, pts[v]), u, v, age[u], age[v]))
    for a, b in edges:
        offer(a, b)
        offer(b, a)
    out = []
    stages = list(stages)
    limit = stages.pop(0)
    while True:
        done = not heap
        if not done:
            cost, u, v, au, av = heapq.heappop(heap)
        while done or cost > limit:
            out.append(np.array([f for f in faces if f is not None], np.int64))
            if not stages:
                return out
            limit = stages.pop(0)
        if age[u] != au or age[v] != av or not around[u]:
            continue
        pairs = partners(u, v)
        if not pairs or not fits(u, v):
            continue
        for i in list(around[u]):
            w = [where[x] for x in faces[i]]
            if v in w:
                for k in w:
                    around[k].discard(i)
                faces[i] = None
                alive -= 1
            else:
                faces[i] = [pairs[x] if where[x] == u else x for x in faces[i]]
                around[v].add(i)
        around[u].clear()
        planes[v] = [x + y for x, y in zip(planes[u], planes[v])]
        age[u] += 1
        age[v] += 1
        near = {where[x] for i in around[v] for x in faces[i]} - {v}
        for k in near:
            offer(v, k)
            offer(k, v)


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--check', action='store_true')
    p.add_argument('names', nargs='*', default=list(LEVELS))
    o = p.parse_args()
    for name in o.names:
        model = Model(ROOT / 'assets/Models' / f'{name}.mdl')
        if not o.check:
            lists = []
            for slot in range(len(model.slots)):
                full = model.triangles(slot)
                rows = [(0., full)]
                for (distance, _), tris in zip(LEVELS[name], simplify(model.points, full, [e for _, e in LEVELS[name]])):
                    if len(tris) < .8 * len(rows[-1][1]):
                        rows.append((distance, tris))
                lists.append(rows)
            model.save(lists)
            model = Model(model.path)
        for slot, (_, rows) in enumerate(model.slots):
            print(name, slot, '  '.join(f'{r[0]:.1f} m: {r[5] // 3}' for r in rows))


if __name__ == '__main__':
    main()
