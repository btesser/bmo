import AVFoundation
import BMOFace
import XCTest
@testable import FaceApp

final class ConversationTests: XCTestCase {
    private var resources: URL {
        URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Resources")
    }

    func testWaitingLines() throws {
        let waiting = resources.appendingPathComponent("Waiting")
        try XCTSkipUnless(FileManager.default.fileExists(atPath:waiting.path),
                          "Run Tools/render_waiting.py to create the waiting lines")
        var lines = WaitingLines(directory:waiting)
        let first = try (0..<15).map { _ in try XCTUnwrap(lines.next()) }
        XCTAssertEqual(Set(first).count, 15)
        XCTAssertNotEqual(lines.next(), first.last)
        for url in first {
            let track = try SpeechTrack(url:url)
            XCTAssertTrue((0.8...2.4).contains(track.duration))
            XCTAssertGreaterThan(Set(track.cues.map(\.mouth)).count, 3)
            XCTAssertEqual(track.cue(at:track.duration - 0.01).mouth, .closed)
        }
        var empty = WaitingLines(directory:nil)
        XCTAssertNil(empty.next())
    }

    @MainActor func testOpenAIResponse() async throws {
        let data = Data(#"{"output":[{"type":"reasoning"},{"content":[{"type":"output_text","text":"Hello!"}]}]}"#.utf8)
        XCTAssertEqual(try Conversation.reply(data, status:200), "Hello!")
        XCTAssertThrowsError(try Conversation.reply(data, status:401))
        XCTAssertThrowsError(try Conversation.reply(data, status:429))
    }

    @MainActor func testSpokenTurns() async throws {
        guard let path = ProcessInfo.processInfo.environment["BMO_TEST_RECORDINGS"] else {
            throw XCTSkip("Set BMO_TEST_RECORDINGS to the speech-fixtures.py output folder for the local model test.")
        }
        let directory = URL(fileURLWithPath:path)
        let script = resources.appendingPathComponent("assistant.py")
        let finished = expectation(description:"BMO returns to standby")
        var recordings = [["distractor","question"], ["followup"], ["sleep"]]
        let session = VoiceSession(key:nil, script:script) { sender in
            for name in recordings.removeFirst() {
                let file = try AVAudioFile(forReading:directory.appendingPathComponent(name + ".wav"))
                let buffer = AVAudioPCMBuffer(pcmFormat:file.processingFormat, frameCapacity:4096)!
                while file.framePosition < file.length {
                    try file.read(into:buffer)
                    sender.audio(buffer)
                }
            }
        }
        defer { session.stop() }
        var count = 0
        var lines = WaitingLines(directory:resources.appendingPathComponent("Waiting"))
        var waitingCount = 0
        var playing = false
        session.nextWaitingLine = { lines.next() }
        session.changed = { state in
            print("Voice session", state.rawValue)
            if state == .standby && count == 2 { finished.fulfill() }
        }
        session.failed = { error in XCTFail(error.localizedDescription); finished.fulfill() }
        session.play = { url, track in
            XCTAssertFalse(playing, "A reply interrupted the waiting line")
            if session.state == .thinking {
                waitingCount += 1
                XCTAssertEqual(waitingCount, count + 1)
                XCTAssertEqual(url.deletingLastPathComponent().lastPathComponent, "Waiting")
                // Exercise a reply arriving during playback and one arriving after it.
                playing = true
                let delay: UInt64 = waitingCount == 1 ? 6_000_000_000 : 100_000_000
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds:delay)
                    XCTAssertEqual(session.state, .thinking)
                    playing = false
                    XCTAssertTrue(session.playbackFinished())
                }
                return
            }
            XCTAssertEqual(session.state, .speaking)
            count += 1
            let player = try AVAudioPlayer(contentsOf:url)
            XCTAssertEqual(track.duration, player.duration, accuracy:0.02)
            XCTAssertGreaterThan(Set(track.cues.map(\.mouth)).count, 3)
            let copy = directory.appendingPathComponent("reply-\(count).wav")
            try Data(contentsOf:url).write(to:copy)
            XCTAssertTrue(session.playbackFinished())
        }
        session.start()
        await fulfillment(of:[finished], timeout:60)
        session.play = { _,_ in }
        XCTAssertEqual(count, 2)
        XCTAssertEqual(waitingCount, 2)
        XCTAssertTrue(recordings.isEmpty)
    }
}
