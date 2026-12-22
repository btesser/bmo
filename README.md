# Agents BMO

Build on macOS with Xcode using `bash build.sh`. This source release excludes recordings and trained models. Voice features require a separate Studio setup. Supply your own Resources/Noire.wav for the demo and preview script.

**Security warning** ChatGPT tools can run unsandboxed commands as your Mac user. Only enable them in a trusted environment. Anyone nearby can trigger voice requests.

Open **Agents BMO.app** on this Mac. The entire display is the face. Double-click or press **F** for full screen. Right-click anywhere to open the Face menu. A single click gives you a wink.

| Key | Action |
|---|---|
| V | Start or stop listening for “Hey BMO” |
| ⌘T | Type one question and hear the answer without using the microphone |
| Space | Play a 5.8-second hand-timed dialogue sample |
| ⌘O | Pick a voice clip, or drop one on the face |
| C | Loop the silent expression reel |
| R | Stop playback and return to idle |
| M | Toggle pointer following while idle or listening |
| 0–4 | Idle, listening, thinking, happy, bashful |
| 5–9 | Surprised, worried, determined, unimpressed, sleepy |
| W / J / P / G | Wink, laugh, pixel snack, glitch |
| ⌘Q | Quit |

Choose **Face → Audio Output** to route dialogue and dropped clips directly to an interface. The selection is remembered on this Mac. **System Default** follows macOS routing. If the selected interface is disconnected, reconnect it or pick another output before playing. This preference only affects the standalone app. The GIF is silent and the MP4 uses your video player’s output.


## Talk to BMO

1. With Agents BMO open, press **V** or right-click and choose **Listen for “Hey BMO”**. Allow microphone access the first time. Wait for **Say “Hey BMO”**. The hint fades after four seconds. Listening continues while the app is running, even in the background.
2. Say **“Hey BMO, what game should we play?”** Pronounce BMO “Bee-mo.” You can also say **“Hey BMO”** by itself and wait for **Listening…** before asking. Pause at the end of your question. Speech recognition runs locally in English and checks for the wake phrase at the start of each utterance. It can mishear you or wake on another person's voice.
3. BMO thinks, renders a short reply with the trained voice, then moves their mouth to the sound. The mic pauses during generation and playback. Wait for **Listening…** and ask a follow-up without the wake phrase.
4. Say **“Go to sleep”** while BMO is listening or wait 12 seconds without speaking. This clears recent turns and returns to wake listening. Press **V** or **R** to shut off the microphone and stop a reply immediately. Playing a clip or selecting an expression also ends voice mode.

Use **System Settings → Sound → Input** to choose a mic. The app mixes the input channels, so either socket on a stereo interface works. Choose **Face → Audio Output** for BMO's speaker. Press **⌘T** for a one-off question if you want to test the model and face without a mic. **BMO Reply.mp4** shows a generated reply from the local conversation test.

### Waiting lines

**Face → Speak While Thinking** is on by default. If a reply takes more than 1.2 seconds, BMO can say one of 15 short, pre-recorded lines. Each uses the same synthetic Storyteller voice and mouth animation as the answer. BMO finishes the line before answering. The app shuffles all 15 before repeating one and remembers the switch across launches.


### ChatGPT and tools

Choose **Face → Use ChatGPT & Tools** to use the ChatGPT account signed into Codex on this Mac. BMO remembers this choice. Press **⌘T** and choose **Run with ChatGPT**, or press **V** and say “Hey BMO” followed by your request. BMO sends recognized questions and follow-ups straight to ChatGPT without a transcript prompt. The wake phrase does not verify who is speaking. Anyone within earshot can ask BMO to run commands with your Mac account’s access, read and change files, and act through connected services. Replies are spoken aloud.

Try “Which machines can T3 reach?” or “Ask T3 on this Mac to review the BMO project and report what it finds.” BMO uses the local T3 command for this Mac and the ChatGPT T3 Code connection for its host and linked machines. Specify the project and machine when they could be ambiguous. Ask a follow-up in the same voice conversation to check progress.

The app starts Codex privately over standard input and output. It uses the installed client's tools and MCP servers, subject to each service's permissions. Text, tool inputs and results may go to ChatGPT and the services needed for a request. Individual tool actions may still require approval. Interactive sign-ins or custom forms may require the service's own app. The Codex thread is ephemeral and ends on sleep, reset or a model change. Typed questions each start a fresh thread. **R** stops local processing. A request times out after five minutes. Neither cancels work already submitted to T3 or reverses changes.

If the connection fails, check `codex login status` on this Mac and sign in with `codex login` if needed. To run the live read-only T3 and speech checks with the installed voice runtime, use `BMO_TEST_CHATGPT=1 BMO_TEST_CHATGPT_VOICE=1 swift test -c release --filter ChatGPTTests --scratch-path "$HOME/Library/Caches/BMOFace/SwiftPM"`.

### Other models and privacy

**Face → Use On-Device Model** uses Apple Intelligence and requires a build with the Foundation Models framework. This is the default on a fresh installation. For text-only API access, select **Face → Use OpenAI API Key…** and enter an [API key](https://platform.openai.com/api-keys). [API billing](https://developers.openai.com/api/docs/quickstart) is separate from ChatGPT. Switching models stops voice mode. The app keeps the key in memory until you switch models or quit.

Silero detects speech and Whisper transcribes it locally. Microphone samples stay in memory. In API-key mode, only the accepted question or typed text and up to four recent question-and-answer pairs are sent with BMO's instructions to [GPT-5.4 mini](https://developers.openai.com/api/docs/models/gpt-5.4-mini) via Responses with `store` disabled. No microphone audio or voice weights are uploaded. Both typed and spoken questions use BMO Studio’s Storyteller voice. Qwen3-TTS 1.7B Base uses a local reference for Korean-accented English delivery. The trained BMO RVC v2 model then converts that reading to a 40 kHz WAV. The app keeps both models loaded during a conversation. The temporary reply file is removed after playback or reset. BMO keeps no conversation log of its own. Connected services may retain their own activity records.

### Installing or refreshing the voice

The runtime is a private copy under `~/Library/Application Support/BMO Face`. For an updated voice, stop voice mode and run `./install-voice.sh` from this directory. It uses the December 22 training export by default. You can supply a different training folder as the first argument and an optional compatible checkpoint as the second. The folder should contain `outputs/Voice model` with the BMO Studio code, retrieval vectors and its complete `models` directory, including `qwen`, `delivery` and `recognition`. Setup needs Apple silicon, uv and Python 3.11. Building the app packages the worker script separately from the model files.

To run wake phrase and two-turn tests without recording audio, use the following commands from the Face folder. The integration test needs the installed runtime and Apple Intelligence. It saves synthesized test speech and replies in a temporary directory.

```sh
python="$HOME/Library/Application Support/BMO Face/venv/bin/python"
fixtures="$(mktemp -d)"
BMO_STUDIO_EXAMPLES="/path/to/studio/outputs/Examples/Korean-accented English" "$python" -B Tests/test_assistant.py
"$python" Tests/speech-fixtures.py "$fixtures"
BMO_TEST_RECORDINGS="$fixtures" swift test -c release --scratch-path "$HOME/Library/Caches/BMOFace/SwiftPM"
```

## Integrating the face library

Add the local Swift package in this directory and link the **BMOFace** library. The library draws only the face. It has no microphone, network, model or audio playback requirements. The standalone app owns voice mode and playback. Other integrations can use their own audio player.

Create a `FaceView` on the main actor, then assign a `Performance` on each display tick. Use elapsed seconds since entering the current expression for `time`. Keep that clock running between mouth cues so blinks can complete. Switch to `.listening` when input begins and `.thinking` while waiting. Return to `.idle` for speech or set an emotional expression. A nil mouth restores the expression's own mouth. A `.closed` mouth forces a pause.

```swift
import BMOFace

@MainActor
func displayReply(_ view: FaceView, track: SpeechTrack, playbackSeconds: Double, elapsed: Double) {
    let cue = track.cue(at: playbackSeconds)
    view.frameToDraw = Performance(.idle, time: elapsed, mouth: cue.mouth, emphasis: cue.emphasis)
}
```

- **Voice file** — Build `try SpeechTrack(url: url)` off the main actor before playback. Drive the face from the player's current time. The standalone app also accepts an absolute path as its first argument.
- **Streaming audio** — Analyze consecutive 1/12-second chunks of mono float PCM, scaled to ±1, with `SpeechTrack.analyze(_:sampleRate:referenceRMS:)` on a worker queue. At 24 kHz each chunk has 2,000 samples. Present each cue when its audio reaches the speakers. Tune the RMS reference to a loud vowel for that voice.
- **Timed speech sounds** — For the closest sync, supply mouth poses directly from the voice model's timing. Start with closed for M/B/P and silence, teeth for S/Z, small for soft consonants, ee for spread vowels, ah for open vowels, oh and oo for rounded vowels, and wide for accents. The acoustic fallback estimates these drawings from sound energy and frequency bands. It does not transcribe speech.
- **Gaze** — Optional normalized point from −1 to 1 per axis, positive down and right. Applied during idle and listening.

## Animation reference

The face is redrawn with Core Graphics in an 800 × 600 design space, sampled at 12 poses per second. The eyes are about half a screen width apart. The mint field extends to the window edges on wider or taller displays.

| Supplied reference | Detail used |
|---|---|
| BMO Noire, 10:47–11:12 | Speech holds, teeth, tongue, closed-eye smile and blush |
| BMO Lost, 06:10 and 09:37–09:42 | Worried creases, grin opening into a laugh |
| Be More, 01:14 and 06:34–06:43 | Horizontal display distortion |
| Football, 02:02 and 03:39 | Flat bars and raised inner brows |
| The More You Moe, the Moe You Know, 17:41 | Determined brow angle |
| Angel Face, 05:20–05:34 | Small round mouth and broad vowel shapes |
| Ketchup, 00:56–01:10 | Raised brows during speech |

The listening nod, thinking glances, sleep dimming and pixel snack are original behaviors. Glitch is manual or part of the reel, never part of regular idle.

## Rebuild

Run `./build.sh` with Xcode installed to build and ad-hoc sign the app for this Mac. Run `swift test --scratch-path "$HOME/Library/Caches/BMOFace/SwiftPM"` for the library tests. Run `./preview.sh` with FFmpeg installed to export the MP4 and GIF. Only the standalone demo uses episode audio. The reusable library needs no media files.
