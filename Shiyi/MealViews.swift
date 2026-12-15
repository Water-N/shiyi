import SwiftUI

struct MealListView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let date: Date
    let planningOnly: Bool
    @State private var scene: EatingScene = .cooking
    @State private var budget = 10000
    @State private var kind: MealKind = .lunch
    @State private var recipeKind = "全部"
    @State private var category = "全部"
    @State private var favoritesOnly = false
    @State private var quickOnly = false
    @State private var query = ""
    @State private var selectedMeal: Meal?
    @State private var recording = false
    @State private var cachedMeals: [Meal] = []
    @State private var loaded = false
    @State private var outsideDraft = ""
    init(date: Date = .now, initialKind: MealKind = .lunch, planningOnly: Bool = false, initialScene: EatingScene = .cooking) {
        self.date = date; self.planningOnly = planningOnly
        _kind = State(initialValue: initialKind)
        _recipeKind = State(initialValue: planningOnly ? initialKind.rawValue : "全部")
        _scene = State(initialValue: PreviewLaunch.screen == "outside" ? .outside : initialScene)
    }
    private func updateCookingMeals() {
        guard scene == .cooking else { return }
        cachedMeals = store.recommendations(scene: .cooking, budget: budget, query: query).filter {
            (recipeKind == "全部" || $0.mealKinds.contains(where: { $0.rawValue == recipeKind })) &&
            (category == "全部" || ($0.recipe?.category ?? "一餐搭配") == category) &&
            (!favoritesOnly || store.isFavorite($0)) && (!quickOnly || $0.minutes <= 30)
        }
        loaded = true
    }
    private var categories: [String] { ["全部", "早餐", "主食面饭", "家常素菜", "家常荤菜", "鱼虾水产", "汤粥", "一餐搭配"] }
    private var cookingKey: [String] {
        [query, String(budget), recipeKind, category, String(favoritesOnly), String(quickOnly),
         store.profile?.goal.rawValue ?? "", (store.profile?.allergens ?? []).map(\.rawValue).sorted().joined(separator: ","),
         store.recipeDatabase.version, favoritesOnly ? store.favoriteMealIDs.sorted().joined(separator: ",") : ""]
    }

    var body: some View {
        Group {
            if scene == .outside { OutsideMealsView(date: date, kind: $kind, scene: $scene, sharedInput: $outsideDraft) }
            else { cookingList }
        }
        .navigationTitle(planningOnly ? "给\(date.formatted(.dateTime.month().day()))选\(scene == .outside ? kind.rawValue : (MealKind(rawValue: recipeKind) ?? kind).rawValue)" : "选餐")
        .navigationBarTitleDisplayMode(.inline)
        .animation(nil, value: scene)
        .sheet(item: $selectedMeal) { MealDetailView(meal: $0, scene: .cooking, date: date, initialKind: MealKind(rawValue: recipeKind) ?? kind) }
        .sheet(isPresented: $recording) { CustomRecordView(date: date, initialKind: MealKind(rawValue: recipeKind) ?? kind) }
        .toolbar { if planningOnly { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } } }
    }
    private var cookingList: some View {
        List {
            Section {
                Picker("吃饭场景", selection: $scene) {
                    ForEach(EatingScene.allCases) { Text($0.title).tag($0) }
                }.pickerStyle(.segmented).accessibilityIdentifier("eating-scene-picker")
                if scene == .outside {
                    Picker("哪一餐", selection: $kind) { ForEach(MealKind.mainMeals) { Text($0.rawValue).tag($0) } }
                        .pickerStyle(.segmented).accessibilityIdentifier("meal-kind-filter")
                } else {
                    NavigationLink { FoodLibraryView(date: date, kind: kind) } label: {
                        Label("按食材查营养、按克重记录", systemImage: "scalemass")
                    }.accessibilityIdentifier("food-library")
                    DisclosureGroup("筛选菜谱") {
                        Picker("餐次", selection: $recipeKind) { Text("全部").tag("全部"); ForEach(MealKind.mainMeals) { Text($0.rawValue).tag($0.rawValue) } }
                        Picker("分类", selection: $category) { ForEach(categories, id: \.self) { Text($0).tag($0) } }
                        Picker("参考食材预算", selection: $budget) {
                            Text("不限预算").tag(10000)
                            ForEach([15, 25, 40, 60, 80], id: \.self) { Text("¥\($0) 以内").tag($0) }
                        }
                        Toggle("30分钟内", isOn: $quickOnly)
                        Toggle("只看收藏", isOn: $favoritesOnly).accessibilityIdentifier("favorites-only")
                    }.accessibilityIdentifier("recipe-filters")
                }
            } footer: {
                Text(scene == .outside ? "商家、菜品和花费由你决定。这里提供常见类型与搭配思路，也可以直接记录。" : "\(store.recipeDatabase.recipeCount)道参考菜谱，另有一餐搭配。营养按明确份量计算；已避开你选择的过敏原，调味料仍需核实。")
                if scene == .cooking && !store.catalogMessage.isEmpty { Text(store.catalogMessage) }
            }
            if !loaded { ProgressView("正在整理菜谱") }
            else {
                Section("找到 \(cachedMeals.count) 份做饭灵感") {
                    if cachedMeals.isEmpty {
                        ContentUnavailableView(favoritesOnly ? "先收藏喜欢的菜谱" : "换个筛选条件试试", systemImage: favoritesOnly ? "star" : "magnifyingglass", description: Text("菜谱详情中的星标可以收藏。清除筛选不会更改你的过敏偏好。"))
                        Button("清除搜索和筛选") { query = ""; recipeKind = "全部"; category = "全部"; budget = 10000; favoritesOnly = false; quickOnly = false }
                        Button("直接记录实际吃的") { recording = true }
                    }
                    ForEach(cachedMeals) { meal in
                        Button { selectedMeal = meal } label: { MealListRow(meal: meal, scene: .cooking) }.buttonStyle(.plain).accessibilityIdentifier("recipe-row-" + meal.id)
                    }
                }
            }
        }
        .searchable(text: $query, prompt: scene == .outside ? "搜索饭、面、早餐等类型" : "搜索菜名或食材")
        .refreshable { await store.refreshCatalog(force: true) }
        .onAppear(perform: updateCookingMeals)
        .onChange(of: cookingKey) { _, _ in updateCookingMeals() }
    }
}

struct MealListRow: View {
    let meal: Meal
    let scene: EatingScene
    var body: some View {
        HStack(spacing: 14) {
            MealThumbnail(meal: meal)
            VStack(alignment: .leading, spacing: 7) {
                Text(meal.name).font(.headline)
                Text(meal.subtitle).font(.footnote).foregroundStyle(.secondary)
                Text("每份估算 \(meal.nutrition.energy) 千卡 · 约\(meal.minutes)分钟")
                    .font(.caption).foregroundStyle(ShiyiStyle.green)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
        }.padding(.vertical, 6)
    }
}

struct TakeoutDetailView: View {
    @Environment(\.dismiss) private var dismiss
    let guide: TakeoutGuide
    let date: Date
    @State private var kind: MealKind
    init(guide: TakeoutGuide, date: Date = .now, kind: MealKind = .lunch) {
        self.guide = guide; self.date = date; _kind = State(initialValue: kind)
    }
    var body: some View {
        NavigationStack {
            OutsideMealsView(date: date, kind: $kind, initialCategory: guide.id)
                .navigationTitle(guide.title).navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
        }
    }
}

struct MealDetailView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let meal: Meal
    let scene: EatingScene
    var date: Date = .now
    var initialKind: MealKind = .lunch
    @State private var recording = false
    @State private var hasRecorded = false
    @State private var planned = false
    private var future: Bool { Calendar.current.startOfDay(for: date) > Calendar.current.startOfDay(for: .now) }
    private var shoppingText: String { meal.name + "\n" + meal.ingredients.map { $0.name + " " + $0.amount }.joined(separator: "\n") }

    var body: some View {
        if let recipe = meal.recipe { RecipeDetailScreen(meal: meal, recipe: recipe, date: date, kind: initialKind) }
        else { legacyBody }
    }
    private var legacyBody: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    if meal.id == "salmon" {
                        MealImage(name: meal.imageName).clipShape(.rect(cornerRadius: 22))
                    } else { CompositionVisual() }
                    Text("一份样例约 \(meal.nutrition.energy) 千卡 · 蛋白质 \(meal.nutrition.protein) 克")
                        .font(.subheadline).foregroundStyle(ShiyiStyle.green)
                    VStack(alignment: .leading, spacing: 14) {
                        Text("这份搭配需要什么").font(.title3.weight(.semibold))
                        ForEach(meal.ingredients) { ingredient in
                            HStack { Text(ingredient.name); Spacer(); Text(ingredient.amount).foregroundStyle(.secondary) }.font(.subheadline)
                            Divider()
                        }
                    }
                    VStack(alignment: .leading, spacing: 15) {
                        Text("简单几步，就能开饭").font(.title3.weight(.semibold))
                        ForEach(Array(meal.steps.enumerated()), id: \.offset) { index, text in
                            HStack(alignment: .top, spacing: 12) {
                                Text("\(index + 1)").font(.footnote.weight(.semibold)).foregroundStyle(ShiyiStyle.green)
                                    .frame(width: 27, height: 27).background(ShiyiStyle.pale, in: Circle())
                                Text(text).font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                    }
                    ShareLink(item: shoppingText) { Label("分享食材清单", systemImage: "square.and.arrow.up") }
                    Button {
                        store.updatePlan(on: date, kind: initialKind, scene: .cooking, mealID: meal.id)
                        planned = true
                    } label: { Label(planned ? "已加入这餐搭配" : "用于\(date.formatted(.dateTime.month().day()))的\(initialKind.rawValue)", systemImage: planned ? "checkmark.circle" : "calendar.badge.plus") }
                    InfoNote(text: "营养、价格与照片为样例参考。已标注过敏原：\(meal.allergens.isEmpty ? "示例配方未列出常见过敏原" : meal.allergens.map(\.title).sorted().joined(separator: "、"))。实际食材及调味料需另行核实。")
                    if hasRecorded { Label("已加入所选日期的饮食记录", systemImage: "checkmark.circle.fill").font(.subheadline).foregroundStyle(ShiyiStyle.green) }
                }.padding(22).frame(maxWidth: 620).frame(maxWidth: .infinity)
            }
            .background(ShiyiStyle.background)
            .navigationTitle(meal.name).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
            .safeAreaInset(edge: .bottom) {
                PrimaryButton(title: future ? "吃过后再来记录" : (hasRecorded ? "再记一份" : "吃过了，记录这餐"), symbol: "plus") { recording = true }
                    .disabled(future).padding(20).background(.regularMaterial)
            }
            .sheet(isPresented: $recording) { RecordMealView(meal: meal, date: date, initialKind: initialKind) { hasRecorded = true } }
        }
    }
}

struct RecordMealView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let meal: Meal
    var onSaved: () -> Void
    @State private var date: Date
    @State private var portion = 1.0
    @State private var kind: MealKind
    @State private var error = ""
    @State private var freeForm = false
    @State private var actualFood = ""
    private var nutrition: Nutrition { meal.nutrition.scaled(by: portion) }
    init(meal: Meal, date: Date = .now, initialKind: MealKind = .lunch, onSaved: @escaping () -> Void = {}) {
        self.meal = meal; self.onSaved = onSaved
        _date = State(initialValue: min(date, .now)); _kind = State(initialValue: initialKind)
    }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if !freeForm { Text(meal.name).font(.headline) }
                    DatePicker("哪一天吃的", selection: $date, in: ...Date.now, displayedComponents: .date)
                    Picker("这是哪一餐", selection: $kind) { ForEach(MealKind.allCases) { Text($0.rawValue).tag($0) } }
                        .pickerStyle(.segmented).accessibilityIdentifier("record-kind")
                }
                if freeForm {
                    Section {
                        TextField("例如：一碗米饭、番茄炒蛋、青菜", text: $actualFood, axis: .vertical)
                            .lineLimit(3...6).accessibilityIdentifier("free-food-description")
                        Text("\(actualFood.count) / 200").font(.caption).foregroundStyle(actualFood.count > 200 ? Color.red : .secondary)
                    } header: { Text("实际吃了什么") } footer: { Text("这条只保存餐食文字，不生成营养数字。需要统计营养时，可以按菜谱或食材克重记录。") }
                    Button("返回刚才的样例") { freeForm = false; error = "" }
                } else {
                    Section {
                    DisclosureGroup("一份具体是多少") { Text(meal.ingredients.map { $0.name + " " + $0.amount }.joined(separator: "\n")).font(.footnote) }
                    Picker("实际份量", selection: $portion) {
                        Text("半份").tag(0.5); Text("1 份").tag(1.0); Text("1.5 份").tag(1.5); Text("2 份").tag(2.0)
                    }.pickerStyle(.segmented)
                    LabeledContent("估算能量", value: "\(nutrition.energy) 千卡")
                    LabeledContent("蛋白质", value: "\(nutrition.protein) 克")
                    LabeledContent("碳水", value: "\(nutrition.carbs) 克")
                    LabeledContent("脂肪", value: "\(nutrition.fat) 克")
                    } header: { Text("按上方一份配方估算") } footer: { Text("只有食材、做法和份量相近时才适用。吃的不一样可以先记文字，或按实际食材克重记录。") }
                    Section {
                        Button { freeForm = true; error = "" } label: { Label("吃的不一样？自由记录", systemImage: "square.and.pencil") }
                            .accessibilityIdentifier("record-mode-custom")
                    }
                }
                if !error.isEmpty { Text(error).foregroundStyle(.red) }
            }
            .navigationTitle(freeForm ? "自由记录" : "确认这一餐").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("确认记录") {
                        let saved = freeForm ? store.recordCustom(name: actualFood, kind: kind, date: date) : store.record(meal, portion: portion, kind: kind, date: date)
                        if saved { onSaved(); dismiss() }
                        else { error = "暂时无法保存，请检查日期后重试。" }
                    }.fontWeight(.semibold)
                        .disabled(freeForm && (actualFood.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || actualFood.count > 200))
                        .accessibilityIdentifier("record-save")
                }
            }
        }
    }
}

struct QuickRecordView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    var date: Date = .now
    var initialKind: MealKind = .lunch
    var customFirst = false
    @State private var query = ""
    @State private var selection: Meal?
    @State private var custom = false
    @State private var recent: MealEntry?
    private var meals: [Meal] {
        store.recommendations(scene: .cooking, budget: 10000, query: query)
    }
    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink { FoodLibraryView(date: date, kind: initialKind) } label: { Label("按食材克重记营养", systemImage: "scalemass") }
                    Button { custom = true } label: { Label("自由记录：写下自己吃了什么", systemImage: "square.and.pencil") }
                    Text("\(date.formatted(.dateTime.month().day())) · \(initialKind.rawValue)").font(.caption).foregroundStyle(.secondary)
                } footer: { Text("不用先搜到标准菜名，也不用填写热量。确认后才会保存。") }
                if !store.recentEntries.isEmpty && query.isEmpty {
                    Section("最近吃过，可以再记一次") {
                        ForEach(store.recentEntries) { item in
                            Button { recent = item } label: {
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(item.name).foregroundStyle(.primary)
                                    Text(item.hasNutrition ? "\(item.portionDescription) · 沿用上次的营养估算" : "文字记录 · 沿用上次的餐食描述").font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
                Section("按参考菜谱记录") {
                    ForEach(meals) { meal in
                        Button { selection = meal } label: { MealListRow(meal: meal, scene: .cooking) }.buttonStyle(.plain)
                    }
                    if meals.isEmpty { ContentUnavailableView.search(text: query) }
                }
            }
            .navigationTitle("记下这一餐").navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, prompt: "搜索菜名或食材")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
            .sheet(item: $selection) { RecordMealView(meal: $0, date: date, initialKind: initialKind) { dismiss() } }
            .sheet(isPresented: $custom) { CustomRecordView(date: date, initialKind: initialKind) { dismiss() } }
            .sheet(item: $recent) { RepeatRecordView(entry: $0, date: date, initialKind: initialKind) { dismiss() } }
            .onAppear { if customFirst { custom = true } }
        }
    }
}

struct CustomRecordView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    var onSaved: () -> Void
    @State private var date: Date
    @State private var kind: MealKind
    @State private var text = ""
    @State private var error = ""
    @State private var hasSaved = false
    init(date: Date = .now, initialKind: MealKind = .lunch, initialText: String = "", onSaved: @escaping () -> Void = {}) {
        _date = State(initialValue: min(date, .now)); _kind = State(initialValue: initialKind)
        _text = State(initialValue: initialText); self.onSaved = onSaved
    }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("哪一天吃的", selection: $date, in: ...Date.now, displayedComponents: .date)
                    Picker("这是哪一餐", selection: $kind) { ForEach(MealKind.allCases) { Text($0.rawValue).tag($0) } }
                        .pickerStyle(.segmented).accessibilityIdentifier("record-kind")
                }
                Section {
                    TextField("例如：一碗米饭、番茄炒蛋、青菜", text: $text, axis: .vertical).lineLimit(3...6)
                        .accessibilityIdentifier("free-food-description")
                    Text("\(text.count) / 200").font(.caption).foregroundStyle(text.count > 200 ? Color.red : .secondary)
                } header: { Text("实际吃了什么") } footer: { Text("这条仅保存餐食文字，不计入营养合计。要统计营养，可以返回并选择“按食材克重记营养”。") }
                if !error.isEmpty { Text(error).foregroundStyle(.red) }
            }
            .navigationTitle("自由记录").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        guard !hasSaved else { return }
                        if store.recordCustom(name: text, kind: kind, date: date) { hasSaved = true; onSaved(); dismiss() }
                        else { error = "请填写 1—200 字的餐食，日期不能晚于今天。" }
                    }.disabled(hasSaved || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || text.count > 200)
                        .accessibilityIdentifier("record-save")
                }
            }
        }
    }
}

private struct RepeatRecordView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let entry: MealEntry
    let onSaved: () -> Void
    @State private var date: Date
    @State private var kind: MealKind
    @State private var error = false
    init(entry: MealEntry, date: Date, initialKind: MealKind, onSaved: @escaping () -> Void) {
        self.entry = entry; self.onSaved = onSaved
        _date = State(initialValue: min(date, .now)); _kind = State(initialValue: initialKind)
    }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(entry.name)
                    DatePicker("哪一天吃的", selection: $date, in: ...Date.now, displayedComponents: .date)
                    Picker("这是哪一餐", selection: $kind) { ForEach(MealKind.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
                } footer: { Text(entry.hasNutrition ? "沿用上次的\(entry.portionDescription)和营养估算；实际搭配不同时可以返回修改。" : "沿用上次的餐食文字，不计入营养合计。") }
                if error { Text("暂时无法保存，请重试。").foregroundStyle(.red) }
            }
            .navigationTitle("再记一次").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("确认记录") {
                        if store.recordAgain(entry, kind: kind, date: date) { onSaved(); dismiss() } else { error = true }
                    }
                }
            }
        }
    }
}
