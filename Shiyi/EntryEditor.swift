import SwiftUI

struct EntryEditor: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let entry: MealEntry
    @State private var name: String
    @State private var date: Date
    @State private var kind: MealKind
    @State private var portion: Double
    @State private var error = ""
    @State private var weight: String
    init(entry: MealEntry) {
        self.entry = entry
        _name = State(initialValue: entry.name); _date = State(initialValue: entry.date)
        _kind = State(initialValue: entry.kind); _portion = State(initialValue: entry.portion)
        _weight = State(initialValue: String(format: "%.1f", (entry.referenceGrams ?? 0) * entry.portion))
    }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("哪一天吃的", selection: $date, in: ...Date.now, displayedComponents: .date)
                    Picker("这是哪一餐", selection: $kind) { ForEach(MealKind.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
                }
                if entry.hasNutrition {
                    Section {
                        Text(entry.name).font(.headline)
                        if entry.referenceGrams != nil {
                            HStack { Text("实际重量"); TextField("克", text: $weight).keyboardType(.decimalPad).multilineTextAlignment(.trailing); Text("克") }
                        } else { Stepper("实际份量：\(portion.formatted()) 份", value: $portion, in: 0.25...4, step: 0.25) }
                        Text("按原记录的营养估算调整，不会使用更新后的菜谱覆盖过去的数据。").font(.footnote).foregroundStyle(.secondary)
                    }
                } else {
                    Section {
                        TextField("实际吃了什么", text: $name, axis: .vertical).lineLimit(3...6)
                    } footer: { Text("这是一条文字记录，不计入营养合计。最多 200 字。") }
                }
                if !error.isEmpty { Text(error).font(.footnote).foregroundStyle(.red) }
            }
            .navigationTitle("修改饮食记录").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        let actual = entry.referenceGrams.flatMap { reference in Double(weight.replacingOccurrences(of: ",", with: ".")).map { $0 / reference } } ?? (entry.referenceGrams == nil ? portion : 0)
                        if store.editEntry(id: entry.id, name: name, kind: kind, date: date, portion: actual) { dismiss() }
                        else { error = "请检查餐食文字、份量和日期后重试。" }
                    }.disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || name.count > 200)
                }
            }
        }
    }
}
