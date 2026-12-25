"""Makes the skiff's outboard motor, audio/amb/motor.wav: an original sound, synthesised here, no recording.

A small two-stroke at a fast idle: 18 firings a second, each a damped low thump with a burst of exhaust noise,
over a mechanical buzz and a rattle that follows the firings. It is a seamless 2 s loop (a whole number of
firings, and each firing's tail wraps round to the start). The game raises its pitch as the motor warms up.
Run from the game folder:  python audio/tools/make_motor.py   (then python audio/tools/compress.py, which needs ffmpeg)
"""
import os
import wave

import numpy as np

RATE = 22050
SECONDS = 2.0
FIRINGS = 36   # 18 a second
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'amb', 'motor.wav')


def band(noise, low, high):
    spectrum = np.fft.rfft(noise)
    freqs = np.fft.rfftfreq(noise.size, 1.0 / RATE)
    spectrum[(freqs < low) | (freqs > high)] = 0.0
    return np.fft.irfft(spectrum, noise.size)


def motor(seed=7):
    rng = np.random.default_rng(seed)
    n = int(RATE * SECONDS)
    t = np.arange(n) / RATE
    out = np.zeros(n)
    pulses = np.zeros(n)
    tail = int(RATE * 0.12)
    k = np.arange(tail) / RATE
    for i in range(FIRINGS):
        at = int((i + rng.uniform(-0.04, 0.04)) * n / FIRINGS) % n
        strength = rng.uniform(0.82, 1.0)
        thump = np.sin(2 * np.pi * rng.uniform(88.0, 102.0) * k) * np.exp(-k / 0.024)
        bark = band(rng.standard_normal(tail), 280.0, 1900.0) * np.exp(-k / 0.011)
        shape = strength * (thump + 0.55 * bark / np.abs(bark).max())
        idx = (at + np.arange(tail)) % n   # the tail wraps round, so the loop has no seam
        out[idx] += shape
        pulses[idx] += strength * np.exp(-k / 0.008)
    buzz = 0.10 * np.sin(2 * np.pi * 72.0 * t) + 0.05 * np.sin(2 * np.pi * 144.0 * t + 0.6)
    rattle = band(rng.standard_normal(n), 2200.0, 6000.0) * pulses
    out += buzz + 0.35 * rattle / np.abs(rattle).max()
    return out / np.abs(out).max() * 0.89   # about -1 dB


if __name__ == '__main__':
    samples = (motor() * 32767).astype('<i2')
    with wave.open(OUT, 'wb') as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(samples.tobytes())
    print('wrote', os.path.normpath(OUT), '%.1f s' % (samples.size / RATE))
