import SwiftUI

struct OutsideMealsView: View {
    @EnvironmentObject private var store: AppStore
    let date: Date
    @Binding var kind: MealKind
    var scene: Binding<EatingScene>?
    var sharedInput: Binding<String>?
    @State private var input: String
    @State private var category: String
    @State private var limit = 12
    @State private var batch = 0
    @State private var choosingCategory = false
    @State private var error = ""
    @State private var recording = false
    @State private var selected: OutsideChoice?
    @State private var planned = false
    @FocusState private var writing: Bool
    init(date: Date, kind: Binding<MealKind>, scene: Binding<EatingScene>? = nil, initialCategory: String = "all", initialName: String = "", sharedInput: Binding<String>? = nil) {
        self.date = date; _kind = kind; self.scene = scene; self.sharedInput = sharedInput
        _category = State(initialValue: initialCategory); _input = State(initialValue: sharedInput?.wrappedValue ?? initialName)
    }
    private var name: String { input.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var valid: Bool { !name.isEmpty && input.count <= 120 }
    private var dateLabel: String { date.formatted(.dateTime.month().day()) + " · " + kind.rawValue }
    private var future: Bool { Calendar.current.startOfDay(for: date) > Calendar.current.startOfDay(for: .now) }
    private var suggestions: [TakeoutDish] { TakeoutMenu.suggestions(on: date, kind: kind, avoiding: store.profile?.allergens ?? [], batch: batch) }
    private var matches: [TakeoutDish] {
        let items = TakeoutMenu.matches(name, category: name.isEmpty ? category : "all")
        let suggested = Set(suggestions.map(\.id))
        return name.isEmpty && category == "all" ? items.filter { !suggested.contains($0.id) } : items
    }
    var body: some View {
        List {
            contextSection
            inputSection
            if !store.recentOutsideNames.isEmpty { recentSection }
            if name.isEmpty {
                categoriesSection
                if category == "all" { suggestionSection }
            }
            resultsSection
        }
        .scrollDismissesKeyboard(.interactively)
        .toolbar { ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("收起键盘") { writing = false } } }
        .onChange(of: input) { _, value in
            sharedInput?.wrappedValue = value
            limit = 12; planned = false; error = ""
        }
        .onChange(of: kind) { _, _ in planned = false; batch = 0; error = "" }
        .onChange(of: category) { _, _ in limit = 12 }
        .sheet(isPresented: $recording) { CustomRecordView(date: date, initialKind: kind, initialText: name) }
        .sheet(item: $selected) { choice in OutsideChoiceView(name: choice.name, date: date, kind: kind) }
        .sheet(isPresented: $choosingCategory) { OutsideCategoryPicker(category: $category) }
    }
    private var contextSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 12) {
                if let scene {
                    Picker("吃饭场景", selection: scene) { ForEach(EatingScene.allCases) { Text($0.title).tag($0) } }
                        .pickerStyle(.segmented).accessibilityIdentifier("eating-scene-picker")
                }
                Picker("哪一餐", selection: $kind) { ForEach(MealKind.mainMeals) { Text($0.rawValue).tag($0) } }
                    .pickerStyle(.segmented).accessibilityIdentifier("meal-kind-filter")
                Text(dateLabel).font(.caption).foregroundStyle(.secondary)
            }.padding(.vertical, 4)
        }
    }
    private var inputSection: some View {
        Section {
            HStack(alignment: .top, spacing: 8) {
                TextField("输入菜名或自己的搭配", text: $input, axis: .vertical)
                    .lineLimit(1...3).focused($writing).submitLabel(.done).autocorrectionDisabled()
                    .accessibilityIdentifier("outside-food-input").onSubmit { writing = false }
                if !input.isEmpty {
                    Button { input = ""; category = "all"; writing = false } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary).frame(minWidth: 44, minHeight: 44)
                    }.buttonStyle(.plain).accessibilityLabel("清空输入，浏览全部").accessibilityIdentifier("outside-clear-input")
                }
            }
            if input.count > 100 {
                Text("\(input.count) / 120 字" + (input.count > 120 ? "，请缩短后保存" : ""))
                    .font(.caption).foregroundStyle(input.count > 120 ? Color.red : .secondary)
            }
            if !name.isEmpty { inputActions }
            Button { writing = false; recording = true } label: {
                Label(name.isEmpty ? "自己写，记下吃过的\(kind.rawValue)" : "吃过了，记下\(kind.rawValue)", systemImage: "square.and.pencil")
            }.disabled(future || (!name.isEmpty && !valid)).accessibilityIdentifier("outside-record")
            if future { Text("这是未来计划，吃过后再来记录。").font(.caption).foregroundStyle(.secondary) }
            if !error.isEmpty { Text(error).font(.caption).foregroundStyle(.red) }
        } header: { Text(Calendar.current.isDateInToday(date) ? "今天想吃什么？" : "这天想吃什么？") } footer: {
            Text("店铺、份量和花费由你决定。加入计划不会自动记成已吃。")
        }
    }
    @ViewBuilder private var inputActions: some View {
        Text(TakeoutMenu.advice(for: name)).font(.subheadline).foregroundStyle(.secondary)
        allergenNote(for: name)
        Button { choose(name) } label: { Label("看看这餐怎么搭", systemImage: "fork.knife") }
            .disabled(!valid).accessibilityIdentifier("outside-custom-advice")
        Button {
            let guideID = TakeoutMenu.dish(named: name)?.category.guideID ?? "rice"
            planned = store.updatePlan(on: date, kind: kind, scene: .outside, guideID: guideID, outsideMealName: name)
            writing = false; error = planned ? "" : "这餐暂时未能保存，请检查文字后再试。"
        } label: { Label(planned ? "已加入 \(dateLabel) 计划" : "加入\(kind.rawValue)计划", systemImage: planned ? "checkmark.circle" : "calendar.badge.plus") }
            .disabled(!valid).accessibilityIdentifier("outside-plan")
    }
    private var categoriesSection: some View {
        Section {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 9) {
                    categoryButton("全部", id: "all")
                    ForEach(TakeoutMenu.categories) { item in categoryButton(item.shortTitle, id: item.id) }
                }.padding(.vertical, 5)
            }
        } header: {
            HStack {
                Text("常见餐食 · \(TakeoutMenu.all.count)种")
                Spacer()
                Button("全部分类") { choosingCategory = true }.font(.subheadline).accessibilityIdentifier("outside-all-categories")
            }
        }
    }
    private var suggestionSection: some View {
        Section {
            ForEach(suggestions) { dish in dishRow(dish) }
            if suggestions.isEmpty { Text("可以自行输入想吃的餐食，配料与过敏原先向店铺核实。").font(.subheadline).foregroundStyle(.secondary) }
        } header: {
            HStack {
                Text("这餐也可以看看"); Spacer()
                Button("换一批") { batch = (batch + 1) % max(1, TakeoutMenu.all.count * 11) }
                    .font(.subheadline).frame(minHeight: 44).accessibilityIdentifier("outside-refresh")
            }
        }
    }
    private var resultsSection: some View {
        let items = matches
        return Section {
            ForEach(Array(items.prefix(limit))) { dish in dishRow(dish) }
            if items.count > limit { Button("再看一些选择") { limit += 12 }.accessibilityIdentifier("outside-load-more") }
            if items.isEmpty {
                Text("没有同名菜也能按上方文字安排或记录，不需要换成列表里的餐食。").font(.subheadline).foregroundStyle(.secondary)
            }
        } header: { Text(name.isEmpty ? "常见外卖与食堂餐食" : "按输入找相近餐食") } footer: {
            Text("菜名与配料为常见举例，非商家实时菜单。过敏时请向店铺确认配料、酱汁和交叉接触，不按菜名猜营养数字。")
        }
    }
    private var recentSection: some View {
        Section {
            DisclosureGroup("最近安排过") {
                ForEach(store.recentOutsideNames, id: \.self) { value in
                    Button { input = value; writing = false } label: { Label(value, systemImage: "clock").lineLimit(2) }
                }
            }
        }
    }
    private func choose(_ name: String) { writing = false; selected = OutsideChoice(name: name) }
    private func categoryButton(_ title: String, id: String) -> some View {
        Button { category = id } label: {
            Text(title).font(.subheadline).padding(.horizontal, 13).frame(minHeight: 44)
                .foregroundStyle(category == id ? Color.white : ShiyiStyle.green)
                .background(category == id ? ShiyiStyle.green : ShiyiStyle.pale, in: Capsule())
        }.buttonStyle(.plain).accessibilityIdentifier("outside-category-" + id)
    }
    @ViewBuilder private func allergenNote(for name: String) -> some View {
        let values = TakeoutMenu.dish(named: name)?.knownAllergens ?? []
        let relevant = values.intersection(store.profile?.allergens ?? [])
        if !relevant.isEmpty {
            Label("配料需核实：" + relevant.map(\.title).sorted().joined(separator: "、"), systemImage: "exclamationmark.circle")
                .font(.caption).foregroundStyle(.orange)
        }
    }
    private func dishRow(_ dish: TakeoutDish) -> some View {
        Button { choose(dish.name) } label: {
            HStack(spacing: 12) {
                Image(systemName: dish.category.symbol).foregroundStyle(ShiyiStyle.green).frame(width: 30)
                VStack(alignment: .leading, spacing: 5) {
                    Text(dish.name).font(.headline).foregroundStyle(.primary)
                    Text(dish.advice).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                    allergenNote(for: dish.name)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
            }.padding(.vertical, 6)
        }.buttonStyle(.plain).accessibilityIdentifier("takeout-dish-" + dish.id)
    }
}

private struct OutsideChoice: Identifiable { let name: String; var id: String { name } }

private struct OutsideCategoryPicker: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var category: String
    var body: some View {
        NavigationStack {
            List {
                categoryRow("全部餐食", id: "all", symbol: "square.grid.2x2")
                ForEach(TakeoutMenu.categories) { item in categoryRow(item.title, id: item.id, symbol: item.symbol) }
            }
            .navigationTitle("按类别找餐食").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } } }
        }.presentationDetents([.medium, .large])
    }
    private func categoryRow(_ title: String, id: String, symbol: String) -> some View {
        Button { category = id; dismiss() } label: {
            HStack { Label(title, systemImage: symbol); Spacer(); if category == id { Image(systemName: "checkmark") } }
        }.accessibilityIdentifier("outside-pick-category-" + id)
    }
}

struct OutsideChoiceView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var date: Date
    @State private var kind: MealKind
    @State private var planned = false
    @State private var didRecord = false
    @State private var error = ""
    @State private var asking = false
    @FocusState private var writing: Bool
    init(name: String, date: Date, kind: MealKind) {
        _name = State(initialValue: name); _date = State(initialValue: date); _kind = State(initialValue: kind)
    }
    private var cleanName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var valid: Bool { !cleanName.isEmpty && name.count <= 120 }
    private var future: Bool { Calendar.current.startOfDay(for: date) > Calendar.current.startOfDay(for: .now) }
    private var dateLabel: String { date.formatted(.dateTime.month().day()) + " · " + kind.rawValue }
    var body: some View {
        NavigationStack {
            Form {
                Section("想吃的这餐，可以自己改") {
                    TextField("菜名或自己的搭配", text: $name, axis: .vertical).lineLimit(1...3).focused($writing)
                        .accessibilityIdentifier("outside-choice-name")
                    if name.count > 100 {
                        Text("\(name.count) / 120 字" + (name.count > 120 ? "，请缩短后保存" : ""))
                            .font(.caption).foregroundStyle(name.count > 120 ? Color.red : .secondary)
                    }
                    DatePicker("哪一天", selection: $date, displayedComponents: .date)
                    Picker("哪一餐", selection: $kind) { ForEach(MealKind.mainMeals) { Text($0.rawValue).tag($0) } }
                        .pickerStyle(.segmented).accessibilityIdentifier("outside-choice-kind")
                }
                adviceSection
                Section {
                    if !future {
                        Button(planned ? "已加入 \(dateLabel) 计划" : "加入 \(dateLabel) 计划", action: savePlan)
                            .disabled(!valid).accessibilityIdentifier("outside-choice-plan")
                    }
                    Button("问食宜，还能怎么搭") { asking = true }.disabled(!valid)
                    if !future { NavigationLink { FoodLibraryView(date: date, kind: kind) } label: { Label("按实际食材克重记营养", systemImage: "scalemass") } }
                } footer: { Text(future ? "\(dateLabel)是未来计划，吃过后再记录。配料与过敏原需向店铺核实。" : "加入计划不会记成已吃，文字记录不生成营养数字。配料与过敏原需向店铺核实。") }
                if !error.isEmpty { Text(error).foregroundStyle(.red) }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("这餐怎么搭").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } } }
            .toolbar { ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("收起键盘") { writing = false } } }
            .safeAreaInset(edge: .bottom) {
                primaryAction.padding(20).background(.regularMaterial)
            }
            .onChange(of: name) { _, _ in planned = false; error = "" }
            .onChange(of: date) { _, _ in planned = false; error = "" }
            .onChange(of: kind) { _, _ in planned = false; error = "" }
            .sheet(isPresented: $asking) {
                NavigationStack {
                    AssistantView(initialQuestion: "我这餐想吃\(cleanName)，有哪些搭配思路？商家和份量由我决定，请不要按菜名猜精确营养数字。")
                        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("返回这餐") { asking = false } } }
                }
            }
        }
    }
    private var adviceSection: some View {
        let values = TakeoutMenu.dish(named: cleanName)?.knownAllergens ?? []
        let relevant = values.intersection(store.profile?.allergens ?? [])
        return Section("看看怎么搭") {
            Text(TakeoutMenu.advice(for: cleanName))
            if !relevant.isEmpty {
                Label("配料需核实：" + relevant.map(\.title).sorted().joined(separator: "、"), systemImage: "exclamationmark.circle")
                    .font(.subheadline).foregroundStyle(.orange)
            }
        }
    }
    private var primaryTitle: String {
        if future { return planned ? "已安排 \(dateLabel)" : "安排 \(dateLabel)" }
        return "吃过了，记下\(kind.rawValue)"
    }
    private var primaryAction: some View {
        PrimaryButton(title: primaryTitle, symbol: future ? "calendar.badge.plus" : "square.and.pencil") {
            if future { savePlan() }
            else if !didRecord {
                if store.recordCustom(name: cleanName, kind: kind, date: date) { didRecord = true; dismiss() }
                else { error = "请检查餐食文字和日期后再试。" }
            }
        }.disabled(!valid || didRecord).accessibilityIdentifier("outside-choice-primary")
    }
    private func savePlan() {
        planned = store.updatePlan(on: date, kind: kind, scene: .outside,
                                   guideID: TakeoutMenu.dish(named: cleanName)?.category.guideID ?? "rice", outsideMealName: cleanName)
        writing = false; error = planned ? "" : "这餐暂时未能保存，请检查文字后再试。"
    }
}
