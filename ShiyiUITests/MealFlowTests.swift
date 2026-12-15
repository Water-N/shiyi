import XCTest

final class MealFlowTests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    @MainActor
    func testDailyMealActionsHaveSeparateLargeTouchTargetsAndKeepMealKind() {
        let app = launch("today")
        let swap = app.buttons["daily-swap-早餐"]
        let choose = app.buttons["daily-choose-早餐"]
        XCTAssertTrue(swap.waitForExistence(timeout: 10))
        XCTAssertGreaterThanOrEqual(swap.frame.height, 48)
        XCTAssertGreaterThanOrEqual(choose.frame.height, 48)
        XCTAssertGreaterThanOrEqual(swap.frame.width, 100)
        XCTAssertGreaterThanOrEqual(choose.frame.width, 100)
        XCTAssertFalse(swap.frame.intersects(choose.frame))
        XCTAssertGreaterThanOrEqual(choose.frame.minX - swap.frame.maxX, 10)
        let original = app.buttons["daily-open-早餐"].label
        tap(swap, in: app)
        XCTAssertNotEqual(app.buttons["daily-open-早餐"].label, original)
        tap(choose, in: app)
        let breakfastPage = app.navigationBars.matching(NSPredicate(format: "identifier CONTAINS %@", "选早餐")).firstMatch
        XCTAssertTrue(breakfastPage.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["food-library"].exists)
    }

    @MainActor
    func testProgressFootprintSelectsPastDayAndCanRecordIt() {
        let app = launch("progress-empty")
        let day = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "footprint-day-")).firstMatch
        tap(day, in: app)
        tap(app.buttons["footprint-record"], in: app)
        let input = app.descendants(matching: .any).matching(identifier: "free-food-description").firstMatch
        tap(input, in: app); input.typeText("Footprint meal")
        tap(app.buttons["record-save"], in: app)
        let saved = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "共 1 条记录")).firstMatch
        XCTAssertTrue(saved.waitForExistence(timeout: 10))
        XCTAssertTrue(day.label.contains("共1条"))
    }

    @MainActor
    func testProfileShowsMembershipAndCanOpenGrowthLevels() {
        let app = launch("profile")
        XCTAssertTrue(app.staticTexts["profile-joined-days"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["profile-joined-days"].label.contains("41"))
        tap(app.buttons["profile-growth"], in: app)
        XCTAssertTrue(app.navigationBars["我的成长"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["membership-days"].exists)
        let last = app.staticTexts["Lv.7 · 百日同行者"]
        for _ in 0..<5 { if last.isHittable { break }; app.swipeUp() }
        XCTAssertTrue(last.exists)
    }

    @MainActor
    func testWeatherConsentAndDeniedStateLeaveMealsUsable() {
        let app = launch("today")
        XCTAssertEqual(app.alerts.count, 0)
        tap(app.buttons["weather-open"], in: app)
        XCTAssertTrue(app.staticTexts["看看附近的天气"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["weather-enable"].exists)
        XCTAssertEqual(app.alerts.count, 0)
        tap(app.buttons["完成"], in: app)
        XCTAssertTrue(app.buttons["daily-choose-早餐"].exists)
        app.terminate()
        let denied = launch("weather-denied")
        XCTAssertTrue(denied.staticTexts["位置权限由你决定"].waitForExistence(timeout: 10))
        XCTAssertTrue(denied.buttons["weather-settings"].exists)
        tap(denied.buttons["完成"], in: denied)
        denied.tabBars.buttons["选餐"].tap()
        XCTAssertTrue(denied.segmentedControls["eating-scene-picker"].waitForExistence(timeout: 8))
    }

    @MainActor
    func testWeatherSampleHasAttributionAndCanBeTurnedOff() {
        let app = launch("weather")
        XCTAssertTrue(app.staticTexts["界面示例天气"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["22°"].exists)
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "CC BY 4.0")).firstMatch.exists)
        tap(app.buttons["weather-disable"], in: app)
        tap(app.buttons["weather-open"], in: app)
        XCTAssertTrue(app.staticTexts["看看附近的天气"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["22°"].exists)
    }

    @MainActor
    private func launch(_ screen: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--ci-screen", screen, "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()
        return app
    }

    @MainActor
    private func tap(_ element: XCUIElement, in app: XCUIApplication) {
        func visibleBottom() -> CGFloat {
            var bottom = app.windows.firstMatch.frame.maxY - 16
            let tabs = app.tabBars.firstMatch
            if tabs.exists && tabs.isHittable { bottom = min(bottom, tabs.frame.minY - 8) }
            let keyboard = app.keyboards.firstMatch
            if keyboard.exists { bottom = min(bottom, keyboard.frame.minY) }
            return bottom
        }
        for _ in 0..<7 {
            if element.exists && element.isHittable && element.frame.maxY <= visibleBottom() { break }
            app.swipeUp()
        }
        XCTAssertTrue(element.waitForExistence(timeout: 5))
        XCTAssertTrue(element.isHittable)
        XCTAssertTrue(element.isEnabled)
        XCTAssertLessThanOrEqual(element.frame.maxY, visibleBottom(), "Bring the whole target above the bottom bar or keyboard before tapping")
        element.tap()
    }

    @MainActor
    func testCeramicStartupShowsVersionCanSkipAndDoesNotReplayOnTabSwitch() {
        let app = launch("startup")
        let startup = app.descendants(matching: .any).matching(identifier: "startup-screen").firstMatch
        XCTAssertTrue(startup.waitForExistence(timeout: 15))
        let version = app.staticTexts["startup-version"]
        XCTAssertTrue(version.waitForExistence(timeout: 5))
        XCTAssertNotNil(version.label.range(of: "^v[0-9]+\\.[0-9]+\\.[0-9]+$", options: .regularExpression))
        XCTAssertFalse(app.tabBars.buttons["今天"].exists)
        startup.tap()
        XCTAssertTrue(app.tabBars.buttons["今天"].waitForExistence(timeout: 8))
        app.tabBars.buttons["问食宜"].tap()
        app.tabBars.buttons["今天"].tap()
        XCTAssertFalse(startup.exists)
    }

    @MainActor
    func testNormalStartupAutomaticallyEntersTheApp() {
        let app = launch("startup-flow")
        XCTAssertTrue(app.tabBars.buttons["今天"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["startup-version"].exists)
        app.tabBars.buttons["选餐"].tap()
        XCTAssertTrue(app.segmentedControls["eating-scene-picker"].waitForExistence(timeout: 8))
    }

    @MainActor
    func testDinnerSuggestionCanSwitchToFreeEntryWithoutLosingMealKind() {
        let app = launch("today")
        tap(app.buttons["daily-record-晚餐"], in: app)
        let kinds = app.segmentedControls["record-kind"]
        XCTAssertTrue(kinds.waitForExistence(timeout: 10))
        XCTAssertTrue(kinds.buttons["晚餐"].isSelected)
        tap(app.buttons["record-mode-custom"], in: app)
        XCTAssertTrue(kinds.buttons["晚餐"].isSelected)
        let input = app.descendants(matching: .any).matching(identifier: "free-food-description").firstMatch
        tap(input, in: app)
        input.typeText("Dinner UI check")
        tap(app.buttons["record-save"], in: app)
        let saved = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "晚餐 · Dinner UI check")).firstMatch
        for _ in 0..<3 {
            if saved.exists { break }
            app.swipeUp()
        }
        XCTAssertTrue(saved.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["文字记录 · 未计入营养合计"].exists)
    }

    @MainActor
    func testOutsideBreakfastChoiceCarriesIntoFreeRecord() {
        let app = launch("outside")
        let kinds = app.segmentedControls["meal-kind-filter"]
        XCTAssertTrue(kinds.waitForExistence(timeout: 10))
        kinds.buttons["早餐"].tap()
        tap(app.buttons["outside-record"], in: app)
        let recordingKinds = app.segmentedControls["record-kind"]
        XCTAssertTrue(recordingKinds.waitForExistence(timeout: 10))
        XCTAssertTrue(recordingKinds.buttons["早餐"].isSelected)
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "free-food-description").firstMatch.exists)
    }

    @MainActor
    func testNoMatchingRecipeStillAllowsFreeRecord() {
        let app = launch("empty-plan")
        let record = app.buttons["daily-record-午餐"]
        XCTAssertTrue(record.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["daily-open-午餐"].exists)
        tap(record, in: app)
        let kinds = app.segmentedControls["record-kind"]
        XCTAssertTrue(kinds.waitForExistence(timeout: 10))
        XCTAssertTrue(kinds.buttons["午餐"].isSelected)
        XCTAssertFalse(app.buttons["record-save"].isEnabled)
    }

    @MainActor
    func testRecipeAliasSearchOpensCompleteDetailsAndCanBeFavorited() {
        let app = launch("meals")
        let search = app.searchFields.firstMatch
        if !search.isHittable { app.swipeDown() }
        tap(search, in: app)
        search.typeText("tomato\n")
        let recipe = app.descendants(matching: .any).matching(identifier: "recipe-row-recipe-e154b5b48437da52").firstMatch
        tap(recipe, in: app)
        XCTAssertTrue(app.staticTexts["一人份，需要这些"].waitForExistence(timeout: 10))
        tap(app.buttons["recipe-favorite"], in: app)
        XCTAssertEqual(app.buttons["recipe-favorite"].label, "取消收藏")
    }

    @MainActor
    func testFoodLibraryRecordsARealWeightedIngredient() {
        let app = launch("meals")
        tap(app.buttons["food-library"], in: app)
        let search = app.searchFields.firstMatch
        if !search.isHittable { app.swipeDown() }
        tap(search, in: app)
        search.typeText("egg\n")
        XCTAssertEqual(search.value as? String, "egg")
        tap(app.descendants(matching: .any).matching(identifier: "food-row-171287").firstMatch, in: app)
        XCTAssertTrue(app.textFields["food-grams"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.textFields["food-grams"].value as? String, "100")
        tap(app.buttons["food-save"], in: app)
        let saved = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "已记录鸡蛋")).firstMatch
        XCTAssertTrue(saved.waitForExistence(timeout: 10))
    }

    @MainActor
    func testAssistantHasNoCustomerConfigurationAndPreservesDraftWhenUnavailable() {
        let app = launch("assistant")
        let input = app.descendants(matching: .any).matching(identifier: "assistant-question").firstMatch
        tap(input, in: app)
        input.typeText("What can I eat today?")
        tap(app.buttons["assistant-send"], in: app)
        XCTAssertTrue(app.staticTexts["助手正在准备中，请稍后再试。"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["连接助手"].exists)
        XCTAssertFalse(app.textFields["服务地址，例如 https://…"].exists)
        XCTAssertTrue(input.waitForExistence(timeout: 10))
        XCTAssertEqual(input.value as? String, "What can I eat today?")
    }

    @MainActor
    func testOutsideCustomNameCanBePlannedAndRecordedForDinner() {
        let app = launch("outside")
        let kinds = app.segmentedControls["meal-kind-filter"]
        XCTAssertTrue(kinds.waitForExistence(timeout: 15))
        kinds.buttons["晚餐"].tap()
        let input = app.descendants(matching: .any).matching(identifier: "outside-food-input").firstMatch
        tap(input, in: app)
        input.typeText("My takeout choice")
        let hideKeyboard = app.buttons["收起键盘"]
        XCTAssertTrue(hideKeyboard.waitForExistence(timeout: 10)); hideKeyboard.tap()
        tap(app.buttons["outside-plan"], in: app)
        XCTAssertTrue(app.buttons["outside-plan"].label.contains("已加入"))
        tap(app.buttons["outside-record"], in: app)
        let description = app.descendants(matching: .any).matching(identifier: "free-food-description").firstMatch
        XCTAssertTrue(description.waitForExistence(timeout: 15))
        XCTAssertEqual(description.value as? String, "My takeout choice")
        XCTAssertTrue(app.segmentedControls["record-kind"].buttons["晚餐"].isSelected)
        tap(app.buttons["record-save"], in: app)
        app.tabBars.buttons["今天"].tap()
        let saved = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "晚餐 · My takeout choice")).firstMatch
        for _ in 0..<5 { if saved.exists { break }; app.swipeUp() }
        XCTAssertTrue(saved.waitForExistence(timeout: 15))
    }

    @MainActor
    func testAssistantHistoryOpensAtLatestReplyAndNewChatKeepsHistory() {
        let app = launch("assistant-history")
        let row = app.buttons.matching(identifier: "assistant-history-row").firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 15)); row.tap()
        let latest = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "先这样搭")).firstMatch
        XCTAssertTrue(latest.waitForExistence(timeout: 10))
        XCTAssertTrue(latest.isHittable, "历史对话应定位到最近的回复")
        XCTAssertFalse(latest.label.contains("*"))
        tap(app.buttons["assistant-new"], in: app)
        XCTAssertTrue(app.staticTexts["今天吃饭，有什么想聊的？"].waitForExistence(timeout: 10))
        tap(app.buttons["assistant-history"], in: app)
        XCTAssertEqual(app.buttons.matching(identifier: "assistant-history-row").count, 2)
    }

    @MainActor
    func testAssistantTabReentryStartsFreshAndCanResumeHistory() {
        let app = launch("assistant-conversation")
        let latest = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "先这样搭")).firstMatch
        XCTAssertTrue(latest.waitForExistence(timeout: 15))
        app.tabBars.buttons["今天"].tap()
        app.tabBars.buttons["问食宜"].tap()
        XCTAssertTrue(app.staticTexts["今天吃饭，有什么想聊的？"].waitForExistence(timeout: 10))
        XCTAssertFalse(latest.exists)
        tap(app.buttons["assistant-history"], in: app)
        tap(app.buttons.matching(identifier: "assistant-history-row").firstMatch, in: app)
        XCTAssertTrue(latest.waitForExistence(timeout: 10))
        XCTAssertTrue(latest.isHittable)
    }

    @MainActor
    func testOutsideCategoriesAreReachableAndRefreshChangesSuggestion() {
        let app = launch("outside")
        let categories = app.buttons["outside-all-categories"]
        XCTAssertTrue(categories.waitForExistence(timeout: 15))
        XCTAssertTrue(categories.isHittable, "分类入口应在首屏可操作")
        let dishes = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "takeout-dish-"))
        XCTAssertTrue(dishes.firstMatch.waitForExistence(timeout: 10))
        let first = dishes.firstMatch.identifier
        tap(app.buttons["outside-refresh"], in: app)
        XCTAssertNotEqual(dishes.firstMatch.identifier, first)
        tap(categories, in: app)
        let breakfast = app.buttons["outside-pick-category-breakfast"]
        tap(breakfast, in: app)
        let dish = app.buttons["takeout-dish-breakfast:包子配鸡蛋豆浆"]
        XCTAssertTrue(dish.waitForExistence(timeout: 10))
    }

    @MainActor
    func testTypedOutsideSearchCrossesPreviousCategoryAndCanBeCleared() {
        let app = launch("outside")
        tap(app.buttons["outside-all-categories"], in: app)
        tap(app.buttons["outside-pick-category-breakfast"], in: app)
        let input = app.descendants(matching: .any).matching(identifier: "outside-food-input").firstMatch
        tap(input, in: app); input.typeText("burger")
        let hide = app.buttons["收起键盘"]
        XCTAssertTrue(hide.waitForExistence(timeout: 10)); hide.tap()
        let burger = app.buttons["takeout-dish-fastfood:鸡腿汉堡"]
        tap(burger, in: app)
        XCTAssertTrue(app.navigationBars["这餐怎么搭"].waitForExistence(timeout: 10))
        app.buttons["关闭"].tap()
        tap(app.buttons["outside-clear-input"], in: app)
        XCTAssertTrue(app.buttons["outside-refresh"].waitForExistence(timeout: 10))
        XCTAssertEqual(input.value as? String, "")
    }

    @MainActor
    func testFutureOutsidePrimaryActionSavesAPlanInsteadOfAnActualRecord() {
        let app = launch("outside-future")
        let action = app.buttons["outside-choice-primary"]
        XCTAssertTrue(action.waitForExistence(timeout: 15))
        XCTAssertTrue(action.isEnabled)
        XCTAssertTrue(action.label.contains("安排"))
        XCTAssertTrue(action.label.contains("晚餐"))
        action.tap()
        XCTAssertTrue(action.label.contains("已安排"))
        XCTAssertFalse(app.buttons["outside-choice-plan"].exists)
        XCTAssertFalse(app.buttons["吃过了，记下晚餐"].exists)
    }

    @MainActor
    func testSceneSwitchesKeepOutsideInputOutOfCookingContent() {
        let app = launch("meals")
        let scene = app.segmentedControls["eating-scene-picker"]
        XCTAssertTrue(scene.waitForExistence(timeout: 15))
        for turn in 0..<2 {
            scene.buttons["外卖 / 食堂"].tap()
            let input = app.descendants(matching: .any).matching(identifier: "outside-food-input").firstMatch
            XCTAssertTrue(input.waitForExistence(timeout: 15))
            XCTAssertFalse(app.buttons["food-library"].exists)
            if turn == 0 {
                tap(input, in: app); input.typeText("My flexible lunch")
                let hide = app.buttons["收起键盘"]
                XCTAssertTrue(hide.waitForExistence(timeout: 10)); hide.tap()
            } else { XCTAssertEqual(input.value as? String, "My flexible lunch") }
            scene.buttons["自己做饭"].tap()
            XCTAssertTrue(app.buttons["food-library"].waitForExistence(timeout: 15))
        }
    }
}
