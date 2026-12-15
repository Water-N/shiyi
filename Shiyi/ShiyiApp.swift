import SwiftUI

@main
@MainActor
struct ShiyiApp: App {
    @StateObject private var store: AppStore
    @StateObject private var weather = WeatherStore()

    init() {
        #if DEBUG
        if let screen = PreviewLaunch.screen {
            let preview = AppStore.preview(populated: screen != "welcome", withEntry: screen != "progress-empty", joinedDays: 41)
            if ["progress", "progress-body", "achievements", "growth"].contains(screen) {
                for offset in -27...0 where abs(offset) % 5 != 1 {
                    if let date = Calendar.current.date(byAdding: .day, value: offset, to: .now) {
                        if abs(offset) % 7 == 0 { preview.saveMeasurement(date: date, weight: 65 + Double(abs(offset)) * 0.025, waist: 76 + Double(abs(offset)) * 0.02) }
                        preview.recordCustom(name: "米饭、鸡肉和青菜", kind: .lunch, date: date)
                        if abs(offset) % 3 != 1 { preview.recordCustom(name: "鸡蛋、燕麦和水果", kind: .breakfast, date: date) }
                        if abs(offset) % 4 != 1 { preview.recordCustom(name: "鱼肉、米饭和时蔬", kind: .dinner, date: date) }
                        preview.checkIn(on: date)
                    }
                }
            }
            if screen == "outside" { preview.updatePlan(on: .now, kind: .lunch, scene: .outside, guideID: "rice") }
            if screen == "empty-plan" {
                var profile = Profile()
                profile.budget = 0; profile.eatingHabit = "主要自己做饭"
                profile.allergens = Set(Allergen.allCases)
                preview.saveProfile(profile)
            }
            _store = StateObject(wrappedValue: preview)
        } else {
            _store = StateObject(wrappedValue: AppStore())
        }
        #else
        _store = StateObject(wrappedValue: AppStore())
        #endif
    }
    var body: some Scene {
        WindowGroup {
            StartupContainerView()
                .environmentObject(store)
                .environmentObject(weather)
                .tint(ShiyiStyle.green)
                .task { await store.refreshCatalog() }
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var store: AppStore
    var body: some View {
        Group {
            if store.profile == nil { WelcomeView() }
            else { MainTabs() }
        }
        #if DEBUG
        .sheet(isPresented: .constant(PreviewLaunch.screen == "lifestyle")) {
            OnboardingView(beginner: true, initialStep: 1)
                .environmentObject(store)
        }
        .sheet(isPresented: .constant(PreviewLaunch.screen == "takeout")) {
            TakeoutDetailView(guide: TakeoutGuide.all[0]).environmentObject(store)
        }
        .sheet(isPresented: .constant(PreviewLaunch.screen == "outside-future")) {
            OutsideChoiceView(name: "黄焖鸡米饭", date: Calendar.current.date(byAdding: .day, value: 1, to: .now)!, kind: .dinner)
                .environmentObject(store)
        }
        .sheet(isPresented: .constant(PreviewLaunch.screen == "record")) {
            CustomRecordView(initialKind: .dinner).environmentObject(store)
        }
        .sheet(isPresented: .constant(PreviewLaunch.screen == "confirm")) {
            RecordMealView(meal: MealCatalog.meals[0], initialKind: .dinner).environmentObject(store)
        }
        .sheet(isPresented: .constant(PreviewLaunch.screen == "recipe-detail")) {
            if let recipe = store.recipeDatabase.recipes.first, let meal = store.meal(id: recipe.id) {
                MealDetailView(meal: meal, scene: .cooking).environmentObject(store)
            }
        }
        #endif
        .alert("本机记录提示", isPresented: Binding(
            get: { store.errorMessage != nil },
            set: { if !$0 { store.errorMessage = nil } }
        )) {
            Button("知道了", role: .cancel) { store.errorMessage = nil }
        } message: { Text(store.errorMessage ?? "") }
    }
}

struct MainTabs: View {
    @EnvironmentObject private var store: AppStore
    @State private var selection = PreviewLaunch.initialTab
    var body: some View {
        TabView(selection: $selection) {
            NavigationStack { TodayView() }
                .tag(0)
                .tabItem { Label("今天", systemImage: "house") }
            NavigationStack {
                if PreviewLaunch.screen == "foods" { FoodLibraryView() }
                else { MealListView(initialScene: store.profile?.eatingHabit == "外卖 / 食堂" ? .outside : .cooking) }
            }
                .tag(1)
                .tabItem { Label("选餐", systemImage: "fork.knife") }
            NavigationStack { AssistantView() }
                .tag(4)
                .tabItem { Label("问食宜", systemImage: "bubble.left.and.bubble.right") }
            NavigationStack {
                if PreviewLaunch.screen == "achievements" { AchievementsView() }
                else { ProgressViewScreen() }
            }
                .tag(2)
                .tabItem { Label("进度", systemImage: "chart.xyaxis.line") }
            NavigationStack {
                if PreviewLaunch.screen == "growth" { GrowthView() }
                else { ProfileView() }
            }
                .tag(3)
                .tabItem { Label("我的", systemImage: "person") }
        }
    }
}

// Debug-only launch inputs make repeatable, native simulator captures possible.
// Preview stores stay in memory and do not change any user's persisted records.
enum PreviewLaunch {
    static var screen: String? {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let index = args.firstIndex(of: "--ci-screen"), args.indices.contains(index + 1),
           ["welcome", "today", "meals", "progress", "progress-empty", "progress-body", "profile", "growth", "weather", "weather-denied", "lifestyle", "outside", "takeout", "outside-future", "assistant", "assistant-history", "assistant-conversation", "achievements", "record", "confirm", "empty-plan", "recipe-detail", "foods", "startup", "startup-flow"].contains(args[index + 1]) {
            return args[index + 1]
        }
        #endif
        return nil
    }
    static var initialTab: Int {
        switch screen { case "meals", "outside", "foods", "recipe-detail": return 1; case "progress", "progress-empty", "progress-body", "achievements": return 2; case "profile", "growth": return 3; case "assistant", "assistant-history", "assistant-conversation": return 4; default: return 0 }
    }
}

#Preview("首次打开 · 小白入口") {
    RootView().environmentObject(AppStore.preview(populated: false)).environmentObject(WeatherStore(preview: true)).tint(ShiyiStyle.green)
}

#Preview("iPhone · 今日首页") {
    RootView().environmentObject(AppStore.preview()).environmentObject(WeatherStore(preview: true)).tint(ShiyiStyle.green)
}
