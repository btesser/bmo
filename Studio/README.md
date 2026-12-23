# BMO Studio

Local text-to-speech and voice conversion in BMO's voice, for Macs with Apple silicon. The trained model is in this folder. [Hear a sample](../docs/storyteller.mp4).

## Set up

```sh
brew install uv ffmpeg
./setup.sh
open "BMO Studio.command"
```

`setup.sh` creates two Python 3.11 environments and downloads about 4.5 GB of public base models. Model weights are checked against known SHA-256 hashes. If a download is interrupted, run it again. After setup, everything runs offline.

If the window doesn't open, your Python 3.11 may lack Tk. `brew install python-tk@3.11` provides it. Delete `.venv` and run setup again.

If only the **Original** delivery fails with a `phontab` error, the folder's full path is too long for eSpeak. Move the repo somewhere shorter, delete `.venv` and `.delivery`, and run setup again.

## Use it

**Type a line.** Pick a delivery and click **Render WAV** (⌘↩). Each take is saved in `Renders` as a 40 kHz, 24-bit mono WAV.

| Delivery | `--style` | Sound |
|---|---|---|
| Storyteller | `story` | Korean-accented English, relaxed. The default. |
| Playful | `play` | Korean-accented English, brighter |
| Excited | `robot` | Korean-accented English, more animated |
| Original | `original` | US English, using Kokoro |

**Convert a recording.** Use one dry voice with clear pauses.

- **Render WAV** keeps your timing, accent and performance and changes the voice.
- **Transcribe & edit** turns the recording into text for a new reading.

| Control | What it does |
|---|---|
| Pitch adjustment | Shifts the voice in semitones |
| Retrieval mix | Pulls the sound toward the training voice. Lower it if consonants smear. |
| Pitch variation | Flattens or exaggerates the melody. Use 1.00 for singing. |
| Keep the input pitch center | Preserves the original key, for sung phrases |

Punctuation guides the pauses. Spell out unusual names and numbers, and shorten a line if a word goes missing.

### Command line

```sh
.venv/bin/python voice.py --text "Hello, this is BMO!" --out hello.wav
.venv/bin/python voice.py --text "Look at it go!" --style robot --seed 7 --out go.wav
.venv/bin/python voice.py --input recording.wav --out converted.wav
```

Try another `--seed` for a different take. See `--help` for the rest.

## The model

| File | Contents |
|---|---|
| `BMO_v2.pth` | RVC v2 voice, 40 kHz, with pitch |
| `emb.npy` | 27,234 retrieval vectors used by Studio |
| `models/delivery` | Synthetic reference readings that set the accent and rhythm |

The voice was fine-tuned for 1,000 updates on about 9 minutes 20 seconds of dialogue from the show. Expect an occasional buzzy consonant, or a glitch at extreme pitches. The training audio isn't included.

The accent comes from the Qwen3-TTS delivery step in Studio, so it won't follow `BMO_v2.pth` into another app. For RVC v2 hosts that use a FAISS index, export one:

```sh
uv run --python 3.11 --with faiss-cpu --with numpy export_index.py
```

## Licenses

The RVC model definitions in `infer` are MIT licensed; see [`infer/LICENSE`](infer/LICENSE). Downloaded models keep their own terms: [Qwen3-TTS](https://huggingface.co/mlx-community/Qwen3-TTS-12Hz-1.7B-Base-8bit) (Apache 2.0), [RVC base models](https://huggingface.co/lj1995/VoiceConversionWebUI) (MIT), [Whisper](https://huggingface.co/Systran/faster-whisper-small.en) (MIT) and [Kokoro](https://huggingface.co/hexgrad/Kokoro-82M).

Please label generated audio as synthetic when you share it.
