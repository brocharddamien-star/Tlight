"""Musique du mode survie : un « escalier sans fin » (gamme de Shepard).

Chaque pas monte d'un demi-ton, mais chaque note est faite de la même note
sur plusieurs octaves, fortes au milieu et inaudibles aux deux bouts.
Après 12 pas, on retombe exactement sur le son de départ : la boucle
semble monter sans jamais s'arrêter. Dessous, un glissando de Risset
(même principe, en continu), une grosse caisse et un charleston.

Usage : python3 tools/make_music.py  ->  music.wav (boucle de 6 s)
"""
import wave
import numpy as np

RATE = 44100
STEP = 0.5                 # durée d'un pas (une noire à 120 bpm)
STEPS = 12                 # 12 demi-tons = une octave = une boucle
LOOP = STEP * STEPS
N = int(RATE * LOOP)
t = np.arange(N) / RATE
OCTAVES = 8
BASE = 27.5                # la le plus grave
CENTER, WIDTH = np.log2(440 / BASE), 1.3   # octaves : centre et largeur de la cloche


def weight(octave_pos):
    return np.exp(-0.5 * ((octave_pos - CENTER) / WIDTH) ** 2)


# 1. Les marches : 4 impulsions par pas (doubles croches), son de Shepard
stairs = np.zeros(N)
pulse = int(RATE * STEP / 4)
for k in range(STEPS):
    for p in range(4):
        start = int(k * STEP * RATE) + p * pulse
        tt = np.arange(pulse) / RATE
        env = (1 - np.exp(-tt / 0.004)) * np.exp(-tt / (0.09 if p == 0 else 0.05))
        accent = 1.0 if p == 0 else 0.55
        note = np.zeros(pulse)
        for n in range(OCTAVES):
            pos = n + k / 12
            f = BASE * 2 ** pos
            # un peu de 3e harmonique : son plus « synthé »
            note += weight(pos) * (np.sin(2 * np.pi * f * tt) + 0.18 * np.sin(6 * np.pi * f * tt))
        stairs[start:start + pulse] += accent * env * note

# 2. Le glissando continu : une octave par boucle, phases raccordées
gliss = np.zeros(N)
phase0 = 0.0
for n in range(-1, OCTAVES + 1):
    pos = n + t / LOOP
    f = BASE * 2 ** pos
    phase = phase0 + 2 * np.pi * np.cumsum(f) / RATE - 2 * np.pi * f[0] / RATE
    gliss += weight(pos) * np.sin(phase)
    # la composante suivante doit partir là où celle-ci arrive en fin de boucle
    phase0 = phase0 + 2 * np.pi * np.sum(f) / RATE
gliss *= 0.35

# 3. Grosse caisse à chaque pas, charleston entre deux
drums = np.zeros(N)
rng = np.random.default_rng(7)
kick_len = int(RATE * 0.18)
tk = np.arange(kick_len) / RATE
kick_freq = 45 + 95 * np.exp(-tk / 0.03)
kick = np.sin(2 * np.pi * np.cumsum(kick_freq) / RATE) * np.exp(-tk / 0.06)
hat_len = int(RATE * 0.04)
hat = np.diff(rng.standard_normal(hat_len + 1)) * np.exp(-np.arange(hat_len) / RATE / 0.01)
for k in range(STEPS):
    s = int(k * STEP * RATE)
    drums[s:s + kick_len] += 0.9 * kick
    h = s + int(STEP * RATE / 2)
    drums[h:h + hat_len] += 0.12 * hat

mix = 0.55 * stairs / np.abs(stairs).max() + 0.3 * gliss / np.abs(gliss).max() + 0.45 * drums
mix = np.tanh(1.2 * mix)                      # léger écrêtage doux
mix *= 0.8 / np.abs(mix).max()
data = (mix * 32767).astype("<i2")
with wave.open("music.wav", "wb") as w:
    w.setnchannels(1)
    w.setsampwidth(2)
    w.setframerate(RATE)
    w.writeframes(data.tobytes())
print("music.wav : %.1f s, %d échantillons" % (LOOP, N))
