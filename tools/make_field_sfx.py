"""Field sound effects, synthesized from scratch (no recordings, no license needed).

  ref_whistle      ~0.9 s  referee pea whistle, two blasts ("fwi-fwiiit") when a foul is called.
  robot_crunch_1..3 ~0.6 s  hard robot hit that breaks a part: thud, aluminum ring, plastic crack.

    python3 tools/make_field_sfx.py /tmp/sfx
    for f in /tmp/sfx_*.wav; do ffmpeg -y -i $f -c:a libvorbis -q:a 5 assets/audio/$(basename ${f%.wav} | sed 's/^sfx_//').ogg; done
"""

import sys
import wave

import numpy as np

SR = 44100
RNG = np.random.default_rng(1215)


def write(path, x, peak=0.89):
    x = x / (np.max(np.abs(x)) + 1e-9) * peak
    with wave.open(path, "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(SR)
        f.writeframes((x * 32767).astype(np.int16).tobytes())


def bandpass(x, center, width):
    spec = np.fft.rfft(x)
    freqs = np.fft.rfftfreq(len(x), 1 / SR)
    spec *= 1.0 / (1.0 + ((freqs - center) / width) ** 2)
    return np.fft.irfft(spec, len(x))


def blast(seconds, pitch, rise=0.0):
    """One whistle blast: a near-pure tone with the 'pea' rattle (fast irregular AM) and breath."""
    n = int(seconds * SR)
    t = np.arange(n) / SR
    # The pea spins at ~35-45 Hz and modulates both loudness and pitch a little.
    pea_rate = 38 + 6 * np.sin(2 * np.pi * 1.3 * t)
    pea = np.sin(2 * np.pi * np.cumsum(pea_rate) / SR)
    f0 = pitch * (1 + rise * np.minimum(t / 0.08, 1.0)) * (1 + 0.018 * pea)
    phase = 2 * np.pi * np.cumsum(f0) / SR
    tone = np.sin(phase) + 0.12 * np.sin(2 * phase) + 0.04 * np.sin(3 * phase)
    am = 0.72 + 0.28 * (0.5 + 0.5 * pea)
    breath = bandpass(RNG.standard_normal(n), pitch, 900) * 0.18
    env = np.minimum(t / 0.012, 1.0) * np.minimum((seconds - t) / 0.03, 1.0)
    return (tone * am + breath) * env


def room(x, seconds=0.9, decay=0.25, wet=0.25):
    n = int(seconds * SR)
    ir = RNG.standard_normal(n) * np.exp(-np.arange(n) / (decay * SR))
    ir[: int(0.02 * SR)] = 0
    size = len(x) + n
    y = np.fft.irfft(np.fft.rfft(x, size) * np.fft.rfft(ir, size), size)
    out = np.zeros(len(x) + n)
    out[: len(x)] += (1 - wet) * x / np.max(np.abs(x))
    out += wet * y / np.max(np.abs(y))
    return out


def make_whistle(path):
    short = blast(0.16, 2950, rise=0.02)
    long = blast(0.5, 3050, rise=0.03)
    gap = np.zeros(int(0.07 * SR))
    write(path, room(np.concatenate([short, gap, long])))


def make_crunch(path, seed):
    rng = np.random.default_rng(seed)
    n = int(0.65 * SR)
    t = np.arange(n) / SR
    # Thud: low body hit of two 12 kg robots.
    thud = np.sin(2 * np.pi * (rng.uniform(70, 95) * t)) * np.exp(-t / 0.05)
    thud += bandpass(rng.standard_normal(n), 180, 120) * np.exp(-t / 0.03) * 0.8
    # Aluminum channel ringing: inharmonic modes, the higher ones die faster.
    ring = np.zeros(n)
    base = rng.uniform(700, 1000)
    for ratio, level, decay in [(1.0, 1.0, 0.22), (2.76, 0.7, 0.14), (5.4, 0.5, 0.09), (8.9, 0.3, 0.05)]:
        f = base * ratio * rng.uniform(0.97, 1.03)
        ring += level * np.sin(2 * np.pi * f * t + rng.uniform(0, 6.3)) * np.exp(-t / decay)
    # Plastic/part snapping: a few sharp clicks right after the hit.
    crack = np.zeros(n)
    for k in range(rng.integers(3, 7)):
        at = int(rng.uniform(0.01, 0.09) * SR)
        m = int(0.006 * SR)
        click = rng.standard_normal(m) * np.exp(-np.arange(m) / (0.0012 * SR))
        crack[at:at + m] += bandpass(click, rng.uniform(2500, 5000), 1500) * rng.uniform(0.5, 1.0)
    # A loose screw or piece rattling on the floor.
    rattle = np.zeros(n)
    at = rng.uniform(0.18, 0.26)
    for k in range(5):
        i = int((at + k * 0.045 * (0.8 ** k)) * SR)
        m = int(0.02 * SR)
        if i + m < n:
            rattle[i:i + m] += np.sin(2 * np.pi * rng.uniform(3000, 4200) * np.arange(m) / SR) * \
                np.exp(-np.arange(m) / (0.004 * SR)) * 0.35 * (0.7 ** k)
    x = 1.0 * thud + 0.45 * ring + 0.6 * crack + rattle
    write(path, room(x, seconds=0.7, decay=0.18, wet=0.22))


if __name__ == "__main__":
    prefix = sys.argv[1]
    make_whistle(prefix + "_ref_whistle.wav")
    for k in range(1, 4):
        make_crunch(prefix + "_robot_crunch_%d.wav" % k, 40 + k)
