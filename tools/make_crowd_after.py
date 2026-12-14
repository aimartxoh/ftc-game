"""Crowd after a match, synthesized from scratch (no recordings, no license needed).

Three files:
  crowd_roar    ~5 s  the stands erupt at the final buzzer: shouts, applause, whistles.
  crowd_chant   ~9 s  a team cheer ("porra"): the stands shout "¡VA-MOS!" in unison on the beat,
                       with the classic clap pattern (clap, clap, clap-clap-clap) in between.
  crowd_chatter ~20 s a gym full of people talking (mid-match bed and after the match); seamless loop.
  crowd_pop_1..3 ~2.5 s short cheers when an alliance scores during the match (3 variants).
  crowd_chant_short ~4 s two bars of "¡VA-MOS!" with claps, for the middle of the match.

    python3 tools/make_crowd_after.py /tmp/crowd
    for f in roar chant chatter; do
      ffmpeg -y -i /tmp/crowd_$f.wav -c:a libvorbis -q:a 4 assets/audio/crowd_$f.ogg
    done
"""

import sys
import wave

import numpy as np

SR = 44100
RNG = np.random.default_rng(1214)

# Formants (Hz, bandwidth Hz).
VOWELS = {
    "oo": [(320, 80), (800, 100), (2400, 150)],
    "oh": [(500, 80), (900, 100), (2450, 150)],
    "eh": [(530, 90), (1850, 120), (2500, 150)],
    "ah": [(750, 90), (1200, 110), (2600, 160)],
    "ee": [(280, 70), (2250, 140), (2900, 170)],
}


def formant_gain(freq, vowel):
    gain = np.full_like(freq, 0.02)
    for center, width in VOWELS[vowel]:
        gain += 1.0 / (1.0 + ((freq - center) / width) ** 2)
    return gain


def sing(f0, vowel, harsh=0.7):
    """A voiced sound with pitch track f0 (Hz per sample) and a vowel color."""
    phase = 2 * np.pi * np.cumsum(f0) / SR
    out = np.zeros(len(f0))
    for h in range(1, 30):
        if (f0 * h).mean() > 5200:
            break
        out += formant_gain(f0 * h, vowel) * np.sin(h * phase) / h**harsh
    return out


def hiss(n, center=6500, width=2500):
    """An 's' sound: band-passed noise."""
    spec = np.fft.rfft(RNG.standard_normal(n))
    freqs = np.fft.rfftfreq(n, 1 / SR)
    spec *= 1.0 / (1.0 + ((freqs - center) / width) ** 2)
    return np.fft.irfft(spec, n)


def clap_bank(count=16):
    bank = []
    for _ in range(count):
        n = int(RNG.uniform(0.012, 0.03) * SR)
        burst = RNG.standard_normal(n) * np.exp(-np.arange(n) / (RNG.uniform(0.003, 0.007) * SR))
        spec = np.fft.rfft(burst)
        freqs = np.fft.rfftfreq(n, 1 / SR)
        spec *= 1.0 / (1.0 + ((freqs - RNG.uniform(1000, 2500)) / 900) ** 2)
        bank.append(np.fft.irfft(spec, n))
    return bank


def add_at(out, sound, t, gain=1.0):
    i = int(t * SR)
    if i >= len(out) or i + len(sound) <= 0:
        return
    j = min(i + len(sound), len(out))
    out[max(i, 0):j] += sound[max(0, -i): j - i] * gain


def reverb(x, seconds=1.2, wet=0.35, decay=0.3):
    n = int(seconds * SR)
    ir = RNG.standard_normal(n) * np.exp(-np.arange(n) / (decay * SR))
    ir[0] = 0.0
    size = len(x) + n
    y = np.fft.irfft(np.fft.rfft(x, size) * np.fft.rfft(ir, size), size)[: len(x)]
    y /= np.max(np.abs(y)) + 1e-9
    return (1 - wet) * x / (np.max(np.abs(x)) + 1e-9) + wet * y


def room_bed(n):
    """Low murmur of a big room (pink-ish noise)."""
    bed = np.fft.irfft(np.fft.rfft(RNG.standard_normal(n)) / np.maximum(np.fft.rfftfreq(n, 1 / SR), 150) ** 0.6, n)
    return bed / (np.max(np.abs(bed)) + 1e-9)


def normalize(x, peak=1.0):
    return x * peak / (np.max(np.abs(x)) + 1e-9)


def pan_mix(sources, n):
    left, right = np.zeros(n), np.zeros(n)
    for sound in sources:
        pan = RNG.uniform(0.1, 0.9)
        left += sound * np.sqrt(1 - pan)
        right += sound * np.sqrt(pan)
    return left, right


def write(path, left, right, peak=0.89, fade_in=0.02, fade_out=0.3):
    stereo = np.stack([left, right], axis=1)
    stereo *= peak / np.max(np.abs(stereo))
    a, b = int(fade_in * SR), int(fade_out * SR)
    if a:
        stereo[:a] *= np.linspace(0, 1, a)[:, None]
    if b:
        stereo[-b:] *= np.linspace(1, 0, b)[:, None]
    with wave.open(path, "wb") as f:
        f.setnchannels(2)
        f.setsampwidth(2)
        f.setframerate(SR)
        f.writeframes((stereo * 32767).astype(np.int16).tobytes())


def shouter(n, start_range, length_range):
    """One fan yelling "woo"/"yeah" a couple of times."""
    out = np.zeros(n)
    base = RNG.uniform(115, 190) if RNG.random() < 0.55 else RNG.uniform(200, 330)
    for _ in range(RNG.integers(1, 4)):
        start = RNG.uniform(*start_range)
        length = RNG.uniform(*length_range)
        m = int(length * SR)
        t = np.arange(m) / SR
        u = t / length
        f0 = base * (1 + RNG.uniform(0.25, 0.6) * np.sin(np.pi * np.clip(u * 1.2, 0, 1)))
        f0 *= 1 + 0.015 * np.sin(2 * np.pi * RNG.uniform(4.5, 6.5) * t)
        add_at(out, sing(f0, RNG.choice(["oo", "eh", "ah"])) * np.sin(np.pi * u) ** 0.6, start, RNG.uniform(0.4, 1))
    return out


def applause(n, start, stop, people, bank):
    out = np.zeros(n)
    for _ in range(people):
        rate = RNG.uniform(3.5, 5.5)
        t = start + RNG.uniform(0, 0.4)
        end = stop - RNG.uniform(0, 1.0)
        gain = RNG.uniform(0.3, 1.0)
        while t < end:
            add_at(out, bank[RNG.integers(len(bank))], t, gain * RNG.uniform(0.6, 1))
            t += (1 / rate) * RNG.uniform(0.85, 1.15)
    return out


def whistle(n, start):
    out = np.zeros(n)
    length = RNG.uniform(0.5, 1.0)
    t = np.arange(int(length * SR)) / SR
    f = RNG.uniform(2100, 2900) * (1 + 0.12 * np.sin(np.pi * t / length)) + 25 * np.sin(2 * np.pi * 7 * t)
    tone = np.sin(2 * np.pi * np.cumsum(f) / SR) + 0.05 * RNG.standard_normal(len(t))
    add_at(out, tone * np.sin(np.pi * t / length) ** 0.4, start, 0.35)
    return out


def make_roar(path):
    seconds = 5.5
    n = int(seconds * SR)
    t = np.arange(n) / SR
    bank = clap_bank()
    env = np.clip(t / 0.25, 0, 1) ** 1.3 * np.where(t < 2.6, 1.0, np.exp(-(t - 2.6) / 1.1))
    voices = pan_mix([shouter(n, (0.0, 2.6), (0.6, 1.8)) for _ in range(80)], n)
    claps = (applause(n, 0.1, 4.8, 40, bank), applause(n, 0.1, 4.8, 40, bank))
    whistles = sum(whistle(n, RNG.uniform(0.2, 2.5)) for _ in range(5))
    bed = room_bed(n)
    out = []
    for side in range(2):
        layer = 0.62 * normalize(voices[side]) + 0.45 * normalize(claps[side]) + 0.2 * whistles + 0.12 * bed
        out.append(reverb(layer * env))
    write(path, *out)


def make_pop(path, seed):
    """A short burst: a few dozen fans yell and clap for ~2 s, then it fades."""
    global RNG
    RNG = np.random.default_rng(seed)
    seconds = 2.6
    n = int(seconds * SR)
    t = np.arange(n) / SR
    bank = clap_bank()
    env = np.clip(t / 0.08, 0, 1) * np.where(t < 0.9, 1.0, np.exp(-(t - 0.9) / 0.6))
    voices = pan_mix([shouter(n, (0.0, 0.5), (0.4, 1.1)) for _ in range(45)], n)
    claps = (applause(n, 0.05, 2.0, 20, bank), applause(n, 0.05, 2.0, 20, bank))
    out = []
    for side in range(2):
        layer = 0.7 * normalize(voices[side]) + 0.4 * normalize(claps[side])
        out.append(reverb(layer * env, wet=0.3))
    write(path, *out, fade_out=0.4)


def make_chant(path, bars=4):
    """"¡VA-MOS!" on beats 1-2, then claps on 3, 4 and 4-and... repeated `bars` times at 126 bpm."""
    bpm = 126.0
    beat = 60.0 / bpm
    lead_in = 0.3
    seconds = lead_in + bars * 4 * beat + 1.2
    n = int(seconds * SR)
    bank = clap_bank(24)
    singers = []
    for _ in range(55):
        voice = np.zeros(n)
        base = RNG.uniform(105, 170) if RNG.random() < 0.6 else RNG.uniform(190, 300)
        late = RNG.uniform(-0.03, 0.05)  # nobody is exactly on the beat
        for bar in range(bars):
            t0 = lead_in + bar * 4 * beat + late
            # "VA": short, stressed, pitch falls a little; "MOS": longer, falls more, ends in a hiss.
            for syl, (start, length, vowel, fall) in enumerate([(0.0, 0.26, "ah", 0.1), (beat, 0.42, "oh", 0.25)]):
                m = int(length * SR)
                u = np.arange(m) / m
                f0 = base * (1.25 - fall * u) * (1 + 0.01 * RNG.standard_normal())
                sound = sing(f0, vowel, harsh=0.6) * (np.clip(u / 0.08, 0, 1) * np.clip((1 - u) / 0.25, 0, 1))
                if syl == 0:
                    # "v": a short buzzy onset before the vowel.
                    onset = hiss(int(0.04 * SR), 3500, 2500) * np.linspace(0.2, 0.6, int(0.04 * SR))
                    add_at(voice, onset, t0 + start - 0.035, 0.5)
                add_at(voice, sound, t0 + start, RNG.uniform(0.6, 1.0))
                if syl == 1:
                    s_len = int(0.16 * SR)
                    add_at(voice, hiss(s_len) * np.linspace(1, 0, s_len), t0 + start + length - 0.04, 0.35)
        singers.append(voice)
    voices = pan_mix(singers, n)
    claps = []
    for _ in range(2):
        out = np.zeros(n)
        for _person in range(35):
            gain = RNG.uniform(0.4, 1.0)
            late = RNG.uniform(-0.02, 0.03)
            for bar in range(bars):
                t0 = lead_in + bar * 4 * beat + late
                for hit in (2 * beat, 3 * beat, 3.5 * beat):
                    add_at(out, bank[RNG.integers(len(bank))], t0 + hit + RNG.normal(0, 0.008), gain)
        claps.append(out)
    # A few fans shouting over the end.
    tail = pan_mix([shouter(n, (seconds - 1.6, seconds - 1.0), (0.5, 1.0)) for _ in range(30)], n)
    bed = room_bed(n)
    t = np.arange(n) / SR
    env = np.clip(t / 0.15, 0, 1)
    out = []
    for side in range(2):
        layer = 0.7 * normalize(voices[side]) + 0.55 * normalize(claps[side]) + 0.25 * normalize(tail[side])
        out.append(reverb((layer + 0.1 * bed) * env, wet=0.3))
    write(path, *out)


def _one_pole_lowpass(x, cutoff):
    """Gentle 6 dB/oct low-pass (vectorized via FFT)."""
    spec = np.fft.rfft(x)
    freqs = np.fft.rfftfreq(len(x), 1 / SR)
    spec /= np.sqrt(1.0 + (freqs / cutoff) ** 2)
    return np.fft.irfft(spec, len(x))


def _speech_envelope(freqs, vowel, size):
    """Formant envelope of a vowel; `size` scales formants (smaller = child/woman, bigger = man)."""
    gain = np.full_like(freqs, 0.015)
    for center, width in VOWELS[vowel]:
        c = center * size
        gain += 1.0 / (1.0 + ((freqs - c) / (width * 1.6)) ** 2)
    return gain


def _glottal_train(m, f0, jitter):
    """Glottal pulses with a natural spectral tilt; each period jitters a little (no steady buzz)."""
    out = np.zeros(m)
    i = 0.0
    while i < m:
        out[int(i)] = 1.0 + RNG.normal(0, 0.12)  # shimmer
        period = SR / (f0[min(int(i), m - 1)] * (1 + RNG.normal(0, jitter)))
        i += max(period, 20)
    # Two gentle low-passes = about -12 dB/oct, like a real glottal source.
    out = _one_pole_lowpass(_one_pole_lowpass(out, 220), 900)
    return out


def talker(n, loudness):
    """Someone talking a few meters away in a gym: syllables at speech rate, intonation,
    breathy voice, consonant noise. Built to blur into a murmur, not to be understood.
    (The old version used steady sine harmonics per syllable: in a crowd it buzzed like flies.)"""
    out = np.zeros(n)
    male = RNG.random() < 0.55
    base = RNG.uniform(95, 140) if male else RNG.uniform(175, 250)
    size = RNG.uniform(0.92, 1.0) if male else RNG.uniform(1.08, 1.2)
    breathy = RNG.uniform(0.15, 0.4)
    t = RNG.uniform(0, 2.0)
    while t < n / SR:
        phrase = RNG.integers(4, 14)
        declination = np.linspace(1.12, 0.9, phrase)
        for k in range(phrase):
            length = RNG.uniform(0.11, 0.26)
            m = int(length * SR)
            u = np.arange(m) / m
            f0 = base * declination[k] * (1 + RNG.uniform(-0.06, 0.1) + 0.05 * np.sin(np.pi * u))
            source = _glottal_train(m, f0, 0.035) + breathy * RNG.standard_normal(m) * 0.06
            freqs = np.fft.rfftfreq(m, 1 / SR)
            voiced = np.fft.irfft(np.fft.rfft(source) * _speech_envelope(freqs, RNG.choice(list(VOWELS)), size), m)
            env = np.minimum(u / 0.12, 1.0) * np.minimum((1 - u) / 0.35, 1.0)
            add_at(out, voiced * env, t, RNG.uniform(0.5, 1.0) * (1.15 - 0.3 * k / phrase))
            if RNG.random() < 0.35:
                # Consonant at the start of the syllable (s, sh, t, k): short noise burst.
                c = int(RNG.uniform(0.025, 0.07) * SR)
                burst = hiss(c, RNG.uniform(2500, 6000), 1500) * np.hanning(c)
                add_at(out, burst, t - c / SR * 0.5, 0.05)
            t += length + RNG.uniform(0.0, 0.04)
        if RNG.random() < 0.1:
            # A short laugh: breathy "ha" pulses.
            for k in range(RNG.integers(2, 5)):
                m = int(0.12 * SR)
                f0 = np.full(m, base * 1.3 * (1 - 0.05 * k))
                src = _glottal_train(m, f0, 0.04) * 0.6 + RNG.standard_normal(m) * 0.05
                freqs = np.fft.rfftfreq(m, 1 / SR)
                ha = np.fft.irfft(np.fft.rfft(src) * _speech_envelope(freqs, "ah", size), m)
                add_at(out, ha * np.hanning(m), t, 0.8)
                t += 0.17
        t += RNG.uniform(0.35, 2.2)
    return out / (np.max(np.abs(out)) + 1e-9) * loudness


def babble_noise(n):
    """Speech-shaped noise with slow syllable-rate swells: the 'wash' of a far crowd."""
    freqs = np.fft.rfftfreq(n, 1 / SR)
    shape = 1.0 / (1.0 + (freqs / 500.0) ** 2) ** 0.7 * (freqs > 90)
    noise = np.fft.irfft(np.fft.rfft(RNG.standard_normal(n)) * shape, n)
    swell = np.zeros(n)
    for _ in range(12):
        rate = RNG.uniform(0.15, 0.6)
        swell += np.sin(2 * np.pi * rate * np.arange(n) / SR + RNG.uniform(0, 6.3))
    swell = 1.0 + 0.12 * swell / 12
    return normalize(noise * swell)


def hall_reverb(x, seed, seconds=2.6, decay=0.75, wet=0.55):
    """Big gym: 30 ms pre-delay, dark tail (high frequencies die first)."""
    rng = np.random.default_rng(seed)
    n = int(seconds * SR)
    ir = rng.standard_normal(n) * np.exp(-np.arange(n) / (decay * SR / 6.9))
    ir = _one_pole_lowpass(ir, 2200)
    ir[: int(0.03 * SR)] = 0.0
    size = len(x) + n
    y = np.fft.irfft(np.fft.rfft(x, size) * np.fft.rfft(ir, size), size)
    # Wrap the tail onto the start so the loop has reverb already playing at 0 s.
    tail = y[len(x):]
    y = y[: len(x)]
    y[: len(tail)] += tail
    return (1 - wet) * normalize(x) + wet * normalize(y)


def make_chatter(path):
    """Gym full of people talking (mid-match bed and after the match). Seamless 20 s loop."""
    seconds = 20.0
    fade = 1.5  # cross-fade so the loop has no seam
    n = int((seconds + fade) * SR)
    # Near people (a few, can almost be heard) + many far people (just murmur).
    near = [talker(n, RNG.uniform(0.5, 1.0)) for _ in range(10)]
    far = [_one_pole_lowpass(talker(n, RNG.uniform(0.3, 0.8)), 1800) for _ in range(90)]
    near_l, near_r = pan_mix(near, n)
    far_l, far_r = pan_mix(far, n)
    bank = clap_bank()
    claps = (applause(n, 0.0, 2.0, 5, bank), applause(n, 0.0, 2.0, 5, bank))
    wash = (babble_noise(n), babble_noise(n))
    loop_len = int(seconds * SR)
    f = int(fade * SR)
    ramp = np.linspace(0, 1, f)
    out = []
    for side, (nv, fv) in enumerate([(near_l, far_l), (near_r, far_r)]):
        dry = 0.35 * normalize(nv) + 0.6 * normalize(fv) + 0.22 * wash[side] + 0.06 * normalize(claps[side])
        # Room: no rumble below 100 Hz, softened top (people are meters away).
        spec = np.fft.rfft(dry)
        freqs = np.fft.rfftfreq(len(dry), 1 / SR)
        spec *= (freqs > 100) / np.sqrt(1.0 + (freqs / 4500.0) ** 4)
        dry = np.fft.irfft(spec, len(dry))
        layer = hall_reverb(dry, 31 + side)
        looped = layer[:loop_len].copy()
        looped[:f] = looped[:f] * ramp + layer[loop_len:loop_len + f] * (1 - ramp)
        out.append(looped)
    write(path, *out, peak=0.6, fade_in=0, fade_out=0)


if __name__ == "__main__":
    prefix = sys.argv[1]
    make_roar(prefix + "_roar.wav")
    make_chant(prefix + "_chant.wav")
    make_chatter(prefix + "_chatter.wav")
    for k in range(1, 4):
        make_pop(prefix + "_pop_%d.wav" % k, 900 + k)
    RNG = np.random.default_rng(77)
    make_chant(prefix + "_chant_short.wav", bars=2)
