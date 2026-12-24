"""The pilot's chart. A six-second kinetic plate for the flooded watch room.
All paths and line samples are periodic. Decode a portable 15 Hz fallback from the MP4.
"""
from functools import lru_cache
from math import sin,cos,tau
from pathlib import Path
from tempfile import TemporaryDirectory
import sys
import subprocess as sp
from PIL import Image, ImageFont, ImageDraw, ImageFilter, ImageChops
import numpy as np
from scipy.ndimage import gaussian_filter

W,H=1280,720
dest=Path(__file__).resolve().parents[2]/"assets/Transmission"
cx,cy=648,345
aqua=(79,242,229)
gold=(255,164,71)
paper=(222,254,231)
ink=(26,109,134)
muted=(84,178,184)
@lru_cache(maxsize=None)
def face(px,title=False):
    return ImageFont.truetype("C:/Windows/Fonts/"+("bahnschrift.ttf" if title else "consola.ttf"),px)

def label(draw,x,y,msg,px=15,tint=muted,title=False,anchor="ls",stroke=0):
    draw.text((x,y),msg,font=face(px,title),fill=tint,anchor=anchor,stroke_width=stroke,stroke_fill=(6,39,56))

def surround(d,x,y,r,col,width=1,angles=None):
    box=(x-r,y-r,x+r,y+r)
    if angles is None: d.ellipse(box,outline=col,width=width)
    else: d.arc(box,angles[0],angles[1],fill=col,width=width)

def chart(im):
    # North is +Z. Centre the dial on the line of the bridge, 1.25 metres per pixel.
    raw=dest.parents[1]/'.cache/verdant/coast/headland.raw'
    if not raw.exists():
        sp.run([sys.executable,'-B',str(Path(__file__).with_name('Coast.py')),'--height-only'],check=True)
    h=np.fromfile(raw,'<f4').reshape(2049,2049)[749:1299,723:1273]
    h=np.asarray(Image.fromarray(gaussian_filter(h,1.9)).resize((440,440)))
    dy,dx=np.gradient(h)
    relief=np.clip(.55-.37*dx-.26*dy,.05,1.)
    wet=np.clip(1+h/36.,.0,1.)
    sea=np.stack((5+9*wet,24+53*wet,49+61*wet),axis=-1)
    land=np.stack((8+32*relief,58+71*relief,74+52*relief),axis=-1)
    # Soundings every five metres, index contours on the headlands every ten.
    interval=np.where(h<0.,5.,10.)
    contour=np.abs(h-interval*np.rint(h/interval))
    edge=np.exp(-(contour/(.24+.45*np.hypot(dx,dy)))**2)
    rgb=np.where((h<0.)[:,:,None],sea,land)+edge[:,:,None]*[16,60,58]
    rgb[np.abs(h)<1.35]=(104,218,196)
    mask=Image.new('L',(440,440))
    ImageDraw.Draw(mask).ellipse((2,2,437,437),fill=255)
    im.paste(Image.fromarray(np.uint8(rgb)),(cx-220,cy-220),mask)

def background():
    yy,xx=np.mgrid[0:H,0:W]
    s=np.exp(-((xx-615)**2+(yy-331)**2)/(302**2))
    im=Image.fromarray(np.stack((s*6+1,s*44+10,s*43+25),axis=-1).astype("uint8"))
    d=ImageDraw.Draw(im)
    for x in range(32,W,32):
        for y in range(24,H,32):
            d.rectangle((x,y,x+1,y+1),(7,64,82))
    for i in range(74):
        x=57+i*16
        d.line((x,41,x,51 if i%5==0 else 45),fill=ink)
        d.line((x,H-41,x,H-51 if i%5==0 else H-45),fill=ink)
    for x,y,k,h in [(48,40,1,1),(1232,40,-1,1),(48,680,1,-1),(1232,680,-1,-1)]:
        d.line([(x+k*32,y),(x,y),(x,y+h*32)],aqua,3)
        d.rectangle((min(x,x+6*k),min(y,y+h*6),max(x,x+6*k),max(y,y+h*6)),fill=paper)
    label(d,72,86,"A  R  K     /     0  7",20,paper,True)
    label(d,72,116,"COASTAL PILOT  /  STRAIT",16)
    label(d,1200,96,"C H A R T    |    024-B",19,gold,True,"rs")
    label(d,72,630,"24.16° N    158.08° E",17)
    label(d,1198,630,"VII    :    SOUNDINGS",17,muted,False,"rs")
    label(d,73,245,"STATION    /    07",18,gold)
    label(d,69,333,"TIDE",98,paper,True)
    label(d,71,387,"C H A R T",48,aqua,True)
    d.line((74,410,289,410),ink,2)
    label(d,74,446,"WEST     03 FIXES",18)
    label(d,74,474,"EAST     04 FIXES",18)
    for y in (244,388,529):
        d.line((1000,y,1201,y),ink,2)
    label(d,1001,286,"RETURN SIGNAL",17)
    label(d,999,331,"3  SHORT",32,paper,True)
    label(d,1001,435,"LIGHTHOUSES",17)
    label(d,999,497,"100",58,gold,True)
    for i in range(5): d.polygon([(1198-i*18,110),(1184-i*18,110),(1179-i*18,117),(1193-i*18,117)],fill=gold)
    chart(im)
    for r in (80,160,219): surround(d,cx,cy,r,ink)
    for i in range(12):
        a=i*tau/12
        d.line((cx+54*cos(a),cy+54*sin(a),cx+216*cos(a),cy+216*sin(a)),ink)
    label(d,cx,667,"M O O N R I S E     /     P A S S A G E",20,paper,True,"ms")
    label(d,cx,59,"N",19,gold,True,"ms")
    for x,s in ((cx-292,"W"),(cx+292,"E")): label(d,x,cy+8,s,20,paper,True,"ms")
    for i in range(120):
        a=tau*i/120
        r=249 if i%10==0 else 244
        d.line((cx+241*cos(a),cy+241*sin(a),cx+r*cos(a),cy+r*sin(a)),aqua if i%5==0 else ink,2)
    return im

back=background()
def plate(k):
    phase=tau*k/180
    im=back.copy()
    d=ImageDraw.Draw(im)
    # ChronographCS reads the two gold arcs at radius 238 to recover the frame index.
    for j,r in enumerate((219,238,257,261,275)):
        for i in range(6):
            a=i*60+j*132+phase*(57.2958 if j%2 else -57.2958)
            surround(d,cx,cy,r,gold if j==1 and i<2 else aqua if j==2 else ink,3 if j in (1,2) else 1,(a,a+42+j*3))
    sweep=ImageDraw.Draw(im,'RGBA')
    for i in range(42):
        a=k*2-i
        sweep.pieslice((cx-216,cy-216,cx+216,cy+216),a-1,a,fill=(*aqua,int(74*(1-i/42)**2)))
    d.line((cx,cy,cx+217*cos(phase),cy+217*sin(phase)),aqua,3)
    # Two survey buoys, then the lamp room, sea cave and pumping station.
    for s,x,z in ((-1,-46,14),(1,-7,31.5)):
        u,v=cx+(x+26)*.8,cy-z*.8
        d.line([(cx,cy+193),(cx,cy+30),(u,v),(cx,cy-47),(cx,cy-163)],gold,3)
        surround(d,u,v,8,paper,3)
        d.line([(u+s*12,v),(u+s*44,v-28),(u+s*92,v-28)],paper,2)
        label(d,u+s*68,v-36,'W / 03' if s<0 else 'E / 04',16,paper,False,'ms',2)
    for j in range(9):
        y=cy+184-(j+3*k/180)%9*39
        if 58<abs(y-cy) and y>cy-145: d.line([(cx-6,y+5),(cx,y),(cx+6,y+5)],paper,3)
    for j in range(3):
        lag=(k/180-j*.09)%1
        r=14+lag*112
        sweep.arc((cx-r,cy-163-r,cx+r,cy-163+r),35,145,fill=(*gold,int(255*(1-lag)**2)),width=4)
        x=1002+j*69
        d.rounded_rectangle((x,350,x+52,362),3,fill=gold if lag<.07 else ink)
    d.polygon([(cx,cy-178),(cx+14,cy-163),(cx,cy-148),(cx-14,cy-163)],fill=gold,outline=paper,width=3)
    label(d,cx+21,cy-158,"K-01",17,paper,True,stroke=2)
    surround(d,cx,cy-47,9,aqua,4)
    surround(d,cx,cy+193,7,paper,3)
    bloom=im.resize((640,360)).filter(ImageFilter.GaussianBlur(3.01)).resize((W,H))
    return ImageChops.add(im,bloom,1.23)

def prepare_segments(video):
    """Split on existing keyframes. The first two seconds come from the full film."""
    scratch=Path(__file__).resolve().parents[2]/".cache"
    scratch.mkdir(exist_ok=True)
    ff=["ffmpeg","-v","error","-nostdin"]

    def frames(path):
        result=sp.check_output(ff+["-i",str(path),"-map","0:v:0","-fps_mode","passthrough","-f","framemd5","-"])
        return [line.split(b",")[-1].strip() for line in result.splitlines() if line and not line.startswith(b"#")]

    with TemporaryDirectory(dir=scratch,prefix="seedbank-") as temp:
        pattern=Path(temp)/"Seedbank-P%d.mp4"
        sp.run(ff+["-n","-i",str(video),"-map","0:v:0","-c:v","copy","-f","segment",
                   "-segment_frames","60,120","-reset_timestamps","1","-segment_start_number","1",str(pattern)],check=True)
        parts=[Path(temp)/f"Seedbank-P{i}.mp4" for i in (1,2,3)]
        source=frames(video)
        if len(source)!=180 or any(frames(p)!=source[i*60:(i+1)*60] for i,p in enumerate(parts)):
            raise RuntimeError("Video segments must reproduce all 180 original frames in order")
        for part in parts[1:]:
            part.replace(video.parent/part.name)

def make():
    dest.mkdir(parents=True,exist_ok=True)
    ff=["ffmpeg","-v","error","-y"]
    video=dest/"Seedbank.mp4"
    proc=sp.Popen([*ff,"-f","rawvideo","-pix_fmt","rgb24","-s","1280x720","-framerate","30","-i","-",
                   "-an","-c:v","libx264","-threads","4","-pix_fmt","yuv420p","-crf","12",
                   # Random access after pausing outside the display volume. At most
                   # eleven pictures to reconstruct on a return to the screen.
                   "-g","12","-keyint_min","12","-sc_threshold","0","-bf","2",
                   "-movflags","+faststart",str(video)],stdin=sp.PIPE)
    try:
        for n in range(180):
            proc.stdin.write(plate(n).tobytes())
    finally:
        proc.stdin.close()
        if proc.wait(): raise RuntimeError("Seedbank film encode failed")
    prepare_segments(video)
    sp.run([*ff,"-i",str(video),"-vf","fps=15,scale=640:360:flags=lanczos,tile=5x6",
            "-frames:v","3","-start_number","1",str(dest/"Seedbank%d.png")],check=True)
    for i in range(1,4):
        with Image.open(dest/f"Seedbank{i}.png") as im: assert im.size==(3200,2160)
        (dest/f"Seedbank{i}.xml").write_bytes(b'<texture><mipmap enable="false"/><srgb enable="true"/><filter mode="bilinear"/></texture>\n')

if __name__=="__main__": make()
