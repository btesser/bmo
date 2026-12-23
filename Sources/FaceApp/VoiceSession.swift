import AVFoundation
import BMOFace

/// A shuffled rotation shared across conversations, including one-off typed questions.
struct WaitingLines {
    private let clips: [URL]
    private var remaining: [URL] = []
    private var last: URL?

    init(directory: URL? = Bundle.main.resourceURL?.appendingPathComponent("Waiting")) {
        clips = directory.flatMap { try? FileManager.default.contentsOfDirectory(
            at:$0, includingPropertiesForKeys:nil, options:.skipsHiddenFiles
        ) }?.filter { $0.pathExtension == "wav" } ?? []
    }

    mutating func next() -> URL? {
        if remaining.isEmpty {
            remaining = clips.shuffled()
            if remaining.count > 1, remaining.last == last {
                remaining.swapAt(0, remaining.count - 1)
            }
        }
        last = remaining.popLast()
        return last
    }
}

/// Keep pipe writes and encoding off the audio callback and the UI thread.
final class WorkerInput: @unchecked Sendable {
    private let queue = DispatchQueue(label:"local.bmo.voice.input")
    private let handle: FileHandle
    private let slots = DispatchSemaphore(value:80)

    init(_ handle: FileHandle) { self.handle = handle }
    private func write(_ message: [String:Any]) {
        guard var data = try? JSONSerialization.data(withJSONObject:message) else { return }
        data.append(10)
        try? handle.write(contentsOf:data)
    }
    func say(_ text: String) { queue.async { self.write(["say":text]) } }
    func resume() { queue.async { self.write(["resume":true]) } }
    func close() { queue.async { try? self.handle.close() } }

    func audio(_ buffer: AVAudioPCMBuffer) {
        guard let samples = buffer.floatChannelData, slots.wait(timeout:.now()) == .success else { return }
        let count = Int(buffer.frameLength)
        let channels = Int(buffer.format.channelCount)
        let rate = buffer.format.sampleRate
        // Audio interfaces can have a mic plugged into either side.
        var mono = [Float](repeating:0, count:count)
        for c in 0..<channels {
            for i in 0..<count { mono[i] += samples[c][i * buffer.stride] / Float(channels) }
        }
        let data = mono.withUnsafeBytes { Data($0) }
        queue.async {
            defer { self.slots.signal() }
            self.write(["audio":data.base64EncodedString(), "rate":rate])
        }
    }
}

@MainActor
final class VoiceSession {
    enum State: String {
        case starting = "Starting BMO…"
        case standby = "Say “Hey BMO”"
        case listening = "Listening…"
        case thinking = "Thinking…"
        case speaking = "Speaking"
    }
    private struct Event: Decodable { let event: String; let text: String? }

    var replyReady: (String) -> Void = { _ in }
    var progress: (String) -> Void = { _ in }
    var changed: (State) -> Void = { _ in }
    var failed: (Error) -> Void = { _ in }
    var play: (URL, SpeechTrack) throws -> Void = { _,_ in }
    var nextWaitingLine: () -> URL? = { nil }
    private var waitingTask: Task<Void, Never>?
    private var playingLine = false
    private var queuedReply: SpeechTrack?
    let conversation: Conversation
    private let typed: String?
    private let script: URL?
    private let recording: ((WorkerInput) throws -> Void)?
    private let worker = Process()
    private var input: WorkerInput?
    private var engine: AVAudioEngine?
    private var work: Task<Void, Never>?
    private let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private var output: URL { directory.appendingPathComponent("reply.wav") }
    private(set) var state = State.starting {
        didSet { changed(state) }
    }

    init(key: String?, typed: String? = nil, connected: Bool = false,
         script: URL? = Bundle.main.url(forResource:"assistant", withExtension:"py"),
         recording: ((WorkerInput) throws -> Void)? = nil) {
        self.script = script
        self.recording = recording
        conversation = Conversation(key:key, connected:connected)
        self.typed = typed
    }

    func start() {
        state = .starting
        if typed != nil { scheduleWaitingLine() }
        work = Task {
            do {
                if typed == nil && recording == nil {
                    guard await AVCaptureDevice.requestAccess(for:.audio) else {
                        throw VoiceError("Allow Agent BMO in System Settings → Privacy & Security → Microphone, then try again.")
                    }
                }
                try Task.checkCancellation()
                try await run()
            } catch {
                if !Task.isCancelled { failed(error) }
            }
        }
    }

    private func run() async throws {
        let root = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/BMO Face")
        let python = root.appendingPathComponent("venv/bin/python")
        let voiceFiles = ["BMO_v2.pth", "delivery.py", "models/delivery/story.wav",
                          "models/delivery/profiles.json", "models/qwen/model.safetensors",
                          "models/qwen/speech_tokenizer/model.safetensors"]
        guard let script,
              FileManager.default.isExecutableFile(atPath:python.path),
              voiceFiles.allSatisfy({ FileManager.default.fileExists(atPath:root.appendingPathComponent("voice/" + $0).path) }) else {
            throw VoiceError("The BMO Storyteller voice is missing. Run install-voice.sh in the Face folder, then try again.")
        }
        try FileManager.default.createDirectory(at:directory, withIntermediateDirectories:false, attributes:[.posixPermissions:0o700])
        let commands = Pipe(), events = Pipe()
        let sender = WorkerInput(commands.fileHandleForWriting)
        input = sender
        worker.executableURL = python
        worker.currentDirectoryURL = root
        worker.arguments = ["-I","-u",script.path,root.path,output.path,typed == nil ? "live" : "typed"]
        worker.environment = ["HOME":NSHomeDirectory(), "PATH":"/usr/bin:/bin:/opt/homebrew/bin", "HF_HUB_OFFLINE":"1"]
        worker.standardInput = commands
        worker.standardOutput = events
        try worker.run()
        for try await line in events.fileHandleForReading.bytes.lines {
            try Task.checkCancellation()
            let event = try JSONDecoder().decode(Event.self, from:Data(line.utf8))
            switch event.event {
            case "ready":
                if let typed { try await answer(typed) }
                else { try listen(); state = .standby }
            case "standby":
                conversation.clear()
                state = .standby
            case "listening":
                if state == .speaking { try listen() }
                state = .listening
            case "question":
                stopMicrophone()
                if let text = event.text { try await answer(text) }
            case "rendered":
                waitingTask?.cancel()
                let url = output
                let cues = try await Task.detached(priority:.userInitiated) { try SpeechTrack(url:url) }.value
                try Task.checkCancellation()
                if playingLine { queuedReply = cues }
                else { try speak(cues) }
            default: break
            }
        }
        throw VoiceError("The local audio worker stopped. Check the voice installation and try again.")
    }

    private func answer(_ question: String) async throws {
        state = .thinking
        try Task.checkCancellation()
        if typed == nil {
            progress("YOU> " + question)
            scheduleWaitingLine()
        }
        let reply = try await conversation.answer(question)
        try Task.checkCancellation()
        replyReady(reply)
        progress("> Preparing speech...")
        input?.say(reply)
    }

    private func scheduleWaitingLine() {
        waitingTask = Task { [weak self] in
            do {
                try await Task.sleep(nanoseconds:1_200_000_000)
                guard let url = self?.nextWaitingLine() else { return }
                let cues = try await Task.detached { try SpeechTrack(url:url) }.value
                try Task.checkCancellation()
                guard let self else { return }
                try self.play(url, cues)
                self.playingLine = true
            } catch {
                // Missing or unavailable optional audio must never block the answer.
            }
        }
    }

    private func speak(_ cues: SpeechTrack) throws {
        progress("> Speaking")
        state = .speaking
        try play(output, cues)
    }

    private func listen() throws {
        guard let input else { return }
        if let recording { return try recording(input) }
        let capture = AVAudioEngine()
        let node = capture.inputNode
        let format = node.outputFormat(forBus:0)
        guard format.sampleRate > 0, format.channelCount > 0, format.commonFormat == .pcmFormatFloat32 else {
            throw VoiceError("Select a microphone in System Settings → Sound → Input.")
        }
        node.installTap(onBus:0, bufferSize:2048, format:format) { buffer, _ in input.audio(buffer) }
        engine = capture
        try capture.start()
    }

    private func stopMicrophone() {
        engine?.stop()
        engine?.inputNode.removeTap(onBus:0)
        engine = nil
    }

    /// Only the end of the answer can reopen the mic or end a typed session.
    func playbackFinished() -> Bool {
        if playingLine {
            playingLine = false
            if let cues = queuedReply {
                queuedReply = nil
                do { try speak(cues) } catch { failed(error) }
            }
            return true
        }
        try? FileManager.default.removeItem(at:output)
        guard typed == nil else { return false }
        input?.resume()
        return true
    }

    func stop() {
        conversation.clear()
        waitingTask?.cancel()
        queuedReply = nil
        playingLine = false
        work?.cancel()
        work = nil
        stopMicrophone()
        input?.close()
        input = nil
        if worker.isRunning { worker.terminate() }
        try? FileManager.default.removeItem(at:directory)
    }
}
