"""Make the match sounds from scratch (no recordings): charge, buzzers, bells, whistle, foghorn
and the announcer line. Timing follows the user's cue list and a reference match timer.

    pip install --break-system-packages kokoro-onnx  # only for espeakng-loader (espeak-ng library)
    python3 tools/make_match_sounds.py assets/audio

The announcer uses espeak-ng (robotic). To use a real voice, record the line and replace
announcer_en.wav / announcer_es.wav keeping the timing: phrase from 0.0 s, "3" at 4.0 s,
"2" at 5.0 s, "1" at 6.0 s (the clip starts 7 s before teleop).
"""

import ctypes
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


def place(track, clip, at):
    start = int(at * SR)
    end = min(len(track), start + len(clip))
    track[start:end] += clip[: end - start]


# --- Instruments ------------------------------------------------------------------------


def brass(freq, seconds, loud=1.0):
    t = t_axis(seconds)
    vib = 1 + 0.004 * np.sin(2 * np.pi * 5.5 * t) * np.clip(t * 4, 0, 1)
    phase = 2 * np.pi * freq * np.cumsum(vib) / SR
    bright = np.clip(t / 0.06, 0, 1) * 0.6 + 0.4
    tone = sum(np.sin(k * phase) * (1 / k**0.7) * bright ** (k * 0.25) for k in range(1, 14))
    tone += 0.02 * RNG.standard_normal(len(t))
    return tone * envelope(len(t), 0.025, min(0.08, seconds * 0.4)) * loud


def timpani(freq, seconds):
    t = t_axis(seconds)
    body = np.sin(2 * np.pi * freq * t * (1 + 0.02 * np.exp(-t * 20))) * np.exp(-t * 3.5)
    hit = fft_filter(RNG.standard_normal(len(t)), high=1200) * np.exp(-t * 40) * 0.4
    return (body + hit) * envelope(len(t), 0.002, 0.1)


def buzzer(seconds):
    t = t_axis(seconds)
    sq = np.sign(np.sin(2 * np.pi * 180 * t)) + 0.6 * np.sign(np.sin(2 * np.pi * 181.5 * t))
    sq = fft_filter(sq, low=150, high=3500)
    return np.tanh(sq * 1.5) * envelope(len(t), 0.01, 0.03)


def bell(seconds, f0=620.0):
    t = t_axis(seconds)
    ratios = [0.5, 1.0, 1.19, 1.51, 2.0, 2.51, 2.66, 3.01, 4.07]
    amps = [0.35, 1.0, 0.7, 0.45, 0.55, 0.3, 0.25, 0.2, 0.12]
    decays = [1.2, 1.6, 2.2, 2.8, 3.2, 4.5, 5.0, 6.0, 8.0]
    out = sum(a * np.sin(2 * np.pi * f0 * r * t) * np.exp(-t * d) for r, a, d in zip(ratios, amps, decays))
    strike = fft_filter(RNG.standard_normal(len(t)), low=2000) * np.exp(-t * 90) * 0.3
    return (out + strike) * envelope(len(t), 0.002, 0.4)


def whistle(seconds):
    t = t_axis(seconds)
    bend = 1 - 0.03 * np.clip((t - (seconds - 0.35)) / 0.35, 0, 1)
    out = np.zeros(len(t))
    for f, a in ((485.0, 1.0), (606.0, 0.8), (727.0, 0.7)):
        phase = 2 * np.pi * f * np.cumsum(bend) / SR
        out += a * (np.sin(phase) + 0.3 * np.sin(2 * phase) + 0.1 * np.sin(3 * phase))
    breath = fft_filter(RNG.standard_normal(len(t)), low=900, high=3500) * 0.35
    return (out + breath) * envelope(len(t), 0.08, 0.25)


def foghorn(seconds):
    t = t_axis(seconds)
    f = np.where(t < seconds * 0.7, 98.0, 98.0 - 22.0 * (t - seconds * 0.7) / (seconds * 0.3))
    phase = 2 * np.pi * np.cumsum(f) / SR
    saw = 2 * ((phase / (2 * np.pi)) % 1.0) - 1
    tone = fft_filter(saw + 0.5 * np.sin(phase), high=700)
    return np.tanh(tone * 2.0) * envelope(len(t), 0.25, 0.5)


# --- Cues ------------------------------------------------------------------------------


def cavalry_charge():
    """Bugle-style charge (traditional call, public domain melody) played by a brass section."""
    g4, c5, e5, g5 = 392.0, 523.25, 659.25, 783.99
    track = np.zeros(int(4.8 * SR))
    short = 0.15
    phrase = [(g4, 0.0), (c5, 0.18), (e5, 0.36), (g5, 0.54), (e5, 0.78)]
    for start in (0.0, 1.45):
        for f, at in phrase:
            place(track, brass(f, short), start + at)
            place(track, brass(f / 2, short, 0.5), start + at)
        place(track, brass(g5, 0.55), start + 0.96)
        place(track, brass(g5 / 2, 0.55, 0.5), start + 0.96)
    for i in range(10):  # timpani roll into the last chord
        place(track, timpani(98.0, 0.4) * (0.3 + i * 0.05), 2.9 + i * 0.06)
    for f in (c5, e5, g5, c5 / 2):
        place(track, brass(f, 1.2, 0.8), 3.5)
    place(track, timpani(65.4, 1.2), 3.5)
    return normalize(reverb(track, 1.0, 0.18))


def three_buzzers():
    track = np.zeros(int(2.2 * SR))
    for i in range(3):
        place(track, buzzer(0.45), i * 0.62)
    return normalize(track)


def three_bells():
    track = np.zeros(int(3.6 * SR))
    for i in range(3):
        place(track, bell(2.2), i * 0.55)
    return normalize(reverb(track, 0.8, 0.15))


def long_buzzer():
    return normalize(buzzer(3.0))


def train_whistle():
    return normalize(reverb(whistle(2.0), 1.0, 0.2))


def fog_horn():
    return normalize(reverb(foghorn(3.0), 1.5, 0.2))


# --- Announcer (espeak-ng through the library in espeakng-loader) ----------------------


def espeak(text, voice, rate=155, pitch=40):
    import espeakng_loader as loader

    lib = ctypes.cdll.LoadLibrary(loader.get_library_path())
    samples = []
    cb_type = ctypes.CFUNCTYPE(ctypes.c_int, ctypes.POINTER(ctypes.c_short), ctypes.c_int, ctypes.c_void_p)

    def on_audio(wav, n, _events):
        if n > 0:
            samples.extend(wav[:n])
        return 0

    callback = cb_type(on_audio)
    rate_hz = lib.espeak_Initialize(2, 500, loader.get_data_path().encode(), 0)
    lib.espeak_SetSynthCallback(callback)
    lib.espeak_SetVoiceByName(voice.encode())
    lib.espeak_SetParameter(1, rate, 0)
    lib.espeak_SetParameter(3, pitch, 0)
    data = text.encode()
    lib.espeak_Synth(data, len(data) + 1, 0, 0, 0, 0, None, None)
    lib.espeak_Synchronize()
    x = np.array(samples, np.float64) / 32768.0
    # Trim silence and resample to SR.
    keep = np.nonzero(np.abs(x) > 0.01)[0]
    x = x[keep[0]: keep[-1] + 1] if len(keep) else x
    return np.interp(np.arange(0, len(x), rate_hz / SR), np.arange(len(x)), x)


def announcer(phrase, numbers, voice):
    """7 s clip: phrase at 0 s, then the countdown at 4, 5 and 6 s, through a PA system."""
    track = np.zeros(int(7.6 * SR))
    place(track, espeak(phrase, voice), 0.1)
    for i, word in enumerate(numbers):
        place(track, espeak(word, voice, rate=140), 4.0 + i)
    pa = fft_filter(track, low=280, high=3800)
    pa = np.tanh(pa / max(np.max(np.abs(pa)), 1e-9) * 1.6)
    return normalize(reverb(pa, 1.4, 0.25))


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
    save(os.path.join(out, "match_start_charge.wav"), cavalry_charge())
    save(os.path.join(out, "auto_end_buzzers.wav"), three_buzzers())
    save(os.path.join(out, "teleop_start_bells.wav"), three_bells())
    save(os.path.join(out, "endgame_whistle.wav"), train_whistle())
    save(os.path.join(out, "match_end_buzzer.wav"), long_buzzer())
    save(os.path.join(out, "match_stopped_foghorn.wav"), fog_horn())
    save(
        os.path.join(out, "announcer_en.wav"),
        announcer("Drivers, pick up your controllers.", ["Three", "Two", "One"], "en-us+m3"),
    )
    save(
        os.path.join(out, "announcer_es.wav"),
        announcer("Drivers, tomen sus controles.", ["Tres", "Dos", "Uno"], "es-419+m3"),
    )


if __name__ == "__main__":
    main()
