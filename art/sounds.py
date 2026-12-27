import sys
from pathlib import Path

import numpy as np
import soundfile as sf

sys.path.insert(0, str(Path.home() / ".codex/skills/video-production/assets/paper-video"))
import tunes as T

out = Path(__file__).parent.parent / "sounds"
out.mkdir(exist_ok=True)
SR = 48000


def voice(points, d, open_at):
    t = np.arange(int(d * SR)) / SR
    f = np.interp(t, *zip(*points))
    ph = 2 * np.pi * np.cumsum(f * (1 + .01 * np.sin(2 * np.pi * 7 * t))) / SR
    x = sum(np.sin(k * ph) / k * (np.exp(-((k * f - open_at) / 420) ** 2) + .5 * np.exp(-((k * f - 2500) / 500) ** 2) + .06) for k in range(1, 22))
    return x * np.minimum(1, t / .02) * np.minimum(1, (d - t) / .07)


def write(n, x):
    sf.write(out / f"{n}.wav", x / np.abs(x).max() * .7, SR, subtype="PCM_16")


party = T.party()[:int(2.8 * SR)].mean(1)
party[-9600:] *= np.linspace(1, 0, 9600)
sad = T.sad()[:int(3.2 * SR)].mean(1)
sad[-19200:] *= np.linspace(1, 0, 19200)
huh = voice([(0, 330), (.12, 300), (.42, 640)], .42, 750)
t = np.arange(int(.55 * SR)) / SR
nope = np.tanh(3 * (np.sin(2 * np.pi * 116 * t) + np.sin(2 * np.pi * 123 * t))) * ((t < .2) | (t > .27)) * np.minimum(1, (.55 - t) / .03)
nope[:4800] += 3 * np.sin(2 * np.pi * 60 * t[:4800]) * np.exp(-t[:4800] * 30)
for n, x in (("party", party), ("sad", sad), ("huh", np.pad(huh, (9600, 0))), ("nope", nope)):
    write(n, x)
