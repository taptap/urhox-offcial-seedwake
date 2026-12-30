"""Summarize a finished Play.ps1 -vh-meter session. Read only unless --export is specified.

Run with the scene's live player loop. Wall time is measured from Update to Update.
Do not substitute the smoothed TimeStep, add overlapping GPU/CPU counters, or sum
views to estimate a frame. Optional exported samples can be audited without the game.
"""
import argparse
import bisect
import collections
import csv
import datetime as dt
import io
import json
import math
from pathlib import Path
import re
from statistics import fmean
import urllib.parse
import zipfile


ROOT = Path(__file__).resolve().parents[1]
CACHE = ROOT/'.cache'/'play'
OUT = ROOT/'docs'/'captures'/'M5'
WARM = 120
DIST = ('wall_ms main_ms gpu_ms submit_ms upload_ms wait_ms acquire_ms present_ms '
        'queue_ms draw primitives atlas_b bands copies source_dc dynamic_dc scheduled '
        'reuse required queries').split()
HARDWARE = ('cpu_percent rss_b private_b dedicated_b shared_b temperature_C clock_MHz '
            'power_W board_util_percent board_used_b board_total_b').split()
CUTS = [5,10,15,1000/60,20,25,30,1000/30,40,50,75,100]
VIEW = re.compile(r'view\.(\d+)\.name=([^\n]+)\nview\.\1\.available=1\n'
                  r'view\.\1\.begin=(\d+)\nview\.\1\.end=(\d+)')


def ensure(ok, message):
    if not ok:
        raise ValueError(message)


def safe(name):
    ensure(re.fullmatch('[a-zA-Z0-9_-]{1,60}',name),f'Invalid name {name}')
    return name


def load_csv(path):
    with path.open(encoding='utf-8',newline='') as file:
        return list(csv.DictReader(file))


def buf_csv(rows):
    f=io.StringIO(newline='')
    w=csv.DictWriter(f,fieldnames=list(rows[0]),lineterminator='\n')
    w.writeheader()
    w.writerows(rows)
    return f.getvalue()


def distribution(rows,key):
    a=sorted(float(r[key]) for r in rows if r[key])
    if not a:
        return {'n':0}
    def pct(q):
        return a[math.ceil(len(a)*q/100)-1]
    return dict(n=len(a),min=a[0],mean=round(fmean(a),5),p50=pct(50),p95=pct(95),
                p99=pct(99),max=a[-1])


def summarize(rows):
    ms=sum(int(r['wall_ms']) for r in rows)
    d={'frames':len(rows),'wall_s':ms/1000,'fps':round(1000*len(rows)/ms,4)}
    d.update({k:distribution(rows,k) for k in DIST})
    for b in (1000/60,1000/30,50):
        d[f'over_{b:.2f}ms']=sum(int(r['wall_ms'])>b for r in rows)
    d['copies_total']=sum(int(r['copies']) for r in rows)
    d['copies_histogram']=dict(sorted(collections.Counter(r['copies'] for r in rows).items()))
    return d


def slowest(rows,span_ms):
    """Lowest rate through any update using the shortest full-frame window
    ending there that spans at least span_ms. Report its actual boundaries.
    """
    start=int(rows[0]['clock_ms'])-int(rows[0]['wall_ms'])
    times=[start]+[int(r['clock_ms']) for r in rows]
    first=0
    worst=None
    for end in range(1,len(times)):
        target=times[end]-span_ms
        if target<start:
            continue
        while times[first+1]<=target:
            first+=1
        choice=((end-first)*1000/(times[end]-times[first]),first,end)
        if worst is None or choice<worst:
            worst=choice
    if worst is None:
        return None
    fps,a,b=worst
    return dict(start_ms=times[a],end_ms=times[b],wall_ms=times[b]-times[a],
                first=int(rows[a]['i']),last=int(rows[b-1]['i']),frames=b-a,
                steps=[int(rows[a]['step']),int(rows[b-1]['step'])],fps=round(fps,5))


def table_line(tag,group,rows,label=''):
    keys=['wall_ms','main_ms','gpu_ms','wait_ms','draw','primitives','copies']
    s=summarize(rows)
    line={'tag':tag,'range':group,'stage':label,'start_s':(int(rows[0]['clock_ms'])-
          int(rows[0]['wall_ms']))/1000,'duration_s':s['wall_s'],'frames':len(rows),'fps':s['fps']}
    for k in keys:
        for agg in ('mean','p95','p99','max'):
            line[k+'_'+agg]=s[k].get(agg)
    line['unique_gpu']=s['gpu_ms']['n']
    line['copies_total']=s['copies_total']
    line.update({k:v for k,v in s.items() if k.startswith('over_')})
    return line


def label(name):
    name=urllib.parse.unquote(name).removeprefix('Render Command - ').removeprefix('Quad - ')
    name=name.split(' => ')[0]
    name=re.sub(r'(Surface Compute|GBuffer Postprocess(?: Copy)?) \d+',r'\1',name)
    return name


def gpu_views(path,frames):
    # Raw begin/end ticks only. Each interval contributes to this pass total ONCE.
    if not path.exists():
        return {},[]
    rows=[]
    samples={}
    for chunk in path.read_text('utf-8').split('@ ')[1:]:
        i=int(chunk.splitlines()[0])
        if i<=WARM:
            continue
        row=frames[i-1]
        tick,stop,hz=re.search(r'\nsample=(\d+):(\d+):(\d+)',chunk).groups()
        ensure(i not in samples and row['begin_tick']==tick, f'GPU sample mismatch at {i}')
        ensure(abs((int(stop)-int(tick))*1000/int(hz)-float(row['gpu_ms']))<1e-5,
               f'GPU time mismatch at {i}')
        passes=collections.Counter()
        for _,n,a,b in VIEW.findall(chunk):
            ensure(int(b)>=int(a),f'Inverted GPU interval at {i}')
            passes[label(n)]+=(int(b)-int(a))*1000/int(hz)
        samples[i]=passes
    names=set().union(*(v.keys() for v in samples.values()))
    if samples:
        av={k:round(fmean(v[k] for v in samples.values()),6) for k in names}
        names=sorted(names,key=lambda k:(-av[k],k))
        for i,v in samples.items():
            rows.append({'i':i,'step':frames[i-1]['step'],'gpu_ms':frames[i-1]['gpu_ms'],
                         **{k:round(v[k],6) for k in names}})
        return {'samples':len(rows),'mean_ms':{k:av[k] for k in names}},rows
    return {},[]


def get_run(tag):
    with (CACHE/'runs.jsonl').open(encoding='utf-8') as file:
        run=next(r for r in reversed([json.loads(s) for s in file]) if r['tag']==tag)
    ensure(Path(run['project']).resolve()==ROOT and run['entry']=='_proc/Bench.lua' and
           '-vh-meter' in run['args'],'Not a metered player launch')
    return run


def verify(run,frames,receipt,hw,log):
    count,elapsed,valid=map(int,re.search(
        r'VH/STATS frames=(\d+) elapsed_ms=(\d+) unique_gpu=(\d+)',receipt).groups())
    ensure(len(frames)==count and count>WARM and 'VH/EXIT after final present' in receipt,
           'Missing end of frame capture')
    last=0
    seen=set()
    first=int(frames[0]['frame'])
    for i,r in enumerate(frames,1):
        ensure(int(r['i'])==i and int(r['frame'])==first+i-1 and int(r['wall_ms'])>=0
               and int(r['clock_ms'])==last+int(r['wall_ms']),f'Gap at {i}')
        last=int(r['clock_ms'])
        tick=r['begin_tick']
        if tick:
            ensure(tick not in seen and float(r['gpu_ms'])>0,f'Duplicate or invalid GPU time at {i}')
            seen.add(tick)
        else:
            ensure(not r['gpu_ms'],'GPU ms with no timestamp')
    ensure(len(seen)==valid and last==elapsed,'Totals disagree')
    ensure(hw and all(int(r['pid'])==run['pid'] for r in hw),'Check telemetry PID')
    ensure(not re.search(rb'ERROR|stack traceback|Failed to compile',log),'Runtime error')
    gpu=re.search(rb'Selected GPU name: ([^\r\n]+)',log)[1].decode('utf-8')
    ensure(all(not v['board'] or v['board']==gpu for v in hw),'NVML device mismatch')
    dims=f"{run['width']}x{run['height']}"
    ensure(f'VH/METER {dims} scaleLimit=0 ' in receipt,'Non-native resolution')
    ensure(f"VH/VIEW {run['width']}.0x{run['height']}.0" in receipt and
           'Vulkan temporal=true cache=true atlas=268435456.0 cluster=true' in receipt,
           'Resolution or render flags did not pass')
    route=next((p.split('=',1)[1] for p in run['args'] if p.startswith('-vh-route=')),None)
    if route in ('tour','express'):
        ensure('-vh-hud' in run['args'] and 'VH/VISOR ' in receipt and
               'VH/JOURNEY finished=true' in receipt and
               'ridden=true gate=true prism=true valves=3 keeper=0 lit=true beacons=100' in receipt and
               set(int(f['step']) for f in frames)==set(range(1,17)) and
               not any(arg.split("=",1)[0]=="-vh-proof" for arg in run["args"]) and
               "VH/PROOF " not in receipt,'Incomplete or still-capture journey')
    return gpu,route


def warning_counts(log):
    counts=collections.Counter()
    for line in log.splitlines():
        if b'WARNING' not in line:
            continue
        key=next((s for s in ('Next log','anisotropic sampler','hint_normal','RuntimeRetargeterCache',
                 'AgentProject') if s.encode() in line),None)
        counts[key or line.split(b'WARNING')[-1].decode('gb18030','backslashreplace')[:170]]+=1
    return counts


def report(tag):
    path=CACHE/safe(tag)
    run=get_run(tag)
    frames=load_csv(path.with_suffix('.frames'))
    hw=load_csv(path.with_suffix('.hw'))
    receipt=path.with_suffix('.txt').read_text('utf-8')
    log=path.with_suffix('.log').read_bytes()
    gpu,route=verify(run,frames,receipt,hw,log)
    names={int(s):n for s,n in re.findall(r'VH/STAGE \d+->(\d+) t=[\d.]+ (.+)',receipt)}
    start=dt.datetime.fromisoformat(run['started'])
    ts=re.search(rb'\[([\d_ :\-]+)\]\[\d+\]\[Script\] VH/METER',log)[1]
    opened=dt.datetime.strptime(ts.decode(),'%Y-%m-%d %H_%M_%S_%f').replace(tzinfo=start.tzinfo)
    loading=(opened-start).total_seconds()
    rows=frames[WARM:]
    warm=int(frames[WARM-1]['clock_ms'])/1000
    end=int(frames[-1]['clock_ms'])/1000
    # OS counters have their own clock. Align to the timestamp of the VH/METER marker.
    active=[r for r in hw if warm+loading<=float(r['run_s'])<=end+loading]
    by_step=collections.defaultdict(list)
    windows=collections.defaultdict(list)
    histogram=[0]*(len(CUTS)+1)
    for f in rows:
        by_step[int(f['step'])].append(f)
        windows[(int(f['clock_ms'])-int(f['wall_ms'])-int(frames[WARM-1]['clock_ms']))//10000].append(f)
        histogram[bisect.bisect_left(CUTS,int(f['wall_ms']))]+=1
    top=sorted(rows,key=lambda r:-int(r['wall_ms']))[:10]
    passes,views=gpu_views(path.with_suffix('.views'),frames)
    evidence=[s for s in receipt.splitlines() if s.startswith('VH/') and not s.startswith('VH/SURGE')]
    info={'launch':run,'gpu':gpu,'route':route,'marker_s':loading,'error_count':0,
          'warning_counts':warning_counts(log),'from_first_update_incl_warmup':summarize(frames),
          'warmup':summarize(frames[:WARM]),'play':summarize(rows),
          'counters':{k:distribution(active,k) for k in HARDWARE},
          'histogram_wall_ms':{'upper_bounds_inclusive':CUTS+['inf'],'count':histogram},
          'longest_wall_intervals':top,'sampled_views':passes,'stages':names,
          'events':[s for s in evidence if s.startswith(('VH/METER','VH/JOURNEY','VH/END',
               'VH/FIELDNOTES','VH/VIEW ','VH/STATS','VH/EXIT','VH/RECOVER'))]}
    table=[table_line(tag,'warmup',frames[:WARM]),table_line(tag,'play',rows)]
    for k,group in sorted(by_step.items()):
        table.append(table_line(tag,str(k),group,names.get(k,'')))
    for k,group in windows.items():
        table.append(table_line(tag,f'window{k+1}',group))
    info['rolling_minimum']={}
    for span in (1000,5000,10000):
        low=slowest(rows,span)
        if low:
            key=f'low_{span//1000}s'
            info['rolling_minimum'][key]=low
            group=frames[low['first']-1:low['last']]
            table.append(table_line(tag,key,group,names.get(low['steps'][0],'')))
    raw={'frames.csv':path.with_suffix('.frames').read_bytes(),
         'hardware.csv':path.with_suffix('.hw').read_bytes(),
         'events.txt':'\n'.join(evidence)+'\n'}
    if views:
        raw['views_ms.csv']=buf_csv(views)
    return info,table,raw


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('tag',nargs='+',type=safe,help='Play.ps1 --tag value(s)')
    p.add_argument('--export',type=safe,help='Create new JSON, CSV, and compressed data files in M5')
    p.add_argument('--stages',action='store_true')
    o=p.parse_args()
    ensure(len(set(o.tag))==len(o.tag),'Repeated run')
    data={}
    stats=[]
    audit={}
    for tag in o.tag:
        info,table,raw=report(tag)
        data[tag]=info
        stats.extend(table)
        audit[tag]=raw
        print(f"{tag}: PID {info['launch']['pid']}  {info['gpu']}  {info['route'] or 'interactive'}")
        for line in table:
            if line['range']!='play' and not (o.stages and line['range'].isdecimal()):
                continue
            print(f"{line['range']:>6}  {line['frames']:6} steps  {line['duration_s']:7.3f}s "
                  f" {line['fps']:5.1f} fps  main {line['main_ms_mean']:5.2f} ms "
                  f" GPU {line['gpu_ms_mean'] or 0:5.2f} ms  DC {line['draw_mean']:6.1f}"
                  f"  F copies {line['copies_mean']:.2f}  {line['stage']}")
        print('Dedicated MiB (peak):',round(info['counters']['dedicated_b'].get('max',0)/(1024**2),2))
        print('Wall p95/p99/max (ms):',*[info['play']['wall_ms'][k] for k in ('p95','p99','max')])
    if not o.export:
        return
    OUT.mkdir(parents=True,exist_ok=True)
    ensure(OUT.resolve()==ROOT/'docs'/'captures'/'M5','Unexpected output location')
    base=OUT/o.export
    ensure(not any(base.with_suffix(suffix).exists() for suffix in ('.zip','.csv','.json')),
           'Choose a new export name')
    meta={
        'method':{
            'fps':'1000 * update count / sum(wall_ms). No trimming. The first 120 updates are also reported separately.',
            'clock':'Time:GetSystemTime(), 1 ms. dt_ms is smoothed simulation input only.',
            'percentiles':'nearest rank. Timings in ms, *_b in bytes. Decimal frame thresholds use exact fractions.',
            'gpu':'Asynchronous Vulkan timestamp pairs. Gaps stay empty. Views are sampled and grouped per label, with zero for inactive passes.',
            'cpu':'GetMainThreadFrameTime and overlapping render-thread counters. Do not add them to each other or GPU time.',
            'shadows':'bands,copies,source_dc,dynamic_dc are x,y,z,w of GetTemporalShadowStaticCacheStatistics.',
            'hardware':'~750 ms samples. PDH per PID, psutil process CPU (100% per core), NVML whole board. run_s measured since launch.',
            'rolling':'After warmup, use the shortest whole-frame interval ending at each sample that spans at least 1, 5 or 10 s. Report the lowest rate over actual elapsed milliseconds. start_ms and end_ms include warmup. first and last are inclusive update numbers.',
            'interval':'Update at observation determines stage. GPU data can be several frames older. Windows group updates by first wall timestamp in 10 s bins after warmup.',
        },'runs':data}
    with zipfile.ZipFile(base.with_suffix('.zip'),'x',zipfile.ZIP_DEFLATED,compresslevel=8) as z:
        for tag,records in audit.items():
            for name,content in records.items():
                z.writestr(f'{tag}/{name}',content)
    with zipfile.ZipFile(base.with_suffix('.zip')) as z:
        ensure(z.testzip() is None,'Audit archive invalid')
    with base.with_suffix('.csv').open('x',encoding='utf-8-sig',newline='') as f:
        f.write(buf_csv(stats))
    with base.with_suffix('.json').open('x',encoding='utf-8',newline='\n') as f:
        json.dump(meta,f,indent=2,ensure_ascii=False,allow_nan=False)
        f.write('\n')


if __name__=='__main__':
    main()
