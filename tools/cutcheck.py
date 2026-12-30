"""Checks for the three presentation copies against the actual 48 kHz mixes and 4K take.

Run after --record-pv --keep-rushes. The regular recording command already
checks frame and audio times, dimensions, colour, cadence and frame luminance.
"""
import argparse
import json
import subprocess
import uuid

import numpy as np
from scipy.signal import correlate
from scipy.io import wavfile

import pipeline as studio
from filmcheck import probe
from score import VERTICAL, RATE, FRAME, loudness


# Include the handoffs between subjects as well as the game and audio cues.
GALLERY={3,91,234,396,552,707,990,1146,1318,1430,1541,1612,1683,1928,1967,2244,2387,
         2476,2586,2759,2854,2993,3093,3150,3301,3589,3666,3756,3862,3921,4099,4186,4364,4482}


def reference_markers(portrait,strokes=()):
    positions=sorted({p[0] for p in strokes}|set(studio.LOCKS)|set(studio.CUTS)|GALLERY)
    if not portrait:
        return positions
    cursor=0
    stamps=[]
    for start,count,knots in VERTICAL:
        stamps.append(cursor)
        stamps.extend(cursor+when-start for when in positions if start<=when<start+count)
        cursor+=count
    assert cursor==900
    return sorted(set(stamps+[883,898]))


def match_wave(a,b,when):
    # Align a stereo quarter-second near a recorded event. Correlate a slightly
    # longer decoded window, not just its first peak, with each reference channel.
    margin=FRAME*4
    length=FRAME*15
    start=min(len(a)-margin-length,max(margin,when*FRAME-FRAME*3))
    source=a[start:start+length].astype(np.float64)
    window=b[start-margin:start+length+margin].astype(np.float64)
    assert len(window)==length+2*margin
    source-=source.mean(axis=0,keepdims=True)
    raw=sum(correlate(window[:,i],source[:,i],mode='valid',method='fft') for i in range(2))
    power=np.cumsum(np.vstack([np.zeros((1,2)),window**2]),axis=0)
    energies=np.sum(power[length:]-power[:-length],axis=1)
    similarity=raw/np.sqrt((source*source).sum()*np.maximum(energies,1.e-10))
    j=int(np.argmax(similarity))
    return dict(frame=when,lag_samples=j-margin,coefficient=round(float(similarity[j]),6))


def full_raster(movie, expected):
    """Count dark/light coverage on every Y sample and hash every YUV plane.

    All three H.264 prints are limited-range BT.709. Negate twice around
    the second gate so the hashes describe the original decoded samples.
    """
    vf=('blackframe@dark=amount=98:threshold=25,negate=components=y,'
        'blackframe@light=amount=98:threshold=25,negate=components=y')
    cmd=studio.FF+['-v','info','-nostats','-i',str(movie),'-map','0:v:0','-an','-vf',vf,
                   '-fps_mode','passthrough','-f','framehash','-hash','md5','-']
    p=subprocess.run(cmd,check=True,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
    faults=[line for line in p.stderr.splitlines() if b'pblack:' in line]
    assert not faults, faults[:8]
    hashes={}
    assert b'#tb 0: 1/60' in p.stdout
    for row in p.stdout.splitlines():
        if row.startswith(b'#') or not row.strip():
            continue
        stream,dts,pts,duration,size,signature=map(bytes.strip,row.split(b','))
        n=len(hashes)
        assert int(pts)==n and int(duration)==1 and int(stream)==0 and len(signature)==32
        assert signature not in hashes, (movie.name,hashes.get(signature),n)
        hashes[signature]=n
    assert len(hashes)==expected
    print('Full raster:',movie.name,expected,'unique frames, no black/white frames',flush=True)
    return dict(frames=expected,method='H.264 limited range. Y < 25 or Y > 230 on >=98% of pixels. MD5 of all decoded YUV planes per frame, compared across each film.',
                black=0,white=0,duplicate=0,unique=len(hashes),pts_interval='1/60')


def programme_lag(reference,decoded):
    """Use every audible sample, including both outer edit boundaries.

    Also sweep half-overlapping one-second excerpts to detect local drift.
    A lag is measured on the unshifted stereo edit, before any normalization.
    """
    count=len(reference)
    assert count%RATE==0
    def find(lo,hi):
        x=np.asarray(reference[lo:hi],np.float64)
        y=np.asarray(decoded[lo:hi],np.float64)
        x=x-x.mean(axis=0)
        y=y-y.mean(axis=0)
        mid=len(x)-1
        margin=4*FRAME
        # Keep only the search interval. A stereo sum can hide a one-channel slip.
        def segment(ch):
            corr=correlate(y[:,ch],x[:,ch],mode='full',method='fft')
            return corr[mid-margin:mid+margin+1].copy()
        left,right=segment(0),segment(1)
        corr=left+right
        offsets=tuple(int(np.argmax(row))-margin for row in (left,right))
        lag=int(np.argmax(corr))-margin
        level=float(corr[margin]/np.sqrt((x*x).sum()*(y*y).sum()))
        return lag,level,offsets
    whole,similarity,global_lr=find(0,count)
    results=[find(i,i+RATE) for i in range(0,count-RATE+1,RATE//2)]
    drift=max(abs(v) for v,_,_ in results)
    confidence=min(c for _,c,_ in results)
    drift_lr=[max(abs(lr[ch]) for _,_,lr in results) for ch in range(2)]
    print('Stereo:',count,'samples/ch, global lag',whole,'max window lag',drift,'min r',confidence,
          'channel lags',global_lr,'channel maxima',drift_lr,flush=True)
    assert whole==drift==0 and confidence>.85 and not any(global_lr) and not any(drift_lr),(
        whole,global_lr,[(j*.5,v,lr) for j,(v,c,lr) in enumerate(results) if v or any(lr) or c<=.85])
    return dict(samples_per_channel=count,programme_lag_samples=whole,correlation=round(similarity,7),
                channel_lags_samples=global_lr,channel_window_max_abs_lag_samples=drift_lr,
                windows=len(results),window_samples=RATE,hop=RATE//2,max_abs_lag_samples=drift,
                min_zero_lag_correlation=round(confidence,7))


def compare_audio(movie,original,when,full=False):
    _,reference=wavfile.read(original)
    pcm=subprocess.check_output(studio.FF+['-i',str(movie),'-map','0:a:0','-vn','-ar',str(RATE),
                                         '-ac','2','-f','f32le','-'])
    decoded=np.frombuffer(pcm,np.float32).reshape(-1,2)
    a,b=probe(movie)['streams'][:2]
    assert a['codec_type']=='video' and b['codec_type']=='audio'
    assert float(a['start_time'])==float(b['start_time'])==0.
    # AAC may append a partial 1024-sample coding unit beyond the edit list.
    assert 0<=len(decoded)-len(reference)<1024,(len(decoded),len(reference))
    points=[match_wave(reference,decoded,t) for t in when]
    quality=loudness(decoded[:len(reference)])
    result=dict(path=movie.name,decoded_samples=len(decoded),audible_samples=len(reference),
                start_seconds=0.,LUFS=quality['i'],true_peak_dBTP=quality['tp'],
                offset_max_abs_samples=max(abs(x['lag_samples']) for x in points),
                min_normalised_correlation=min(x['coefficient'] for x in points),checks=points)
    if full:
        result['programme']=programme_lag(reference,decoded)
    return result


def compare_pictures(take,movie,when,short):
    """Check the image at each edit/FX cue against its own source and nearby frames.

    The selected source is read directly from the 4K take, including the optical
    centre used for each portrait cut. The decoder runs forward in display order.
    """
    from filmcheck import decoded
    if short:
        frames=list(studio.framing())
        w,h=108,192
    else:
        frames=[(i,None) for i in range(4500)]
        w,h=192,108
    wanted={n for t in when for n in range(max(0,t-3),min(len(frames),t+4))}
    copies={n:im.astype(np.float32) for n,im in enumerate(decoded(movie,w,h)) if n in wanted}
    assert len(copies)==len(wanted)
    checks=[]
    for t in when:
        index,left=frames[t]
        crop='' if left is None else f'crop=1215:2160:{left}:0:exact=1,'
        filt=crop+f'scale={w}:{h}:flags=area:out_color_matrix=bt709:out_range=full,format=gray'
        original=subprocess.check_output(studio.FF+['-i',str(take/f'f{index:05}.bmp'),'-an',
                '-frames:v','1','-vf',filt,'-f','rawvideo','-'])
        truth=np.frombuffer(original,np.uint8)
        assert truth.size==w*h
        trial={n-t:float(np.abs(copies[n]-truth).mean()) for n in range(max(0,t-3),min(len(frames),t+4))}
        best=min(trial,key=lambda k:(trial[k],abs(k)))
        checks.append(dict(frame=t,source_frame=index,delta_L1=round(trial[0],4),
                           best_offset=best,advantage=round(trial[0]-trial[best],4)))
    return dict(name=movie.name,radius_frames=3,method='mean absolute luma difference at 192x108 or 108x192',
                max_error=round(max(x['delta_L1'] for x in checks),4),
                closest_on_frame=sum(x['best_offset']==0 for x in checks),checks=checks)


def resolve_frame(take,movie,check,short):
    """Disambiguate similar thumbnails in the actual encoder's native BT.709 Y plane."""
    stream=probe(movie)['streams'][0]
    w,h=stream['width'],stream['height']
    t=check['frame']
    start=max(0,t-3)
    count=min(int(stream['nb_frames']),t+4)-start
    index,left=list(studio.framing())[t] if short else (t,None)
    assert index==check['source_frame']
    crop='' if left is None else f'crop=1215:2160:{left}:0:exact=1,'
    filt=crop+studio.encoder(w,h,[0],'medium')[1]+',extractplanes=y'
    original=subprocess.check_output(studio.FF+['-filter_threads','8','-i',str(take/f'f{index:05}.bmp'),
              '-an','-frames:v','1','-vf',filt,'-f','rawvideo','-'])
    truth=np.frombuffer(original,np.uint8).astype(np.float32)
    assert truth.size==w*h
    # Select exact frame numbers after a keyframe seek, accounting for frame zero.
    seek=max(0,start/60.-.00005)
    images=subprocess.check_output(studio.FF+['-ss',f'{seek:.6f}','-i',str(movie),'-an',
             '-frames:v',str(count),'-vf','extractplanes=y','-fps_mode','passthrough','-f','rawvideo','-'])
    by_time=np.frombuffer(images,np.uint8).reshape(count,w*h)
    mse=np.array([np.square(truth-sample).mean() for sample in by_time])
    scores=np.round(10.*np.log10(255.**2/np.maximum(mse,1.e-10)),3)
    best=int(np.argmax(scores))
    check['full_resolution']={'first':start,'psnr_y_db':[round(float(v),3) for v in scores],
                              'best_offset':start+best-t}
    return check['full_resolution']['best_offset']


def match_sequence(source, decoded):
    """Identify the source of each of seven consecutive decoded frames.

    A cleaner P-frame can beat its noisier B-frame neighbour when searching
    compressed pictures against one raw image. Search the uncompressed inputs
    instead, retaining the original single-frame scores for inspection.
    """
    radius = 3
    count = 2 * radius + 1
    assert source.shape == decoded.shape and len(source) == 4 * radius + 1
    shifts = list(range(-radius, radius + 1))
    # Use the same seven output frames at every lag. No edge padding, rounding
    # of candidate errors, or preference for a tie at zero.
    errors = np.empty((count, count))
    correlation = []
    for col, shift in enumerate(shifts):
        ab = aa = bb = 0.
        for row in range(count):
            k = radius + row
            original = source[k + shift].astype(np.float32)
            shown = decoded[k].astype(np.float32)
            errors[row, col] = np.square(original - shown).mean(dtype=np.float64)
            if row:
                a = original - source[k + shift - 1]
                b = shown - decoded[k - 1]
                aa += (a * a).sum(dtype=np.float64)
                bb += (b * b).sum(dtype=np.float64)
                ab += (a * b).sum(dtype=np.float64)
        if aa == 0 or bb == 0:
            raise ValueError('No temporal signal to resolve this window')
        correlation.append(float(ab / np.sqrt(aa * bb)))
    def unique_minimum(values):
        idx = int(np.argmin(values))
        return shifts[idx] if np.count_nonzero(values == values[idx]) == 1 else None
    per_frame = [unique_minimum(row) for row in errors]
    motion = unique_minimum(-np.asarray(correlation))
    mean = unique_minimum(errors.mean(axis=0))
    agreed = mean if mean is not None and motion == mean and all(t == mean for t in per_frame) else None
    return dict(source_offsets=shifts, decoded_to_source=per_frame,
                mse_y=errors.round(7).tolist(), motion_r=np.round(correlation, 7).tolist(),
                motion_offset=motion, window_offset=mean, best_offset=agreed)


def resolve_sequence(take, movie, check, short):
    # Only within a continuous, unscaled-in-time shot. Never cross an edit or
    # accept a partial window. Portrait reframing still requires its own match.
    t = check['frame']
    start, count = t - 6, 13
    stream = probe(movie)['streams'][0]
    if (short or start < 0 or start + count > int(stream['nb_frames']) or
            any(start < cut < start + count for cut in studio.CUTS)):
        return None
    w, h = stream['width'], stream['height']
    def read_y(inputs, filters):
        raw = subprocess.check_output(studio.FF + ['-filter_threads', '8'] + inputs +
              ['-an', '-frames:v', str(count), '-vf', filters + 'extractplanes=y',
               '-fps_mode', 'passthrough', '-f', 'rawvideo', '-'])
        return np.frombuffer(raw, np.uint8).reshape(count, h, w)
    source = read_y(['-framerate', '60', '-start_number', str(start),
                     '-i', str(take / 'f%05d.bmp')], studio.encoder(w, h, [0], 'medium')[1] + ',')
    decoded = read_y(['-ss', f'{start / 60. - .00005:.6f}', '-i', str(movie)], '')
    result = match_sequence(source, decoded)
    result.update(first_output=t - 3, first_source=start, output_count=7)
    check['sequence'] = result
    print('Sequence', movie.name, t, 'source offsets', result['decoded_to_source'],
          'motion offset', result['motion_offset'], flush=True)
    return result['best_offset']


def resolve_checks(take,movie,summary,short):
    offsets=[]
    for result in summary['checks']:
        if result['best_offset']!=0:
            offset=resolve_frame(take,movie,result,short)
            if offset != 0:
                offset=resolve_sequence(take,movie,result,short)
            offsets.append(offset)
        else:
            offsets.append(0)
    summary['confirmed_on_frame']=sum(x==0 for x in offsets)
    print(movie.name,'matched',summary['confirmed_on_frame'],'of',len(offsets),flush=True)


def compare_share(take,share):
    # Compare the encoded mobile share with a direct Lanczos BT.709 reduction of
    # the uncompressed 4K original. The same 60 fps time base reaches both inputs.
    # Use all 4,500 frames so the selected phase cannot favour I-frames.
    # Retain the every-fifteenth subset for direct comparison with earlier takes.
    fn='perception_'+uuid.uuid4().hex[:8]+'.json'
    temp=take/fn
    down=studio.encoder(1920,1080,studio.CUTS,'slow')[1]
    chain=('[0:v]settb=1/60,setpts=N[copy];[1:v]'+down+',settb=1/60,setpts=N[ref];'
           '[copy][ref]libvmaf=log_fmt=json:log_path='+fn+':n_threads=10:n_subsample=1:shortest=1')
    try:
        subprocess.run(studio.FF+['-i',str(share),'-framerate','60','-start_number','0','-i','f%05d.bmp',
                      '-filter_complex_threads','6','-filter_complex',chain,'-an','-f','null','-'],
                      cwd=take,check=True)
        data=json.loads(temp.read_text('utf8'))
        frames=[(int(f['frameNum']),float(f['metrics']['vmaf'])) for f in data['frames']]
        assert [i for i,_ in frames]==list(range(4500))
        cuts=studio.STARTS+(4500,)
        def summary(group):
            values=np.array([v for i,v in group])
            worst,score=min(group,key=lambda t:t[1])
            return dict(count=len(group),mean=round(float(values.mean()),2),
                        p05=round(float(np.percentile(values,5)),2),worst_frame=worst,low=round(score,2))
        def section(interval):
            subset=frames[::interval]
            shots={'S'+str(i+1):summary([(idx,v) for idx,v in subset if lo<=idx<hi])
                   for i,(lo,hi) in enumerate(zip(cuts,cuts[1:]))}
            return dict(interval=interval,**summary(subset),below_50=sum(v<50. for _,v in subset),shots=shots)
        return dict(model='vmaf_v0.6.1',reference='raw 4K > 1080p Lanczos BT.709',
                    **section(15),full=section(1))
    finally:
        if temp.is_file() and temp.resolve()==temp and temp.parent==take: temp.unlink()


def main():
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--vmaf',action='store_true',help='Compare all 4,500 share frames against the uncompressed take')
    ap.add_argument('--full',action='store_true',help='Check every pixel, frame digest, full audio, and overlapping one-second lags')
    args=ap.parse_args()
    result=json.loads(studio.string(studio.PV/studio.REGISTRY))
    hashes=studio.current()
    take=studio.TMP/result['key']
    assert studio.owned(take)['key']==result['key']
    summary=dict(take=take.name,hashes=hashes,sound=[],pictures=[])
    for name in studio.PRINTS:
        short=name==studio.CLIP
        soundtrack=take/('reprise.wav' if short else 'programme.wav')
        details=compare_audio(studio.PV/name,soundtrack,reference_markers(short,result['audio']['wrist_passes']),args.full)
        print(name,details['offset_max_abs_samples'],details['min_normalised_correlation'],
              details['LUFS'],details['true_peak_dBTP'],flush=True)
        summary['sound'].append(details)
        assert details['offset_max_abs_samples']<FRAME/4 and details['min_normalised_correlation']>.86
        frames=compare_pictures(take,studio.PV/name,reference_markers(short),short)
        resolve_checks(take,studio.PV/name,frames,short)
        if args.full:
            assert details['offset_max_abs_samples']==0
            frames['full_raster']=full_raster(studio.PV/name,900 if short else 4500)
        assert frames['confirmed_on_frame']==len(frames['checks']), name+' has unconfirmed edit positions'
        summary['pictures'].append(frames)
        print('Picture:',frames['closest_on_frame'],'of',len(frames['checks']),'closest on frame, max MAE',
              frames['max_error'],flush=True)
    if args.vmaf:
        summary['share']=compare_share(take,studio.PV/studio.SHARE)
        print(summary['share'],flush=True)
    out=studio.CACHE/('Alignment_'+take.name+'.json')
    assert not out.exists() and out.resolve()==out and hashes==studio.current()
    studio.dump(out,summary)
    print(out)


if __name__=='__main__':
    main()
