"""Convolve beta.79 ReflectionCapture linear HDR with a GGX distribution.

All mipmaps keep coverage premultiplied (an open sky texel is transparent).
Rows are top-to-bottom; +X,-X,+Y,-Y,+Z,-Z are the six native view directions.
Usage: python -B tools/play.py --survey-probes
"""
from pathlib import Path
import struct
import numpy as np

ROOT = Path(__file__).resolve().parents[2]
INPUT = ROOT/'.cache/play/probe-raw'
TARGET = ROOT/'assets/Reflections'
RES, LEVELS, TAPS = 256, 9, 256
NORMAL = np.repeat(np.eye(3, dtype=np.float32), 2, axis=0)
NORMAL[1::2] *= -1
UP = np.array([(0,1,0),(0,1,0),(0,0,-1),(0,0,1),(0,1,0),(0,1,0)], dtype=np.float32)
RIGHT = np.cross(UP, NORMAL)

def unit(x):
    return x / np.maximum(1.e-8,np.sqrt((x*x).sum(-1,keepdims=True)))

def load(name):
    cube = np.stack([np.fromfile(INPUT/f'Mirror_{name}_{n}.f32', '<f4').reshape(RES,RES,4)
                     for n in range(6)])
    assert np.isfinite(cube).all() and np.ptp(cube[:,:,:,:3])>.02, 'invalid target'
    assert cube[:,:,:,3].min()>=0 and cube[:,:,:,3].max()<=1
    assert all(np.ptp(x)>.0001 for x in cube[:,:,:,:3]) and len({x.tobytes() for x in cube})==6
    return np.clip(cube,0,65504.)

def directions(index, res):
    f = (np.arange(res,dtype='f')+.5)*(2./res)-1
    x,y = np.meshgrid(f,f)
    return unit(NORMAL[index]+x[...,None]*RIGHT[index]-y[...,None]*UP[index]).reshape(-1,3)

def lookup(cube, q):
    # Remap each sample across adjacent cube faces, avoiding face-clamped mip seams.
    n = cube.shape[1]
    ax = np.abs(q)
    x,y,z = np.moveaxis(q, -1,0)
    a,b,c = np.moveaxis(ax, -1,0)
    u0 = (a>=b)&(a>=c)
    v0 = (~u0)&(b>=c)
    face = np.where(u0,x<0,np.where(v0,2+(y<0),4+(z<0)))
    inv = (.5*n)/np.maximum(np.maximum(a,b),c)
    u = np.where(u0,np.where(x>=0,-z,z),np.where(v0,x,np.where(z>=0,x,-x)))
    v = np.where(v0,np.where(y>=0,z,-z),-y)
    i = np.clip(u*inv+.5*n,0,n-1).astype('i')
    j = np.clip(v*inv+.5*n,0,n-1).astype('i')
    return cube[face,j,i]

def samples(level):
    alpha2 = (level/(LEVELS-1))**4
    rev = np.array([int(f'{n:08b}'[::-1],2)/TAPS for n in range(TAPS)])
    phi = 2*np.pi*np.arange(TAPS)/TAPS
    cos2 = (1.-rev)/(1.+(alpha2-1.)*rev)
    keep = cos2>.5
    sin2theta = 2.*np.sqrt(cos2*(1-cos2))
    z = 2.*cos2-1
    kernel = np.array([sin2theta*np.cos(phi),sin2theta*np.sin(phi),z],dtype='f').T[keep]
    # Match each ray's solid angle to the source mip, so that hot luminaires remain stable.
    pdf = alpha2/(4.*np.pi*(cos2*(alpha2-1)+1)**2)
    area = 4.*np.pi/(6.*RES*RES)
    lod = np.clip(np.rint(.5*np.log2(1./(TAPS*pdf*area))),0,6).astype('i')[keep]
    return [(r,kernel[lod==r]) for r in np.unique(lod)],float(z[keep].sum())

def convolve(pyramid, face, level):
    side = RES>>level
    normals = directions(face,side)
    light = np.zeros((len(normals),4),dtype='f')
    up = UP[face]
    weights,total = samples(level)
    tangent = unit(np.cross(up,normals))
    basis = np.stack((tangent,np.cross(normals,tangent),normals),axis=1)
    for lod,taps in weights:
        for start in range(0,len(normals),1024):
            rows = slice(start,start+1024)
            rays = taps @ basis[rows]
            rgba = lookup(pyramid[lod], rays)
            light[rows] += np.einsum('bti,t->bi',rgba,taps[:,2])
    return (light/total).reshape(side,side,4)

def export(name):
    cube = load(name)
    for index in range(6):
        assert np.array_equal(lookup(cube,directions(index,RES)).reshape(RES,RES,4),cube[index])
    chain = [cube]
    for level in range(1,7):
        size = RES>>level
        chain.append(chain[-1].reshape(6,size,2,size,2,4).mean((2,4)))
    # DDSD_CAPS | HEIGHT | WIDTH | PIXELFORMAT | MIPMAPCOUNT. A16B16G16R16F.
    header = [124,0x21007,RES,RES,RES*8,1,LEVELS]+[0]*11
    header += [32,4,113,64,0xff0000,0xff00,0xff,0xff000000,0x401008,0xfe00,0,0,0]
    out = bytearray(struct.pack('<4s31I',b'DDS ',*header))
    for index in range(6):
        out.extend(cube[index].astype('<f2').tobytes())
        for level in range(1,LEVELS):
            out.extend(convolve(chain,index,level).astype('<f2').tobytes())
    assert len(out)==128+48*sum((RES>>i)**2 for i in range(LEVELS))
    TARGET.mkdir(exist_ok=True)
    (TARGET/f'{name}.dds').write_bytes(out)
    (TARGET/f'{name}.xml').write_text(
        f'<cube name="{name}.dds">\n    <filter mode="trilinear" />\n    <quality low="0" />\n'
        '    <srgb enable="false" />\n</cube>\n', encoding='utf8')
    print(f'{name} 6 x {RES}x{RES} RGBA16F, {LEVELS} levels, peak={cube.max():.3f}, '
          f'coverage={cube[...,3].mean():.3f}, bytes={len(out)}',flush=True)

if __name__=='__main__':
    for label in ('Archive','Foundry','Causeway'):
        export(label)
