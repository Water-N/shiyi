import SwiftUI

private struct MealPresentation: Identifiable {
    let meal: Meal
    let date: Date
    let kind: MealKind
    var id: String { meal.id + kind.rawValue }
}

struct MealRecordContext: Identifiable {
    let date: Date
    let kind: MealKind
    var customFirst = false
    var initialText = ""
    var id: String { kind.rawValue }
}

private struct GuidePresentation: Identifiable {
    let guide: TakeoutGuide
    let date: Date
    let kind: MealKind
    var name: String? = nil
    var id: String { guide.id + kind.rawValue }
}

struct TodayView: View {
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var weather: WeatherStore
    @Environment(\.scenePhase) private var scenePhase
    @State private var selectedDate = Date.now
    @State private var browsingAnotherDay = false
    @State private var choosingDate = false
    @State private var choosingRecipes: MealRecordContext?
    @State private var selectedMeal: MealPresentation?
    @State private var recordingSuggestedMeal: MealPresentation?
    @State private var selectedGuide: GuidePresentation?
    @State private var recording: MealRecordContext?
    @State private var pendingRemoval: MealEntry?
    @State private var editingEntry: MealEntry?
    @State private var showNutrition = false
    @State private var newTitle: String?
    @State private var showingWeather = false

    private var profile: Profile { store.profile ?? Profile() }
    private var calendar: Calendar { .current }
    private var dayEntries: [MealEntry] { store.entries(on: selectedDate) }
    private var isFuture: Bool { calendar.startOfDay(for: selectedDate) > calendar.startOfDay(for: .now) }
    private var isToday: Bool { calendar.isDateInToday(selectedDate) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                dateNavigation
                HStack {
                    Text(isToday ? "今天的三餐" : "这一天的三餐").font(.title3.weight(.semibold))
                    Spacer()
                    Text(profile.directionTitle).font(.caption).foregroundStyle(ShiyiStyle.green)
                }
                VStack(spacing: 12) { ForEach(MealKind.mainMeals) { mealCard($0) } }
                Text("搭配由你选择，确认实际吃了什么后再记录。")
                    .font(.footnote).foregroundStyle(.secondary)
                dailyRecords
                checkInCard
                nutritionSummary
            }
            .padding(20).frame(maxWidth: 620).frame(maxWidth: .infinity)
        }
        .background(ShiyiStyle.background)
        .navigationTitle(isToday ? "今天" : selectedDate.formatted(.dateTime.month().day()))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Label("食宜", systemImage: "leaf.fill").font(.headline).foregroundStyle(ShiyiStyle.green)
            }
            ToolbarItem(placement: .topBarTrailing) { WeatherAccessory(weather: weather) { showingWeather = true } }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                if !browsingAnotherDay { selectedDate = .now }
                weather.refresh()
            } else { weather.suspend() }
        }
        .onAppear {
            weather.refresh()
            if ["weather", "weather-denied"].contains(PreviewLaunch.screen ?? "") { showingWeather = true }
        }
        .task { @MainActor in
            do {
                while !Task.isCancelled {
                    try await Task.sleep(nanoseconds: 900_000_000_000)
                    weather.refresh()
                }
            } catch { /* Leaving this page cancels its foreground refresh timer. */ }
        }
        .onDisappear { weather.suspend() }
        .sheet(isPresented: $showingWeather) { WeatherDetailView(weather: weather) }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            if !browsingAnotherDay { selectedDate = .now }
        }
        .sheet(isPresented: $choosingDate) {
            NavigationStack {
                DatePicker("选择日期", selection: Binding(get: { selectedDate }, set: selectDate), displayedComponents: .date)
                    .datePickerStyle(.graphical).padding()
                    .navigationTitle("选择哪一天").navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { choosingDate = false } } }
            }.presentationDetents([.medium, .large])
        }
        .sheet(item: $selectedMeal) { MealDetailView(meal: $0.meal, scene: .cooking, date: $0.date, initialKind: $0.kind) }
        .sheet(item: $choosingRecipes) { context in NavigationStack { MealListView(date: context.date, initialKind: context.kind, planningOnly: true, initialScene: store.plan(on: context.date, kind: context.kind).scene) } }
        .sheet(item: $recordingSuggestedMeal) { RecordMealView(meal: $0.meal, date: $0.date, initialKind: $0.kind) }
        .sheet(item: $selectedGuide) { context in
            if let name = context.name { OutsideChoiceView(name: name, date: context.date, kind: context.kind) }
            else { TakeoutDetailView(guide: context.guide, date: context.date, kind: context.kind) }
        }
        .sheet(item: $recording) { context in
            if context.customFirst { CustomRecordView(date: context.date, initialKind: context.kind, initialText: context.initialText) }
            else { QuickRecordView(date: context.date, initialKind: context.kind) }
        }
        .sheet(item: $editingEntry) { EntryEditor(entry: $0) }
        .confirmationDialog("移除这条饮食记录？", isPresented: Binding(
            get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } }
        ), titleVisibility: .visible) {
            Button("移除记录", role: .destructive) {
                if let entry = pendingRemoval { store.removeEntry(id: entry.id) }
                pendingRemoval = nil
            }
            Button("保留记录", role: .cancel) {}
        }
        .alert("解锁新称号", isPresented: Binding(get: { newTitle != nil }, set: { if !$0 { newTitle = nil } })) {
            Button("收下这份鼓励") { newTitle = nil }
        } message: { Text(newTitle ?? "") }
        .sensoryFeedback(.success, trigger: store.totalCheckInDays)
    }

    private func selectDate(_ date: Date) {
        selectedDate = date
        browsingAnotherDay = !calendar.isDateInToday(date)
    }

    private var dateNavigation: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Button { choosingDate = true } label: {
                    Label(selectedDate.formatted(.dateTime.month().day()), systemImage: "calendar").font(.headline)
                }
                Spacer()
                if !isToday { Button("今天") { selectDate(.now) }.frame(minWidth: 44, minHeight: 44).accessibilityLabel("回到今天") }
                HStack(spacing: 12) {
                    Button { selectDate(calendar.date(byAdding: .day, value: -7, to: selectedDate) ?? selectedDate) } label: { Image(systemName: "chevron.left").frame(minWidth: 44, minHeight: 44) }.accessibilityLabel("上一周")
                    Button { selectDate(calendar.date(byAdding: .day, value: 7, to: selectedDate) ?? selectedDate) } label: { Image(systemName: "chevron.right").frame(minWidth: 44, minHeight: 44) }.accessibilityLabel("下一周")
                }
            }
            HStack(spacing: 4) {
                ForEach(0..<7, id: \.self) { offset in
                    let start = calendar.dateInterval(of: .weekOfYear, for: selectedDate)?.start ?? selectedDate
                    let date = calendar.date(byAdding: .day, value: offset, to: start) ?? selectedDate
                    let selected = calendar.isDate(date, inSameDayAs: selectedDate)
                    Button { selectDate(date) } label: {
                        VStack(spacing: 4) {
                            Text(calendar.isDateInToday(date) ? "今天" : date.formatted(.dateTime.weekday(.abbreviated))).font(.caption2)
                            Text(date, format: .dateTime.day()).font(.subheadline.weight(.semibold))
                        }
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .foregroundStyle(selected ? Color.white : .primary)
                        .background(selected ? ShiyiStyle.green : ShiyiStyle.surface, in: RoundedRectangle(cornerRadius: 13))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(date.formatted(.dateTime.year().month().day().weekday()))
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
    }

    private func mealCard(_ kind: MealKind) -> some View {
        let plan = store.plan(on: selectedDate, kind: kind)
        let meal = plan.scene == .cooking ? store.meal(id: plan.mealID) : nil
        let guide = TakeoutGuide.all.first { $0.id == plan.guideID } ?? TakeoutGuide.all[0]
        let count = dayEntries.filter { $0.kind == kind }.count
        return DailyMealCard(kind: kind, plan: plan, meal: meal, guide: guide, recordedCount: count,
                             recordingAllowed: !isFuture,
                             changeScene: { store.updatePlan(on: selectedDate, kind: kind, scene: $0) },
                             swap: { store.swapPlan(on: selectedDate, kind: kind) },
                             choose: { choosingRecipes = MealRecordContext(date: selectedDate, kind: kind) },
                             open: {
                                 if plan.scene == .outside { selectedGuide = GuidePresentation(guide: guide, date: selectedDate, kind: kind, name: plan.outsideMealName) }
                                 else if let meal { selectedMeal = MealPresentation(meal: meal, date: selectedDate, kind: kind) }
                             },
                             record: {
                                 if plan.scene == .cooking, let meal {
                                     recordingSuggestedMeal = MealPresentation(meal: meal, date: selectedDate, kind: kind)
                                 } else { recording = MealRecordContext(date: selectedDate, kind: kind, customFirst: true, initialText: plan.outsideMealName ?? "") }
                             })
    }

    private var dailyRecords: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("实际吃了什么").font(.title3.weight(.semibold))
                Spacer()
                Button { recording = MealRecordContext(date: selectedDate, kind: .snack, customFirst: true) } label: {
                    Label("加餐 / 自由记", systemImage: "plus")
                }.font(.footnote).disabled(isFuture)
            }
            if dayEntries.isEmpty {
                Card {
                    Label(isFuture ? "这一天的搭配可以提前安排，吃过后再来记录。" : "还没记也没关系，吃完一餐后点“记这餐”就好。", systemImage: "fork.knife")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            } else {
                Card {
                    VStack(spacing: 16) {
                        ForEach(dayEntries) { entry in
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: entry.kind.symbol).foregroundStyle(ShiyiStyle.green).frame(width: 22)
                                Button { editingEntry = entry } label: {
                                    VStack(alignment: .leading, spacing: 5) {
                                        Text("\(entry.kind.rawValue) · \(entry.name)").font(.subheadline.weight(.medium)).foregroundStyle(.primary)
                                        Text(entry.hasNutrition ? "\(entry.portionDescription) · 估算 \(entry.nutrition.energy) 千卡" : "文字记录 · 未计入营养合计")
                                            .font(.caption).foregroundStyle(.secondary)
                                    }.frame(maxWidth: .infinity, alignment: .leading)
                                }.buttonStyle(.plain).accessibilityHint("轻点修改记录")
                                Spacer(minLength: 4)
                                Button { pendingRemoval = entry } label: { Image(systemName: "xmark.circle") }
                                    .frame(minWidth: 40, minHeight: 44)
                                    .foregroundStyle(.secondary).accessibilityLabel("移除\(entry.name)")
                            }
                        }
                    }
                }
            }
        }.padding(.top, 8)
    }

    private var checkInCard: some View {
        let checked = store.isCheckedIn(on: selectedDate)
        return Card {
            HStack(spacing: 14) {
                Image(systemName: checked ? "checkmark.seal.fill" : "leaf.circle").font(.title).foregroundStyle(ShiyiStyle.green)
                VStack(alignment: .leading, spacing: 5) {
                    Text(checked ? "这一天，已打卡" : "给好好吃饭留个印记").font(.headline)
                    Text(dayEntries.isEmpty ? "先记下一餐，就能给这一天打卡。" : "累计 \(store.totalCheckInDays) 天 · 断一天也不会失去已得勋章").font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Button(checked ? "已打卡" : "打卡") {
                    if store.checkIn(on: selectedDate), let achievement = store.earnedAchievements.last,
                       achievement.days == store.totalCheckInDays { newTitle = achievement.title }
                }
                    .buttonStyle(.borderedProminent).disabled(checked || dayEntries.isEmpty || isFuture)
            }
        }
    }

    private var nutritionSummary: some View {
        let known = dayEntries.filter(\.hasNutrition)
        let missing = dayEntries.count - known.count
        let total = store.totals(on: selectedDate)
        return Card {
            VStack(alignment: .leading, spacing: 14) {
                Text("记录里的营养").font(.headline)
                if known.isEmpty {
                    Text(dayEntries.isEmpty ? "按菜谱或食材克重记一餐，就能在这里回顾营养。" : "餐食文字已经保存。按菜谱或食材克重记录后，可查看营养合计。")
                        .font(.subheadline).foregroundStyle(.secondary)
                } else {
                    Text("营养记录合计约 \(total.energy) 千卡").font(.title3.weight(.semibold)).foregroundStyle(ShiyiStyle.green)
                    DisclosureGroup("查看营养估算", isExpanded: $showNutrition) {
                        VStack(spacing: 12) {
                            LabeledContent("蛋白质", value: "\(total.protein) 克")
                            LabeledContent("碳水", value: "\(total.carbs) 克")
                            LabeledContent("脂肪", value: "\(total.fat) 克")
                        }.font(.subheadline).padding(.top, 10)
                    }
                }
                if missing > 0 { Text("另有 \(missing) 条文字记录，不计入营养合计。").font(.footnote).foregroundStyle(.secondary) }
                InfoNote(text: "只汇总已确认份量的营养记录，文字记录不生成数字。食材和参考配方存在差异，不代表个人营养目标。")
            }
        }
    }
}

private struct DailyMealCard: View {
    let kind: MealKind
    let plan: MealPlanSelection
    let meal: Meal?
    let guide: TakeoutGuide
    let recordedCount: Int
    let recordingAllowed: Bool
    let changeScene: (EatingScene) -> Void
    let swap: () -> Void
    let choose: () -> Void
    let open: () -> Void
    let record: () -> Void
    private var canOpen: Bool { plan.scene == .outside || meal != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(kind.rawValue, systemImage: kind.symbol).font(.footnote.weight(.semibold))
                if recordedCount > 0 { Label("已记 \(recordedCount) 条", systemImage: "checkmark.circle.fill").font(.caption2) }
                Spacer()
                Menu {
                    ForEach(EatingScene.allCases) { scene in Button(scene.title) { changeScene(scene) } }
                } label: {
                    Label(plan.scene.title, systemImage: "chevron.down").font(.caption.weight(.medium))
                        .padding(.horizontal, 10).frame(minHeight: 44)
                        .background(ShiyiStyle.pale, in: Capsule())
                }
                .accessibilityLabel("\(kind.rawValue)吃饭方式，当前\(plan.scene.title)")
            }.foregroundStyle(ShiyiStyle.green)
            if canOpen {
                Button(action: open) { summary }.buttonStyle(.plain).accessibilityIdentifier("daily-open-" + kind.id)
            } else { summary }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { swapButton; chooseButton }
                VStack(spacing: 10) { swapButton; chooseButton }
            }
            Button(action: record) {
                Label(recordingAllowed ? "记这餐" : "吃过后再记录", systemImage: "plus.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .foregroundStyle(recordingAllowed ? Color.white : Color.secondary)
                    .background(recordingAllowed ? ShiyiStyle.green : ShiyiStyle.pale, in: RoundedRectangle(cornerRadius: 14))
                    .contentShape(RoundedRectangle(cornerRadius: 14))
            }.buttonStyle(.plain).disabled(!recordingAllowed).accessibilityIdentifier("daily-record-" + kind.id)
        }.padding(16).background(ShiyiStyle.surface, in: RoundedRectangle(cornerRadius: 22))
    }

    private var swapButton: some View {
        Button(action: swap) {
            Label(canOpen ? "换个建议" : "暂缺食谱", systemImage: "arrow.clockwise")
                .font(.subheadline.weight(.medium)).fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 14).frame(maxWidth: .infinity, minHeight: 50)
                .foregroundStyle(ShiyiStyle.green)
                .background(ShiyiStyle.pale, in: RoundedRectangle(cornerRadius: 14))
                .contentShape(RoundedRectangle(cornerRadius: 14))
        }.buttonStyle(.plain).disabled(!canOpen).opacity(canOpen ? 1 : 0.5)
            .accessibilityLabel("更换\(kind.rawValue)建议").accessibilityIdentifier("daily-swap-" + kind.id)
    }
    private var chooseButton: some View {
        Button(action: choose) {
            Label("自己选", systemImage: "square.grid.2x2")
                .font(.subheadline.weight(.medium)).fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 14).frame(maxWidth: .infinity, minHeight: 50)
                .foregroundStyle(ShiyiStyle.green)
                .background(ShiyiStyle.surface, in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(ShiyiStyle.green.opacity(0.4)))
                .contentShape(RoundedRectangle(cornerRadius: 14))
        }.buttonStyle(.plain).accessibilityLabel("自己选择\(kind.rawValue)")
            .accessibilityIdentifier("daily-choose-" + kind.id)
    }

    private var summary: some View {
        HStack(spacing: 12) {
            if plan.scene == .cooking, let meal { MealThumbnail(meal: meal, size: 52) }
            else { PlateSymbol(symbol: plan.scene == .outside ? guide.symbol : "fork.knife", size: 52) }
            VStack(alignment: .leading, spacing: 6) {
                Text(plan.scene == .outside ? (plan.outsideMealName ?? guide.title) : (meal?.name ?? "按自己的喜好搭配"))
                    .font(.subheadline.weight(.semibold)).foregroundStyle(.primary).lineLimit(2)
                Text(plan.scene == .outside ? (plan.outsideMealName.map { TakeoutMenu.advice(for: $0) } ?? "可以自己输入想吃的菜，也可以看看常见餐食。") : (meal?.subtitle ?? "暂时没有符合偏好的示例，可以自由记录。"))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer(minLength: 0)
            if canOpen { Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary) }
        }
    }
}

#Preview("每天的三餐") {
    NavigationStack { TodayView() }.environmentObject(AppStore.preview()).environmentObject(WeatherStore(preview: true)).tint(ShiyiStyle.green)
}
