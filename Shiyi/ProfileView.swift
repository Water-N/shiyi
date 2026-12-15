import SwiftUI
import UniformTypeIdentifiers

struct RecordExport: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data
    init(json: String) { data = Data(json.utf8) }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

struct ProfileView: View {
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var weather: WeatherStore
    @State private var editing = false
    @State private var exporting = false
    @State private var confirmingReset = false
    private var profile: Profile { store.profile ?? Profile() }
    private var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "体验版" }

    var body: some View {
        Form {
            Section {
                HStack(spacing: 16) {
                    Image(systemName: "leaf.fill").font(.title).foregroundStyle(ShiyiStyle.green)
                        .frame(width: 56, height: 56).background(ShiyiStyle.pale, in: Circle())
                    VStack(alignment: .leading, spacing: 6) {
                        Text("我的食宜").font(.title3.weight(.semibold))
                        Text("\(profile.directionTitle) · \(profile.eatingHabit)").font(.footnote).foregroundStyle(.secondary)
                    }
                }.padding(.vertical, 8)
                NavigationLink { GrowthView() } label: {
                    VStack(alignment: .leading, spacing: 12) {
                        GrowthBadge(level: store.growthLevel)
                        HStack {
                            Text("已加入食宜 \(store.joinedDays()) 天").font(.headline).foregroundStyle(.primary)
                                .accessibilityIdentifier("profile-joined-days")
                            Spacer(minLength: 0)
                        }
                        if store.joinedAtSource == .historicalRecord {
                            Text("按最早本机记录估算").font(.caption).foregroundStyle(.secondary)
                        } else if store.joinedAtSource == .upgrade {
                            Text("从本次更新开始计时").font(.caption).foregroundStyle(.secondary)
                        }
                        if let next = store.growthLevel.next {
                            ProgressView(value: store.growthLevel.progress(for: store.totalCheckInDays))
                            Text("再累计打卡 \(max(0, next.days - store.totalCheckInDays)) 天，解锁\(next.title)")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }.padding(.vertical, 8)
                }.accessibilityIdentifier("profile-growth")
                Button { editing = true } label: { Label("我的目标与饮食偏好", systemImage: "person.crop.circle") }
                Toggle("小白模式", isOn: Binding(
                    get: { profile.beginner },
                    set: { selected in if selected != profile.beginner { store.toggleBeginner() } }
                ))
            }
            Section {
                NavigationLink { AchievementsView() } label: { Label("勋章与称号 · 累计 \(store.totalCheckInDays) 天", systemImage: "medal") }
                NavigationLink { CatalogSourcesView() } label: { Label("菜谱库与数据来源", systemImage: "books.vertical") }
            }
            Section {
                Button { exporting = true } label: { Label("导出记录", systemImage: "square.and.arrow.up") }
                Button(role: .destructive) { confirmingReset = true } label: { Label("清空本机数据", systemImage: "trash") }
            } header: {
                Text("本机数据")
            } footer: {
                Text("档案、计划、饮食、打卡、加入日期和身体记录保存在本机。主动开启天气后，大致坐标会发送给天气服务，不进入 AI；天气页可随时关闭。助手只在主动提问时处理问题，饮食记录需单独授权。导出文件不包含位置或助手对话。")
            }
            Section {
                InfoNote(text: "食宜 \(version) · 原生 iOS 体验版\n营养按明确的参考配方与食物成分计算，预算口径逐项列明。餐食图形仅作示意，饮食搭配不能替代个人营养、训练或体态评估。")
            }
        }
        .navigationTitle("我的")
        .sheet(isPresented: $editing) { OnboardingView(beginner: profile.beginner, editing: profile) }
        .fileExporter(isPresented: $exporting, document: RecordExport(json: store.exportJSON),
                      contentType: .json, defaultFilename: "食宜记录") { result in
            if case .failure = result { store.errorMessage = "导出没有完成，可以稍后再试。" }
        }
        .confirmationDialog("清空这台设备上的体验记录？", isPresented: $confirmingReset, titleVisibility: .visible) {
            Button("确认清空", role: .destructive) {
                weather.disable(); AssistantStore.shared.clearHistory(); AssistantStore.shared.resetSession(); store.reset()
            }
            Button("取消", role: .cancel) {}
        } message: { Text("会移除档案、计划、饮食、打卡、身体记录、加入日期及本机对话，并关闭天气。可以先取消并导出记录备份；已发到服务的内容不会被撤回。") }
    }
}
