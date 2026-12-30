"""Bake short-range occlusion, edge exposure and panel identity from the shipped UMD2s.

Run python -B tools/frame_finish.py after rebuilding the listed models. No mesh,
skeleton or material slot is rewritten. --output DIR stages the two derived
files there for inspection. Python dependencies: numpy, scipy, numba, Pillow.
"""
from pathlib import Path
import argparse
import os
import struct
import numpy as np
from PIL import Image
from numba import njit, prange, set_num_threads
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

ROOT = Path(__file__).resolve().parents[1]
MODELS = """Sailhart Caiman Pursuer Keeper Panel Heliograph Keystone Lock Tread Armature MillRunner Rotor1 Rotor2 Rotor3 SealArch Rails Treads Pins Caisson Escapement TidalRings Genebank Tuyeres PilotCutter RedRig FogDavit FogBell Puffer Deck""".split()
WIDTH = 2048
RAYS = 32


def mesh(name):
    raw = (ROOT / "assets/Models" / (name + ".mdl")).read_bytes()
    magic, buffers, count, elements = struct.unpack_from("<4s3I", raw)
    layout = (3, 259, 1286, 1026, 772)
    if elements == 7:
        layout += (1540, 1797)
    if (magic != b"UMD2" or buffers != 1 or elements != len(layout) or
            struct.unpack_from(f"<{elements+2}I", raw, 16) != layout+(0, 0)):
        raise ValueError(f"{name}: expected an interleaved Kit model without morphs")
    pos = 24 + 4 * elements
    stride = 72 if elements == 7 else 52
    v = np.ndarray((count, 6), "<f4", raw, pos, (stride, 4))
    pos += count * stride
    buffers, size, width = struct.unpack_from("<3I", raw, pos)
    if buffers != 1 or size % 3 or width not in (2, 4):
        raise ValueError(name + ": unsupported index buffer")
    ix = np.frombuffer(raw, f"<u{width}", size, pos+12).reshape(-1, 3).astype(np.int32)
    pos += 12 + size * width
    slot_count, = struct.unpack_from("<I", raw, pos)
    pos += 4
    parts = []
    for _ in range(slot_count):
        remap, = struct.unpack_from("<I", raw, pos)
        pos += 4 + remap * 4
        lods, = struct.unpack_from("<I", raw, pos)
        pos += 4
        _, primitive, vb, ib, start, length = struct.unpack_from("<f5I", raw, pos)
        if primitive or vb or ib or not length or length % 3 or start % 3:
            raise ValueError(name + ": unexpected geometry layout")
        parts.append(ix[start//3:(start+length)//3])
        pos += 24 * lods
    triangles = np.concatenate(parts)
    if triangles.max() >= count or not np.isfinite(v).all():
        raise ValueError(name + ": invalid geometry")
    return v[:, :3].copy(), v[:, 3:].copy(), triangles, parts


@njit
def hierarchy(vertices, tris):
    # Depth-first bounding volume hierarchy. The escape index of a missed
    # node skips its entire subtree; traversing a ray needs no stack.
    n = len(tris)
    order = np.arange(n, dtype=np.int32)
    centres = np.empty((n, 3), np.float32)
    for i in range(n):
        for k in range(3):
            centres[i, k] = (vertices[tris[i, 0], k] + vertices[tris[i, 1], k]
                             + vertices[tris[i, 2], k]) / 3
    stack = np.empty((96, 3), np.int32)
    stack[0, 0], stack[0, 1], stack[0, 2] = 0, n, -1
    bounds = np.empty((2*n, 6), np.float32)
    nodes = np.zeros((2*n, 3), np.int32)
    top, cursor = 1, 0
    while top:
        top -= 1
        lo, hi, parent = stack[top, 0], stack[top, 1], stack[top, 2]
        if lo < 0:
            nodes[parent, 2] = cursor
            continue
        node = cursor
        cursor += 1
        axis, extent = 0, -1.
        for k in range(3):
            a, b, c, d = 1.e9, -1.e9, 1.e9, -1.e9
            for j in range(lo, hi):
                t = order[j]
                c = min(c, centres[t, k])
                d = max(d, centres[t, k])
                for z in range(3):
                    x = vertices[tris[t, z], k]
                    a = min(a, x)
                    b = max(b, x)
            bounds[node, k], bounds[node, k+3] = a, b
            if d-c > extent:
                axis, extent = k, d-c
        if hi-lo <= 7:
            nodes[node, 0], nodes[node, 1], nodes[node, 2] = lo, hi, cursor
            continue
        mid = (hi+lo)//2
        order[lo:hi] = order[lo:hi][np.argsort(centres[order[lo:hi], axis])]
        stack[top, 0], stack[top, 1], stack[top, 2] = -1, 0, node
        stack[top+1, 0], stack[top+1, 1], stack[top+1, 2] = mid, hi, node
        stack[top+2, 0], stack[top+2, 1], stack[top+2, 2] = lo, mid, node
        top += 3
    return bounds[:cursor], nodes[:cursor], tris[order]


@njit(inline="always")
def hit(v, tri, o, r, far):
    a,b,c = tri[0],tri[1],tri[2]
    ex,ey,ez = v[b,0]-v[a,0], v[b,1]-v[a,1], v[b,2]-v[a,2]
    fx,fy,fz = v[c,0]-v[a,0], v[c,1]-v[a,1], v[c,2]-v[a,2]
    x,y,z = r[1]*fz-r[2]*fy, r[2]*fx-r[0]*fz, r[0]*fy-r[1]*fx
    det = x*ex+y*ey+z*ez
    if abs(det) < 1.e-10:
        return far
    px,py,pz = o[0]-v[a,0],o[1]-v[a,1],o[2]-v[a,2]
    u = (px*x+py*y+pz*z)/det
    if u < 0. or u > 1.:
        return far
    qx,qy,qz = py*ez-pz*ey,pz*ex-px*ez,px*ey-py*ex
    w = (qx*r[0]+qy*r[1]+qz*r[2])/det
    if w < 0. or w+u > 1.:
        return far
    t = (qx*fx+qy*fy+qz*fz)/det
    return t if .00035 < t < far else far


@njit(parallel=True)
def occlusion(v, normals, tris, bounds, nodes, radius):
    # Cosine-weighted sunflower directions. Short rays resolve grime in
    # crevices; the longer integral covers overlapping shields and braces.
    result = np.zeros((len(v), 2), np.float32)
    for i in prange(len(v)):
        n = normals[i]
        tangent = np.empty(3)
        if abs(n[2]) < .92:
            tangent[0], tangent[1], tangent[2] = -n[1], n[0], 0.
        else:
            tangent[0], tangent[1], tangent[2] = 0., -n[2], n[1]
        tangent /= max(np.sqrt(tangent @ tangent), .0001)
        bitangent = np.cross(n.astype(np.float64), tangent)
        origin = v[i] + n*(.0004+.004*radius)
        sample = np.empty(3)
        inv = np.empty(3)
        for j in range(RAYS):
            t = (j+.5)/RAYS
            phase = j*2.39996323
            a,b,c = np.cos(phase)*np.sqrt(t),np.sin(phase)*np.sqrt(t),np.sqrt(1.-t)
            for k in range(3):
                sample[k] = tangent[k]*a+bitangent[k]*b+n[k]*c
                inv[k] = 1./sample[k] if abs(sample[k])>1.e-10 else 1.e10
            distance = radius
            node = 0
            while node < len(nodes):
                enter, leave = 0., distance
                for k in range(3):
                    t0 = (bounds[node,k]-origin[k])*inv[k]
                    t1 = (bounds[node,k+3]-origin[k])*inv[k]
                    enter = max(enter,min(t0,t1))
                    leave = min(leave,max(t0,t1))
                if enter > leave:
                    node = nodes[node,2]
                    continue
                for m in range(nodes[node,0],nodes[node,1]):
                    distance = hit(v,tris[m],origin,sample,distance)
                node += 1
            result[i,0] += (1.-distance/radius)/RAYS
            result[i,1] += max(0.,1.-distance/(.24*radius))/RAYS
    return result

# Nacre is shared by painted and unpainted shells. Classify service covers
# by their entire welded island (absolute lateral position mirrors the pair).
# The reserved zero in alpha identifies blued, satin metal. Stock titanium
# still uses the next band and the two enamel families use the upper bands.
def covers(name, slot, centre, span):
    x, y, z = centre.T
    dx, dy, dz = span.T
    if (name, slot) == ('Sailhart', 3):
        # Replaceable skid above the rear nacelle. Keep the crest and saddle ivory.
        return (x > .64) & (y > 1.68) & (z < -.52) & (dz > .72)
    if (name, slot) == ('Pursuer', 4):
        # Removable shoulder cover above the bellows, not the face plate.
        return (x > .66) & (y > 1.64) & (z > 0.) & (dx > .65) & (dz > .8)
    if (name, slot) == ('Caiman', 2):
        # Pair of lower chine guards below the wing pivots.
        return (y < -.08) & (dz > .64) & (dx > .37)
    return np.zeros(len(centre),dtype=bool)


def components(p, normals, parts, name):
    # Weld UV splits only inside one material. A part gets a consistent
    # finish family, including disconnected islands on the back of a plate.
    edge = np.zeros(len(p))
    batch = np.zeros(len(p))
    for slot,triangles in enumerate(parts):
        ids, local = np.unique(triangles.ravel(), return_inverse=True)
        _, weld = np.unique(np.rint(p[ids]*1.e4).astype(np.int32), axis=0, return_inverse=True)
        weld = weld.ravel()
        t = weld[local.ravel()].reshape(-1,3)
        n = int(weld.max())+1
        graph = coo_matrix((np.ones(t.size), (t.ravel(),np.roll(t,1,axis=1).ravel())), shape=(n,n))
        count, island = connected_components(graph, directed=False)
        groups = island[weld]
        low, high = np.full((count,3),1.e8), np.full((count,3),-1.e8)
        np.minimum.at(low,groups,p[ids])
        np.maximum.at(high,groups,p[ids])
        centre = (low+high)*.5
        centre[:,0] = abs(centre[:,0])
        key = np.rint(centre*8) @ [1.,19.,103.] + np.rint((high-low)*19) @ [73.,149.,11.]
        finish = .5+.48*np.sin(key*1.3247)
        service = covers(name,slot,centre,high-low)
        if np.any(service):
            print(name,'service panels',np.count_nonzero(service),flush=True)
            finish[service] = 0.
        batch[ids] = finish[groups]
        # Signed change of normal along an edge separates a convex rolled
        # lip from a recessed corner. UV splits share the same bevel mask.
        nn = np.zeros((n,3))
        np.add.at(nn, weld, normals[ids])
        nn /= np.maximum(np.linalg.norm(nn,axis=1,keepdims=True), 1.e-7)
        points = np.zeros_like(nn)
        points[weld] = p[ids]
        a,b = graph.row,graph.col
        delta = points[b]-points[a]
        length = np.linalg.norm(delta,axis=1)
        bend = np.einsum('ij,ij->i',nn[b]-nn[a],delta)/np.maximum(length,1.e-6)
        bend *= np.minimum(1., .075/np.maximum(.001,length))
        ridge = np.zeros(n)
        np.maximum.at(ridge,a,bend)
        np.maximum.at(ridge,b,bend)
        edge[ids] = np.clip((ridge[weld]-.035)*1.8,0,1)
    return edge,batch


def bake(name):
    pos, normals, tri, parts = mesh(name)
    normals /= np.maximum(np.linalg.norm(normals,axis=1,keepdims=True),1.e-6)
    bounds,nodes,sorted_tris = hierarchy(pos,tri)
    radius = .052 if name == 'Puffer' else np.clip(np.linalg.norm(np.ptp(pos,axis=0))*.043,.135,.52)
    oc = occlusion(pos,normals,sorted_tris,bounds,nodes,float(radius))
    edge, batch = components(pos,normals,parts,name)
    data = np.column_stack((oc[:,0], oc[:,1], edge, batch))
    if not np.isfinite(data).all():
        raise ValueError(name + ': invalid bake')
    print(name,len(pos),len(tri),np.round(data.mean(0),3),flush=True)
    return np.uint8(np.clip(data*255+.5,0,255))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output', type=Path, help='Optional staging directory')
    args = parser.parse_args()
    set_num_threads(min(10,os.cpu_count() or 1))
    table = ['-- Generated by tools/frame_finish.py. First texel, vertex count.', 'return {']
    buffers = []
    cursor = 0
    for name in MODELS:
        pixels = bake(name)
        table.append(f'    ["Models/{name}.mdl"]={{{cursor},{len(pixels)}}},')
        buffers.append(pixels)
        cursor += len(pixels)
    height = 1 << ((cursor-1)//WIDTH).bit_length()
    atlas = np.zeros((height*WIDTH,4),np.uint8)
    atlas[:cursor] = np.concatenate(buffers)
    image = args.output or ROOT/'assets/Textures/Tideforge'
    script = args.output or ROOT/'scripts/Game'
    image.mkdir(exist_ok=True, parents=True)
    Image.fromarray(atlas.reshape(height, WIDTH, 4)).save(image/'FrameFinish.png')
    table.extend([f'    width={WIDTH}, height={height}', '}', ''])
    (script/'FrameFinishData.lua').write_text('\n'.join(table),encoding='utf8',newline='\n')
    print('Atlas',WIDTH,height,cursor,flush=True)


if __name__ == '__main__':
    main()
