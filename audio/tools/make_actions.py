"""Makes the sounds of what your hands do (audio/actions/): taking things, hammering, doors, paper, bandages, the flare, and
the alarm clock you throw as a decoy. Also your heartbeat, steps in dry sand, and the pulley
on the old cable.

Wood, cloth and leaves come from the game's own recordings, reshaped with the tools in make_voices.py. Only the metal is
built from nothing: a bell or a tin is a handful of notes that don't fit together, each dying away at its own speed.

Run it from the game folder:  python audio/tools/make_actions.py     (needs numpy, scipy and ffmpeg)
"""
import numpy as np

import make_voices as kit
from make_voices import RATE, band, fit, hit, load, loud, noise, shape, tail, thump


def save(name, take, sound, peak):
    kit.save('../actions/' + name, take, sound, peak)


def lay(on, sound, at, strength=1.0):
    """Puts one sound onto a longer one, `at` seconds in."""
    start = int(at * RATE)
    room = min(len(sound), len(on) - start)
    if room > 0:
        on[start:start + room] += sound[:room] * strength


def silence(seconds):
    return np.zeros(int(seconds * RATE))


def ring(dice, notes, seconds, dies=6.0):
    """Struck metal. `notes` is [(pitch in Hz, how strong)]; the high ones die first."""
    time = np.arange(int(seconds * RATE)) / RATE
    out = np.zeros(len(time))
    for pitch, strong in notes:
        pitch *= dice.uniform(0.99, 1.01)
        out += strong * np.sin(2 * np.pi * pitch * time + dice.uniform(0, 6.28)) * np.exp(-time * dies * (pitch / notes[0][0]) ** 0.7)
    return out


def rustle(dice, seconds, low, high, crackle):
    """Paper: dry leaves, pitched up until nobody would think of a forest."""
    out = silence(seconds)
    for _ in range(int(seconds * crackle)):
        leaf = load(f'steps/leaves/{dice.integers(1, 9):02d}', dice.uniform(0.38, 0.62))
        lay(out, loud(leaf[:int(0.12 * RATE)]), dice.uniform(0, seconds - 0.12), dice.uniform(0.2, 1))
    return band(out, low, high)


def cloth(dice, seconds, slow=1.0):
    return fit(load(f'move/cloth/{dice.integers(1, 9):02d}', slow * dice.uniform(0.9, 1.1)), seconds)


def nail(dice, sinks):
    """One hammer blow. A nail rings higher the further it has gone in."""
    wood = hit(dice, dice.uniform(1.0, 1.25), 118)
    iron = ring(dice, [(1650 + 420 * sinks, 1), (2900 + 500 * sinks, 0.6), (4700, 0.35), (6900, 0.2)], 0.25, 32)
    lay(wood, iron, 0.0, 0.22)
    return wood


# ---- the sounds (each is called four times: take 1 to 4) ----------------------------------------

def taking(dice, take):
    """Something small off a table and into a pocket."""
    out = silence(0.6)
    lay(out, loud(load(f'steps/wood/{dice.integers(1, 13):02d}', 0.5)[:2600]), 0.02, 0.4)
    lay(out, loud(cloth(dice, 0.5, 0.85)), 0.1, 0.8)
    save('take', take, shape(out, [(0, 1), (0.7, 0.8), (1, 0)]), 0.35)

    # An armful of planks: they knock together, slide, and settle.
    out = silence(1.0)
    now = 0.02
    for _ in range(dice.integers(4, 7)):
        plank = load(f'steps/wood/{dice.integers(1, 13):02d}', dice.uniform(0.75, 1.15))
        lay(out, loud(plank), now, dice.uniform(0.35, 1))
        now += dice.uniform(0.06, 0.17)
    lay(out, loud(load(f'move/climb/{take:02d}', 0.8)), 0.2, 0.4)
    lay(out, loud(cloth(dice, 0.6)), 0.35, 0.3)
    save('planks', take, out, 0.6)

    # A page picked up or turned.
    page = rustle(dice, 0.55, 900, 9000, 26)
    save('paper', take, shape(page, [(0, 0.1), (0.15, 1), (0.45, 0.35), (0.7, 0.8), (1, 0)]), 0.3)


def building(dice, take):
    # Three or four blows, no two gaps alike, and the boards creak as they take the strain.
    out = silence(1.9)
    now = 0.03
    blows = dice.integers(3, 5)
    for i in range(blows):
        lay(out, nail(dice, i / 3), now, dice.uniform(0.75, 1))
        now += dice.uniform(0.27, 0.4)
    lay(out, loud(load(f'amb/creak/{1 + take % 3:02d}', 0.75)[:int(0.8 * RATE)]), now, 0.18)
    save('hammer', take, tail(dice, out, 0.5, 0.16), 0.8)

    # A heavy door on old hinges: the creak, then the latch.
    for way in ('open', 'shut'):
        out = silence(1.2)
        creak = fit(load(f'amb/creak/{1 + (take + (way == "shut")) % 3:02d}', dice.uniform(0.6, 0.75)), 0.8)
        lay(out, shape(loud(creak), [(0, 0.1), (0.4, 1), (1, 0.1)]), 0.1 if way == 'open' else 0.0, 0.55)
        latch = ring(dice, [(720, 1), (1390, 0.7), (2230, 0.5), (3900, 0.3)], 0.16, 38)
        lay(out, latch, 0.02 if way == 'open' else 0.66, 0.35)
        lay(out, hit(dice, 1.7, 70), 0.0 if way == 'open' else 0.6, 0.25 if way == 'open' else 0.9)
        save('door_' + way, take, tail(dice, out, 0.5, 0.2), 0.55 if way == 'open' else 0.7)


def machinery(dice, take):
    """A lighthouse part going home: iron on iron, then a bolt."""
    out = silence(1.3)
    body = [(168, 1), (311, 0.8), (497, 0.7), (842, 0.5), (1430, 0.3), (2310, 0.2)]
    lay(out, ring(dice, body, 1.0, 5), 0.02, 0.7)
    lay(out, hit(dice, 1.4, 60), 0.02, 0.8)
    lay(out, ring(dice, [(640, 1), (1210, 0.7), (2180, 0.5), (3650, 0.3)], 0.4, 17), dice.uniform(0.36, 0.46), 0.5)
    save('metal', take, tail(dice, out, 0.8, 0.25), 0.7)

    # Rusty iron giving way, for the locker under water.
    groan = fit(load(f'amb/creak/{1 + take % 3:02d}', dice.uniform(0.9, 1.3)), 1.0)
    time = np.arange(len(groan)) / RATE
    groan = loud(groan) * (0.4 + np.abs(np.sin(2 * np.pi * 211 * time) * np.sin(2 * np.pi * 347 * time)))
    save('pry', take, shape(groan, [(0, 0), (0.2, 1), (0.8, 0.8), (1, 0)]), 0.5)


def tending(dice, take):
    # Cloth torn off a roll in short pulls, then wound round and round.
    out = silence(1.5)
    now = 0.05
    for _ in range(3):
        tear = band(noise(dice, int(0.16 * RATE)), 700, 5200) * kit.flutter(dice, int(0.16 * RATE), 85, 0.9, 0.5)
        lay(out, shape(tear, [(0, 0.1), (0.7, 1), (1, 0)]), now, dice.uniform(0.1, 0.17))
        now += dice.uniform(0.17, 0.26)
    for _ in range(3):
        lay(out, loud(cloth(dice, 0.35, 0.8)), now, dice.uniform(0.3, 0.6))
        now += dice.uniform(0.18, 0.28)
    save('bandage', take, out, 0.4)

    # A shove: a grunt of cloth, and your weight landing on something.
    out = silence(0.6)
    lay(out, loud(cloth(dice, 0.5, 1.2)), 0.0, 0.7)
    lay(out, thump(int(0.45 * RATE), 110, 46, 3000, 2200), 0.09, 0.9)
    lay(out, loud(load(f'steps/mud/{dice.integers(1, 9):02d}', 1.1)), 0.09, 0.4)
    save('shove', take, out, 0.6)


def lights(dice, take):
    # A distress flare: the cap struck, a gulp of air, then a hiss that spits.
    seconds = 4.5
    hiss = band(noise(dice, int(seconds * RATE)), 500, 9000)
    hiss *= kit.flutter(dice, len(hiss), 23, 0.6, 0.7)
    hiss = shape(hiss, [(0, 0), (0.02, 0.15), (0.05, 1), (0.12, 0.6), (0.75, 0.42), (1, 0)])
    for _ in range(26):
        spit = load(f'steps/gravel/{dice.integers(1, 11):02d}', 0.4)[:900]
        lay(hiss, loud(spit), dice.uniform(0.2, seconds - 0.4), dice.uniform(0.3, 1.6))
    lay(hiss, band(noise(dice, int(0.5 * RATE)), 60, 420) * np.exp(-np.linspace(0, 6, int(0.5 * RATE))), 0.1, 2.5)
    lay(hiss, loud(load(f'steps/gravel/{take:02d}', 0.6)), 0.0, 1.2)
    save('flare', take, hiss, 0.55)

    # A glow stick: the glass inside snaps, and you shake it.
    out = silence(0.8)
    lay(out, loud(load(f'steps/wood/{dice.integers(1, 13):02d}', 0.32)[:900]), 0.03, 1)
    for i in range(4):
        lay(out, loud(band(load(f'steps/shallow/{dice.integers(1, 9):02d}', 0.45), 700, 6000)[:3600]), 0.2 + i * dice.uniform(0.1, 0.13), 0.22)
    save('glow_stick', take, out, 0.4)

    if take == 1:
        # The great lamp: a switch thrown, a deep breath of power, and the hum it settles into.
        time = np.arange(int(5.0 * RATE)) / RATE
        climb = np.clip(time / 1.6, 0, 1) ** 1.6
        hum = sum(np.sin(2 * np.pi * np.cumsum(50 * k * (0.35 + 0.65 * climb)) / RATE + k) / k ** 1.1 for k in (1, 2, 3, 4, 6, 8))
        out = shape(hum * climb, [(0, 0), (0.3, 1), (0.6, 0.6), (1, 0)]) * 0.5
        lay(out, ring(dice, [(210, 1), (420, 0.6), (735, 0.5), (1610, 0.4), (3200, 0.2)], 1.0, 7), 0.0, 0.8)
        lay(out, thump(int(1.6 * RATE), 70, 30, 9000, 12000), 0.12, 1.2)
        save('great_lamp', take, tail(dice, out, 1.6, 0.3), 0.9)


BELLS = ([(2140, 1), (3390, 0.75), (4980, 0.6), (6650, 0.4), (8900, 0.25)], [(2470, 1), (3920, 0.7), (5710, 0.55), (7700, 0.35)])


def clock(dice, take):
    # Thrown: a sleeve, and the thing turning over in the air.
    out = band(noise(dice, int(0.45 * RATE)), 240, 1700)
    out = shape(out, [(0, 0), (0.35, 1), (1, 0)]) * 0.5
    lay(out, loud(cloth(dice, 0.4, 0.8)), 0.0, 0.8)
    save('throw', take, out, 0.4)

    # It comes down on the ground, hops twice, and its bells and springs jump.
    out = silence(1.1)
    now, strength = 0.0, 1.0
    for _ in range(3):
        lay(out, loud(load(f'steps/forest/{dice.integers(1, 9):02d}', 1.0)[:9000]), now, 0.55 * strength)
        lay(out, ring(dice, BELLS[dice.integers(0, 2)], 0.45, 15), now, 0.22 * strength)
        lay(out, ring(dice, [(388, 1), (917, 0.8), (1745, 0.6), (2960, 0.3)], 0.2, 24), now, 0.4 * strength)
        now += dice.uniform(0.2, 0.3) * (0.4 + 0.6 * strength)
        strength *= 0.5
    save('clock_land', take, out, 0.6)

    if take <= 2:
        # The alarm: a little hammer flying between two bells that aren't quite in tune, until the spring runs down.
        out = silence(6.6)
        now, side = 0.0, 0
        while now < 5.9:
            tired = np.clip((now - 3.6) / 2.3, 0, 1)
            strength = dice.uniform(0.75, 1) * (1 - 0.8 * tired)
            lay(out, ring(dice, BELLS[side], 0.6, 5.5), now, strength * 0.3)
            lay(out, loud(load(f'steps/gravel/{dice.integers(1, 11):02d}', 0.4)[:260]), now, strength * 0.3)
            now += dice.normal(1, 0.05) / (17 - 10 * tired ** 2)
            side = 1 - side
        save('clock_ring', take, shape(np.tanh(out * 1.3), [(0, 1), (0.93, 1), (1, 0)]), 0.7)


def match(dice):
    """A match struck: the scratch, then the flare of it."""
    out = silence(0.75)
    scratch = band(noise(dice, int(0.16 * RATE)), 2600, 9000) * np.linspace(0.3, 1, int(0.16 * RATE)) ** 2
    lay(out, loud(scratch), 0.0, 0.35)
    lay(out, loud(shape(band(noise(dice, int(0.5 * RATE)), 160, 1500), [(0, 0), (0.12, 1), (0.4, 0.35), (1, 0)])), 0.13, 0.6)
    return out


def carried(dice, take):
    """The lantern lit and shut, a smoke pot set down and lit, and bitter leaves crushed into a sleeve."""
    lid = lambda: loud(load(f'amb/creak/{dice.integers(1, 4):02d}', dice.uniform(0.16, 0.22))[:int(0.2 * RATE)])
    tick = lambda: ring(dice, [(1900, 1), (3100, 0.5), (5200, 0.3)], 0.12, 45)
    out = silence(1.3)
    lay(out, lid(), 0.0, 0.2)
    lay(out, match(dice), 0.24, 1.0)
    lay(out, tick(), 1.0, 0.25)
    save('lantern', take, out, 0.35)
    out = silence(0.7)
    lay(out, lid(), 0.0, 0.2)
    lay(out, loud(load(f'creatures/house/lamp_out/{take:02d}')[:int(0.45 * RATE)]), 0.16, 0.7)
    lay(out, tick(), 0.12, 0.3)
    save('lantern_out', take, out, 0.32)

    out = silence(3.2)
    lay(out, loud(load(f'steps/wood/{dice.integers(1, 13):02d}', 1.5)), 0.02, 0.8)          # clay on earth
    lay(out, loud(load(f'steps/gravel/{dice.integers(1, 11):02d}', 1.2)), 0.04, 0.35)
    lay(out, match(dice), 0.5, 0.7)
    lay(out, shape(band(noise(dice, int(2.2 * RATE)), 1800, 7000), [(0, 0), (0.25, 1), (1, 0)]), 0.95, 0.035)   # damp leaves
    for at in dice.uniform(1.0, 3.0, 14):
        lay(out, loud(load(f'steps/leaves/{dice.integers(1, 9):02d}', 0.4)[:int(0.05 * RATE)]), at, dice.uniform(0.08, 0.35))
    save('smoke_pot', take, out, 0.45)

    out = silence(1.7)
    for stroke in range(5):
        crush = rustle(dice, 0.2, 500, 6500, 60)
        lay(out, loud(crush), 0.25 + 0.2 * stroke + dice.uniform(-0.02, 0.02), dice.uniform(0.6, 1))
        lay(out, loud(cloth(dice, 0.2)), 0.25 + 0.2 * stroke, 0.35)
    save('herbs', take, out, 0.4)


def pulley(dice):
    """An iron wheel racing along a steel cable. A loop, so every part of it goes round a whole number of times."""
    seconds = 3
    time = np.arange(seconds * RATE) / RATE
    whine = sum(strong * np.sin(2 * np.pi * pitch * time + dice.uniform(0, 6)) for pitch, strong in ((437, 1), (443, 0.8), (873, 0.5), (1319, 0.4), (2207, 0.25), (3331, 0.1)))
    whine *= 1 + 0.45 * np.sin(2 * np.pi * 26 * time) + 0.25 * np.sin(2 * np.pi * 7 * time)
    grind = np.fft.rfft(noise(dice, len(time)))
    pitches = np.fft.rfftfreq(len(time), 1 / RATE)
    grind = np.fft.irfft(grind * np.exp(-0.5 * (np.log(np.maximum(pitches, 1) / 1500) / 0.7) ** 2), len(time))
    grind *= 1 + 0.5 * np.sin(2 * np.pi * 26 * time + 1)
    kit.write('move/pulley', loud(np.tanh(0.5 * loud(whine) * 2) + 0.9 * loud(grind), 0.6), 5)


def sand(dice, take):
    """Dry sand: nothing crunches. The heel sinks in with a sigh, the toe pushes some of it away."""
    out = silence(0.42)
    grains = load('amb/rain_open', dice.uniform(1.5, 1.9))
    for at, seconds, strength in ((0.01, 0.16, 1.0), (dice.uniform(0.13, 0.17), 0.2, dice.uniform(0.45, 0.75))):
        sigh = shape(band(kit.piece(dice, grains, seconds), 350, 3400), [(0, 0), (0.25, 1), (0.5, 0.5), (1, 0)])
        lay(out, loud(sigh), at, strength * 0.7)
    lay(out, loud(load(f'steps/wetsand/{dice.integers(1, 9):02d}', 1.5)[:int(0.3 * RATE)]), 0.01, 0.16)
    lay(out, thump(int(0.09 * RATE), 95, 55, 900, 1200), 0.02, 0.3)
    kit.save('../steps/sand', take, band(out, 60, 3800), 0.4)


def heart(dice, take):
    """Lub-dub, felt more than heard. Small speakers can't play the bottom of it, so a little of the knock is left in."""
    out = silence(0.55)
    for at, strength, deep in ((0.0, 1.0, 62), (dice.uniform(0.21, 0.24), 0.62, 74)):
        beat = thump(int(0.26 * RATE), deep, deep * 0.62, 2600, 1900)
        beat += 0.35 * thump(int(0.26 * RATE), deep * 2.4, deep * 1.5, 1500, 850)
        beat *= np.clip(np.arange(len(beat)) / (0.012 * RATE), 0, 1)
        lay(out, beat, at, strength)
    save('heart', take, band(out, 35, 420), 0.9)


if __name__ == '__main__':
    for work in (taking, building, machinery, tending, lights, clock, heart, carried):
        for take in range(1, 5):
            work(np.random.default_rng(1000 + 100 * take + len(work.__name__)), take)
    for take in range(1, 11):
        sand(np.random.default_rng(3000 + take), take)
    pulley(np.random.default_rng(4000))
    print('action sounds written')
