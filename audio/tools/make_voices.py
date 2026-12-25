"""Makes the creatures' voices (audio/creatures/) out of the game's own recordings: slowed down, layered and roughed up.

Nothing here keeps a beat. Every flutter, catch and drip gets its own time and strength from a seeded dice, because
machines repeat themselves and throats don't.

Run it from the game folder:  python audio/tools/make_voices.py     (needs numpy, scipy and ffmpeg)
"""
import os
import subprocess

import numpy as np
from scipy.signal import butter, sosfilt

RATE = 32000
AUDIO = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')


# ---- reading and writing ------------------------------------------------------------------------

def load(name, slow=1.0):
    """A recording in mono. slow=2 plays it at half speed, an octave down."""
    raw = subprocess.run(['ffmpeg', '-v', 'error', '-i', os.path.join(AUDIO, name + '.ogg'), '-f', 'f32le', '-ac', '1', '-ar', str(RATE), '-'],
                         capture_output=True, check=True).stdout
    sound = np.frombuffer(raw, '<f4').astype(float)
    return np.interp(np.linspace(0, len(sound) - 1, int(len(sound) * slow)), np.arange(len(sound)), sound)


def write(name, sound, quality=6):
    """Writes audio/<name>.ogg. One row of samples is mono, two are stereo."""
    sound = np.atleast_2d(sound).astype('<f4')
    file = os.path.join(AUDIO, name + '.ogg')
    os.makedirs(os.path.dirname(file), exist_ok=True)
    subprocess.run(['ffmpeg', '-v', 'error', '-y', '-f', 'f32le', '-ar', str(RATE), '-ac', str(len(sound)), '-i', '-', '-c:a', 'libvorbis', '-q:a', str(quality),
                    '-map_metadata', '-1', '-fflags', '+bitexact', '-flags:a', '+bitexact', file], input=sound.T.tobytes(), check=True)
    return file


def save(name, take, sound, peak):
    """Writes audio/creatures/<name>/<take>.ogg, with the ends faded so that they never click."""
    sound = loud(band(sound, low=40), peak)
    fade = min(len(sound) // 2, int(0.012 * RATE))
    sound[:fade // 3] *= np.linspace(0, 1, fade // 3)
    sound[-fade:] *= np.linspace(1, 0, fade)
    write(f'creatures/{name}/{take:02d}', sound)


# ---- shaping a sound ----------------------------------------------------------------------------

def loud(sound, peak=1.0):
    return sound * peak / (np.abs(sound).max() + 1e-9)


def band(sound, low=None, high=None):
    """Keeps what lies between two pitches (Hz)."""
    if low:
        sound = sosfilt(butter(2, low, 'high', fs=RATE, output='sos'), sound)
    if high:
        sound = sosfilt(butter(2, high, 'low', fs=RATE, output='sos'), sound)
    return sound


def rough(sound, drive):
    """Overdriven, like a throat pushed too hard."""
    return np.tanh(loud(sound) * drive) / np.tanh(drive)


def fit(sound, seconds):
    length = int(seconds * RATE)
    return np.pad(sound, (0, max(0, length - len(sound))))[:length]


def shape(sound, points):
    """Fades a sound along a line of (time 0..1, loudness) points."""
    times, levels = zip(*points)
    return sound * np.interp(np.linspace(0, 1, len(sound)), times, levels)


def flutter(dice, length, rate, depth, uneven=0.45):
    """Loudness that catches in the throat about `rate` times a second, never twice alike."""
    level = np.ones(length)
    now = 0.0
    while now < length / RATE:
        gap = max(0.008, dice.normal(1 / rate, uneven / rate))
        start, end = int(now * RATE), int(min(length / RATE, now + gap) * RATE)
        dip = np.sin(np.pi * np.linspace(0, 1, max(end - start, 1)))[:end - start]
        level[start:end] = 1 - depth * dice.uniform(0.4, 1) * dip ** dice.uniform(1, 4)
        now += gap
    return level


def wander(dice, sound, by, per_second=3):
    """Bends the pitch up and down a little, the way a living voice drifts."""
    length = len(sound)
    bends = max(3, int(length / RATE * per_second))
    speed = 1 + np.interp(np.linspace(0, bends, length), np.arange(bends + 1), dice.normal(0, by, bends + 1))
    place = np.cumsum(speed)
    return np.interp(place * (length - 1) / place[-1], np.arange(length), sound)


def tail(dice, sound, seconds, amount, dark=2600):
    """The forest answering: a short scattered echo."""
    length = int(seconds * RATE)
    room = band(dice.normal(0, 1, length), 200, dark) * np.exp(-np.linspace(0, 6.5, length))
    whole = len(sound) + length
    echo = np.fft.irfft(np.fft.rfft(sound, whole) * np.fft.rfft(room, whole), whole)
    return np.pad(sound, (0, length)) + loud(echo, amount * np.abs(sound).max())


# ---- picking from a recording -------------------------------------------------------------------

def piece(dice, sound, seconds):
    length = int(seconds * RATE)
    start = dice.integers(0, max(1, len(sound) - length))
    return sound[start:start + length]


def loudest(sound, seconds):
    length = int(seconds * RATE)
    energy = np.convolve(sound ** 2, np.ones(length), 'valid')
    start = int(energy.argmax()) if len(energy) else 0
    return sound[start:start + length]


def breath(dice, slow, seconds):
    """A stretch of heavy breathing with no footstep in it (whoever recorded it was running)."""
    recording = load('move/breath', slow)
    tries = (piece(dice, recording, seconds) for _ in range(40))
    return min(tries, key=lambda part: np.abs(part).max() / (part.std() + 1e-6))


def noise(dice, length):
    return dice.normal(0, 1, length)


# ---- the voices (each is called four times: take 1 to 4) ----------------------------------------

def thornback(dice, take):
    snort = breath(dice, dice.uniform(2.3, 2.9), 0.75)
    snort = rough(band(snort, 60, 1500) * flutter(dice, len(snort), 27, 0.85), 3.2)
    save('thornback/snort', take, shape(snort, [(0, 0), (0.06, 1), (0.3, 0.55), (1, 0)]), 0.6)

    seconds = dice.uniform(1.5, 2.2)
    growl = rough(band(breath(dice, 3.2, seconds), 45, 900), 4)
    growl += 0.8 * rough(band(fit(load('howl', 2.6)[8000:], seconds), 50, 700), 3)
    growl *= flutter(dice, len(growl), 24, 0.92, 0.5)
    save('thornback/growl', take, shape(wander(dice, growl, 0.05), [(0, 0), (0.15, 0.8), (0.6, 1), (1, 0)]), 0.75)

    if take <= 2:
        seconds = 2.3
        roar = rough(wander(dice, fit(load('howl', 2.0)[4000:], seconds), 0.06), 5)
        roar += 0.7 * rough(band(fit(load('lowlight_howl', 0.9)[16000:], seconds), 70, 1800), 4)
        roar += 0.5 * rough(band(breath(dice, 1.8, seconds), 200, 2600), 4)
        roar *= flutter(dice, len(roar), 31, 0.6)
        save('thornback/roar', take, tail(dice, shape(roar, [(0, 0), (0.08, 0.9), (0.4, 1), (1, 0)]), 0.9, 0.25), 0.9)

    step = fit(load(f'move/land_rock/{1 + take % 6:02d}', 1.7), 0.5)
    step += 0.9 * fit(band(load(f'steps/mud/{1 + take % 8:02d}', 1.6), 30, 500), 0.5)
    save('thornback/step', take, loud(step) + 0.9 * thump(len(step), 78, 38, 6000, 2300), 0.75)

    scrape = fit(load(f'steps/gravel/{1 + take:02d}', 2.4), 0.85) + 0.8 * fit(load(f'move/climb/{1 + take:02d}', 1.9), 0.85)
    save('thornback/scrape', take, shape(scrape, [(0, 0.2), (0.3, 1), (1, 0)]), 0.6)


def thump(length, high, low, drop, fade):
    """A heavy, falling thud (Hz; how many samples it takes to drop and to fade)."""
    samples = np.arange(length)
    return np.sin(2 * np.pi * np.cumsum(np.interp(samples, [0, drop], [high, low])) / RATE) * np.exp(-samples / fade)


def stalker(dice, take):
    air = fit(load('move/gasp', dice.uniform(1.7, 2.1)), 2.4)
    water = np.zeros(len(air))
    for _ in range(14):
        drip = load(f'steps/shallow/{dice.integers(1, 9):02d}', dice.uniform(1.2, 2.4))
        start = dice.integers(0, len(water) - 2000)
        room = min(len(drip), len(water) - start)
        water[start:start + room] += drip[:room] * dice.uniform(0.1, 0.7)
    wet = loud(band(air, 180, 3000) * flutter(dice, len(air), 17, 0.7, 0.6)) + 0.8 * loud(band(water, 120, 2400))
    save('stalker/breath', take, shape(wander(dice, wet, 0.04), [(0, 0), (0.3, 1), (0.7, 0.8), (1, 0)]), 0.55)

    if take <= 2:
        seconds = 1.7
        voice = loudest(load(f'amb/birds/{(3, 9)[take - 1]:02d}', 2.7), seconds)
        scream = rough(wander(dice, fit(band(voice, 160, 3400), seconds), 0.07, 6), 3.5)
        scream += 0.8 * rough(fit(load('move/gasp', 1.25), seconds), 3)
        scream = scream * flutter(dice, len(scream), 38, 0.55, 0.6) + 0.5 * loud(fit(load(f'move/splash/{take:02d}', 1.2), seconds))
        save('stalker/scream', take, tail(dice, shape(scream, [(0, 0.2), (0.05, 1), (0.55, 0.9), (1, 0)]), 0.7, 0.2), 0.9)


def glider(dice, take):
    seconds = dice.uniform(1.4, 2.1)
    voice = loudest(load(f'amb/birds/{(5, 7, 12, 14)[take - 1]:02d}', dice.uniform(1.9, 2.3)), seconds)
    cry = rough(wander(dice, band(voice, 240, 4200), 0.09, 5), 2.0)
    cry = cry * flutter(dice, len(cry), 9, 0.5, 0.6) + 0.12 * band(noise(dice, len(cry)), 700, 5000) * np.abs(loud(cry))
    save('glider/cry', take, tail(dice, shape(cry, [(0, 0), (0.12, 1), (0.7, 0.8), (1, 0)]), 1.2, 0.35), 0.7)

    skin = fit(load(f'move/cloth/{take:02d}', dice.uniform(1.5, 1.9)), 0.55)
    push = np.exp(-((np.linspace(0, 1, len(skin)) - 0.28) / 0.16) ** 2)
    save('glider/wing', take, 0.7 * loud(band(skin, 100, 2600)) + loud(band(noise(dice, len(skin)), 90, 620) * push), 0.6)


def veilcap(dice, take):
    wood = fit(load(f'amb/creak/{1 + take % 3:02d}', dice.uniform(1.25, 1.6)), 1.8)
    gown = fit(load(f'move/cloth/{4 + take:02d}', 1.6), 1.8)
    creak = loud(wander(dice, wood, 0.05)) + 0.5 * loud(gown)
    save('veilcap/creak', take, shape(creak, [(0, 0), (0.1, 1), (0.7, 0.7), (1, 0)]), 0.5)

    # A gasp played backwards sounds like breath let go.
    sigh = fit(load('move/gasp', dice.uniform(1.35, 1.6))[::-1], 2.6)
    sigh = loud(band(sigh, 260, 2600) * flutter(dice, len(sigh), 7, 0.35, 0.7))
    sigh += 0.1 * band(noise(dice, len(sigh)), 400, 2200)
    save('veilcap/sigh', take, tail(dice, shape(sigh, [(0, 0), (0.35, 1), (1, 0)]), 0.8, 0.3), 0.5)

    if take <= 2:
        length = int(1.5 * RATE)
        burst = loud(band(noise(dice, length), 140, 2400) * flutter(dice, length, 21, 0.5, 0.7))
        burst += 0.8 * loud(fit(load('move/gasp', 1.1), 1.5))
        save('veilcap/burst', take, tail(dice, shape(burst, [(0, 0), (0.05, 1), (0.3, 0.5), (1, 0)]), 0.6, 0.3), 0.8)


def hollow(dice, take):
    seconds = dice.uniform(1.8, 2.4)
    air = fit(load('move/gasp', dice.uniform(1.15, 1.45)), seconds)
    air = band(air, 260, 3000) * flutter(dice, len(air), 19, 0.93, 0.55)
    teeth = np.zeros(len(air))
    for _ in range(9):
        click = load(f'steps/wood/{dice.integers(1, 12):02d}', 0.5)[:900]
        start = dice.integers(0, len(air) - 1000)
        teeth[start:start + len(click)] += click * dice.uniform(0.1, 0.6)
    rattle = loud(air) + 0.35 * loud(band(teeth, 500))
    save('hollow/rattle', take, shape(rattle, [(0, 0), (0.25, 1), (0.75, 0.8), (1, 0)]), 0.5)

    save('hollow/step', take, fit(load(f'steps/forest/{take:02d}', 1.15), 0.5) + 0.6 * fit(load(f'steps/leaves/{take:02d}', 1.2), 0.5), 0.5)

    if take <= 2:
        seconds = 1.6
        voice = loudest(load(f'amb/birds/{(9, 3)[take - 1]:02d}', 1.9), seconds)
        shriek = rough(wander(dice, band(voice, 200, 4000), 0.08, 7), 4)
        shriek += 0.9 * rough(fit(load('howl', 0.8)[6000:], seconds), 4)
        shriek += 0.6 * rough(fit(load('move/gasp', 0.95), seconds), 2.5)
        shriek *= flutter(dice, len(shriek), 34, 0.6, 0.6)
        save('hollow/shriek', take, tail(dice, shape(shriek, [(0, 0.3), (0.06, 1), (0.5, 0.9), (1, 0)]), 0.7, 0.25), 0.9)


def house(dice, take):
    """What they do to a building: a door hammered on or slammed, knocking inside the walls, a lamp put out, a whisper behind you."""
    bang = hit(dice, dice.uniform(2.0, 2.5), 74) + 0.35 * fit(load(f'amb/creak/{1 + take % 3:02d}', 0.8), 0.7)
    save('house/bang', take, tail(dice, bang, 0.5, 0.22), 0.9)

    knock = np.zeros(int(2.4 * RATE))
    now = 0.05
    for _ in range(dice.integers(2, 5)):
        rap = hit(dice, dice.uniform(1.25, 1.4), 130) * dice.uniform(0.5, 1)
        start = int(now * RATE)
        room = min(len(rap), len(knock) - start)
        knock[start:start + room] += rap[:room]
        now += dice.uniform(0.26, 0.62)
    save('house/knock', take, tail(dice, band(knock, 60, 1700), 0.5, 0.3), 0.6)

    whisper = fit(load('move/gasp', dice.uniform(0.8, 1.0))[::-1], 2.2)
    whisper += fit(np.roll(load('move/breath', 0.9), take * 9000), 2.2)
    whisper = band(whisper, 900, 5200) * flutter(dice, len(whisper), 6.5, 0.95, 0.8)
    save('house/whisper', take, tail(dice, shape(whisper, [(0, 0), (0.2, 1), (0.8, 0.7), (1, 0)]), 0.5, 0.3), 0.4)

    # The door flies shut, bounces once, and what hangs on it rattles.
    slam = np.zeros(int(1.1 * RATE))
    for start, strength in ((0, 1.0), (dice.uniform(0.09, 0.13), 0.35)):
        blow = hit(dice, dice.uniform(1.5, 1.8), 62) + 0.5 * thump(int(0.7 * RATE), 95, 40, 3000, 2600)
        at = int(start * RATE)
        slam[at:at + len(blow)] += strength * blow
    for _ in range(5):
        tick = load(f'steps/wood/{dice.integers(1, 13):02d}', dice.uniform(0.6, 0.8))[:2500]
        at = int(dice.uniform(0.14, 0.6) * RATE)
        slam[at:at + len(tick)] += 0.25 * dice.uniform(0.3, 1) * tick
    save('house/slam', take, tail(dice, slam, 0.9, 0.3), 0.95)

    # A flame pinched out: one soft breath, then the wick ticking as it cools.
    puff = band(noise(dice, int(0.8 * RATE)), 160, dice.uniform(1700, 2300))
    puff = shape(puff, [(0, 0), (0.03, 1), (0.16, 0.35), (0.45, 0.06), (1, 0)])
    for _ in range(3):
        tick = load(f'steps/gravel/{dice.integers(1, 6):02d}', 0.45)[:700]
        at = int(dice.uniform(0.25, 0.7) * RATE)
        puff[at:at + len(tick)] += 0.5 * dice.uniform(0.2, 0.7) * loud(tick)
    save('house/lamp_out', take, tail(dice, puff, 0.35, 0.2), 0.5)


def hit(dice, slow, deep):
    """A fist on old wood."""
    wood = fit(load(f'steps/wood/{dice.integers(1, 13):02d}', slow), 0.7)
    wood += 0.6 * fit(load(f'move/land_rock/{dice.integers(1, 7):02d}', slow * 0.8), 0.7)
    return loud(wood) + 0.8 * thump(len(wood), deep, deep * 0.55, 5000, 2600)


if __name__ == '__main__':
    for voice in (thornback, stalker, glider, veilcap, hollow, house):
        for take in range(1, 5):
            voice(np.random.default_rng(100 * take + len(voice.__name__)), take)
    print('voices written')
