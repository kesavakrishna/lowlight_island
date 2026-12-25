"""Makes the sounds of the crows, bats and crabs (audio/life/, played by world/wildlife.gd). No recording of them is used:
a caw is a rough buzz squeezed through a narrow throat, a wing is a push of air with a little cloth in it, a bat's squeak
is a note that falls faster than the ear can follow, and a crab is a handful of dry ticks.

Run it from the game folder:  python audio/tools/make_animals.py     (needs numpy, scipy and ffmpeg)
"""
import numpy as np

import make_voices as kit
from make_actions import cloth, lay, silence
from make_voices import RATE, band, flutter, load, loud, noise, rough, shape, tail


def save(name, take, sound, peak):
    kit.save('../life/' + name, take, sound, peak)


def caw(dice, seconds, pitch):
    """One call. The throat closes about 500 times a second, a little unevenly, which is what makes it sound hoarse."""
    time = np.linspace(0, 1, int(seconds * RATE))
    notes = pitch * np.interp(time, [0, 0.12, 0.55, 1], [0.86, 1.06, 1.0, 0.74])
    notes *= 1 + 0.025 * np.interp(time, np.linspace(0, 1, 14), dice.normal(0, 1, 14))
    turns = np.cumsum(notes) / RATE
    push = np.exp(-(turns % 1) * 5.5) - 0.18                                # a puff of air each time it opens
    push *= 1 - 0.45 * ((turns // 1) % 2) * dice.uniform(0.5, 1)            # every second one is weaker
    push += 0.22 * noise(dice, len(time)) * np.exp(-(turns % 1) * 3)
    push *= flutter(dice, len(time), dice.uniform(62, 84), 0.55, 0.3)
    throat = band(push, 1050, 1700) + 0.75 * band(push, 1700, 2600) + 0.3 * band(push, 2900, 4600) + 0.35 * band(push, 420, 900)
    return loud(shape(rough(throat, 2.6), [(0, 0), (0.07, 0.9), (0.3, 1), (0.72, 0.75), (1, 0)]))


def wingbeat(dice, deep=1.0, seconds=0.13):
    """One push of a wing: soft air, and feathers brushing together."""
    air = band(noise(dice, int(seconds * RATE)), 90 * deep, 760 * deep)
    air = loud(shape(air, [(0, 0), (0.3, 1), (0.55, 0.45), (1, 0)]))
    return air + 0.4 * loud(shape(band(cloth(dice, seconds, 0.8), 700, 5200), [(0, 0), (0.35, 1), (1, 0)]))


def crows(dice, take):
    calls = silence(1.5)
    now = 0.02
    for k in range(dice.integers(1, 4)):
        call = caw(dice, dice.uniform(0.26, 0.42), dice.uniform(470, 560))
        lay(calls, call, now, dice.uniform(0.7, 1))
        now += len(call) / RATE + dice.uniform(0.09, 0.2)
    save('caw', take, tail(dice, calls[:int((now + 0.1) * RATE)], 1.1, 0.2), 0.6)

    # The whole flock at once: a clap of wings, the alarm, and all of it moving off.
    out = silence(4.2)
    for bird in range(8):
        start, pace, near = dice.uniform(0, 0.55), dice.uniform(7.5, 9.5), dice.uniform(0.45, 1)
        now = start
        while now < 3.3:
            gone = (now - start) / 3.0
            lay(out, wingbeat(dice, dice.uniform(0.85, 1.25)), now, near * max(0, 1 - gone) ** 1.6)
            now += 1 / (pace * (1 - 0.4 * gone)) * dice.uniform(0.92, 1.08)
    out = loud(out)
    for k in range(dice.integers(6, 9)):
        at = dice.uniform(0.12, 3.1)
        call = caw(dice, dice.uniform(0.2, 0.36), dice.uniform(480, 640))
        lay(out, band(call, 300, 6000 - 1100 * at), at, dice.uniform(0.35, 0.8) * (1 - at / 4.4))
    save('flock', take, tail(dice, out, 1.2, 0.22), 0.7)


def bats(dice, take):
    seconds = 3.4
    leather = silence(seconds)
    for bat in range(16):
        passes, pace = dice.uniform(0.35, 1.9), dice.uniform(11, 15)
        now = max(0.0, passes - 0.6)
        while now < min(passes + 0.8, seconds - 0.1):
            flap = band(noise(dice, int(0.045 * RATE)), 260, 2600)
            lay(leather, loud(shape(flap, [(0, 0), (0.25, 1), (1, 0)])), now, np.exp(-((now - passes) / 0.3) ** 2) * dice.uniform(0.4, 1))
            now += dice.uniform(0.9, 1.1) / pace
    squeaks = silence(seconds)
    for _ in range(46):
        length = int(dice.uniform(0.012, 0.032) * RATE)
        high = dice.uniform(7600, 11500)
        falling = np.cumsum(np.geomspace(high, high * dice.uniform(0.45, 0.65), length)) / RATE
        squeak = shape(np.sin(2 * np.pi * falling), [(0, 0), (0.15, 1), (1, 0)])
        at = np.clip(dice.normal(1.1, 0.6), 0.02, seconds - 0.4)
        for k in range(dice.integers(1, 6)):                                # they chatter in little runs
            lay(squeaks, squeak, at + k * dice.uniform(0.036, 0.05), dice.uniform(0.2, 1) * 0.86 ** k)
    out = loud(leather) + 0.5 * loud(squeaks)
    save('bats', take, tail(dice, shape(out, [(0, 0.3), (0.12, 1), (0.6, 0.8), (1, 0)]), 0.7, 0.2), 0.62)


def crabs(dice, take):
    out = silence(dice.uniform(0.5, 0.85))
    length = len(out) / RATE
    now = 0.01
    while now < length - 0.05:                                              # eight feet, none in step
        tick = band(noise(dice, int(0.006 * RATE)), 1900, 7500) * np.exp(-np.linspace(0, 5, int(0.006 * RATE)))
        lay(out, loud(tick), now, dice.uniform(0.2, 1) * np.sin(np.pi * now / length) ** 0.6)
        now += dice.exponential(0.017) + 0.006
    brush = shape(band(kit.piece(dice, load('amb/rain_open', 1.6), length - 0.02), 900, 5200), [(0, 0), (0.4, 1), (1, 0)])
    lay(out, loud(brush), 0.0, 0.16)                                        # and the sand they throw up
    save('crabs', take, out, 0.35)


if __name__ == '__main__':
    for work, takes in ((crows, 6), (bats, 4), (crabs, 6)):
        for take in range(1, takes + 1):
            work(np.random.default_rng(5000 + 100 * take + len(work.__name__)), take)
    print('animal sounds written')
