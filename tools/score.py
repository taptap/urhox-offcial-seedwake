"""Offline, 48 kHz stereo sound stage for 守灯.

The only source audio is the game's own SoundSynth bank, bounced by FilmMix.lua.
Event offsets and the short edit are integers in the director's 60 Hz timebase.
"""
from functools import lru_cache
import json
import math
import re
from pathlib import Path
import subprocess

import numpy as np
from scipy.io import wavfile
from scipy import signal
from scipy.ndimage import maximum_filter1d, gaussian_filter1d

RATE=48000
FRAME=800
RIBS=(2134,2206,2252)
PADS=(3433,3491,3552)
VENTS=(3159,3388,3631)
REPLIES=(4188,4229,4270)
BLOOMS=(4146,4165,4184,4202,4221)
# The vertical assembly is cut to six 96 bpm bars. Each record gives the first source
# frame, duration and optical centres (master width fractions) along the local rail.
# Follow the sail from dusk to night; the title sits left of the convoy.
VERTICAL=[
    (6,72,[.45,.46,.47,.48]),
    (143,102,[.622,.64,.665,.687]),
    (750,114,[.587,.586,.581,.59]),
    (1250,84,[.401,.435,.452,.45,.432]),
    (1460,114,[.483,.477,.48,.492,.48,.505,.565]),
    (1971,84,[.31,.323,.352,.338,.304]),
    (2574,66,[.61,.637,.685,.72]),
    (3525,90,[.482,.493,.516,.555,.587,.603]),
    (3768,66,[.486,.495,.529,.516,.504]),
    (4314,108,[.208,.208]),
]
assert sum(n for _,n,_ in VERTICAL)==900

def read_strokes(text):
    """Actual wrist passes from the weighted rig. World-space sound follows the rail camera."""
    regex=r'^VH/STROKE f=(\d+) hand=(-?1) range=([\d.]+) pan=(-?[\d.]+) depth=(-?[\d.]+)'
    data=[(int(f),int(side),float(d),float(pan),float(depth))
          for f,side,d,pan,depth in re.findall(regex,text,re.M)]
    assert data==sorted(data) and len({e[0] for e in data})==len(data)
    for f,hand,distance,pan,depth in data:
        assert 1526<=f<2850 and distance>0 and abs(pan)<=1. and depth>0, f
    # Only moving sections: no artificial wrist sounds for the two held poses.
    for start,end in ((1526,1800),(1800,1928),(2100,2400),(2400,2613),(2700,2829)):
        pairs=[(f,side) for f,side,_,_,_ in data if start<=f<end]
        assert pairs and pairs[0][0]-start<48 and end-pairs[-1][0]<76,pairs
        assert all(28<=b-a<=40 and u==-v for (a,u),(b,v) in zip(pairs,pairs[1:])),pairs
    return data


def read(directory,sound,index=1):
    rate,x=wavfile.read(directory/f'{sound}{index}.wav')
    assert rate==RATE and x.dtype==np.int16
    return np.float32(x.reshape(len(x),-1))*(1./32768.)

def passage(x,hz,kind='lowpass',order=2):
    sos=signal.butter(order,hz,fs=RATE,btype=kind,output='sos')
    return np.float32(signal.sosfilt(sos,x,axis=0))


def envelope(samples,knots):
    u,v=zip(*knots)
    return np.interp(np.arange(samples),np.asarray(u)*FRAME,v).astype(np.float32)[:,None]


def level(x):
    return 10*np.log10(np.maximum(1.e-12,(x*x).mean()))


class Edit:
    def __init__(self,bank):
        self.read=lru_cache(maxsize=75)(lambda name,variant=1: read(bank,name,variant))
        self.music=np.zeros((4500*FRAME,2),np.float32)
        self.effects=np.zeros_like(self.music)
        self.events=[]
        self.delay=np.zeros_like(self.music)

    def spot(self,frame,name,gain,variant=1,pan=0.,rate=1.,room=.13,cutoff=0):
        """Stamp a source with an equal-power pan and an optional room return."""
        start=int(frame)*FRAME
        a=self.read(name,variant)
        if rate!=1.:
            a=signal.resample_poly(a,1000,round(1000*rate),axis=0)
        if cutoff:
            a=passage(a,cutoff)
        a=a[:len(self.effects)-start]
        portion=slice(start,start+len(a))
        voice=a*np.asarray([math.sqrt(1-pan)*gain,math.sqrt(1+pan)*gain],np.float32)
        self.effects[portion]+=voice
        if room>0: self.delay[portion]+=voice*room
        self.events.append((int(frame),name,variant))

    def bed(self,name,knots,background=True):
        wave=self.read(name)
        dest=self.music if background else self.effects
        gains=envelope(len(dest),knots)
        for start in range(0,len(dest),len(wave)):
            target=slice(start,min(len(dest),start+len(wave)))
            chunk=wave[:target.stop-start]
            if chunk.shape[1]==1:
                # Spatial ambience: offset only the right side of a continuous loop.
                r=np.roll(wave,len(wave)//3,axis=0)
                chunk=np.concatenate([chunk,r[:len(chunk)]],axis=1)
            dest[target]+=chunk*gains[target]

    def orchestra(self):
        self.bed('canopy',[(0,.036),(279,.156),(401,.237),(721,.13),(1255,.18),(1529,.044),
                           (1930,.135),(2350,.149),(2602,.07),(2910,.21),(3569,.12),(3990,.22),(4340,0)])
        self.bed('seeds',[(0,.031),(147,.249),(293,.427),(520,.21),(751,0),(1533,0),(1680,.246),
                          (1970,.153),(2389,.26),(2619,.46),(2839,0),(3776,0),(3930,.29),(4210,.41),(4390,0)])
        self.bed('run',[(0,0),(614,0),(750,.443),(1208,.552),(1350,.389),(1499,0),(2620,0),
                        (2785,.216),(3049,.419),(3300,.26),(3616,.459),(3726,.04),(3796,0)])
        self.bed('chorale',[(0,0),(191,.089),(310,.031),(590,.072),(903,.192),(1334,.284),
                            (1485,0),(2227,0),(2597,.21),(2850,.251),(3240,.117),(3651,.235),
                            (3787,.04),(3982,.331),(4159,.456),(4270,.211),(4420,0)])
        self.bed('breakers',[(0,0),(104,0),(128,.21),(307,.119),(752,.063),(1478,.176),(1544,0),
                             (3910,0),(4195,.098),(4470,.033),(4499,0)],False)
        self.bed('cascade',[(0,0),(1070,0),(1436,.134),(1538,0),(2749,0),(2866,.076),(2968,0)],False)
        self.bed('rain',[(0,0),(751,0),(849,.114),(1235,.143),(1407,.108),(1532,.077),(1544,0)],False)
        self.bed('depth',[(0,.094),(43,.213),(106,.185),(128,0),(1510,0),(1553,.216),(1911,.153),
                          (2416,.186),(2693,.169),(2760,.241),(2854,0)],False)
        self.bed('turbine',[(0,0),(2644,0),(2781,.079),(3049,.145),(3241,.07),(3667,.142),(3900,.08),(4021,0)],False)
        coda=self.read('solstice')
        i=4050*FRAME
        self.music[i:i+len(coda)]+=coda*.217


    def foley(self,strokes):
        hit=self.spot
        for j,n in enumerate(RIBS):
            hit(n,'spring',.117,1,(j-1)*.37,.92,.31)
        for j,n in enumerate(PADS):
            hit(n,'ratchet',.13,1+j%2,.24,.83,.21)
        for j,n in enumerate(REPLIES):
            hit(n,'swell',.091,2,(j-1)*.31,1.,.26)
        hit(14,'puff',.143,1,-.13,.84,.22)
        hit(121,'gull',.073,2,-.36,.98,.15)
        hit(174,'reed',.182,2,.225,.57,.08)
        hit(228,'swell',.155,1,.076,.983,.19)
        hit(324,'gull',.033,1,-.45,1.06,.196,6200)
        hit(372,'gull',.029,2,.53,.86,.175)
        for i,frame in enumerate(range(306,510,26)):
            hit(frame,'wood',.047+.013*(i%2),1+i%3,.18*(-1)**i,.83+.084*(i%3),.05)
            if i not in (2,5):
                hit(frame+3,'reed',.028+.012*(i%3),1+(2*i)%3,-.29*(-1)**i,.741+.127*(i%3),.03,5400)
        hit(520,'resolve',.252,1,-.04,1.,.29)
        hit(528,'swell',.173,2,-.04)
        hit(610,'reed',.115,2,.25,.662)
        for i,n in enumerate((569,602,635,668)):
            hit(n,'hoof',.146+.035*i,1+i%3,-.217+.094*i,.871+.047*i,.097)
        hit(646,'signal',.173,1,.23,1.122)
        hit(686,'call',.231,2,-.06,.97,.239)
        hit(713,'swell',.218,2,.211)
        # A syncopated double beat, then the second animal closes from camera right.
        hit(750,'keel',.181)
        for j,n in enumerate(range(750,1347,19)):
            drive=1.0 if n<1117 else .62
            hit(n,'hoof',(.192+.036*(j%2))*drive,1+j%3,.051,.814+.059*(j%4),.075)
            hit(n+6,'hoof',.127*drive,1+(j+1)%3,-.131,1.047+.089*(j%2),.09)
            hit(n+7,'reed' if n<870 else 'paddle',.128,1+j%3,.211,1.457+.16*(j%2),.03)
            if 840<n<1180:
                f=(n-840)/340.
                hit(n+12,'hoof',.131*(.467+f),1+j%3,.66-1.21*f,1.197+.047*(j%4))
        hit(848,'thunder',.254,1,.331,.93,.37)
        hit(968,'signal',.132,1,.472,.674)
        hit(1021,'call',.181,3,-.334,.927,.193)
        hit(1126,'thunder',.161,2,-.564,1.19,.26)
        hit(1194,'swell',.284,2,.1)
        hit(1255,'ratchet',.359,2)
        hit(1298,'rupture',.291,1,0.,.963,.227)
        hit(1309,'scatter',.382,3,.507,.91,.28)
        hit(1331,'scatter',.21,1,-.597,1.21,.118)
        for k,n in enumerate((1350,1363,1376,1389,1401)):
            hit(n,'wood',.231+.018*k,1+k%3,.17*(-1)**k,.88+.12*(k%3))
        hit(1402,'reed',.253,1,-.242,.57)
        hit(1449,'swell',.246,2,-.122)
        hit(1526,'plunge',.599,1,.06,.88,.226)
        hit(1542,'keel',.134,2,.256,.68,.19,850)
        # A pressure front on the power stroke. The ramp opens into a larger
        # resonant space. The mechanical swimmer has a distinct, lower wash.
        for j,(n,side,d,pan,depth) in enumerate(strokes):
            distance=1./(1.+(d/6.24)**2)
            tunnel=n>=2400
            amount=(.234 if tunnel else .192)*distance*(1.+side*.038)
            pitch=.956+.023*side+.015*(j%3)-.003*depth
            hit(n,'stroke',amount,1+(j*3)%5,pan*.86,pitch,.327 if tunnel else .098,1840.-d*68.)
        hit(1614,'call',.201,2,-.235,.539,.33)
        hit(1668,'signal',.228,1,.23,.756,.48)
        hit(1733,'paddle',.097,3,-.232,.61,.17,653)
        hit(1822,'puff',.105,1,.1,1.26,.316)
        hit(1967,'ripple',.169,1,.18,.838,.23)
        hit(2017,'ripple',.251,1,-.23,1.,.35)
        hit(2252,'resolve',.174,1,.35,1.03,.23)
        hit(2376,'swell',.116,2)
        for j,n in enumerate((2421,2476,2531,2586)):
            hit(n,'signal',.087,1,.59*(-1)**j,.68+.117*j,.482,1970)
        hit(2613,'resolve',.297,1,.17,1.04,.45)
        hit(2681,'swell',.206,2)
        hit(2847,'plunge',.301,2,.062,1.331,.28)
        for i,n in enumerate(range(2864,3060,15)):
            hit(n,'wood',.169-.006*i,1+(i+2)%3,.14*(-1)**i,.82+.12*(i%2),.44)
        hit(2938,'clang',.142,2,.317,.41,.483)
        hit(2993,'call',.247,3,0.,.701,.312)
        for j,n in enumerate(VENTS):
            pan=(0.,-.31,.33)[j]
            hit(n-79,'engage',.187,1,pan,1.,.13)
            hit(n-74,'ratchet',.18,1+j%2,pan,.866,.231)
            hit(n-46,'swell',.14,2,pan,.91,.252)
            hit(n,'plunge',.314,2,pan,.72,.28)
            hit(n+6,'clang',.273,j+1,pan,.83,.37)
            hit(n+19,'spring',.154,1,pan,.85+.17*j,.45)
        for j,n in enumerate((*range(3093,3161,14),*range(3423,3597,14))):
            hit(n,'wood',.141,1+j%3,.13*(-1)**j,.86+.13*(j%2),.21)
        hit(3756,'engage',.225,1,-.06,1.12,.18)
        hit(3808,'resolve',.31,1,.12,.84,.391)
        hit(3862,'swell',.198,1,.05,.79,.327)
        hit(3973,'keel',.193,1,-.027,1.,.177)
        hit(3975,'spring',.146,1,-.163,.788,.381)
        for j,n in enumerate((4018,4055,4093,4130,4168,4205)):
            hit(n,'signal',.049+.006*j,1,(-1)**j*(.316+.061*j),2**((j-3)/6),.51)
        hit(4115,'ripple',.148,1,.241,.704,.19)
        hit(4305,'gull',.028,2,.446,.763,.231,2800)
        for j,frame in enumerate(BLOOMS):
            hit(frame,'pollen',.052-.003*j,j+1,-.57+.188*j,1.,.36)
        hit(4339,'keel',.109,1,.076,1.,.379)
        hit(4441,'reed',.031,3,-.51,.77)

    def rooms(self):
        # Unequal first reflections, decorrelated gallery tail, and a low-pass curtain at the meniscus.
        reflections=passage(self.delay,6100)
        for i,millis in enumerate((37,59,89,137,161,217,283,311,397,473,553,677,823,1019,1231,1541)):
            samples=round(millis*RATE/1000)
            gain=.74*math.exp(-millis*.00194)
            self.effects[samples:]+=gain*reflections[:-samples,::(-1 if i%2 else 1)]
        ocean=envelope(len(self.effects),[(0,1),(107,1),(126,0),(1530,0),(1546,1),(2841,1),(2858,0)])
        self.effects+=(passage(self.effects,1570,order=3)-self.effects)*ocean*.94

    def printmaster(self,vertical=False):
        if not vertical:
            return self.music+self.effects
        n=900*FRAME
        sound=np.zeros((n,2),np.float32)
        # Hard visual cuts with de-clicked FX joins and short outgoing tails.
        begin=0
        for number,(frame,total,_) in enumerate(VERTICAL):
            frames=total*FRAME
            extra=min(5*FRAME,n-begin-frames)
            a=self.effects[frame*FRAME:frame*FRAME+frames+extra].copy()
            if number:
                a[:4*FRAME]*=np.sin(np.linspace(0,np.pi/2,4*FRAME))[:,None]
            if extra:
                a[-extra:]*=np.cos(np.linspace(0,np.pi/2,extra))[:,None]
            sound[begin:begin+len(a)]+=a
            begin+=frames
        assert begin==n
        # Keep the orchestra in phase across the four jumps in the story.
        for name,points in (
            ('run',[(0,.23),(68,.373),(172,.523),(339,.494),(381,.284),(473,.24),
                    (559,.489),(678,.566),(732,.067),(750,.451),(829,.239),(896,0.)]),
            ('canopy',[(0,.176),(360,.119),(451,.192),(692,.131),(802,.211),(865,.16),(900,.0)]),
            ('seeds',[(0,.334),(128,.255),(268,0),(384,.17),(521,.261),(652,.025),(733,.234),(841,.451),(900,.041)]),
            ('chorale',[(0,.121),(229,.238),(407,.19),(601,.236),(754,.374),(836,.328),(900,0)])):
            sound+=self.read(name)[:n]*envelope(n,points)
        for frame,gain,idx in ((0,.144,1),(750,.207,2)):
            start=frame*FRAME
            voice=self.read('keel',idx)[:n-start]
            sound[start:start+len(voice)]+=voice*gain
        return sound


def loudness(x):
    cmd=['ffmpeg','-hide_banner','-nostdin','-f','f32le','-ar','48000','-ac','2','-i','pipe:0',
         '-af','loudnorm=I=-15:TP=-1.8:LRA=11:print_format=json','-f','null','-']
    msg=subprocess.run(cmd,input=np.float32(x).tobytes(),capture_output=True,check=True).stderr.decode('utf8')
    raw=json.loads(msg[msg.rfind('{'):msg.rfind('}')+1])
    return {k[6:]:float(v) for k,v in raw.items() if k.startswith('input_')}


def master(x,destination):
    # Remove infrasonics and retain the same duration down to the last sample.
    x=passage(x,29,'highpass')
    n=len(x)
    x[:2400]*=np.linspace(0,1,2400)[:,None]
    x[-14400:]*=np.linspace(1,0,14400)[:,None]
    assert np.isfinite(x).all()
    initial=loudness(x)
    drive=10**((-14.34-initial['i'])/20)
    x*=drive
    # A linked two-channel crest limiter. Envelope points are spaced 1ms apart.
    # This preserves small interaural level differences and stereo placement.
    pk=np.max(np.abs(x).reshape(-1,48,2),axis=(1,2))
    anticipate=maximum_filter1d(pk,25,origin=-6)
    curve=np.minimum(1.,.769/np.maximum(.0001,anticipate))
    curve=gaussian_filter1d(curve,4.1)
    gain=np.interp(np.arange(n),np.arange(len(curve))*48,curve)
    x*=gain[:,None].astype(np.float32)
    # Soft shoulder for any remaining transients above -2.5 dB.
    top=np.maximum(0,np.abs(x)-.746)
    x=np.sign(x)*(np.minimum(.746,np.abs(x))+.078*np.tanh(top/.078))
    report=loudness(x)
    adjust=min(-15.-report['i'],-1.85-report['tp'])
    x*=10**(adjust/20)
    left=np.int16(np.clip(np.rint(x*32767.),-32767,32767))
    assert not (left==32767).any() and not (left==-32767).any()
    result=loudness(np.float32(left)/32768.)
    assert result['tp']<=-1.48 and -17.7<=result['i']<=-13.,result
    assert -55.<level(x[-RATE:]) and level(x[:RATE])>-50.
    wavfile.write(str(destination),RATE,left)
    return {'file':destination.name,'frames':n//FRAME,'samples':n,'channels':2,
            'rate':RATE,'LUFS':result['i'],'true_peak_dBTP':result['tp'],'LRA':result['lra'],
            'crest_reduction_db':round(float(-20*np.log10(curve.min())),2)}


def render(directory,bank,strokes):
    edit=Edit(bank)
    edit.orchestra()
    edit.foley(strokes)
    edit.rooms()
    master_mix=master(edit.printmaster(),directory/'programme.wav')
    short_mix=master(edit.printmaster(True),directory/'reprise.wav')
    summary={'source':'Game/Sound/Canopy + _proc/FilmMix / SoundSynth','samples_per_frame':FRAME,
             'main':master_mix,'short':short_mix,'cues':len(edit.events),'vertical':VERTICAL,
             'wrist_passes':strokes}
    (directory/'marks.json').write_text(json.dumps({'mix':summary,'events':sorted(edit.events)},indent=2),'utf8')
    return summary


if __name__=='__main__':
    import sys
    marks=read_strokes(Path(sys.argv[3]).read_text(encoding="utf8"))
    print(json.dumps(render(Path(sys.argv[1]),Path(sys.argv[2]),marks),indent=2))
