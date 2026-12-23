"""Bake Foglight B-Petal's static T-pose into the playable expedition rig.

Use the same Neris.glb and meshoptimizer installation as tools/yulan.py.
Run python -B tools/petal.py, then python -B tools/neris.py outfit.
"""
import hashlib
from types import SimpleNamespace
import numpy as np
from PIL import Image
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

from neris import SLOTS
from yulan import GLB, ease, emit, folder, project, simplify, unit, vertex
from Bind import framework
from Relax import fit_surface, library


source=project/'docs/design/Seedwake/Foglight-Tripo/B-Petal'
textures=project/'assets/Textures/Petal'
# The six small parts fit on one page with a shared tangent-space detail map.
atlas={18:('Vermilion',0,0),19:('Parchment',1024,0),13:('Tab',1024,1024),
       20:('Alloy',1536,1024),22:('Lantern',1536,1536),23:('Optic',1536,1792)}
slots={0:'Suit',1:'Suit',2:'Suit',3:'Suit',4:'Suit',6:'Silk',21:'Braid',
       24:'Skin',25:'Iris',26:'Lash',**{i:'Gear' for i in atlas}}
braid=np.array([[.073,1.644,-.161],[.123,1.557,-.196],[.159,1.466,-.179],
                [.184,1.378,-.162],[.202,1.294,-.158],[.211,1.204,-.153],
                [.22,1.118,-.149],[.265,1.025,-.145]])


def image(key):
    return Image.open(source/'Textures'/(key+'.png'))


def maps(key):
    base=image(key+'_BaseColor').convert('RGBA')
    normal=image(key+'_NormalGL')
    orm=image(key+'_ORM')
    if key!='Tresses': base.putalpha(orm.getchannel('R'))
    return base,Image.merge('RGBA',normal.split()[:2]+orm.split()[1:])


def bake_textures():
    textures.mkdir(exist_ok=True)
    limits={'Skin':2048,'Suit':4096,'Silk':2048,'Gear':1024,'Braid':512,'Iris':512,'Lash':512}
    def save(name,base,detail=None):
        for layer,im,cfg in (('',base,'BaseColor'),('Detail',detail,'Normal')):
            if im is None: continue
            limit=min(limits[name],1024) if layer else limits[name]
            # Metallic is data, not coverage. Premultiplying by it would
            # erase the normal and roughness on every nonmetallic surface.
            if max(im.size)>limit:
                bands=im.split()
                for channel,band in enumerate(bands):
                    # Match the first smaller mip for alpha-tested strands.
                    mask=channel==3 and not layer and name in ('Silk','Lash')
                    band.thumbnail((limit,limit),Image.Resampling.BOX if mask else Image.Resampling.LANCZOS)
                im=Image.merge('RGBA',bands)
            path=textures/(name+layer)
            im.save(path.with_suffix('.png'),compress_level=3)
            xml=(textures.parent/'Neris'/(cfg+'.xml')).read_text('utf8')
            if name=='Braid': xml=xml.replace('clamp','wrap')
            path.with_suffix('.xml').write_text(xml,encoding='utf8',newline='\n')
    for name,key in [('Skin','Petal'),('Suit','Costume'),('Silk','Tresses'),('Braid','Sable')]:
        save(name,*maps(key))
    save('Iris',image('Petal_Iris').convert('RGBA'))
    save('Lash',image('Petal_Lashes'))
    color=Image.new('RGBA',(2048,2048))
    detail=Image.new('RGBA',color.size,(128,128,39,0))
    for i,(key,x,y) in atlas.items():
        if i in (22,23):
            color.paste(image(key+'_Glass'),(x,y))
        else:
            a,b=maps(key)
            color.paste(a,(x,y))
            detail.paste(b,(x,y))
    save('Gear',color,detail)


def material(arr,mat,i,cloth):
    key=slots.get(i,'Trim')
    if key=='Trim':
        pbr=mat['pbrMetallicRoughness']
        if i==27:
            teeth=np.asarray(image('Petal_Mouth'))
            u,v=np.rint(arr['uv']*511).astype(int).T
            arr['c'][:,:3]=teeth[v,u]
        else:
            color=pbr['baseColorFactor'][:3]
            arr['c'][:,:3]=np.rint(255*np.power(color,1/2.2))
        arr['c'][:,3]=round(255*pbr.get('roughnessFactor',1))
        arr['uv'][:,0]=pbr.get('metallicFactor',1)
        arr['uv'][:,1]=cloth
    elif key=='Gear':
        name,x,y=atlas[i]
        size=image(name+('_Glass' if i in (22,23) else '_BaseColor')).size
        arr['uv']=([x+4,y+4]+arr['uv']*(np.array(size)-8))/2048
        arr['c'][:,1]=np.rint(255*cloth)
        arr['c'][:,2]=255 if i in (22,23) else 0
    elif key=='Suit':
        arr['c'][:,0]=255 if i==1 else 0
    return 'Petal'+key


def thumb_mask(u,y):
    # The thumb leans towards the index as it rises above the first web.
    return ease(.754,.726,u-.68*(y-1.399))*ease(.652,.69,u)


def glove(arm,u,y,z):
    """Bring the fanned T-pose tips back over the expedition finger chains."""
    # Blend the measured offsets across the web, not across the free tips.
    fan=ease(.747,.817,u)
    row=y-1.345
    little=ease(-.027,-.046,row)
    index=ease(.027,.045,row)
    middle=ease(-.009,.009,row)
    arm[:,0]+=fan*(.001+.006*middle+.012*index+.002*little)
    arm[:,1]+=fan*(.004-.006*little)
    arm[:,2]+=fan*(.001-.002*middle+.003*little-.009*index)
    # The thumb points up in the scan. Rotate its long axis into opposition
    # instead of twisting the cuff and the thumb through the same angle.
    thumb=thumb_mask(u,y)*ease(1.36,1.412,y)
    offset=np.c_[u-.700,y-1.392,z-.004]
    opposed=offset@np.array([[.55,-.17,-.68],[.01,-.79,.70],[-.69,-.45,-.42]])+[.410,.938,.108]
    arm+=(opposed-arm)*thumb[:,None]


def fit(p):
    """Shoulder, elbow, wrist and palm centres in the expedition rest pose."""
    x,y,z=p.T
    u,s=abs(x),np.sign(x)
    sleeve=ease(.102,.273,u)*ease(1.17,1.248,y)*ease(1.487,1.423,y)
    sleeve=np.maximum(sleeve,ease(.239,.295,u)*ease(1.18,1.236,y))
    swing=np.interp(u,[.36,.47,.655,.744],[1.065,.907,.907,.994])
    dx,dy=np.sin(swing),np.cos(swing)
    # Spread the roll beyond the forearm lamp, across both cuff seams.
    roll=1.571*ease(.61,.719,u)
    height=y-np.interp(u,[.16,.42,.49,.641,.74],[1.336,1.335,1.334,1.335,1.345])
    height*=1.-.22*ease(.672,.79,u)
    depth=z+.009
    radial=height*np.cos(roll)-depth*np.sin(roll)
    cx=np.interp(u,[.157,.409,.661,.749,.85],[.157,.269,.399,.452,.503])
    cy=np.interp(u,[.157,.409,.661,.749,.85],[1.334,1.132,.966,.902,.822])
    cz=np.interp(u,[.157,.409,.661,.749],[.011,.003,.057,.064])
    arm=np.c_[cx+dx*radial,cy+dy*radial,cz+depth*np.cos(roll)+height*np.sin(roll)]
    hand=u>.64
    if hand.any():
        palm=arm[hand]
        glove(palm,u[hand],y[hand],z[hand])
        arm[hand]=palm
    arm[:,0]*=s
    # Preserve the outspread coat and the width of the boot soles.
    inset=np.interp(y,[.15,.46,.68,.88],[.014,.011,.006,0.])
    body=p-np.c_[s*inset*ease(.0,.064,u),np.zeros_like(y),.006*ease(.6,.1,y)]
    return body+(arm-body)*sleeve[:,None],sleeve


def dress(arr,joints):
    p=arr['p'].astype(float)
    x,y,z=p.T
    u=abs(x)
    arr['p'],sleeve=fit(p)
    jac=np.stack([(fit(p+e)[0]-fit(p-e)[0])*5000 for e in np.eye(3)*.0001],axis=2)
    arr['n']=unit(np.linalg.solve(jac.transpose(0,2,1),arr['n'][:,:,None])[:,:,0])
    arr['t'][:,:3]=unit(np.einsum('ijk,ik->ij',jac,arr['t'][:,:3]))
    w=np.zeros((len(p),len(joints)),'f4')
    def mix(key,factor):
        w[:]*=1.-factor[:,None]
        w[:,joints[key]]+=factor
    w[:,joints['Pelvis']]=1.
    for key,a,b in [('Spine',.989,1.109),('Ribs',1.09,1.191),('Chest',1.177,1.262)]:
        mix(key,ease(a,b,y))
    # The scan joins the tunic and trousers at the waist. Follow the outer
    # folds around the leg, leaving the inner cylinder on the thigh.
    hem=ease(.984,.81,y)*ease(.597,.666,y)
    side_fold=ease(.141,.224,u)
    front=ease(.042,.159,z)*ease(.066,.16,u)
    skirt=hem*(.18*front+.045*side_fold)
    # Share the sewn centre between both hips; taper out the opposite leg
    # as soon as the two trouser legs separate below the saddle seam.
    thigh=ease(.967,.783,y)*ease(-.032,.10,u+np.maximum(0,.858-y))*(1.-.64*hem*side_fold)
    seam=.003+.038*ease(.81,.89,y)
    w*=1.-thigh[:,None]
    w[:,joints['ThighL']]=thigh*ease(seam,-seam,x)
    w[:,joints['ThighR']]=thigh*ease(-seam,seam,x)
    a=np.clip((.952-y)/.0448,0,5)
    # Source axes from the four metacarpals to their individual glove tips.
    axes=[(.747,1.309,.809,1.288),(.751,1.333,.834,1.325),
          (.752,1.356,.841,1.363),(.749,1.381,.822,1.404)]
    gap=.025+.010*ease(.75,.793,u)
    web=.001+.005*ease(.772,.749,u)
    dividers=[ease(-web,web,y-1.344-i*gap) for i in (-1,0,1)]
    fingers=-np.diff(np.column_stack([np.ones(len(p)),*dividers,np.zeros(len(p))]),axis=1)
    # Spread compression over a longer band on the inside of each bend.
    knee=.09+.09*ease(.042,-.041,z)
    elbow=.089+.060*ease(-.033,.053,z)
    for sign,side in ((-1,'L'),(1,'R')):
        half=sign*x>0
        mix('Shin'+side,half*ease(.49+knee,.49-knee,y))
        mix('Ankle'+side,half*ease(.199,.062,y))
        mix('Toe'+side,half*ease(.066,.145,z)*ease(.127,.048,y))
        mix('Clavicle'+side,half*ease(.074,.157,u)*ease(1.212,1.321,y)*ease(1.45,1.382,y))
        mix('Arm'+side,half*sleeve)
        mix('Fore'+side,half*ease(.405-elbow,.405+elbow,u))
        mix('Hand'+side,half*ease(.585,.726,u))
        for k,(x0,y0,x1,y1) in enumerate(axes):
            axis=unit(np.array([x1-x0,y1-y0]))
            along=(u-x0)*axis[0]+(y-y0)*axis[1]
            length=np.hypot(x1-x0,y1-y0)
            for j,t in enumerate((0.,.424,.747)):
                width=.018 if j==0 else .012
                mix(f'Digit{k}{side}{j}',half*fingers[:,k]*ease(-width,width,along-t*length))
        thumb=half*thumb_mask(u,y)*ease(1.368,1.403,y)
        mix('Thumb'+side+'0',thumb)
        mix('Thumb'+side+'1',thumb*ease(1.411,1.441,y+.42*(u-.714)))
    # Apply the cloth weights together so neither leg takes precedence at the split.
    w*=1.-skirt[:,None]
    for sign,side in ((-1,'L'),(1,'R')):
        for k in range(6):
            w[:,joints[f'Sash{side}{k}']]=ease(-.047,.047,sign*x)*skirt*np.maximum(0,1.-abs(a-k))
    mix('Neck',ease(1.369,1.466,y)*ease(.145,.078,u)*.57)
    mix('Head',ease(1.483,1.514,y))
    arr['b']=np.argsort(-w,axis=1,kind='stable')[:,:4]
    arr['w']=np.take_along_axis(w,arr['b'],axis=1)


def tailor(parts,joints):
    # Weld across material and UV boundaries only for the solve. Otherwise
    # the two sides of the same glove seam can choose different joints.
    arrays,triangles=zip(*parts)
    offsets=np.cumsum([0]+[len(a) for a in arrays])
    arr=np.concatenate(arrays)
    p,first,index=np.unique(arr['p'],axis=0,return_index=True,return_inverse=True)
    faces=index[np.concatenate([f+offset for f,offset in zip(triangles,offsets)])]
    edges=np.unique(np.sort(np.vstack([faces[:,[0,1]],faces[:,[1,2]],faces[:,[2,0]]]),axis=1),axis=0)
    surface=SimpleNamespace(p=p,faces=faces,edges=edges)
    skeleton=framework()
    order={name:i for i,name in enumerate(skeleton)}
    rig=library(skeleton)[:,[order[name] for name in joints]]
    bones,weights=arr['b'][first],arr['w'][first]
    weights/=weights.sum(1,keepdims=True)
    x,y,z=p.T
    active=(weights[:,1]>0)&(y<1.398)&(y>.064)
    # Preserve the smooth hinge behind the knee. A length-only solve can
    # keep the lengths of these edges by folding the trousers inside out.
    active&=(y<.305)|(y>.674)
    anchor=np.full(len(p),.012)
    anchor[(y>.71)&(y<.979)&(abs(x)<.29)]=.002
    anchor[(y>1.16)&(abs(x)>.09)&(z<.096)]=.002
    anchor[(y>1.02)&(y<1.22)&(abs(x)>.22)&(z>.015)]=.35
    bones,weights=fit_surface(surface,rig,bones,weights,active,anchor,272)
    # At the rolled cuff, bias each ring towards the same forearm/hand
    # blend. This keeps the thumb from folding the inner rim on bow draw.
    for side in ('L','R'):
        fore,hand='Fore'+side,'Hand'+side
        band=(bones==joints[fore]).any(1)&(bones==joints[hand]).any(1)
        wrist=skeleton[hand][1]
        along=(p[band]-wrist)@unit(wrist-skeleton[fore][1])
        turn=ease(-.085,.085,along)[:,None]
        ring=(bones[band]==joints[hand])*turn+(bones[band]==joints[fore])*(1.-turn)
        weights[band]+=.4*ease(.064,.012,abs(along))[:,None]*(ring-weights[band])
    dominant=bones[np.arange(len(p)),weights.argmax(1)]
    for name,i in joints.items():
        if name.startswith(('Digit','Thumb')):
            assert (dominant==i).any(),f'No glove vertices follow {name}'
    for a,start,end in zip(arrays,offsets,offsets[1:]):
        a['b']=bones[index[start:end]]
        a['w']=weights[index[start:end]]


def portrait(arr,joints,name):
    # The facial animation clips use local translations for gaze, brows and
    # mouth corners. Their offsets can be applied to the new face unchanged.
    x,y,z=arr['p'].T*1000
    x=x+1.35
    u=abs(x)
    if name.startswith('Petal.Iris'):
        arr['b'][:,0]=joints['Eye'+name[-1]]
    elif name=='Petal.Skin':
        turn=ease(1415,1478,y)
        brow=.58*np.exp(-((y-1578)/9)**2-((u-33)/19)**2)*ease(87,104,z)
        corner=.52*np.exp(-((y-1499)/8)**2-((u-19)/12)**2)*ease(101,113,z)
        arr['b'][:,1]=joints['Neck']
        arr['w'][:,1]=1.-turn
        for key,index,weight in [('Brow',2,brow),('Corner',3,corner)]:
            arr['b'][:,index]=np.where(x<0,joints[key+'L'],joints[key+'R'])
            arr['w'][:,index]=weight
        arr['w'][:,0]=turn-brow-corner
    if name in ('Petal.Skin','Petal.Lashes'):
        # Trace the aperture of HEAD_02 in millimetres. Stay on the upper
        # side of the tear line; the lower lashes must not travel downwards.
        span=[18,21,23,26,30,33,36,40,43,46,51]
        top=np.interp(u,span,[1553,1555,1556.1,1558.1,1559.8,1560.2,1560.1,1559.3,1557.8,1556,1556])
        gap=np.interp(u,span,[0,1.3,3.3,6.2,8.8,9.4,9.2,7.9,4.6,0.,0.])
        close=ease(-np.maximum(1.,gap*.74),-.4,y-top)*ease(94,102,z)
        if name=='Petal.Skin': close*=ease(13,1,y-top)
        arr['c'][:,1]=np.rint(255*close*gap/10)


def plait(arr,joints):
    # Both simulated rails follow one curved braid. Keep the ribbon and
    # the roots fixed to the head; the tip is free above the right hip.
    y=arr['p'][:,1]
    free=ease(1.648,1.558,y)
    arr['p'][:,2]-=.025*ease(1.55,1.35,y)
    t=np.interp(-y,-braid[:,1],np.arange(8)).clip(0,6.9999)
    rails=np.array([[joints[f'Plait{s}{k}'] for k in range(8)] for s in 'LR'])
    for a in (0,1):
        for b in (0,1):
            arr['b'][:,2*a+b]=rails[a,t.astype(int)+b]
            arr['w'][:,2*a+b]=.5*(1.-abs(t%1-b))
    fixed=free<1
    arr['b'][fixed,2]=joints['Head']
    arr['w'][fixed,:2]*=2.*free[fixed,None]
    arr['w'][fixed,2]=1.-free[fixed]
    arr['w'][fixed,3]=0.


def mantle(arr,joints):
    # Reuse the left half of the five-chain mantle. Move the flying edge
    # behind the elbow without moving the anchor on the shoulder brooch.
    x,y,z=arr['p'].T
    loose=ease(1.326,1.168,y)
    x+=loose*np.maximum(0,-x-.115)*.39
    z-=.035*loose
    width=np.interp(y,[.63,.96,1.24],[.31,.233,.159])
    col=(2+2*x/width).clip(0,3.999)
    end=.455+.05*(2-col)**2
    row=((1.255-y)*5/(1.255-end)).clip(0,4.999)
    grid=np.array([[joints[f'M{i}_{j}'] for j in range(6)] for i in range(5)])
    for a in (0,1):
        for b in (0,1):
            arr['b'][:,2*a+b]=grid[col.astype(int)+a,row.astype(int)+b]
            arr['w'][:,2*a+b]=(1.-abs(col%1-a))*(1.-abs(row%1-b))
    seam=loose<1
    least=arr['w'][seam].argmin(1)
    arr['w'][seam]*=loose[seam,None]
    arr['b'][seam,least]=joints['Chest']
    arr['w'][seam,least]=1.-loose[seam]
    return loose


def filaments(arr,faces):
    """Collapse each three-sided flyaway ring to a camera-facing ribbon.
    Blender reorders vertices. Short edges identify rings, not array order.
    """
    v=arr['p']
    edges=np.linalg.norm(v[faces]-v[faces[:,[1,2,0]]],axis=2)
    side=edges.argmin(1)
    a,b=faces[np.arange(len(faces))[:,None],(side[:,None]+np.arange(2))%3].T
    n,group=connected_components(coo_matrix((np.ones(len(a)),(a,b)),shape=(len(v),len(v))),directed=False)
    assert np.all(np.bincount(group)==3)
    rings=v[np.argsort(group)].reshape(n,3,3)
    p=rings.mean(1)
    radius=np.linalg.norm(rings[:,0]-p,axis=1)
    edges=np.unique(np.sort(group[faces],axis=1)[:,[0,2]],axis=0)
    neighbors=[[] for _ in range(n)]
    for a,b in edges:
        neighbors[a].append(b)
        neighbors[b].append(a)
    rng=np.random.default_rng(925)
    ribbon=np.zeros((n,2),vertex)
    indices=[]
    for i,adj in enumerate(neighbors):
        if len(adj)!=1: continue
        path=[i]
        previous=-1
        while adj:
            j,=adj
            previous,i=i,j
            path.append(i)
            adj=[k for k in neighbors[i] if k!=previous]
        if path[0]>path[-1]: continue
        if radius[path[0]]<radius[path[-1]]: path.reverse()
        axis=unit(np.gradient(p[path],axis=0))
        side=unit(np.cross(axis,p[path]-[0.,1.586,.017]))
        width=np.rint(255000*radius[path]).clip(1,255)
        ribbon['p'][path]=p[path,None,:]+side[:,None,:]*np.array([-1,1])[None,:,None]*width[:,None,None]/255000
        ribbon['n'][path]=unit(np.cross(side,axis))[:,None,:]
        ribbon['t'][path,:,:3]=side[:,None,:]
        ribbon['t'][path,:,3]=1
        ribbon['c'][path,:,:3]=[221,rng.integers(256),255]
        ribbon['c'][path,:,3]=width[:,None]
        ribbon['uv'][path,:,0]=[0,1]
        ribbon['uv'][path,:,1]=np.linspace(0,1,len(path))[:,None]
        a,b=np.array(path[:-1])*2,np.array(path[1:])*2
        indices.append(np.c_[a,a+1,b,b,a+1,b+1].reshape(-1,3))
    assert np.all(ribbon['c'][:,:,3]>0)
    return ribbon.ravel(),np.concatenate(indices)


def convert():
    sculpt=GLB(source/'Foglight-Petal.glb')
    assert hashlib.sha256(sculpt.binary).hexdigest()=='2de8d2d7f9e6cd98925d97be7f6d6b234d7cf5dd5d7d27b50a8260372ae2862e'
    base=GLB(folder/'Neris.glb')
    joints={base.data['nodes'][k]['name']:i for i,k in enumerate(base.data['skins'][0]['joints'])}
    groups={key:[] for key in SLOTS['Petal']}
    veil=[]
    doc=sculpt.data
    def visit(index,origin):
        node=doc['nodes'][index]
        assert not {'rotation','scale','matrix'}.intersection(node)
        name=node['name']
        origin=origin+np.array(node.get('translation',[0,0,0]))*[-1,1,1]
        for child in node.get('children',[]): visit(child,origin)
        if 'mesh' not in node: return
        for part in doc['meshes'][node['mesh']]['primitives']:
            i=part['material']
            total=doc['accessors'][part['indices']]['count']//3
            target={6:round(total*.32),7:total,18:6400,21:8200,24:24600,25:2100,26:total,27:960,28:850}.get(i,max(220,round(total*.28)))
            if name=='Portrait': target=total
            a,f,_=simplify(sculpt,part,target,i==24,weld=i in (24,25))
            a['p']+=origin
            a['b'][:,0]=joints['Head']
            a['w'][:,0]=1.
            cloth=0.
            if name=='Flyaways':
                veil.append(filaments(a,f))
                continue
            if name=='Wisps.R' and i==7:
                # Thin whole tubes, never leave isolated flecks in the braid.
                _,ix=np.unique(a['p'],axis=0,return_inverse=True)
                t=ix[f]
                graph=coo_matrix((np.ones(f.size),(t.ravel(),t[:,[1,2,0]].ravel())))
                count,labels=connected_components(graph,directed=False)
                keep=np.random.default_rng(243).random(count)<.25
                ids,f=np.unique(f[keep[labels[t[:,0]]]].ravel(),return_inverse=True)
                a,f=a[ids],f.reshape(-1,3)
            if name.startswith('Petal.'): portrait(a,joints,name)
            elif name=='Portrait': dress(a,joints)
            elif name in ('Plait.R','Wisps.R','Plait.Silk'):
                plait(a,joints)
            elif name=='Mantle.L': cloth=mantle(a,joints)
            elif name=='Optic.R':
                # Same forearm centre and roll as the sleeve, rigid lamp housing.
                axis=np.array([.573,1.335,-.0085])
                c,s=np.cos(.907),np.sin(.907)
                a['p']=(a['p']-axis)@np.array([[c,-s,0],[s,c,0],[0,0,1]])+fit(axis[None,:])[0]
                for field in ('n','t'):
                    a[field][:,:2]=a[field][:,:2]@np.array([[c,-s],[s,c]])
                a['b'][:,0]=joints['ForeR']
            elif name=='Clasp.L': a['b'][:,0]=joints['Chest']
            elif name in ('Keeper.L','Lantern.L','Coattail'):
                a['b'][:,0]=joints['Pelvis']
                if name!='Coattail':
                    # The loose ring pivots with the leading panel. Keep the
                    # cage, glass and handle together, bending only the strap.
                    swing=ease(1.096,1.025,a['p'][:,1])
                    a['p']+=swing[:,None]*[-.016,0.,.026]
                    a['b'][:,1]=joints['SashL0']
                    a['w'][:,1]=.87*swing
                    a['w'][:,0]=1.-a['w'][:,1]
            else: assert name in ('Groom','Crown.Silk','Parting')
            key=material(a,doc['materials'][i],i,cloth)
            groups[key].append((a,f))
            # Only the cape and coattail are single sheets in the opaque
            # atlas. Give their linings an inward-facing tangent frame.
            if i in (18,19):
                lining=a.copy()
                lining['n']*=-1
                lining['t'][:,3]*=-1
                groups[key].append((lining,f[:,::-1]))
    for root in doc['scenes'][0]['nodes']: visit(root,np.zeros(3))
    tailor(groups['PetalSuit'],joints)
    emit('Petal',groups,base,braid)
    emit('PetalVeil',{'Filament':veil},None)


if __name__=='__main__':
    convert()
    bake_textures()
