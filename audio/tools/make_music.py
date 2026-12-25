"""Makes the game's music (audio/music/) and its scares (audio/scares/). world/score.gd decides when you hear them.

It is hardly music: long low notes that you notice when they stop. Howls, creaking trunks and thunder from the game's own
recordings are stretched until a howl is a choir and a creak is a bowed string; horns, drums and glass are built from
nothing. One tune holds it together, three long notes for the lighthouse that flashes three times: D, F, C sharp. It
only finds its way home (D, F sharp, A) when you live to see the morning.

Loops are written on a ring: whatever runs over the end comes in again at the beginning, so you never hear where they
start.

Run it from the game folder:  python audio/tools/make_music.py [name ...]     (needs numpy, scipy and ffmpeg)
"""
import os
import re
import subprocess
import sys

import numpy as np

import make_voices as kit

RATE = kit.RATE = 44100   # the voices are made at a lower rate
D1, D2, D3, D4 = 36.71, 73.42, 146.83, 293.66
SEMITONE = 2 ** (1 / 12)
THREE_FLASHES = [1.0, SEMITONE ** 3, SEMITONE ** -1]   # D, F, C sharp
HOME = [1.0, SEMITONE ** 4, SEMITONE ** 7]             # D, F sharp, A


def save(name, sound, loudness, quality=5):
    """Writes audio/<name>.ogg at `loudness` (LUFS), without ever running over."""
    sound = np.atleast_2d(sound).astype('<f4')
    heard = subprocess.run(['ffmpeg', '-hide_banner', '-nostats', '-f', 'f32le', '-ar', str(RATE), '-ac', str(len(sound)), '-i', '-', '-af', 'ebur128=framelog=quiet', '-f', 'null', '-'],
                           input=sound.T.tobytes(), capture_output=True, check=True)
    now = float(re.findall(r'I:\s+(-?[\d.]+) LUFS', heard.stderr.decode())[-1])
    sound = sound * 10 ** ((loudness - now) / 20)
    sound = np.where(np.abs(sound) > 0.6, np.sign(sound) * (0.6 + 0.3 * np.tanh((np.abs(sound) - 0.6) / 0.3)), sound)
    file = kit.write(name, sound, quality)
    print(f'{name:18} {sound.shape[1] / RATE:5.1f} s  {os.path.getsize(file) / 1024:5.0f} KB')


# ---- working on the ring (a sound is two rows of samples: left ear, right ear) ---------------------

def ring(seconds):
    return np.zeros((2, int(seconds * RATE)))


def put(on, sound, at, strength=1.0, side=0.0):
    """Lays a sound onto the ring `at` seconds in. `side` is -1 for the left ear, 1 for the right."""
    sound = np.atleast_2d(sound)
    place = (int(at * RATE) + np.arange(sound.shape[1])) % on.shape[1]
    turn = (side + 1) * np.pi / 4
    for ear, share in enumerate((np.cos(turn), np.sin(turn))):
        np.add.at(on[ear], place, sound[ear % len(sound)] * strength * share * 1.41)


def between(sound, low, high):
    """Keeps what lies between two pitches (Hz)."""
    pitches = np.maximum(np.fft.rfftfreq(sound.shape[-1], 1 / RATE), 0.1)
    keep = 1 / np.sqrt((1 + (low / pitches) ** 4) * (1 + (pitches / high) ** 4))
    return np.fft.irfft(np.fft.rfft(sound) * keep, sound.shape[-1])


def level(length, points):
    """Loudness over the ring from (time 0..1, loudness) points. It ends where it began."""
    times, levels = zip(*points)
    return np.interp(np.linspace(0, 1, length, endpoint=False), times, levels, period=1)


def even(sound, strength=1.0):
    return sound * strength / (sound.std() + 1e-9)


def hall(dice, sound, seconds, dark, wet):
    """The room it is played in, `seconds` until the echo has died."""
    length = sound.shape[-1]
    time = np.arange(min(length, int(seconds * 1.1 * RATE))) / RATE
    room = between(dice.normal(size=(2, len(time))) * 10 ** (-3 * time / seconds), 60, dark)
    echo = np.fft.irfft(np.fft.rfft(sound) * np.fft.rfft(room, length), length)
    return sound + even(echo, wet * sound.std())


# ---- the instruments -------------------------------------------------------------------------------

def smear(dice, sound, length, grain=0.45):
    """Stretches a recording to the length of the ring by keeping its pitches and shuffling everything else."""
    steps = int(length / (grain * RATE / 2))
    hop = length // steps
    size = hop * 2
    sound = np.pad(sound, (0, max(0, size + 1 - len(sound))))
    look, glue = np.hanning(size), np.sin(np.pi * (np.arange(size) + 0.5) / size)
    out = np.zeros((2, length))
    for step in range(steps):
        start = int((len(sound) - size) * step / steps)
        pitches = np.abs(np.fft.rfft(sound[start:start + size] * look))
        place = (step * hop + np.arange(size)) % length
        for ear in out:
            ear[place] += np.fft.irfft(pitches * np.exp(2j * np.pi * dice.random(len(pitches))), size) * glue
    return even(out)


def bowed(dice, length, notes, shaky):
    """Long notes from [(pitch, how strong)]. The shakier the bow (in Hz), the faster they shiver."""
    pitches = np.fft.rfftfreq(length, 1 / RATE)
    out = np.zeros((2, length))
    for ear in range(2):
        chord = np.zeros(len(pitches), complex)
        for pitch, strong in notes:
            near = slice(*np.searchsorted(pitches, [pitch - 5 * shaky, pitch + 5 * shaky]))
            bell = np.exp(-0.5 * ((pitches[near] - pitch) / shaky) ** 2)
            chord[near] += strong * bell / np.sqrt((bell ** 2).sum()) * (dice.normal(size=len(bell)) + 1j * dice.normal(size=len(bell)))
        out[ear] = np.fft.irfft(chord, length)
    return even(out)


def string(pitch, strong=1.0, voices=8, dull=1.1):
    """One string for bowed(): its note and the ones that ring along with it."""
    return [(pitch * k * (1 + 0.0004 * k * k), strong / k ** dull) for k in range(1, voices + 1)]


def climb(dice, length, low, octaves):
    """A note that rises and rises and never gets anywhere: as it fades out at the top, it comes in again at the bottom."""
    way = np.arange(length * octaves) / length
    drift = np.interp(way, np.linspace(0, octaves, octaves * 120), dice.normal(0, 0.003, octaves * 120))
    phase = 2 * np.pi * np.cumsum(low * 2 ** way * (1 + drift)) / RATE
    tone = (np.sin(phase) + 0.4 * np.sin(2 * phase + 1) + 0.25 * np.sin(3 * phase + 2)) * np.sin(np.pi * way / octaves) ** 2
    return tone.reshape(octaves, length).sum(0)


def horn(dice, pitch, seconds):
    """A foghorn a long way off. It slides up into its note, and it is worn out."""
    time = np.arange(int(seconds * RATE)) / RATE
    slide = 1 - 0.03 * np.exp(-time * 5) - 0.02 * np.clip((time - seconds + 0.7) / 0.7, 0, 1) ** 2
    phase = 2 * np.pi * np.cumsum(pitch * slide * (1 + 0.0015 * np.sin(2 * np.pi * 4.3 * time))) / RATE
    air = np.clip(time / 0.45, 0, 1) * np.clip((seconds - time) / 0.6, 0, 1)
    out = sum(np.sin(k * phase + dice.uniform(0, 6)) * air ** (0.7 + 0.22 * k) / k for k in range(1, 15))
    return np.tanh(1.6 * out * (1 + 0.12 * kit.band(dice.normal(size=len(time)), 20, 400))) * air


def glass(dice, pitch, seconds):
    """A wet finger round the rim of a glass."""
    time = np.arange(int(seconds * RATE)) / RATE
    out = np.zeros(len(time))
    for times, strong, dies in ((1, 1, 1.0), (1.003, 0.7, 1.1), (2.76, 0.12, 2.5), (5.4, 0.04, 5.0)):
        out += strong * np.sin(2 * np.pi * pitch * times * time + dice.uniform(0, 6)) * np.exp(-time * 3.5 * dies / seconds)
    return out * np.clip(time / 0.12, 0, 1) * np.clip((seconds - time) / 0.5, 0, 1)


def drum(dice, pitch, seconds, slack=1.6):
    """A big slack skin: the blow, then the pitch dropping away."""
    time = np.arange(int(seconds * RATE)) / RATE
    body = np.sin(2 * np.pi * np.cumsum(pitch * (1 + slack * np.exp(-time * 24))) / RATE) * np.exp(-time * 5.5 / seconds)
    blow = kit.band(dice.normal(size=len(time)), 90, 750) * np.exp(-time * 45)
    return kit.loud(np.tanh(1.8 * body) + 1.1 * blow) * np.clip((seconds - time) / 0.03, 0, 1)


def scrape(dice, pitch, seconds, bright=0.8):
    """One short, hard stroke on a low string."""
    time = np.arange(int(seconds * RATE)) / RATE
    out = sum(np.sin(2 * np.pi * pitch * k * time + dice.uniform(0, 6)) / k ** bright for k in range(1, 22))
    grit = 1 + 0.7 * kit.loud(kit.band(dice.normal(size=len(time)), 15, 160))
    return kit.loud(np.tanh(0.9 * out * grit)) * np.clip(time / 0.012, 0, 1) * np.exp(-time * 2.2 / seconds) * np.clip((seconds - time) / 0.03, 0, 1)


def wood(dice, slow):
    """A plank dropped in a big empty place."""
    return kit.loud(kit.load(f'steps/wood/{dice.integers(1, 13):02d}', slow))


# ---- the loops -------------------------------------------------------------------------------------

def night(dice):
    """Alone in the dark. Mostly something you feel; a choir that may only be the wind; the tune, very far away."""
    out = ring(84)
    length = out.shape[1]
    low = bowed(dice, length, [(D1, 1), (D1 * 1.5, 0.3), (D2, 0.55), (D2 * SEMITONE, 0.12), (D3, 0.1)], 0.11)
    out += low * level(length, [(0, 0.55), (0.2, 1), (0.42, 0.6), (0.7, 0.95), (0.85, 0.7)])
    choir = between(smear(dice, kit.load('lowlight_howl', 1.7), length), 110, 620)
    out += even(choir, 0.5) * level(length, [(0, 0.1), (0.16, 1), (0.3, 0.15), (0.55, 0.05), (0.72, 0.85), (0.86, 0.1)])
    thin = bowed(dice, length, [(D4 * 4, 1), (D4 * 4 * SEMITONE, 0.8), (D4 * 6, 0.4)], 2.2)
    out += even(thin, 0.035) * level(length, [(0, 0), (0.3, 0.1), (0.45, 1), (0.58, 0)])
    for start in (24, 63):
        for k, step in enumerate(THREE_FLASHES):
            put(out, glass(dice, D4 * step, 6), start + 4.6 * k, 0.14, (-0.4, 0.1, 0.5)[k])
    save('music/night', hall(dice, out, 7, 1500, 0.6), -22)


def near(dice):
    """Something has noticed you. A chord that keeps rising, and trunks creaking like ropes."""
    out = ring(56)
    length = out.shape[1]
    for ear in range(2):
        for pitch in (40, 40 * SEMITONE, 40 * SEMITONE ** 6):
            out[ear] += climb(dice, length, pitch, 7)
    out = even(between(out, 110, 2600)) * np.array([kit.flutter(dice, length, 6.5, 0.5) for _ in range(2)])
    out += even(bowed(dice, length, string(D2 * SEMITONE, 1, 10) + string(D2, 1, 10), 0.8), 0.55)
    creaks = ring(56)
    for at in np.arange(3, 54, 6.4) + dice.uniform(-1.8, 1.8, 8):
        creak = kit.load(f'amb/creak/{dice.integers(1, 4):02d}', dice.uniform(2.2, 4.2))
        put(creaks, kit.shape(kit.loud(creak), [(0, 0), (0.15, 1), (0.8, 0.7), (1, 0)]), at, dice.uniform(0.4, 1), dice.uniform(-0.8, 0.8))
    out += even(creaks, 0.6)
    save('music/near', hall(dice, out, 3.5, 2200, 0.5), -21)


def hunt(dice):
    """It is after you. Seven beats to the bar, so it always comes one too soon."""
    beat, bars = 0.205, 20
    out = ring(beat * 7 * bars)
    length = out.shape[1]
    drums, strings = ring(length / RATE), ring(length / RATE)
    for bar in range(bars):
        start = bar * 7 * beat
        holds_its_breath = bar % 5 == 4 and bar != bars - 1
        for eighth, strong in enumerate((1, 0, 0.6, 0, 0.85, 0.25, 0.5)):
            now = start + eighth * beat + dice.normal(0, 0.004)
            if bar == bars - 1:
                strong = 0.45 + 0.09 * eighth
            if strong > 0 and (eighth == 0 or not holds_its_breath) and dice.random() < 0.6 + strong:
                put(drums, drum(dice, 46 if eighth == 0 else dice.uniform(56, 66), 0.75), now, strong, dice.uniform(-0.25, 0.25))
                put(drums, wood(dice, dice.uniform(2.0, 2.8)), now, 0.4 * strong, dice.uniform(-0.7, 0.7))
            if not holds_its_breath or eighth < 2:
                pitch = D2 * (1, 1, 1, 1, SEMITONE, 1, SEMITONE ** -1)[eighth] * (2 if bar % 10 > 6 else 1)
                put(strings, scrape(dice, pitch, beat * 0.95), now, (1, 0.45, 0.7, 0.45, 0.95, 0.5, 0.7)[eighth], -0.3)
                put(strings, scrape(dice, pitch * 1.004, beat * 0.9), now + 0.011, 0.6, 0.35)
    out += even(drums) + even(between(strings, 50, 1900), 0.62)
    high = sum(climb(dice, length, pitch, 6)[None, :] for pitch in (110, 110 * SEMITONE, 110 * SEMITONE ** 2, 110 * SEMITONE ** 6))
    out += even(between(high, 500, 4200), 0.2) * kit.flutter(dice, length, 9, 0.7)
    brass = np.tanh(2.2 * bowed(dice, length, string(D2, 1, 12, 0.8) + string(D2 * SEMITONE, 0.9, 12, 0.8) + string(D2 * SEMITONE ** 6, 0.6, 9, 0.8), 1.1))
    out += even(brass, 0.55) * level(length, [(0, 1), (0.12, 0.05), (0.42, 0.1), (0.5, 1), (0.62, 0.05), (0.88, 0.1), (0.98, 0.9)])
    save('music/hunt', hall(dice, out, 1.6, 1800, 0.35), -17)


def under(dice):
    """Below ground: the mine and the nest. Metal, water, and a room that is bigger than your light."""
    out = ring(72)
    length = out.shape[1]
    out += bowed(dice, length, [(32.7, 1), (49, 0.35), (65.4, 0.5), (69.3, 0.2), (98.6, 0.12)], 0.13) * level(length, [(0, 0.8), (0.3, 1), (0.6, 0.6)])
    plate = bowed(dice, length, [(151, 1), (243, 0.7), (397, 0.5), (522, 0.35), (811, 0.2), (1304, 0.08)], 0.5)
    out += even(plate, 0.3) * level(length, [(0, 0.1), (0.2, 1), (0.36, 0.1), (0.64, 0.8), (0.8, 0.05)])
    stone = between(smear(dice, kit.load('amb/thunder/02', 1.4), length), 60, 420)
    out += even(stone, 0.35) * level(length, [(0, 1), (0.25, 0.2), (0.5, 0.9), (0.75, 0.2)])
    struck = ring(72)
    for at in (7, 19.5, 31, 46, 58.5):
        clang = kit.loud(kit.load(f'actions/metal/{dice.integers(1, 5):02d}', dice.uniform(3.0, 5.0)))
        put(struck, clang, at + dice.uniform(-2, 2), dice.uniform(0.25, 0.9), dice.uniform(-0.8, 0.8))
    out += hall(dice, even(between(struck, 60, 2400), 0.25), 8, 1400, 1.5)
    save('music/under', hall(dice, out, 6, 900, 0.4), -23)


def signal(dice):
    """The lamp is burning and everything on the island is coming. The tune at last, on a horn; once it nearly gets home."""
    bar, bars = 3.0, 20
    out = ring(bar * bars)
    length = out.shape[1]
    out += even(bowed(dice, length, string(D1, 1, 8, 0.9) + string(D2, 0.8, 8), 0.5)) * 0.8
    drums, horns = ring(bar * bars), ring(bar * bars)
    for k in range(bars):
        for at, strong in ((0, 1), (0.375, 0.45), (0.75, 0.7), (0.875, 0.35)):
            put(drums, drum(dice, 44 if at == 0 else 58, 1.1), (k + at) * bar, strong * (0.6 if k % 10 < 2 else 1), dice.uniform(-0.2, 0.2))
        for eighth in range(8):
            put(drums, scrape(dice, D2 * (SEMITONE if eighth == 6 else 1), 0.3), k * bar + eighth * bar / 8, (0.35, 0.18)[eighth % 2], (-0.4, 0.4)[eighth % 2])
    for first, tune, high in ((2, THREE_FLASHES, 1), (6, THREE_FLASHES, 1), (10, HOME, 2), (14, THREE_FLASHES, 2)):
        for k, step in enumerate(tune):
            put(horns, horn(dice, D2 * high * step, bar * (1.9 if k == 2 else 1.02)), (first + k) * bar, 1.0, -0.15)
            put(horns, horn(dice, D2 * high * step * (1.5 if tune is HOME else 2), bar * (1.8 if k == 2 else 1.0)), (first + k) * bar + 0.05, 0.35, 0.4)
    out += even(drums, 1.1) + even(between(horns, 60, 1700), 0.95)
    save('music/signal', hall(dice, out, 3.2, 1700, 0.45), -18)


# ---- heard once ------------------------------------------------------------------------------------

def quiet_end(sound, fade_in, fade_out):
    """Not a loop: it comes out of silence and goes back into it."""
    length = sound.shape[-1]
    time = np.arange(length) / RATE
    return sound * np.clip(time / fade_in, 0, 1) * np.clip((length / RATE - time) / fade_out, 0, 1) ** 1.5


def dusk(dice):
    """The light goes. The horn of a lighthouse that has been dark for years."""
    out = ring(26)
    for k, step in enumerate(THREE_FLASHES):
        put(out, horn(dice, D2 * step, 3.4), 1.0 + 4.7 * k, 1.0, -0.2)
        put(out, horn(dice, D1 * step, 3.4), 1.05 + 4.7 * k, 0.6, 0.2)
    out = between(out, 40, 480)
    length = out.shape[1]
    out += even(bowed(dice, length, [(D1, 1), (D2 * SEMITONE, 0.3), (D4 * 4, 0.02)], 0.2), 0.5 * out.std())
    save('music/dusk', quiet_end(hall(dice, out, 9, 800, 1.1), 0.5, 7), -22)


def dawn(dice):
    """You lived. The tune comes home."""
    out = ring(28)
    length = out.shape[1]
    warm = string(D2, 1, 6) + string(D3, 0.8, 5) + string(D3 * HOME[1], 0.45, 4) + string(D3 * HOME[2], 0.6, 4) + string(D4 * SEMITONE ** 14, 0.12, 2)
    out += bowed(dice, length, warm, 0.6) * level(length, [(0, 0), (0.35, 1), (0.7, 0.7), (0.99, 0)])
    for k, step in enumerate(HOME):
        put(out, glass(dice, D4 * step, 9), 5 + 3.4 * k, 1.1, (-0.4, 0.4, 0)[k])
    save('music/dawn', quiet_end(hall(dice, between(out, 60, 2600), 6, 2400, 0.8), 2, 7), -22)


# ---- the scares (each is called once a take) ---------------------------------------------------------

def shriek(dice, pitches, seconds, falls, dies):
    """Many strings struck at once, none of them in tune, sagging as they die."""
    time = np.arange(int(seconds * RATE)) / RATE
    sag = 2 ** (-falls * (time / seconds) ** 0.6)
    out = np.zeros((2, len(time)))
    for ear in out:
        for pitch in pitches:
            pitch *= dice.uniform(0.985, 1.015)
            shiver = 1 + 0.008 * np.sin(2 * np.pi * dice.uniform(7, 11) * time + dice.uniform(0, 6))
            phase = 2 * np.pi * np.cumsum(pitch * sag * shiver) / RATE
            ear += np.sin(phase) + 0.5 * np.sin(2 * phase + 1) + 0.3 * np.sin(3 * phase)
    grit = 1 + 0.5 * kit.loud(kit.band(dice.normal(size=len(time)), 30, 300))
    return np.tanh(even(out) * grit) * np.exp(-time * dies / seconds) * np.clip(time / 0.006, 0, 1)


def blow(dice, seconds):
    """The thump under a scare: a drum and a slammed door, slowed down."""
    out = ring(seconds)
    put(out, drum(dice, 34, min(seconds, 1.7), 1.4), 0, 1.0)
    put(out, kit.fit(kit.loud(kit.load(f'creatures/house/slam/{dice.integers(1, 5):02d}', 1.7)), seconds), 0, 0.55)
    return out


def seen(dice, take):
    """A creature has found you: the air sucked in, then the blow."""
    out = ring(3.4)
    chord = np.array([523, 554, 740, 784, 1109, 1480]) * dice.uniform(0.92, 1.06)
    crash = shriek(dice, chord, 2.2, 0.25, 4)
    gasp = crash[:, :int(0.6 * RATE)][:, ::-1] * np.linspace(0, 1, int(0.6 * RATE)) ** 3
    put(out, gasp, 0, 0.45)
    put(out, crash, 0.6, 0.5)
    put(out, blow(dice, 2.6), 0.6, 1.0)
    save(f'scares/seen/{take:02d}', quiet_end(hall(dice, out, 2.6, 1600, 0.45), 0.02, 0.8), -15, 4)


def there(dice, take):
    """You turn round, and it is standing there."""
    out = ring(2.2)
    chord = np.array([1175, 1245, 1661, 1760, 2349, 2637]) * dice.uniform(0.9, 1.08)
    put(out, shriek(dice, chord, 1.1, dice.uniform(0.2, 0.5), 4.5), 0.01, 0.6)
    put(out, blow(dice, 1.4), 0, 0.9)
    save(f'scares/there/{take:02d}', quiet_end(hall(dice, out, 1.8, 2600, 0.35), 0.002, 0.7), -14, 4)


def lost(dice, take):
    """It has lost you. The chord sinks, and you can breathe."""
    seconds = 6.5
    time = np.arange(int(seconds * RATE)) / RATE
    out = np.zeros((2, len(time)))
    for pitch in (D3, D3 * SEMITONE, D3 * SEMITONE ** dice.integers(6, 8)):
        for ear in out:
            phase = 2 * np.pi * np.cumsum(pitch * dice.uniform(0.997, 1.003) * 2 ** (-0.17 * time / seconds)) / RATE
            ear += sum(np.sin(k * phase + dice.uniform(0, 6)) * np.exp(-time * 0.45 * k) / k for k in range(1, 8))
    sigh = kit.fit(kit.shape(kit.loud(kit.breath(dice, 2.2, 2.4)), [(0, 0), (0.3, 1), (1, 0)]), seconds)
    out = even(out) + even(kit.band(sigh, 150, 1800), 0.3)
    save(f'scares/lost/{take:02d}', quiet_end(hall(dice, out, 5, 900, 0.8), 0.35, 4), -23, 4)


def forest(dice, take):
    """Out in the trees: a branch snaps, something heavy goes down, old iron groans. There is nothing there. Probably."""
    snap = np.zeros(int(2.6 * RATE))
    now = 0.05
    for strong in (1, *dice.uniform(0.1, 0.5, dice.integers(1, 4))):
        crack = wood(dice, dice.uniform(0.35, 0.55))
        snap[int(now * RATE):][:len(crack)] += crack[:len(snap) - int(now * RATE)] * strong
        now += dice.uniform(0.05, 0.3)
    save(f'scares/snap/{take:02d}', hall(dice, kit.band(snap, 200, 3200)[None, :], 1.8, 1500, 0.5)[0], -22, 4)

    down = np.zeros(int(4.5 * RATE))
    for at in np.sort(dice.uniform(0.1, 1.1, 7)):
        crack = wood(dice, dice.uniform(0.6, 1.1)) * dice.uniform(0.15, 0.5)
        down[int(at * RATE):][:len(crack)] += crack
    leaves = kit.fit(kit.loud(kit.load(f'move/bush/{dice.integers(1, 7):02d}', 2.4)), 2.2)
    down[int(0.5 * RATE):][:len(leaves)] += 0.35 * leaves
    thud = drum(dice, dice.uniform(38, 46), 1.2)
    down[int(1.35 * RATE):][:len(thud)] += thud
    save(f'scares/fall/{take:02d}', hall(dice, kit.band(down, 40, 1500)[None, :], 2.6, 700, 0.6)[0], -21, 4)

    groan = kit.fit(kit.wander(dice, kit.load(f'amb/creak/{1 + take % 3:02d}', dice.uniform(3.6, 5.2)), 0.05, 1.5), 6.5)
    iron = sum(kit.band(groan, pitch * 0.96, pitch * 1.04) * strong for pitch, strong in ((131, 1), (212, 0.8), (347, 0.6), (561, 0.4)))
    groan = kit.shape(even(kit.band(groan, 60, 700)) + 1.6 * even(iron), [(0, 0), (0.12, 1), (0.6, 0.8), (1, 0)])
    save(f'scares/groan/{take:02d}', hall(dice, groan[None, :], 4, 800, 0.7)[0], -23, 4)


LOOPS = [night, near, hunt, under, signal, dusk, dawn]
SCARES = [seen, there, lost, forest]

if __name__ == '__main__':
    wanted = sys.argv[1:]
    for number, make in enumerate(LOOPS + SCARES):
        if wanted and make.__name__ not in wanted:
            continue
        if make in LOOPS:
            make(np.random.default_rng(7000 + number))
        else:
            for take in range(1, 5):
                make(np.random.default_rng(8000 + number * 10 + take), take)
