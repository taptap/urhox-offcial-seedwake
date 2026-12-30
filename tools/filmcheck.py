"""Rendered image and soundtrack verification for the local release and preview passes."""
import hashlib
import json
import os
from pathlib import Path
import subprocess
from fractions import Fraction

import numpy as np


def digest(p):
    with p.open('rb') as f:
        return hashlib.file_digest(f,'sha256').hexdigest()


def probe(p):
    return json.loads(subprocess.check_output(['ffprobe','-v','error','-show_streams','-show_format',
                                               '-of','json',str(p)],encoding='utf8'))


def monitor(frames,first=0):
    """All-frame luma, cadence, single-frame intrusions and scene cuts.

    The intrusion residual is zero if the current pixel falls between its two
    neighbours. High residuals confined to one unexpected frame need an eye check.
    """
    change,flashes=[],[]
    average,blacks,white,dupes=[],[],[],[]
    past=prev=None
    for number,raw in enumerate(frames,first):
        y=np.asarray(raw,np.float32)
        level=float(y.mean())
        if np.mean(y<10)>.982: blacks.append(number)
        if np.mean(y>249)>.982: white.append(number)
        average.append(level)
        if prev is not None:
            ad=np.abs(y-prev)
            change.append((float(ad.mean()),number))
            if ad.max()==0: dupes.append(number)
        if past is not None:
            excursion=(np.abs(y-prev)+np.abs(prev-past)-np.abs(y-past))*.5
            flashes.append((float(excursion.mean()),number-1,float(np.mean(excursion>38.))))
        past,prev=prev,y
    assert len(average)>2
    spikes=[(n,round(d,3),round(area,4)) for d,n,area in sorted(flashes,reverse=True) if d>1. or area>.006]
    return dict(first_frame=first,count=len(average),min_luma=round(min(average),2),max_luma=round(max(average),2),
                darkest=first+int(np.argmin(average)),brightest=first+int(np.argmax(average)),
                mean_delta=round(float(np.mean([x[0] for x in change])),4),
                luma_extremes=[blacks,white],frozen_pairs=dupes,
                cuts=[(n,round(d,1)) for d,n in sorted(change,reverse=True)[:22]],
                excursions=spikes[:30])


def bmp_luma(folder,first,count,frame_hash=None):
    """Stream each BMP into a reused buffer and sample four positions per thumbnail pixel.

    A sparse mmap faults hundreds of small pages on a cold UHD take. Sequential
    readinto keeps the exact same luma grid with one bounded 24 MiB buffer.
    """
    import struct
    for index in range(first,first+count):
        path=folder/f'f{index:05}.bmp'
        with path.open('rb',buffering=0) as f:
            head=f.read(54)
            w,h=struct.unpack_from('<ii',head,18)
            assert head[:2]==b'BM' and w in (3840,1920) and abs(h)*16==w*9 and head[28]==24
            assert struct.unpack_from('<I',head,10)[0]==54
            if index==first:
                im=np.empty((abs(h),w,3),np.uint8)
                gap=w//192
            if im.shape!=(abs(h),w,3) or f.readinto(im)!=im.nbytes or f.read(1):
                raise ValueError(f'Bad frame size: {path.name}')
        if frame_hash is not None:
            frame_hash.update(head)
            frame_hash.update(im)
        agg=np.zeros((108,192,3),np.float32)
        for dy,dx in ((1,2),(7,8),(3,7),(8,2)):
            agg+=im[dy::gap,dx::gap]
        yield (agg @ np.array([.0722,.7152,.2126],np.float32))*.25


def decoded(p,w,h):
    cmd=['ffmpeg','-nostdin','-v','error','-xerror','-i',str(p),'-an','-vf',
         f'scale={w}:{h}:flags=area,format=gray','-fps_mode','passthrough','-f','rawvideo','-']
    with subprocess.Popen(cmd,stdout=subprocess.PIPE) as process:
        while True:
            a=process.stdout.read(w*h)
            if not a: break
            assert len(a)==w*h
            yield np.frombuffer(a,np.uint8)
        if process.wait():
            raise ValueError(f'Cannot decode {p.name}')


def verify(p,size,seconds,share=False):
    streams=probe(p)['streams']
    v,a=(next(s for s in streams if s['codec_type']==k) for k in ('video','audio'))
    assert (v['width'],v['height'])==size and v['pix_fmt']=='yuv420p'
    assert Fraction(v['avg_frame_rate'])==Fraction(v['r_frame_rate'])==60
    assert v['codec_name'] in ('h264','hevc') and v['color_space']=='bt709'
    assert int(v['nb_frames'])==seconds*60 and abs(float(v['duration'])-seconds)<.001
    assert a['codec_name']=='aac' and a['channels']==2 and a['sample_rate']=='48000'
    assert abs(float(a['duration'])-seconds)<1/60
    with p.open('rb') as file:
        start=file.read(2*1024*1024)
        fast=0<start.find(b'moov')<start.find(b'mdat')
    assert fast
    if share:
        assert p.stat().st_size<25_000_000 and v['codec_name']=='h264'
    pts=subprocess.check_output(['ffprobe','-v','error','-select_streams','v:0','-show_entries','packet=pts',
                                 '-of','csv=p=0',str(p)],encoding='utf8')
    samples=sorted(int(x.strip().split(',')[0]) for x in pts.splitlines() if x.strip())
    assert len(samples)==seconds*60
    assert all(t*Fraction(v['time_base'])==Fraction(k,60) for k,t in enumerate(samples))
    side=monitor(decoded(p,*((192,108) if size[0]>size[1] else (108,192))))
    assert side['count']==seconds*60 and not any(side['luma_extremes']),side
    return dict(name=p.name,bytes=p.stat().st_size,sha256=digest(p),size=size,seconds=seconds,fps=60,
                codec=v['codec_name'],pixel=v['pix_fmt'],space=v['color_space'],pts='exact n/60',
                faststart=fast,audio_seconds=float(a['duration']),audio='AAC LC / 48000 / stereo',**side)


if __name__=='__main__':
    import sys
    root=Path(__file__).resolve().parents[1]/'.cache'/'play'
    name,first,count=sys.argv[1:4]
    assert name.isalnum()
    print(json.dumps(monitor(bmp_luma(root/name,int(first),int(count)),int(first))))
