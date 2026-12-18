"""Cut the crowd recordings the user supplied (art_source/audio/, Pixabay and Mixkit) into the game's sounds.

  crowd_murmur.ogg       seamless ~20 s loop: people talking, before the match and after it
  crowd_cheer_loop.ogg   seamless ~14 s loop: cheering crowd under the match (level flattened)
  crowd_swell.ogg        ~7 s burst of cheering for the crowd surges during teleop
  crowd_roar.ogg         ~19 s roar that dies down, after the final buzzer
  crowd_cheer.ogg        ~8 s cheer when the winner is announced
  crowd_pop_1..3.ogg     ~3 s short cheers when someone scores
  venue_lobby.ogg        seamless ~42 s loop: busy hall with dishes and chatter (pit and programming)
  crowd_ovation.ogg      ~6 s ovation for big achievements (an ascent, an award, advancing)
  crowd_clapping.ogg     ~16 s applause for everyone after each match (both alliances, win or lose)

    python3 tools/cut_crowd_recordings.py art_source/audio assets/audio

Needs ffmpeg. Murmur is mono; its right channel is the same recording shifted half a loop, so the
stereo field feels wide without inventing anything.
"""

import os
import subprocess
import sys
import tempfile
import wave

import numpy as np

SR = 44100
MURMUR = "jarasnat-crowd-noise-284490.mp3"
CHEERS_LONG = "storegraphic-crowd-cheers-314919.mp3"
CHEERS_SHORT = "storegraphic-crowd-cheers-sound-493596.mp3"
LOBBY = "mixkit-hotel-lobby-with-dining-area-ambience-453.wav"
OVATION = "mixkit-small-crowd-ovation-437.wav"
CLAPPING = "mixkit-small-young-crowd-clapping-3036.wav"


def load(path, speed=1.0):
    """Decode to stereo float at SR. `speed` > 1 plays faster and higher (a different-sounding crowd)."""
    with tempfile.TemporaryDirectory() as tmp:
        out = os.path.join(tmp, "x.wav")
        rate = int(SR / speed)
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", path, "-ac", "2", "-ar", str(rate), out],
                       check=True)
        with wave.open(out) as f:
            x = np.frombuffer(f.readframes(f.getnframes()), np.int16).reshape(-1, 2) / 32768.0
    return x.astype(np.float64)


def cut(x, start, end):
    return x[int(start * SR):int(end * SR)].copy()


def fades(x, fade_in=0.02, fade_out=0.0):
    n = len(x)
    a = int(fade_in * SR)
    if a:
        x[:a] *= np.linspace(0, 1, a)[:, None]
    b = int(fade_out * SR)
    if b:
        x[n - b:] *= np.linspace(1, 0, b)[:, None] ** 1.5
    return x


def seamless(x, overlap):
    """Loop with no seam: the tail is cross-faded (equal power) into the head."""
    o = int(overlap * SR)
    body = x[:-o].copy()
    t = np.linspace(0, 1, o)[:, None]
    body[:o] = body[:o] * np.sin(t * np.pi / 2) + x[-o:] * np.cos(t * np.pi / 2)
    return body


def flatten(x, window=1.5, limit=3.0):
    """Even out a recording that swells and dies so it can loop as a steady bed."""
    mono = np.mean(x, axis=1)
    w = int(window * SR)
    power = np.convolve(mono ** 2, np.ones(w) / w, mode="same")
    rms = np.sqrt(power + 1e-12)
    gain = np.clip(np.median(rms) / rms, 1 / limit, limit)
    return x * gain[:, None]


def rms_db(x):
    return 20 * np.log10(np.sqrt(np.mean(x ** 2)) + 1e-12)


def level(x, rms_target_db, peak_max=0.95):
    x = x * 10 ** ((rms_target_db - rms_db(x)) / 20)
    peak = np.max(np.abs(x))
    return x * (peak_max / peak) if peak > peak_max else x


def save(x, out_dir, name):
    path = os.path.join(out_dir, name)
    with tempfile.TemporaryDirectory() as tmp:
        tmp_wav = os.path.join(tmp, "x.wav")
        with wave.open(tmp_wav, "wb") as f:
            f.setnchannels(2)
            f.setsampwidth(2)
            f.setframerate(SR)
            f.writeframes((np.clip(x, -1, 1) * 32767).astype(np.int16).tobytes())
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", tmp_wav, "-c:a", "libvorbis", "-q:a", "5", path],
                       check=True)
    print("%-22s %5.1f s  rms %5.1f dB" % (name, len(x) / SR, rms_db(x)))


def main(src, out_dir):
    murmur = load(os.path.join(src, MURMUR))
    long_cheer = load(os.path.join(src, CHEERS_LONG))
    short_cheer = load(os.path.join(src, CHEERS_SHORT))

    # Murmur: whole recording as a loop; the right channel plays the other half (wide, uncorrelated).
    loop = seamless(murmur, 1.5)
    loop[:, 1] = np.roll(loop[:, 0], len(loop) // 2)
    save(level(loop, -20.0), out_dir, "crowd_murmur.ogg")

    # Cheering bed: the sustained part of the long cheer, evened out and looped.
    bed = flatten(cut(long_cheer, 2.6, 18.6))
    save(level(seamless(bed, 2.0), -20.0), out_dir, "crowd_cheer_loop.ogg")

    # Surges and roar: the long cheer's burst, short or whole.
    save(level(fades(cut(long_cheer, 1.1, 8.6), 0.05, 2.5), -16.0), out_dir, "crowd_swell.ogg")
    save(level(fades(cut(long_cheer, 1.0, 20.5), 0.03, 4.0), -16.0), out_dir, "crowd_roar.ogg")

    # Winner announcement: the short cheer, whole.
    save(level(fades(cut(short_cheer, 0.0, 8.0), 0.01, 2.0), -14.0), out_dir, "crowd_cheer.ogg")

    # Scoring pops: three different short cheers (the 2nd is the short one played a bit faster).
    pops = [
        fades(cut(short_cheer, 0.25, 3.4), 0.02, 1.4),
        fades(cut(load(os.path.join(src, CHEERS_SHORT), speed=1.07), 0.2, 3.1), 0.02, 1.3),
        fades(cut(long_cheer, 1.25, 4.4), 0.03, 1.4),
    ]
    for k, pop in enumerate(pops, 1):
        save(level(pop, -14.0), out_dir, "crowd_pop_%d.ogg" % k)

    # Mixkit: the lobby (skip its quiet first 2 s), the ovation and the applause.
    lobby = load(os.path.join(src, LOBBY))
    save(level(seamless(cut(lobby, 2.0, 46.9), 2.0), -24.0), out_dir, "venue_lobby.ogg")
    save(level(fades(load(os.path.join(src, OVATION)), 0.01, 1.2), -15.0), out_dir, "crowd_ovation.ogg")
    save(level(fades(cut(load(os.path.join(src, CLAPPING)), 0.0, 15.0), 0.01, 3.0), -17.0), out_dir,
         "crowd_clapping.ogg")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
