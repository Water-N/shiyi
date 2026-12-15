import Foundation

struct AssistantConversation: Codable, Identifiable, Equatable {
    var id = UUID()
    var createdAt = Date.now
    var updatedAt = Date.now
    var imported = false
    var messages: [AssistantMessage] = []
    var title: String {
        let text = messages.first(where: { $0.role == "user" })?.content ?? "饮食交流"
        return String(text.split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(36))
    }
    var preview: String {
        guard let message = messages.last else { return "" }
        return String(AssistantText.plain(message.content).split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(80))
    }
}

struct SavedAssistantConversations: Codable {
    var version = 1
    var conversations: [AssistantConversation]
}

enum AssistantText {
    static func plain(_ text: String) -> String {
        var value = text.replacingOccurrences(of: "(?m)^\\s*[*＊+-]\\s+", with: "· ", options: .regularExpression)
        value = value.replacingOccurrences(of: "(?<=\\d)\\s*\\*\\s*(?=\\d)", with: " × ", options: .regularExpression)
        value = value.replacingOccurrences(of: "*", with: "").replacingOccurrences(of: "＊", with: "")
        value = value.replacingOccurrences(of: "(?m)^\\s*#{1,6}\\s*", with: "", options: .regularExpression)
        value = value.replacingOccurrences(of: "`", with: "")
        return value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // Keep the full local history. Only complete turns and the latest question enter a request.
    static func requestMessages(_ messages: [AssistantMessage]) -> [AssistantMessage] {
        var result: [AssistantMessage] = []
        for message in messages {
            if message.role == "user" {
                if result.last?.role == "user" { result.removeLast() }
                result.append(message)
            } else if message.role == "assistant", result.last?.role == "user" { result.append(message) }
        }
        result = Array(result.suffix(20))
        if result.first?.role == "assistant" { result.removeFirst() }
        return result
    }
}
