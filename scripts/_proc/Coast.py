"""Bathymetry and geological strata for Caldera 07. Inputs are reproducible and disposable."""
from pathlib import Path
import subprocess
import numpy as np
from scipy.ndimage import map_coordinates
from PIL import Image

ROOT=Path(__file__).resolve().parents[2]
import sys
sys.path.insert(0, str(ROOT/'tools'))
from play import TERRAIN as CLI, source_file
TMP=ROOT/'.cache/play/coast'
ASSETS=ROOT/'assets'
N=2049
rng=np.random.default_rng(170713)
def sat(a):
    return np.clip(a,0,1)

def smooth(a,b,x):
    t=sat((x-a)/(b-a))
    return t*t*(3.-2.*t)

def mix(a,b,t):
    return a+(b-a)*t

def noise(period, n=N):
    size=max(3,round((n-1)/period))
    q=np.linspace(0,size,n,dtype=np.float32)
    return map_coordinates(rng.standard_normal((size,size),dtype=np.float32),np.meshgrid(q,q),order=3,mode="grid-wrap")

def png(path,arr):
    Image.fromarray(np.uint8(np.clip(arr,0,255))).save(path,compress_level=3)

def terrain(build=True, height_only=False):
    q=np.arange(-(N//2),N//2+1,dtype=np.float32)
    x,z=np.meshgrid(q,-q)
    big,mid,grain,shard=noise(138),noise(52),noise(15),noise(4)
    dust=noise(2)
    # Hotspot islands. Domain warping breaks the outlines even at sea level.
    u=x+mid*11+grain*4+shard*1.5
    v=z+big*14+noise(25)*3+dust*.5
    land=np.ones_like(x)*-80
    def isle(cx,cz,rx,rz,peak,angle=0,shape=1.45):
        r=np.deg2rad(angle)
        c,s=np.float32(np.cos(r)),np.float32(np.sin(r))
        a,b=u-cx,v-cz
        d=np.hypot((a*c+b*s)/rx,(b*c-a*s)/rz)
        np.maximum(land,peak*(1.-d**shape),out=land)
    for spec in [
        (-180,-295,221,131,53,15),(-351,-280,99,165,97,40),
        (11,-265,136,73,35,-9),(-63,-182,121,72,36,-20),
        (-241,-129,89,44,55,31),(157,-198,51,108,46,-53),
        (213,151,100,161,104,-38),(-2,218,223,100,118,9),
        (-104,189,123,86,130,18),(-156,126,64,112,55,-36),
        (-213,89,36,95,79,19),(-265,57,32,55,34,3),
        (175,17,39,88,85,-8),(233,-19,28,57,40,-20),
        (103,89,55,37,24,-6),(144,-101,36,20,19,19),
        (-120,-46,27,22,23,-17),(-155,-24,17,16,32,18),
        (-443,21,106,63,101,55),(-412,171,90,95,145,-12),
        (-366,332,134,149,210,-3),(-164,498,177,144,267,18),
        (33,508,91,144,189,18),(302,370,102,243,240,-25),
        (490,100,170,155,192,32),(490,-168,125,168,201,6),
        (643,-482,224,145,130,20),(227,-525,200,129,131,30),
        (-143,-645,288,84,164,12),(-584,-517,96,234,206,30)]:
        isle(*spec)
    for i in range(21):
        angle=i/21*np.pi*2
        isle(820*np.cos(angle),820*np.sin(angle),rng.uniform(60,180),
             rng.uniform(70,219),rng.uniform(80,275),rng.uniform(-40,40))
    ridges=(.72-np.abs(grain))*8+(.72-np.abs(shard))*3.7+mid*11+big*8+dust*.85
    rockform=land+ridges*(.28+.72*smooth(-20,60,land))
    # Discontinuous erosion benches. Fade into finer limestone sand in the water.
    rockform+=np.sin(rockform*.67+x*.02+grain*.7)*1.2*smooth(-3,18,rockform)
    basin=-31+mid*2.5+big*3+grain*1.4+shard*.42+dust*.2
    shelf=-10-0.0008*((x-30)**2+(z-12)**2)+grain*.96+shard*.22
    h=np.maximum(np.maximum(rockform,basin),shelf)
    # Fade the volcanic skyline behind the ark. The granite sill still roofs the foundry.
    radial=np.hypot(x-42,z-26)
    h-=np.maximum(h-9,0)*(.49+.13*smooth(280,610,radial))
    h+=np.maximum(h-16,0)*.21*sat((np.abs(x-10)-69)/194.)
    h+=np.cos(z*.12+x*.04+grain*.23)*1.05*smooth(7,21,h)
    # A crescent meadow with an old, flattened maintenance trail at its spine.
    cx=-26-7*np.sin((z+124)*.046)*smooth(-128,-160,z)
    meadow=12+smooth(-143,-284,z)*15+mid*1.8+grain*1.25+shard*.22+dust*.09
    meadow+=np.sin(x*.14+z*.04)*1.65
    weight=(1-smooth(34,80,np.abs(x-cx)))*smooth(-113,-148,z)*smooth(-349,-288,z)
    h=mix(h,meadow,weight)
    track=12.02+smooth(-153,-281,z)*14+grain*.43+shard*.08+dust*.025
    h=mix(h,track,(1-smooth(3,19,np.abs(x-cx)))*smooth(-108,-134,z)*smooth(-340,-260,z))
    # Approach and drop-off. Deck level is 12.0, floor of gallery -13.5.
    h=mix(h,11.93+smooth(-144,-159,z)*.5,(1-smooth(7,23,np.abs(x+26)))*smooth(-116,-125,z)*smooth(-171,-146,z))
    shelf2=-17.7+mid*1.2+grain*.7+shard*.23
    h=mix(h,shelf2,(1-smooth(13,62,np.abs(x+26)))*smooth(-125,-104,z)*smooth(141,115,z))
    h=mix(h,-15.6+grain*.28+shard*.06,(1-smooth(14,24,np.abs(x+26)))*smooth(17,34,z)*smooth(135,111,z))
    # Steep north scarp. The actual opening and exit are removed from the height field.
    wall=smooth(109,134,z)*(1-smooth(28,70,np.abs(x+26)))
    h=mix(h,np.maximum(h,42+grain*2+shard*.65),wall)
    h=mix(h,np.maximum(h,46+grain*1.8), (1-smooth(32,55,np.hypot(x+26,z-204))))
    # Vent above the foundry, true underwater entrance and side sea cave.
    xx=x[:-1,:-1]+.5
    zz=z[:-1,:-1]-.5
    holes=((np.abs(xx+26)<10)&(zz>105)&(zz<140)) | (((xx+26)/16)**2+((zz-204)/17)**2<1)
    holes|=((xx-165)/8)**2+((zz-9)/13)**2<1
    # Different ecological layers above and below the mean sea surface.
    slope=np.hypot(*np.gradient(h))
    wrock=smooth(.35,1.14,slope+.14*grain+.11*shard)
    wrock=np.maximum(wrock,smooth(68,138,h+mid*7)*.72)
    sand=(1-wrock)*smooth(6,-1,h+grain*1.35)
    soil=(1-wrock-sand)*np.maximum(smooth(.7,2,grain+.18*mid)*.64,
        smooth(3.9,1.1,np.abs(x-cx)+shard*.5)*smooth(-106,-125,z)*smooth(-304,-268,z)*.7)
    layers={'grass':1-wrock-sand-soil, 'rock':wrock,'sand':sand,'dirt':soil}
    h.astype('<f4').tofile(TMP/'headland.raw')
    if height_only: return
    png(TMP/'holes.png',holes*255)
    cmd=[str(CLI),'build','--height',str(TMP/'headland.raw'),'--output',str(ASSETS/'WorldTerrain'),
         '--holes',str(TMP/'holes.png'),'--cell-range','790']
    for name,a in layers.items():
        path=TMP/(name+'.png')
        png(path,a*255+.5)
        cmd+=['--layer',name+'='+str(path)]
    print("basin/elevation",h.min(),h.max(),"holes",holes.sum(),"path [z,x,y]")
    print([(k,round(float(cx[1024-k,0]),1),round(float(h[1024-k,1024+round(cx[1024-k,0])]),2)) for k in range(-264,155,16)])
    if build:
        source_file(CLI)
        subprocess.run(cmd,check=True)

# Detail maps have their own GPU pass (tools/tideforge.py --strata). Rebuilding
# elevation or control weights must not replace the painted surface arrays.
if __name__=='__main__':
    TMP.mkdir(exist_ok=True,parents=True)
    import sys
    if '--height-only' in sys.argv: terrain(False,True)
    else: terrain()
