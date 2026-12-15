import SwiftUI

struct AssistantView: View {
    @EnvironmentObject private var store: AppStore
    @StateObject private var assistant: AssistantStore
    @State private var draft: String
    @State private var includeDiary = false
    @State private var showingHistory = false
    @State private var showingAbout = false
    @State private var clearing = false
    @State private var previewInitialized = false
    @FocusState private var writing: Bool
    private let initialQuestion: String
    private let starters = [("sunrise", "三餐怎么搭", "我是小白，想先把一天三餐吃规律，可以怎么开始？"),
                            ("takeoutbag.and.cup.and.straw", "外卖怎么选", "今天想点外卖，帮我看看怎么搭配更合适。"),
                            ("figure.strengthtraining.traditional", "训练后吃什么", "训练后的晚餐怎么搭，才能兼顾饱腹和恢复？")]

    init(initialQuestion: String = "") {
        self.initialQuestion = initialQuestion; _draft = State(initialValue: initialQuestion)
        #if DEBUG
        if let screen = PreviewLaunch.screen, ["assistant-history", "assistant-conversation"].contains(screen) {
            _assistant = StateObject(wrappedValue: AssistantStore.preview())
        } else { _assistant = StateObject(wrappedValue: AssistantStore.shared) }
        #else
        _assistant = StateObject(wrappedValue: AssistantStore.shared)
        #endif
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 22) {
                    if assistant.messages.isEmpty { welcome }
                    ForEach(assistant.messages) { message in messageRow(message) }
                    if assistant.isSending {
                        HStack(spacing: 10) {
                            ProgressView(); Text("在帮你想怎么搭…").font(.subheadline).foregroundStyle(.secondary)
                            Spacer(); Button("停止") { assistant.stopResponse() }.frame(minHeight: 44)
                        }
                    }
                    if let error = assistant.error { errorCard(error) }
                    Color.clear.frame(height: 1).id("assistant-bottom")
                }.padding(20).frame(maxWidth: 680).frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: assistant.messages.last?.id) { _, _ in scrollToLatest(proxy) }
            .onChange(of: assistant.currentConversationID) { _, _ in scrollToLatest(proxy) }
            .onChange(of: assistant.error) { _, value in if value != nil { scrollToLatest(proxy) } }
        }
        .background(ShiyiStyle.background)
        .navigationTitle("问食宜").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { writing = false; showingHistory = true } label: { Label("历史", systemImage: "clock.arrow.circlepath") }
                    .accessibilityIdentifier("assistant-history")
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button { newConversation() } label: { Label("新对话", systemImage: "square.and.pencil") }
                    .accessibilityIdentifier("assistant-new")
                Menu {
                    Button("关于食宜助手", systemImage: "info.circle") { showingAbout = true }
                    Button("清空全部本机对话", systemImage: "trash", role: .destructive) { clearing = true }
                } label: { Image(systemName: "ellipsis.circle").accessibilityLabel("更多助手选项") }
            }
        }
        .safeAreaInset(edge: .bottom) { composer }
        .sheet(isPresented: $showingHistory) {
            AssistantHistoryView(assistant: assistant) { id in
                assistant.openConversation(id); draft = ""; includeDiary = false; writing = false
            }
        }
        .sheet(isPresented: $showingAbout) { about }
        .confirmationDialog("清空全部本机助手对话？", isPresented: $clearing, titleVisibility: .visible) {
            Button("清空全部对话", role: .destructive) { assistant.clearHistory(); draft = ""; includeDiary = false }
            Button("取消", role: .cancel) {}
        } message: { Text("会删除这台设备上的历史对话，饮食记录保留。已发送到服务的内容无法撤回。") }
        .onAppear {
            newConversation(question: initialQuestion)
            #if DEBUG
            if !previewInitialized {
                if PreviewLaunch.screen == "assistant-conversation", let id = assistant.history.first?.id { assistant.openConversation(id) }
                if PreviewLaunch.screen == "assistant-history" { showingHistory = true }
                previewInitialized = true
            }
            #endif
        }
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 12) {
                PlateSymbol(symbol: "leaf.fill", size: 48)
                VStack(alignment: .leading, spacing: 4) {
                    Text("食宜 · AI 饮食指导").font(.headline)
                    Text("从这一餐开始，慢慢找到适合你的吃法。")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Text("今天吃饭，有什么想聊的？").font(.title2.weight(.semibold))
            Text("说说你想吃什么，或者今天遇到的小困扰。")
                .font(.subheadline).foregroundStyle(.secondary)
            ForEach(starters, id: \.1) { item in
                Button { draft = item.2; writing = true } label: {
                    HStack(spacing: 12) {
                        Image(systemName: item.0).frame(width: 26).foregroundStyle(ShiyiStyle.green)
                        Text(item.1).foregroundStyle(.primary); Spacer()
                        Image(systemName: "arrow.up.left").font(.caption).foregroundStyle(.secondary)
                    }.padding(16).background(ShiyiStyle.surface, in: RoundedRectangle(cornerRadius: 18))
                }.buttonStyle(.plain)
            }
            Text("新的对话从这里开始，之前的交流可以在左上角“历史”里找到。")
                .font(.caption).foregroundStyle(.secondary)
        }.padding(.vertical, 12).accessibilityIdentifier("assistant-welcome")
    }

    private func messageRow(_ message: AssistantMessage) -> some View {
        HStack(alignment: .top) {
            if message.role == "user" { Spacer(minLength: 40) }
            VStack(alignment: .leading, spacing: 10) {
                if message.role == "assistant" {
                    Label("食宜", systemImage: "leaf.fill").font(.caption.weight(.medium)).foregroundStyle(ShiyiStyle.green)
                }
                Text(verbatim: message.role == "assistant" ? AssistantText.plain(message.content) : message.content)
                    .font(.body).lineSpacing(5).textSelection(.enabled)
                    .accessibilityIdentifier(message.role == "assistant" ? "assistant-reply" : "assistant-user-message")
            }
            .padding(16)
            .background(message.role == "user" ? ShiyiStyle.pale : ShiyiStyle.surface, in: RoundedRectangle(cornerRadius: 20))
            if message.role != "user" { Spacer(minLength: 12) }
        }
    }

    private func errorCard(_ error: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(error).font(.footnote).foregroundStyle(.secondary)
            if let last = assistant.messages.last, last.role == "user", !assistant.isSending {
                Button("编辑后再发送") { draft = last.content; writing = true }
            }
        }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(ShiyiStyle.surface, in: RoundedRectangle(cornerRadius: 18))
    }

    private var composer: some View {
        VStack(spacing: 10) {
            Toggle("参考今天的饮食记录与偏好", isOn: $includeDiary).font(.caption)
                .accessibilityIdentifier("assistant-include-diary")
            if includeDiary {
                Text("本次附带饮食方向、过敏原和今日餐食文字，不包含体重、腰围。")
                    .font(.caption2).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(alignment: .bottom, spacing: 10) {
                TextField("聊聊你这一餐…", text: $draft, axis: .vertical).lineLimit(1...4).focused($writing)
                    .padding(12).background(ShiyiStyle.surface, in: RoundedRectangle(cornerRadius: 16))
                    .accessibilityIdentifier("assistant-question")
                Button {
                    assistant.send(draft, context: includeDiary ? diaryContext : nil)
                    if assistant.isSending { draft = ""; writing = false }
                    else if assistant.error != nil { writing = false }
                } label: { Image(systemName: "arrow.up.circle.fill").font(.system(size: 34)).frame(minWidth: 44, minHeight: 44) }
                    .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || draft.count > 2000 || assistant.isSending)
                    .accessibilityLabel("发送问题").accessibilityIdentifier("assistant-send")
            }
            if draft.count > 2000 { Text("问题请控制在 2000 字以内，文字已为你保留。").font(.caption).foregroundStyle(.red) }
            Text("AI 饮食参考 · 对话保存在本机").font(.caption2).foregroundStyle(.secondary)
        }.padding(.horizontal, 18).padding(.vertical, 10).background(.regularMaterial)
    }

    private var about: some View {
        NavigationStack {
            List {
                Section("食宜 · AI 饮食指导") { Text("可以交流日常三餐、外食搭配和记录方法。建议可能有误，不替代诊疗或个人营养评估。") }
                Section("你的对话") { Text("历史保存在这台设备上。仅在主动发送时提交问题和当前对话上下文；打开新的对话不会附带其他对话。饮食记录与偏好需要单独开启，体重和腰围不会随问题发送。") }
            }.navigationTitle("关于助手").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { showingAbout = false } } }
        }
    }

    private func newConversation(question: String = "") {
        assistant.startNewConversation(); draft = question; includeDiary = false; writing = false
    }
    private func scrollToLatest(_ proxy: ScrollViewProxy) {
        DispatchQueue.main.async { proxy.scrollTo("assistant-bottom", anchor: .bottom) }
    }
    private var diaryContext: String {
        let p = store.profile ?? Profile()
        let foods = store.entries().map { "\($0.kind.rawValue)：\($0.name)" }.joined(separator: "；")
        let context = "日期：\(Date.now.formatted(.dateTime.year().month().day()))；方向：\(p.directionTitle)；需避开：\(p.allergens.map(\.title).sorted().joined(separator: "、"))；今天已记餐食：\(foods.isEmpty ? "暂无" : foods)"
        return String(context.prefix(6000))
    }
}

private struct AssistantHistoryView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var assistant: AssistantStore
    let select: (UUID) -> Void
    @State private var query = ""
    @State private var deleting: AssistantConversation?
    private var matches: [AssistantConversation] {
        let value = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return assistant.history.filter { value.isEmpty || $0.messages.contains { $0.content.localizedCaseInsensitiveContains(value) } }
    }
    var body: some View {
        NavigationStack {
            List {
                if assistant.history.isEmpty {
                    ContentUnavailableView("还没有历史对话", systemImage: "bubble.left.and.bubble.right", description: Text("聊过的内容会保存在这里，之后可以接着聊。"))
                } else if matches.isEmpty { ContentUnavailableView.search(text: query) }
                else {
                    ForEach(matches) { conversation in
                        Button { select(conversation.id); dismiss() } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(conversation.title).font(.headline).foregroundStyle(.primary).lineLimit(2)
                                Text(conversation.preview).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                                HStack {
                                    if conversation.imported { Text("从旧版保留") }
                                    else { Text(conversation.updatedAt, format: .dateTime.month().day().hour().minute()) }
                                    Spacer(); Text("\(conversation.messages.count)条消息")
                                }.font(.caption).foregroundStyle(.secondary)
                            }.padding(.vertical, 5)
                        }.accessibilityIdentifier("assistant-history-row")
                            .swipeActions { Button("删除", role: .destructive) { deleting = conversation } }
                    }
                }
            }
            .searchable(text: $query, prompt: "搜索对话内容")
            .navigationTitle("历史对话").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("关闭") { dismiss() } } }
            .confirmationDialog("删除这段本机对话？", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
                Button("删除这段对话", role: .destructive) { if let id = deleting?.id { assistant.deleteConversation(id) }; deleting = nil }
                Button("取消", role: .cancel) { deleting = nil }
            } message: { Text("其他对话与饮食记录会保留。") }
        }
    }
}
