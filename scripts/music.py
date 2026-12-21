"""Render Sano's original 135 BPM eurodance loop (numpy + soundfile)."""
from pathlib import Path

import numpy as np
import soundfile as sf

RATE = 32000
BEAT = 60 / 135
BARS = 32
mix = np.zeros((round(BARS * 4 * BEAT * RATE), 2))
rng = np.random.default_rng(16017)


def voice(pos, sample, gain, pan=0.):
    start = round(pos * BEAT * RATE) % len(mix)
    signal = (gain * sample)[:, None] * np.sqrt([1 - pan, 1 + pan])
    n = min(len(sample), len(mix) - start)
    mix[start:start+n] += signal[:n]
    mix[:len(sample)-n] += signal[n:]


def time(seconds):
    return np.arange(round(RATE * seconds)) / RATE


def tone(pos, midi, beats, gain, pan=0., lead=False):
    t = time(BEAT * beats + .08)
    p = 2 * np.pi * 440 * 2 ** ((midi - 69) / 12) * t
    if lead:
        s = sum(np.sin(p * k * d) / k for k in range(1, 7)
                for d in (.995, 1.005)) * .37
    else:
        s = np.sin(p) + .26 * np.sin(2*p) + .15 * np.sin(3*p)
    e = np.minimum(t / .009, 1) * np.clip((t[-1] - t)/.075, 0, 1)
    e *= (.58 + .42 * np.exp(-t*12)) if lead else np.exp(-t*5)
    voice(pos, s*e, gain, pan)


t = time(.31)
kick = (np.sin(2*np.pi*(51*t + 2.6*(1-np.exp(-t*46)))) * np.exp(-t*15)
        + .15*np.sin(2*np.pi*1410*t)*np.exp(-t*175))
kick *= np.minimum(t/.002,1) * np.minimum((t[-1]-t)/.02,1)
t = time(.19)
noise = rng.uniform(-1,1,len(t)+1)
clap = (noise[1:] - .78*noise[:-1])*sum(
    np.exp(-np.maximum(t-d,0)*34)*(t>=d) for d in (0.,.012,.024))
clap *= np.minimum(t/.002,1)*np.minimum((t[-1]-t)/.02,1)
t = time(.16)
hat = np.diff(rng.uniform(-1,1,len(t)+1))*np.minimum(t/.003,1)
hat *= np.exp(-t*26)*np.minimum((t[-1]-t)/.015,1)

# F minor / Db / Ab / Eb, with an original syncopated eight-bar hook.
roots = [41, 37, 44, 39]
chords = [(65,68,72), (65,68,73), (63,68,72), (63,67,70)]
hook = [(0.25,77,.44),(1,80,.39),(1.75,75,.64),(3,72,.40),
        (4.5,73,.47),(5.25,77,.45),(6,80,.68),(7.5,77,.37),
        (8.25,75,.44),(9,72,.41),(9.75,68,.62),(11,72,.4),
        (12.5,70,.48),(13.25,75,.43),(14,67,.75),(15.25,72,.40)]

for bar in range(BARS):
    b = 4*bar
    part = bar // 8
    root = roots[bar % 4]
    chord = chords[bar % 4]
    for beat in range(4):
        voice(b+beat,kick,.66 if part != 2 or bar >= 18 else .37)
        voice(b+beat+.5,hat,.101,(-1)**beat*.29)
        if beat % 2:
            voice(b+beat,clap,.16,.10)
        tone(b+beat+.5,root+(12 if beat==3 and bar%2 else 0),.42,.28)
        if part in (1,3) and beat in (1,3):
            tone(b+beat+.77,root+12,.13,.105)
    for pos in (.5,1.75,3.25):
        for i,n in enumerate(chord):
            tone(b+pos,n,.21,.063,(i-1)*.42,True)
    if bar % 8 == 7:
        for pos in (3.25,3.5,3.75):
            voice(b+pos,clap,.064,-.18)
for base in (16,32,72,96,112):
    for pos,n,d in hook:
        tone(base+pos,n,d,.102,.04,True)
        tone(base+pos+.75,n,d,.025,-.43,True)
        if base >= 96:
            tone(base+pos,n-12,d,.037,.40,True)
mix = np.tanh(1.08*mix)
mix *= .16 / np.sqrt(np.mean(mix**2))
mix *= min(1, .83 / np.max(np.abs(mix)))
dest = Path(__file__).resolve().parents[1] / "assets/audio/paseo.ogg"
with sf.SoundFile(dest, "w", RATE, 2, subtype="VORBIS", format="OGG") as out:
    for i in range(0, len(mix), 4096):
        out.write(mix[i:i+4096])
decoded, rate = sf.read(dest, always_2d=True)
assert rate == RATE and decoded.shape == mix.shape
assert np.max(np.abs(decoded)) < .95 and np.sqrt(np.mean(decoded**2)) > .10
assert np.max(np.abs(decoded[0]-decoded[-1])) < .025
print(f"{len(decoded)/rate:.2f} s, {dest.stat().st_size} bytes, peak {np.max(np.abs(decoded)):.3f}")
