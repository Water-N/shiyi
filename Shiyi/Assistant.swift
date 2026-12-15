import Foundation
import Combine
import Security

struct AssistantMessage: Codable, Identifiable, Equatable {
    var id = UUID()
    let role: String
    let content: String
}

enum AssistantConnection {
    static func serviceURL(_ text: String) -> URL? {
        guard let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
              let host = url.host?.lowercased(), !host.isEmpty, url.user == nil, url.password == nil,
              url.query == nil, url.fragment == nil,
              let path = URLComponents(url: url, resolvingAgainstBaseURL: false)?.percentEncodedPath,
              path.range(of: "^(?:/[A-Za-z0-9_-]+)*/?$", options: .regularExpression) != nil,
              !["chat", "session", "health"].contains(url.lastPathComponent) else { return nil }
        if url.scheme == "https" { return url }
        let numbers = host.split(separator: ".").compactMap { Int($0) }
        let localIP = numbers.count == 4 && numbers.allSatisfy { (0...255).contains($0) } &&
            (numbers[0] == 10 || numbers[0] == 127 || (numbers[0] == 192 && numbers[1] == 168) ||
             (numbers[0] == 172 && (16...31).contains(numbers[1])))
        guard url.scheme == "http", localIP || host == "localhost" || host.hasSuffix(".local") else { return nil }
        return url
    }

    static var deploymentURL: URL? {
        // CI UI previews never use the deployed service or spend real model quota.
        #if DEBUG
        if PreviewLaunch.screen != nil { return nil }
        #endif
        return serviceURL(Bundle.main.object(forInfoDictionaryKey: "ShiyiAssistantServiceURL") as? String ?? "")
    }
}

private enum AssistantKeychain {
    private static func query(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "com.shiyi.demo.assistant", kSecAttrAccount as String: account]
    }
    static func read(_ account: String) -> String? {
        var request = query(account)
        request[kSecReturnData as String] = true; request[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
    static func write(_ value: String, account: String) -> Bool {
        let data = Data(value.utf8)
        let result = SecItemUpdate(query(account) as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if result == errSecSuccess { return true }
        guard result == errSecItemNotFound else { return false }
        var item = query(account)
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }
    static func remove(_ account: String) { SecItemDelete(query(account) as CFDictionary) }
}

enum AssistantFailure: LocalizedError {
    case message(String)
    case response(Int, String)
    var errorDescription: String? {
        switch self { case .message(let text), .response(_, let text): return text }
    }
}

struct AssistantSession: Codable {
    let access_token: String
    let expires_at: Double
}
private struct CachedAssistantSession: Codable {
    let service: String
    let session: AssistantSession
}
private struct AssistantServiceError: Decodable { let error: String }
private struct AssistantResponse: Decodable { let reply: String }
private struct AssistantRequest: Encodable {
    struct Message: Encodable { let role: String; let content: String }
    let messages: [Message]
    let context: String?
}

enum AssistantHTTP {
    static func request<T: Decodable>(_ request: URLRequest, using session: URLSession) async throws -> T {
        let (data, response) = try await session.data(for: request)
        guard data.count <= 200_000, let http = response as? HTTPURLResponse else {
            throw AssistantFailure.message("助手返回内容异常，请稍后重试。")
        }
        guard http.statusCode == 200 else {
            let serviceError = try? JSONDecoder().decode(AssistantServiceError.self, from: data)
            throw AssistantFailure.response(http.statusCode, serviceError.map { String($0.error.prefix(500)) } ?? "助手暂时无法回答，请稍后重试。")
        }
        return try JSONDecoder().decode(T.self, from: data)
    }

    static func openSession(at base: URL, installationID: String, using session: URLSession) async throws -> AssistantSession {
        var request = URLRequest(url: base.appendingPathComponent("session"))
        request.httpMethod = "POST"; request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(["installation_id": installationID])
        let result: AssistantSession = try await self.request(request, using: session)
        guard !result.access_token.isEmpty, result.access_token.count <= 512,
              result.expires_at > Date.now.timeIntervalSince1970 else { throw AssistantFailure.message("助手会话暂时不可用，请重试。") }
        return result
    }
}

@MainActor
final class AssistantStore: ObservableObject {
    static let shared = AssistantStore()
    static let historyKey = "shiyi.assistant.conversations.v1"
    static let legacyHistoryKey = "shiyi.assistant.history"
    @Published private(set) var conversations: [AssistantConversation] = []
    @Published private(set) var currentConversationID: UUID?
    @Published private(set) var isSending = false
    @Published var error: String?
    var messages: [AssistantMessage] { conversations.first { $0.id == currentConversationID }?.messages ?? [] }
    var history: [AssistantConversation] { conversations.sorted { $0.updatedAt > $1.updatedAt } }
    private var task: Task<Void, Never>?
    private var generation = UUID()
    private let defaults: UserDefaults?
    private let serviceURL: URL?
    private var canWriteHistory = true

    init(defaults: UserDefaults? = .standard, serviceURL: URL? = AssistantConnection.deploymentURL) {
        self.defaults = defaults; self.serviceURL = serviceURL
        // Retire the old user-entered connection without changing conversation history.
        defaults?.removeObject(forKey: "shiyi.assistant.address")
        if let data = defaults?.data(forKey: Self.historyKey) {
            if let saved = try? JSONDecoder().decode(SavedAssistantConversations.self, from: data), saved.version == 1,
               Set(saved.conversations.map(\.id)).count == saved.conversations.count {
                conversations = saved.conversations
            } else {
                canWriteHistory = false; error = "历史对话暂时无法读取，原数据已保留。"
            }
        } else if let data = defaults?.data(forKey: Self.legacyHistoryKey) {
            if let saved = try? JSONDecoder().decode([AssistantMessage].self, from: data) {
                if !saved.isEmpty { conversations = [AssistantConversation(imported: true, messages: saved)] }
                if persist() { defaults?.removeObject(forKey: Self.legacyHistoryKey) }
            } else {
                canWriteHistory = false; error = "历史对话暂时无法读取，原数据已保留。"
            }
        }
    }

    func startNewConversation() {
        cancel(); currentConversationID = nil
        error = canWriteHistory ? nil : "历史对话暂时无法读取，原数据已保留。"
    }

    func openConversation(_ id: UUID) {
        guard conversations.contains(where: { $0.id == id }) else { return }
        cancel(); currentConversationID = id
        error = messages.last?.role == "user" ? "这条问题还没有回答，可以重新编辑后发送。" : nil
    }

    func deleteConversation(_ id: UUID) {
        guard canWriteHistory else { return }
        if currentConversationID == id { startNewConversation() }
        conversations.removeAll { $0.id == id }; persist()
    }

    private func accessToken(at base: URL, using session: URLSession, renew: Bool = false) async throws -> String {
        try Task.checkCancellation()
        if !renew, let raw = AssistantKeychain.read("managed-session"),
           let cached = try? JSONDecoder().decode(CachedAssistantSession.self, from: Data(raw.utf8)),
           cached.service == base.absoluteString, cached.session.expires_at > Date.now.timeIntervalSince1970 + 60 {
            return cached.session.access_token
        }
        let existing = AssistantKeychain.read("installation-id")
        let identity = existing.flatMap(UUID.init(uuidString:))?.uuidString ?? UUID().uuidString
        guard AssistantKeychain.write(identity, account: "installation-id") else {
            throw AssistantFailure.message("暂时无法建立助手会话，请稍后重试。")
        }
        let opened = try await AssistantHTTP.openSession(at: base, installationID: identity, using: session)
        let cached = CachedAssistantSession(service: base.absoluteString, session: opened)
        let data = try JSONEncoder().encode(cached)
        guard AssistantKeychain.write(String(decoding: data, as: UTF8.self), account: "managed-session") else {
            throw AssistantFailure.message("暂时无法保存助手会话，请稍后重试。")
        }
        return opened.access_token
    }

    func send(_ text: String, context: String? = nil) {
        let question = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !isSending, !question.isEmpty, question.count <= 2000 else { return }
        guard canWriteHistory else { error = "历史对话暂时无法读取，原数据已保留。"; return }
        guard let base = serviceURL else {
            error = "助手正在准备中，请稍后再试。"; return
        }
        if currentConversationID == nil {
            let conversation = AssistantConversation()
            conversations.append(conversation); currentConversationID = conversation.id
        }
        guard let conversationID = currentConversationID,
              let index = conversations.firstIndex(where: { $0.id == conversationID }) else { return }
        conversations[index].messages.append(AssistantMessage(role: "user", content: question))
        conversations[index].updatedAt = .now
        persist(); isSending = true; error = nil
        let body = AssistantRequest(messages: AssistantText.requestMessages(messages).map { .init(role: $0.role, content: $0.content) }, context: context)
        let currentGeneration = UUID(); generation = currentGeneration
        task = Task { [weak self] in
            guard let self else { return }
            do {
                let configuration = URLSessionConfiguration.ephemeral
                configuration.urlCache = nil; configuration.httpShouldSetCookies = false
                let session = URLSession(configuration: configuration, delegate: NoAssistantRedirects(), delegateQueue: nil)
                defer { session.invalidateAndCancel() }
                var credential = try await self.accessToken(at: base, using: session)
                var request = URLRequest(url: base.appendingPathComponent("chat"))
                request.httpMethod = "POST"; request.timeoutInterval = 55
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                request.httpBody = try JSONEncoder().encode(body)
                request.setValue("Bearer " + credential, forHTTPHeaderField: "Authorization")
                try Task.checkCancellation()
                let result: AssistantResponse
                do { result = try await AssistantHTTP.request(request, using: session) }
                catch AssistantFailure.response(401, _) {
                    // Only an authentication rejection is retried; timeouts never duplicate a paid model call.
                    credential = try await self.accessToken(at: base, using: session, renew: true)
                    try Task.checkCancellation()
                    request.setValue("Bearer " + credential, forHTTPHeaderField: "Authorization")
                    result = try await AssistantHTTP.request(request, using: session)
                }
                let answer = AssistantText.plain(result.reply)
                guard !answer.isEmpty, answer.count <= 12000 else { throw AssistantFailure.message("助手没有返回有效回答，可以重新提问。") }
                guard !Task.isCancelled, self.generation == currentGeneration else { return }
                guard let index = self.conversations.firstIndex(where: { $0.id == conversationID }) else { return }
                self.conversations[index].messages.append(AssistantMessage(role: "assistant", content: answer))
                self.conversations[index].updatedAt = .now
                self.persist(); self.isSending = false; self.task = nil
            } catch {
                guard self.generation == currentGeneration else { return }
                self.isSending = false; self.task = nil
                self.error = (error is CancellationError || (error as? URLError)?.code == .cancelled) ? "已停止回答，可以修改问题后再发送。" :
                    ((error as? AssistantFailure)?.localizedDescription ?? "暂时连不上助手，请检查网络后再试。")
            }
        }
    }

    func cancel() { generation = UUID(); task?.cancel(); task = nil; isSending = false }
    func stopResponse() { guard isSending else { return }; cancel(); error = "已停止回答，可以重新编辑这个问题。" }
    func resetSession() { cancel(); AssistantKeychain.remove("managed-session"); AssistantKeychain.remove("installation-id") }
    func clearHistory() {
        cancel(); currentConversationID = nil; conversations = []; error = nil; canWriteHistory = true
        defaults?.removeObject(forKey: Self.historyKey); defaults?.removeObject(forKey: Self.legacyHistoryKey)
    }
    @discardableResult private func persist() -> Bool {
        guard canWriteHistory else { return false }
        guard let defaults else { return true }
        do {
            let data = try JSONEncoder().encode(SavedAssistantConversations(conversations: conversations))
            defaults.set(data, forKey: Self.historyKey); return true
        } catch { self.error = "这次对话暂时无法保存在本机。"; return false }
    }

    #if DEBUG
    static func preview() -> AssistantStore {
        let store = AssistantStore(defaults: nil, serviceURL: nil)
        var messages: [AssistantMessage] = []
        for index in 0..<5 {
            messages.append(AssistantMessage(role: "user", content: index == 0 ? "加班想吃黄焖鸡米饭，可以吗？" : "这餐还能怎么换着搭？"))
            messages.append(AssistantMessage(role: "assistant", content: "可以保留你想吃的口味。先看看套餐里鸡肉、米饭和配菜的实际份量；青菜只有一点时，再从店里选一份时蔬。\n\n不用把每一餐做成固定模板，吃多少可以结合今天的活动和饥饿感调整。"))
        }
        messages.append(AssistantMessage(role: "user", content: "好，那今晚就先简单一点。"))
        messages.append(AssistantMessage(role: "assistant", content: "**先这样搭**：黄焖鸡米饭，加一份你喜欢的青菜。\n\n先吃得规律、吃得舒服。下次也可以带着实际份量，我们一起看看怎么调整。"))
        store.conversations = [AssistantConversation(updatedAt: .now.addingTimeInterval(-3600), messages: [
            AssistantMessage(role: "user", content: "早餐来不及做，可以买什么？"),
            AssistantMessage(role: "assistant", content: "可以从方便买到的包子、鸡蛋、豆浆或牛奶里挑选，再按食量搭一份水果。")]),
            AssistantConversation(messages: messages)]
        return store
    }
    #endif
}

private final class NoAssistantRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
}
