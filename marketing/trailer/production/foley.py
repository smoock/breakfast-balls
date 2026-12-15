"""Original, deterministic, stereo sound design for the Breakfast Balls trailer.

Requires Python 3 and NumPy. Run with an optional output directory and optional
space-separated cue names. All sound is synthesized here; no input recordings.
Cues are timed to the first contact unless otherwise indicated in cues.json.
"""
from __future__ import annotations

import argparse
import json
import wave
from pathlib import Path
import numpy as np

RATE = 48_000
TAU = np.pi * 2
PEAK_DB = -0.5
DEFAULT_OUT = Path("/private/tmp/bbfoley")


def frames(s):
    return round(RATE * s)


def time(s):
    return np.arange(frames(s)) / RATE


def stereo(s):
    return np.zeros((frames(s), 2))


def band(rng, t, lo, hi, order=3):
    """Unit RMS smooth band noise. Each call produces independent phase."""
    n = len(t)
    size = 1 << max(10, (n - 1).bit_length())
    f = np.fft.rfftfreq(size, 1 / RATE)
    v = np.fft.rfft(rng.normal(size=size))
    v *= ((1 + (lo / np.maximum(1, f))**(2*order)) *
          (1 + (f / hi)**(2*order))) ** -0.5
    v[0] = 0
    a = np.fft.irfft(v, size)[:n]
    return a / np.sqrt(np.mean(a*a) + 1e-12)


def interpolate(t, keys):
    x, y = zip(*keys)
    return np.interp(t, x, y)


def sine(t, hz, phase=0):
    if np.isscalar(hz):
        return np.sin(phase + TAU * hz * t)
    return np.sin(phase + TAU / RATE * np.cumsum(hz))


def env(t, attack, decay):
    return -np.expm1(-t/attack) * np.exp(-t/decay)


def add(dst, at, x, pan=0., gain=1.):
    """Mono equal-power source placement, or add an existing stereo field."""
    if x.ndim == 1:
        p = (np.clip(pan, -1, 1) + 1) * TAU/8
        x = np.stack([x * np.cos(p), x * np.sin(p)], axis=-1)
    i = frames(at)
    lo, hi = max(0, i), min(len(dst), i + len(x))
    if hi > lo:
        dst[lo:hi] += x[lo-i:hi-i] * gain


def reflect(dst, rng, amount, lead=.038, decay=.135):
    """Scattered tree reflections plus a diffuse, darkening stereo field."""
    source = dst.mean(axis=1)
    t = time(lead + decay * 7)
    tail = t - lead
    response = np.zeros((len(t), 2))
    for c in range(2):
        ir = (band(rng, t, 140, 3250, 2) * np.exp(-tail/decay) +
              .58 * band(rng, t, 3100, 8200, 2) * np.exp(-tail/(.63*decay)))
        ir *= np.clip(tail / (.3*decay), 0, 1)
        ir *= .62 / np.linalg.norm(ir)
        for delay, amp in zip((.0, .013, .031, .063, .108, .169),
                              (.31, .23, .42, .27, .18, .086)):
            n = frames(lead + (delay + rng.uniform(0, .006)) * decay/.135)
            ir[n:n+5] += amp * rng.choice((-1, 1)) * np.array([.1,.21,.41,.21,.07])
        response[:,c] = ir
    size = 1 << (len(source) + len(t) - 1).bit_length()
    dry = np.fft.rfft(source, size)
    for c in range(2):
        echo = np.fft.irfft(dry * np.fft.rfft(response[:,c], size), size)
        dst[:,c] += amount * echo[:len(dst)]
    return dst


def modes(t, partials, scale=1.0, pitch=1.0, attack=.00012):
    # At onset a compressed material is slightly sharp before relaxing.
    out = np.zeros_like(t)
    for j, (hz, decay, amplitude) in enumerate(partials):
        phase = (j * 1.73) % TAU
        out += amplitude * env(t, attack, decay * scale) * sine(
            t + .000014 * (1 - np.exp(-t/.0017)), hz * pitch, phase)
    return out


def swing(out, rng, impact, power):
    t = time(impact + .32)
    d = t - impact
    dt = d + .014
    pan = .78 * np.tanh(dt/.064)
    # Two moving air fronts, displaced in pitch, azimuth and time.
    for j, lag in enumerate((0., .019)):
        x = dt - lag
        width = np.where(x < 0, .070, .046)
        shape = (1+(x / width)**2)**-1.28
        shift = .96 - .37*np.tanh(x/.045)
        raw = (band(rng, t, 155, 470) * .61 + band(rng, t, 540, 1200) * .59
               + band(rng, t, 1190, 5200) * .36 + band(rng, t, 5200, 11800) * .13)
        swept = np.interp(np.cumsum(shift)/RATE*.83, t, raw)
        air = swept * shape * np.clip(t/.07, 0, 1) * np.clip((.30-d)/.080, 0, 1)
        add(out, 0, air, pan * (1-j*.44) + .08*j, power*(1-.37*j))


def strike(driver=False):
    rng = np.random.default_rng(163 if driver else 124)
    a = .35 if driver else .30
    out = stereo(a + 1.18)
    swing(out, rng, a, .148 if driver else .112)
    t = time(.85)
    # Cover compression, face slap and hollow shell response.
    snap = (.85*band(rng,t,3400,15300,4) + .62*band(rng,t,850,5600))
    snap *= env(t, .00006,.0025)
    body = .76 * band(rng,t,300,2050) * env(t,.00012,.0082)
    shell = band(rng,t,2000,8500) * .29 * env(t,.00026,.017)
    metal = ([(1180,.006,.61), (2170,.013,.35), (2857,.022,.24),
              (3798,.036,.18), (4201,.078,.084), (5174,.019,.15), (6655,.014,.11)]
             if driver else
             [(965,.004,.82), (1710,.009,.43), (2670,.012,.20),
              (3310,.024,.19), (4620,.045,.11), (6944,.017,.128)])
    raw = snap + body + shell + modes(t, metal)
    raw += (.76 if driver else .52)*sine(t, 104 + 280*np.exp(-t/.007))*env(t,.0004,.020)
    raw += (.34 if driver else .16)*sine(t, 58 + 45*np.exp(-t/.029))*env(t,.002,.052)
    add(out,a,raw)
    # A low club wake and the grass or tee disturbed just after contact.
    add(out, a+.002, band(rng,t,127,532) * env(t,.002,.030), .1,.27)
    add(out, a+.005, band(rng,t,2600,10600) * env(t,.004,.024), .23,.12)
    for j in range(22 if driver else 45):
        dt = rng.exponential(.031) + .0035
        z = time(.032)
        grit = band(rng,z,rng.uniform(500,3800),rng.uniform(4600,12500))
        grit *= env(z, .0001, rng.uniform(.00035,.003))
        add(out, a+dt, grit, rng.uniform(-.45,.66), rng.uniform(.016,.105)*np.exp(-dt/.056))
    # Parallel saturation keeps the very fast click and the body in balance.
    out = .76*np.tanh(1.75*out) + .24*out
    return reflect(out, rng, .20 if driver else .16, .05, .17)


def iron():
    return strike(False)


def driver():
    return strike(True)


def flyby():
    rng = np.random.default_rng(924)
    t = time(1.20)
    out = stereo(1.20)
    d = t - .430
    v = d/np.hypot(d,.042)
    taper = np.minimum(1, np.minimum(t/.145,(1.2-t)/.24))
    for i in range(3):
        a = (1 + (d/(.045+.022*i))**2)**(-.82)
        shift = .86 - .34*v + .037*np.sin(t*62)
        n = band(rng,t,350+i*530,1420+i*2700)
        n = np.interp(np.cumsum(shift)/RATE, t, n)
        add(out, 0, n * a * taper, .91*v - .12*i, .4/(1+.47*i))
    core = (.32*band(rng,t,74,268) +
            .18*sine(t, 430 - 212*v + 7*np.sin(t*54)) +
            .065*sine(t, 1310 - 464*v + 38*np.sin(t*53)) +
            .20*sine(t, 148 - 64*v))
    add(out, 0, core * taper / (1 + (d/.083)**2), .59*v)
    return reflect(out, rng, .12, .028,.090)


def bubble(rng, f, rise, decay):
    """Contracting air cavity, with a fast pitch glide and finer overtones."""
    t = time(max(.009, decay*6))
    hz = f * (1 + rise * (1 - np.exp(-t/(decay * 1.25))))
    a = sine(t,hz) + .19*sine(t,hz*1.91,.49) + .08*sine(t,hz*3.38,1.1)
    a += rng.normal(0,.09,len(t))
    return a * env(t,min(.0012, .49/f),decay)


def splash():
    rng = np.random.default_rng(1906)
    out = stereo(1.62)
    t = time(.98)
    # The entry, the collapsing cavity, then the rebound jet.
    impulse = (band(rng,t,360,2100) * env(t,.0008,.013)*.26
               + band(rng,t,1500,9600)*env(t,.0012,.021)*.20
               + sine(t,83+153*np.exp(-t/.013))*env(t,.0008,.050)*.43)
    add(out,0,impulse)
    for at, f, rise, decay, gain in [
        (.003, 245, .68, .017,.63), (.013, 382, .55,.010,.33),
        (.028, 154, .74, .031,.64), (.052, 259,.52,.018,.36),
        (.082, 366, .57,.015,.23), (.127, 213,.86,.022,.21),
        (.201, 498,.47,.014,.13), (.284, 425,.65,.015,.085),
        (.431, 613,.74,.017,.082), (.577, 772,.59,.012,.064)
    ]:
        add(out,at,bubble(rng,f,rise,decay),rng.uniform(-.19,.19),gain)
    # The crown is noisy, but thins quickly to individual drops.
    for side in (-.72,.72,0):
        spray = ((band(rng,t,320,1870) * .102 + band(rng,t,1700,4400)*.088 +
                  band(rng,t,4200,11600) * .090) * env(t,.021,.101))
        spray += (.099*band(rng,t,1000,10100) + .055*band(rng,t,170,1300)) * env(t,.12,.19)
        add(out,.002,spray,side)
    # Air trapped between the returning drops and the pond surface.
    for i in range(806):
        at = rng.gamma(1.7,.086) + .003
        if i < 54:
            at += rng.uniform(.15,.60)
        f = np.exp(rng.uniform(np.log(325),np.log(6500)))
        decay = (.0041 * (1500/f)**.5) * rng.uniform(.55,1.65)
        gain = (.017+.143*rng.random()**4) * (1 - .74*min(1,at)) * min(1,(2700/f)**.38)
        z = bubble(rng,f,rng.uniform(.12,.64),decay)
        z += rng.normal(size=len(z)) * env(np.arange(len(z))/RATE,.00012,.00076) * .68
        add(out,at,z,rng.uniform(-1,1)*min(.93,.29+1.26*at),gain)
    return reflect(np.tanh(out*1.24),rng,.132,.044,.13)


def bounce():
    rng = np.random.default_rng(118)
    t = time(.50)
    out = stereo(.50)
    dry = (band(rng,t,290,1780)*env(t,.0002,.007)*.49
           + band(rng,t,1500,6350)*env(t,.00012,.0048)*.24
           + band(rng,t,88,460)*env(t,.0011,.025)*.35
           + sine(t,122+173*np.exp(-t/.008))*env(t,.00075,.023)*.75)
    add(out,0,dry)
    add(out,.003,band(rng,t,1240,8750)*env(t,.003,.015),.22,.083)
    return reflect(out,rng,.095,.022,.071)


def putter():
    rng = np.random.default_rng(691)
    t = time(.51)
    out = stereo(.58)
    dry = (band(rng,t,1250,12600) * env(t,.00009,.0017)*.61 +
           band(rng,t,330,1780)*env(t,.00014,.0045)*.62 +
           modes(t,[(391,.006,.39),(820,.008,.49),(1605,.012,.37),
                    (2794,.008,.20),(3680,.031,.10),(5370,.017,.080)]))
    add(out,0,dry)
    add(out,.002,band(rng,t,800,2600)*env(t,.0004,.010),.08,.104)
    return reflect(np.tanh(1.3*out),rng,.098,.022,.108)


def roll():
    rng = np.random.default_rng(518)
    t = time(3)
    out = stereo(3)
    cycles = TAU*(10.15*t - 1.23*t*t)
    speed = 1.04 - .19*t
    env_roll = speed * np.clip(t/.038,0,1) * np.clip((3-t)/.12,0,1)
    env_roll *= (.93 + .055*np.sin(cycles) + .078*np.sin(cycles*2+.8)
                 + .071*band(rng,t,5,25))
    for pan in (-.38,.49):
        friction = (.075*band(rng,t,94,336) + .025*band(rng,t,370,1570)
                    + .008*band(rng,t,1440,4480) + .005*band(rng,t,4970,8700))
        add(out,0,friction*env_roll,pan)
    # Fine-grained contact impulses at irregular distances, thinning with speed.
    z = time(.013)
    for _ in range(1110):
        at = rng.uniform(0,2.99)
        pos = frames(at)
        if rng.random() > speed[pos]:
            continue
        f = rng.uniform(290,1580)
        grit = (sine(z,f) + rng.normal(size=len(z))*.36)*env(z,.00015,.0014)
        add(out,at,grit,rng.uniform(-.4,.4),rng.uniform(.012,.192)*env_roll[pos])
    for _ in range(105):
        at = rng.uniform(0,2.92)
        f = rng.uniform(145,440)
        z = time(.048)
        bump = (sine(z,f) + band(rng,z,160,550)*.47)*env(z,.0009,.009)
        add(out,at,bump,rng.uniform(-.2,.2),rng.uniform(.025,.22)*env_roll[frames(at)])
    return out


def cup():
    """Rim tick, bottom impact, off-centre ricochets and settling rattle."""
    rng = np.random.default_rng(178)
    out = stereo(1.12)
    t = time(.39)
    # The same cup modes are excited by each hit. The floor and side wall
    # emphasize different modes. A quieter, much longer metal pin resonance
    # gives the first contact its distinctive bright edge.
    wall = [(497,.015,.32),(1060,.017,.49),(1730,.012,.24),(2950,.009,.17),(5110,.005,.13)]
    floor = [(378,.020,.61),(714,.015,.57),(1240,.010,.42),(2190,.008,.23),(4420,.004,.16)]
    rim = [(860,.012,.46),(1940,.014,.32),(3120,.022,.16),(4110,.017,.13)]
    pin = [(1430,.049,.18),(2240,.086,.094),(4970,.037,.061)]
    add(out,0,modes(t,pin),.047)
    for at, gain, partials, pan in [
        (0.,.62,rim,.07), (.048,.42,wall,-.14),
        (.107,1.,floor,.03), (.134,.74,wall,.15), (.188,.59,wall,-.15),
        (.224,.57,floor,-.02), (.267,.42,wall,.08), (.301,.33,floor,.04),
        (.323,.23,wall,-.11), (.354,.18,floor,.01), (.382,.13,floor,.02),
        (.403,.08,floor,.03), (.421,.052,wall,.024), (.435,.028,floor,.018)
    ]:
        h = modes(t,partials, rng.uniform(.70,1.04),rng.uniform(.82,.89))
        h += (band(rng,t,1200,9200)*env(t,.00005,.0023)*.62 +
              band(rng,t,255,1940)*env(t,.00015,.007)*.45)
        h += .28*band(rng,t,520,3710)*env(t,.0007,.010)
        add(out,at,h,pan,gain)
        add(out,at+.0049,h,-pan,-gain*.19)
    return reflect(np.tanh(out*1.52),rng,.116,.021,.116)


def rewind():
    """A motor up to speed, reversed fragments and a mechanical stop."""
    rng = np.random.default_rng(922)
    out = stereo(1.15)
    t = time(1.15)
    velocity = interpolate(t, [(0,.20),(.052,.42),(.128,.79),(.278,1.02),
        (.47,1.09),(.75,1.16),(.91,1.19),(.977,.92),(1.052,.29),(1.096,.086),(1.15,0)])
    velocity *= 1 + .010*np.sin(t*TAU*25) + .017*np.sin(t*TAU*9)
    rolloff = np.clip(t/.046,0,1)*np.clip((1.102-t)/.068,0,1)
    phase = np.cumsum(velocity) * TAU / RATE
    whirr = (.12*np.sin(phase*207)+.15*np.sin(phase*671)+.10*np.sin(phase*1334)
             + .03*np.sin(phase*2297))
    whirr *= .73+.27*np.sin(phase*16)
    motor = band(rng,t,530,3990) * (.080+.036*np.sin(phase*48))
    add(out,0,(whirr+motor)*rolloff)
    # Reversing the game's own synthesized effects binds this cue to the gag.
    contact = np.concatenate([iron()[:frames(.56)],driver()[:frames(.62)],
                              flyby()[frames(.18):frames(.74)],splash()[:frames(.7)]])
    for c in range(2):
        src = contact[::-1,c]
        playhead = (np.cumsum(velocity) * 4.4) % len(src)
        out[:,c] += np.interp(playhead, np.arange(len(src)),src)*rolloff*.58
    # A little flutter as the capstan picks up.
    for i in range(17):
        at = .059 + .057*i + rng.uniform(-.018,.018)
        z = time(rng.uniform(.048,.126))
        f = rng.uniform(620,1260)
        hz = f * (1+.85*np.exp(-z/.036)) * velocity[frames(at)]
        chirp = sine(z,hz) + .5*sine(z,hz*2.02,.22)
        chirp += band(rng,z,1120,6870)*.61
        add(out,at,chirp*np.sin(z/z[-1]*np.pi)**2,rng.uniform(-.54,.54),rng.uniform(.064,.155))
    for at, gain in [(0,.58),(.016,.36),(1.051,.72),(1.072,.43)]:
        z = time(.084)
        clack = (band(rng,z,760,8490)*env(z,.00009,.0027) +
                 modes(z,[(328,.007,.65),(990,.006,.45),(2150,.005,.26)]))
        add(out,at,clack,rng.uniform(-.21,.21),gain)
    return np.tanh(out*1.54)


def bird_note(out, rng, at, length, pitches, gain, pan, vibrato=0.):
    """Linked, curved whistle syllables, little breath and pitch instability."""
    t = time(length)
    p = np.linspace(0,1,len(t))
    hz = np.interp(p,np.linspace(0,1,len(pitches)),pitches)
    hz *= 1 + .003*band(rng,t,10,75) + vibrato*np.sin(TAU*37*t)
    amp = np.sin(np.pi*p)**.72 * (.74+.26*np.sin(TAU*t*rng.uniform(4,7)))
    voice = sine(t,hz) + .093*sine(t,2.012*hz,.63) + .025*sine(t,2.96*hz)
    voice += band(rng,t,1450,6030)*.052
    add(out,at,voice*amp,pan,gain)


def birds():
    rng = np.random.default_rng(819)
    out = stereo(40)
    # Stereo wind and leaves in independently enveloped overlapping windows.
    for at in range(-3,40,3):
        t = time(6)
        for side in (-.82,.82):
            breeze = (.032*band(rng,t,72,510,2) + .020*band(rng,t,480,1620,2)
                      +.012*band(rng,t,1510,6380,2) + .007*band(rng,t,5300,9850,2))
            add(out,at,breeze*np.sin(t*(np.pi/6))*(1+.22*band(rng,t,.4,4)),side)
    # Pairs of near and distant songbirds recur in pockets of space.
    for start, pan, level in [(0.08,-.52,.67),(4.26,.31,.34),(10.29,-.55,.44),
             (16.12,.46,.55),(23.83,-.5,.61),(30.16,.34,.56),(36.11,-.64,.37)]:
        shift = rng.uniform(.89,1.11)
        phrases = [
              (0,.141,[2320,2780,3200,3560,3490,2760,2100],.74),
              (.18,.081,[1930,2910,2790,2350],.44),
              (.38,.163,[3130,2510,2010,1900,2240,3100,3630],.88),
              (.62,.109,[3380,2780,2300,2470,3070],.51)]
        if start > 1 and pan > 0:
            phrases = [
              (0,.109,[1680,2030,2690,3090,2960],.75),
              (.238,.091,[2590,2910,3280,2930,1910],.55),
              (.349,.110,[2110,2510,2730,2540,1920],.48)]
        if start > 1 and rng.random() < .61:
            phrases.pop()
        for off, length, contour, strength in phrases:
            bird_note(out,rng,start+off/shift,length*shift,np.array(contour)*shift,
                      level*strength,pan,.006)
    for start in [2.11,7.6,12.51,14.85,18.28,22.06,26.2,28.57,31.5,34.32,37.6,38.93]:
        pan = rng.choice([-1.,1.])*rng.uniform(.26,.85)
        pitch = rng.uniform(3400,4910)
        for i in range(rng.integers(2,7)):
            hz = pitch*(1-i*.019)
            bird_note(out,rng,start+.101*i,.066,[hz*.94,hz*1.05,hz*.82],
                      .156*rng.uniform(.68,1.2),pan,.023)
    # Gentle diffuse paths, with little discernible room tone.
    for i in range(2):
        off = frames(.06+.027*i)
        out[off:,i] += .146*out[:-off,1-i]
    return out


def applause():
    """A small gallery on the far side of the green."""
    rng = np.random.default_rng(911)
    out = stereo(4.0)
    z = time(.13)
    for i in range(46):
        pan = rng.uniform(-.96,.96)
        delay = .008 if i == 0 else rng.gamma(1.9,.15)
        distance = rng.uniform(1.,3.4)
        period = rng.uniform(.226,.355)
        scale = rng.uniform(.74,1.47)
        end = min(3.54,rng.uniform(1.9,4.))
        while delay < end:
            strength = rng.uniform(.68,1.28) / distance
            pitch = scale * rng.uniform(.9,1.1)
            clap = ((band(rng,z,890,12700/distance**.48) * env(z,.00008,.004) +
                     .84*band(rng,z,375*pitch,1630*pitch) * env(z,.00035,.007))
                    + modes(z,[(530,.007,.41),(870,.009,.58),(1750,.006,.41)],pitch=pitch))
            copy = frames(rng.uniform(.00081,.0054))
            clap[copy:] += .7 * clap[:-copy]
            add(out,delay,clap,pan,strength)
            delay += period * rng.uniform(.88,1.12)
    out *= np.clip((3.62-time(4))/.94,0,1)[:,None]
    return reflect(np.tanh(out*.45),rng,.65,.021,.205)


CUES = {
    "iron": (iron,.300,"Club contact"),
    "driver": (driver,.350,"Club contact"),
    "flyby": (flyby,.430,"Closest pass from left to right. Swap channels for reverse."),
    "splash": (splash,0.,"Water entry"),
    "rewind": (rewind,0.,"Rewind start, motor stops after 1.15 s"),
    "bounce": (bounce,0.,"Ground contact"),
    "putter": (putter,0.,"Putter contact"),
    "roll": (roll,0.,"Start rolling, trim and fade at cup"),
    "cup": (cup,0.,"Rim contact, bottom hit follows after 107 ms"),
    "birds": (birds,0.,"Continuous outdoor bed"),
    "applause": (applause,0.,"First clap. Allow reaction time after cup"),
}


def render(folder=DEFAULT_OUT, names=()):
    folder = Path(folder)
    folder.mkdir(exist_ok=True,parents=True)
    info = {}
    for name in names or CUES:
        fn, before, event = CUES[name]
        x = fn()
        x -= x.mean(axis=0)
        n = frames(.028)
        if name in ("birds", "roll"):
            x[:n] *= np.linspace(0,1,n)[:,None]
        x[-n:] *= np.linspace(1,0,n)[:,None]
        x *= 10**(PEAK_DB/20)/np.max(np.abs(x))
        pcm = np.rint(x*32767).astype("<i2")
        assert np.all(np.isfinite(x)) and pcm.shape[1] == 2
        with wave.open(str(folder/f"{name}.wav"),"wb") as f:
            f.setparams((2,2,RATE,len(x),"NONE",""))
            f.writeframes(pcm.tobytes())
        info[name] = dict(preroll=before,event=event,seconds=len(x)/RATE,
                          peak_db=PEAK_DB,rms_db=round(10*np.log10(np.mean(x**2)),2))
        print(name,info[name])
    if not names:
        (folder/"cues.json").write_text(json.dumps(info,indent=2)+"\n")
    return info


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output_dir",nargs="?",type=Path,default=DEFAULT_OUT)
    parser.add_argument("names",nargs="*",metavar="NAME",help=", ".join(CUES))
    args = parser.parse_args()
    render(args.output_dir,args.names)
