#!/usr/bin/env python3
"""SHOREBREAK SURFERS — procédures audio : une boucle synthwave et les SFX du runner.

Tout est synthétisé avec la bibliothèque standard (math, random, wave), sans
dépendance externe. Le rendu dure une vingtaine de secondes sur un CPU normal.
"""

import math
import os
import random
import struct
import wave

SR = 32000
HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(HERE, "audio")
TAU = math.tau

# ---------------------------------------------------------------- échantillons


def note_buffer(duration, freq, kind="sine", attack=0.004, release=0.18,
                decay=0.0, vibrato=0.0, vib_rate=5.2, glide=None):
    n = max(1, int(duration * SR))
    out = [0.0] * n
    phase = 0.0
    inv_n = 1.0 / n
    a = max(1, int(attack * SR))
    r = max(1, int(release * SR))
    for i in range(n):
        t = i * inv_n
        f = freq
        if glide is not None:
            f = freq * (glide / freq) ** t
        if vibrato:
            f *= 1.0 + vibrato * math.sin(TAU * vib_rate * i / SR)
        phase += TAU * f / SR
        if kind == "sine":
            raw = math.sin(phase)
        elif kind == "tri":
            raw = 2.0 / math.pi * math.asin(math.sin(phase))
        elif kind == "saw":
            raw = 2.0 * (phase / TAU - math.floor(phase / TAU + 0.5))
        else:  # saw adouci, sans repliement trop violent
            raw = (math.sin(phase) + 0.5 * math.sin(2.0 * phase)
                   + 0.33 * math.sin(3.0 * phase) + 0.25 * math.sin(4.0 * phase)
                   + 0.2 * math.sin(5.0 * phase)) * 0.43
        env = 1.0
        if i < a:
            env = i / a
        elif i > n - r:
            env = (n - i) / r
        if decay:
            env *= math.exp(-decay * t)
        out[i] = raw * env * env
    return out


def noise_buffer(duration, attack=0.002, release=0.1, decay=0.0, bright=0.6,
                 seed=7):
    n = max(1, int(duration * SR))
    out = [0.0] * n
    rnd = random.Random(seed)
    a = max(1, int(attack * SR))
    r = max(1, int(release * SR))
    prev = 0.0
    for i in range(n):
        white = rnd.uniform(-1.0, 1.0)
        val = white * (1.0 - bright) + (white - prev) * bright
        prev = white
        env = 1.0
        if i < a:
            env = i / a
        elif i > n - r:
            env = (n - i) / r
        if decay:
            env *= math.exp(-decay * i / SR)
        out[i] = val * env
    return out


def kick_buffer(duration=0.3):
    n = int(duration * SR)
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i / SR
        freq = 42.0 + 140.0 * math.exp(-t * 26.0)
        phase += TAU * freq / SR
        env = math.exp(-t * 8.5)
        out[i] = math.sin(phase) * env + math.sin(phase * 2.0) * env * 0.12
    return out


# ---------------------------------------------------------------- mixage


def add(buffers, signal, at_sec, gain=1.0, pan=0.0, duck=None):
    left, right = buffers
    start = int(at_sec * SR)
    lgain = gain * math.sqrt(0.5 * (1.0 - pan))
    rgain = gain * math.sqrt(0.5 * (1.0 + pan))
    n = len(left)
    for i, value in enumerate(signal):
        j = start + i
        if j >= n:
            break
        if j < 0:
            continue
        if duck is not None:
            value *= duck[j]
        left[j] += value * lgain
        right[j] += value * rgain


# ---------------------------------------------------------------- musique

BPM = 112.0
BEAT = 60.0 / BPM
BEATS = 64
TAIL = int(2.6 * SR)
TOTAL = int(round(BEATS * BEAT * SR))
N = TOTAL + TAIL

CHORDS = [
    ("Am", 110.00, [220.00, 261.63, 329.63]),
    ("F", 87.31, [174.61, 220.00, 261.63]),
    ("C", 130.81, [196.00, 261.63, 329.63]),
    ("G", 98.00, [196.00, 246.94, 293.66]),
]


def build_music():
    left = [0.0] * N
    right = [0.0] * N
    buffers = (left, right)

    # Sidechain : la basse et le pad respirent avec le kick.
    duck = [1.0] * N
    kick_times = []
    for beat in range(8, 40):
        kick_times.append(beat * BEAT)
    for beat in range(48, 64):
        kick_times.append(beat * BEAT)
    for t in kick_times:
        start = int(t * SR)
        for i in range(int(0.26 * SR)):
            j = start + i
            if j >= N:
                break
            duck[j] *= 1.0 - 0.52 * (1.0 - i / (0.26 * SR))

    # Pads : accords larges, nappes de fond.
    for cycle in range(2):
        for chord_index, (_, _, tones) in enumerate(CHORDS):
            start_beat = cycle * 32 + chord_index * 8
            at = start_beat * BEAT
            dur = 8 * BEAT
            for tone_index, freq in enumerate(tones):
                sig = note_buffer(dur, freq, "saw", attack=0.55,
                                  release=1.6, decay=0.06)
                pan = -0.45 + tone_index * 0.45
                add(buffers, sig, at, 0.085, pan, duck)
                octave = note_buffer(dur, freq * 2.0, "tri", attack=0.7,
                                     release=1.8, decay=0.1)
                add(buffers, octave, at, 0.025, -pan, duck)

    # Basse : croches pulsées.
    for cycle in range(2):
        for chord_index, (_, root, _) in enumerate(CHORDS):
            base_beat = cycle * 32 + chord_index * 8
            for step in range(8):
                at = (base_beat + step + 0.5) * BEAT if step % 2 else (base_beat + step) * BEAT
                dur = 0.24 if step % 2 == 0 else 0.15
                sig = note_buffer(dur, root, "sine", attack=0.004,
                                  release=0.08, decay=2.6)
                add(buffers, sig, at, 0.26, 0.0, duck)
                sig2 = note_buffer(dur, root * 2.0, "tri", attack=0.006,
                                   release=0.07, decay=3.4)
                add(buffers, sig2, at, 0.10, 0.0, duck)

    # Arpège : croches doubles, écho ping-pong.
    arp_pattern = [0, 1, 2, 3, 2, 1, 3, 2]
    for cycle in range(2):
        for chord_index, (_, root, tones) in enumerate(CHORDS):
            base_beat = cycle * 32 + chord_index * 8
            voicing = [root * 2.0] + tones + [tones[-1] * 2.0]
            for sixteenth in range(32):
                if 40 <= base_beat + sixteenth * 0.25 < 48 and sixteenth % 4 == 2:
                    pass
                step = sixteenth % 8
                freq = voicing[arp_pattern[step] % len(voicing)]
                at = (base_beat + sixteenth * 0.25) * BEAT
                pan = -0.5 if sixteenth % 2 == 0 else 0.5
                sig = note_buffer(0.13, freq, "tri", attack=0.003,
                                  release=0.09, decay=5.0)
                add(buffers, sig, at, 0.075, pan)
                echo1 = note_buffer(0.12, freq, "tri", attack=0.003,
                                    release=0.1, decay=6.0)
                add(buffers, echo1, at + BEAT * 0.5, 0.026, -pan)
                echo2 = note_buffer(0.1, freq, "tri", attack=0.003,
                                    release=0.08, decay=8.0)
                add(buffers, echo2, at + BEAT * 1.0, 0.011, pan)

    # Nappe de lead dans le breakdown puis au climax.
    lead_events = [
        (40.0, 440.00, 1.5), (41.5, 523.25, 0.5), (42.0, 659.25, 2.0),
        (44.0, 587.33, 1.0), (45.0, 523.25, 1.0), (46.0, 440.00, 1.8),
        (48.0, 659.25, 1.0), (49.0, 880.00, 1.0), (50.0, 783.99, 1.5),
        (52.0, 659.25, 0.75), (52.75, 587.33, 0.75), (53.5, 523.25, 1.5),
        (55.0, 587.33, 1.0), (56.0, 880.00, 1.5), (57.5, 783.99, 0.5),
        (58.0, 659.25, 2.0), (60.0, 587.33, 1.0), (61.0, 523.25, 3.0),
    ]
    for beat, freq, length in lead_events:
        sig = note_buffer(length * BEAT, freq, "saw", attack=0.03,
                          release=0.35, decay=0.8, vibrato=0.006,
                          vib_rate=5.6)
        add(buffers, sig, beat * BEAT, 0.055, 0.0)
        sub = note_buffer(length * BEAT, freq * 0.5, "tri", attack=0.04,
                          release=0.3, decay=1.0)
        add(buffers, sub, beat * BEAT, 0.03, 0.0)

    # Batterie.
    for beat in kick_times:
        add(buffers, kick_buffer(), beat * BEAT, 0.62)
    for beat in range(8, 64):
        if 40 <= beat < 48:
            continue
        bar_beat = beat % 4
        if bar_beat in (1, 3):
            snare = noise_buffer(0.19, attack=0.001, release=0.15,
                                 decay=3.0, bright=0.55, seed=100 + beat)
            add(buffers, snare, beat * BEAT, 0.2)
            tone = note_buffer(0.13, 185.0, "tri", attack=0.001,
                               release=0.1, decay=5.0)
            add(buffers, tone, beat * BEAT, 0.11)
        for half in (0.0, 0.5):
            if 40 <= beat + half < 48:
                continue
            at = (beat + half) * BEAT
            hat = noise_buffer(0.06, attack=0.001, release=0.04,
                               decay=7.0, bright=0.96, seed=200 + beat)
            add(buffers, hat, at, 0.055 if half else 0.08, 0.25)

    for beat in (8, 24, 48):
        crash = noise_buffer(0.9, attack=0.002, release=0.7, decay=2.0,
                             bright=0.8, seed=300 + beat)
        add(buffers, crash, beat * BEAT, 0.16, -0.2)
        add(buffers, crash, beat * BEAT, 0.16, 0.2)

    # Rebouchage de la queue : la boucle reste sans clic.
    for i in range(TAIL):
        left[i] += left[TOTAL + i]
        right[i] += right[TOTAL + i]
    left = left[:TOTAL]
    right = right[:TOTAL]

    peak = max(max(abs(v) for v in left), max(abs(v) for v in right))
    scale = 0.88 / peak if peak > 0 else 1.0
    frames = []
    for i in range(TOTAL):
        l = max(-1.0, min(1.0, left[i] * scale))
        r = max(-1.0, min(1.0, right[i] * scale))
        frames.append((l, r))
    return frames


# ---------------------------------------------------------------- sfx


def mono(signal, gain=1.0):
    peak = max(abs(v) for v in signal) or 1.0
    scale = 0.86 * gain / peak
    return [max(-1.0, min(1.0, v * scale)) for v in signal]


def sfx_jump():
    n = int(0.2 * SR)
    out = []
    phase = 0.0
    for i in range(n):
        t = i / SR
        freq = 300.0 + 520.0 * (1.0 - math.exp(-t * 24.0))
        phase += TAU * freq / SR
        env = min(1.0, i / (0.004 * SR)) * math.exp(-t * 12.0)
        out.append((math.sin(phase) + 0.3 * math.sin(phase * 2.0)) * env)
    return mono(out, 0.8)


def sfx_double():
    out = [0.0] * int(0.34 * SR)
    for index, freq in enumerate((880.0, 1318.5, 1760.0)):
        sig = note_buffer(0.18, freq, "tri", attack=0.002, release=0.14,
                          decay=5.0)
        start = int((0.045 * index) * SR)
        for i, v in enumerate(sig):
            j = start + i
            if j < len(out):
                out[j] += v * (0.8 - index * 0.15)
    return mono(out, 0.75)


def sfx_land():
    out = [0.0] * int(0.22 * SR)
    thump = note_buffer(0.2, 95.0, "sine", attack=0.002, release=0.15,
                        decay=6.0, glide=48.0)
    dust = noise_buffer(0.16, attack=0.001, release=0.12, decay=9.0,
                        bright=0.15, seed=9)
    for i, v in enumerate(thump):
        out[i] += v * 0.75
    for i, v in enumerate(dust):
        out[i] += v * 0.2
    return mono(out, 0.85)


def sfx_coin():
    out = [0.0] * int(0.24 * SR)
    for i, (freq, gain) in enumerate(((1174.7, 0.55), (1568.0, 0.3),
                                       (2349.3, 0.12))):
        sig = note_buffer(0.22, freq, "sine", attack=0.001, release=0.18,
                          decay=7.0)
        for j, v in enumerate(sig):
            if i * 90 + j < len(out):
                out[i * 90 + j] += v * gain
    return mono(out, 0.55)


def sfx_hit():
    out = [0.0] * int(0.5 * SR)
    crash = noise_buffer(0.4, attack=0.001, release=0.3, decay=4.0,
                         bright=0.7, seed=42)
    fall = note_buffer(0.42, 240.0, "saw", attack=0.001, release=0.3,
                       decay=3.0, glide=38.0)
    for i, v in enumerate(crash):
        out[i] += v * 0.75
    for i, v in enumerate(fall):
        out[i] += v * 0.25
    return mono(out, 0.85)


def sfx_slide():
    out = noise_buffer(0.34, attack=0.01, release=0.18, decay=2.0,
                       bright=0.85, seed=23)
    return mono(out, 0.42)


def sfx_rush():
    dur = 0.7
    n = int(dur * SR)
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i / SR
        freq = 180.0 * (6.0 ** (t / dur))
        phase += TAU * freq / SR
        env = (i / n) ** 1.5
        out[i] = (math.sin(phase) + 0.35 * math.sin(phase * 2.0)) * env
    shimmer = note_buffer(0.45, 1318.5, "sine", attack=0.15, release=0.3,
                          decay=1.5)
    for i, v in enumerate(shimmer):
        at = int(0.28 * SR) + i
        if at < n:
            out[at] += v * 0.28
    return mono(out, 0.65)


def sfx_ui():
    return mono(note_buffer(0.07, 740.0, "tri", attack=0.001, release=0.05,
                            decay=8.0), 0.35)


def sfx_record():
    out = [0.0] * int(0.8 * SR)
    for index, freq in enumerate((523.25, 659.25, 783.99, 1046.5)):
        sig = note_buffer(0.5, freq, "tri", attack=0.004, release=0.3,
                          decay=2.4)
        start = int(index * 0.1 * SR)
        for i, v in enumerate(sig):
            if start + i < len(out):
                out[start + i] += v * 0.5
    return mono(out, 0.55)


# ---------------------------------------------------------------- écriture


def write_mono(path, samples):
    with wave.open(path, "wb") as handle:
        handle.setnchannels(1)
        handle.setsampwidth(2)
        handle.setframerate(SR)
        frames = bytearray()
        for value in samples:
            frames += struct.pack("<h", int(max(-1.0, min(1.0, value)) * 32767))
        handle.writeframes(bytes(frames))


def write_stereo(path, frames):
    with wave.open(path, "wb") as handle:
        handle.setnchannels(2)
        handle.setsampwidth(2)
        handle.setframerate(SR)
        data = bytearray()
        for left, right in frames:
            data += struct.pack("<hh", int(left * 32767), int(right * 32767))
        handle.writeframes(bytes(data))


def main():
    os.makedirs(OUT, exist_ok=True)
    print("Rendu de la boucle synthwave…")
    music = build_music()
    write_stereo(os.path.join(OUT, "music.wav"), music)
    print("music.wav", round(len(music) / SR, 2), "s")

    pieces = {
        "jump": sfx_jump(),
        "double_jump": sfx_double(),
        "land": sfx_land(),
        "coin": sfx_coin(),
        "hit": sfx_hit(),
        "slide": sfx_slide(),
        "rush": sfx_rush(),
        "ui": sfx_ui(),
        "record": sfx_record(),
    }
    for name, samples in pieces.items():
        write_mono(os.path.join(OUT, name + ".wav"), samples)
        print(name + ".wav", round(len(samples) / SR, 2), "s")


if __name__ == "__main__":
    main()
