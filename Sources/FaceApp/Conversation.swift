import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

struct VoiceError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

@MainActor
final class Conversation {
    private let key: String?
    private let connected: Bool
    var confirm: (String, String) -> Bool = { _,_ in false }
    var activity: (String) -> Void = { _ in }
    private var client: ChatGPT?
    private var history: [[String: String]] = []
    private static let instructions = """
    You are BMO, a curious, kind little game console having a spoken conversation with your friend.
    Answer directly, in playful, natural English. Keep each turn to one or two short sentences,
    usually under 35 words. Use plain speech without stage directions, lists, markdown or emoji.
    Don't claim to see your surroundings or control devices.
    """

    init(key: String?, connected: Bool = false) {
        self.key = key
        self.connected = connected
    }

    func clear() {
        client?.stop()
        client = nil
        history.removeAll()
    }

    func answer(_ question: String) async throws -> String {
        let messages = history + [["role":"user", "content":question]]
        let result: String
        if connected {
            let session = client ?? ChatGPT()
            client = session
            session.confirm = confirm
            session.activity = activity
            result = try await session.answer(question)
        } else if let key {
            var request = URLRequest(url: URL(string:"https://api.openai.com/v1/responses")!)
            request.httpMethod = "POST"
            request.timeoutInterval = 30
            request.setValue("Bearer \(key)", forHTTPHeaderField:"Authorization")
            request.setValue("application/json", forHTTPHeaderField:"Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: [
                "model":"gpt-5.4-mini", "store":false, "instructions":Self.instructions,
                "input":messages, "max_output_tokens":160
            ])
            let (data, response) = try await URLSession.shared.data(for:request)
            result = try Self.reply(data, status:(response as? HTTPURLResponse)?.statusCode ?? 0)
        } else {
            #if canImport(FoundationModels)
            if #available(macOS 26, *), SystemLanguageModel.default.isAvailable {
                let session = LanguageModelSession(instructions:Self.instructions)
                let dialogue = messages.map { item in
                    (item["role"] == "user" ? "Friend" : "BMO") + ": " + (item["content"] ?? "")
                }.joined(separator:"\n")
                result = try await session.respond(to:dialogue, options:GenerationOptions(maximumResponseTokens:160)).content
            } else { throw Self.unavailable }
            #else
            throw Self.unavailable
            #endif
        }
        try Task.checkCancellation()
        let text = String(result.trimmingCharacters(in:.whitespacesAndNewlines)
            .replacingOccurrences(of:"^BMO:\\s*", with:"", options:.regularExpression).prefix(550))
        guard text.contains(where:{ $0.isLetter || $0.isNumber }) else {
            throw VoiceError("The model returned no speech. Try asking again.")
        }
        if !connected { history = Array((messages + [["role":"assistant", "content":text]]).suffix(8)) }
        return text
    }

    private static let unavailable = VoiceError("Enable Apple Intelligence on macOS 26 or newer, or choose Face → Use OpenAI API Key…")

    static func reply(_ data: Data, status: Int) throws -> String {
        guard status == 200 else {
            if status == 401 { throw VoiceError("OpenAI rejected the key. Choose Face → Use OpenAI API Key… to replace it.") }
            if status == 429 { throw VoiceError("OpenAI rate or usage limit reached. Check your API billing or try again later.") }
            throw VoiceError("OpenAI could not answer (HTTP \(status)).")
        }
        struct Response: Decodable {
            struct Output: Decodable {
                struct Part: Decodable { let type: String; let text: String? }
                let content: [Part]?
            }
            let output: [Output]
        }
        return try JSONDecoder().decode(Response.self, from:data).output
            .flatMap { $0.content ?? [] }.filter { $0.type == "output_text" }
            .compactMap { $0.text }.joined(separator:" ")
    }
}
