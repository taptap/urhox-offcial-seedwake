"""Fit the original 守灯 V6 portrait and V7 costume to the playable rig.

Run from the game root with Neris.glb from --tailor and both 守灯 GLBs:
  npm install --prefix .amp/in/yulan-tools --no-save --ignore-scripts meshoptimizer@1.0.1
  python -B tools/yulan.py
  python -B tools/neris.py outfit
"""
import io
import subprocess
import sys
import numpy as np
from PIL import Image
from scipy.spatial import cKDTree
from neris import SLOTS, play

sys.path.insert(0, str(play.ROOT/'scripts/_proc/atelier'))
from Scan import ease, unit, project
from Transfer import GLB, armature, folder, vertex, write_skin

textures = project/'assets/Textures/Yulan'
# Meshoptimizer keeps original corners (UV, tangents and authored weights). Do not
# collapse the boundary between separately drawn panels, particularly the jaw.
reduce_mesh = '''
import fs from 'node:fs';
import { MeshoptSimplifier as m } from 'meshoptimizer';
await m.ready;
const [n,goal,border] = process.argv.slice(1).map(Number);
const b = fs.readFileSync(0);
const v = new Float32Array(b.buffer,b.byteOffset,3*n);
const a = new Float32Array(b.buffer,b.byteOffset+12*n,5*n);
const f = new Uint32Array(b.buffer,b.byteOffset+32*n,(b.length-32*n)/4);
const [t] = m.simplifyWithAttributes(f,v,3,a,5,
    [.002,.002,.002,.4,.4],null,goal*3,.1,border ? ['LockBorder'] : []);
process.stdout.write(Buffer.from(t.buffer,t.byteOffset,t.byteLength));
'''

# Mesh and material indices differ between the two exports. Keep the entire
# V6 head, down to its original neck ring, so no patch across the cheeks is needed.
portrait = {1:3700,2:1350,3:4200,4:680,5:640,6:360,
            23:3100,24:3100,25:{25:18800,26:25900,27:1293}}
# V7 mesh 25 (Ink) is a second fringe fitted to the lower V7 hairline, not the pin.
costume = {7:10100,8:1800,9:1350,10:450,11:380,19:1250,
           23:{21:57000,22:1600},24:1900,26:1420,27:960,28:780}
# The scalp shares UVs across both sculpts. Keep V6's jaw seam, but take
# the ink black locks and jade tie from the V7 atlas.
face_maps = {26:('Skin',2048),22:('Iris',1024),25:('Crown',None),27:('Neck',512)}
cloth_maps = {21:('Sail',4096),22:('Lining',512),7:('Silk',512),23:('Crown',2048)}


def images(blob,maps):
    def read(idx,size):
        doc=blob.data
        entry=doc['images'][doc['textures'][idx]['source']]
        view=doc['bufferViews'][entry['bufferView']]
        start=blob.start+view['byteOffset']
        im=Image.open(io.BytesIO(blob.binary[start:start+view['byteLength']])).convert('RGB')
        if im.width>size: im=im.resize((size,size),Image.Resampling.LANCZOS)
        return im
    textures.mkdir(exist_ok=True)
    for i,(key,size) in maps.items():
        if size is None: continue
        mat=blob.data['materials'][i]
        pbr=mat['pbrMetallicRoughness']
        # Export directly from the GLB: no second JPEG encode, and full Vulkan mip chains.
        read(pbr['baseColorTexture']['index'],size).convert('RGBA').save(textures/(key+'.png'))
        # Preserve sRGB for colour and linear filtering for normal XY / roughness / metal.
        for suffix in ('','Detail'):
            cfg=(textures.parent/'Neris'/('Normal.xml' if suffix else 'BaseColor.xml')).read_text('utf8')
            if key=='Silk': cfg=cfg.replace('clamp','wrap')
            (textures/(key+suffix+'.xml')).write_text(cfg,encoding='utf8',newline='\n')
        side=size if key=='Skin' else max(512,size//2)
        if 'normalTexture' in mat:
            normal=read(mat['normalTexture']['index'],side)
        else:
            normal=Image.new('RGB',(side,side),(128,128,255))
        if 'metallicRoughnessTexture' in pbr:
            finish=read(pbr['metallicRoughnessTexture']['index'],side)
        else:
            finish=Image.new('RGB',(side,side),(255,round(255*pbr['roughnessFactor']),0))
        Image.merge('RGBA',normal.split()[:2]+finish.split()[1:]).save(textures/(key+'Detail.png'))


def simplify(blob,part,target,border,*,weld=False):
    a=part['attributes']
    p,n=(blob.array(a[k]) for k in ('POSITION','NORMAL'))
    uv=blob.array(a['TEXCOORD_0']) if 'TEXCOORD_0' in a else np.zeros((len(p),2),'f4')
    tri=blob.array(part['indices']).astype('<u4')
    if weld:
        # Subdivision exports can split nearly every corner, even on smooth
        # regions. Keep a source index so attributes stay on their UV island.
        _,first,index=np.unique(np.c_[p,uv].round(5),axis=0,return_index=True,return_inverse=True)
        p,n,uv=p[first],n[first],uv[first]
        tri=index[tri].astype('<u4')
    if tri.size>3*target:
        data=p.tobytes()+np.c_[n,uv].astype('<f4').tobytes()+tri.tobytes()
        raw=subprocess.check_output(['node','--input-type=module','-e',reduce_mesh,str(len(p)),str(target),str(int(border))],
                                    input=data,cwd=project/'.amp/in/yulan-tools')
        tri=np.frombuffer(raw,'<u4')
    ids,faces=np.unique(tri.ravel(),return_inverse=True)
    assert len(faces)>0 and ids[-1]<len(p)
    arr=np.zeros(len(ids),vertex)
    arr['p'],arr['n'],arr['uv']=p[ids],n[ids],uv[ids]
    if weld: ids=first[ids]
    if 'TANGENT' in a:
        arr['t']=blob.array(a['TANGENT'])[ids]
    else:
        arr['t'][:,3]=1
    # V6 also contains isolated zero tangents at two scalp UV splits.
    missing=~arr['t'][:,:3].any(axis=1)
    normal=arr['n'][missing]
    axis=np.eye(3)[np.argmin(abs(normal),axis=1)]
    arr['t'][missing,:3]=unit(np.cross(normal,axis))
    # Mirror both exports together, including winding and tangent handedness.
    for key in ('p','n','t'): arr[key][:,0]*=-1
    arr['t'][:,3]*=-1
    return arr,faces.reshape(-1,3)[:,::-1],ids


def fit(p,cloth):
    """T to A, matching shoulder/elbow/wrist and the planted boot centres."""
    x,y,z=p.T
    s=np.sign(x)
    u=abs(x)
    # The back of the yoke extends wider than the shoulder. Keep the lower
    # edge with the back, rather than folding it down with the arm.
    sleeve=ease(.112,.238,u)*ease(1.225,1.302,y)*ease(-.089,-.041,z+.26*np.maximum(0,u-.192))
    sleeve=np.maximum(sleeve,ease(.207,.235,u)*ease(1.223,1.259,y))
    swing=np.interp(u,[.157,.396,.641,.82],[1.066,1.066,.91,.91])
    cx=np.interp(u,[.157,.396,.641,.82],[.157,.269,.399,.49])
    cy=np.interp(u,[.157,.396,.641,.82],[1.334,1.132,.966,.829])
    cz=np.interp(u,[.157,.396,.641,.82],[.011,.003,.057,.073])
    dy=y-1.334
    arm=np.c_[s*(cx+np.sin(swing)*dy),cy+np.cos(swing)*dy,cz+z-.026]
    # Close the wider stance of the turntable model without scaling the boots.
    dx=np.interp(y,[.11,.44,.51,.86,1.],[.047,.033,.021,.004,0.])
    dz=np.interp(y,[.1,.46,.58,.92,1.28,1.435],[.044,.025,.037,.034,.023,0.])
    body=p-np.c_[s*dx*ease(0.,.088,u),np.zeros_like(y),dz]*(1.-cloth[:,None])
    return body+(arm-body)*sleeve[:,None],sleeve


def outfit(arr,ids,weights,joints):
    src=arr['p'].astype(float)
    x,y,z=src.T
    u=abs(x)
    cloth=(weights*((ids>0)&(ids<=56))).sum(1)
    arr['p'],sleeve=fit(src,cloth)
    # Carry the tangent frame through the same nonlinear bind-pose change.
    jac=np.stack([(fit(src+e,cloth)[0]-fit(src-e,cloth)[0])*5000 for e in np.eye(3)*.0001],axis=2)
    normal=np.linalg.solve(jac.transpose(0,2,1),arr['n'][:,:,None])[:,:,0]
    arr['n']=unit(normal)
    arr['t'][:,:3]=unit(np.einsum('ijk,ik->ij',jac,arr['t'][:,:3]))
    arr['c'][:,1]=np.rint(cloth*255).clip(0,255)
    arr['c'][:,0]=np.rint(255*np.maximum(ease(.438,.449,u),(y>1.385)&(u<.083)))
    # Identify exposed forearms in the T pose, separately from the cream cuffs.
    arr['c'][:,2]=np.rint(255*ease(.447,.469,u)*ease(.596,.58,u))
    w=np.zeros((len(arr),len(joints)),'f4')
    def mix(bone,a):
        w[:]*=1.-a[:,None]
        w[:,joints[bone]]+=a
    w[:,joints['Pelvis']]=1.
    for name,low,high in [('Spine',.951,1.08),('Ribs',1.065,1.197),('Chest',1.19,1.27),('Neck',1.373,1.439)]:
        mix(name,ease(low,high,y))
    mix('Head',ease(1.427,1.478,y)*ease(.088,.04,u))
    for s,side in ((-1,'L'),(1,'R')):
        half=s*x>=0
        thigh=half*ease(.973,.804,y)*ease(.0,.047,u+np.maximum(0,.839-y))
        mix('Thigh'+side,thigh)
        mix('Shin'+side,half*ease(.581,.413,y))
        mix('Ankle'+side,half*ease(.161,.075,y))
        mix('Toe'+side,half*ease(.094,.158,z)*ease(.128,.032,y))
        # The loose tabs by the hip follow the existing cloth constraints.
        tab=half*ease(.122,.173,u)*ease(.1,.145,z)*ease(.972,.885,y)*ease(.732,.826,y)
        mix('Sash'+side+'2',tab*.31)
        mix('Clavicle'+side,half*ease(.065,.146,u)*ease(1.21,1.323,y)*ease(1.465,1.391,y))
        mix('Arm'+side,half*sleeve)
        mix('Fore'+side,half*ease(.331,.456,u))
        mix('Hand'+side,half*ease(.606,.677,u))
        finger=np.abs(z[:,None]-[-.009,.016,.042,.066]).argmin(1)
        for k in range(4):
            for seg,t in enumerate((.726,.756,.788)):
                mix(f'Digit{k}{side}{seg}',half*(finger==k)*ease(t-.019,t+.018,u))
        thumb=half*ease(.067,.092,z)*ease(.659,.699,u)
        mix('Thumb'+side+'0',thumb)
        mix('Thumb'+side+'1',thumb*ease(.704,.74,u))
    # Reproject the whole mantle to the same five simulated chains. Both
    # layers of every fold use the same four links at a given height/width.
    k=np.where(cloth>0)[0]
    across=2.+1.92*np.clip(x[k]/np.interp(y[k],[.54,.78,1.14],[.275,.3,.222]),-1,1)
    along=np.clip((1.255-y[k])*6.05,0,4.999)
    w[k]*=1.-cloth[k,None]
    grid=np.array([[joints[f'M{a}_{b}'] for b in range(6)] for a in range(5)])
    for i in (0,1):
        for j in (0,1):
            target=grid[across.astype(int)+i,along.astype(int)+j]
            w[k,target]+=cloth[k]*(1.-abs(across%1-i))*(1.-abs(along%1-j))
    arr['b']=np.argsort(-w,axis=1,kind='stable')[:,:4]
    arr['w']=np.take_along_axis(w,arr['b'],axis=1)


def head(arr,i,ids,weights,joints):
    y=arr['p'][:,1]
    arr['b'][:,0]=joints['Head']
    arr['w'][:,0]=1.
    if i in (7,8,9,10,11,20):
        # The showcase uses a single braid. Average the two symmetrical live
        # chains, with the crown firmly attached even during a sharp turn.
        amount=(weights*((ids>=58)&(ids<=66))).sum(1)*ease(1.664,1.597,y)
        t=np.clip((1.637-y)/.046,0,6.9999)
        pair=np.array([[joints[f'Plait{s}{k}'] for k in range(8)] for s in ('L','R')])
        for a in (0,1):
            for b in (0,1):
                arr['b'][:,a*2+b]=pair[a,t.astype(int)+b]
                arr['w'][:,a*2+b]=.5*(1-abs(t%1-b))
        crown=amount<.999
        arr['b'][crown,2]=joints['Head']
        arr['w'][crown,:2]*=2.*amount[crown,None]
        arr['w'][crown,2]=1.-amount[crown]
        arr['w'][crown,3]=0.


def repair_normals(arr,faces):
    # A few split normals on V6 point along the forehead and cheeks. A single
    # bad corner shades a whole fan after reduction. Only fix smooth, front-facing
    # fans; keep the sculpt, UVs, and sharp edges around the eyes and mouth.
    a,b,c=arr['p'][faces].transpose(1,0,2)
    face=unit(np.cross(b-a,c-a))
    fan=np.zeros_like(arr['n'])
    for corner in faces.T: np.add.at(fan,corner,face)
    degree=np.bincount(faces.ravel())
    smooth=(degree>=4)&(np.linalg.norm(fan,axis=1)>.99*degree)
    normal=unit(fan)
    bad=smooth&(normal[:,2]>.8)&((normal*arr['n']).sum(1)<.9)
    n,t=normal[bad],arr['t'][bad,:3]
    arr['n'][bad]=n
    arr['t'][bad,:3]=unit(t-n*(t*n).sum(1,keepdims=True))


def cavities(groups,fringe):
    """Short-range sky occlusion at the nostrils, sockets, ears and hairline.
    Integrate facing triangle solid angles, not shadows from a particular sun."""
    panels=[item for key in ('Skin','Crown','Neck','Iris') for item in groups['Yulan'+key]]
    surface=sum(len(f) for _,f in panels)
    a,b,c=np.concatenate([arr['p'][f] for arr,f in panels+fringe]).transpose(1,0,2)*1000
    points=(a+b+c)/3
    faces=np.cross(b-a,c-a)*.5
    area=np.linalg.norm(faces,axis=1)
    tree=cKDTree(points)
    for arr,_ in panels:
        p=arr['p']*1000
        for start in range(0,len(p),512):
            idx=slice(start,start+512)
            pairs=cKDTree(p[idx]).sparse_distance_matrix(tree,19.,output_type='coo_matrix')
            i,j,d=pairs.row,pairs.col,pairs.data
            ray=points[j]-p[idx][i]
            above=np.maximum(0,(ray*arr['n'][idx][i]).sum(1)-.18)
            # The short hair stays fixed to the head. Both sides of a lock
            # partially occlude light; the swinging plait must not bake in.
            facing=-(ray*faces[j]).sum(1)
            facing=np.where(j<surface,np.maximum(0,facing),.55*abs(facing))
            solid=above*facing/((d*d+.12)*(np.pi*d*d+area[j]+.1))
            obscured=np.bincount(i,solid*ease(19,8,d),minlength=len(p[idx]))
            arr['c'][idx,2]=np.rint(255*(1-np.exp(-obscured)))


def comb(crown,fringe):
    """The scalp's UV islands don't run along the hair. Store the local
    direction of nearby guides in the two unused colour channels instead."""
    guides=np.concatenate([a for a,_ in fringe])
    centres=(guides['p'][::2]+guides['p'][1::2])*.5
    along=np.cross(guides['n'][::2],guides['t'][::2,:3])
    distance,near=cKDTree(centres).query(crown['p'],k=12)
    weight=1/(1+(distance/.004)**2)
    flow=(along[near]*weight[:,:,None]).sum(1)/weight.sum(1,keepdims=True)
    t=crown['t'][:,:3]
    b=np.cross(crown['n'],t)*crown['t'][:,3:4]
    local=np.c_[(flow*t).sum(1),(flow*b).sum(1)]
    crown['c'][:,[1,3]]=np.rint(127.5*(1+local)).clip(0,255)


def strands(blob,i,*,knot=False):
    """Keep whole tapered locks. Triangle reduction breaks thin tubes into flakes."""
    part,=blob.data['meshes'][i]['primitives']
    attrs=part['attributes']
    pos=blob.array(attrs['POSITION'])*[-1,1,1]
    tri=blob.array(part['indices']).reshape(-1,3).astype(int)
    # Blender exports each capped tube as consecutive rings, with the first
    # triangle linking corners 0, 1 and sides+1. A new tube reuses no indices.
    sides=tri[0,2]-1
    high=np.maximum.accumulate(tri.max(1))[:-1]
    starts=np.r_[0,high[tri[1:].min(1)>high]+1]
    ends=np.r_[starts[1:],len(pos)]
    assert sides in (4,6) and not np.any((ends-starts)%sides)
    tone=blob.data['materials'][part['material']]['pbrMetallicRoughness']['baseColorFactor'][0]
    rng=np.random.default_rng(1701+i)
    # Split off the rigid knot at the same height as the Head/Plait blend.
    # Sample whole guides without a fixed stride: the GLB interleaves thick
    # and fine fibres, so every fourth one would leave a row of thick spikes.
    if i==20:
        fixed=np.minimum.reduceat(pos[:,1],starts)>=1.664
        starts,ends=starts[fixed==knot],ends[fixed==knot]
    # Trade density for tighter curves in the fine cheek wisps and parting.
    if i in (14,15): fraction,step=.46,1
    elif i<16: fraction,step=1.,2
    elif i<20: fraction,step=.36,2
    else: fraction,step=(.7 if knot else .25),2
    take=np.sort(rng.choice(len(starts),round(fraction*len(starts)),replace=False))
    vertices=[]
    indices=[]
    samples=[]
    offset=0
    for start,end in zip(starts[take],ends[take]):
        rings=pos[start:end].reshape(-1,sides,3)
        # Retain both endpoints and the original width profile of each lock.
        last=len(rings)-1
        pick=np.unique(np.r_[np.arange(0,last,step),last])
        rings=rings[pick]
        path=rings.mean(1)
        width=np.linalg.norm(rings[:,0]-path,axis=1)
        if knot: width*=rng.uniform(.54,.92)
        along=unit(np.gradient(path,axis=0))
        radial=(path-[0,1.586,.021])*[1.52,1,1]
        if i==20:
            # The moving braid turns from the high knot down behind the neck.
            radial=path-np.c_[np.zeros(len(path)),np.minimum(path[:,1],1.688),
                              np.interp(path[:,1],[1.55,1.69],[-.137,-.064])]
        across=unit(np.cross(along,radial))
        flip=(across[1:]*across[:-1]).sum(1)<0
        across[1:]*=np.cumprod(np.where(flip,-1,1))[:,None]
        normal=unit(np.cross(across,along))
        count=len(path)
        strand=np.zeros((count,2),vertex)
        radius=np.rint(255000*width).clip(1,255)
        half=across*(radius/255000)[:,None]
        strand['p'][:,0]=path-half
        strand['p'][:,1]=path+half
        strand['n']=normal[:,None,:]
        strand['t'][:,:,:3]=across[:,None,:]
        strand['t'][:,:,3]=1
        strand['uv'][:,:,0]=[0,1]
        strand['uv'][:,:,1]=(pick/last)[:,None]
        # RGB: pigment, reflection variation, ribbon vs plait. A: radius in mm.
        strand['c'][:,:,:3]=[round(255*np.sqrt(tone/.04)),rng.integers(256),255]
        strand['c'][:,:,3]=radius[:,None]
        vertices.append(strand.reshape(-1))
        indices.append((offset+2*np.arange(count-1)[:,None]+[0,1,2,2,1,3]).reshape(-1,3))
        samples.append(np.repeat(start+pick*sides,2))
        offset+=2*count
    arr=np.concatenate(vertices)
    assert np.allclose(np.linalg.norm(arr['n'],axis=1),1.)
    return arr,np.concatenate(indices),np.concatenate(samples)


def lids(arr,lash):
    """V6 has separate corneas and lashes, but no blink clip. Store the travel
    from the upper lash roots to the tear line in bind space for Pose.shutter."""
    x,y,z=arr['p'].T*1000
    span=[16,19,22,25,30,35,40,44,46]
    top=np.interp(abs(x),span,[1568,1571,1574,1576,1577.6,1577.7,1577,1575.5,1574])
    bottom=np.interp(abs(x),span,[1568,1568.1,1568.5,1568.6,1568.5,1568.7,1570,1572,1574])
    travel=(top-bottom)/10
    if lash:
        arr['uv'][:,1]=travel
    else:
        blend=ease(-4,-.6,y-top)*ease(9,1,y-top)*ease(94,105,z)
        arr['c'][:,1]=np.rint(255*travel*blend)


def emit(key,groups,source,braid=None):
    parts=[]
    arrays=[]
    faces=[]
    offset=count=0
    for name,items in groups.items():
        first=count
        for a,f in items:
            arrays.append(a)
            faces.append(f+offset)
            offset+=len(a)
            count+=f.size
        centre=np.concatenate([a['p'] for a,_ in items]).mean(0)
        parts.append((name,first,count-first,centre))
    arr,tri=np.concatenate(arrays),np.concatenate(faces)
    rig=[]
    if source:
        arr['w']/=arr['w'].sum(1,keepdims=True)
        assert np.allclose(arr['w'].sum(1),1) and arr['w'].min()>=-1e-6
        rig=armature(source,arr)
        ids={name:i for i,(name,*_) in enumerate(rig)}
        for side,sign in (('L',-1),('R',1)):
            for j in range(8):
                idx=ids[f'Plait{side}{j}']
                name,_,_,lo,hi=rig[idx]
                delta=(sign*.01,.171,-.184) if j==0 else (0,-.046,-.003)
                if braid is not None:
                    delta=braid[j]-(braid[j-1] if j else [-sign*.009,1.466,.049])
                rig[idx]=(name,ids['Head'] if j==0 else idx-1,delta,lo,hi)
    assert all(np.isfinite(arr[k]).all() for k in arr.dtype.names)
    assert tri.max()<len(arr) and tri.min()>=0
    print(key,len(arr),'vertices',len(tri),'triangles',[(a,n//3) for a,_,n,_ in parts])
    write_skin(folder/(key+'.skin'),arr,tri,rig,parts)


def collect(version,budgets,maps,groups,fringe,joints):
    blob=GLB(project/f'docs/design/Seedwake/V{version}/Neris-Seedwake-V{version}.glb')
    if version==6:
        for i in (0,12,13,14,15,16,17,18):
            arr,f,_=strands(blob,i)
            fringe.append((arr,f))
    else:
        arr,f,_=strands(blob,20,knot=True)
        fringe.append((arr,f))
        arr,f,ids=strands(blob,20)
        a=blob.data['meshes'][20]['primitives'][0]['attributes']
        head(arr,20,blob.array(a['JOINTS_0'])[ids],blob.array(a['WEIGHTS_0'])[ids],joints)
        groups['YulanSilk'].append((arr,f))
    for i,budget in budgets.items():
        for part in blob.data['meshes'][i]['primitives']:
            material=part['material']
            joined=isinstance(budget,dict)
            if joined and material not in budget: continue
            target=budget[material] if joined else budget
            arr,f,kept=simplify(blob,part,target,joined)
            attrs=part['attributes']
            ids,w=(blob.array(attrs[field])[kept] for field in ('JOINTS_0','WEIGHTS_0'))
            key=maps[material][0] if material in maps else 'Trim'
            if key in ('Sail','Lining'):
                outfit(arr,ids,w,joints)
            else:
                head(arr,i,ids,w,joints)
            if key in ('Crown','Neck'):
                arr['c'][:,0]=255
            if key in ('Sail','Crown','Neck','Skin'):
                x,y,_=arr['p'].T
                collar=(abs(x)<.059)&(y>1.435)&(y<1.50)
                turn=ease(1.435,1.479,y[collar])
                arr['b'][collar]=[joints['Neck'],joints['Head'],0,0]
                arr['w'][collar]=np.c_[1.-turn,turn,np.zeros((len(turn),2))]
            if key=='Trim':
                pbr=blob.data['materials'][material]['pbrMetallicRoughness']
                color=pbr['baseColorFactor'][:3]
                arr['c'][:,:3]=np.round(255*np.power(color,1/2.2))
                arr['c'][:,3]=round(255*pbr.get('roughnessFactor',1))
                arr['uv'][:]=[pbr.get('metallicFactor',1),0]
            else:
                arr['c'][:,3]=255
            if key=='Skin': repair_normals(arr,f)
            if key=='Skin' or i==1: lids(arr,i==1)
            groups['Yulan'+key].append((arr,f))
    images(blob,maps)


def convert():
    source=GLB(folder/'Neris.glb')
    names=[source.data['nodes'][i]['name'] for i in source.data['skins'][0]['joints']]
    joints={key:i for i,key in enumerate(names)}
    groups={key:[] for key in SLOTS['Yulan']}
    fringe=[]
    collect(6,portrait,face_maps,groups,fringe,joints)
    collect(7,costume,cloth_maps,groups,fringe,joints)
    cavities(groups,fringe)
    for crown,_ in groups['YulanCrown']: comb(crown,fringe)
    emit('Yulan',groups,source)
    emit('YulanVeil',{'Filament':fringe},None)


if __name__=='__main__': convert()
