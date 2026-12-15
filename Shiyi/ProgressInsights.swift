import Foundation

enum JoinDateSource: String, Codable {
    case firstLaunch, historicalRecord, upgrade
    var explanation: String {
        switch self {
        case .firstLaunch: return "从首次打开食宜开始，按本机日历计时。"
        case .historicalRecord: return "旧版没有加入日期，天数按最早的本机记录估算；补记更早的餐食不会改变这个日期。"
        case .upgrade: return "旧版没有加入日期或可参考的记录，天数从本次更新开始计时。"
        }
    }
}

struct GrowthLevel: Identifiable, Equatable {
    let id: Int
    let days: Int
    let title: String
    let symbol: String
    static let all: [GrowthLevel] = [
        .init(id: 1, days: 0, title: "初见食宜", symbol: "leaf"),
        .init(id: 2, days: 3, title: "三餐探索者", symbol: "leaf.fill"),
        .init(id: 3, days: 7, title: "一周小坚持", symbol: "sunrise.fill"),
        .init(id: 4, days: 14, title: "饮食记录家", symbol: "book.closed.fill"),
        .init(id: 5, days: 30, title: "规律生活家", symbol: "medal.fill"),
        .init(id: 6, days: 60, title: "自己的节奏", symbol: "heart.circle.fill"),
        .init(id: 7, days: 100, title: "百日同行者", symbol: "crown.fill")
    ]
    static func current(for checkInDays: Int) -> GrowthLevel {
        all.last { $0.days <= max(0, checkInDays) } ?? all[0]
    }
    var next: GrowthLevel? { Self.all.first { $0.days > days } }
    func progress(for checkInDays: Int) -> Double {
        guard let next else { return 1 }
        return min(1, max(0, Double(checkInDays - days) / Double(next.days - days)))
    }
}

struct ProgressDay: Identifiable {
    let date: Date
    let kinds: Set<MealKind>
    let entryCount: Int
    let checkedIn: Bool
    let isFuture: Bool
    var id: Date { date }
    var mainMealCount: Int { kinds.intersection(Set(MealKind.mainMeals)).count }
    var accessibilityID: String { "footprint-day-" + String(Int(date.timeIntervalSince1970)) }
}

struct MealRhythm: Identifiable {
    let kind: MealKind
    let days: Int
    var id: MealKind { kind }
}

struct ProgressInsights {
    let days: [ProgressDay]
    let lastSeven: [ProgressDay]
    let rhythm: [MealRhythm]
    var recordedDays: Int { lastSeven.filter { $0.entryCount > 0 }.count }
    var threeMealDays: Int { lastSeven.filter { $0.mainMealCount == 3 }.count }
    var snackDays: Int { lastSeven.filter { $0.kinds.contains(.snack) }.count }

    init(entries: [MealEntry], checkIns: [DailyCheckIn], now: Date = .now, calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: now)
        // Monday to Sunday, four weeks; future cells are visible but never counted.
        var mondayCalendar = calendar
        mondayCalendar.firstWeekday = 2
        let thisWeek = mondayCalendar.dateInterval(of: .weekOfYear, for: today)?.start ?? today
        let first = calendar.date(byAdding: .day, value: -21, to: thisWeek) ?? today
        let recent = calendar.date(byAdding: .day, value: -6, to: today) ?? today
        let lower = min(first, recent)
        let grouped = Dictionary(grouping: entries.filter { $0.date >= lower && $0.date <= now }) {
            calendar.startOfDay(for: $0.date)
        }
        let checked = Set(checkIns.filter { $0.date <= now }.map { calendar.startOfDay(for: $0.date) })
        func day(_ date: Date) -> ProgressDay {
            let items = grouped[date] ?? []
            return ProgressDay(date: date, kinds: Set(items.map(\.kind)), entryCount: items.count,
                               checkedIn: checked.contains(date), isFuture: date > today)
        }
        days = (0..<28).compactMap { calendar.date(byAdding: .day, value: $0, to: first) }.map(day)
        let seven = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: recent) }.map(day)
        lastSeven = seven
        rhythm = MealKind.mainMeals.map { kind in MealRhythm(kind: kind, days: seven.filter { $0.kinds.contains(kind) }.count) }
    }
}
