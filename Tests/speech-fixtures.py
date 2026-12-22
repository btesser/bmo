"""Build test input locally without using the microphone."""
from pathlib import Path
import sys
import numpy as np
import soundfile as sf
from kokoro_onnx import Kokoro

dest = Path(sys.argv[1])
dest.mkdir(exist_ok=True)
p = Path.home() / "Library/Application Support/BMO Face/voice/models/tts"
k = Kokoro(str(p / "kokoro-v1.0.onnx"), str(p / "voices-v1.0.bin"))
for name, text in [
    ("distractor", "Hey buddy, is anybody home?"),
    ("question", "Hey Beemo, what game should we play today?"),
    ("followup", "How do we play it?"),
    ("sleep", "Go to sleep."),
    ("wake", "Hey Beemo!"),
]:
    x, r = k.create(text, voice="am_michael", speed=1, lang="en-us")
    x = np.pad(x, (r // 3, r))
    sf.write(dest / (name + ".wav"), np.stack([np.zeros_like(x), x], axis=1), r)
