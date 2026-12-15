import Foundation
import Combine

@MainActor
final class AppStore: ObservableObject {
    static let storageKey = "shiyi.native.prototype.v1"
    @Published private(set) var profile: Profile?
    @Published private(set) var entries: [MealEntry] = []
    @Published private(set) var measurements: [Measurement] = []
    @Published private(set) var plans: [MealPlanSelection] = []
    @Published private(set) var checkIns: [DailyCheckIn] = []
    @Published private(set) var favoriteMealIDs: Set<String> = []
    @Published private(set) var joinedAt: Date
    @Published private(set) var joinedAtSource: JoinDateSource = .firstLaunch
    @Published private(set) var recipeDatabase = RecipeDatabase.bundled
    @Published private(set) var catalogRefreshing = false
    @Published private(set) var catalogMessage = ""
    private var recipeMeals = RecipeDatabase.bundled.meals
    @Published var errorMessage: String?
    private let defaults: UserDefaults?
    private var canWrite = true
    #if DEBUG
    private(set) var recommendationEvaluationCount = 0
    #endif

    init(defaults: UserDefaults? = .standard, now: Date = .now) {
        self.defaults = defaults
        joinedAt = now
        if defaults != nil {
            recipeDatabase = RecipeDatabase.restored()
            recipeMeals = recipeDatabase.meals
        }
        guard let data = defaults?.data(forKey: Self.storageKey) else { persist(); return }
        do {
            let saved = try JSONDecoder().decode(SavedState.self, from: data)
            guard (1...3).contains(saved.version) else {
                canWrite = false
                errorMessage = "记录版本暂不支持，原有数据未作修改。"
                return
            }
            profile = saved.profile
            entries = saved.entries
            measurements = saved.measurements
            plans = saved.plans
            checkIns = saved.checkIns
            favoriteMealIDs = saved.favoriteMealIDs
            if let joined = saved.joinedAt {
                joinedAt = joined
                joinedAtSource = saved.joinedAtSource ?? .firstLaunch
            } else {
                let first = (entries.map(\.date) + measurements.map(\.date) + checkIns.map(\.date))
                    .filter { $0 <= now }.min()
                joinedAt = first ?? now
                joinedAtSource = first != nil ? .historicalRecord : (profile == nil ? .firstLaunch : .upgrade)
                // Migrate only a readable supported snapshot; keep all existing records.
                persist()
            }
        } catch {
            canWrite = false
            errorMessage = "本机记录暂时无法读取，原有数据未作修改。"
        }
    }

    func saveProfile(_ newProfile: Profile) {
        guard canWrite else { return }
        profile = newProfile
        persist()
    }

    func toggleBeginner() {
        guard var updated = profile else { return }
        updated.beginner.toggle()
        saveProfile(updated)
    }

    var allMeals: [Meal] { MealCatalog.meals + recipeMeals }
    func meal(id: String?) -> Meal? {
        guard let id else { return nil }
        return allMeals.first { $0.id == id }
    }

    func toggleFavorite(_ meal: Meal) {
        guard canWrite else { return }
        let id = meal.recipe?.isCompleteMeal == true ? String(meal.id.dropFirst(5)) : meal.id
        if favoriteMealIDs.contains(id) { favoriteMealIDs.remove(id) }
        else { favoriteMealIDs.insert(id) }
        persist()
    }
    func isFavorite(_ meal: Meal) -> Bool { favoriteMealIDs.contains(meal.recipe?.isCompleteMeal == true ? String(meal.id.dropFirst(5)) : meal.id) }

    func refreshCatalog(force: Bool = false) async {
        guard defaults != nil, !catalogRefreshing, let base = AssistantConnection.deploymentURL else { return }
        let previous = defaults?.object(forKey: "shiyi.catalog.checked") as? Date ?? .distantPast
        guard force || Date.now.timeIntervalSince(previous) > 21600 else { return }
        catalogRefreshing = true
        defer { catalogRefreshing = false }
        do {
            let savedVersion = defaults?.string(forKey: "shiyi.catalog.version")
            let etag = savedVersion == recipeDatabase.version ? defaults?.string(forKey: "shiyi.catalog.etag") : nil
            let (updated, responseETag) = try await RecipeDatabase.download(from: base, etag: etag)
            if let updated {
                guard updated.version.compare(recipeDatabase.version, options: .numeric) != .orderedAscending else { throw URLError(.cannotParseResponse) }
                recipeDatabase = updated
                recipeMeals = updated.meals
                if let cache = RecipeDatabase.cacheURL { try? JSONEncoder().encode(updated).write(to: cache, options: .atomic) }
                defaults?.set(updated.version, forKey: "shiyi.catalog.version")
                defaults?.set(responseETag, forKey: "shiyi.catalog.etag")
            }
            defaults?.set(Date.now, forKey: "shiyi.catalog.checked")
            catalogMessage = updated == nil ? "已是最新菜谱，可离线浏览。" : "菜谱库已更新，可离线浏览。"
        } catch {
            catalogMessage = "暂时未能更新，仍可使用已保存的菜谱。下拉可以重试。"
        }
    }

    func recommendations(scene: EatingScene, budget: Int, query: String = "", planning: Bool = false) -> [Meal] {
        #if DEBUG
        recommendationEvaluationCount += 1
        #endif
        let p = profile ?? Profile()
        let search = query.trimmingCharacters(in: .whitespacesAndNewlines)
        func score(_ meal: Meal) -> Double {
            let n = meal.nutrition
            let nutritionScore: Double
            switch p.goal {
            case .loss: nutritionScore = Double(n.protein) / Double(max(n.energy, 1)) * 1000
            case .gain: nutritionScore = Double(n.protein) * 2
            case .maintain: nutritionScore = Double(n.protein)
            }
            let sourcePriority = !planning && meal.recipe != nil ? 10000.0 : 0
            return sourcePriority + nutritionScore - Double(meal.price(in: scene)) * 0.08
        }
        return allMeals.filter {
            (planning ? $0.recipe?.isCompleteMeal != false : $0.recipe?.isCompleteMeal != true) &&
            $0.scenes.contains(scene) && $0.price(in: scene) <= budget &&
            $0.allergens.isDisjoint(with: p.allergens) &&
            RecipeSearch.matches($0.name + " " + $0.subtitle + " " + $0.searchTerms + " " + $0.ingredients.map(\.name).joined(separator: " "), query: search)
        }.sorted {
            let a = score($0), b = score($1)
            return a == b ? $0.id < $1.id : a > b
        }
    }

    @discardableResult
    func record(_ meal: Meal, portion: Double, kind: MealKind, date: Date = .now) -> Bool {
        guard canWrite, date <= .now, portion.isFinite, portion > 0, portion <= 4 else { return false }
        entries.append(MealEntry(mealID: meal.id, name: meal.name, kind: kind,
                                 portion: portion, date: date, nutrition: meal.nutrition.scaled(by: portion)))
        persist()
        return true
    }

    func removeEntry(id: UUID) {
        guard canWrite else { return }
        entries.removeAll { $0.id == id }
        persist()
    }

    @discardableResult
    func editEntry(id: UUID, name: String, kind: MealKind, date: Date, portion: Double) -> Bool {
        let text = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard canWrite, date <= .now, !text.isEmpty, text.count <= 200,
              portion.isFinite, portion > 0,
              let index = entries.firstIndex(where: { $0.id == id }) else { return false }
        let original = entries[index]
        let maximumPortion = original.referenceGrams.map { 2000 / max($0, 1) } ?? 4
        guard portion <= maximumPortion else { return false }
        if let grams = original.referenceGrams, grams * portion < 1 { return false }
        guard !original.hasNutrition || (text == original.name && original.portion > 0) else { return false }
        // Scale the saved snapshot, rather than looking up a potentially changed recipe.
        let factor = original.hasNutrition ? portion / original.portion : 1
        let old = original.nutrition
        let scaledSnapshot = Nutrition(energy: Int((Double(old.energy) * factor).rounded()),
                                  protein: Int((Double(old.protein) * factor).rounded()),
                                  carbs: Int((Double(old.carbs) * factor).rounded()),
                                  fat: Int((Double(old.fat) * factor).rounded()))
        let nutrition = original.foodNutrients.flatMap { source in original.referenceGrams.map { source.portion(grams: $0 * portion) } } ?? scaledSnapshot
        entries[index] = MealEntry(id: original.id, mealID: original.mealID, name: text, kind: kind,
                                  portion: original.hasNutrition ? portion : 1, date: date,
                                  nutrition: nutrition, hasNutrition: original.hasNutrition, referenceGrams: original.referenceGrams, foodNutrients: original.foodNutrients)
        persist()
        return true
    }

    func entries(on date: Date = .now, calendar: Calendar = .current) -> [MealEntry] {
        entries.filter { calendar.isDate($0.date, inSameDayAs: date) }
    }

    func totals(on date: Date = .now, calendar: Calendar = .current) -> Nutrition {
        entries(on: date, calendar: calendar).filter(\.hasNutrition).reduce(.zero) { $0 + $1.nutrition }
    }

    @discardableResult
    func recordCustom(name: String, kind: MealKind, date: Date = .now) -> Bool {
        let text = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard canWrite, !text.isEmpty, text.count <= 200, date <= .now else { return false }
        entries.append(MealEntry(mealID: "custom", name: text, kind: kind, portion: 1,
                                 date: date, nutrition: .zero, hasNutrition: false))
        persist()
        return true
    }

    @discardableResult
    func recordFood(_ food: ReferenceFood, grams: Double, kind: MealKind, date: Date) -> Bool {
        guard canWrite, date <= .now, grams.isFinite, (1...2000).contains(grams), food.nutrition.valid else { return false }
        entries.append(MealEntry(mealID: "fdc-\(food.id)", name: food.name, kind: kind, portion: 1,
                                 date: date, nutrition: food.nutrition.portion(grams: grams), referenceGrams: grams, foodNutrients: food.nutrition))
        persist()
        return true
    }

    @discardableResult
    func recordAgain(_ entry: MealEntry, kind: MealKind, date: Date = .now) -> Bool {
        guard canWrite, date <= .now else { return false }
        entries.append(MealEntry(mealID: entry.mealID, name: entry.name, kind: kind,
                                 portion: entry.portion, date: date, nutrition: entry.nutrition,
                                 hasNutrition: entry.hasNutrition, referenceGrams: entry.referenceGrams, foodNutrients: entry.foodNutrients))
        persist()
        return true
    }

    var recentEntries: [MealEntry] {
        var names = Set<String>()
        return entries.sorted { $0.date > $1.date }.filter { names.insert($0.name).inserted }.prefix(6).map { $0 }
    }

    var recentOutsideNames: [String] {
        var seen = Set<String>()
        return plans.reversed().filter { $0.scene == .outside }.compactMap(\.outsideMealName)
            .filter { !$0.isEmpty && seen.insert($0).inserted }.prefix(6).map { $0 }
    }

    func plan(on date: Date, kind: MealKind, calendar: Calendar = .current) -> MealPlanSelection {
        let saved = plans.first { $0.kind == kind && calendar.isDate($0.date, inSameDayAs: date) }
        let habit = profile?.eatingHabit ?? "两者都有"
        let scene = saved?.scene ?? (habit == "外卖 / 食堂" || (habit == "两者都有" && kind == .lunch) ? .outside : .cooking)
        if scene == .outside {
            let suggestion = TakeoutMenu.suggestions(on: date, kind: kind, avoiding: profile?.allergens ?? []).first
            let guideID = saved?.guideID.flatMap { id in TakeoutGuide.all.contains { $0.id == id } ? id : nil } ?? suggestion?.category.guideID ?? "rice"
            return MealPlanSelection(id: saved?.id ?? UUID(), date: calendar.startOfDay(for: date), kind: kind,
                                     scene: .outside, mealID: saved?.mealID, guideID: guideID,
                                     outsideMealName: saved == nil ? suggestion?.name : saved?.outsideMealName)
        }
        let candidates = recommendations(scene: .cooking, budget: profile?.budget ?? 40, planning: true).filter { $0.mealKinds.contains(kind) }
        let components = calendar.dateComponents([.year, .day, .month], from: date)
        let seed = abs((components.year ?? 0) * 372 + (components.month ?? 0) * 31 + (components.day ?? 0))
        let offset = MealKind.mainMeals.firstIndex(of: kind) ?? 0
        let fallback = candidates.isEmpty ? nil : candidates[(seed + offset) % candidates.count].id
        let selectedID: String?
        if let id = saved?.mealID {
            selectedID = allMeals.contains { $0.id == id && $0.mealKinds.contains(kind) && $0.allergens.isDisjoint(with: profile?.allergens ?? []) } ? id : nil
        } else { selectedID = fallback }
        let guides = kind == .breakfast ? TakeoutGuide.all.filter { ["breakfast", "convenience"].contains($0.id) } : TakeoutGuide.all.filter { $0.id != "breakfast" }
        let guideID = saved?.guideID.flatMap { id in TakeoutGuide.all.contains(where: { $0.id == id }) ? id : nil } ?? guides[(seed + offset) % guides.count].id
        return MealPlanSelection(id: saved?.id ?? UUID(), date: calendar.startOfDay(for: date), kind: kind,
                                 scene: scene, mealID: selectedID, guideID: guideID)
    }

    @discardableResult
    func updatePlan(on date: Date, kind: MealKind, scene: EatingScene? = nil,
                    mealID: String? = nil, guideID: String? = nil, outsideMealName: String? = nil, calendar: Calendar = .current) -> Bool {
        guard canWrite, date.timeIntervalSince1970.isFinite, MealKind.mainMeals.contains(kind) else { return false }
        let name = outsideMealName?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let name, name.isEmpty || name.count > 120 { return false }
        let existing = plans.first { $0.kind == kind && calendar.isDate($0.date, inSameDayAs: date) }
        var selected: MealPlanSelection
        if let existing { selected = existing }
        else if scene == .outside {
            let suggestion = TakeoutMenu.suggestions(on: date, kind: kind, avoiding: profile?.allergens ?? []).first
            selected = MealPlanSelection(date: calendar.startOfDay(for: date), kind: kind, scene: .outside,
                                         mealID: nil, guideID: guideID ?? suggestion?.category.guideID ?? "rice",
                                         outsideMealName: guideID == nil ? suggestion?.name : nil)
        } else { selected = plan(on: date, kind: kind, calendar: calendar) }
        if let scene { selected.scene = scene }
        if let mealID { selected.mealID = mealID }
        if let guideID { selected.guideID = guideID }
        if selected.scene == .cooking { selected.outsideMealName = nil }
        else if let name { selected.outsideMealName = name }
        else if guideID != nil { selected.outsideMealName = nil }
        else if scene == .outside, selected.outsideMealName == nil,
                let suggestion = TakeoutMenu.suggestions(on: date, kind: kind, avoiding: profile?.allergens ?? []).first {
            selected.outsideMealName = suggestion.name; selected.guideID = suggestion.category.guideID
        }
        plans.removeAll { $0.kind == kind && calendar.isDate($0.date, inSameDayAs: date) }
        plans.append(selected)
        persist()
        return true
    }

    func swapPlan(on date: Date, kind: MealKind) {
        let selected = plan(on: date, kind: kind)
        if selected.scene == .cooking {
            let choices = recommendations(scene: .cooking, budget: profile?.budget ?? 40, planning: true).filter { $0.mealKinds.contains(kind) }
            guard !choices.isEmpty else { return }
            let index = choices.firstIndex { $0.id == selected.mealID } ?? -1
            updatePlan(on: date, kind: kind, mealID: choices[(index + 1) % choices.count].id)
        } else {
            let choices = TakeoutMenu.suggestions(on: date, kind: kind, avoiding: profile?.allergens ?? [], count: TakeoutMenu.all.count)
            guard !choices.isEmpty else { return }
            let index = choices.firstIndex { $0.name == selected.outsideMealName } ?? -1
            let next = choices[(index + 1) % choices.count]
            updatePlan(on: date, kind: kind, guideID: next.category.guideID, outsideMealName: next.name)
        }
    }

    func isCheckedIn(on date: Date, calendar: Calendar = .current) -> Bool {
        checkIns.contains { calendar.isDate($0.date, inSameDayAs: date) }
    }

    @discardableResult
    func checkIn(on date: Date = .now, now: Date = .now, calendar: Calendar = .current) -> Bool {
        guard canWrite, calendar.startOfDay(for: date) <= calendar.startOfDay(for: now),
              !entries(on: date, calendar: calendar).isEmpty, !isCheckedIn(on: date, calendar: calendar) else { return false }
        checkIns.append(DailyCheckIn(date: calendar.startOfDay(for: date)))
        checkIns.sort { $0.date < $1.date }
        persist()
        return true
    }

    var totalCheckInDays: Int { Set(checkIns.map { Calendar.current.startOfDay(for: $0.date) }).count }
    var earnedAchievements: [Achievement] { Achievement.all.filter { totalCheckInDays >= $0.days } }
    var growthLevel: GrowthLevel { GrowthLevel.current(for: totalCheckInDays) }
    func joinedDays(asOf now: Date = .now, calendar: Calendar = .current) -> Int {
        max(1, (calendar.dateComponents([.day], from: calendar.startOfDay(for: joinedAt), to: calendar.startOfDay(for: now)).day ?? 0) + 1)
    }

    func currentStreak(asOf date: Date = .now, calendar: Calendar = .current) -> Int {
        let days = Set(checkIns.map { calendar.startOfDay(for: $0.date) })
        var cursor = calendar.startOfDay(for: date)
        if !days.contains(cursor) { cursor = calendar.date(byAdding: .day, value: -1, to: cursor) ?? cursor }
        var count = 0
        while days.contains(cursor) {
            count += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: cursor), previous < cursor else { break }
            cursor = previous
        }
        return count
    }

    @discardableResult
    func saveMeasurement(date: Date, weight: Double?, waist: Double?, calendar: Calendar = .current, replacing id: UUID? = nil) -> Bool {
        guard canWrite, date <= Date.now, weight != nil || waist != nil else { return false }
        if let weight, !weight.isFinite || !(20...400).contains(weight) { return false }
        if let waist, !waist.isFinite || !(30...300).contains(waist) { return false }
        if let index = measurements.firstIndex(where: { calendar.isDate($0.date, inSameDayAs: date) }) {
            let targetID = measurements[index].id
            measurements[index].weight = weight
            measurements[index].waist = waist
            if let id, id != targetID { measurements.removeAll { $0.id == id } }
        } else {
            if let id { measurements.removeAll { $0.id == id } }
            measurements.append(Measurement(id: id ?? UUID(), date: calendar.startOfDay(for: date), weight: weight, waist: waist))
        }
        measurements.sort { $0.date < $1.date }
        persist()
        return true
    }

    var exportJSON: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(snapshot) else { return "{}" }
        return String(data: data, encoding: .utf8) ?? "{}"
    }

    func reset() {
        profile = nil
        entries = []
        measurements = []
        plans = []
        checkIns = []
        favoriteMealIDs = []
        joinedAt = .now
        joinedAtSource = .firstLaunch
        canWrite = true
        defaults?.removeObject(forKey: Self.storageKey)
    }

    private var snapshot: SavedState {
        SavedState(profile: profile, entries: entries, measurements: measurements, plans: plans, checkIns: checkIns,
                   favoriteMealIDs: favoriteMealIDs, joinedAt: joinedAt, joinedAtSource: joinedAtSource)
    }

    private func persist() {
        guard canWrite, let defaults else { return }
        do { defaults.set(try JSONEncoder().encode(snapshot), forKey: Self.storageKey) }
        catch { errorMessage = "这次记录暂时无法保存，请稍后再试。" }
    }

    static func preview(populated: Bool = true, withEntry: Bool = true, joinedDays: Int = 1) -> AppStore {
        let joined = Calendar.current.date(byAdding: .day, value: -(max(1, joinedDays) - 1), to: .now) ?? .now
        let store = AppStore(defaults: nil, now: joined)
        if populated {
            store.saveProfile(Profile())
            if withEntry { store.record(MealCatalog.meals[0], portion: 1, kind: .lunch) }
        }
        return store
    }
}
