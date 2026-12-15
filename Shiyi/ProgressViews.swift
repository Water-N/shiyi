import SwiftUI
import Charts

struct MeasurementEditor: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var date: Date
    @State private var weight: String
    @State private var waist: String
    @State private var error = ""
    private let editingID: UUID?

    init(measurement: Measurement? = nil) {
        editingID = measurement?.id
        _date = State(initialValue: measurement?.date ?? .now)
        _weight = State(initialValue: measurement?.weight.map { String($0) } ?? "")
        _waist = State(initialValue: measurement?.waist.map { String($0) } ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("日期", selection: $date, in: ...Date.now, displayedComponents: .date)
                    LabeledContent("体重 / 千克") { TextField("例如 65.0", text: $weight).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
                    LabeledContent("腰围 / 厘米") { TextField("例如 75.0", text: $waist).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
                } footer: { Text("可以只填一项。同一天的记录会更新。") }
                if !error.isEmpty { Section { Text(error).foregroundStyle(.red).accessibilityAddTraits(.updatesFrequently) } }
            }
            .navigationTitle("记下一点变化").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        let w = weight.trimmingCharacters(in: .whitespacesAndNewlines)
                        let c = waist.trimmingCharacters(in: .whitespacesAndNewlines)
                        let weightValue = Double(w.replacingOccurrences(of: ",", with: "."))
                        let waistValue = Double(c.replacingOccurrences(of: ",", with: "."))
                        guard (w.isEmpty || weightValue != nil), (c.isEmpty || waistValue != nil),
                              store.saveMeasurement(date: date, weight: weightValue, waist: waistValue, replacing: editingID) else {
                            error = "请填写有效体重（20—400 千克）或腰围（30—300 厘米），日期不能晚于今天。"
                            return
                        }
                        dismiss()
                    }.fontWeight(.semibold)
                }
            }
        }
    }
}

#Preview("原生趋势图") {
    NavigationStack { ProgressViewScreen() }.environmentObject(AppStore.preview()).tint(ShiyiStyle.green)
}

struct CheckInSummary: View {
    @EnvironmentObject private var store: AppStore
    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 18) {
                Text("好好吃饭，慢慢积累").font(.title3.weight(.semibold))
                HStack {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("\(store.totalCheckInDays)").font(.largeTitle.weight(.semibold)).foregroundStyle(ShiyiStyle.green)
                        Text("累计打卡 / 天").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 5) {
                        Text("\(store.currentStreak())").font(.title.weight(.semibold))
                        Text("当前连续 / 天").font(.caption).foregroundStyle(.secondary)
                    }
                }
                HStack {
                    ForEach(0..<7, id: \.self) { offset in
                        let date = Calendar.current.date(byAdding: .day, value: offset - 6, to: .now) ?? .now
                        let checked = store.isCheckedIn(on: date)
                        VStack(spacing: 8) {
                            Text(date, format: .dateTime.weekday(.narrow)).font(.caption2).foregroundStyle(.secondary)
                            Image(systemName: checked ? "checkmark.circle.fill" : "circle.dotted")
                                .font(.title3).foregroundStyle(checked ? ShiyiStyle.green : .secondary)
                        }.frame(maxWidth: .infinity)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("\(date.formatted(.dateTime.month().day()))，\(checked ? "已打卡" : "未打卡")")
                    }
                }
                Text("记下一餐后，在首页完成打卡。漏一天也没关系，累计天数和勋章都保留。")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
    }
}

struct AchievementsView: View {
    @EnvironmentObject private var store: AppStore
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                CheckInSummary()
                if let latest = store.earnedAchievements.last {
                    Label("最近解锁 · \(latest.title)", systemImage: latest.symbol)
                        .font(.headline).foregroundStyle(ShiyiStyle.green)
                } else { Text("第一枚勋章，从记下一餐开始。").font(.headline) }
                ForEach(Achievement.all) { item in
                    let earned = store.totalCheckInDays >= item.days
                    Card {
                        HStack(spacing: 16) {
                            PlateSymbol(symbol: earned ? item.symbol : "lock", size: 54)
                            VStack(alignment: .leading, spacing: 7) {
                                Text(item.title).font(.headline)
                                Text("累计打卡 \(item.days) 天").font(.footnote).foregroundStyle(.secondary)
                                if !earned {
                                    ProgressView(value: Double(store.totalCheckInDays), total: Double(item.days))
                                    Text("还差 \(item.days - store.totalCheckInDays) 天，按自己的节奏来").font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            Spacer(minLength: 0)
                            if earned { Image(systemName: "checkmark.seal.fill").foregroundStyle(ShiyiStyle.green).accessibilityLabel("已获得") }
                        }
                    }
                }
                InfoNote(text: "勋章奖励记录习惯，不以体重下降、少吃或热量达标作为条件。")
            }.padding(20).frame(maxWidth: 620).frame(maxWidth: .infinity)
        }.background(ShiyiStyle.background).navigationTitle("勋章与称号").navigationBarTitleDisplayMode(.inline)
    }
}
