import Foundation

struct FoodNutrients: Codable, Equatable {
    let energy: Double
    let protein: Double
    let carbs: Double
    let fat: Double
    func portion(grams: Double) -> Nutrition {
        let factor = grams / 100
        return Nutrition(energy: Int((energy * factor).rounded()), protein: Int((protein * factor).rounded()),
                         carbs: Int((carbs * factor).rounded()), fat: Int((fat * factor).rounded()))
    }
    var valid: Bool { [energy, protein, carbs, fat].allSatisfy { $0.isFinite && $0 >= 0 } }
}

struct ReferenceFood: Codable, Identifiable {
    let id: Int
    let name: String
    let originalName: String
    let localized: Bool
    let nutrition: FoodNutrients
    var sourceURL: URL { URL(string: "https://fdc.nal.usda.gov/food-details/\(id)/nutrients")! }
}

struct FoodDatabase: Decodable {
    let version: String
    let foods: [ReferenceFood]
    static let bundled: FoodDatabase = {
        guard let url = Bundle.main.url(forResource: "FoodCatalog", withExtension: "json"),
              let data = try? Data(contentsOf: url), let value = try? JSONDecoder().decode(Self.self, from: data) else {
            return FoodDatabase(version: "", foods: [])
        }
        return value
    }()
    func search(_ query: String) -> [ReferenceFood] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return foods.filter { text.isEmpty ? $0.localized : RecipeSearch.matches($0.name + " " + $0.originalName, query: text) }
            .sorted { a, b in
                if a.localized != b.localized { return a.localized }
                let directA = !text.isEmpty && a.name.localizedCaseInsensitiveContains(text)
                let directB = !text.isEmpty && b.name.localizedCaseInsensitiveContains(text)
                if directA != directB { return directA }
                return a.name < b.name
            }
    }
}

struct RecipeIngredient: Codable {
    let key: String
    let grams: Double
}
struct IngredientReference: Codable {
    let key: String
    let name: String
    let fdcID: Int
    let originalName: String
    let per100g: FoodNutrients
    let pricePerKg: Double
    let priceBasis: String
}
struct RecipeSource: Codable, Identifiable {
    let title: String
    let url: String
    var id: String { url }
}
struct Recipe: Codable, Identifiable {
    let id: String
    let name: String
    let category: String
    let minutes: Int
    let mealKinds: Set<MealKind>
    let ingredients: [RecipeIngredient]
    let nutrition: Nutrition
    let cost: Double
    let allergens: Set<Allergen>
    let steps: [String]
    let sourceURL: String
    let sourceTitle: String
    let isCompleteMeal: Bool
    func meal(references: [String: IngredientReference]) -> Meal {
        let components = ingredients.compactMap { p -> Ingredient? in
            guard let food = references[p.key] else { return nil }
            return Ingredient(name: food.name, amount: "\(p.grams.formatted(.number.precision(.fractionLength(0...1)))) 克")
        }
        var result = Meal(id: id, name: name,
                         subtitle: isCompleteMeal ? "一人份参考搭配 · 含主食与配菜" : "\(category) · \(minutes) 分钟 · 一人份参考配方",
                         imageName: "", nutrition: nutrition, minutes: minutes, cookingPrice: Int(ceil(cost)), outsidePrice: Int(ceil(cost)),
                         scenes: [.cooking], allergens: allergens, ingredients: components, steps: steps,
                         outsideTip: "按实际商品、做法和份量记录。", mealKinds: mealKinds)
        result.recipe = self
        result.searchTerms = sourceTitle + " " + components.map(\.name).joined(separator: " ")
        return result
    }
}

struct RecipeDatabase: Codable {
    let version: String
    let sourceCommit: String
    let recipeCount: Int
    let foodCount: Int
    let nutritionBasis: String
    let priceBasis: String
    let sources: [RecipeSource]
    let ingredients: [IngredientReference]
    let recipes: [Recipe]
    let plans: [Recipe]
    var references: [String: IngredientReference] { Dictionary(uniqueKeysWithValues: ingredients.map { ($0.key, $0) }) }
    var meals: [Meal] { let refs = references; return (recipes + plans).map { $0.meal(references: refs) } }

    static let bundled: RecipeDatabase = {
        guard let url = Bundle.main.url(forResource: "RecipeCatalog", withExtension: "json"),
              let data = try? Data(contentsOf: url), let value = try? decode(data) else {
            return RecipeDatabase(version: "", sourceCommit: "", recipeCount: 0, foodCount: 0, nutritionBasis: "", priceBasis: "", sources: [], ingredients: [], recipes: [], plans: [])
        }
        return value
    }()
    static func decode(_ data: Data) throws -> RecipeDatabase {
        guard data.count <= 4_000_000 else { throw URLError(.dataLengthExceedsMaximum) }
        let result = try JSONDecoder().decode(Self.self, from: data)
        let all = result.recipes + result.plans
        guard (1...5000).contains(result.recipes.count), result.recipes.count == result.recipeCount,
              Set(all.map(\.id)).count == all.count, Set(result.ingredients.map(\.key)).count == result.ingredients.count,
              result.ingredients.allSatisfy({ $0.fdcID > 0 && $0.per100g.valid && $0.pricePerKg.isFinite && $0.pricePerKg >= 0 && !$0.priceBasis.isEmpty }) else { throw URLError(.cannotParseResponse) }
        let keys = Set(result.ingredients.map(\.key))
        guard all.allSatisfy({ r in
            guard let source = URL(string: r.sourceURL) else { return false }
            return !r.name.isEmpty && r.name.count <= 120 && r.id.count <= 100 && r.minutes > 0 && r.minutes <= 360 &&
                r.nutrition.energy > 0 && r.nutrition.energy <= 4000 && [r.nutrition.protein, r.nutrition.carbs, r.nutrition.fat].allSatisfy { (0...500).contains($0) } && r.cost.isFinite && r.cost >= 0 && r.cost <= 2000 &&
                !r.steps.isEmpty && r.steps.allSatisfy { !$0.isEmpty && $0.count <= 2000 } && !r.mealKinds.isEmpty &&
                !r.ingredients.isEmpty && r.ingredients.allSatisfy { keys.contains($0.key) && $0.grams.isFinite && $0.grams > 0 && $0.grams <= 2000 } &&
                source.scheme == "https" && source.host == "github.com" && source.path.hasPrefix("/Anduin2017/HowToCook/blob/") && source.user == nil && source.query == nil
        }) else { throw URLError(.cannotParseResponse) }
        return result
    }
    static var cacheURL: URL? { FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.appendingPathComponent("shiyi-recipe-catalog-v1.json") }
    static func restored() -> RecipeDatabase {
        guard let url = cacheURL, let data = try? Data(contentsOf: url), let cached = try? decode(data), cached.version.compare(bundled.version, options: .numeric) != .orderedAscending else { return bundled }
        return cached
    }
    static func download(from base: URL, etag: String?) async throws -> (RecipeDatabase?, String?) {
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false; config.urlCache = nil
        let session = URLSession(configuration: config, delegate: CatalogRedirects(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        var request = URLRequest(url: base.appendingPathComponent("catalog"))
        request.timeoutInterval = 20
        if let etag { request.setValue(etag, forHTTPHeaderField: "If-None-Match") }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        if http.statusCode == 304 { return (nil, etag) }
        guard http.statusCode == 200 else { throw URLError(.badServerResponse) }
        return (try decode(data), http.value(forHTTPHeaderField: "ETag"))
    }
}
private final class CatalogRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
}

enum RecipeSearch {
    static let aliases = [["番茄", "西红柿", "tomato"], ["土豆", "马铃薯"], ["卷心菜", "包菜", "洋白菜", "圆白菜"], ["西兰花", "青花菜"], ["花菜", "菜花"], ["红薯", "地瓜", "番薯"], ["小白菜", "青菜", "油菜"], ["鸡胸", "鸡肉", "chicken"], ["大米", "米饭", "rice"], ["酱油", "生抽", "老抽"], ["燕麦", "oat"], ["鸡蛋", "egg"]]
    static func matches(_ haystack: String, query: String) -> Bool {
        let tokens = query.trimmingCharacters(in: .whitespacesAndNewlines).split(whereSeparator: { $0.isWhitespace })
        return tokens.allSatisfy { part in
            let text = String(part)
            let choices = aliases.first { $0.contains(where: { $0.caseInsensitiveCompare(text) == .orderedSame }) } ?? [text]
            return choices.contains { haystack.localizedCaseInsensitiveContains($0) }
        }
    }
}
