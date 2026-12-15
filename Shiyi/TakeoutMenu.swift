import Foundation

struct TakeoutCategory: Identifiable {
    let id: String
    let title: String
    let symbol: String
    let guideID: String
    var shortTitle: String {
        switch id {
        case "rice": return "盖饭"
        case "noodles": return "粉面"
        case "dumplings": return "饺子馄饨"
        case "mala": return "麻辣烫"
        case "canteen": return "食堂"
        case "fastfood": return "汉堡披萨"
        case "light": return "轻食"
        case "breakfast": return "早餐"
        case "convenience": return "便利店"
        case "grill": return "烧烤"
        default: return "火锅"
        }
    }
}

struct TakeoutDish: Identifiable {
    let name: String
    let categoryID: String
    let advice: String
    let aliases: String
    var id: String { categoryID + ":" + name }
    var category: TakeoutCategory { TakeoutMenu.categories.first { $0.id == categoryID }! }
    var knownAllergens: Set<Allergen> {
        var result: Set<Allergen> = []
        if ["面", "饺", "馄饨", "汉堡", "披萨", "三明治", "鸡肉卷", "包子", "馒头", "煎饼", "小笼包", "烧卖", "油条", "鸡腿堡", "凉皮"].contains(where: name.contains) { result.insert(.wheat) }
        if ["蛋", "木须肉", "煎饼果子"].contains(where: name.contains) { result.insert(.egg) }
        if ["牛奶", "酸奶"].contains(where: name.contains) { result.insert(.milk) }
        if ["豆腐", "豆浆", "豆奶"].contains(where: name.contains) { result.insert(.soy) }
        if name.contains("鱼") && !name.contains("鱼香") { result.insert(.fish) }
        if name.contains("虾") { result.insert(.shellfish) }
        if ["花生", "宫保鸡丁"].contains(where: name.contains) { result.insert(.nuts) }
        if name.contains("芝士") { result.insert(.milk) }
        if name.contains("螺蛳粉") { result.formUnion([.nuts, .shellfish, .soy]) }
        return result
    }
}

enum TakeoutMenu {
    static let categories: [TakeoutCategory] = [
        .init(id: "rice", title: "盖饭家常菜", symbol: "takeoutbag.and.cup.and.straw", guideID: "rice"),
        .init(id: "noodles", title: "粉面米线", symbol: "fork.knife", guideID: "noodles"),
        .init(id: "dumplings", title: "饺子馄饨", symbol: "fork.knife", guideID: "noodles"),
        .init(id: "mala", title: "麻辣烫冒菜", symbol: "flame", guideID: "mala"),
        .init(id: "canteen", title: "食堂自选", symbol: "tray", guideID: "canteen"),
        .init(id: "fastfood", title: "汉堡披萨", symbol: "takeoutbag.and.cup.and.straw", guideID: "rice"),
        .init(id: "light", title: "轻食简餐", symbol: "leaf", guideID: "light"),
        .init(id: "breakfast", title: "早餐汤粥", symbol: "sunrise", guideID: "breakfast"),
        .init(id: "convenience", title: "便利店", symbol: "basket", guideID: "convenience"),
        .init(id: "grill", title: "烧烤烤鱼", symbol: "flame", guideID: "rice"),
        .init(id: "hotpot", title: "火锅酸菜鱼", symbol: "flame", guideID: "mala"),
    ]
    private static let dishAliases: [String: String] = [
        "黄焖鸡米饭": "黄焖鸡", "番茄牛腩饭": "番茄牛腩 西红柿牛腩",
        "土豆牛肉饭": "土豆牛肉", "鱼香肉丝盖饭": "鱼香肉丝",
        "宫保鸡丁盖饭": "宫保鸡丁 宫爆鸡丁", "木须肉盖饭": "木须肉 木樨肉",
        "咖喱鸡饭": "咖喱鸡", "香菇鸡肉饭": "香菇鸡",
        "猪肉白菜饺子": "白菜水饺 白菜猪肉饺子", "牛肉水饺": "牛肉饺子",
        "鸡腿汉堡": "鸡肉汉堡 chickenburger burger", "牛肉汉堡": "beefburger",
        "牛肉面": "beefnoodles", "煎饼果子": "煎饼馃子",
    ]
    private static func dishes(_ category: String, _ values: [(String, String)]) -> [TakeoutDish] {
        values.map { TakeoutDish(name: $0.0, categoryID: category, advice: $0.1, aliases: dishAliases[$0.0] ?? "") }
    }
    static let all: [TakeoutDish] = dishes("rice", [
        ("黄焖鸡米饭", "先看看鸡肉、土豆和米饭的实际份量；套餐青菜少时可另配一份时蔬。"),
        ("番茄牛腩饭", "牛腩和番茄可以保留，看看是否还需要一份绿叶菜；米饭按饥饿感选择。"),
        ("土豆牛肉饭", "土豆也提供主食，米饭不必机械加倍；可搭青菜或凉拌黄瓜。"),
        ("鱼香肉丝盖饭", "肉丝与配菜份量因店而异，可看看是否需要另补蔬菜；酱汁按口味选择。"),
        ("宫保鸡丁盖饭", "留意鸡肉与花生等配料，过敏时先问商家；可搭一份清炒蔬菜。"),
        ("木须肉盖饭", "肉、鸡蛋和木耳本身就是不同搭配，看看套餐有没有足够蔬菜，再决定是否加菜。"),
        ("卤肉饭", "可以保留喜欢的卤肉，配一份青菜；是否加蛋、加饭由食量和当天活动决定。"),
        ("叉烧饭", "看看套餐的青菜与肉量，蔬菜不足时可加一份；饮品按自己喜好选。"),
        ("烧鸭饭", "按实际需要选鸭肉与米饭份量，可搭青菜或冬瓜汤，不要求换成固定减脂餐。"),
        ("咖喱鸡饭", "咖喱里常有土豆和胡萝卜，可再看看是否需要绿叶菜；米饭按饥饿感选择。"),
        ("香菇鸡肉饭", "鸡肉和香菇之外，可以看看店里有哪些绿叶菜，不必每次加同一种配菜。"),
        ("猪脚饭", "猪脚、卤汁和米饭按实际食量选，可从店里的青菜、萝卜等配菜里补一份。"),
        ("辣椒炒肉饭", "辣椒和肉丝的比例各店不同，想多吃蔬菜时可另配时蔬；不能吃辣也可换浇头。"),
        ("回锅肉盖饭", "可以照实选择喜欢的回锅肉，再配青菜；米饭与酱汁不要求按固定份量点。"),
        ("青椒肉丝饭", "有青椒也可以再搭另一种蔬菜，是否加肉或加饭按食量决定。"),
        ("卤鸡腿饭", "鸡腿、米饭和配菜一起看，蔬菜只有少量时可另外加一份；卤蛋不是必须加。"),
        ("茄子肉末饭", "肉末可能只是一点调味，想补蛋白质时可选鸡蛋、豆腐或肉；酱汁按口味选择。"),
    ]) + dishes("noodles", [
        ("牛肉面", "看看牛肉与青菜的实际份量，肉较少时可按需要加蛋或肉；面量由你决定。"),
        ("番茄鸡蛋面", "蛋量不足时可加一份鸡蛋或豆腐，想多吃些蔬菜也可另加青菜。"),
        ("鸡丝米线", "鸡丝、米线和配菜都看实际份量；只配少量菜叶时，可以另点一份蔬菜。"),
        ("砂锅米线", "可以选喜欢的肉、豆腐和蔬菜组合；丸子、汤底与蘸料配料向店里确认。"),
        ("螺蛳粉", "保留喜欢的口味，可按需要配鸡蛋或其他蛋白质与青菜；花生、虾等配料先核实。"),
        ("酸辣粉", "粉之外可按需要搭牛肉、鸡蛋或豆制品，再看看是否要加青菜。"),
        ("重庆小面", "想吃小面也可以，看看是否要加蛋、牛肉或时蔬；辣度与汤汁按口味选。"),
        ("热干面", "可按需要配鸡蛋、豆浆或其他蛋白质，蔬菜可以从店里的配菜中选择。"),
        ("炒河粉", "看看里面的肉、蛋与豆芽份量，不足时再加一份配菜，不按菜名猜营养数字。"),
        ("刀削面", "按喜欢的浇头选肉、蛋或豆腐，再配适量蔬菜；面量不固定限制。"),
        ("炸酱面", "黄瓜丝、面和肉酱一起看份量，肉酱偏少时可按需要配蛋或豆制品。"),
        ("兰州牛肉拉面", "看看实际牛肉和菜量，再决定加肉、加蛋或加菜；不用为了搭配放弃喜欢的面。"),
        ("桂林米粉", "卤肉或牛肉与米粉搭着吃，配菜较少时可加青菜；酸豆角等佐料不等于整份蔬菜。"),
        ("凉皮", "面筋与凉皮份量因店而异，可以配蛋、豆制品或肉，再按喜好加蔬菜。"),
        ("鸡肉意面", "面、鸡肉和蔬菜都看实际份量；奶油、芝士等酱料配料可先向店里核实。"),
    ]) + dishes("dumplings", [
        ("猪肉白菜饺子", "饺子数量看食量，可配蔬菜或清汤；不要把馅里少量白菜当成整份蔬菜。"),
        ("牛肉水饺", "按饥饿感选择份数，想补蔬菜时可配凉拌黄瓜或店里的时蔬。"),
        ("韭菜鸡蛋饺子", "鸡蛋与面皮都在这一餐里，配菜按喜好选；馅料和过敏原仍需核实。"),
        ("鲜肉馄饨", "看看实际馄饨与肉馅份量，食量较大时可另配主食或蛋白质。"),
        ("蒸饺", "可以按食量点，搭配店里的蔬菜或汤；不同馅料不套用同一份营养数字。"),
        ("小笼包", "可按需要配牛奶、豆浆或鸡蛋，蔬果也可以另搭，不强制固定套餐。"),
        ("沙县蒸饺", "蒸饺份数按食量选，可搭一份青菜或汤；想加蛋白质时再看看店里的蛋、肉或豆腐。"),
        ("烧卖", "有些烧卖以糯米为主，先看馅料，再按需要搭蛋、奶、豆制品或其他食物。"),
    ]) + dishes("mala", [
        ("麻辣烫", "自己挑食材即可：可选喜欢的主食、肉蛋豆和蔬菜；汤底及蘸料也可自行调整。"),
        ("冒菜", "看看套餐里肉、豆制品和蔬菜各有多少，想换某样时按店铺可选项调整。"),
        ("麻辣香锅", "可按人数和食量选食材，米饭是否需要另配由你决定；不必照搬固定清单。"),
    ]) + dishes("canteen", [
        ("食堂一荤两素", "按窗口当天的菜选择即可，主食、肉菜和蔬菜的份量都可以自己调整。"),
        ("番茄炒蛋配米饭", "可以再配一种绿叶菜，蛋量不够时按需要加豆腐、肉类或鸡蛋。"),
        ("清蒸鱼配时蔬", "鱼肉与蔬菜之外，按食量搭米饭、杂粮饭或其他主食。"),
        ("红烧肉配青菜", "可以保留喜欢的红烧肉，搭配青菜和适量主食，不用为了记录换菜单。"),
        ("土豆炖鸡套餐", "土豆和米饭都计入主食思路，再看看是否需要一份绿叶菜。"),
        ("食堂两荤一素", "先按喜欢的窗口选，肉菜、蔬菜与主食的份量都能调整；两荤也不代表一定需要额外加肉。"),
        ("西兰花炒肉配饭", "看看肉与西兰花的实际份量，也可以换成当天其他蔬菜，不要求固定吃西兰花。"),
        ("豆腐配青菜和米饭", "豆腐可作为这一餐的蛋白质来源之一，米饭和青菜按自己的食量选。"),
    ]) + dishes("fastfood", [
        ("鸡腿汉堡", "汉堡里已有面包和肉，蔬菜较少时可另配沙拉；配餐、饮品按喜好决定。"),
        ("牛肉汉堡", "看看是否带芝士、酱料等配料，可搭蔬菜；不把不同店的汉堡视为同一份营养。"),
        ("鸡肉卷", "卷饼、鸡肉和配菜都看实际份量，没吃饱时可按需要补一份餐食。"),
        ("披萨", "按人数和饥饿感选份量，可以配蔬菜或汤；不同饼底和配料差异较大。"),
        ("炸鸡", "按实际食量搭主食与蔬菜即可，餐食记录可以照实写，不需要为了打卡改名。"),
        ("芝士牛肉汉堡", "可保留喜欢的芝士与牛肉，蔬菜较少时另配沙拉；奶类、小麦等配料需核实。"),
        ("板烧鸡腿堡", "看看鸡肉、面包和蔬菜的份量，配餐不必固定选薯条，也可以自己组合。"),
    ]) + dishes("light", [
        ("鸡肉杂粮饭", "看看鸡肉、杂粮饭和蔬菜的份量，是否加量按饥饿感和活动量选择。"),
        ("牛肉能量碗", "能量碗不一定只配菜，主食也可按需要保留，酱料另放与否由你选择。"),
        ("虾仁沙拉配面包", "虾仁、面包和蔬菜一起看份量；单吃蔬菜不够饱时可以补主食或蛋白质。"),
        ("豆腐蔬菜饭", "豆腐也能搭配成一餐，米饭和蔬菜份量按实际需要选择。"),
        ("鸡肉三明治", "看看鸡肉和蔬菜夹料的份量，需要时可配水果或其他食物，面包类型由你选择。"),
        ("金枪鱼杂粮碗", "鱼肉、杂粮和蔬菜都按实际份量看，沙拉酱等配料向店里核实，不按名称推算营养数字。"),
    ]) + dishes("breakfast", [
        ("包子配鸡蛋豆浆", "包子馅料、鸡蛋和豆浆可灵活组合，吃多少按自己的食量决定。"),
        ("煎饼果子", "可以按口味选鸡蛋和其他夹料，想补蔬果时另搭即可，不需要套固定热量。"),
        ("肠粉", "看看肉、蛋或虾的实际夹料与份量，没吃饱时可按需要搭配其他食物。"),
        ("皮蛋瘦肉粥", "看看粥里的肉与蛋量，食量较大时可以另配包子或其他蛋白质。"),
        ("小米粥配玉米", "这组主要提供谷物，是否再配鸡蛋、奶或豆制品，按需要选择。"),
        ("燕麦牛奶", "可以按饥饿感配鸡蛋或水果；包装燕麦和奶的成分以实际商品为准。"),
        ("豆腐脑配包子", "豆腐脑的甜咸和包子馅料按喜好选，想补蔬果时另搭即可；配料需向店里确认。"),
        ("豆浆油条", "可以按食量搭鸡蛋或其他食物，蔬果也可从方便买到的选择里另配。"),
        ("胡辣汤配馒头", "汤中肉、豆制品和粉条的份量各店不同，先看实际配料，再决定是否加餐。"),
    ]) + dishes("convenience", [
        ("饭团配茶叶蛋", "看看饭团夹料与鸡蛋份量，蔬菜较少时可另配沙拉或其他蔬果。"),
        ("三明治配牛奶", "面包与夹料各看实际份量，乳制品是否适合自己按需要选择。"),
        ("关东煮配饭团", "关东煮可以挑蛋、豆腐或蔬菜等，具体配料与过敏原以包装或店铺说明为准。"),
        ("玉米配酸奶", "按实际食量选择份量，想补蛋白质时可再看看鸡蛋、豆制品或其他选择。"),
    ]) + dishes("grill", [
        ("烤肉拌饭", "看看肉、饭和蔬菜各有多少，配菜不足时可另加时蔬，不固定要求某家店。"),
        ("烤鱼配米饭", "按人数与食量选鱼和米饭，可搭店里的蔬菜；鱼刺与调味配料注意实际情况。"),
        ("烤鸡腿配蔬菜", "鸡腿、蔬菜和主食都可以自由组合，是否加饭按饥饿感决定。"),
        ("烤串配主食", "按人数选择喜欢的串，也可搭蔬菜与饭、饼等主食；不用只点肉或只点菜。"),
    ]) + dishes("hotpot", [
        ("自选火锅", "按喜欢的汤底挑肉、豆制品、蔬菜和主食，份量看人数与食量，不必照抄套餐。"),
        ("小火锅", "看看固定套餐里各类食材的份量，再按需要加主食、肉豆或蔬菜。"),
        ("酸菜鱼", "鱼肉之外可按需要搭米饭和蔬菜，实际汤底、调味料及过敏原向商家核实。"),
    ])
    static func matches(_ query: String, category: String = "all") -> [TakeoutDish] {
        let text = searchText(query)
        return all.filter { dish in
            guard category == "all" || dish.categoryID == category else { return false }
            let terms = dish.name + " " + dish.category.title + " " + dish.aliases
            return RecipeSearch.matches(terms, query: text) || (!text.isEmpty && text.contains(dish.name))
        }
    }
    static func searchText(_ query: String) -> String {
        var text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        for prefix in ["我今天想吃", "我想吃", "今天想吃", "想吃", "来一份"] where text.hasPrefix(prefix) {
            text = String(text.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            break
        }
        return text.isEmpty ? query.trimmingCharacters(in: .whitespacesAndNewlines) : text
    }
    static func suggestions(on date: Date, kind: MealKind, avoiding: Set<Allergen> = [], count: Int = 3, batch: Int = 0) -> [TakeoutDish] {
        let pool = all.filter { (kind == .breakfast ? ["breakfast", "convenience"].contains($0.categoryID) : $0.categoryID != "breakfast") && $0.knownAllergens.isDisjoint(with: avoiding) }
        guard !pool.isEmpty else { return [] }
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        let year: Int = c.year ?? 0
        let month: Int = c.month ?? 0
        let day: Int = c.day ?? 0
        let mealOffset: Int = MealKind.mainMeals.firstIndex(of: kind) ?? 0
        let seed: Int = abs(year * 372 + month * 31 + day + mealOffset * 17)
        let total = min(max(count, 0), pool.count)
        guard total > 0 else { return [] }
        let round = max(0, batch) % pool.count
        let start = (seed % pool.count + round * 3) % pool.count
        let ordered = (0..<pool.count).map { pool[(start + $0) % pool.count] }
        guard total <= 3 else { return Array(ordered.prefix(total)) }
        var seenCategories = Set<String>()
        let categoryIDs = pool.map(\.categoryID).filter { seenCategories.insert($0).inserted }
        var selected: [TakeoutDish] = []
        for index in 0..<min(total, categoryIDs.count) {
            let categoryID = categoryIDs[(seed + round * 3 + index) % categoryIDs.count]
            let choices = pool.filter { $0.categoryID == categoryID }
            let choiceIndex = (seed / categoryIDs.count + round * 3 + index * 5) % choices.count
            selected.append(choices[choiceIndex])
        }
        if selected.count == total { return selected }
        for dish in ordered where !selected.contains(where: { $0.id == dish.id }) {
            selected.append(dish)
            if selected.count == total { break }
        }
        return Array(selected.prefix(total))
    }
    static func dish(named name: String) -> TakeoutDish? {
        let text = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if let exact = all.first(where: { text == $0.name }) { return exact }
        if let named = all.filter({ text.contains($0.name) }).max(by: { $0.name.count < $1.name.count }) { return named }
        let compact = text.filter { !$0.isWhitespace }.lowercased()
        let aliases = all.flatMap { dish in dish.aliases.split(separator: " ").map { (dish, String($0).lowercased()) } }
        return aliases.filter { compact.contains($0.1) }.max { $0.1.count < $1.1.count }?.0
    }
    static func advice(for name: String) -> String {
        dish(named: name)?.advice ?? "先按自己的喜好选餐，再看看是否需要补充主食、肉蛋豆奶或蔬菜。实际份量和花费由你决定。"
    }
}
