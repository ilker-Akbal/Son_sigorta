"""Synthesize the project's original mono sound set without sampled recordings."""
from array import array
from math import cos, exp, pi, sin
from pathlib import Path
from random import Random
import wave

RATE = 24_000
OUT = Path('art/audio')
TAU = 2 * pi


def save(name, seconds, synth):
    pcm = array('h', (round(32767 * max(-1, min(1, synth(i / RATE)))) for i in range(round(RATE * seconds))))
    with wave.open(str(OUT / (name + '.wav')), 'wb') as wav:
        wav.setparams((1, 2, RATE, 0, 'NONE', 'not compressed'))
        wav.writeframes(pcm.tobytes())


def note(t, onset, length, hz, gain, bend=0):
    t -= onset
    if t < 0 or t >= length:
        return 0.0
    env = min(1.0, t * 190) * (1 - t / length) ** 2
    phase = TAU * (hz * t + bend * t * t / 2)
    return gain * env * (sin(phase) + .24 * sin(2 * phase) + .12 * sin(3 * phase))


def phrase(name, seconds, notes):
    save(name, seconds, lambda t: sum(note(t, *item) for item in notes))


def bed(name, tone, shade, seed):
    # Four-second periodic oscillators with phase-matched endpoints.
    random = Random(seed)
    partials = [(random.randint(55, 450) / 4, random.uniform(0, TAU), random.uniform(.001, .0035)) for _ in range(13)]
    def synth(t):
        wash = sum(level * sin(TAU * hz * t + phase) for hz, phase, level in partials)
        pulse = .58 + .42 * cos(TAU * t / 4)
        return wash * pulse + tone(t) + shade(t)
    save(name, 4, synth)


if __name__ == '__main__':
    OUT.mkdir(exist_ok=True)
    phrase('switch_on', .15, [(0, .075, 395, .16, 3250), (.026, .11, 805, .08)])
    phrase('switch_off', .16, [(0, .085, 425, .16, -2750), (.029, .095, 200, .09)])
    phrase('route', .29, [(0, .12, 390, .16), (.065, .17, 590, .13), (.125, .14, 748, .10)])
    phrase('capacity', .34, [(0, .15, 288, .17), (0, .14, 311, .10), (.145, .165, 228, .16)])
    phrase('payment', .48, [(0, .18, 522, .14), (.075, .19, 659, .14), (.155, .31, 784, .16), (.20, .23, 1046, .06)])
    phrase('transfer', .73, [(0, .33, 261, .13), (.105, .27, 392, .14), (.21, .33, 522, .13), (.37, .34, 659, .14)])
    bed('cinar', lambda t: .013 * sin(TAU * 105 * t), lambda t: (note(t, .78, .12, 1450, .013, 3400) + note(t, .98, .18, 1890, .013, -2100)), 28)
    bed('market', lambda t: .013 * sin(TAU * 93 * t) + .009 * sin(TAU * 124 * t), lambda t: note(t, 2.28, .48, 496, .020) * (.8 + .2 * sin(TAU * 8 * t)), 61)
    bed('pier', lambda t: .016 * sin(TAU * 71 * t) * (.7 + .3 * cos(TAU * .5 * t)), lambda t: .008 * sin(TAU * 93 * t), 81)
    bed('industry', lambda t: .014 * sin(TAU * 59 * t) + .010 * sin(TAU * 118 * t), lambda t: .006 * sin(TAU * 137 * t) * cos(TAU * 2 * t), 12)
    save('heating', 1, lambda t: .021 * sin(TAU * 67 * t) + .014 * sin(TAU * 149 * t) * (.65 + .35 * cos(TAU * 3 * t)))
    save('motor', 1, lambda t: .019 * sin(TAU * 92 * t) + .012 * sin(TAU * 172 * t) * exp(-3.5 * (1 - cos(TAU * 2 * t))))
