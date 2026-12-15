import SwiftUI

enum ShiyiStyle {
    static let green = Color.accentColor
    static let pale = Color.accentColor.opacity(0.09)
    static let background = Color(uiColor: .systemGroupedBackground)
    static let surface = Color(uiColor: .secondarySystemGroupedBackground)
}

struct PrimaryButton: View {
    let title: String
    var symbol: String? = nil
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let symbol { Image(systemName: symbol) }
                Text(title).fontWeight(.medium)
            }
            .frame(maxWidth: .infinity, minHeight: 28)
            .padding(.vertical, 12)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.roundedRectangle(radius: 15))
    }
}

struct InfoNote: View {
    let text: String
    var body: some View {
        Label(title: { Text(text).font(.footnote).foregroundStyle(.secondary) },
              icon: { Image(systemName: "info.circle").foregroundStyle(ShiyiStyle.green) })
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct Card<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content.padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(ShiyiStyle.surface, in: RoundedRectangle(cornerRadius: 22))
    }
}

struct MealImage: View {
    let name: String
    var height: CGFloat = 220
    var body: some View {
        Image(name)
            .resizable()
            .scaledToFill()
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .clipped()
            .overlay(alignment: .bottomTrailing) {
                Text("搭配示意图").font(.caption2)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(.ultraThinMaterial, in: Capsule()).padding(12)
            }
            .accessibilityLabel("餐食搭配示意图片")
    }
}

struct SelectionRow: View {
    let title: String
    let detail: String
    let symbol: String
    let selected: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: symbol).font(.title3).frame(width: 28)
                VStack(alignment: .leading, spacing: 6) {
                    Text(title).font(.body.weight(.medium)).foregroundStyle(.primary)
                    Text(detail).font(.footnote).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
            }
            .foregroundStyle(ShiyiStyle.green)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(selected ? ShiyiStyle.pale : ShiyiStyle.surface,
                        in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(selected ? ShiyiStyle.green : Color.clear))
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct NutritionRow: View {
    let title: String
    let value: Int
    let target: Int
    var body: some View {
        VStack(spacing: 7) {
            HStack {
                Text(title)
                Spacer()
                Text("\(value) / \(target) 克").foregroundStyle(.secondary).monospacedDigit()
            }.font(.footnote)
            ProgressView(value: Double(value), total: Double(max(1, max(target, value))))
                .accessibilityLabel("\(title)，已记录 \(value) 克，演示目标 \(target) 克")
        }
    }
}

// Photos show a general composition, never a measured serving or a merchant's dish.
struct MealThumbnail: View {
    let meal: Meal
    var size: CGFloat = 78
    private var hasMatchingPhoto: Bool { meal.id == "salmon" }
    private var symbol: String {
        switch meal.recipe?.category {
        case "早餐": return "sunrise.fill"
        case "主食面饭": return "takeoutbag.and.cup.and.straw.fill"
        case "家常素菜": return "carrot.fill"
        case "家常荤菜": return "fork.knife.circle.fill"
        case "鱼虾水产": return "fish.fill"
        case "汤粥": return "mug.fill"
        default: return meal.mealKinds.contains(.breakfast) ? "sunrise.fill" : "fork.knife.circle.fill"
        }
    }
    var body: some View {
        Group {
            if hasMatchingPhoto {
                Image(meal.imageName).resizable().scaledToFill()
            } else {
                ZStack {
                    ShiyiStyle.pale
                    Image(systemName: symbol)
                        .font(.system(size: size * 0.4)).foregroundStyle(ShiyiStyle.green)
                }
            }
        }.frame(width: size, height: size).clipped().clipShape(.rect(cornerRadius: 14))
            .accessibilityHidden(true)
    }
}

struct PlateSymbol: View {
    let symbol: String
    var size: CGFloat = 64
    var body: some View {
        Image(systemName: symbol).font(.system(size: size * 0.4))
            .foregroundStyle(ShiyiStyle.green).frame(width: size, height: size)
            .background(ShiyiStyle.pale, in: RoundedRectangle(cornerRadius: 15))
            .accessibilityHidden(true)
    }
}

struct CompositionVisual: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 10) {
                group("主食", example: "米饭 / 面 / 薯类", symbol: "takeoutbag.and.cup.and.straw.fill", color: .orange)
                group("肉蛋豆奶", example: "选自己喜欢的", symbol: "oval.fill", color: ShiyiStyle.green)
                group("蔬果", example: "搭配当季食材", symbol: "carrot.fill", color: .mint)
            }
            Text("搭配示意，不表示份量；按食欲、活动和实际情况调整。")
                .font(.caption).foregroundStyle(.secondary)
        }.padding(18).background(ShiyiStyle.pale, in: RoundedRectangle(cornerRadius: 20))
    }
    private func group(_ title: String, example: String, symbol: String, color: Color) -> some View {
        VStack(spacing: 8) {
            Image(systemName: symbol).font(.title2).foregroundStyle(color)
                .frame(height: 42).frame(maxWidth: .infinity).background(.background, in: RoundedRectangle(cornerRadius: 13))
            Text(title).font(.subheadline.weight(.semibold))
            Text(example).font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }.frame(maxWidth: .infinity)
    }
}
