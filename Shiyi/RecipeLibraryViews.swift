import SwiftUI

struct CatalogSourcesView: View {
    @EnvironmentObject private var store: AppStore
    var body: some View {
        Form {
            Section {
                LabeledContent("参考菜谱", value: "\(store.recipeDatabase.recipeCount) 道")
                LabeledContent("食物成分", value: "\(FoodDatabase.bundled.foods.count.formatted()) 条")
                LabeledContent("菜谱资料版本", value: store.recipeDatabase.version)
                Button { Task { await store.refreshCatalog(force: true) } } label: {
                    HStack { Text("检查菜谱更新"); if store.catalogRefreshing { Spacer(); ProgressView() } }
                }.disabled(store.catalogRefreshing)
                if !store.catalogMessage.isEmpty { Text(store.catalogMessage).font(.footnote).foregroundStyle(.secondary) }
            } footer: { Text("随 App 提供离线菜谱，联网检查更新时不上传档案或饮食记录，也不消耗助手提问次数。") }
            Section("怎么算") {
                Text(store.recipeDatabase.nutritionBasis)
                Text(store.recipeDatabase.priceBasis)
                Text("食宜对原作做法进行了单人份整理与部分食材调整；请以每页完整食材清单为准。价格有地区监测参考和明确标注的采购预算假设，均不代表实时成交价。")
            }.font(.footnote)
            Section("可核对的来源") {
                ForEach(store.recipeDatabase.sources) { source in
                    if let url = URL(string: source.url) { Link(source.title, destination: url) }
                }
            }
            Section {
                Text("HowToCook：The Unlicense。USDA FoodData Central：CC0 1.0。未使用原项目的菜品照片。")
            }.font(.caption).foregroundStyle(.secondary)
        }.navigationTitle("菜谱库与来源").navigationBarTitleDisplayMode(.inline)
    }
}

struct RecipeDetailScreen: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let meal: Meal
    let recipe: Recipe
    @State private var date: Date
    @State private var kind: MealKind
    @State private var recording = false
    @State private var planned = false
    @State private var composition: Meal?
    init(meal: Meal, recipe: Recipe, date: Date, kind: MealKind) {
        self.meal = meal; self.recipe = recipe
        _date = State(initialValue: date); _kind = State(initialValue: kind)
    }
    private var future: Bool { Calendar.current.startOfDay(for: date) > Calendar.current.startOfDay(for: .now) }
    private var ingredientText: String { meal.ingredients.map { $0.name + " " + $0.amount }.joined(separator: "\n") }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    HStack(spacing: 14) {
                        MealThumbnail(meal: meal, size: 66)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(recipe.isCompleteMeal ? "一人份搭配" : recipe.category).font(.headline)
                            Text("约 \(recipe.minutes) 分钟 · 食宜参考配方").font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    Card {
                        HStack {
                            nutrition("能量", value: recipe.nutrition.energy, unit: "千卡")
                            nutrition("蛋白质", value: recipe.nutrition.protein, unit: "克")
                            nutrition("碳水", value: recipe.nutrition.carbs, unit: "克")
                            nutrition("脂肪", value: recipe.nutrition.fat, unit: "克")
                        }
                        Text("按下方一人份食材估算，\(recipe.isCompleteMeal ? "已包括所列主食与配菜" : "这里只计算这道菜，添加主食也需要计入")。")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    ingredients
                    VStack(alignment: .leading, spacing: 16) {
                        Text("跟着做").font(.title3.weight(.semibold))
                        ForEach(Array(recipe.steps.enumerated()), id: \.offset) { index, step in
                            HStack(alignment: .top, spacing: 12) {
                                Text("\(index + 1)").font(.caption.weight(.semibold)).foregroundStyle(ShiyiStyle.green)
                                    .frame(width: 28, height: 28).background(ShiyiStyle.pale, in: Circle())
                                Text(step).font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                    }
                    if !recipe.isCompleteMeal, let balanced = store.meal(id: "plan-" + recipe.id) {
                        Button { composition = balanced } label: {
                            Label("想搭一整餐？看看主食与配菜", systemImage: "square.grid.2x2")
                                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        }.buttonStyle(.bordered)
                    }
                    Card {
                        DatePicker("安排到哪一天", selection: $date, displayedComponents: .date)
                        Picker("哪一餐", selection: $kind) { ForEach(MealKind.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
                        Button {
                            store.updatePlan(on: date, kind: kind, scene: .cooking, mealID: meal.id)
                            planned = true
                        } label: { Label(kind == .snack ? "加餐可直接记录" : (planned ? "已加入这一天的\(kind.rawValue)" : "加入\(date.formatted(.dateTime.month().day()))的\(kind.rawValue)"), systemImage: planned ? "checkmark.circle" : "calendar.badge.plus") }.disabled(kind == .snack)
                        Text("安排搭配不会自动生成已吃记录；加餐可以用下方按钮直接记。").font(.caption).foregroundStyle(.secondary)
                    }
                    DisclosureGroup("营养和预算怎么算") {
                        VStack(alignment: .leading, spacing: 12) {
                            Text(store.recipeDatabase.nutritionBasis)
                            Text("按可食部生重计算，所有食用油均计入；弃汤、剩油和烹饪失水会造成实际差异。原作的多人份用量已另行整理为本页参考份量。")
                            Text("参考食材预算约 ¥\(recipe.cost.formatted(.number.precision(.fractionLength(2))))，不含水电。\(store.recipeDatabase.priceBasis)")
                            ForEach(Array(recipe.ingredients.enumerated()), id: \.offset) { _, part in
                                if let reference = store.recipeDatabase.references[part.key] {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(reference.name).fontWeight(.medium)
                                        Text(reference.priceBasis)
                                        Link("营养原始条目：\(reference.originalName)", destination: URL(string: "https://fdc.nal.usda.gov/food-details/\(reference.fdcID)/nutrients")!)
                                    }
                                }
                            }
                            if let source = URL(string: recipe.sourceURL) { Link("做法参考：HowToCook · \(recipe.sourceTitle)", destination: source) }
                            Text("本页是食宜调整后的参考配方，并非原作原封不动的份量或餐厅检测值。")
                        }.font(.caption).foregroundStyle(.secondary).padding(.top, 10)
                    }
                    InfoNote(text: "已按清单标注过敏原：\(meal.allergens.isEmpty ? "清单未含所列常见过敏原" : meal.allergens.map(\.title).sorted().joined(separator: "、"))。调味料配方、包装标注和交叉接触仍需核实。")
                    ShareLink(item: meal.name + "\n" + ingredientText) { Label("分享食材清单", systemImage: "square.and.arrow.up") }
                }.padding(22).frame(maxWidth: 650).frame(maxWidth: .infinity)
            }
            .background(ShiyiStyle.background)
            .navigationTitle(meal.name).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { store.toggleFavorite(meal) } label: { Image(systemName: store.isFavorite(meal) ? "star.fill" : "star") }
                        .accessibilityLabel(store.isFavorite(meal) ? "取消收藏" : "收藏菜谱").accessibilityIdentifier("recipe-favorite")
                }
                ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } }
            }
            .safeAreaInset(edge: .bottom) {
                PrimaryButton(title: future ? "吃过后再来记录" : "吃过了，记录这份配方", symbol: "plus") { recording = true }
                    .disabled(future).padding(20).background(.regularMaterial)
            }
            .sheet(isPresented: $recording) { RecordMealView(meal: meal, date: date, initialKind: kind) }
            .sheet(item: $composition) { MealDetailView(meal: $0, scene: .cooking, date: date, initialKind: kind) }
            .onChange(of: date) { _, _ in planned = false }
            .onChange(of: kind) { _, _ in planned = false }
        }
    }
    private var ingredients: some View {
        VStack(alignment: .leading, spacing: 13) {
            Text("一人份，需要这些").font(.title3.weight(.semibold))
            Text("均为可食部分的生重；鸡蛋不含壳、虾仁不含壳，米和面按干重。")
                .font(.caption).foregroundStyle(.secondary)
            ForEach(Array(meal.ingredients.enumerated()), id: \.offset) { _, item in
                HStack { Text(item.name); Spacer(); Text(item.amount).foregroundStyle(.secondary) }.font(.subheadline)
                Divider()
            }
        }
    }
    private func nutrition(_ name: String, value: Int, unit: String) -> some View {
        VStack(spacing: 6) {
            Text("\(value)").font(.headline).monospacedDigit()
            Text("\(name) · \(unit)").font(.caption2).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity)
    }
}

struct FoodLibraryView: View {
    var date: Date = .now
    var kind: MealKind = .lunch
    @State private var query = ""
    @State private var limit = 60
    @State private var selected: ReferenceFood?
    @State private var savedName = ""
    private var foods: [ReferenceFood] { FoodDatabase.bundled.search(query) }
    var body: some View {
        ScrollViewReader { proxy in
        List {
            Section {
                Text("\(FoodDatabase.bundled.foods.count.formatted()) 条食物成分记录").font(.headline).id("food-list-top")
                Text("先看常用中文食材，也支持用原文名称搜索。请选择相符的生熟状态，再按实际克重记录。")
                    .font(.footnote).foregroundStyle(.secondary)
                if !savedName.isEmpty { Label("已记录\(savedName)，可以继续添加下一样", systemImage: "checkmark.circle").foregroundStyle(ShiyiStyle.green) }
            }
            Section(query.isEmpty ? "常用食材 · 每100克" : "找到 \(foods.count) 条 · 每100克") {
                ForEach(Array(foods.prefix(limit))) { food in
                    Button { selected = food } label: {
                        VStack(alignment: .leading, spacing: 7) {
                            Text(food.name).foregroundStyle(.primary)
                            Text("\(food.nutrition.energy.formatted(.number.precision(.fractionLength(0)))) 千卡 · 蛋白质 \(food.nutrition.protein.formatted(.number.precision(.fractionLength(1)))) 克")
                                .font(.caption).foregroundStyle(.secondary)
                        }.padding(.vertical, 4)
                    }.disabled(Calendar.current.startOfDay(for: date) > Calendar.current.startOfDay(for: .now)).accessibilityIdentifier("food-row-\(food.id)")
                }
                if foods.count > limit { Button("再显示60条") { limit += 60 } }
                if foods.isEmpty { ContentUnavailableView("换个食材名称试试", systemImage: "magnifyingglass", description: Text("也可以返回菜谱库，按做好的菜记录。")) }
            }
            Section {
                Link("来源：USDA FoodData Central · SR Legacy", destination: URL(string: "https://fdc.nal.usda.gov/download-datasets/")!)
            } footer: { Text("营养来自所选食物的数据库参考值；相同名称的品牌、品种和做法仍会有差异。") }
        }
        .navigationTitle("食材营养").navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "如番茄、土豆、鸡蛋，也支持英文")
        .onChange(of: query) { _, _ in
            limit = 60
            proxy.scrollTo("food-list-top", anchor: .top)
        }
        .onChange(of: savedName) { _, _ in proxy.scrollTo("food-list-top", anchor: .top) }
        .sheet(item: $selected) { food in
            FoodRecordView(food: food, date: date, kind: kind) { savedName = food.name }
        }
        }
    }
}

private struct FoodRecordView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let food: ReferenceFood
    let onSaved: () -> Void
    @State private var date: Date
    @State private var kind: MealKind
    @State private var amount = "100"
    @State private var error = ""
    init(food: ReferenceFood, date: Date, kind: MealKind, onSaved: @escaping () -> Void) {
        self.food = food; self.onSaved = onSaved
        _date = State(initialValue: min(date, .now)); _kind = State(initialValue: kind)
    }
    private var grams: Double? { Double(amount.replacingOccurrences(of: ",", with: ".")) }
    private var valid: Bool { grams.map { $0.isFinite && (1...2000).contains($0) } ?? false }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(food.name).font(.headline)
                    if food.localized { Text(food.originalName).font(.caption).foregroundStyle(.secondary) }
                    DatePicker("哪一天吃的", selection: $date, in: ...Date.now, displayedComponents: .date)
                    Picker("哪一餐", selection: $kind) { ForEach(MealKind.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
                }
                Section {
                    HStack { Text("实际可食重量"); TextField("克", text: $amount).keyboardType(.decimalPad).multilineTextAlignment(.trailing).accessibilityIdentifier("food-grams"); Text("克") }
                } footer: { Text("填1—2000克，去掉不可食的皮、核、壳；生重条目不能直接套用熟重。") }
                if valid, let grams {
                    let n = food.nutrition.portion(grams: grams)
                    Section("这一份的营养参考") {
                        LabeledContent("能量", value: "\(n.energy) 千卡")
                        LabeledContent("蛋白质", value: "\(n.protein) 克")
                        LabeledContent("碳水", value: "\(n.carbs) 克")
                        LabeledContent("脂肪", value: "\(n.fat) 克")
                    }
                }
                Section { Link("查看这条食物的原始数据", destination: food.sourceURL) }
                if !error.isEmpty { Text(error).foregroundStyle(.red) }
            }
            .navigationTitle("按克重记录").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("确认记录") {
                        guard let grams, store.recordFood(food, grams: grams, kind: kind, date: date) else { error = "请检查重量和日期后再试。"; return }
                        onSaved(); dismiss()
                    }.disabled(!valid).accessibilityIdentifier("food-save")
                }
                ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("收起键盘") { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) } }
            }
        }
    }
}
