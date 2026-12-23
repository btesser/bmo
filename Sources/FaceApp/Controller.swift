import AppKit
import AVFoundation
import BMOFace
import UniformTypeIdentifiers

final class Screen: FaceView {
    var display = WorkDisplay()
    var advanced = UserDefaults.standard.bool(forKey:"AdvancedMode")
    var working = false
    var showingReply = false
    var consoleVisible: Bool { advanced && (working || showingReply) }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard working || consoleVisible, let c = NSGraphicsContext.current?.cgContext else { return }
        display.draw(in:c, bounds:bounds, time:ProcessInfo.processInfo.systemUptime,
                     advanced:advanced, working:working)
    }

    var drop: ((URL) -> Void)?
    var tap: (() -> Void)?
    override var acceptsFirstResponder: Bool { true }
    override var mouseDownCanMoveWindow: Bool { true }
    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 { window?.toggleFullScreen(nil) }
        else { tap?() }
    }

    private func file(_ sender: NSDraggingInfo) -> URL? {
        let files = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self],
            options: [.urlReadingFileURLsOnly: true]) as? [URL]
        return files?.first
    }
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        file(sender) == nil ? [] : .copy
    }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let url = file(sender) else { return false }
        drop?(url)
        return true
    }
}

@MainActor
final class Controller: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var window: NSWindow!
    private let face = Screen(frame: NSRect(x:0,y:0,width:800,height:600))
    private var expression: BMOFace.Expression = .idle
    private var start = ProcessInfo.processInfo.systemUptime
    private var show = false
    private var follow = false
    private var player: AVAudioPlayer?
    private var track: SpeechTrack?
    private var voice: VoiceSession?
    private var waitingLines = WaitingLines()
    private var sayWaitingLines: Bool {
        get { !UserDefaults.standard.bool(forKey:"MuteWaitingLines") }
        set { UserDefaults.standard.set(!newValue, forKey:"MuteWaitingLines") }
    }
    private var apiKey: String?
    private var connected: Bool {
        get { UserDefaults.standard.bool(forKey:"UseChatGPTTools") }
        set { UserDefaults.standard.set(newValue, forKey:"UseChatGPTTools") }
    }
    private let status = NSTextField(labelWithString:"")
    private var statusUntil: TimeInterval = 0
    private var menus: [NSMenu?] { [face.menu, NSApp.mainMenu?.items.last?.submenu] }
    private var loading: Task<Void, Never>?
    private var timer: Timer?
    private var tapTime: TimeInterval?
    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
    private let keys = Array("0123456789wjpg")
    private let titles = ["Idle", "Listening", "Thinking", "Happy", "Bashful", "Surprised",
                          "Worried", "Determined", "Unimpressed", "Sleepy", "Wink", "Laugh",
                          "Pixel Snack", "Glitch"]

    func applicationDidFinishLaunching(_ notification: Notification) {
        window = NSWindow(contentRect:face.bounds, styleMask:[.titled,.closable,.resizable,.miniaturizable,.fullSizeContentView],
                          backing:.buffered, defer:false)
        window.title = "Agent BMO"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.collectionBehavior = [.fullScreenPrimary]
        window.minSize = NSSize(width:250,height:190)
        window.contentView = face
        window.center()
        status.font = .systemFont(ofSize:14, weight:.medium)
        status.textColor = NSColor(calibratedRed:0.06, green:0.22, blue:0.20, alpha:0.88)
        status.alignment = .center
        status.isHidden = true
        status.translatesAutoresizingMaskIntoConstraints = false
        face.addSubview(status)
        NSLayoutConstraint.activate([
            status.centerXAnchor.constraint(equalTo:face.centerXAnchor),
            status.bottomAnchor.constraint(equalTo:face.bottomAnchor, constant:-14)
        ])
        face.registerForDraggedTypes([.fileURL])
        face.drop = { [weak self] url in self?.play(url) }
        face.tap = { [weak self] in self?.tapTime = self?.now }
        face.setAccessibilityLabel("BMO’s face")
        let main = NSMenu()
        let app = NSMenu()
        add(app, "About Agent BMO", #selector(NSApplication.orderFrontStandardAboutPanel(_:)))
        app.addItem(.separator())
        add(app, "Hide Agent BMO", #selector(NSApplication.hide(_:)), "h", .command)
        add(app, "Quit Agent BMO", #selector(NSApplication.terminate(_:)), "q", .command)
        main.addItem(withTitle:"", action:nil, keyEquivalent:"").submenu = app
        let controls = NSMenu(title:"Face")
        add(controls,"Listen for “Hey BMO”",#selector(toggleVoice),"v")
        add(controls,"Type a Question…",#selector(askTyped),"t",.command)
        add(controls,"Advanced Mode",#selector(toggleAdvanced),"a")
        add(controls,"Speak While Thinking",#selector(toggleWaitingLines)).state = sayWaitingLines ? .on : .off
        add(controls,"Use ChatGPT & Tools",#selector(useChatGPT))
        add(controls,"Use On-Device Model",#selector(useLocal))
        add(controls,"Use OpenAI API Key…",#selector(useOpenAI))
        controls.addItem(.separator())
        add(controls,"Play Dialogue",#selector(demo)," ")
        add(controls,"Open Voice Clip…",#selector(openClip),"o",.command)
        let output = controls.addItem(withTitle:"Audio Output", action:nil, keyEquivalent:"")
        output.submenu = NSMenu(title:"Audio Output")
        output.submenu?.delegate = self
        add(controls,"Stop and Reset",#selector(reset),"r")
        controls.addItem(.separator())
        add(controls,"Cycle Expressions",#selector(cycle),"c")
        add(controls,"Follow Pointer",#selector(toggleFollow),"m")
        add(controls,"Toggle Full Screen",#selector(fullscreen),"f")
        controls.addItem(.separator())
        for (i, key) in keys.enumerated() {
            let item = add(controls,titles[i],#selector(selectExpression(_:)),String(key))
            item.tag = i
        }
        main.addItem(withTitle:"", action:nil, keyEquivalent:"").submenu = controls
        NSApp.mainMenu = main
        face.menu = controls.copy() as? NSMenu
        updateVoiceMenu()
        face.menu?.item(withTitle:"Audio Output")?.submenu?.delegate = self
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(face)
        NSApp.activate(ignoringOtherApps:true)
        let clock = Timer(timeInterval:1/24, target:self, selector:#selector(tick), userInfo:nil, repeats:true)
        RunLoop.main.add(clock, forMode:.common)
        timer = clock
        tick()
        if CommandLine.arguments.dropFirst().first == "--demo" {
            demo()
        } else if let path = CommandLine.arguments.dropFirst().first, path.hasPrefix("/") {
            play(URL(fileURLWithPath:path))
        }
    }

    @discardableResult private func add(_ menu: NSMenu, _ title: String, _ action: Selector,
                                      _ key: String = "", _ modifiers: NSEvent.ModifierFlags = []) -> NSMenuItem {
        let item = menu.addItem(withTitle:title, action:action, keyEquivalent:key)
        item.keyEquivalentModifierMask = modifiers
        item.target = menu.title == "Face" ? self : NSApp
        return item
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationWillTerminate(_ notification: Notification) { stop() }

    @objc private func toggleVoice() {
        if voice != nil { reset() } else { startVoice() }
    }

    @objc private func toggleWaitingLines() {
        sayWaitingLines.toggle()
        updateVoiceMenu()
    }

    @objc private func askTyped() {
        reset()
        let alert = NSAlert()
        alert.messageText = "Ask BMO"
        if connected {
            alert.informativeText = "ChatGPT can run commands on this Mac, use connected apps and direct T3. BMO will read the result aloud."
        } else {
            alert.informativeText = apiKey == nil ? "BMO will answer out loud using the on-device model." : "Your question will go to OpenAI. BMO will answer out loud."
        }
        let field = NSTextField(frame:NSRect(x:0,y:0,width:340,height:26))
        field.placeholderString = "What should we play today?"
        prompt(alert, field:field, button:"Ask") { [weak self] text in self?.startVoice(typed:text) }
    }

    @objc private func useChatGPT() {
        reset()
        apiKey = nil
        connected = true
        updateVoiceMenu()
    }

    private func confirm(_ title: String, _ detail: String) -> Bool {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = detail + "\n\nThis can run commands on this Mac and make changes through connected apps and T3."
        alert.addButton(withTitle:"Cancel")
        alert.addButton(withTitle:"Allow Once")
        NSApp.activate(ignoringOtherApps:true)
        return alert.runModal() == .alertSecondButtonReturn
    }

    @objc private func useOpenAI() {
        reset()
        let alert = NSAlert()
        alert.messageText = "Use OpenAI for replies"
        alert.informativeText = "After wake-up, question text and recent turns go to OpenAI. Audio stays on this Mac. API usage is billed separately. The key stays in memory until you switch back or quit."
        let field = NSSecureTextField(frame:NSRect(x:0,y:0,width:340,height:26))
        field.placeholderString = "OpenAI API key"
        prompt(alert, field:field, button:"Use OpenAI") { [weak self] key in
            self?.connected = false
            self?.apiKey = key
            self?.updateVoiceMenu()
        }
    }

    private func prompt(_ alert: NSAlert, field: NSTextField, button: String, accept: @escaping (String) -> Void) {
        alert.addButton(withTitle:button)
        alert.addButton(withTitle:"Cancel")
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        alert.beginSheetModal(for:window) { result in
            let text = field.stringValue.trimmingCharacters(in:.whitespacesAndNewlines)
            field.stringValue = ""
            if result == .alertFirstButtonReturn && !text.isEmpty { accept(text) }
        }
    }

    @objc private func useLocal() {
        reset()
        connected = false
        apiKey = nil
        updateVoiceMenu()
    }

    private func updateVoiceMenu() {
        for item in menus.compactMap({ $0 }).flatMap({ $0.items }) {
            switch item.action {
            case #selector(toggleVoice):
                item.title = voice == nil ? "Listen for “Hey BMO”" : "Stop Voice Mode"
                item.state = voice == nil ? .off : .on
            case #selector(useChatGPT): item.state = connected ? .on : .off
            case #selector(useLocal): item.state = !connected && apiKey == nil ? .on : .off
            case #selector(useOpenAI): item.state = apiKey == nil ? .off : .on
            case #selector(toggleAdvanced): item.state = face.advanced ? .on : .off
            case #selector(toggleWaitingLines): item.state = sayWaitingLines ? .on : .off
            default: break
            }
        }
    }

    @objc private func toggleAdvanced() {
        face.advanced.toggle()
        UserDefaults.standard.set(face.advanced, forKey:"AdvancedMode")
        face.needsDisplay = true
        updateVoiceMenu()
    }

    private func startVoice(typed: String? = nil) {
        reset()
        let session = VoiceSession(key:apiKey, typed:typed, connected:connected)
        session.conversation.confirm = { [weak self] title, detail in
            self?.confirm(title, detail) ?? false
        }
        session.conversation.activity = { [weak self] tool in
            let label = tool.hasPrefix("t3_code.") ? "T3 Code" : (tool == "Mac" ? "this Mac" : "connected tools")
            self?.face.display.log("> " + tool)
            self?.status.stringValue = "Working with \(label)…"
        }
        session.replyReady = { [weak self] text in self?.face.display.reply(text) }
        session.progress = { [weak self] text in self?.face.display.log(text) }
        voice = session
        updateVoiceMenu()
        session.nextWaitingLine = { [weak self] in
            guard let self, self.sayWaitingLines else { return nil }
            return self.waitingLines.next()
        }
        session.changed = { [weak self] state in
            guard let self else { return }
            let working = state == .starting || state == .thinking
            if working && !self.face.working { self.face.display.begin(at:self.now) }
            self.face.working = working
            self.face.showingReply = state == .speaking
            if state == .starting {
                self.face.display.log("> Starting BMO...")
                if let typed { self.face.display.log("YOU> " + typed) }
            } else if state == .thinking {
                self.face.display.log("> Thinking...")
            } else if !self.face.showingReply {
                self.face.display.clear()
            }
            self.face.needsDisplay = true
            self.expression = state == .listening ? .listening :
                (state == .starting || state == .thinking ? .thinking : .idle)
            self.start = self.now
            self.status.stringValue = state.rawValue
            self.statusUntil = state == .speaking ? 0 : (state == .standby ? self.now + 4 : .infinity)
        }
        session.play = { [weak self] url, cues in try self?.begin(url, cues:cues) }
        session.failed = { [weak self] error in
            guard let self else { return }
            self.reset()
            let alert = NSAlert()
            alert.messageText = "BMO stopped voice mode"
            alert.informativeText = error.localizedDescription
            alert.beginSheetModal(for:self.window)
        }
        session.start()
    }

    @objc private func selectExpression(_ sender: NSMenuItem) {
        if voice != nil || (player != nil && track == nil) { stop() }
        face.working = sender.tag == Expression.allCases.firstIndex(of:.thinking)
        if face.working {
            face.display.begin(at:now)
            face.display.log("> Animation preview")
        } else { face.display.clear() }
        face.needsDisplay = true
        show = false; expression = Expression.allCases[sender.tag]; start = now; tapTime = nil
    }
    @objc private func toggleFollow() {
        follow.toggle()
        for menu in [face.menu, NSApp.mainMenu?.items.last?.submenu] {
            menu?.items.first { $0.action == #selector(toggleFollow) }?.state = follow ? .on : .off
        }
    }
    @objc private func fullscreen() { window.toggleFullScreen(nil) }
    @objc private func cycle() { reset(); show = true }
    @objc private func reset() {
        stop()
        expression = .idle; show = false; start = now; tapTime = nil
    }
    private func stop() {
        loading?.cancel(); loading = nil
        player?.stop(); player = nil; track = nil
        voice?.stop(); voice = nil
        face.working = false
        face.showingReply = false
        face.display.clear()
        face.needsDisplay = true
        statusUntil = 0
        updateVoiceMenu()
    }

    @objc private func tick() {
        if let player, !player.isPlaying {
            self.player = nil
            track = nil
            if let voice, !voice.playbackFinished() { reset() }
        }
        guard window.isVisible else { return }
        status.isHidden = face.consoleVisible || now >= statusUntil
        if face.working { face.display.advance(at:now) }
        if face.working || face.consoleVisible { face.needsDisplay = true }
        let time = now
        var pose = show ? Showcase.frame(at:time-start) : Performance(expression,time:time-start)
        if follow {
            let point = face.convert(window.mouseLocationOutsideOfEventStream,from:nil)
            pose.gaze = CGPoint(x:point.x / face.bounds.midX - 1,y:point.y / face.bounds.midY - 1)
        }
        if let tapTime, time-tapTime < 0.78 { pose = Performance(.wink,time:time-tapTime) }
        if let player {
            if player.isPlaying {
                let t = player.currentTime
                if face.showingReply && player.duration > 0 {
                    face.display.playbackFraction = t / player.duration
                }
                if let track {
                    let cue = track.cue(at:t)
                    pose.mouth = cue.mouth; pose.emphasis = cue.emphasis
                } else { pose = Showcase.dialogue(at:t) }
            }
        }
        face.frameToDraw = pose
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let selected = AudioOutput.selectedUID
        func choice(_ name: String, uid: String?) {
            let item = menu.addItem(withTitle:name, action:#selector(chooseOutput(_:)), keyEquivalent:"")
            item.target = self
            item.representedObject = uid
            item.state = selected == uid ? .on : .off
        }
        choice("System Default", uid:nil)
        menu.addItem(.separator())
        for output in AudioOutput.available() { choice(output.name, uid:output.uid) }
    }

    @objc private func chooseOutput(_ sender: NSMenuItem) {
        AudioOutput.selectedUID = sender.representedObject as? String
        guard let audio = player, audio.isPlaying, let url = audio.url else { return }
        let time = audio.currentTime
        audio.stop()
        do { try begin(url, cues:track, from:time) } catch { reset(); report(error) }
    }

    @objc private func demo() {
        reset()
        let url = Bundle.main.url(forResource:"Noire",withExtension:"wav")
            ?? URL(fileURLWithPath:FileManager.default.currentDirectoryPath).appendingPathComponent("Resources/Noire.wav")
        do { try begin(url, cues:nil) } catch { report(error) }
    }

    @objc private func openClip() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.audio]
        panel.beginSheetModal(for:window) { [weak self] response in
            if response == .OK, let url = panel.url { self?.play(url) }
        }
    }

    private func play(_ url: URL) {
        reset()
        let analysis = Task.detached(priority:.userInitiated) { try SpeechTrack(url:url) }
        loading = Task { [weak self] in
            do {
                let cues = try await withTaskCancellationHandler(operation:{ try await analysis.value },
                                                                onCancel:{ analysis.cancel() })
                try Task.checkCancellation()
                try self?.begin(url, cues:cues)
            } catch {
                if !Task.isCancelled { self?.report(error) }
            }
        }
    }
    private func begin(_ url: URL, cues: SpeechTrack?, from time: TimeInterval = 0) throws {
        let audio = try AVAudioPlayer(contentsOf:url)
        if let uid = AudioOutput.selectedUID {
            guard AudioOutput.available().contains(where: { $0.uid == uid }) else {
                throw OutputError.unavailable
            }
            audio.currentDevice = uid
            guard audio.currentDevice == uid else { throw OutputError.unavailable }
        }
        if time > 0 { audio.currentTime = time }
        guard audio.play() else { throw CocoaError(.fileReadCorruptFile) }
        player = audio; track = cues; start = now
    }
    private enum OutputError: LocalizedError {
        case unavailable
        var errorDescription: String? { "Reconnect the device or choose a different one in Face → Audio Output." }
    }
    private func report(_ error: Error) {
        let alert = NSAlert(error:error)
        alert.messageText = "Couldn’t play this clip"
        alert.informativeText = error.localizedDescription + " Try a WAV, AIFF, M4A or MP3 file."
        if error is OutputError {
            alert.messageText = "BMO’s audio output is unavailable"
            alert.informativeText = "Reconnect the device or choose a different one in Face → Audio Output."
        }
        alert.beginSheetModal(for:window)
    }
}

@main
enum FaceApp {
    @MainActor static func main() {
        // A worker exiting while a mic buffer is queued should report an error, not kill the app.
        signal(SIGPIPE, SIG_IGN)
        let app = NSApplication.shared
        let controller = Controller()
        app.setActivationPolicy(.regular)
        app.delegate = controller
        withExtendedLifetime(controller) { app.run() }
    }
}
