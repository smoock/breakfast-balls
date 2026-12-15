#!/usr/bin/env python3
"""Stereo post mix for the 60 fps edit. Run foley.py first."""
import json, os, subprocess
from pathlib import Path
import numpy as np

folder = Path(__file__).resolve().parent.parent
scratch = Path(os.environ.get("CUT","/private/tmp/bbcut"))
effects = Path("/private/tmp/bbfoley")
sheet = json.loads((effects/"cues.json").read_text())
sr=48000
def read(p):
    return np.frombuffer(subprocess.check_output(["ffmpeg","-loglevel","error","-i",str(p),"-ac","2","-ar",str(sr),"-f","f32le","-"]),dtype="<f4").reshape(-1,2).copy()

music=read(folder/"Second Serving.wav")
sfx=np.zeros_like(music)
n=len(music)
clock=np.arange(n)/sr
duck=np.zeros(n)
samples={name:read(effects/(name+".wav")) for name in sheet}

def level(db):
    return 10**(db/20)

def place(s,at,db=0.,pan=0.,rate=1.,lead=0.,flip=False):
    if rate!=1.:
        t=np.arange(0,len(s)-1,rate)
        k=t.astype(int)
        s=s[k]+(s[k+1]-s[k])*(t-k)[:,None]
    if flip:s=s[:,::-1]
    a=round((at-lead/rate)*sr); b=min(n,a+len(s))
    output=s[max(0,-a):b-a]*level(db)
    sfx[max(0,a):b]+=output*np.sqrt([1-pan,1+pan])

def cue(name,at,db,pan=0.,rate=1.,flip=False,duck_db=0.):
    place(samples[name],at,db,pan,rate,sheet[name]['preroll'],flip)
    if duck_db:
        dip=np.interp(clock-at,[-1,-.12,-.018,.085,.295,1],[0,0,1,1,0,0])
        duck[:] -= dip*duck_db

def bell(at,pitch,db,pan=0.):
    # Diner counter bell, partials around the final harmony.
    t=np.arange(round(sr*1.65))/sr
    out=[]
    for f in [pitch,pitch*1.0018]:
        y=sum(a*np.sin(t*2*np.pi*ratio*f)*np.exp(-decay*t) for a,ratio,decay in
              [(1,1,4.5),(.38,1.99,6),(.19,2.63,8),(.1,4.03,12)])
        out.append(y*(1-np.exp(-t*4200)))
    tone=np.array(out).T
    place(tone/abs(tone).max(),at,db,pan)

def swipe(t,gain,reverse=False):
    cue("flyby",t,gain,rate=2.5,flip=reverse)
def punch(t,gain):
    tx=np.arange(int(.55*sr))/sr
    sig=np.sin(2*np.pi*(45*tx+1.7*(1-np.exp(-44*tx))))*np.exp(-12*tx)*(1-np.exp(-400*tx))
    place(np.stack([sig,sig],axis=1),t,gain)

# Opening, with the birds exposed for a beat after the splash.
birdgain=np.interp(clock,[0,.13,3.7,4.1,4.75,5.4,11.7,12.2,15.9,16.2,27.5,29.6,32.8,33.48,34.3,39.99],
                  [-65,-24,-26,-17,-19,-29,-29,-80,-80,-28,-30,-20,-23,-32,-70,-80])
sfx+=samples['birds']*level(birdgain[:,None])
cue('iron',1.50,-3.3,duck_db=2.2)
cue('flyby',2.03,-11,rate=1.03)
cue('splash',4.,-4.2)
cue('rewind',4.635,-11,rate=1.19)
cue('iron',6.,-2.8,rate=1.044,duck_db=1.65)
punch(6.,-13.)
cue('flyby',6.62,-11,rate=.95,flip=True)
cue('bounce',8.72,-9.5,pan=-.22)
cue('bounce',9.14,-13.,pan=-.02,rate=1.07)
swipe(9.99,-14)
# Hand-dealt cards. A soft series of paper clicks, then a rising meter.
swipe(12.,-10)
for i in range(8):
    cue('bounce',12.21+.065*i,-22.,.3*((i%4)-1.5),rate=1.9+i*.1)
swipe(14.30,-11,True)
punch(14.47,-13)
for i in range(10):
    cue('putter',14.67+.038*i,-26+i*.42,pan=i*.06-.30,rate=1.21+(.08*i))
bell(15.04,1174.66,-24)
swipe(16.,-11,True)
cue('driver',18.,-3.,duck_db=1.95)
punch(18.01,-15.)
cue('flyby',19.76,-10.5,rate=.95)
swipe(21.56,-12)
for i in range(4):
    cue('iron' if i%2==0 else 'driver',22.409+i*.44,-8+i*.70,pan=-.64+i*.43,rate=[1.08,.97,1.15,.91][i],duck_db=1.)
swipe(24.5,-12)
cue('iron',25.5,-6.,pan=-.14,rate=1.18,duck_db=1.50)
cue('bounce',25.513,-14,rate=.72)
cue('flyby',26.055,-14,rate=1.4,flip=True)
cue('cup',27.16,-10.,rate=1.09)
punch(27.995,-18)
# The slow roll should have room to breathe.
cue('putter',30.,-5.,pan=-.16,duck_db=2.5)
cue('roll',30.07,-19.,rate=.895)
cue('cup',33.46,-5.2,pan=.055,rate=.936)
cue('applause',33.64,-11.)
punch(34.0,-11.5)
swipe(34.11,-15)
bell(38.095,1567.98,-13)
pre=music*level(duck[:,None])+sfx
print('mix peaks',np.max(abs(pre),axis=0))
subprocess.run(['ffmpeg','-y','-loglevel','error','-f','f32le','-ar',str(sr),'-ac','2','-i','-',
                '-af','volume=1.45dB,aresample=192000,alimiter=limit=0.832:attack=5:release=70:level=0:latency=1,aresample=48000',
                '-c:a','pcm_s24le',str(scratch/'mix.wav')],input=pre.astype('<f4').tobytes(),check=True)
