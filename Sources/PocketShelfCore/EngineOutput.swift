import Foundation

enum EnginePrompt: Equatable {
    case appleID, password, code, codeRetry, keychainPassphrase
}

struct EngineMessage: Decodable, Equatable {
    struct App: Decodable, Equatable {
        let id: Int
        let bundleID: String?
        let name: String?
        let version: String?
        let price: Double?
        let platforms: [String]?
    }

    var success: Bool?
    var error: String?
    var name: String?
    var email: String?
    var output: String?
    var totalCount: Int?
    var apps: [App]?
}

enum EngineEvent: Equatable {
    case prompt(EnginePrompt)
    case progress(Double)
    case message(EngineMessage)
}

/// Turns the engine's mixed terminal output (JSON lines, a redrawn progress
/// bar, and unterminated prompts) into events, whatever the chunk boundaries.
struct EngineOutputParser {
    private var pending = Data()

    mutating func feed(_ chunk: Data) -> [EngineEvent] {
        pending.append(chunk)
        var events: [EngineEvent] = []
        while let end = pending.firstIndex(where: { $0 == 0x0A || $0 == 0x0D }) {
            let line = pending[pending.startIndex..<end]
            if let event = Self.event(for: line) { events.append(event) }
            pending = Data(pending[pending.index(after: end)...])
        }
        // JSON lines can quote anything, so only bare text can be a prompt.
        let tail = String(decoding: pending, as: UTF8.self)
        if !tail.contains("{\""), let prompt = Self.prompt(in: tail) {
            pending.removeAll()
            events.append(.prompt(prompt))
        }
        return events
    }

    private static func prompt(in text: String) -> EnginePrompt? {
        guard text.hasSuffix(": ") else { return nil }
        if text.contains("enter Apple ID (") { return .appleID }
        if text.contains("enter password: ") { return .password }
        if text.contains("enter 2FA code: ") { return .code }
        if text.contains("invalid 2FA code") { return .codeRetry }
        if text.contains("enter passphrase to unlock") { return .keychainPassphrase }
        return nil
    }

    private static func event(for line: Data) -> EngineEvent? {
        let text = String(decoding: line, as: UTF8.self)
        if let start = text.range(of: "{\""),
           let message = try? JSONDecoder().decode(EngineMessage.self, from: Data(text[start.lowerBound...].utf8)) {
            return .message(message)
        }
        if let label = text.range(of: "downloading"),
           let number = text.range(of: "[0-9]{1,3}(?=%)", options: .regularExpression, range: label.upperBound..<text.endIndex),
           let percent = Double(text[number]) {
            return .progress(min(percent, 100) / 100)
        }
        return nil
    }
}
