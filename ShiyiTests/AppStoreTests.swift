import XCTest
import Foundation
import UIKit
@testable import Shiyi

final class AppStoreTests: XCTestCase {
    @MainActor func testMembershipFirstOpenPersistsAcrossProfileEditsAndReload() throws {
        let suite = "ShiyiJoin." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let date = Date.now.addingTimeInterval(-86400 * 10)
        let store = AppStore(defaults: defaults, now: date)
        store.saveProfile(Profile()); store.toggleBeginner()
        let restored = AppStore(defaults: defaults)
        XCTAssertEqual(restored.joinedAt, date)
        XCTAssertEqual(restored.joinedAtSource, .firstLaunch)
        XCTAssertGreaterThanOrEqual(restored.joinedDays(), 10)
    }

    @MainActor func testLegacyMembershipUsesEarliestRecordOnceWithoutRemovingEntries() throws {
        let suite = "ShiyiLegacyJoin." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let first = Calendar.current.date(byAdding: .day, value: -8, to: Date.now)!
        let old = AppStore(defaults: nil)
        old.saveProfile(Profile()); old.recordCustom(name: "旧记录", kind: .lunch, date: first)
        var raw = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(old.exportJSON.utf8)) as? [String: Any])
        raw["version"] = 2; raw.removeValue(forKey: "joinedAt"); raw.removeValue(forKey: "joinedAtSource")
        defaults.set(try JSONSerialization.data(withJSONObject: raw), forKey: AppStore.storageKey)
        let migrated = AppStore(defaults: defaults)
        XCTAssertEqual(migrated.entries, old.entries)
        XCTAssertEqual(migrated.joinedAt, first)
        XCTAssertEqual(migrated.joinedAtSource, .historicalRecord)
        migrated.recordCustom(name: "后来补记", kind: .dinner, date: first.addingTimeInterval(-86400 * 20))
        XCTAssertEqual(AppStore(defaults: defaults).joinedAt, first)
        XCTAssertEqual(AppStore(defaults: defaults).entries.count, 2)
    }

    @MainActor func testLegacyProfileWithoutRecordsMarksFeatureStart() throws {
        let suite = "ShiyiJoinUpgrade." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let old = SavedState(profile: Profile(), entries: [], measurements: [])
        var raw = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(old)) as? [String: Any])
        raw["version"] = 2
        let now = Date.now
        defaults.set(try JSONSerialization.data(withJSONObject: raw), forKey: AppStore.storageKey)
        let migrated = AppStore(defaults: defaults, now: now)
        XCTAssertEqual(migrated.joinedAt, now)
        XCTAssertEqual(migrated.joinedAtSource, .upgrade)
        XCTAssertEqual(migrated.joinedDays(asOf: now), 1)
    }

    @MainActor func testJoinedDaysUseCalendarDaysAcrossDSTAndFutureClock() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        let formatter = ISO8601DateFormatter()
        let first = try XCTUnwrap(formatter.date(from: "2026-03-07T17:00:00Z"))
        let next = try XCTUnwrap(formatter.date(from: "2026-03-09T16:00:00Z"))
        let store = AppStore(defaults: nil, now: first)
        XCTAssertEqual(store.joinedDays(asOf: next, calendar: calendar), 3)
        XCTAssertEqual(store.joinedDays(asOf: first.addingTimeInterval(-86400), calendar: calendar), 1)
    }

    func testGrowthLevelsUseCumulativeDaysAndClampProgress() {
        XCTAssertEqual(GrowthLevel.all.count, 7)
        for level in GrowthLevel.all { XCTAssertEqual(GrowthLevel.current(for: level.days), level) }
        XCTAssertEqual(GrowthLevel.current(for: -1).id, 1)
        XCTAssertEqual(GrowthLevel.current(for: 10000).id, 7)
        XCTAssertEqual(GrowthLevel.all[0].progress(for: -10), 0)
        XCTAssertEqual(GrowthLevel.all[0].progress(for: 100), 1)
        XCTAssertEqual(GrowthLevel.all.last?.progress(for: 1000), 1)
    }

    @MainActor func testProgressRhythmCountsDistinctKindsAndDaysAndExcludesFuture() {
        let store = AppStore(defaults: nil)
        store.recordCustom(name: "早餐一", kind: .breakfast)
        store.recordCustom(name: "早餐二", kind: .breakfast)
        store.recordCustom(name: "加餐", kind: .snack)
        var entries = store.entries
        entries.append(MealEntry(mealID: "future", name: "明天", kind: .dinner, portion: 1,
                                 date: .now.addingTimeInterval(86400), nutrition: .zero))
        let result = ProgressInsights(entries: entries, checkIns: [])
        XCTAssertEqual(result.recordedDays, 1)
        XCTAssertEqual(result.threeMealDays, 0)
        XCTAssertEqual(result.snackDays, 1)
        XCTAssertEqual(result.rhythm.first { $0.kind == .breakfast }?.days, 1)
        XCTAssertEqual(result.rhythm.first { $0.kind == .dinner }?.days, 0)
        XCTAssertEqual(result.lastSeven.last?.entryCount, 3)
    }

    func testFootprintCalendarHas28DaysMondayStartAndDisabledFuture() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Shanghai"))
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-09T06:00:00Z"))
        let result = ProgressInsights(entries: [], checkIns: [], now: now, calendar: calendar)
        XCTAssertEqual(result.days.count, 28)
        XCTAssertEqual(Set(result.days.map(\.date)).count, 28)
        XCTAssertEqual(calendar.component(.weekday, from: result.days[0].date), 2)
        XCTAssertEqual(result.days.filter(\.isFuture).count, 4)
        XCTAssertEqual(result.lastSeven.count, 7)
        XCTAssertEqual(result.recordedDays, 0)
    }

    func testProgressCalendarRespectsLocalMidnight() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Singapore"))
        let formatter = ISO8601DateFormatter()
        let before = try XCTUnwrap(formatter.date(from: "2020-12-09T15:59:00Z"))
        let after = try XCTUnwrap(formatter.date(from: "2020-12-09T16:01:00Z"))
        let entries = [before, after].map { MealEntry(mealID: "custom", name: "晚餐", kind: .dinner, portion: 1, date: $0, nutrition: .zero, hasNutrition: false) }
        let result = ProgressInsights(entries: entries, checkIns: [], now: after, calendar: calendar)
        XCTAssertEqual(result.recordedDays, 2)
        XCTAssertEqual(result.rhythm.first { $0.kind == .dinner }?.days, 2)
    }

    func testWeatherRequestQuantizesCoordinatesUsesOnlyApprovedHTTPSHost() throws {
        let coordinate = try WeatherCoordinate(latitude: 31.23456789, longitude: 121.47398765)
        XCTAssertEqual(coordinate.latitude, 31.2)
        XCTAssertEqual(coordinate.longitude, 121.5)
        let request = try WeatherAPI.request(for: coordinate)
        let url = try XCTUnwrap(request.url)
        XCTAssertEqual(url.scheme, "https")
        XCTAssertEqual(url.host, "api.open-meteo.com")
        XCTAssertNil(url.user); XCTAssertNil(url.password)
        XCTAssertFalse(url.absoluteString.contains("23456789"))
        XCTAssertFalse(url.absoluteString.contains("key="))
        XCTAssertThrowsError(try WeatherCoordinate(latitude: .nan, longitude: 0))
        XCTAssertThrowsError(try WeatherCoordinate(latitude: 91, longitude: 0))
        XCTAssertThrowsError(try WeatherCoordinate(latitude: 0, longitude: -181))
    }

    private func weatherData(time: Double, temperature: Double = 22, code: Int = 2) throws -> Data {
        try JSONSerialization.data(withJSONObject: ["current": ["time": time, "temperature_2m": temperature, "apparent_temperature": 21, "weather_code": code, "is_day": 1]])
    }

    func testWeatherDecoderValidatesCodesNumbersAndFreshness() throws {
        let now = Date.now
        let data = try weatherData(time: now.timeIntervalSince1970)
        let weather = try WeatherReading.decode(data, now: now)
        XCTAssertEqual(weather.condition, "多云"); XCTAssertEqual(weather.temperatureText, "22°")
        XCTAssertEqual(weather.symbol, "cloud.sun.fill")
        XCTAssertThrowsError(try WeatherReading.decode(weatherData(time: now.timeIntervalSince1970, temperature: 999), now: now))
        XCTAssertThrowsError(try WeatherReading.decode(weatherData(time: now.timeIntervalSince1970, code: 1234), now: now))
        XCTAssertThrowsError(try WeatherReading.decode(weatherData(time: now.timeIntervalSince1970 + 3600), now: now))
    }

    func testWeatherCannotDisplayStaleDataAsCurrent() throws {
        let now = Date.now
        let reading = try WeatherReading.decode(weatherData(time: now.timeIntervalSince1970), now: now)
        XCTAssertTrue(reading.isRecent(at: now)); XCTAssertTrue(reading.isUsable(at: now))
        XCTAssertFalse(reading.isRecent(at: now.addingTimeInterval(901)))
        XCTAssertFalse(reading.isUsable(at: now.addingTimeInterval(10801)))
        XCTAssertThrowsError(try WeatherReading.decode(weatherData(time: now.timeIntervalSince1970 - 10801), now: now))
    }

    @MainActor func testWeatherPreviewNeverChangesRealPreferences() throws {
        let suite = "ShiyiWeatherPreview." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: WeatherStore.enabledKey)
        let weather = WeatherStore(defaults: defaults, preview: true)
        XCTAssertFalse(weather.enabled); XCTAssertNil(weather.reading)
        weather.enable(); weather.refresh(force: true); weather.disable()
        XCTAssertEqual(weather.status, .idle)
        XCTAssertTrue(defaults.bool(forKey: WeatherStore.enabledKey))
        XCTAssertEqual(defaults.dictionaryRepresentation().keys.filter { $0.contains("latitude") || $0.contains("longitude") }.count, 0)
    }

    @MainActor func testMembershipResetClearsGrowthAndSetsNewBeginning() {
        let store = AppStore(defaults: nil, now: .now.addingTimeInterval(-86400 * 100))
        store.recordCustom(name: "午餐", kind: .lunch); store.checkIn()
        store.reset()
        XCTAssertEqual(store.joinedDays(), 1)
        XCTAssertEqual(store.growthLevel.id, 1)
        XCTAssertTrue(store.entries.isEmpty)
        XCTAssertEqual(store.joinedAtSource, .firstLaunch)
    }

    func testWeatherRejectsOversizedAndMalformedResponses() {
        XCTAssertThrowsError(try WeatherReading.decode(Data(repeating: 32, count: 65537)))
        XCTAssertThrowsError(try WeatherReading.decode(Data("{}".utf8)))
        XCTAssertThrowsError(try WeatherReading.decode(Data("not json".utf8)))
    }

    @MainActor func testExportIncludesJoinDateButNeverWeatherCoordinates() throws {
        let store = AppStore.preview()
        let data = Data(store.exportJSON.utf8)
        let saved = try JSONDecoder().decode(SavedState.self, from: data)
        XCTAssertEqual(saved.joinedAt, store.joinedAt)
        XCTAssertEqual(saved.joinedAtSource, .firstLaunch)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertNil(object["weather"]); XCTAssertNil(object["latitude"]); XCTAssertNil(object["longitude"])
    }

    @MainActor func testApprovedStartupResourcesAndFontAreAvailableOffline() throws {
        XCTAssertNotNil(UIFont(name: StartupBranding.fontName, size: 60))
        XCTAssertNotNil(UIImage(named: "LaunchCeramic"))
        XCTAssertNotNil(UIColor(named: "LaunchBackground"))
        XCTAssertNotNil(Bundle.main.url(forResource: "LaunchFont-OFL", withExtension: "txt"))
        let launch = try XCTUnwrap(Bundle.main.object(forInfoDictionaryKey: "UILaunchScreen") as? [String: Any])
        XCTAssertEqual(launch["UIColorName"] as? String, "LaunchBackground")
        XCTAssertTrue(StartupBranding.versionLabel.hasPrefix("v"))
    }

    func testPortionScaling() {
        let meal = MealCatalog.meals[0]
        XCTAssertEqual(meal.nutrition.scaled(by: 0.5).energy, 260)
        XCTAssertEqual(meal.nutrition.scaled(by: 1.5).protein, 57)
        XCTAssertEqual(meal.nutrition.scaled(by: .nan), .zero)
    }

    func testRecommendationsDoNotCreateRecords() async {
        await MainActor.run {
            let store = AppStore(defaults: nil)
            store.saveProfile(Profile())
            XCTAssertFalse(store.recommendations(scene: .cooking, budget: 40).isEmpty)
            XCTAssertTrue(store.entries.isEmpty)
            XCTAssertEqual(store.totals(), .zero)
        }
    }

    func testSceneBudgetAndAllergensAreHardFilters() async {
        await MainActor.run {
            let store = AppStore(defaults: nil)
            var p = Profile()
            p.allergens = [.soy, .wheat, .fish, .shellfish, .milk, .egg]
            store.saveProfile(p)
            let list = store.recommendations(scene: .outside, budget: 30)
            XCTAssertFalse(list.isEmpty)
            for meal in list {
                XCTAssertTrue(meal.scenes.contains(.outside))
                XCTAssertLessThanOrEqual(meal.outsidePrice, 30)
                XCTAssertTrue(meal.allergens.isDisjoint(with: p.allergens))
            }
            XCTAssertTrue(store.recommendations(scene: .outside, budget: 1).isEmpty)
        }
    }

    func testSearchUsesIngredientsAndHonorsScene() async {
        await MainActor.run {
            let store = AppStore(defaults: nil)
            let result = store.recommendations(scene: .cooking, budget: 80, query: "豆腐")
            XCTAssertTrue(result.contains { $0.id == "tofu" })
            XCTAssertGreaterThan(result.count, 5)
            XCTAssertTrue(result.allSatisfy { $0.ingredients.contains { $0.name.contains("豆腐") } })
            XCTAssertTrue(store.recommendations(scene: .outside, budget: 80, query: "燕麦").isEmpty)
        }
    }

    func testActualPortionAndRemovalChangeTotals() async {
        await MainActor.run {
            let store = AppStore(defaults: nil)
            let meal = MealCatalog.meals[0]
            XCTAssertFalse(store.record(meal, portion: -1, kind: .lunch))
            XCTAssertFalse(store.record(meal, portion: .infinity, kind: .lunch))
            XCTAssertTrue(store.record(meal, portion: 0.5, kind: .lunch))
            XCTAssertEqual(store.totals().energy, 260)
            XCTAssertEqual(store.totals().protein, 19)
            store.removeEntry(id: store.entries[0].id)
            XCTAssertEqual(store.totals(), .zero)
        }
    }

    func testDailyTotalsRespectCalendarBoundaries() async {
        await MainActor.run {
            let store = AppStore(defaults: nil)
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(identifier: "Asia/Singapore")!
            let formatter = ISO8601DateFormatter()
            let first = formatter.date(from: "2020-12-09T15:00:00Z")!
            let second = formatter.date(from: "2020-12-09T17:00:00Z")!
            store.record(MealCatalog.meals[0], portion: 1, kind: .dinner, date: first)
            store.record(MealCatalog.meals[0], portion: 0.5, kind: .breakfast, date: second)
            XCTAssertEqual(store.totals(on: second, calendar: calendar).energy, 260)
            XCTAssertEqual(store.entries(on: first, calendar: calendar).count, 1)
        }
    }

    func testPersistenceReloadAndReset() async {
        await MainActor.run {
            let suite = "ShiyiTests." + UUID().uuidString
            let defaults = UserDefaults(suiteName: suite)!
            defer { defaults.removePersistentDomain(forName: suite) }
            let first = AppStore(defaults: defaults)
            var p = Profile()
            p.goal = .gain
            p.targets = p.goal.sampleTarget
            first.saveProfile(p)
            first.record(MealCatalog.meals[0], portion: 1.5, kind: .lunch)
            let restored = AppStore(defaults: defaults)
            XCTAssertEqual(restored.profile, p)
            XCTAssertEqual(restored.entries, first.entries)
            restored.reset()
            let cleared = AppStore(defaults: defaults)
            XCTAssertNil(cleared.profile)
            XCTAssertTrue(cleared.entries.isEmpty)
        }
    }

    func testMeasurementUpsertsAndRejectsInvalidValues() async {
        await MainActor.run {
            let store = AppStore(defaults: nil)
            let date = Calendar.current.startOfDay(for: .now)
            XCTAssertTrue(store.saveMeasurement(date: date, weight: 65, waist: nil))
            XCTAssertTrue(store.saveMeasurement(date: date, weight: 64.8, waist: 75))
            XCTAssertEqual(store.measurements.count, 1)
            XCTAssertEqual(store.measurements[0].weight, 64.8)
            XCTAssertFalse(store.saveMeasurement(date: date, weight: .nan, waist: nil))
            XCTAssertFalse(store.saveMeasurement(date: .now.addingTimeInterval(86_400), weight: 65, waist: nil))
            XCTAssertFalse(store.saveMeasurement(date: date, weight: nil, waist: nil))
        }
    }

    func testExportIsDecodableSnapshot() async {
        await MainActor.run {
            let store = AppStore.preview()
            let saved = try? JSONDecoder().decode(SavedState.self, from: Data(store.exportJSON.utf8))
            XCTAssertEqual(saved?.version, 3)
            XCTAssertEqual(saved?.entries.count, 1)
            XCTAssertNotNil(saved?.profile)
        }
    }

    func testVersionOneMigrationPreservesOldMealSnapshots() async throws {
        try await MainActor.run {
            let suite = "ShiyiMigration." + UUID().uuidString
            let defaults = UserDefaults(suiteName: suite)!
            defer { defaults.removePersistentDomain(forName: suite) }
            let old = AppStore.preview()
            var raw = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(old.exportJSON.utf8)) as? [String: Any])
            raw["version"] = 1; raw.removeValue(forKey: "plans"); raw.removeValue(forKey: "checkIns")
            var entries = try XCTUnwrap(raw["entries"] as? [[String: Any]])
            for index in entries.indices { entries[index].removeValue(forKey: "hasNutrition") }
            raw["entries"] = entries
            defaults.set(try JSONSerialization.data(withJSONObject: raw), forKey: AppStore.storageKey)
            let restored = AppStore(defaults: defaults)
            XCTAssertNil(restored.errorMessage)
            XCTAssertEqual(restored.entries, old.entries)
            XCTAssertTrue(restored.entries[0].hasNutrition)
            XCTAssertEqual(restored.totals().energy, 520)
            XCTAssertTrue(restored.plans.isEmpty)
            XCTAssertTrue(restored.checkIns.isEmpty)
            restored.recordCustom(name: "自选午餐", kind: .lunch)
            XCTAssertEqual(AppStore(defaults: defaults).entries.count, 2)
        }
    }

    func testUnreadableNewerVersionCannotBeOverwrittenByEditing() async throws {
        try await MainActor.run {
            let suite = "ShiyiFuture." + UUID().uuidString
            let defaults = UserDefaults(suiteName: suite)!
            defer { defaults.removePersistentDomain(forName: suite) }
            var raw = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(AppStore.preview().exportJSON.utf8)) as? [String: Any])
            raw["version"] = 99
            let original = try JSONSerialization.data(withJSONObject: raw)
            defaults.set(original, forKey: AppStore.storageKey)
            let restored = AppStore(defaults: defaults)
            XCTAssertNotNil(restored.errorMessage)
            restored.saveProfile(Profile())
            XCTAssertFalse(restored.recordCustom(name: "不应覆盖", kind: .lunch))
            restored.updatePlan(on: .now, kind: .lunch, scene: .outside)
            XCTAssertEqual(defaults.data(forKey: AppStore.storageKey), original)
        }
    }

    func testDailyMealPlansPersistIndependentlyWithoutCreatingRecords() async {
        await MainActor.run {
            let suite = "ShiyiPlans." + UUID().uuidString
            let defaults = UserDefaults(suiteName: suite)!
            defer { defaults.removePersistentDomain(forName: suite) }
            let store = AppStore(defaults: defaults)
            let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: .now)!
            store.updatePlan(on: .now, kind: .lunch, scene: .outside, guideID: "noodles")
            store.updatePlan(on: tomorrow, kind: .lunch, scene: .cooking, mealID: "chicken")
            store.updatePlan(on: .now, kind: .breakfast, scene: .cooking, mealID: "egg-toast")
            let restored = AppStore(defaults: defaults)
            XCTAssertEqual(restored.plan(on: .now, kind: .lunch).guideID, "noodles")
            XCTAssertEqual(restored.plan(on: tomorrow, kind: .lunch).mealID, "chicken")
            XCTAssertEqual(restored.plan(on: .now, kind: .breakfast).mealID, "egg-toast")
            XCTAssertTrue(restored.entries.isEmpty)
            let previous = restored.plan(on: .now, kind: .lunch).outsideMealName
            restored.swapPlan(on: .now, kind: .lunch)
            let firstChoice = restored.plan(on: .now, kind: .lunch).outsideMealName
            XCTAssertNotNil(firstChoice, "旧类型计划换建议后应得到具体菜名")
            XCTAssertNotEqual(firstChoice, previous)
            restored.swapPlan(on: .now, kind: .lunch)
            XCTAssertNotEqual(restored.plan(on: .now, kind: .lunch).outsideMealName, firstChoice, "换建议应更换具体餐食，同类餐食也可选择")
            XCTAssertTrue(restored.entries.isEmpty)
            XCTAssertEqual(restored.plan(on: tomorrow, kind: .lunch).mealID, "chicken")
            XCTAssertFalse(restored.recordCustom(name: "未来不能算已吃", kind: .lunch, date: tomorrow))
        }
    }

    func testFreeRecordsKeepUnknownNutritionAndCanBeRepeated() async {
        await MainActor.run {
            let store = AppStore(defaults: nil)
            XCTAssertFalse(store.recordCustom(name: "  ", kind: .lunch))
            XCTAssertTrue(store.recordCustom(name: "  自选炒菜和米饭  ", kind: .lunch))
            let entry = store.entries[0]
            XCTAssertEqual(entry.name, "自选炒菜和米饭")
            XCTAssertFalse(entry.hasNutrition)
            XCTAssertTrue(store.recordAgain(entry, kind: .dinner))
            XCTAssertFalse(store.entries[1].hasNutrition)
            XCTAssertNotEqual(entry.id, store.entries[1].id)
            XCTAssertEqual(store.recentEntries.count, 1)
            store.record(MealCatalog.meals[0], portion: 0.5, kind: .lunch)
            XCTAssertEqual(store.totals().energy, 260)
        }
    }

    func testCheckInRequiresRecordDeduplicatesAndRetainsCumulativeBadges() async {
        await MainActor.run {
            let store = AppStore(defaults: nil)
            let calendar = Calendar.current
            let today = calendar.startOfDay(for: .now)
            XCTAssertFalse(store.checkIn(on: today))
            for offset in [-5, -4, -2, -1, 0] {
                let date = calendar.date(byAdding: .day, value: offset, to: today)!
                XCTAssertTrue(store.recordCustom(name: "自由搭配", kind: .lunch, date: date))
                XCTAssertTrue(store.checkIn(on: date))
                XCTAssertFalse(store.checkIn(on: date))
            }
            XCTAssertEqual(store.totalCheckInDays, 5)
            XCTAssertEqual(store.currentStreak(asOf: today), 3)
            XCTAssertEqual(store.earnedAchievements.map(\.days), [1, 3])
            let afterGap = calendar.date(byAdding: .day, value: 2, to: today)!
            XCTAssertEqual(store.currentStreak(asOf: afterGap), 0)
            XCTAssertEqual(store.totalCheckInDays, 5)
            XCTAssertEqual(store.earnedAchievements.count, 2)
            XCTAssertFalse(store.checkIn(on: afterGap))
        }
    }

    func testBreakfastAndAllergenAdjustedPlanAndOpenTakeoutOptions() async {
        await MainActor.run {
            let store = AppStore(defaults: nil)
            var profile = Profile()
            profile.eatingHabit = "主要自己做饭"
            store.saveProfile(profile)
            let breakfast = store.plan(on: .now, kind: .breakfast)
            XCTAssertTrue(store.meal(id: breakfast.mealID)?.mealKinds.contains(.breakfast) == true)
            store.updatePlan(on: .now, kind: .lunch, scene: .outside, guideID: "breakfast")
            XCTAssertEqual(store.plan(on: .now, kind: .lunch).guideID, "breakfast", "用户可在午餐自行选择早点类型")
            let guide = TakeoutGuide.all.first { $0.id == "breakfast" }!
            XCTAssertFalse(guide.choices(guide.proteins, avoiding: [.egg, .milk, .soy]).contains("鸡蛋"))
            profile.allergens = Set(Allergen.allCases)
            store.saveProfile(profile)
            let selected = store.plan(on: .now, kind: .dinner)
            if let meal = store.meal(id: selected.mealID) { XCTAssertTrue(meal.allergens.isEmpty) }
        }
    }

    func testAssistantURLValidation() {
        XCTAssertNotNil(AssistantConnection.serviceURL("https://assistant.example.com"))
        XCTAssertNotNil(AssistantConnection.serviceURL("https://assistant.example.com/shiyi-assistant"))
        XCTAssertNotNil(AssistantConnection.serviceURL("https://assistant.example.com/shiyi-assistant/"))
        XCTAssertNotNil(AssistantConnection.serviceURL("http://192.168.1.20:8765"))
        XCTAssertNotNil(AssistantConnection.serviceURL("http://computer.local:8765"))
        XCTAssertNil(AssistantConnection.serviceURL("http://public.example.com"))
        XCTAssertNil(AssistantConnection.serviceURL("https://name:password@example.com"))
        XCTAssertNil(AssistantConnection.serviceURL("https://example.com?key=secret"))
        XCTAssertNil(AssistantConnection.serviceURL("https://example.com/chat"))
        XCTAssertNil(AssistantConnection.serviceURL("https://example.com/../chat"))
        XCTAssertNil(AssistantConnection.serviceURL("https://example.com/%2Fother"))
    }

    func testEditingRecordKeepsIdentityAndSnapshotAndCanMoveDay() async {
        await MainActor.run {
            let store = AppStore(defaults: nil)
            store.record(MealCatalog.meals[0], portion: 0.5, kind: .lunch)
            let original = store.entries[0]
            let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: .now)!
            XCTAssertTrue(store.editEntry(id: original.id, name: original.name, kind: .dinner, date: yesterday, portion: 1.5))
            XCTAssertEqual(store.entries.count, 1)
            XCTAssertEqual(store.entries[0].id, original.id)
            XCTAssertEqual(store.entries[0].nutrition.energy, 780)
            XCTAssertTrue(store.entries().isEmpty)
            XCTAssertEqual(store.entries(on: yesterday)[0].kind, .dinner)
            store.recordCustom(name: "原餐食", kind: .lunch)
            let custom = store.entries.last!
            XCTAssertTrue(store.editEntry(id: custom.id, name: "米饭和番茄炒蛋", kind: .breakfast, date: .now, portion: 1))
            XCTAssertFalse(store.entries.last!.hasNutrition)
            XCTAssertEqual(store.entries.last!.name, "米饭和番茄炒蛋")
        }
    }

    func testEditingMeasurementDateMovesOriginalInsteadOfDuplicatingIt() async {
        await MainActor.run {
            let store = AppStore(defaults: nil)
            let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: .now)!
            store.saveMeasurement(date: yesterday, weight: 65, waist: nil)
            let id = store.measurements[0].id
            XCTAssertTrue(store.saveMeasurement(date: .now, weight: 64.8, waist: nil, replacing: id))
            XCTAssertEqual(store.measurements.count, 1)
            XCTAssertEqual(store.measurements[0].id, id)
            XCTAssertTrue(Calendar.current.isDateInToday(store.measurements[0].date))
        }
    }

    func testAssistantOpensSessionWithoutAnyUserSuppliedKey() async throws {
        let identity = UUID().uuidString
        let expiry = Date.now.timeIntervalSince1970 + 86400
        AssistantProtocolStub.setHandler { request in
            XCTAssertEqual(request.url?.path, "/shiyi-assistant/session")
            XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
            let data = request.httpBody ?? Data()
            let payload = (try? JSONSerialization.jsonObject(with: data)) as? [String: String]
            XCTAssertEqual(payload, ["installation_id": identity])
            return (200, try! JSONSerialization.data(withJSONObject: ["access_token": "test-device-session", "expires_at": expiry]))
        }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [AssistantProtocolStub.self]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let opened = try await AssistantHTTP.openSession(at: URL(string: "https://assistant.example.com/shiyi-assistant")!, installationID: identity, using: session)
        XCTAssertEqual(opened.access_token, "test-device-session")
        XCTAssertEqual(opened.expires_at, expiry)
    }

    func testAssistantUnavailableResponseDoesNotAskCustomerToConfigure() async {
        AssistantProtocolStub.setHandler { _ in
            (503, Data("{\"error\":\"助手正在准备中，请稍后再试。\"}".utf8))
        }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [AssistantProtocolStub.self]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        do {
            _ = try await AssistantHTTP.openSession(at: URL(string: "https://assistant.example.com")!, installationID: UUID().uuidString, using: session)
            XCTFail("An unavailable service must not create a session")
        } catch {
            XCTAssertEqual(error.localizedDescription, "助手正在准备中，请稍后再试。")
        }
    }
    func testBundledCatalogHasCompleteRecipesAndReferencedFoods() throws {
        let database = RecipeDatabase.bundled
        XCTAssertEqual(database.recipeCount, 115)
        XCTAssertEqual(database.plans.count, database.recipeCount)
        XCTAssertEqual(FoodDatabase.bundled.foods.count, 7793)
        XCTAssertEqual(try RecipeDatabase.decode(JSONEncoder().encode(database)).recipes.count, 115)
        let foodIDs = Set(FoodDatabase.bundled.foods.map(\.id))
        XCTAssertTrue(database.ingredients.allSatisfy { foodIDs.contains($0.fdcID) && $0.per100g.valid })
        XCTAssertTrue(database.recipes.allSatisfy { $0.nutrition.energy > 0 && $0.cost > 0 && !$0.steps.isEmpty })
    }

    func testCatalogRejectsIncompleteOrCorruptedNutritionAndSources() throws {
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(RecipeDatabase.bundled)) as? [String: Any])
        var recipes = try XCTUnwrap(object["recipes"] as? [[String: Any]])
        var nutrition = try XCTUnwrap(recipes[0]["nutrition"] as? [String: Any])
        nutrition["protein"] = -10
        recipes[0]["nutrition"] = nutrition
        object["recipes"] = recipes
        XCTAssertThrowsError(try RecipeDatabase.decode(JSONSerialization.data(withJSONObject: object)))
        recipes[0]["sourceURL"] = "https://untrusted.example.com/recipe"
        object["recipes"] = recipes
        XCTAssertThrowsError(try RecipeDatabase.decode(JSONSerialization.data(withJSONObject: object)))
    }

    func testRiceSearchDistinguishesCookedWeightFromDryWeight() throws {
        let foods = FoodDatabase.bundled.search("米饭")
        XCTAssertEqual(foods.first?.id, 169757)
        let cooked = try XCTUnwrap(foods.first)
        let dry = try XCTUnwrap(FoodDatabase.bundled.foods.first { $0.id == 169756 })
        XCTAssertLessThan(cooked.nutrition.energy, dry.nutrition.energy)
        XCTAssertTrue(cooked.name.contains("熟"))
        XCTAssertTrue(dry.name.contains("生"))
        XCTAssertTrue(FoodDatabase.bundled.search("egg").prefix(10).contains { $0.id == 171287 })
    }

    func testIngredientAndAliasSearchDoesNotRequireAnExactDishName() async {
        await MainActor.run {
            let store = AppStore(defaults: nil)
            let first = store.recommendations(scene: .cooking, budget: 10000, query: " 番茄 ")
            let second = store.recommendations(scene: .cooking, budget: 10000, query: "西红柿")
            XCTAssertEqual(Set(first.map(\.id)), Set(second.map(\.id)))
            XCTAssertTrue(first.contains { $0.name == "西红柿炒鸡蛋" })
            XCTAssertTrue(RecipeSearch.matches("西红柿 鸡蛋", query: "tomato egg"))
            XCTAssertFalse(RecipeSearch.matches("土豆 牛肉", query: "tomato egg"))
        }
    }

    func testRecipeFavoritesPersistAndClearWithPersonalData() async throws {
        try await MainActor.run {
            let name = "shiyi-test-favorites-" + UUID().uuidString
            let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
            defer { defaults.removePersistentDomain(forName: name) }
            let store = AppStore(defaults: defaults)
            let recipe = try XCTUnwrap(store.recipeDatabase.recipes.first)
            let meal = try XCTUnwrap(store.meal(id: recipe.id))
            let planned = try XCTUnwrap(store.meal(id: "plan-" + recipe.id))
            store.toggleFavorite(planned)
            XCTAssertTrue(store.isFavorite(meal))
            let restored = AppStore(defaults: defaults)
            XCTAssertTrue(restored.isFavorite(meal))
            restored.reset()
            XCTAssertTrue(restored.favoriteMealIDs.isEmpty)
        }
    }

    func testFoodWeightsKeepPrecisionAndSnapshotsWhenEditedOrRepeated() async throws {
        try await MainActor.run {
            let store = AppStore(defaults: nil)
            let egg = try XCTUnwrap(FoodDatabase.bundled.foods.first { $0.id == 171287 })
            XCTAssertFalse(store.recordFood(egg, grams: 0, kind: .breakfast, date: .now))
            XCTAssertFalse(store.recordFood(egg, grams: .nan, kind: .breakfast, date: .now))
            XCTAssertTrue(store.recordFood(egg, grams: 150, kind: .breakfast, date: .now))
            let entry = try XCTUnwrap(store.entries.first)
            XCTAssertEqual(entry.nutrition, egg.nutrition.portion(grams: 150))
            XCTAssertTrue(store.editEntry(id: entry.id, name: entry.name, kind: .lunch, date: .now, portion: 200.0 / 150))
            XCTAssertEqual(store.entries[0].nutrition, egg.nutrition.portion(grams: 200))
            XCTAssertFalse(store.editEntry(id: entry.id, name: entry.name, kind: .lunch, date: .now, portion: 20))
            XCTAssertTrue(store.recordAgain(store.entries[0], kind: .dinner))
            XCTAssertEqual(store.entries[1].referenceGrams, 150)
            XCTAssertEqual(store.entries[1].nutrition, store.entries[0].nutrition)
            let decoded = try JSONDecoder().decode(SavedState.self, from: Data(store.exportJSON.utf8))
            XCTAssertEqual(decoded.entries[0].foodNutrients, egg.nutrition)
        }
    }

    func testDailySuggestionsUseVariedCompleteCompositions() async throws {
        try await MainActor.run {
            let store = AppStore(defaults: nil)
            var profile = Profile()
            profile.eatingHabit = "主要自己做饭"
            store.saveProfile(profile)
            var ids = Set<String>()
            for offset in 0..<7 {
                let day = Calendar.current.date(byAdding: .day, value: offset, to: .now)!
                let plan = store.plan(on: day, kind: .dinner)
                let meal = try XCTUnwrap(store.meal(id: plan.mealID))
                XCTAssertNotEqual(meal.recipe?.isCompleteMeal, false)
                ids.insert(meal.id)
            }
            XCTAssertEqual(ids.count, 7)
        }
    }

    func testOutsideMenuIncludesCommonDishesAndDifferentAdvice() {
        XCTAssertGreaterThanOrEqual(TakeoutMenu.all.count, 60)
        XCTAssertEqual(Set(TakeoutMenu.all.map(\.id)).count, TakeoutMenu.all.count)
        XCTAssertEqual(Set(TakeoutMenu.all.map(\.name)).count, TakeoutMenu.all.count)
        for name in ["黄焖鸡米饭", "牛肉面", "螺蛳粉", "鸡腿汉堡", "猪肉白菜饺子", "麻辣烫"] {
            XCTAssertTrue(TakeoutMenu.matches(name).contains { $0.name == name })
        }
        XCTAssertNotEqual(TakeoutMenu.advice(for: "黄焖鸡米饭"), TakeoutMenu.advice(for: "牛肉面"))
        XCTAssertEqual(TakeoutMenu.dish(named: "我想吃黄焖鸡")?.name, "黄焖鸡米饭")
        XCTAssertEqual(TakeoutMenu.dish(named: "宫爆鸡丁")?.name, "宫保鸡丁盖饭")
        XCTAssertTrue(TakeoutMenu.all.allSatisfy { !$0.advice.isEmpty && $0.name.count <= 120 })
    }

    func testOutsidePlansBypassCookingWorkAndVaryWithoutABudgetRestriction() async {
        await MainActor.run {
            let store = AppStore(defaults: nil)
            var profile = Profile(); profile.eatingHabit = "外卖 / 食堂"; profile.budget = 0
            store.saveProfile(profile)
            let evaluations = store.recommendationEvaluationCount
            var names = Set<String>()
            for day in 0..<7 {
                let date = Calendar.current.date(byAdding: .day, value: day, to: .now)!
                if let name = store.plan(on: date, kind: .lunch).outsideMealName { names.insert(name) }
            }
            XCTAssertGreaterThanOrEqual(names.count, 4)
            let before = store.plan(on: .now, kind: .lunch).outsideMealName
            store.swapPlan(on: .now, kind: .lunch)
            XCTAssertNotEqual(store.plan(on: .now, kind: .lunch).outsideMealName, before)
            XCTAssertEqual(store.recommendationEvaluationCount, evaluations, "外食操作不得筛选排序做饭菜谱")
            XCTAssertTrue(store.entries.isEmpty, "换外卖建议不应创建实际饮食记录")
        }
    }

    func testCustomOutsidePlanPersistsAndOldPlansRemainReadable() async throws {
        try await MainActor.run {
            let suite = "ShiyiTests.outside.\(UUID().uuidString)"
            let defaults = UserDefaults(suiteName: suite)!
            defer { defaults.removePersistentDomain(forName: suite) }
            let store = AppStore(defaults: defaults)
            store.saveProfile(Profile())
            store.updatePlan(on: .now, kind: .dinner, scene: .outside, guideID: "noodles", outsideMealName: "  自己想吃的牛肉面  ")
            let restored = AppStore(defaults: defaults)
            XCTAssertEqual(restored.plan(on: .now, kind: .dinner).outsideMealName, "自己想吃的牛肉面")
            XCTAssertTrue(restored.entries.isEmpty)
            var payload = try JSONSerialization.jsonObject(with: Data(store.exportJSON.utf8)) as! [String: Any]
            var plans = payload["plans"] as! [[String: Any]]
            plans[0].removeValue(forKey: "outsideMealName"); payload["plans"] = plans
            defaults.set(try JSONSerialization.data(withJSONObject: payload), forKey: AppStore.storageKey)
            let legacy = AppStore(defaults: defaults)
            XCTAssertNil(legacy.plan(on: .now, kind: .dinner).outsideMealName)
            XCTAssertEqual(legacy.plan(on: .now, kind: .dinner).guideID, "noodles")
        }
    }

    func testOutsideRefreshVariesCategoriesAndNeverRepeatsWithinABatch() {
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        for offset in 0..<7 {
            let day = Calendar.current.date(byAdding: .day, value: offset, to: date)!
            let first = TakeoutMenu.suggestions(on: day, kind: .lunch)
            let next = TakeoutMenu.suggestions(on: day, kind: .lunch, batch: 1)
            XCTAssertEqual(first.count, 3)
            XCTAssertEqual(Set(first.map(\.categoryID)).count, 3)
            XCTAssertTrue(Set(first.map(\.id)).isDisjoint(with: Set(next.map(\.id))))
            let breakfast = TakeoutMenu.suggestions(on: day, kind: .breakfast, batch: offset)
            XCTAssertEqual(Set(breakfast.map(\.id)).count, 3)
            XCTAssertTrue(breakfast.allSatisfy { ["breakfast", "convenience"].contains($0.categoryID) })
        }
        XCTAssertTrue(TakeoutMenu.suggestions(on: date, kind: .lunch, count: 0).isEmpty)
        XCTAssertTrue(TakeoutMenu.suggestions(on: date, kind: .lunch, count: -1).isEmpty)
    }

    func testAssistantReplyFormattingKeepsWordsNumbersAndParagraphs() {
        let raw = "## 这餐\n**鸡肉**配米饭\n* 青菜\n2 * 3 = 6，＊按食量＊选择。"
        XCTAssertEqual(AssistantText.plain(raw), "这餐\n鸡肉配米饭\n· 青菜\n2 × 3 = 6，按食量选择。")
        XCTAssertEqual(AssistantText.plain("蛋白质 25 克\n\n可以配青菜。"), "蛋白质 25 克\n\n可以配青菜。")
    }

    func testAssistantLegacyHistoryMigratesWithoutAutoOpeningOrLosingMessages() async throws {
        try await MainActor.run {
            let suite = "ShiyiTests.assistantMigration.\(UUID().uuidString)"
            let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
            defer { defaults.removePersistentDomain(forName: suite) }
            let messages = (0..<42).map { AssistantMessage(role: $0.isMultiple(of: 2) ? "user" : "assistant", content: "旧消息\($0)") }
            defaults.set(try JSONEncoder().encode(messages), forKey: AssistantStore.legacyHistoryKey)
            let assistant = AssistantStore(defaults: defaults, serviceURL: nil)
            XCTAssertTrue(assistant.messages.isEmpty)
            XCTAssertEqual(assistant.history.count, 1)
            XCTAssertTrue(assistant.history[0].imported)
            XCTAssertEqual(assistant.history[0].messages, messages)
            XCTAssertNil(defaults.data(forKey: AssistantStore.legacyHistoryKey))
            let restored = AssistantStore(defaults: defaults, serviceURL: nil)
            XCTAssertTrue(restored.messages.isEmpty)
            restored.openConversation(assistant.history[0].id)
            XCTAssertEqual(restored.messages, messages)
            restored.startNewConversation()
            XCTAssertTrue(restored.messages.isEmpty)
            XCTAssertEqual(restored.history[0].messages, messages)
        }
    }

    func testAssistantHistoryIsIsolatedAndDeletingOneKeepsTheOther() async throws {
        try await MainActor.run {
            let suite = "ShiyiTests.assistantIsolation.\(UUID().uuidString)"
            let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
            defer { defaults.removePersistentDomain(forName: suite) }
            let first = AssistantConversation(updatedAt: .now.addingTimeInterval(-60), messages: [AssistantMessage(role: "user", content: "只在早餐对话里")])
            let second = AssistantConversation(messages: [AssistantMessage(role: "user", content: "只在晚餐对话里")])
            defaults.set(try JSONEncoder().encode(SavedAssistantConversations(conversations: [first, second])), forKey: AssistantStore.historyKey)
            let assistant = AssistantStore(defaults: defaults, serviceURL: nil)
            XCTAssertEqual(assistant.history.first?.id, second.id)
            assistant.openConversation(first.id)
            XCTAssertEqual(AssistantText.requestMessages(assistant.messages).map(\.content), ["只在早餐对话里"])
            assistant.startNewConversation()
            assistant.send("服务不可用时保留草稿")
            XCTAssertEqual(assistant.history.count, 2, "未发送成功不创建空对话")
            assistant.openConversation(second.id)
            assistant.deleteConversation(first.id)
            XCTAssertEqual(assistant.currentConversationID, second.id)
            XCTAssertEqual(assistant.messages, second.messages)
            XCTAssertEqual(AssistantStore(defaults: defaults, serviceURL: nil).history.map(\.id), [second.id])
            assistant.clearHistory()
            XCTAssertTrue(assistant.history.isEmpty)
            XCTAssertNil(defaults.data(forKey: AssistantStore.historyKey))
        }
    }

    func testAssistantRequestWindowKeepsTurnOrderWithoutTrimmingLocalHistory() {
        var messages = (0..<50).map { AssistantMessage(role: $0.isMultiple(of: 2) ? "user" : "assistant", content: "消息\($0)") }
        messages.append(AssistantMessage(role: "user", content: "被停止的问题"))
        messages.append(AssistantMessage(role: "user", content: "这次的新问题"))
        let request = AssistantText.requestMessages(messages)
        XCTAssertLessThanOrEqual(request.count, 20)
        XCTAssertEqual(request.first?.role, "user")
        XCTAssertEqual(request.last?.content, "这次的新问题")
        XCTAssertFalse(request.contains { $0.content == "被停止的问题" })
        for index in request.indices { XCTAssertEqual(request[index].role, index.isMultiple(of: 2) ? "user" : "assistant") }
        XCTAssertEqual(messages.count, 52)
        XCTAssertTrue(messages.contains { $0.content == "被停止的问题" })
    }

    func testUnreadableAssistantHistoryIsPreservedUntilExplicitClear() async throws {
        try await MainActor.run {
            let suite = "ShiyiTests.assistantReadOnly.\(UUID().uuidString)"
            let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
            defer { defaults.removePersistentDomain(forName: suite) }
            let data = try JSONEncoder().encode(SavedAssistantConversations(version: 99, conversations: []))
            defaults.set(data, forKey: AssistantStore.historyKey)
            let assistant = AssistantStore(defaults: defaults, serviceURL: nil)
            assistant.startNewConversation(); assistant.send("新问题")
            XCTAssertEqual(defaults.data(forKey: AssistantStore.historyKey), data)
            XCTAssertNotNil(assistant.error)
            assistant.clearHistory()
            XCTAssertNil(assistant.error)
            XCTAssertNil(defaults.data(forKey: AssistantStore.historyKey))
        }
    }

    func testCommonOutsideSearchAndIngredientHintsDoNotRestrictManualChoice() throws {
        XCTAssertEqual(TakeoutMenu.all.count, 84)
        for name in ["猪脚饭", "辣椒炒肉饭", "兰州牛肉拉面", "桂林米粉", "沙县蒸饺", "食堂两荤一素", "豆浆油条"] {
            XCTAssertTrue(TakeoutMenu.matches("我想吃" + name).contains { $0.name == name })
        }
        XCTAssertTrue(TakeoutMenu.matches("BURGER").contains { $0.name == "鸡腿汉堡" })
        XCTAssertTrue(TakeoutMenu.matches("自选搭配测试名").isEmpty)
        XCTAssertFalse(TakeoutMenu.advice(for: "自选搭配测试名").isEmpty)
        let noodles = try XCTUnwrap(TakeoutMenu.dish(named: "螺蛳粉"))
        XCTAssertTrue(noodles.knownAllergens.isSuperset(of: [.nuts, .shellfish, .soy]))
        XCTAssertFalse(try XCTUnwrap(TakeoutMenu.dish(named: "鱼香肉丝盖饭")).knownAllergens.contains(.fish))
        XCTAssertTrue(try XCTUnwrap(TakeoutMenu.dish(named: "豆浆油条")).knownAllergens.contains(.wheat))
        XCTAssertEqual(TakeoutMenu.dish(named: "沙县蒸饺")?.name, "沙县蒸饺")
        XCTAssertEqual(TakeoutMenu.dish(named: "beef noodles")?.name, "牛肉面")
        XCTAssertEqual(TakeoutMenu.dish(named: "BEEF BURGER")?.name, "牛肉汉堡")
        XCTAssertTrue(try XCTUnwrap(TakeoutMenu.dish(named: "我想吃芝士牛肉汉堡")).knownAllergens.contains(.milk))
        let avoided: Set<Allergen> = [.nuts, .shellfish]
        XCTAssertFalse(TakeoutMenu.suggestions(on: .now, kind: .lunch, avoiding: avoided, count: 100).contains { $0.id == noodles.id })
        XCTAssertTrue(TakeoutMenu.matches("螺蛳粉").contains { $0.id == noodles.id }, "手动浏览保留选择，配料需向商家核实")
    }

    func testRecentOutsidePlansStayDistinctPersistAndDoNotCreateFoodRecords() async throws {
        try await MainActor.run {
            let suite = "ShiyiTests.recentOutside.\(UUID().uuidString)"
            let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
            defer { defaults.removePersistentDomain(forName: suite) }
            let store = AppStore(defaults: defaults)
            let date = Date(timeIntervalSince1970: 1_800_000_000)
            for offset in 0..<8 {
                let day = Calendar.current.date(byAdding: .day, value: offset, to: date)!
                XCTAssertTrue(store.updatePlan(on: day, kind: .dinner, scene: .outside, outsideMealName: "我的搭配\(offset)"))
            }
            XCTAssertEqual(store.recentOutsideNames, ["我的搭配7", "我的搭配6", "我的搭配5", "我的搭配4", "我的搭配3", "我的搭配2"])
            XCTAssertTrue(store.updatePlan(on: date, kind: .lunch, scene: .outside, outsideMealName: "我的搭配7"))
            XCTAssertEqual(store.recentOutsideNames.filter { $0 == "我的搭配7" }.count, 1)
            XCTAssertTrue(store.updatePlan(on: date, kind: .breakfast, scene: .cooking))
            XCTAssertEqual(AppStore(defaults: defaults).recentOutsideNames, store.recentOutsideNames)
            XCTAssertTrue(store.entries.isEmpty)
            XCTAssertEqual(store.totals(), .zero)
        }
    }

    func testPlanSaveReportsInvalidOrReadOnlyStateWithoutLosingSavedData() async throws {
        try await MainActor.run {
            let suite = "ShiyiTests.planResult.\(UUID().uuidString)"
            let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
            defer { defaults.removePersistentDomain(forName: suite) }
            let store = AppStore(defaults: defaults)
            XCTAssertTrue(store.updatePlan(on: .now, kind: .lunch, scene: .outside, outsideMealName: "原来的午餐"))
            let original = defaults.data(forKey: AppStore.storageKey)
            XCTAssertFalse(store.updatePlan(on: Date(timeIntervalSince1970: .nan), kind: .lunch, outsideMealName: "新午餐"))
            XCTAssertFalse(store.updatePlan(on: .now, kind: .snack, outsideMealName: "加餐"))
            XCTAssertFalse(store.updatePlan(on: .now, kind: .lunch, outsideMealName: String(repeating: "菜", count: 121)))
            XCTAssertEqual(defaults.data(forKey: AppStore.storageKey), original)
            var object = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(store.exportJSON.utf8)) as? [String: Any])
            object["version"] = 99
            let futureData = try JSONSerialization.data(withJSONObject: object)
            defaults.set(futureData, forKey: AppStore.storageKey)
            let readOnly = AppStore(defaults: defaults)
            XCTAssertFalse(readOnly.updatePlan(on: .now, kind: .lunch, scene: .outside, outsideMealName: "新午餐"))
            XCTAssertEqual(defaults.data(forKey: AppStore.storageKey), futureData)
        }
    }

    func testChoosingOutsideFromCookingDoesNotBuildCookingSuggestions() async {
        await MainActor.run {
            let store = AppStore(defaults: nil)
            var profile = Profile(); profile.eatingHabit = "主要自己做饭"; store.saveProfile(profile)
            let before = store.recommendationEvaluationCount
            store.updatePlan(on: .now, kind: .dinner, scene: .outside, outsideMealName: "我的外卖")
            XCTAssertEqual(store.plan(on: .now, kind: .dinner).outsideMealName, "我的外卖")
            store.updatePlan(on: .now, kind: .dinner, outsideMealName: String(repeating: "菜", count: 121))
            XCTAssertEqual(store.plan(on: .now, kind: .dinner).outsideMealName, "我的外卖")
            XCTAssertEqual(store.recommendationEvaluationCount, before)
            let avoided: Set<Allergen> = [.egg, .milk, .soy]
            XCTAssertTrue(TakeoutMenu.suggestions(on: .now, kind: .breakfast, avoiding: avoided).allSatisfy { $0.knownAllergens.isDisjoint(with: avoided) })
            store.updatePlan(on: .now, kind: .dinner, scene: .cooking)
            XCTAssertNil(store.plan(on: .now, kind: .dinner).outsideMealName)
        }
    }
}

private final class AssistantProtocolStub: URLProtocol {
    private static let lock = NSLock()
    private static var handler: ((URLRequest) -> (Int, Data))?
    static func setHandler(_ value: @escaping (URLRequest) -> (Int, Data)) {
        lock.lock(); handler = value; lock.unlock()
    }
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.lock.lock(); let handler = Self.handler; Self.lock.unlock()
        guard let handler else { client?.urlProtocol(self, didFailWithError: URLError(.unknown)); return }
        var outgoing = request
        if outgoing.httpBody == nil, let stream = outgoing.httpBodyStream {
            stream.open()
            defer { stream.close() }
            var data = Data()
            var buffer = [UInt8](repeating: 0, count: 1024)
            while stream.hasBytesAvailable {
                let count = stream.read(&buffer, maxLength: buffer.count)
                if count <= 0 { break }
                data.append(contentsOf: buffer.prefix(count))
            }
            outgoing.httpBody = data
        }
        let (status, data) = handler(outgoing)
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
