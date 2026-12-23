<div align="center">

<img src="docs/hero.gif" alt="Agent BMO: an animated mint-green face winking, blushing and laughing" width="100%">

<br>

**Say “Hey BMO.” Get an answer out loud, from a face that moves with the words.**

![macOS 13+](https://img.shields.io/badge/macOS-13%2B-15142a?style=flat-square&logo=apple&logoColor=white)
![Swift 5.9](https://img.shields.io/badge/Swift-5.9-ff664d?style=flat-square&logo=swift&logoColor=white)
![Apple silicon for voice](https://img.shields.io/badge/voice-Apple%20silicon-baa6ff?style=flat-square)
![Voice runs locally](https://img.shields.io/badge/speech-100%25%20local-76f1c3?style=flat-square)

[**Hear it**](docs/storyteller.mp4) · [Quick start](#quick-start) · [BMO Studio](#bmo-studio) · [Controls](#controls) · [Use the face in your app](#use-the-face-in-your-app)

</div>

---

Two projects in one repo:

- 🎮 **Agent BMO** is a full-screen Swift app. It listens for its name, thinks, and replies with synced mouth movement.
- 🎙️ **[BMO Studio](Studio/)** is the voice behind it. Type a line or convert a recording, all on your Mac. **The trained voice model is included.**

## Fourteen moods, one key each

<img src="docs/expressions.png" alt="Fourteen BMO expressions with their keyboard shortcuts" width="100%">

Every frame is drawn live with Core Graphics at 12 poses per second. There are no sprites or video files. Press **C** to watch the full reel.

## Quick start

### Just the face

You need Xcode.

```sh
git clone https://github.com/btesser/bmo.git
cd bmo
./build.sh
open "Agent BMO.app"
```

Press **C** for the expression reel, or drop a voice clip on the window and watch the mouth follow it.

### Add the voice

You need Apple silicon, [uv](https://docs.astral.sh/uv/) and FFmpeg (`brew install uv ffmpeg`), plus about 12 GB of free space. Setup downloads roughly 4.5 GB of public base models.

```sh
./Studio/setup.sh      # base models and Python environments
./install-voice.sh     # copy the voice into the app
```

Reopen the app, press **V**, allow the microphone and say **“Hey BMO, what game should we play?”**

> [!WARNING]
> **ChatGPT & Tools** mode can run commands as your Mac user, outside a sandbox. BMO does not recognize who is speaking, so anyone in earshot can make a request. Use that mode only somewhere you trust. It is off by default.

## BMO Studio

<img src="docs/studio.png" alt="The BMO Studio window with a typed line, delivery menu and voice sliders" width="560" align="right">

**Type a line.** Choose Storyteller, Playful, Excited or plain US English and render a 40 kHz WAV.

**Convert a recording.** Keep your own timing and performance, and change only the voice.

**Transcribe & edit.** Turn a recording into text, fix the words, then give it a new reading.

**Take it elsewhere.** `BMO_v2.pth` works in RVC v2 hosts.

[Studio guide, command line and model details →](Studio/README.md)

<br clear="both">

After running `Studio/setup.sh`, open it with:

```sh
open "Studio/BMO Studio.command"
```

## How it works

```mermaid
flowchart LR
    mic([Microphone]) --> vad[Silero VAD] --> asr[Whisper] --> wake{Hey BMO?}
    wake -->|yes| brain[Apple Intelligence<br>or ChatGPT]
    brain --> tts[Qwen3-TTS<br>delivery] --> rvc[BMO RVC v2<br>voice]
    rvc --> face([Voice and face])
```

Listening, transcription and speech always run on your Mac, and audio never leaves it. If you choose a cloud model, your text goes to OpenAI. **ChatGPT & Tools** can also send tool inputs and results, including file contents.

| Brain | Where it runs | Good for |
|---|---|---|
| **On-device model** (default) | Your Mac, with Apple Intelligence | Private chat |
| **ChatGPT & Tools** | ChatGPT through your signed-in Codex | Running tasks, MCP servers, T3 Code |
| **OpenAI API key** | OpenAI, text only | Chat without Apple Intelligence |

Switch between them in the **Face** menu.

## Controls

Double-click or press **F** for full screen. Right-click anywhere for the menu. Click once for a wink.

| Key | Action |
|---|---|
| **V** | Start or stop listening for “Hey BMO” |
| **⌘T** | Type a question and hear the answer |
| **⌘O** | Play a voice clip (or drop one on the face) |
| **C** | Loop the expression reel |
| **M** | Follow the pointer |
| **R** | Stop and return to idle |
| **0–9**, **W J P G** | Expressions, as pictured above |
| **⌘Q** | Quit |

<details>
<summary><b>Voice mode in detail</b></summary>

<br>

- Pronounce BMO “Bee-mo.” Say the whole question at once, or say “Hey BMO” and wait for **Listening…**
- Follow-up questions don't need the wake phrase. The microphone pauses while BMO thinks and speaks.
- Say **“Go to sleep”** or stay quiet for 12 seconds to clear the conversation and go back to waiting for the wake phrase.
- Press **V** or **R** to turn the microphone off at once.
- Speech recognition is English only. It can mishear you or wake for another voice.
- Pick a microphone in **System Settings → Sound → Input** and a speaker in **Face → Audio Output**.

**Waiting lines.** With **Face → Speak While Thinking** on, BMO can fill longer pauses with short phrases such as “My gears are turning.” Recordings aren't included. Render your own after installing the voice, then rebuild:

```sh
"$HOME/Library/Application Support/BMO Face/venv/bin/python" -B Tools/render_waiting.py
./build.sh
```

</details>

<details>
<summary><b>ChatGPT, tools and T3 Code</b></summary>

<br>

Choose **Face → Use ChatGPT & Tools** to use the ChatGPT account signed in to Codex on your Mac. Check it with `codex login status`.

- BMO starts Codex privately over standard input and output, with your installed tools and MCP servers.
- Command and file-change requests ask you to **Allow Once**. Forms that need data and requests to open a URL are declined.
- Text, tool inputs and results can go to ChatGPT and to the services a request needs.
- With T3 Code connected, try “Which machines can T3 reach?”
- A request times out after five minutes. **R** stops local work but can't undo changes or cancel jobs already submitted elsewhere.

</details>

<details>
<summary><b>Privacy</b></summary>

<br>

- Microphone audio stays in memory on your Mac and is never uploaded.
- In API-key mode, BMO sends your question and up to four recent exchanges to OpenAI with `store` disabled. The key stays in memory until you switch models or quit.
- BMO keeps no conversation log. Connected services may keep their own.
- Each spoken reply is a temporary file, removed after playback.

</details>

## Use the face in your app

`BMOFace` is a standalone Swift library with no microphone, network or model requirements. Add this package, then set a `Performance` on each display tick:

```swift
import BMOFace

@MainActor
func displayReply(_ view: FaceView, track: SpeechTrack, playbackSeconds: Double, elapsed: Double) {
    let cue = track.cue(at: playbackSeconds)
    view.frameToDraw = Performance(.idle, time: elapsed, mouth: cue.mouth, emphasis: cue.emphasis)
}
```

<details>
<summary><b>Integration notes</b></summary>

<br>

- **Clock.** `time` is seconds since the current expression began. Keep it running between mouth cues so blinks can finish.
- **States.** Use `.listening` for input, `.thinking` while waiting and `.idle` for speech. A nil mouth restores the expression's own; `.closed` forces a pause.
- **Voice files.** Build `try SpeechTrack(url: url)` off the main actor, then follow the player's current time.
- **Streaming.** Pass 1/12-second chunks of mono float PCM to `SpeechTrack.analyze(_:sampleRate:referenceRMS:)` on a worker queue. That is 2,000 samples at 24 kHz. Tune the reference RMS to a loud vowel.
- **Best sync.** Supply mouth shapes from your voice model's own timing. The built-in analysis estimates them from sound energy and doesn't recognize speech.
- **Gaze.** An optional point from −1 to 1 on each axis, positive right and down, for idle and listening.

</details>

## Development

```sh
swift test --scratch-path "$HOME/Library/Caches/BMOFace/SwiftPM"
```

Tests that need the installed voice, recordings or a ChatGPT sign-in are skipped unless you enable them. The hand-timed **Space** demo and `preview.sh` need your own `Resources/Noire.wav`, which isn't included.

<details>
<summary><b>Voice and conversation tests</b></summary>

<br>

These need the installed voice. The spoken-turn test also needs Apple Intelligence.

```sh
python="$HOME/Library/Application Support/BMO Face/venv/bin/python"
fixtures="$(mktemp -d)"
"$python" -B Tests/test_assistant.py
"$python" Tests/speech-fixtures.py "$fixtures"
BMO_TEST_RECORDINGS="$fixtures" swift test -c release --scratch-path "$HOME/Library/Caches/BMOFace/SwiftPM"
```

Add `BMO_TEST_CHATGPT=1 BMO_TEST_CHATGPT_VOICE=1` to include the live ChatGPT checks.

</details>

## Credits

An unofficial fan project, not affiliated with or endorsed by Cartoon Network or the makers of *Adventure Time*. BMO belongs to its respective owners. No episode audio or video is included. The voice model was trained on dialogue from the show, so please label what you make with it as synthetic.

Built on [RVC](https://github.com/RVC-Project/Retrieval-based-Voice-Conversion-WebUI), [Qwen3-TTS](https://huggingface.co/mlx-community/Qwen3-TTS-12Hz-1.7B-Base-8bit), [MLX Audio](https://github.com/Blaizzy/mlx-audio), [Kokoro](https://huggingface.co/hexgrad/Kokoro-82M), [Whisper](https://huggingface.co/Systran/faster-whisper-small.en) and [Silero VAD](https://github.com/snakers4/silero-vad).
