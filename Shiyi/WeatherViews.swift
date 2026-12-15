import SwiftUI

struct WeatherAccessory: View {
    @ObservedObject var weather: WeatherStore
    let open: () -> Void
    var body: some View {
        Button(action: open) {
            VStack(spacing: 2) {
                if let value = weather.usableReading {
                    HStack(spacing: 5) {
                        Image(systemName: value.symbol).symbolRenderingMode(.hierarchical)
                        Text((weather.status == .unavailable || !value.isRecent() ? "上次 " : "当前 ") + value.temperatureText)
                    }.font(.subheadline.weight(.semibold))
                    Text("Open-Meteo").font(.caption2)
                } else {
                    Label(weather.busy ? "获取天气" : "附近天气", systemImage: "cloud.sun")
                        .font(.subheadline.weight(.medium))
                }
            }.foregroundStyle(ShiyiStyle.green).padding(.horizontal, 8)
                .frame(minWidth: 64, minHeight: 44).contentShape(Rectangle())
        }.accessibilityIdentifier("weather-open")
            .accessibilityLabel(weather.usableReading.map { "附近\($0.condition)，\($0.temperatureText)，查看天气与来源" } ?? "查看并开启附近天气")
    }
}

struct WeatherDetailView: View {
    @ObservedObject var weather: WeatherStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    if let value = weather.usableReading {
                        VStack(spacing: 12) {
                            Image(systemName: value.symbol).font(.system(size: 54)).symbolRenderingMode(.multicolor)
                            Text(value.temperatureText).font(.system(size: 62, weight: .light, design: .rounded)).monospacedDigit()
                            Text("当前位置附近 · \(value.condition)").font(.headline)
                            Text("体感 \(Int(value.feelsLike.rounded()))°C").foregroundStyle(.secondary)
                            Text("数据时间 \(value.sampledAt.formatted(.dateTime.month().day().hour().minute()))")
                                .font(.caption).foregroundStyle(.secondary)
                            if weather.status == .unavailable || !value.isRecent() {
                                Text("这是上次获取的天气，当前未更新。").font(.footnote).foregroundStyle(.secondary)
                            }
                        }.frame(maxWidth: .infinity).padding(.vertical, 14)
                        #if DEBUG
                        if PreviewLaunch.screen == "weather" { Text("界面示例天气").font(.caption).foregroundStyle(.secondary) }
                        #endif
                    } else {
                        VStack(alignment: .leading, spacing: 14) {
                            Image(systemName: "cloud.sun.fill").font(.largeTitle).foregroundStyle(ShiyiStyle.green)
                            Text(weather.status == .denied ? "位置权限由你决定" : "看看附近的天气").font(.title2.weight(.semibold))
                            Text(weather.status == .denied
                                 ? "没有开启位置权限，天气暂时无法获取。饮食、进度和助手照常使用。"
                                 : "只为今天的生活添一点参考。由你主动开启，不需要精确位置。")
                                .foregroundStyle(.secondary)
                        }
                        if weather.status == .unavailable { Text("暂时没有获取到天气，请检查网络后重试。").font(.subheadline).foregroundStyle(.secondary) }
                    }
                    if weather.busy {
                        HStack(spacing: 10) { ProgressView(); Text(weather.status == .locating ? "正在获取大致位置…" : "正在更新天气…").font(.subheadline) }
                            .frame(minHeight: 50)
                    } else if weather.status == .denied {
                        PrimaryButton(title: "前往系统设置", symbol: "gearshape") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                        }.accessibilityIdentifier("weather-settings")
                    } else {
                        PrimaryButton(title: weather.enabled ? "重新获取天气" : "使用当前位置", symbol: "location") {
                            if weather.enabled { weather.refresh(force: true, mayAskPermission: true) }
                            else { weather.enable() }
                        }.accessibilityIdentifier("weather-enable")
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        Label("只用大致位置", systemImage: "location.circle").font(.headline)
                        Text("食宜将位置模糊处理后，再向 Open-Meteo 查询附近天气。不保存位置、不在后台持续定位，也不发送给 AI。天气服务可能保留请求日志，详见其隐私说明。")
                            .font(.footnote).foregroundStyle(.secondary)
                        Link("天气数据：Open-Meteo · CC BY 4.0", destination: URL(string: "https://open-meteo.com/")!)
                            .font(.footnote).frame(minHeight: 44, alignment: .leading)
                        Link("天气服务隐私说明", destination: URL(string: "https://open-meteo.com/en/terms")!)
                            .font(.footnote).frame(minHeight: 44, alignment: .leading)
                        Text("气象模型提供的附近天气参考，不是本机实测。关闭后会清除本机临时天气；已发送给天气服务的请求无法撤回。")
                            .font(.caption).foregroundStyle(.secondary)
                    }.padding(18).background(ShiyiStyle.pale, in: RoundedRectangle(cornerRadius: 18))
                    if weather.enabled {
                        Button("关闭天气") { weather.disable(); dismiss() }
                            .frame(maxWidth: .infinity, minHeight: 48).accessibilityIdentifier("weather-disable")
                    }
                }.padding(22).frame(maxWidth: 560).frame(maxWidth: .infinity)
            }.background(ShiyiStyle.background)
                .navigationTitle("附近天气").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
        }
    }
}
