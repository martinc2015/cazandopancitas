"""Build the mobile speaker mix from the unchanged desktop Ogg loop."""
from pathlib import Path
import numpy as np
import soundfile as sf

root = Path(__file__).resolve().parents[1]
source, rate = sf.read(root / "assets/audio/paseo.ogg", always_2d=True)
assert source.shape[1] == 2
mono = source.mean(axis=1)
# Circular filtering preserves the musical splice. Reduce rumble and sharp hats.
hz = np.fft.rfftfreq(len(mono), 1 / rate)
highpass = hz / np.sqrt(hz*hz + 125**2)
smooth_treble = 1.0 - .30 * hz*hz / (hz*hz + 4200**2)
presence = 1.0 + .22 * np.exp(-((np.log2(np.maximum(hz, 1)/850.0))/1.35)**2)
mobile = np.fft.irfft(np.fft.rfft(mono) * highpass * smooth_treble * presence, n=len(mono))
mobile *= .034 / np.sqrt(np.mean(mobile*mobile))
mobile = .20 * np.tanh(mobile/.20)
# MPEG-1 Layer III at 44.1 kHz decodes natively on Android Chrome and iOS Safari.
out_rate = 44100
samples = np.interp(np.arange(round(len(mobile)*out_rate/rate))*rate/out_rate, np.arange(len(mobile)), mobile, period=len(mobile))
where = root / "web/paseo-mobile-v1.mp3"
with sf.SoundFile(where, "w", out_rate, 1, format="MP3", subtype="MPEG_LAYER_III", compression_level=.50) as f:
    for i in range(0,len(samples),4096):
        f.write(samples[i:i+4096])
decoded, actual = sf.read(where)
assert actual == out_rate
assert abs(len(decoded)/actual - len(source)/rate) < .07
assert 0.028 < np.sqrt(np.mean(decoded**2)) < .040 and np.max(np.abs(decoded)) < .23
print(f"{len(decoded)/actual:.2f}s mono {actual} Hz; {where.stat().st_size} bytes; no clipping")
