import SwiftUI

struct GrowthBadge: View {
    let level: GrowthLevel
    var body: some View {
        Label("Lv.\(level.id) · \(level.title)", systemImage: level.symbol)
            .font(.caption.weight(.semibold)).foregroundStyle(ShiyiStyle.green)
            .padding(.horizontal, 11).padding(.vertical, 7)
            .background(ShiyiStyle.pale, in: Capsule())
            .accessibilityLabel("成长等级\(level.id)，\(level.title)")
    }
}

struct GrowthView: View {
    @EnvironmentObject private var store: AppStore
    private var level: GrowthLevel { store.growthLevel }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Card {
                    VStack(alignment: .leading, spacing: 16) {
                        GrowthBadge(level: level)
                        Text("已加入食宜 \(store.joinedDays()) 天").font(.title2.weight(.semibold))
                            .accessibilityIdentifier("membership-days")
                        Text(store.joinedAtSource.explanation).font(.footnote).foregroundStyle(.secondary)
                        if let next = level.next {
                            ProgressView(value: level.progress(for: store.totalCheckInDays))
                                .accessibilityLabel("距离下一级还需累计打卡\(max(0, next.days - store.totalCheckInDays))天")
                            Text("再打卡 \(max(0, next.days - store.totalCheckInDays)) 天，成为\(next.title)")
                                .font(.subheadline).foregroundStyle(ShiyiStyle.green)
                        } else { Text("百日的积累，继续按自己的节奏来。").foregroundStyle(ShiyiStyle.green) }
                    }
                }
                Text("每一次记录，都算数").font(.title3.weight(.semibold))
                Text("称号按累计打卡成长，中断不降级。加入天数单独计时；体重变化和少吃不会影响等级。")
                    .font(.subheadline).foregroundStyle(.secondary)
                ForEach(GrowthLevel.all) { item in
                    HStack(spacing: 15) {
                        Image(systemName: item.symbol).font(.title2).foregroundStyle(ShiyiStyle.green)
                            .frame(width: 48, height: 48).background(ShiyiStyle.pale, in: RoundedRectangle(cornerRadius: 14))
                        VStack(alignment: .leading, spacing: 5) {
                            Text("Lv.\(item.id) · \(item.title)").font(.headline)
                            Text(item.days == 0 ? "从今天开始" : "累计打卡 \(item.days) 天").font(.footnote).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        if item.id == level.id { Text("当前").font(.caption.weight(.semibold)).foregroundStyle(ShiyiStyle.green) }
                        else if item.days <= store.totalCheckInDays { Image(systemName: "checkmark.circle.fill").foregroundStyle(ShiyiStyle.green).accessibilityLabel("已解锁") }
                        else { Image(systemName: "lock").foregroundStyle(.secondary).accessibilityLabel("未解锁") }
                    }.padding(16).background(ShiyiStyle.surface, in: RoundedRectangle(cornerRadius: 18))
                }
                NavigationLink { AchievementsView() } label: {
                    Label("看看已获得的勋章", systemImage: "medal").frame(maxWidth: .infinity, minHeight: 50)
                }.buttonStyle(.bordered).accessibilityIdentifier("growth-achievements")
            }.padding(20).frame(maxWidth: 620).frame(maxWidth: .infinity)
        }.background(ShiyiStyle.background).navigationTitle("我的成长").navigationBarTitleDisplayMode(.inline)
    }
}
