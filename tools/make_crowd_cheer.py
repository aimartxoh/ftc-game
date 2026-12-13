"""Crowd cheering for the winner announcement, synthesized from scratch (no recordings, no license).

Layers: ~70 voices yelling "woo"/"yeah" (additive harmonics shaped by vowel formants, with pitch
glides), ~45 people clapping, a few finger whistles, and a gym-like reverb. Stereo, ~7 s.

    python3 tools/make_crowd_cheer.py /tmp/crowd_cheer.wav
    ffmpeg -y -i /tmp/crowd_cheer.wav -c:a libvorbis -q:a 5 assets/audio/crowd_cheer.ogg
"""

import sys
import wave

import numpy as np

SR = 44100
SECONDS = 7.0
N = int(SECONDS * SR)
RNG = np.random.default_rng(2026)
T = np.arange(N) / SR

# Formants (Hz, bandwidth Hz) of the vowels people shout: "oo" (woo), "eh" (yeah), "ah".
VOWELS = {
    "oo": [(320, 80), (800, 100), (2400, 150)],
    "eh": [(530, 90), (1850, 120), (2500, 150)],
    "ah": [(750, 90), (1200, 110), (2600, 160)],
}


def formant_gain(freq, vowel):
    gain = np.full_like(freq, 0.02)
    for center, width in VOWELS[vowel]:
        gain += 1.0 / (1.0 + ((freq - center) / width) ** 2)
    return gain


def crowd_envelope():
    """Swells in fast at the announcement, holds, then dies away."""
    env = np.clip(T / 0.35, 0, 1) ** 1.5
    env *= np.where(T < 3.6, 1.0, np.exp(-(T - 3.6) / 1.3))
    return env


def voice():
    """One person yelling: a few overlapping shouts with a rising-then-falling pitch."""
    out = np.zeros(N)
    base = RNG.uniform(115, 190) if RNG.random() < 0.55 else RNG.uniform(200, 330)
    for _ in range(RNG.integers(1, 4)):
        start = RNG.uniform(0.0, 4.2)
        length = RNG.uniform(0.6, 1.9)
        a, b = int(start * SR), min(int((start + length) * SR), N)
        if b - a < 2000:
            continue
        t = np.arange(b - a) / SR
        u = t / length
        glide = 1.0 + RNG.uniform(0.25, 0.6) * np.sin(np.pi * np.clip(u * 1.2, 0, 1))  # "wooOOOoo"
        vib = 1.0 + 0.015 * np.sin(2 * np.pi * RNG.uniform(4.5, 6.5) * t)
        f0 = base * glide * vib
        phase = 2 * np.pi * np.cumsum(f0) / SR
        vowel = RNG.choice(list(VOWELS))
        shout = np.zeros(b - a)
        for h in range(1, 28):
            fh = f0 * h
            if fh.mean() > 5000:
                break
            # Harsh shouting voice: harmonics fall slowly.
            shout += formant_gain(fh, vowel) * np.sin(h * phase) / h**0.7
        shape = np.sin(np.pi * u) ** 0.6
        out[a:b] += shout * shape * RNG.uniform(0.4, 1.0)
    return out


def claps():
    out = np.zeros(N)
    variants = []
    for _ in range(16):
        n = int(RNG.uniform(0.012, 0.03) * SR)
        burst = RNG.standard_normal(n) * np.exp(-np.arange(n) / (RNG.uniform(0.003, 0.007) * SR))
        spec = np.fft.rfft(burst)
        freqs = np.fft.rfftfreq(n, 1 / SR)
        center = RNG.uniform(1000, 2500)
        spec *= 1.0 / (1.0 + ((freqs - center) / 900) ** 2)
        variants.append(np.fft.irfft(spec, n))
    for _ in range(45):
        rate = RNG.uniform(3.5, 5.5)
        t = RNG.uniform(0.15, 0.5)
        stop = RNG.uniform(4.5, 6.8)
        gain = RNG.uniform(0.3, 1.0)
        while t < stop:
            v = variants[RNG.integers(len(variants))]
            i = int(t * SR)
            j = min(i + len(v), N)
            out[i:j] += v[: j - i] * gain * RNG.uniform(0.6, 1.0)
            t += (1.0 / rate) * RNG.uniform(0.85, 1.15)
    return out


def whistles():
    out = np.zeros(N)
    for _ in range(4):
        start = RNG.uniform(0.3, 3.0)
        length = RNG.uniform(0.5, 1.1)
        a, b = int(start * SR), min(int((start + length) * SR), N)
        t = np.arange(b - a) / SR
        f = RNG.uniform(2100, 2900) * (1 + 0.12 * np.sin(np.pi * t / length)) + 25 * np.sin(2 * np.pi * 7 * t)
        tone = np.sin(2 * np.pi * np.cumsum(f) / SR) + 0.05 * RNG.standard_normal(len(t))
        out[a:b] += tone * np.sin(np.pi * t / length) ** 0.4 * 0.35
    return out


def reverb(x, seconds=1.1, wet=0.35):
    n = int(seconds * SR)
    ir = RNG.standard_normal(n) * np.exp(-np.arange(n) / (0.28 * SR))
    ir[0] = 0.0
    size = len(x) + n
    y = np.fft.irfft(np.fft.rfft(x, size) * np.fft.rfft(ir, size), size)[: len(x)]
    y /= np.max(np.abs(y)) + 1e-9
    return (1 - wet) * x / (np.max(np.abs(x)) + 1e-9) + wet * y


def main(path):
    left = np.zeros(N)
    right = np.zeros(N)
    for _ in range(70):
        v = voice()
        pan = RNG.uniform(0.15, 0.85)
        left += v * np.sqrt(1 - pan)
        right += v * np.sqrt(pan)
    c_left, c_right = claps(), claps()
    w = whistles()
    env = crowd_envelope()
    mix = []
    for voices, clap in ((left, c_left), (right, c_right)):
        voices = voices / (np.max(np.abs(voices)) + 1e-9)
        clap = clap / (np.max(np.abs(clap)) + 1e-9)
        # A soft noise bed fills the gaps between voices (breath and chatter of a big room).
        bed = np.fft.irfft(np.fft.rfft(RNG.standard_normal(N)) / np.maximum(np.fft.rfftfreq(N, 1 / SR), 200) ** 0.5, N)
        bed /= np.max(np.abs(bed)) + 1e-9
        layer = (0.62 * voices + 0.42 * clap + 0.22 * w + 0.12 * bed) * env
        mix.append(reverb(layer))
    stereo = np.stack(mix, axis=1)
    stereo *= 0.89 / np.max(np.abs(stereo))
    fade = int(0.25 * SR)
    stereo[-fade:] *= np.linspace(1, 0, fade)[:, None]
    data = (stereo * 32767).astype(np.int16)
    with wave.open(path, "wb") as f:
        f.setnchannels(2)
        f.setsampwidth(2)
        f.setframerate(SR)
        f.writeframes(data.tobytes())


if __name__ == "__main__":
    main(sys.argv[1])
