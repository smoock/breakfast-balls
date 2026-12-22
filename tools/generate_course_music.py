"""Render the original hole scores to loopable stereo Vorbis.

Run with Python 3, NumPy, SciPy and FFmpeg (libvorbis). No sampled recordings,
plugins or network access are used. The game only needs the resulting Oggs.
"""
import argparse
from functools import lru_cache
import json
from pathlib import Path
import subprocess

import numpy as np
from scipy import signal

from course_scores import SCORES

ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / 'game/assets/audio/holes'
RATE = 24000
KEYS = {'G': 55, 'A': 57, 'Bb': 58, 'C': 60, 'D': 62, 'E': 64, 'F': 65}
SCALE = (0, 2, 4, 5, 7, 9, 11)


def pitch(degree):
    octave, step = divmod(degree - 1, 7)
    return octave * 12 + SCALE[step]


def noise(t, low, high, seed):
    rng = np.random.default_rng(seed)
    band = signal.butter(2, (low, high), btype='bandpass', fs=RATE, output='sos')
    return signal.sosfilt(band, rng.standard_normal(len(t)))


@lru_cache(maxsize=256)
def sample(voice, midi):
    """A small virtual instrument rack. Gate and dynamics are applied per note."""
    hz = 440 * 2 ** ((midi - 69) / 12)
    t = np.arange(4 * RATE) / RATE
    phase = 2 * np.pi * hz * t
    if voice == 'bass':
        tone = np.sin(phase + 0.45 * (1 - np.exp(-t * 30)))
        tone += .45 * np.sin(2 * phase) + .18 * np.sin(3 * phase) + .06 * np.sin(4 * phase)
        return tone * np.exp(-t * 2.2) * (1 - np.exp(-t * 130))
    if voice == 'strings':
        # A slow bowed ensemble with independently drifting players.
        tone = np.zeros_like(t)
        for drift in (-.0031, .0006, .0026):
            p = phase * (1 + drift) + .22 * np.sin(t * (28 + drift * 960) + midi)
            tone += np.sin(p) + .33 * np.sin(2*p) + .13 * np.sin(3*p) + .07 * np.sin(5*p)
        return tone * .34 * (1 - np.exp(-t * 3.8)) * np.exp(-t * .15)
    if voice == 'flute':
        vibrato = np.sin(t * 30) * .24 * (1 - np.exp(-t * 3))
        p = phase + vibrato + .65 * np.exp(-t * 31)
        tone = np.sin(p) + .16 * np.sin(p * 2) + .11 * np.sin(p * 3)
        tone += noise(t, 1150, 4100, midi) * (.04 + .4 * np.exp(-t * 27))
        return tone * (1 - np.exp(-t * 19)) * np.exp(-t * .56)
    if voice in ('vibes', 'marimba', 'bell'):
        # Tuned bars have inharmonic upper modes and a short mallet transient.
        modes, decay = {'vibes': ((4, 10), 1.1), 'marimba': ((4, 9.9), 4.3),
                        'bell': ((2.01, 5.34), 1.65)}[voice]
        tone = np.sin(phase) * np.exp(-t * decay)
        tone += .23 * np.sin(phase * modes[0]) * np.exp(-t * decay * 4)
        tone += .11 * np.sin(phase * modes[1]) * np.exp(-t * 26)
        return tone * (1 - np.exp(-t * 650)) * (.88 + .12 * np.cos(t * 25))
    if voice == 'rhodes':
        tine = .7 * np.sin(phase * 2) * np.exp(-t * 5)
        tone = np.sin(phase + tine) + .21 * np.sin(phase * 2.004) * np.exp(-t * 1.9)
        return tone * (1 - np.exp(-t * 240)) * np.exp(-t * 1.55) * (.9 + .1 * np.cos(t * 23))

    # Felt hammers, finger-picked strings and twin courses of mandolin.
    amplitudes, decay, detune, attack = {
        'piano': ((1, .49, .23, .12, .08, .035), 1.7, .0016, 250),
        'harp': ((1, .31, .19, .18, .08, .14, .06), 2.1, .0005, 460),
        'nylon': ((1, .57, .32, .21, .07, .04, .09), 2.8, .0007, 370),
        'surf': ((1, .48, .15, .06, .04, .05), 1.4, .0029, 90),
        'mandolin': ((1, .8, .31, .47, .17, .22, .1, .11), 3.3, .0041, 510),
    }[voice]
    tone = np.zeros_like(t)
    if voice == 'surf':
        phase += np.exp(-t * 17) * 1.7 + .35 * np.sin(t * 28)
    for n, amp in enumerate(amplitudes, 1):
        # Stiffer strings sharpen the upper partials, which also die first.
        p = phase * n * (1 + .000065 * n*n)
        body = np.sin(p) + .52 * np.sin(p * (1 + detune))
        tone += amp * body * np.exp(-t * decay * (1 + .16 * (n-1)**1.65))
    tone += noise(t, 400, 4100, midi) * np.exp(-t * 63) * .21
    if voice == 'surf':
        tone *= 1 + .17 * np.cos(t * 19)
    return tone * .67 * (1 - np.exp(-t * attack))


class Score:
    def __init__(self, bpm, key, steps, seed):
        self.rng = np.random.default_rng(seed)
        self.key = KEYS[key]
        self.step = 30 / bpm
        self.mix = np.zeros((round(16 * steps * self.step * RATE), 2))

    def add(self, start, wave, level, pan):
        # Wrap releases through the downbeat, including the room reflections.
        index = round(start * RATE) % len(self.mix)
        angle = (pan + 1) * np.pi / 4
        stereo = wave[:, None] * (level * np.array([np.cos(angle), np.sin(angle)]))
        count = min(len(stereo), len(self.mix) - index)
        self.mix[index:index+count] += stereo[:count]
        self.mix[:len(stereo)-count] += stereo[count:]

    def note(self, voice, start, degree, length, level, pan=0):
        midi = self.key + pitch(degree)
        wave = sample(voice, midi)
        size = min(len(wave), round(length * self.step * RATE))
        wave = wave[:size].copy()
        tail = min(size // 2, int(RATE * (.55 if voice == 'strings' else .14)))
        wave[-tail:] *= np.cos(np.linspace(0, np.pi/2, tail)) ** 2
        self.add(start * self.step + self.rng.uniform(-.008, .008), wave,
                 level * self.rng.uniform(.91, 1.05), pan)

    def brush(self, start, level):
        t = np.arange(RATE // 4) / RATE
        wave = noise(t, 800, 4700, self.rng.integers(100000))
        self.add(start * self.step, wave * np.sin(np.pi * t * 4) ** 2, level, .35)

    def pulse(self, start, kind, level):
        t = np.arange(round(.24 * RATE)) / RATE
        if kind == 'kick':
            wave = np.sin(2 * np.pi * (62*t - .85*np.exp(-64*t))) * np.exp(-t*23)
        elif kind == 'rim':
            wave = (np.sin(2*np.pi*395*t) + .6*np.sin(2*np.pi*820*t)) * np.exp(-t*70)
        else:
            wave = noise(t, 3100, 8300, self.rng.integers(100000)) * np.exp(-t*34)
        self.add(start * self.step, wave * (1-np.exp(-t*600)), level, .18)

    def master(self, space, level):
        # Different early reflections at each ear, then a diffuse, darker tail.
        # Circular convolution preserves the decay across the loop boundary.
        for ear in range(2):
            t = np.arange(round(RATE * space)) / RATE
            room = noise(t, 200, 4900, 432 + ear) * np.exp(-t * 6.8 / space)
            room[:600] = 0
            room *= .25 / np.linalg.norm(room)
            for delay, gain in ((.033, .16), (.071, .11), (.113, .09)):
                room[round((delay + ear * .008) * RATE)] += gain
            wet = signal.oaconvolve(self.mix[:, ear], room)
            n = len(self.mix)
            self.mix[:, ear] += wet[:n]
            self.mix[:len(wet)-n, ear] += wet[n:]
        # Put the seam just before the downbeat so the opening note comes
        # through the in-game fade. A short taper protects sample-based Web
        # Audio playback even if the browser restarts a little late.
        self.mix = np.roll(self.mix, round(.27 * RATE), axis=0)
        ramp = np.sin(np.linspace(0, np.pi / 2, round(.012 * RATE))) ** 2
        ramp = np.pad(ramp, (round(.004 * RATE), 0))[:, None]
        self.mix[:len(ramp)] *= ramp
        self.mix[-len(ramp):] *= ramp[::-1]
        self.mix *= level / np.sqrt(np.mean(self.mix ** 2))
        return (.88 * np.tanh(self.mix / .88)).astype('<f4')


def arrange(course, number, par, score):
    bpm, key, lead, harmony, tune = score
    steps = 6 if course in ('st_andrews', 'pebble_beach') else 8
    song = Score(bpm, key, steps, 1024 + number)
    melody = tune.split()
    chords = [int(d) for d in harmony.replace(' ', '')]
    assert len(chords) == 12 and len(melody) == 8 and all(len(m) == steps for m in melody), score
    note = song.note
    for bar, root in enumerate(chords + chords[:2] + chords[6:8]):
        start = bar * steps
        bridge = 8 <= bar < 12
        reprise = bar >= 12
        low = root
        while song.key + pitch(low) > 43:
            low -= 7
        # Rotate seventh chords into the middle register and use an added
        # ninth on V. Keep close major sevenths out of the bass.
        chord = [root, root+2, root+4, root+6 if root != 5 else root+8]
        chord = sorted(d-7 if d > 3 else d for d in chord)
        if root == 1:
            chord = [-2, 1, 3, 7] if course in ('magnolia', 'torrey_south', 'sawgrass') else [-2, 1, 2, 5]
        note('bass', start, low, steps * .64, .142)
        if course in ('magnolia', 'st_andrews', 'pinehurst_2'):
            note('bass', start + steps / 2, low + 4, steps * .45, .076)
        elif course in ('torrey_south', 'sawgrass'):
            note('bass', start + 3, low + 4, 1.5, .077)
            note('bass', start + (6 if course == 'torrey_south' else 5), low + 7, 1.75, .065)
        elif bar % 2:
            note('bass', start + 4, low + 4, 2, .061)

        if course == 'magnolia':
            for j, d in enumerate(chord):
                note('strings', start, d, steps + 1, .048, -.55 + j*.35)
            pattern = ((0, 2, 1, 3), (0, 1, 3, 2), (1, 3, 2, 0))[number % 3]
            for j, d in enumerate(pattern):
                note('piano' if lead != 'piano' else 'harp', start + j * 2, chord[d], 4, .071, -.32)
            if par != 3 and not bridge:
                song.brush(start + 2, .007)
                song.brush(start + 6, .005)
        elif course == 'st_andrews':
            # Open fifths sustain under a 6/8 harp. On the outward nine
            # the drone follows the first chord, on the return the bass.
            drone = chords[0] if number < 10 else root
            note('strings', start, drone-7, 7, .067, -.3)
            note('strings', start, drone-3, 7, .038, .3)
            for j, d in enumerate((0, 1, 2, 3, 1, 2)):
                if j in (4, 5) and bar % 2 == 0: continue
                note('harp', start+j, chord[d], 4, .081 if j % 3 == 0 else .053, -.34)
            if number % 2 == 0 and par != 3:
                note('mandolin', start + 3, root, 1.4, .047, .36)
        elif course == 'pebble_beach':
            # A rolling three, with a swell behind the guitar on the exposed cliffs.
            for j, d in enumerate(chord):
                note('rhodes', start + .07*j, d, 6, .069, -.42)
                if 5 <= number <= 10 or number == 18:
                    note('strings', start+.6, d, 6.5, .042, .52)
            for j, d in enumerate((1, 2, 3, 2) if number % 2 else (2, 3, 2, 0)):
                note('nylon', start+2+j, chord[d], 3.3, .057, .29)
        elif course == 'torrey_south':
            # A laid-back backbeat and syncopated electric piano.
            for when in ((0, 3, 6) if number % 2 else (1, 4, 7)):
                for d in chord[1:]:
                    note('rhodes', start+when+.08, d, 2.6, .078 if when < 4 else .055, -.31)
            for when in (1, 5):
                note('surf', start+when, chord[0], 2.9, .061, .42)
            if not bridge:
                for when in (0, 5):
                    song.pulse(start+when, 'kick', .104)
                for when in (2, 6):
                    song.brush(start+when-.15, .008)
                    song.pulse(start+when+.06, 'rim', .032)
                if par != 3:
                    for when in (1, 3, 5, 7):
                        song.pulse(start+when+.1, 'hat', .015)
        elif course == 'sawgrass':
            # Light bossa guitar, rim clicks and answering wooden bars.
            for when in ((0, 3, 6) if bar % 2 == 0 else (1, 4, 6)):
                for j, d in enumerate(chord):
                    note('nylon', start+when+.034*j, d, 1.7, .067, -.39)
            for when, d in ((2, 1), (5, 3)):
                note('marimba', start+when, chord[d], 2, .087, .38)
            if not bridge and number != 17:
                for when in ((0, 3, 6) if bar % 2 == 0 else (2, 5)):
                    song.pulse(start+when, 'rim', .045)
                for when in range(8):
                    song.pulse(start+when, 'hat', .014 if when % 2 else .009)
        elif course == 'pinehurst_2':
            # Alternating thumb bass and swung Piedmont fingerpicking.
            pattern = ((0, 1, 3, 2, 1, 3), (0, 3, 1, 2, 3, 1))[number % 2]
            for when, d in zip((0, 1.22, 2, 3.22, 4, 5.22), pattern):
                note('nylon', start+when, chord[d], 3, .083, -.35)
            if par != 3:
                for when in (2, 6):
                    for j, d in enumerate(chord[1:]):
                        note('mandolin', start+when+.045*j, d, .88, .039, .45)
                song.brush(start + 6, .008)
        if bridge:
            # Change the register and hand the melody to a second player.
            instrument, rhythm = {
                'magnolia': ('harp', (0, 1, 2, 4)),
                'st_andrews': ('harp' if lead == 'flute' else 'flute', (0, 2, 3, 5)),
                'pebble_beach': ('vibes', (0, 2, 4)),
                'torrey_south': ('surf', (1, 3, 6)),
                'sawgrass': ('marimba', (0, 1, 3, 6)),
                'pinehurst_2': ('mandolin', (0, 1.22, 3.22, 4)),
            }[course]
            order = (0, 1, 2, 3) if bar in (8, 10) else (3, 2, 1, 0)
            for when, d in zip(rhythm, order):
                note(instrument, start+when, chord[d]+7, 1.25 if instrument == 'flute' else 3.2, .105, .18)
            continue

        line = melody[bar if not reprise else (0, 1, 6, 7)[bar-12]]
        for pos, cell in enumerate(line):
            if cell in '.-':
                continue
            end = pos + 1
            while end < steps and line[end] == '-':
                end += 1
            degree = int(cell, 12)
            when = start + pos + (.22 if course == 'pinehurst_2' and pos % 2 else 0)
            level = .16 if pos % 2 == 0 else .135
            if lead == 'bell':
                note('bell', when+.025, degree+7, end-pos, .035, -.32)
            if course == 'st_andrews' and lead == 'flute' and pos == 0 and bar in (2, 6, 14):
                note('flute', when-.18, degree+1, .23, .098, .1)
            note(lead, when, degree, end-pos + .28, level, .1)
            if reprise and end-pos > 1:
                note('piano', when, degree-7, end-pos, .064, -.22)
    space = {'st_andrews': 2.3, 'pebble_beach': 2.6, 'pinehurst_2': 1.1}.get(course, 1.7)
    return song.master(space, .102 if par == 3 else .122)


def render(course, number):
    name, par, *_ = course['holes'][number-1]
    cid = course['id']
    samples = arrange(cid, number, par, SCORES[cid][number-1])
    path = OUTPUT / f'{cid}-{number:02}.ogg'
    subprocess.run(['ffmpeg', '-loglevel', 'error', '-y', '-f', 'f32le', '-ar', str(RATE),
                    '-ac', '2', '-i', '-', '-c:a', 'libvorbis', '-q:a', '1', '-bitexact',
                    '-metadata', f'title={course["name"]} · {number} · {name}', str(path)],
                   input=samples.tobytes(), check=True)
    print(f'{path.name}  {name}  {len(samples)/RATE:.1f}s  {path.stat().st_size/1024:.0f} KiB', flush=True)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('course', choices=SCORES, nargs='?')
    parser.add_argument('hole', type=int, choices=range(1, 19), nargs='?')
    args = parser.parse_args()
    OUTPUT.mkdir(parents=True, exist_ok=True)
    for course in json.loads((ROOT / 'game/courses.json').read_text()):
        if not args.course or course['id'] == args.course:
            for number in range(1, len(course['holes']) + 1):
                if not args.hole or number == args.hole:
                    render(course, number)
