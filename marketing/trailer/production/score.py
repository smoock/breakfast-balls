#!/usr/bin/env python3
"""Second Serving • 120 BPM • G major • 20 bars, composed for Breakfast Balls.

Run with python3 score.py on the production Mac. Needs NumPy, FFmpeg and
the installed GarageBand essential instrument library. These are individual
instrument notes and drum hits. All the parts below are scored from scratch.
The WAV is the final music mix. score.mid is the editable performance.
No recordings or sample banks are embedded in the source.

Bar numbers start at zero. All positions and note lengths in the arrangement
are sixteenth notes, so the 6 s downbeat, for example, is at bar 3, tick 0.
"""

from collections import defaultdict
from functools import lru_cache
from pathlib import Path
import math
import re
import subprocess
import wave

import numpy as np

SR = 48000
SECONDS = 40
N = SR * SECONDS
rng = np.random.default_rng(1907)
target = Path(__file__).resolve().parents[1] / "Second Serving.wav"
support = Path("/Library/Application Support")
gb = support / "GarageBand/Instrument Library/Sampler/Sampler Files"
exs = support / "Logic/EXS Factory Samples"
kit = exs / "Drum Kit Designer Consolidated"
keys = support / "Logic/Alchemy Samples/Keys/Electric Pianos/EPiano Mrk II"
machines = support / "Logic/Ultrabeat Samples/Gritty Funk"

def blank():
    return np.zeros((N, 2), np.float32)

bus = defaultdict(blank)

def db(d):
    return 10 ** (d / 20)

def rms(x):
    return np.sqrt(np.mean(x*x) + 1e-15)

def pitch(name):
    return 12 * (int(name[-1]) + 1) + dict(C=0,D=2,E=4,F=5,G=7,A=9,B=11)[name[0]] + name.count("#")

@lru_cache(None)
def note_map(folder):
    return {pitch(p.stem.split("_")[-1].split(" ")[-1]): p
            for p in sorted(folder.glob("*.wav"))}

@lru_cache(None)
def load(path):
    # The library's WAVs are 44.1 kHz PCM. FFmpeg converts the 16/24-bit AIFFs.
    if path.suffix == ".wav":
        with wave.open(str(path)) as f:
            assert f.getframerate() == 44100 and f.getsampwidth() == 2
            a = np.frombuffer(f.readframes(f.getnframes()), "<i2")
            return a.reshape(-1, f.getnchannels()).astype(float) / 32768
    out = subprocess.check_output(["ffmpeg", "-v", "error", "-i", str(path),
                                    "-ar", "44100", "-ac", "2", "-f", "f32le", "-"])
    return np.frombuffer(out, "<f4").reshape(-1, 2)

@lru_cache(None)
def bank(path):
    # Consolidated stereo PCM banks (mono for the guitar).
    with path.open("rb") as f:
        assert f.read(4) == b"caff"
    return np.memmap(path, offset=4096, dtype=">i2", mode="r").reshape(-1, 1 if "Strat" in path.name else 2)

@lru_cache(None)
def drums(name):
    if name in ["Claps", "Tambourine", "Sticks", "Shaker"]:
        path = kit / f"Drum Kit Designer {name}/AP v1 {name}_consolidated.caf"
    else:
        path = kit / f"Drum Kit Designer/Stereo/SoCal Kit {name}_consolidated.caf"
    x = bank(path)
    active = np.flatnonzero(np.any(x[:len(x)//64*64].reshape(-1,64*x.shape[1]),axis=1))
    starts = np.r_[active[0], active[1:][np.diff(active)>16]]*64
    return [x[a:b] for a,b in zip(starts, np.r_[starts[1:], len(x)])]

# Chosen articulations within our two banks. Offsets are in 1024-frame blocks.
strat = {52:17155,55:18006,57:18267,59:17785,60:20151,62:19038,64:19931,
         65:20950,67:19703,69:19288,71:20762,74:19478,79:20576,84:20390}
piano = {48:20114,51:20287,54:20460,57:20590,60:20720,63:20850,66:20980,
         69:21110,72:21240,75:21370,78:21479,81:21588,84:21675,87:21762,90:21849}
muted = {52:14470,55:14532,57:14408,59:15069,60:14948,62:14346,64:15317,
         65:14223,67:14284,69:14037,71:14098,74:14160}
bass_notes = {pitch(p.stem[-5:-3]): p.stem[:-1] for p in sorted(gb.glob("Finger*/IBFILA1*X07.aif"))}

@lru_cache(None)
def source(inst, n):
    if inst in ("gtr","mute","piano"):
        m = {"gtr":strat, "mute":muted,"piano":piano}[inst]
        key = min(m, key=lambda k: abs(k-n))
        path = next(exs.glob("01*/*.caf" if inst=="piano" else "07*/01*/*.caf"))
        i = m[key]*1024
        raw = bank(path)[i:i+int(44100*(1.2 if inst=="mute" else 2.3))]
        attack = np.where(np.max(abs(raw.astype(float)), axis=-1)>1200)[0][0]
        return raw[max(0,attack-100):].astype(float)/32768, key + (.065 if inst=="piano" else .02)
    if inst.startswith("bass"):
        key = min(bass_notes,key=lambda k:abs(k-n))
        path = gb / "Fingerstyle Electric Bass" / (bass_notes[key]+inst[-1]+".aif")
        return load(path),key+(.14 if key<40 else .04)
    m = note_map({
        "ep":keys, "tr":gb/"Trumpets/Trumpets_stac_f1", "trs":gb/"Trumpets/Trumpets_nA_sus_f",
        "tb":gb/"Trombones/Trombones_stac_ff1", "tbs":gb/"Trombones/Trombones_nA_sus_ff",
        "tbm":gb/"Trombones/Trombones_stac_mf1", "fl":gb/"Flute Solo/Flute_LV_na_sus_mf"
    }[inst])
    key = min(m,key=lambda k:abs(k-n+(12 if inst=="ep" else 0)))
    return load(m[key]),key+(12 if inst=="ep" else 0)

def at(tick):
    # A small shuffle on the up-sixteenths.
    return tick * .125 + (.011 if round(tick)%2 else 0)

def mix(group, time, a, level, pan=0, width=1, attack=.0005, release=.015):
    if len(a)<16: return
    start = round(time*SR)
    a = a.reshape(len(a),-1)
    mid = a.mean(axis=1)
    side = (a[:,0]-a[:,-1]) * (.5*width)
    y = np.column_stack(((mid+side)*math.sqrt(1-pan), (mid-side)*math.sqrt(1+pan)))
    w = min(round(.125*SR),len(a))
    ref = rms(y[:w])
    if group in ("section","brass","spark"):
        ref = max(ref, .91*max(rms(y[i:i+w]) for i in range(0,len(y),w)))
    y *= level / max(ref, .00005)
    d = min(round(attack*SR), len(a)//2)
    e = min(round(release*SR), len(a)-d)
    if d: y[:d] *= np.linspace(0,1,d)[:,None]
    if e: y[-e:] *= np.linspace(1,0,e)[:,None]**1.5
    lo, hi = max(0,start), min(N,start+len(a))
    if hi>lo:
        bus[group][lo:hi] += y[lo-start:hi-start]

def play(group, tick, a, semis, seconds, level, pan=0, width=1, delay=0, release=.025, bend=None, attack=.0006):
    # Pitch envelopes also drive the bass slides and falling horn flourish.
    t = np.arange(round(seconds * SR)) / SR
    shift = 2 ** (semis/12) * 44100
    if bend:
        envelope = np.interp(t/seconds, *zip(*bend))
        pos = np.cumsum(shift*2**(envelope/12)/SR)
    else:
        pos = t*shift
    pos = pos[pos<len(a)-1]
    i = pos.astype(int)
    x = a[i] + (a[i+1]-a[i])*(pos-i)[:,None]
    mix(group, at(tick)+delay, x, level, pan, width, attack, release)

# Portable note handoff for a DAW. It includes the played notes, percussion,
# pitch bends and cue map. The WAV carries the instrument sounds and mix.
parts = defaultdict(list)
tracks = [
    # name, zero-based General MIDI patch, pan, typical input level
    ("Fingerstyle bass",33,64,.145),
    ("Grand piano",0,76,.058),
    ("Electric piano",4,78,.054),
    ("Rhythm guitar",27,37,.052),
    ("Lead guitar",27,64,.115),
    ("Flute",73,74,.065),
    ("Trumpets",56,67,.108),
    ("Trombones",57,56,.088),
    ("Muted guitar",28,37,.052),
    ("Kit and percussion",0,64,1),
]
percussion = dict(K=36,S=38,s=40,A=39,h=42,H=42,O=46,C=49,T=50,M=47,L=43,R=37,a=54,q=82,X=51)

def write_midi(path):
    def variable(n):
        assert n>=0
        b=[n&127]
        while n>127:
            n >>= 7
            b.append(128 | (n&127))
        return bytes(b[::-1])

    def meta(tag, label):
        raw=label.encode("ascii")
        return bytes([255,tag])+variable(len(raw))+raw

    def track(label, events):
        data=bytearray(b"\x00"+meta(3,label))
        last=0
        for tick,order,event in sorted(events):
            data.extend(variable(tick-last)+event)
            last=tick
        data.extend(variable(38400-last)+b"\xff\x2f\x00")
        return b"MTrk"+len(data).to_bytes(4,"big")+data

    cues = [(0,"Tee up"),(4,"Splash"),(6,"Second serving"),(16,"Guitar"),
            (24,"Brass"),(28,"Band hits"),(30,"Putt"),(33.5,"Cup"),(34,"Title"),(38,"Button")]
    conductor = [(0,0,bytes([255,81,3,7,161,32])), (0,1,bytes([255,88,4,4,2,24,8])),
                 (0,2,bytes([255,89,2,1,0]))]
    conductor += [(int(s*960),3,meta(6,label)) for s,label in cues]
    # Format 1, one conductor track and ten instrument tracks, 480 PPQ.
    output = b"MThd"+bytes([0,0,0,6, 0,1, 0,len(tracks)+1, 1,224])
    output += track("Second Serving",conductor)
    for ch,(label,patch,pan,ref) in enumerate(tracks):
        events=[(0,0,bytes([192+ch,patch]))]
        for j,(cc,v) in enumerate([(10,pan),(101,0),(100,0),(6,16),(38,0),(101,127),(100,127)]):
            events.append((0,1+j,bytes([176+ch,cc,v])))
        # Avoid stacked note-ons for the same key when the piano rings over itself.
        limit=defaultdict(lambda:38400)
        for time,n,duration,level,bend in sorted(parts[ch], key=lambda e:-e[0]):
            begin=max(0,round(time*960))
            end=min(limit[n],begin+round(duration*960))
            if end<=begin: continue
            limit[n]=begin
            vel=max(1,min(127,round(98*level/ref)))
            events.append((begin,20,bytes([144+ch,n,vel])))
            events.append((end,10,bytes([128+ch,n,0])))
            if bend:
                for i in range(begin,end,8):
                    offset=np.interp((i-begin)/(end-begin),*zip(*bend))
                    v=8192+round(offset*512)
                    events.append((i,14,bytes([224+ch,v&127,v>>7])))
                events.append((end,11,bytes([224+ch,0,64])))
        output += track(label,events)
    path.write_bytes(output)

def note(group, inst, tick, n, length, volume, pan=0, **kw):
    channel = {"bass5":0,"bass7":0,"piano":1,"ep":2,"gtr":4 if group=="solo" else 3,
               "fl":5,"tr":6,"trs":6,"tb":7,"tbs":7,"tbm":7,"mute":8}[inst]
    parts[channel].append((at(tick)+kw.get("delay",0),n,length*.125,volume,kw.get("bend")))
    a, base = source(inst,n)
    semis = n-base + rng.uniform(-.023,.023)
    play(group, tick, a, semis, length*.125, volume*rng.uniform(.963,1.037), pan, **kw)

# Drum voicings and performance. Real kit plus a tuned sub and snare layer.
def hit(tick, name, velocity=1):
    n, choices, level, dur, pan, tune = {
        "K":("Kick",[11,13,14,15],.201,.29,0,-2.8),
        "S":("Snare",[32,33,39,73],.151,.36,.04,.5),
        "s":("Snare",[123,13,34],.077,.17,.03,1.25),
        "A":("Claps",[77,81,9,10],.061,.30,-.06,0),
        "h":("HiHat",[28,25,263,267],.040,.117,-.26,-1.15),
        "H":("HiHat",[92,94,95,104],.048,.211,-.24,-.5),
        "O":("HiHat",[142,147],.043,.255,-.26,0),
        "C":("Crash",[0,2,7,16],.052,1.48,.32,0),
        "T":("Toms",[16,18],.127,.32,-.25,1),
        "M":("Toms",[113,120],.136,.37,.15,-.5),
        "L":("Toms",[81,80],.143,.42,.39,0),
        "R":("Sticks",[3,6,7],.036,.175,.23,0),
        "a":("Tambourine",[128,130,131],.025,.12,.40,-1),
        "q":("Shaker",[54,55],.019,.117,.43,-1.4),
        "X":("Ride",[49,51],.03,.60,.31,-1)
    }[name]
    a = drums(n)[rng.choice(choices)].astype(float)/32768
    if n in ["Claps","Shaker","Tambourine"]:
        onset = np.where(np.abs(a).max(axis=1) > .04)[0][0]
        a = a[max(0,onset-190):]
    group = "kick" if name=="K" else "kit" if name in "SsTMLAR" else "air"
    delay = {"K":-.002,"S":.006,"A":.016,"q":-.011,"a":-.006}.get(name,0) + rng.uniform(-.004,.004)
    if tick%16==0 and name=="K": delay = 0
    parts[9].append((at(tick)+delay,percussion[name],min(.12,dur),velocity,None))
    play(group,tick,a,tune+rng.uniform(-.13,.13),dur,level*velocity,pan,
         width=.12 if name=="K" else .87,delay=delay,release=dur*.35)
    if name=="K":
        t = np.arange(round(.24*SR))/SR
        ph = 2*np.pi*(53*t + 1.27*(1-np.exp(-t*92)) + .38*(1-np.exp(-t*500)))
        sub = np.sin(ph)*np.exp(-14*t) + .025*rng.normal(size=len(t))*np.exp(-t*150)
        mix(group,at(tick)+delay,sub,.125*velocity,attack=.00017,release=.09)
    if name=="S":
        layer = load(machines / "SS_Kit05_Snare_1.aif")
        play(group,tick,layer,-.18,.32,.056*velocity,.01,delay=delay+.002,release=.1)

def groove(b):
    t=b*16
    for i,v in enumerate((.76,.32,1,.44,.7,.49,1,.32,.75,.31,1,.53,.6,.46,1,.39)):
        if i in [14,15] and b in [4,6,8,10,12,17]:
            if i==14: hit(t+i,"O",.88)
        elif b in [7,11,13,18] and i>=12: pass
        elif i%2==0 or i in (3,9) or b in (9,12,13):
            hit(t+i,"H" if i in (2,10) else "h",v)
        if b in [5,6,8,9,10,11,12,13,17,18]:
            hit(t+i,"q",v*.82)
        if b in [10,11,12,13,17,18] and i%4==2:
            hit(t+i,"a",1)
    pattern = {
        0: [0,3,6,8,11,14],1: [0,3,6,10,14],
        2: [0,4,6,8,12,14],3: [0,3,7,8,10],
        4: [0,3,6,8,11],5: [0,4,8,12]
    }[{3:0,4:1,5:0,6:3,7:4,8:1,9:0,10:2,11:2,12:5,13:2,17:0,18:4}[b]]
    for i in pattern:
        hit(t+i,"K",1 if i in (0,8,10) else .82 if i not in (4,12) else .72)
    for i in (4,12):
        hit(t+i,"S",1.03 if i==4 else .94)
        if b not in (8,9) or i==12: hit(t+i,"A",.91)
    if b in (3,5,8,10,12,17): hit(t,"C",1.15 if b in [3,12,17] else .64)
    if b in (3,5,8,13,17): hit(t+7,"s",.61)
    if b in (4,6,9,12): hit(t+10.95,"s",.58)
    if b in (10,11,12,13):
        for i in [0,4,8,12]: hit(t+i,"X",.78)
    if b in (7,11,13,18):
        for i,c in enumerate({7:"sTM",11:"TML",13:"sSS",18:"TM-"}[b]):
            if c!="-": hit(t+13+i,c,[.68,.79,.88][i])

# Rootless keyboard voicings, bright upper guitar triads, and low horn answers.
harmony = {
    "G":  ([50,59,64,69], [59,64,67], [55,62,71]),
    "C":  ([52,58,62,67], [58,62,64], [52,58,67]),
    "B":  ([51,57,62,66], [57,62,66], [51,57,66]),
    "E":  ([50,55,59,66], [59,62,67], [52,59,67]),
    "A":  ([49,55,59,66], [55,61,66], [49,55,64]),
    "Am": ([52,55,60,71], [55,60,64], [52,60,67]),
    "D":  ([54,60,64,71], [60,64,66], [54,60,69]),
    "D7": ([54,60,65,69], [60,65,69], [54,60,65])
}

def comp(tick, chord, dur, vel=1, wood=.6):
    for j,n in enumerate(harmony[chord][0]):
        note("keys","ep",tick,n,dur,.043*vel,.24,delay=rng.uniform(-.007,.007),release=.073)
        if wood:
            note("keys","piano",tick,n,dur+.4,.048*vel*wood,.21,
                 delay=.012*j/4,release=.12,width=.91)

def chop(tick,chord,vel=1,dur=.89,noisy=False):
    frets = harmony[chord][1]
    if tick%4==2: frets=frets[::-1]
    for j,n in enumerate(frets):
        note("rhythm","mute" if noisy else "gtr",tick,n,dur,.048*vel,-.52,
             delay=rng.uniform(-.004,.004)+j*.006-.006,release=.026)

def bass(tick, n, length, vel=1, bend=None):
    inst = "bass7" if vel>=.95 else "bass5"
    note("bass",inst,tick,n,length,.145*vel,delay=.005+rng.uniform(-.003,.003),
         bend=bend,release=.032,width=0)

def horns(tick,chord,level=1,dur=2.55):
    a,b,c = harmony[chord][2]
    long = dur>2.8
    for n,inst,weight,pan in [(a,"tbs" if long else "tb",1,-.22),
                               (b,"tbs" if long else "tbm",.83,.18),
                               (c,"trs" if long else "tr",1.04,.06)]:
        note("section",inst,tick,n,dur,.075*level*weight,pan,
             delay=rng.uniform(-.007,.003),width=.77,release=.083)

def melody(tick, n, dur, vel, harmony_note=None, dip=False):
    long = dur>2.4
    bend = [(0,-.85),(.15,0),(.87,0),(1,-.32)] if dip else None
    note("brass","trs" if long else "tr",tick,n,dur,.098*vel,.04,delay=-.006,
         width=.81,release=.056,bend=bend)
    note("brass","tbs" if long else "tbm",tick,harmony_note or n-12,dur,.071*vel,-.13,
         delay=-.017,width=.88,release=.056,bend=bend)
    if vel>.91:
        note("spark","piano",tick,n+12,dur+.18,.035*vel,.27,
             delay=.001,release=.065)
        note("spark","fl",tick,n+12,dur,.027*vel,.19,delay=-.012,
             width=.66,release=.053,bend=bend)

def theme(b, answer):
    t=b*16
    # Long-short call, a little blue-note pickup and a three-note descent.
    for i,n,d,v,h in [
        (0,71,2.52,1.08,55),(3,74,1.48,.93,59),(5,76,1.03,.90,64),
        (6,74,3.36,1.04,59),(10,71,1.47,.87,0),
        (12,69,1.55,.96,0),(14,67,1.64,.94,0)
    ]:
        melody(t+i,n,d,v,h,i==6)
    if answer=="stop": return
    reply = {
        "blue":[(0,70,1.55,.99,52),(3,72,1.49,.88,58),(6,74,3.95,1.02,58),
                (11,72,1,.75,0),(12,70,1.39,.95,0),(14,67,1.57,.95,0)],
        "five":[(0,69,1.45,.93,54),(3,69,1,.78,60),(4,72,1.56,.91,54),
                (7,74,2,1.05,54),(10,72,1.58,.93,0),(12,69,1.51,.88,0),(14,66,1.49,.96,0)],
        "up":[(0,70,1.7,1,52),(3,72,1.4,.9,58),(6,74,2.7,1,58),
              (9,76,1,.9,60),(10,77,1.5,.98,62),(12,79,3.01,1.09,64)]
    }[answer]
    for i,n,d,v,h in reply:
        melody(t+16+i,n,d,v,h,i in (0,6))

def opening():
    # A casual count-in, leaving the fourth beat open for the swing.
    bass(0,31,5,.84)
    bass(6,38,1.65,.75)
    bass(8,43,2,.73)
    comp(0,"G",5,.94)
    comp(6,"G",1.8,.81)
    chop(3,"G",.77)
    chop(9,"G",.91)
    hit(0,"K",.78)
    for i in [2,6,10,14]:
        hit(i,"h",.71)
    for i in [4,7,10]:
        hit(i,"R",.86 if i!=7 else .42)
    for i,n,d in [(0,71,2.5),(3,74,1.44),(5,76,1),(6,74,3.6)]:
        note("solo","piano",i,n,d+.78,.102,.08,release=.125)
        note("spark","fl",i,n,d,.062,-.04,release=.066)
    bass(16,33,3,.85)
    bass(20,40,2.57,.62)
    bass(22,45,1.67,.82)
    bass(24,38,7.92,.85,[(0,0),(.46,0),(1,-8)])
    comp(16,"Am",2.22)
    comp(22,"Am",1.58,.89)
    comp(24,"D",4.8)
    for i in [16,22,24]: hit(i,"K",.83)
    for i in [18,20,23,24]: hit(i,"h",.8)
    hit(20,"S",.72)
    hit(20,"A",.49)
    hit(24,"O",.80)
    horns(16,"Am",.9)
    horns(22,"Am",.77,1.47)
    note("brass","tbs",24,60,7.98,.126,.02,release=.04,
         bend=[(0,-1),(.14,0),(.34,.09),(.81,-7.25),(1,-14)])
    note("brass","tbs",24.02,54,7.93,.082,-.21,release=.04,
         bend=[(0,-1),(.14,0),(.34,.09),(.81,-7.25),(1,-14)])
    for i,c,v in [(45,"s",.51),(46,"S",.77),(47,"L",.77)]: hit(i,c,v)

def body():
    changes = {3:"G",4:"C",5:"G",6:"D",7:"G",8:"E",9:"A",10:"Am",11:"D",12:"G",13:"C",17:"G",18:"C"}
    # Fingerstyle bass tab. Period = damp, dash = tie. Octave pops are accented.
    line = {
        3: "31 - . 31 . . 43 . 38 - . 40 . . 41 .",
        4: "36 - . 36 . . 48 . . 43 46 . . 43 38 .",
        5: "31 - . 31 . . 43 . 38 - . 40 . 41 42 .",
        6: "38 - . 38 . . . 33 36 . 38 - . 36 33 32",
        7: "31 - . 31 . . 43 . 35 - . 42 . 45 44 42",
        8: "28 - . 40 . . 35 . . 38 40 . . 35 31 32",
        9: "33 - . 33 . . 45 . 40 - . 43 . . 40 .",
        10:"33 - . 45 43 . 45 . 40 - . 36 33 . 35 36",
        11:"38 - . 38 . . 50 . 48 . 45 . 42 . 38 .",
        12:"31 - . 31 43 . 38 . 31 - . 31 43 . 38 35",
        13:"36 - . 36 . . 48 . 43 . 46 . 48 . 36 37",
        17:"31 - . 31 . . 43 . 38 - . 40 . . 41 .",
        18:"36 - . 36 . . 48 . 38 - . 45 . . 38 ."
    }
    for b,chord in changes.items():
        t=b*16
        groove(b)
        tab=line[b].split()
        assert len(tab)==16
        for i,tok in enumerate(tab):
            if tok in (".","-"): continue
            d = 1.86 if i<15 and tab[i+1]=="-" else .91
            if i==0: d+=.58
            vol=1.07 if i==0 else .95 if i in (3,6,8,10,11,14) else .77
            bass(t+i,int(tok),d,vol)
        def current(i):
            if b==7 and i>=8: return "B"
            if b==18 and i>=8: return "D"
            return chord
        pads = [(0,3.65,.95),(6,1.62,.72),(9,1.47,.58),(14,1.51,.78)]
        if b in (4,6,9,11,13): pads=[(0,2,.91),(3,1.53,.72),(6,3.17,.87),(12,1.81,.78)]
        if b in (7,18): pads=[(0,2,1),(3,1.54,.95),(6,1.6,.9),(8,2.5,1),(11,1.55,.91)]
        if b in (8,10): pads=[(0,4.9,.92),(7,1.85,.75),(10,2.51,.92),(14,1.43,.73)]
        for i,d,v in pads:
            comp(t+i,current(i),d,v,.42 if b in [8,9] else .8)
        for i in (2,5,7,10,13,14):
            if b in (7,11,13,18) and i>11: continue
            if b in (8,9) and i in (5,7): continue
            ghost = i in (5,13)
            chop(t+i,current(i),.45 if ghost else .88,.61 if ghost else .93,ghost)
    theme(3,"blue")
    theme(5,"five")
    theme(12,"up")
    theme(17,"stop")
    for i,c in [(0,"G"),(3,"G"),(6,"G"),(8,"B"),(11,"B")]:
        horns(112+i,c,1.14,1.87 if i!=11 else 2.46)
    for i,c in [(0,"C"),(3,"C"),(6,"C"),(8,"D"),(11,"D")]:
        horns(288+i,c,1.06,1.83)
    for i,n,d in [(0,76,2.2),(3,74,1.7),(6,72,1.66),(8,69,2.1),(11,66,1.89)]:
        melody(288+i,n,d,.79)

def solo():
    # A bent guitar line with a flute doubling on its peaks. The band answers.
    for b,phrase in {
        8:[(0,64,1.77),(3,67,1.75),(5,69,1.14),(6,71,3.38),(10,67,2.00),
           (13,64,.91),(14,62,1.89)],
        9:[(0,61,3.9),(5,64,.86),(6,66,1.71),(8,69,1.68),(10,71,2.90)],
        10:[(0,72,2.46),(3,71,1.95),(6,69,1.71),(8,67,1.65),
            (10,64,1.67),(13,62,1.06),(14,60,1.91)],
        11:[(0,62,3.31),(4,66,1.5),(6,69,1.47),(8,72,2.35),(11,74,3.64)]
    }.items():
        for i,n,d in phrase:
            loud = d>=2.36
            bend = [(0,-1.86),(.24,.17),(.47,-.04),(.8,.11),(1,-.18)] if loud else None
            note("solo","gtr",16*b+i,n,d,.124 if loud else .105,.04,bend=bend,release=.043)
            note("spark","fl",16*b+i,n+12,d,.059 if loud else .039,.13,bend=bend,
                 delay=-.013,release=.06)
        for i in ([3,6] if b==8 else [11,14] if b==9 else [2,6] if b==10 else [0,4,8,11]):
            horns(16*b+i,["E","A","Am","D"][b-8],.75 if b<11 else .88,1.92)

def break_and_button():
    # Three syncopated unison shots. A short snare roll leads into the putt.
    for i,n in [(0,69),(3,72),(6,74)]:
        tick=224+i
        hit(tick,"K",1.05)
        hit(tick,"S",.91)
        hit(tick,"A",.88)
        hit(tick,"O",.93)
        bass(tick,38 if i!=3 else 45,1.8)
        comp(tick,"D7",1.65)
        horns(tick,"D7",.94,1.78)
        melody(tick,n,1.85,.96)
    for i,c,v in [(8,"T",.9),(9,"M",.89),(10,"L",1),(11,"s",.74),(12,"S",1),
                  (13,"s",.85),(13.5,"s",.92),(14,"S",.9),(14.5,"s",.96),(15,"S",1.02)]:
        hit(224+i,c,v)
    # Putt. Ticking sticks and a soft suspended dominant ninth.
    for i,v in [(0,.63),(4,.62),(8,.62),(12,.60),(16,.57),(19,.45),(22,.42),(24,.32)]:
        hit(240+i,"R",v)
    for j,n in enumerate([50,57,60,64,67]):
        note("hold","ep",240+j*.63,n,16.9-j*.63,.020,.11,release=.39)
    for i,n in [(0,74),(8,81),(16,84)]:
        note("hold","piano",240+i,n,8.4,.023,.18,release=.33)
    for j,n in enumerate([54,60,64,69]):
        note("hold","ep",256+j*.51,n,9-j*.51,.017,.04,release=.4)
    # Final unison hit and chime.
    t=304
    for c in "KCS": hit(t,c,1.06)
    hit(t,"A",1.04)
    bass(t,31,7.8,1.08)
    comp(t,"G",12.37,1.19,.94)
    chop(t,"G",1.05,6.4)
    horns(t,"G",.94,4.38)
    melody(t,79,4.39,1.04,67,True)
    for j,n in enumerate([79,83,86,88,91]):
        note("spark","piano",t+j*.40,n,11.75,.042,.25,release=.56)

def details():
    # Bass scoops and ghosted guitar answers back up the last two returns.
    for b in (12,17):
        for i,n,d in [(0,71,2.44),(3,74,1.55),(5,76,1.01),(6,74,3.45),(10,71,1.47),(12,69,1.5),(14,67,1.64)]:
            note("solo","gtr",b*16+i,n-12,d,.061,-.02,delay=.010,release=.05)
    # Rising flute above the piano before the last big drum break.
    for i,n,d in [(0,79,3.36),(3,82,2),(6,86,3),(9,84,1),(10,86,1.68),(12,88,2.33)]:
        note("spark","fl",13*16+i,n,d,.045,.19,release=.06)
    # Play the bass into the gaps on the alternate four.
    for i,n in [(52.6,43),(69.6,43),(84.6,43),(132.6,40),(148.6,45),(196.6,43),(276.6,43)]:
        bass(i,n,.68,.46,[(0,-.1),(.3,-.05),(1,-4)])
    for t in (48,80,128,144,192,272):
        chop(t+11.92,"G" if t not in (128,144) else "E" if t==128 else "A",.41,.49,True)
    # Short reversed crash underneath the snare pickups.
    for i,d,level in [(45,3,.029),(94,2,.021),(125,3,.024),(188,4,.030)]:
        a = drums("Crash")[2][:round(44100*.125*d)].astype(float)/32768
        play("air",i,a[::-1],-1.1,.125*d,level,-.03,attack=.115*d,release=.014)
    # Extra high and low tom punches on the big downbeats.
    for tick in [48,192,272,304]:
        hit(tick, "L", .61)
        hit(tick+.03, "T", .38)

def arrange():
    opening()
    body()
    solo()
    break_and_button()
    details()

# Mixing desk. EQ moves are specified as (Hz, dB), interpolated in octaves.
def eq(x, curve):
    n = len(x)+4800
    f = np.fft.rfftfreq(n,1/SR)
    freq, gains=zip(*curve)
    amp = db(np.interp(np.log2(np.maximum(1,f)),np.log2(freq),gains))
    y=np.empty_like(x)
    for c in range(2):
        y[:,c]=np.fft.irfft(np.fft.rfft(x[:,c],n)*amp,n)[:len(x)]
    return y

def room(x):
    # Early reflections and a damped stereo tail with about 1.1 s RT60.
    z = blank()
    t = np.arange(SR*2)/SR
    n=N+len(t)
    for c in range(2):
        ir = rng.normal(0,1,len(t))*np.exp(-6.1*t)*np.clip((t-.021)*40,0,1)
        ir /= np.linalg.norm(ir)
        for i,g in enumerate([.52,-.45,.42,.31,-.27]):
            ir[round((.016+.007*i+rng.uniform(-.002,.002))*SR)] += g
        signal = x[:,c]*.63+x[:,1-c]*.37
        z[:,c] = np.fft.irfft(np.fft.rfft(signal,n)*np.fft.rfft(ir,n),n)[:N]
    return eq(z,[(60,-30),(180,-3),(500,0),(1500,-1),(4400,-6),(9000,-18),(15000,-32)])

def mixdown():
    # Fader, saturation scale, room send and EQ for each instrument group.
    console = {
        "kick":(-.18,1.1,0, [(19,-36),(30,-7),(51,0),(95,1),(250,-2),(3000,4)]),
        "kit":(.62,.69,.17, [(45,-20),(90,-2),(180,0),(400,-2),(3000,1),(10000,.5)]),
        "air":(-.81,.48,.08, [(120,-30),(500,-5),(1800,0),(6600,0),(15000,-1)]),
        "bass":(3.3,.63,.025, [(23,-36),(45,.6),(75,1.8),(130,.8),(270,-2.1),(810,3.75),(3900,4)]),
        "keys":(-.65,.45,.19, [(65,-28),(140,-4),(300,-1),(750,0),(2800,3),(7000,3)]),
        "rhythm":(2.52,.26,.15, [(110,-26),(220,-4),(460,-.5),(1400,1),(3000,2),(9000,-3)]),
        "brass":(-2.78,.51,.215, [(120,-25),(225,-2.3),(440,-.5),(820,0),(1800,-.8),(3200,-1.5),(6000,1)]),
        "section":(-2.1,.55,.235, [(85,-28),(160,-4),(400,0),(1200,-.9),(3000,-1.4),(6500,1)]),
        "solo":(-1.45,.36,.19, [(95,-26),(190,-4),(500,0),(2000,-1.2),(4200,-1),(8050,-3)]),
        "spark":(-3.3,.40,.28, [(100,-25),(350,-1),(750,0),(1500,-.6),(3800,0)]),
        "hold":(.45,.45,.35, [(70,-25),(180,0),(800,-2),(1800,-4)])
    }
    dry = blank()
    send = blank()
    for name,(gain,head,amount,curve) in console.items():
        x = eq(bus.pop(name),curve)
        x = np.tanh(x/head)*head*db(gain)
        if name in ["rhythm","solo","spark","brass"]:
            # Slap echo with a stereo eighth-and-a-half throw on the solo.
            d=18000 if name=="solo" else 4536
            x[d:] += x[:-d,::-1]*(.14 if name=="solo" else .098)
        send += x*amount
        dry += x
    y = dry+room(send)
    # One absolute break for the splash. The putt and logo have their own tails.
    ticks=[0,.005,1.334,1.42,1.71,1.89,3.96,4,5.61,5.64,14,15.9,16.1,23.95,24.1,
           29.98,30.08,33,33.38,33.90,33.95,37.84,37.97,39.23,39.95,40]
    gain=[.72,.90,.93,.47,.47,.9,.95,0,0,1,1,.97,.97,1.015,1.09,
          1,.98,.81,0,0,1.09,1.09,.97,1.04,0,0]
    y *= np.interp(np.arange(N)/SR,ticks,gain)[:,None]
    y[:100] *= np.linspace(0,1,100)[:,None]
    return y

def measure(x):
    result = subprocess.run(["ffmpeg","-hide_banner","-f","f32le","-ar",str(SR),"-ac","2","-i","-",
        "-filter_complex","ebur128=peak=true","-f","null","-"],input=x.astype("<f4").tobytes(),
        stderr=subprocess.PIPE,check=True)
    summary=result.stderr.decode().rsplit("Summary:",1)[1]
    return tuple(float(re.search(k+r":\s+([-\d.]+)",summary).group(1)) for k in ["I","Peak"])

def master(y):
    # 5 ms stereo-linked gain control. Preserve the snare attack and crest.
    block=240
    ms=np.mean(y.reshape(-1,block,2)**2,axis=(1,2))
    env=np.sqrt(np.convolve(ms,np.hanning(15)/7,mode="same"))
    control=1
    gr=[]
    for v in env:
        new=max(1,v/.238)**-.38
        control+=(new-control)*(.35 if new<control else .043)
        gr.append(control)
    y *= np.interp(np.arange(N)/block,np.arange(len(gr)),gr)[:,None]
    lufs,_=measure(y)
    gain=db(-16-lufs)
    for _ in range(3):
        z=.84*np.tanh(y*gain/.84)
        lufs,tp=measure(z)
        if abs(lufs+16)<.09 and tp<=-2: break
        gain*=db(min(-16-lufs,-2.15-tp))
    print("Master",lufs,"LUFS,",tp,"dBTP")
    assert -17<lufs<-15 and tp<=-2
    return z

def render():
    parts.clear()
    arrange()
    audio = master(mixdown())
    assert audio.shape == (1920000,2) and np.all(np.isfinite(audio))
    # Triangular dither on the 24-bit stereo delivery.
    dither=rng.random(audio.shape)-rng.random(audio.shape)
    pcm=np.rint(audio*8388607+dither).astype("<i4")
    with wave.open(str(target),"wb") as out:
        out.setparams((2,3,SR,N,"NONE",""))
        out.writeframes(pcm.view("u1").reshape(-1,4)[:,:3].tobytes())
    write_midi(Path(__file__).with_suffix(".mid"))
    print(target)

if __name__=="__main__":
    render()
