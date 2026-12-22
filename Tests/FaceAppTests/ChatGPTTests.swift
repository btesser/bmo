import AVFoundation
import BMOFace
import XCTest
@testable import FaceApp

final class ChatGPTTests: XCTestCase {
    @MainActor func testOnlyFinalSpeech() async {
        XCTAssertFalse(ChatGPT.isAnswer(["phase":"commentary"]))
        XCTAssertFalse(ChatGPT.isAnswer(["phase":"partial_answer"]))
        XCTAssertTrue(ChatGPT.isAnswer(["phase":"final_answer"]))
        XCTAssertTrue(ChatGPT.isAnswer([:]))
    }

    @MainActor func testConfirmations() async {
        let client = ChatGPT()
        let method = "mcpServer/elicitation/request"
        let request: ChatGPT.Object = ["mode":"form", "message":"Allow?", "requestedSchema":["properties":ChatGPT.Object()]]
        XCTAssertEqual(client.approval(method, request)?["action"] as? String, "decline")
        client.confirm = { _,message in message == "Allow?" }
        XCTAssertEqual(client.approval(method, request)?["action"] as? String, "accept")
        var form = request
        form["requestedSchema"] = ["properties":["email":["type":"string"]]]
        XCTAssertEqual(client.approval(method, form)?["action"] as? String, "decline")
        XCTAssertEqual(client.approval(method, ["mode":"url"])?["action"] as? String, "decline")
        XCTAssertNil(client.approval("unknown", [:]))
        XCTAssertEqual(client.approval("item/commandExecution/requestApproval", ["command":"other"])?["decision"] as? String, "decline")
    }

    @MainActor func testSignedInT3() async throws {
        guard ProcessInfo.processInfo.environment["BMO_TEST_CHATGPT"] == "1" else {
            throw XCTSkip("Set BMO_TEST_CHATGPT=1 to run a live, read-only T3 check.")
        }
        let client = Conversation(key:nil, connected:true)
        defer { client.clear() }
        var calls = [String]()
        client.activity = { calls.append($0) }
        let answer = try await client.answer("""
            Read-only connection check. Use the connected T3 Code plugin's t3_environment_read
            and t3_environment_links. Report the host and reachable linked machine names.
            Then verify the local T3 CLI can list threads for /example/bmo using
            t3 thread list --project /example/bmo --json piped into a count only.
            Do not show thread details, start work or make changes.
            """)
        print("T3 check:",answer)
        XCTAssertFalse(answer.isEmpty)
        XCTAssertTrue(calls.contains("t3_code.t3_environment_read"), "Observed \(calls)")
        XCTAssertTrue(calls.contains("Mac"), "Observed \(calls)")
        let followup = try await client.answer("Repeat just the host name you found with the plugin. No tool calls.")
        print("Follow-up:",followup)
        XCTAssertFalse(followup.isEmpty)
    }

    @MainActor func testConnectedSpeech() async throws {
        guard ProcessInfo.processInfo.environment["BMO_TEST_CHATGPT_VOICE"] == "1" else {
            throw XCTSkip("Set BMO_TEST_CHATGPT_VOICE=1 for the signed-in voice test.")
        }
        let script = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Resources/assistant.py")
        let finished = expectation(description:"Spoken T3 result")
        let session = VoiceSession(key:nil,
            typed:"Read the T3 Code plugin host with t3_environment_read. Say only its name. Make no changes.",
            connected:true, script:script)
        defer { session.stop() }
        var calls = [String]()
        session.conversation.activity = { calls.append($0) }
        session.failed = { error in XCTFail(error.localizedDescription); finished.fulfill() }
        session.play = { _, track in
            XCTAssertTrue(calls.contains("t3_code.t3_environment_read"), "Observed \(calls)")
            XCTAssertGreaterThan(track.duration, 0.2)
            finished.fulfill()
        }
        session.start()
        await fulfillment(of:[finished], timeout:120)
    }

    @MainActor func testHandsFreeQuestionAndFollowUp() async throws {
        guard ProcessInfo.processInfo.environment["BMO_TEST_CHATGPT_VOICE"] == "1",
              let path = ProcessInfo.processInfo.environment["BMO_TEST_RECORDINGS"] else {
            throw XCTSkip("Set BMO_TEST_CHATGPT_VOICE=1 and BMO_TEST_RECORDINGS for the live hands-free test.")
        }
        let script = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Resources/assistant.py")
        let finished = expectation(description:"Returned to standby after a spoken follow-up")
        var names = ["question", "followup", "sleep"]
        let session = VoiceSession(key:nil, connected:true, script:script) { sender in
            let name = try XCTUnwrap(names.first)
            names.removeFirst()
            let url = URL(fileURLWithPath:path).appendingPathComponent(name + ".wav")
            let file = try AVAudioFile(forReading:url)
            let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat:file.processingFormat, frameCapacity:4096))
            while file.framePosition < file.length {
                try file.read(into:buffer)
                sender.audio(buffer)
            }
        }
        defer { session.stop() }
        var replies = 0
        session.conversation.confirm = { title, _ in
            XCTFail("Unexpected confirmation: \(title)")
            return false
        }
        session.play = { [weak session] _, track in
            XCTAssertGreaterThan(track.duration, 0.2)
            replies += 1
            XCTAssertEqual(session?.playbackFinished(), true)
        }
        session.changed = { state in
            if state == .standby && names.isEmpty { finished.fulfill() }
        }
        session.failed = { error in XCTFail(error.localizedDescription); finished.fulfill() }
        session.start()
        await fulfillment(of:[finished], timeout:120)
        XCTAssertEqual(replies, 2)
    }
}
