import Foundation

enum Goal: String, Codable, CaseIterable, Identifiable, Hashable {
    case loss, gain, maintain
    var id: String { rawValue }
    var title: String {
        switch self { case .loss: return "减脂保肌"; case .gain: return "增肌"; case .maintain: return "维持塑形" }
    }
    var beginnerTitle: String {
        switch self { case .loss: return "想轻盈一点"; case .gain: return "想更有力量，肌肉更明显"; case .maintain: return "先把三餐吃得规律" }
    }
    var symbol: String {
        switch self { case .loss: return "leaf"; case .gain: return "dumbbell"; case .maintain: return "heart" }
    }
    var detail: String {
        switch self {
        case .loss: return "兼顾饱腹感、蛋白质和日常饮食。"
        case .gain: return "结合训练，安排好每天的饮食。"
        case .maintain: return "从稳定的三餐开始，找到自己的节奏。"
        }
    }
    // Fixed demonstration parameters, not a personal nutrition assessment.
    var sampleTarget: Nutrition {
        switch self {
        case .loss: return Nutrition(energy: 1900, protein: 110, carbs: 230, fat: 58)
        case .gain: return Nutrition(energy: 2300, protein: 130, carbs: 300, fat: 64)
        case .maintain: return Nutrition(energy: 2100, protein: 115, carbs: 265, fat: 65)
        }
    }
}

enum EatingScene: String, Codable, CaseIterable, Identifiable, Hashable {
    case cooking, outside
    var id: String { rawValue }
    var title: String { self == .cooking ? "自己做饭" : "外卖 / 食堂" }
    var symbol: String { self == .cooking ? "frying.pan" : "bag" }
}

enum Allergen: String, Codable, CaseIterable, Identifiable, Hashable {
    case egg, milk, soy, wheat, fish, shellfish, nuts
    var id: String { rawValue }
    var title: String {
        switch self {
        case .egg: return "蛋类"
        case .milk: return "奶类"
        case .soy: return "大豆"
        case .wheat: return "小麦"
        case .fish: return "鱼类"
        case .shellfish: return "虾蟹"
        case .nuts: return "坚果"
        }
    }
}

enum MealKind: String, Codable, CaseIterable, Identifiable, Hashable {
    case breakfast = "早餐", lunch = "午餐", dinner = "晚餐", snack = "加餐"
    var id: String { rawValue }
}

struct Nutrition: Codable, Equatable {
    var energy: Int
    var protein: Int
    var carbs: Int
    var fat: Int
    static let zero = Nutrition(energy: 0, protein: 0, carbs: 0, fat: 0)
    func scaled(by portion: Double) -> Nutrition {
        guard portion.isFinite, portion > 0, portion <= 4 else { return .zero }
        return Nutrition(energy: Int((Double(energy) * portion).rounded()),
                         protein: Int((Double(protein) * portion).rounded()),
                         carbs: Int((Double(carbs) * portion).rounded()),
                         fat: Int((Double(fat) * portion).rounded()))
    }
    static func + (lhs: Nutrition, rhs: Nutrition) -> Nutrition {
        Nutrition(energy: lhs.energy + rhs.energy, protein: lhs.protein + rhs.protein,
                  carbs: lhs.carbs + rhs.carbs, fat: lhs.fat + rhs.fat)
    }
}

struct Profile: Codable, Equatable {
    var beginner = true
    var goal: Goal = .maintain
    var unsure = true
    var training = "偶尔运动"
    var eatingHabit = "两者都有"
    var budget = 40
    var allergens: Set<Allergen> = []
    var targets = Goal.maintain.sampleTarget
    var directionTitle: String { unsure ? "先把三餐吃规律" : goal.title }
}

struct Ingredient: Identifiable {
    let name: String
    let amount: String
    var id: String { name }
}

struct Meal: Identifiable {
    let id: String
    let name: String
    let subtitle: String
    let imageName: String
    let nutrition: Nutrition
    let minutes: Int
    let cookingPrice: Int
    let outsidePrice: Int
    let scenes: Set<EatingScene>
    let allergens: Set<Allergen>
    let ingredients: [Ingredient]
    let steps: [String]
    let outsideTip: String
    var mealKinds: Set<MealKind> = [.lunch, .dinner]
    var recipe: Recipe? = nil
    var searchTerms = ""
    func price(in scene: EatingScene) -> Int { scene == .cooking ? cookingPrice : outsidePrice }
}

struct MealEntry: Codable, Identifiable, Equatable {
    var id = UUID()
    let mealID: String
    let name: String
    let kind: MealKind
    let portion: Double
    let date: Date
    // Store a snapshot so catalog edits do not change past records.
    let nutrition: Nutrition
    var hasNutrition = true
    var referenceGrams: Double? = nil
    var foodNutrients: FoodNutrients? = nil
}

extension MealEntry {
    var portionDescription: String {
        if let grams = referenceGrams { return "\((grams * portion).formatted(.number.precision(.fractionLength(0...1)))) 克" }
        return "\(portion.formatted()) 份"
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        mealID = try c.decode(String.self, forKey: .mealID)
        name = try c.decode(String.self, forKey: .name)
        kind = try c.decode(MealKind.self, forKey: .kind)
        portion = try c.decode(Double.self, forKey: .portion)
        date = try c.decode(Date.self, forKey: .date)
        nutrition = try c.decode(Nutrition.self, forKey: .nutrition)
        hasNutrition = try c.decodeIfPresent(Bool.self, forKey: .hasNutrition) ?? true
        referenceGrams = try c.decodeIfPresent(Double.self, forKey: .referenceGrams)
        foodNutrients = try c.decodeIfPresent(FoodNutrients.self, forKey: .foodNutrients)
    }
}

struct MealPlanSelection: Codable, Identifiable, Equatable {
    var id = UUID()
    let date: Date
    let kind: MealKind
    var scene: EatingScene
    var mealID: String?
    var guideID: String?
    var outsideMealName: String? = nil
}

struct DailyCheckIn: Codable, Identifiable, Equatable {
    var id = UUID()
    let date: Date
}

struct Achievement: Identifiable {
    let days: Int
    let title: String
    let symbol: String
    var id: Int { days }
    static let all = [
        Achievement(days: 1, title: "好好吃饭第一天", symbol: "leaf.fill"),
        Achievement(days: 3, title: "三餐探索者", symbol: "sunrise.fill"),
        Achievement(days: 7, title: "一周小坚持", symbol: "sparkles"),
        Achievement(days: 14, title: "饮食记录家", symbol: "book.closed.fill"),
        Achievement(days: 30, title: "规律生活家", symbol: "medal.fill"),
        Achievement(days: 60, title: "自己的节奏", symbol: "heart.circle.fill"),
        Achievement(days: 100, title: "百日同行者", symbol: "crown.fill")
    ]
}

struct Measurement: Codable, Identifiable, Equatable {
    var id = UUID()
    var date: Date
    var weight: Double?
    var waist: Double?
}

struct SavedState: Codable {
    var version = 3
    var profile: Profile?
    var entries: [MealEntry]
    var measurements: [Measurement]
    var plans: [MealPlanSelection] = []
    var checkIns: [DailyCheckIn] = []
    var favoriteMealIDs: Set<String> = []
    var joinedAt: Date? = nil
    var joinedAtSource: JoinDateSource? = nil
}

extension SavedState {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        profile = try c.decodeIfPresent(Profile.self, forKey: .profile)
        entries = try c.decode([MealEntry].self, forKey: .entries)
        measurements = try c.decode([Measurement].self, forKey: .measurements)
        plans = try c.decodeIfPresent([MealPlanSelection].self, forKey: .plans) ?? []
        checkIns = try c.decodeIfPresent([DailyCheckIn].self, forKey: .checkIns) ?? []
        favoriteMealIDs = try c.decodeIfPresent(Set<String>.self, forKey: .favoriteMealIDs) ?? []
        joinedAt = try c.decodeIfPresent(Date.self, forKey: .joinedAt)
        joinedAtSource = try c.decodeIfPresent(JoinDateSource.self, forKey: .joinedAtSource)
    }
}
