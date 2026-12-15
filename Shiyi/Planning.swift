import Foundation

extension MealKind {
    static let mainMeals: [MealKind] = [.breakfast, .lunch, .dinner]
    var symbol: String {
        switch self {
        case .breakfast: return "sunrise.fill"
        case .lunch: return "sun.max.fill"
        case .dinner: return "moon.stars.fill"
        case .snack: return "cup.and.saucer.fill"
        }
    }
}

struct TakeoutFood: Identifiable {
    let name: String
    var allergens: Set<Allergen> = []
    var id: String { name }
}

struct TakeoutGuide: Identifiable {
    let id: String
    let title: String
    let symbol: String
    let subtitle: String
    let staples: [TakeoutFood]
    let proteins: [TakeoutFood]
    let produce: [TakeoutFood]
    let tip: String

    func choices(_ foods: [TakeoutFood], avoiding allergens: Set<Allergen>) -> String {
        let allowed = foods.filter { $0.allergens.isDisjoint(with: allergens) }.map(\.name)
        return allowed.isEmpty ? "按你的饮食需求向商家确认替代选项" : allowed.joined(separator: " / ")
    }

    static let all: [TakeoutGuide] = [
        .init(id: "rice", title: "盖饭 / 家常菜", symbol: "takeoutbag.and.cup.and.straw",
              subtitle: "从喜欢的主食、肉豆和蔬菜里搭一餐",
              staples: [.init(name: "米饭"), .init(name: "杂粮饭")],
              proteins: [.init(name: "鸡肉"), .init(name: "牛肉"), .init(name: "豆腐", allergens: [.soy])],
              produce: [.init(name: "青菜"), .init(name: "西兰花"), .init(name: "番茄")],
              tip: "选择你喜欢的菜和实际需要的份量。套餐蔬菜较少时，可以另加一份；酱汁按口味调整。"),
        .init(id: "noodles", title: "面馆 / 粉店", symbol: "fork.knife",
              subtitle: "在面或粉里，补上蛋白质和蔬菜",
              staples: [.init(name: "面条", allergens: [.wheat]), .init(name: "米粉"), .init(name: "米线")],
              proteins: [.init(name: "牛肉"), .init(name: "鸡蛋", allergens: [.egg]), .init(name: "豆腐", allergens: [.soy])],
              produce: [.init(name: "绿叶菜"), .init(name: "菌菇"), .init(name: "海带")],
              tip: "看看店里有哪些配菜，按喜好搭配。汤底、丸子、调味汁可能含未标注的配料，过敏时需单独确认。"),
        .init(id: "mala", title: "麻辣烫 / 自选烫菜", symbol: "flame",
              subtitle: "食材由你挑，留意三类食物是否都有",
              staples: [.init(name: "土豆"), .init(name: "玉米"), .init(name: "粉丝")],
              proteins: [.init(name: "鲜肉"), .init(name: "鸡蛋", allergens: [.egg]), .init(name: "豆制品", allergens: [.soy])],
              produce: [.init(name: "青菜"), .init(name: "菌菇"), .init(name: "冬瓜")],
              tip: "挑选喜欢的食材，不必照抄一份固定菜单。汤底和蘸料的配料也值得问清楚。"),
        .init(id: "canteen", title: "食堂 / 自选快餐", symbol: "tray",
              subtitle: "看当天的窗口，按三类食物自由组合",
              staples: [.init(name: "米饭"), .init(name: "红薯"), .init(name: "馒头", allergens: [.wheat])],
              proteins: [.init(name: "肉类"), .init(name: "鱼", allergens: [.fish]), .init(name: "豆腐", allergens: [.soy])],
              produce: [.init(name: "当天时蔬"), .init(name: "凉拌蔬菜")],
              tip: "不要求每次选同样的菜。当天有什么、你想吃什么，都可以成为选择依据。"),
        .init(id: "light", title: "轻食 / 简餐", symbol: "leaf",
              subtitle: "除了蔬菜，也看看主食和蛋白质",
              staples: [.init(name: "米饭"), .init(name: "玉米"), .init(name: "全麦面包", allergens: [.wheat])],
              proteins: [.init(name: "鸡肉"), .init(name: "鱼肉", allergens: [.fish]), .init(name: "豆类", allergens: [.soy])],
              produce: [.init(name: "蔬菜拼盘"), .init(name: "水果")],
              tip: "轻食不等于只吃菜。可以按饥饿感和日常活动选择主食、蛋白质与酱料的份量。"),
        .init(id: "convenience", title: "便利店 / 超市", symbol: "basket",
              subtitle: "从包装食物里，也能找到一餐的组合",
              staples: [.init(name: "饭团"), .init(name: "玉米"), .init(name: "面包", allergens: [.wheat])],
              proteins: [.init(name: "鸡肉"), .init(name: "鸡蛋", allergens: [.egg]), .init(name: "牛奶", allergens: [.milk]), .init(name: "豆浆", allergens: [.soy])],
              produce: [.init(name: "蔬菜沙拉"), .init(name: "水果")],
              tip: "包装上的配料、过敏原和营养标签比示意图片更可靠，记录时可以参考实际商品。"),
        .init(id: "breakfast", title: "早餐店 / 早点铺", symbol: "sunrise",
              subtitle: "从熟悉的早点中，搭出适合自己的一餐",
              staples: [.init(name: "包子 / 馒头", allergens: [.wheat]), .init(name: "玉米"), .init(name: "粥")],
              proteins: [.init(name: "鸡蛋", allergens: [.egg]), .init(name: "豆浆", allergens: [.soy]), .init(name: "牛奶", allergens: [.milk])],
              produce: [.init(name: "可搭配的蔬菜"), .init(name: "水果")],
              tip: "早点可以灵活组合，不必为了记录改变原来的店铺选择。夹馅、饮品和调味料按实际情况确认。")
    ]
}
