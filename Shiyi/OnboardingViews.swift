import SwiftUI

private enum EntryPath: String, Identifiable {
    case beginner, experienced
    var id: String { rawValue }
}

struct WelcomeView: View {
    @EnvironmentObject private var store: AppStore
    @State private var entry: EntryPath?
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Label("食宜", systemImage: "leaf.fill")
                    .font(.title2.weight(.semibold)).foregroundStyle(ShiyiStyle.green)
                MealImage(name: "MealVegetables", height: 230)
                    .clipShape(.rect(cornerRadius: 28))
                VStack(alignment: .leading, spacing: 12) {
                    Text("每一餐，\n刚好适合你。")
                        .font(.largeTitle.weight(.semibold)).foregroundStyle(ShiyiStyle.green)
                    Text("想要轻盈一点，或是更有力量。\n从今天这一餐，找到适合自己的节奏。")
                        .foregroundStyle(.secondary)
                }
                VStack(spacing: 12) {
                    PrimaryButton(title: "我是小白，帮我开始", symbol: "sparkles") { entry = .beginner }
                    Button { entry = .experienced } label: {
                        Label("我有明确目标", systemImage: "dumbbell")
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.bordered).buttonBorderShape(.roundedRectangle(radius: 15))
                    Button("先看看示例首页") { store.saveProfile(Profile()) }
                        .font(.subheadline).padding(.top, 4)
                }
                InfoNote(text: "原生 iOS 体验版。营养与餐食为示例估算，数据仅保存在本机。")
            }
            .padding(24)
            .frame(maxWidth: 600)
            .frame(maxWidth: .infinity)
        }
        .background(ShiyiStyle.background)
        .sheet(item: $entry) { path in OnboardingView(beginner: path == .beginner) }
    }
}

struct OnboardingView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var draft: Profile
    @State private var step = 0

    init(beginner: Bool, editing: Profile? = nil, initialStep: Int = 0) {
        var p = editing ?? Profile()
        p.beginner = beginner
        if editing == nil {
            p.unsure = beginner
            p.goal = beginner ? .maintain : .loss
            p.targets = p.goal.sampleTarget
        }
        _draft = State(initialValue: p)
        _step = State(initialValue: min(max(initialStep, 0), 2))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Text("\(step + 1) / 3 · \(["了解你的方向", "适应你的日常", "确认后再开始"][step])")
                        .font(.subheadline).foregroundStyle(ShiyiStyle.green)
                    ProgressView(value: Double(step + 1), total: 3)
                    if step == 0 { goalStep }
                    else if step == 1 { lifestyleStep }
                    else { confirmationStep }
                }.padding(24)
            }
            .background(ShiyiStyle.background)
            .navigationTitle(["你希望有什么变化？", "适合你的日常", "你的起步方向"][step])
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
            }
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 12) {
                    if step > 0 { Button("上一步") { step -= 1 }.padding(.horizontal, 12) }
                    PrimaryButton(title: step == 2 ? "确认方向，开始体验" : "继续") {
                        if step < 2 { step += 1 }
                        else {
                            store.saveProfile(draft)
                            dismiss()
                        }
                    }
                }
                .padding(20).background(.regularMaterial)
            }
        }
    }

    private var goalStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(draft.beginner ? "跟着自己的感觉选就好，之后随时可以调整。" : "先选择当前的主要目标。")
                .font(.subheadline).foregroundStyle(.secondary).padding(.bottom, 8)
            ForEach(Goal.allCases) { goal in
                SelectionRow(title: draft.beginner ? goal.beginnerTitle : goal.title,
                             detail: goal.detail, symbol: goal.symbol,
                             selected: !draft.unsure && draft.goal == goal) {
                    if draft.goal != goal { draft.targets = goal.sampleTarget }
                    draft.goal = goal
                    draft.unsure = false
                }
            }
            if draft.beginner {
                SelectionRow(title: "还不确定，先带我入门", detail: "先从规律饮食开始了解自己。",
                             symbol: "sparkles", selected: draft.unsure) {
                    draft.unsure = true
                    if draft.goal != .maintain { draft.targets = Goal.maintain.sampleTarget }
                    draft.goal = .maintain
                }
            }
        }
    }

    private var lifestyleStep: some View {
        VStack(alignment: .leading, spacing: 22) {
            Card {
                VStack(alignment: .leading, spacing: 18) {
                    Text("平时运动吗？").font(.headline)
                    Picker("运动习惯", selection: $draft.training) {
                        Text("基本不运动").tag("基本不运动")
                        Text("偶尔运动").tag("偶尔运动")
                        Text("规律训练").tag("规律训练")
                    }.pickerStyle(.segmented)
                }
            }
            Card {
                VStack(alignment: .leading, spacing: 18) {
                    Text("平时怎么吃饭？").font(.headline)
                    Picker("吃饭方式", selection: $draft.eatingHabit) {
                        Text("自己做饭").tag("主要自己做饭")
                        Text("外卖 / 食堂").tag("外卖 / 食堂")
                        Text("两者都有").tag("两者都有")
                    }.pickerStyle(.segmented)
                }
            }
            Card {
                VStack(alignment: .leading, spacing: 18) {
                    Text("每餐参考预算").font(.headline)
                    Picker("每餐参考预算", selection: $draft.budget) {
                        ForEach([15, 25, 40, 60, 80], id: \.self) { value in
                            Text("¥\(value)").tag(value)
                                .accessibilityLabel("\(value) 元以内")
                        }
                    }.pickerStyle(.segmented)
                    Text("用于挑选做饭食谱。外卖花费由你决定，之后可以随时调整。")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            Card {
                VStack(alignment: .leading, spacing: 14) {
                    Text("需要避开的过敏原").font(.headline)
                    ForEach(Allergen.allCases) { allergen in
                        Toggle(allergen.title, isOn: Binding(
                            get: { draft.allergens.contains(allergen) },
                            set: { selected in
                                if selected { draft.allergens.insert(allergen) }
                                else { draft.allergens.remove(allergen) }
                            }
                        ))
                    }
                    InfoNote(text: "没有可以跳过。外食仍需向商家核实实际配料和交叉接触情况。")
                }
            }
        }
    }

    private var confirmationStep: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text(draft.unsure ? "你还没有明确目标，先从规律饮食开始就很好。" : "按你选择的方向，先体验一套日常饮食安排。")
                .foregroundStyle(.secondary)
            Card {
                VStack(alignment: .leading, spacing: 16) {
                    Label(draft.directionTitle, systemImage: draft.unsure ? "sparkles" : draft.goal.symbol).font(.title2.weight(.semibold))
                        .foregroundStyle(ShiyiStyle.green)
                    Text(draft.goal.detail)
                    Text("先看看每天的早、中、晚餐搭配；吃完后记下来，不知道热量也没关系。")
                        .font(.subheadline).foregroundStyle(.secondary)
                    Text(draft.beginner ? "小白模式 · 用简单的解释慢慢开始" : "详细模式 · 查看营养与记录")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            InfoNote(text: "本版提供日常搭配思路，未进行个人营养评估。身体姿态改善也需要训练与必要的专业评估，饮食记录不等于体态诊断。")
        }
    }
}
