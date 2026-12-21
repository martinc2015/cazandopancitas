"""Render the original instrumental loop for Sano. Requires numpy and soundfile."""
from pathlib import Path

import numpy as np
import soundfile as sf

RATE = 32000
BEAT = 60 / 75
# Bass, close voicings for electric piano and the upper melody.
HARMONY = [
    (38, (57, 61, 64, 66)), (37, (52, 57, 59, 64)),
    (35, (54, 57, 61, 62)), (33, (52, 54, 57, 61)),
    (31, (50, 54, 57, 59)), (30, (50, 54, 57, 64)),
    (40, (55, 59, 62, 66)), (33, (52, 55, 59, 62)),
]
MELODY = [
    (69, 73, 76), (), (73, 71), (69, 66), (71, 69, 66), (), (67, 71), (69,),
    (66, 69), (71, 73, 76), (78, 76, 73), (), (74, 71), (69, 66), (64, 67, 71), (),
    (), (64, 69), (66, 62), (), (67, 69, 71), (69,), (66, 64), (62, 64),
]
mix = np.zeros((round(len(MELODY) * 4 * BEAT * RATE), 2))


def tone(beat, midi, gain, pan, attack, decay):
    start = round(beat * BEAT * RATE) % len(mix)
    t = np.arange(round(5 * decay * RATE)) / RATE
    phase = 2 * np.pi * 440 * 2 ** ((midi - 69) / 12) * t
    wave = np.sin(phase) + 0.24 * np.sin(phase * 2.001) + 0.10 * np.sin(phase * 3)
    wave += 0.16 * np.sin(phase * 4.008) * np.exp(-5 * t)
    env = (1 - np.exp(-t / attack)) * np.exp(-t / decay)
    env *= np.minimum(1, (t[-1] - t) / 0.35)
    stereo = (gain * wave * env)[:, None] * np.sqrt([1 - pan, 1 + pan])
    # Wrap note tails around the seam instead of cutting off the last chord.
    count = min(len(mix) - start, len(t))
    mix[start:start + count] += stereo[:count]
    mix[:len(t) - count] += stereo[count:]


for bar, melody in enumerate(MELODY):
    beat = 4 * bar
    bass, keys = HARMONY[bar % len(HARMONY)]
    tone(beat, bass, 0.50, 0, 0.07, 1.45)
    for i, key in enumerate(keys):
        tone(beat + 0.045 * i, key, 0.23, (i - 1.5) * 0.24, 0.025, 0.95)
        tone(beat + 0.1, key, 0.12, (1.5 - i) * 0.36, 0.7, 1.75)
    tone(beat + 2.52, keys[bar % 3], 0.16, -0.35, 0.018, 0.59)
    for i, note in enumerate(melody):
        tone(beat + (0.5, 1.52, 2.75)[i], note, 0.24, 0.22, 0.034, 0.78)

for delay, amount in [(0.127, 0.14), (0.239, 0.11), (0.60, 0.09), (0.93, 0.05)]:
    mix += amount * np.roll(mix[:, ::-1], round(delay * RATE), axis=0)
mix *= 0.12 / np.sqrt(np.mean(mix ** 2))
assert np.max(np.abs(mix)) < 0.90
dest = Path(__file__).resolve().parents[1] / "assets" / "audio" / "paseo.ogg"
dest.parent.mkdir(exist_ok=True)
with sf.SoundFile(dest, "w", RATE, 2, subtype="VORBIS") as audio:
    for i in range(0, len(mix), 4096):
        audio.write(mix[i:i + 4096])
