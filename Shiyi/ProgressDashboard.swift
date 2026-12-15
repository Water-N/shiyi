import SwiftUI
import Charts

struct ProgressViewScreen: View {
    @EnvironmentObject private var store: AppStore
    var body: some View {
        let insights = ProgressInsights(entries: store.entries, checkIns: store.checkIns)
        ScrollViewReader { proxy in
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                WeeklyRhythmCard(insights: insights)
                FootprintCard(insights: insights)
                MealRhythmCard(insights: insights)
                BodyTrendCard().id("body-trend")
                NavigationLink { GrowthView() } label: {
                    Card {
                        VStack(alignment: .leading, spacing: 14) {
                            HStack {
                                GrowthBadge(level: store.growthLevel)
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right").foregroundStyle(.secondary)
                            }
                            Text("累计打卡 \(store.totalCheckInDays) 天 · 已获 \(store.earnedAchievements.count) 枚勋章")
                                .font(.subheadline).foregroundStyle(.primary)
                            if let next = store.growthLevel.next {
                                ProgressView(value: store.growthLevel.progress(for: store.totalCheckInDays))
                                Text("再积累 \(max(0, next.days - store.totalCheckInDays)) 天，解锁\(next.title)")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }.buttonStyle(.plain).accessibilityIdentifier("progress-growth")
                InfoNote(text: "记录是为了更了解自己。没记录不代表没吃饭，单次体重波动也不能说明全部变化。")
            }.padding(16).frame(maxWidth: 620).frame(maxWidth: .infinity)
        }.task {
            #if DEBUG
            if PreviewLaunch.screen == "progress-body" {
                try? await Task.sleep(nanoseconds: 300_000_000)
                proxy.scrollTo("body-trend", anchor: .top)
            }
            #endif
        }
        }.background(ShiyiStyle.background)
            .navigationTitle("进度").navigationBarTitleDisplayMode(.inline)
    }
}

private struct WeeklyRhythmCard: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let insights: ProgressInsights
    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 18) {
                HStack { Text("近 7 天的节奏").font(.title3.weight(.semibold)); Spacer(); Image(systemName: "leaf.fill").foregroundStyle(ShiyiStyle.green) }
                if typeSize.isAccessibilitySize { VStack(alignment: .leading, spacing: 18) { ring; details } }
                else { HStack(spacing: 20) { ring; details } }
                Text(insights.recordedDays == 0 ? "从记下一餐开始，属于你的足迹会慢慢长出来。" : "每一餐的记录，都在帮你找到自己的节奏。")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
    }
    private var ring: some View {
        ZStack {
            Circle().stroke(ShiyiStyle.pale, lineWidth: 10)
            Circle().trim(from: 0, to: Double(insights.recordedDays) / 7)
                .stroke(ShiyiStyle.green, style: StrokeStyle(lineWidth: 10, lineCap: .round)).rotationEffect(.degrees(-90))
            VStack(spacing: 3) {
                Text("\(insights.recordedDays)").font(.system(size: 34, weight: .semibold, design: .rounded)).monospacedDigit()
                Text("天有记录").font(.caption).foregroundStyle(.secondary)
            }
        }.frame(width: 112, height: 112).padding(5)
            .accessibilityElement(children: .ignore).accessibilityLabel("近七天有\(insights.recordedDays)天记录饮食")
    }
    private var details: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("好好吃饭，慢慢来").font(.headline)
            Label("\(insights.threeMealDays) 天，三餐都有记录", systemImage: "fork.knife")
            Label("\(insights.snackDays) 天，留了加餐记录", systemImage: "cup.and.saucer")
        }.font(.subheadline).foregroundStyle(ShiyiStyle.green)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct FootprintCard: View {
    let insights: ProgressInsights
    @State private var selectedDate = Calendar.current.startOfDay(for: Date.now)
    @State private var recording = false
    private var selected: ProgressDay? { insights.days.first { Calendar.current.isDate($0.date, inSameDayAs: selectedDate) } }
    private let columns = Array(repeating: GridItem(.flexible(minimum: 44), spacing: 2), count: 7)
    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            VStack(alignment: .leading, spacing: 5) {
                Text("饮食足迹").font(.title3.weight(.semibold))
                if let first = insights.days.first, let last = insights.days.last {
                    Text("\(first.date.formatted(.dateTime.month().day())) — \(last.date.formatted(.dateTime.month().day())) · 点选日期")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }.padding(.horizontal, 12)
            GeometryReader { geometry in
                ScrollView(.horizontal) {
                    VStack(spacing: 5) {
                        HStack(spacing: 2) {
                            ForEach(["一", "二", "三", "四", "五", "六", "日"], id: \.self) { name in
                                Text(name).font(.caption2).foregroundStyle(.secondary).frame(maxWidth: .infinity)
                            }
                        }
                        LazyVGrid(columns: columns, spacing: 3) {
                            ForEach(insights.days) { day in dayButton(day) }
                        }
                    }.frame(width: max(320, geometry.size.width)).dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                }.scrollIndicators(.hidden)
            }.frame(height: 228)
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Text("三餐记录").font(.caption).foregroundStyle(.secondary)
                    ForEach(0..<4) { count in
                        HStack(spacing: 3) {
                            RoundedRectangle(cornerRadius: 3).fill(cellColor(count)).frame(width: 12, height: 12)
                            Text(count == 0 ? "0" : "\(count)").font(.caption2).foregroundStyle(.secondary)
                        }.accessibilityElement(children: .combine)
                    }
                    Text("餐").font(.caption2).foregroundStyle(.secondary)
                }
                if let day = selected {
                    Divider()
                    HStack {
                        Text(day.date, format: .dateTime.month().day()).font(.headline)
                        Spacer()
                        if day.checkedIn { Label("已打卡", systemImage: "checkmark.circle.fill").font(.caption).foregroundStyle(ShiyiStyle.green) }
                    }.accessibilityIdentifier("footprint-detail")
                    Text(day.entryCount == 0 ? "这一天还没有留下记录，也可以现在补记。" : "共 \(day.entryCount) 条记录 · \(day.mainMealCount) 类三餐")
                        .font(.footnote).foregroundStyle(.secondary)
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) { kinds(day) }
                        VStack(alignment: .leading, spacing: 8) { kinds(day) }
                    }
                    Button { recording = true } label: {
                        Label("为这一天记一餐", systemImage: "plus.circle").font(.subheadline.weight(.medium))
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(ShiyiStyle.pale, in: RoundedRectangle(cornerRadius: 13))
                    }.buttonStyle(.plain).foregroundStyle(ShiyiStyle.green).accessibilityIdentifier("footprint-record")
                }
            }.padding(.horizontal, 12)
        }.padding(.horizontal, 8).padding(.vertical, 20)
            .background(ShiyiStyle.surface, in: RoundedRectangle(cornerRadius: 22))
            .sheet(isPresented: $recording) {
                CustomRecordView(date: selectedDate, initialKind: MealKind.mainMeals.first { !(selected?.kinds.contains($0) ?? false) } ?? .snack)
            }
    }
    private func cellColor(_ count: Int) -> Color { count == 0 ? Color.secondary.opacity(0.08) : ShiyiStyle.green.opacity([0, 0.15, 0.45, 0.95][count]) }
    private func dayButton(_ day: ProgressDay) -> some View {
        let chosen = Calendar.current.isDate(day.date, inSameDayAs: selectedDate)
        return Button { selectedDate = day.date } label: {
            VStack(spacing: 2) {
                Text(day.date, format: .dateTime.day()).font(.caption.weight(.medium))
                Circle().fill(day.checkedIn ? (day.mainMealCount == 3 ? Color.white : ShiyiStyle.green) : Color.clear).frame(width: 4, height: 4)
            }.frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(day.mainMealCount == 3 ? Color.white : Color.primary)
                .background(cellColor(day.mainMealCount), in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(chosen ? Color.primary : Color.clear, lineWidth: 2))
                .opacity(day.isFuture ? 0.25 : 1).contentShape(Rectangle())
        }.buttonStyle(.plain).disabled(day.isFuture)
            .accessibilityIdentifier(day.accessibilityID)
            .accessibilityLabel("\(day.date.formatted(.dateTime.month().day().weekday()))，\(day.isFuture ? "日期未到" : "记录\(day.mainMealCount)类三餐，共\(day.entryCount)条")，\(day.checkedIn ? "已打卡" : "未打卡")")
            .accessibilityAddTraits(chosen ? .isSelected : [])
    }
    @ViewBuilder private func kinds(_ day: ProgressDay) -> some View {
        ForEach(MealKind.mainMeals) { kind in
            Label(kind.rawValue + (day.kinds.contains(kind) ? "已记" : "未记"), systemImage: day.kinds.contains(kind) ? "checkmark.circle.fill" : "circle")
                .font(.caption).fixedSize().foregroundStyle(day.kinds.contains(kind) ? ShiyiStyle.green : Color.secondary)
        }
    }
}

private struct MealRhythmCard: View {
    let insights: ProgressInsights
    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 15) {
                Text("三餐的记录节奏").font(.title3.weight(.semibold))
                Text("近 7 天 · 各餐次有记录的天数").font(.caption).foregroundStyle(.secondary)
                Chart(insights.rhythm) { item in
                    BarMark(x: .value("记录天数", item.days), y: .value("餐次", item.kind.rawValue))
                        .foregroundStyle(ShiyiStyle.green).cornerRadius(5)
                        .annotation(position: .trailing) { Text("\(item.days) 天").font(.caption).foregroundStyle(.secondary) }
                        .accessibilityLabel(item.kind.rawValue).accessibilityValue("有\(item.days)天记录")
                }.chartXScale(domain: 0...8).chartYScale(domain: MealKind.mainMeals.map(\.rawValue))
                    .chartXAxis { AxisMarks(values: [0, 3, 7]) }.frame(height: 140)
                Text("只看记录习惯，不把没记的一餐当成没吃，也不评价吃得是否达标。")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
    }
}

private enum ProgressMetric: String, CaseIterable, Identifiable {
    case weight = "体重", waist = "腰围"
    var id: String { rawValue }
    var unit: String { self == .weight ? "千克" : "厘米" }
}
private enum ProgressPeriod: Int, CaseIterable, Identifiable {
    case week = 7, month = 30, quarter = 90
    var id: Int { rawValue }
    var title: String { "\(rawValue) 天" }
}
private struct BodyPoint: Identifiable {
    let id: UUID
    let date: Date
    let value: Double
}

private struct BodyTrendCard: View {
    @EnvironmentObject private var store: AppStore
    @State private var metric: ProgressMetric = .weight
    @State private var period: ProgressPeriod = .month
    @State private var selectedDate: Date?
    @State private var measuring = false
    @State private var editing: Measurement?
    private var start: Date { Calendar.current.date(byAdding: .day, value: 1 - period.rawValue, to: Calendar.current.startOfDay(for: .now)) ?? .now }
    private var end: Date { Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: .now)) ?? .now }
    private var points: [BodyPoint] {
        store.measurements.filter { $0.date >= start && $0.date <= .now }.compactMap { item in
            guard let value = metric == .weight ? item.weight : item.waist, value.isFinite,
                  (metric == .weight ? 20...400 : 30...300).contains(value) else { return nil }
            return BodyPoint(id: item.id, date: item.date, value: value)
        }.sorted { $0.date < $1.date }
    }
    var body: some View {
        let values = points
        let chosen = selectedDate.flatMap { date in values.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) } } ?? values.last
        Card {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Text("身体变化").font(.title3.weight(.semibold)); Spacer()
                    Button { measuring = true } label: { Label("记一下", systemImage: "plus").font(.subheadline).frame(minHeight: 44) }
                        .accessibilityIdentifier("progress-measure")
                }
                Picker("身体指标", selection: $metric) { ForEach(ProgressMetric.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
                Picker("趋势范围", selection: $period) { ForEach(ProgressPeriod.allCases) { Text($0.title).tag($0) } }
                    .pickerStyle(.segmented).accessibilityIdentifier("progress-period")
                if let chosen {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("\(chosen.value.formatted()) \(metric.unit)").font(.title2.weight(.semibold)).monospacedDigit()
                        Text(chosen.date, format: .dateTime.month().day()).font(.caption).foregroundStyle(.secondary)
                    }
                    Chart {
                        ForEach(values) { point in
                            LineMark(x: .value("日期", point.date), y: .value(metric.rawValue, point.value)).foregroundStyle(ShiyiStyle.green)
                            PointMark(x: .value("日期", point.date), y: .value(metric.rawValue, point.value)).foregroundStyle(ShiyiStyle.green)
                                .accessibilityLabel(point.date.formatted(.dateTime.month().day())).accessibilityValue("\(point.value.formatted()) \(metric.unit)")
                        }
                        if selectedDate != nil {
                            RuleMark(x: .value("选中日期", chosen.date)).foregroundStyle(ShiyiStyle.green.opacity(0.3))
                        }
                    }.chartXScale(domain: start...end)
                        .chartYScale(domain: ((values.map(\.value).min() ?? 0) - 1)...((values.map(\.value).max() ?? 1) + 1))
                        .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) }
                        .chartXSelection(value: $selectedDate).frame(height: 200)
                    Text("拖动查看记录点 · 线条只连接实际记录").font(.caption).foregroundStyle(.secondary)
                } else {
                    VStack(spacing: 12) {
                        Image(systemName: "chart.xyaxis.line").font(.largeTitle).foregroundStyle(ShiyiStyle.green)
                        Text("这段时间还没有\(metric.rawValue)记录").font(.subheadline)
                        Text("也可以先记录三餐，身体数据按自己的节奏来。").font(.footnote).foregroundStyle(.secondary)
                    }.frame(maxWidth: .infinity, minHeight: 160)
                }
                if !store.measurements.isEmpty {
                    DisclosureGroup("查看身体记录") {
                        ForEach(store.measurements.sorted { $0.date > $1.date }) { item in
                            Button { editing = item } label: {
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(item.date, format: .dateTime.month().day())
                                    Text([item.weight.map { "\($0.formatted()) kg" }, item.waist.map { "\($0.formatted()) cm" }].compactMap { $0 }.joined(separator: " · "))
                                        .foregroundStyle(.secondary)
                                }.font(.subheadline).frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                            }.buttonStyle(.plain)
                        }
                    }.font(.subheadline)
                }
            }
        }.sheet(isPresented: $measuring) { MeasurementEditor() }.sheet(item: $editing) { MeasurementEditor(measurement: $0) }
            .onChange(of: metric) { _, _ in selectedDate = nil }.onChange(of: period) { _, _ in selectedDate = nil }
    }
}
