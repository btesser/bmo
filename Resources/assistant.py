"""Persistent local audio worker. Only accepted questions cross back into Swift."""
import base64
from collections import deque
import json
from pathlib import Path
import re
import sys

import numpy as np
import soxr

WAKE = re.compile(r"^hey[\s,!.:–-]+(?:b(?:ee|e)?[\s.-]*m[\s.-]*o(?:e|h|w)?|b[\s.-]*em[\s.-]*o)\b[\s,.!?:–-]*", re.I)
STOP = re.compile(r"^(?:stop|never mind|nevermind|go to sleep|goodbye|bye)(?:,? (?:bmo|beemo))?[.!?]*$", re.I)
RATE = 16000
FRAME = 512


def emit(event, **fields):
    print(json.dumps(dict(event=event, **fields)), file=sys.__stdout__, flush=True)


class Listener:
    """Consume 32 ms frames. Keep room audio in a short, bounded memory buffer."""
    def __init__(self, vad, recognize, send=emit):
        self.vad, self.recognize, self.send = vad, recognize, send
        self.reset(False)

    def reset(self, awake):
        self.awake = awake
        self.enabled = True
        self.waited = 0
        self.pending = np.empty(0, np.float32)
        self.resampler = None
        self.vad.reset_states()
        self.clear()

    def clear(self):
        self.leading = deque(maxlen=10)
        self.speech = []
        self.voiced = self.quiet = 0

    def audio(self, samples, rate):
        if not self.enabled:
            return
        if self.resampler is None:
            self.resampler = soxr.ResampleStream(rate, RATE, 1, quality='LQ')
        data = np.concatenate((self.pending, self.resampler.resample_chunk(samples)))
        limit = len(data) // FRAME * FRAME
        self.pending = data[limit:].copy()
        for frame in data[:limit].reshape(-1, FRAME):
            if not self.enabled:
                break
            self.frame(frame.copy())

    def frame(self, x):
        import torch
        probability = self.vad(torch.from_numpy(x), RATE).item()
        self.waited += FRAME
        if not self.speech:
            if self.awake and self.waited >= RATE * 12:
                self.sleep()
            self.leading.append(x)
            if probability < .52:
                return
            self.speech = list(self.leading)
        else:
            self.speech.append(x)
        if probability > .32:
            self.voiced += 1
            self.quiet = 0
        else:
            self.quiet += 1
        if self.quiet < (24 if self.awake else 17) and len(self.speech) * FRAME < RATE * 24:
            return
        if self.voiced >= 5:
            self.transcript(self.recognize(np.concatenate(self.speech), self.awake))
        self.clear()

    def sleep(self):
        self.awake = False
        self.send("standby")

    def transcript(self, text):
        text = text.strip()
        wake = WAKE.match(text)
        if wake:
            text = text[wake.end():].strip()
            self.awake = True
            self.waited = 0
            if not text:
                self.send("listening")
                return
        if not self.awake or not text:
            return
        if STOP.fullmatch(text):
            self.sleep()
            return
        self.enabled = False
        self.send("question", text=text)


class Storyteller:
    """BMO Studio's Storyteller recipe with one Qwen instance per conversation."""
    def __init__(self):
        import delivery
        import mlx.core as mx
        import soundfile as sf
        from mlx_audio.tts.utils import load_model

        self.passages = delivery.passages
        profiles = json.loads((delivery.REFS / 'profiles.json').read_text())
        self.transcript = profiles['story']['transcript']
        wav, self.rate = sf.read(delivery.REFS / 'story.wav', dtype='float32')
        self.reference = mx.array(wav)
        self.model = load_model(str(delivery.MODELS / 'qwen'))
        if self.model.sample_rate != self.rate or not self.model.speech_tokenizer.has_encoder:
            raise RuntimeError('Incompatible Qwen reference speech model')

    def read(self, text):
        import mlx.core as mx
        parts = []
        text = re.sub(r'\bBMO\b', 'Beemo', text, flags=re.I)
        for i, line in enumerate(self.passages(text)):
            # Keep numbers and initialisms in English, matching Studio's delivery.py.
            lang = 'english' if re.search(r'\d|\b[A-Z]{2,}\b', line) else 'korean'
            cap = min(850, max(95, round(len(line) * 2.2 + 40)))
            for trial in range(2):
                mx.random.seed(41 + i * 71 + trial * 17)
                segment = next(self.model.generate(
                    text=line, lang_code=lang, ref_audio=self.reference, ref_text=self.transcript,
                    max_tokens=cap, temperature=.73, top_k=35, top_p=.92))
                audio = np.array(segment.audio, dtype=np.float32).reshape(-1)
                if (.2 * self.rate < len(audio) < (cap - 1) * self.rate / 12.5
                        and np.isfinite(audio).all() and np.max(np.abs(audio)) > .005):
                    break
            else:
                raise RuntimeError('Qwen could not complete this reading')
            if parts:
                parts.append(np.zeros(int(.22 * self.rate), dtype=np.float32))
            parts.append(audio)
        return np.concatenate(parts), self.rate


class Models:
    def __init__(self, root, interactive):
        sys.path.insert(0, str(root / "voice"))
        import features
        import torch
        import voice
        self.voice = voice
        self.speaker = Storyteller()
        # Studio seeds before initializing the encoder and RVC. Capture the state
        # after those random initializations so cached turns match a fresh render.
        torch.manual_seed(401)
        features.encoder()
        features.estimator()
        voice.loadmodel(voice.pth)
        voice.loadindex()
        self.conversion_state = torch.get_rng_state()
        if interactive:
            from faster_whisper import WhisperModel
            from silero_vad import load_silero_vad
            self.whisper = WhisperModel(str(root / 'asr'), device='cpu', compute_type='int8',
                                        cpu_threads=6, local_files_only=True)
            self.listener = Listener(load_silero_vad(onnx=True), self.recognize)

    def recognize(self, samples, awake):
        segments, _ = self.whisper.transcribe(
            samples, beam_size=1, language="en", temperature=0,
            condition_on_previous_text=False, initial_prompt=None if awake else "BMO.")
        return " ".join(s.text.strip() for s in segments
                        if s.no_speech_prob < .65 and s.avg_logprob > -1.25)

    def render(self, text):
        import torch
        x, rate = self.speaker.read(text)
        torch.set_rng_state(self.conversion_state)
        return self.voice.convert(x, rate, blend=.56, target=260, express=1.03)


def main():
    root, destination, mode = sys.argv[1:]
    models = Models(Path(root), mode == "live")
    emit("ready")
    for line in sys.stdin:
        msg = json.loads(line)
        if 'audio' in msg:
            samples = np.frombuffer(base64.b64decode(msg['audio']), dtype=np.float32)
            models.listener.audio(samples, msg['rate'])
        elif 'say' in msg:
            import soundfile
            audio = models.render(msg['say'])
            soundfile.write(destination, audio, 40000, format='WAV', subtype='PCM_24')
            emit("rendered")
        elif 'resume' in msg:
            models.listener.reset(True)
            emit("listening")


if __name__ == '__main__':
    # MLX prints model-loading diagnostics. Reserve stdout for the app's JSON events.
    sys.stdout = sys.stderr
    main()
