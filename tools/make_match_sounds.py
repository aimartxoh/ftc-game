"""Make the "match stopped" foghorn from scratch (the user's reference recording has no foghorn).
The other match sounds are cut from that recording with tools/cut_match_sounds.sh.

    python3 tools/make_match_sounds.py assets/audio
"""

import os
import sys
import wave

import numpy as np

SR = 44100
RNG = np.random.default_rng(7)


def t_axis(seconds):
    return np.arange(int(seconds * SR)) / SR


def envelope(n, attack, release, sustain=1.0):
    env = np.full(n, sustain)
    a = min(int(attack * SR), n)
    r = min(int(release * SR), n - a)
    env[:a] = np.linspace(0, sustain, a)
    if r > 0:
        env[n - r:] = np.linspace(sustain, 0, r) * env[n - r]
    return env


def fft_filter(x, low=None, high=None):
    spec = np.fft.rfft(x)
    freqs = np.fft.rfftfreq(len(x), 1 / SR)
    gain = np.ones_like(freqs)
    if low:
        gain *= 1 / np.sqrt(1 + (low / np.maximum(freqs, 1)) ** 4)
    if high:
        gain *= 1 / np.sqrt(1 + (freqs / high) ** 4)
    return np.fft.irfft(spec * gain, len(x))


def reverb(x, seconds=1.2, mix=0.22):
    n = int(seconds * SR)
    ir = RNG.standard_normal(n) * np.exp(-np.arange(n) / (SR * seconds / 6))
    ir = fft_filter(ir, high=5000)
    ir /= np.sqrt(np.sum(ir**2))
    wet = np.zeros(len(x) + n)
    conv = np.fft.irfft(np.fft.rfft(x, len(x) + n) * np.fft.rfft(ir, len(x) + n), len(x) + n)
    wet[:] = conv
    out = np.zeros(len(x) + n)
    out[: len(x)] += x
    return out * (1 - mix) + wet * mix


def normalize(x, peak=0.89):
    return x / max(np.max(np.abs(x)), 1e-9) * peak


# --- Instruments ------------------------------------------------------------------------


def foghorn(seconds):
    t = t_axis(seconds)
    f = np.where(t < seconds * 0.7, 98.0, 98.0 - 22.0 * (t - seconds * 0.7) / (seconds * 0.3))
    phase = 2 * np.pi * np.cumsum(f) / SR
    saw = 2 * ((phase / (2 * np.pi)) % 1.0) - 1
    tone = fft_filter(saw + 0.5 * np.sin(phase), high=700)
    return np.tanh(tone * 2.0) * envelope(len(t), 0.25, 0.5)


# --- Cues ------------------------------------------------------------------------------


def fog_horn():
    return normalize(reverb(foghorn(3.0), 1.5, 0.2))


def save(path, x):
    fade = int(0.02 * SR)
    x = x.copy()
    x[:fade] *= np.linspace(0, 1, fade)
    x[-fade:] *= np.linspace(1, 0, fade)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((np.clip(x, -1, 1) * 32767).astype(np.int16).tobytes())
    print(os.path.basename(path), f"{len(x) / SR:.2f} s")


def main():
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    save(os.path.join(out, "match_stopped_foghorn.wav"), fog_horn())


if __name__ == "__main__":
    main()
