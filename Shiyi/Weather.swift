import Foundation
import Combine
import CoreLocation
import UIKit

struct WeatherCoordinate: Equatable {
    let latitude: Double
    let longitude: Double
    init(latitude: Double, longitude: Double) throws {
        guard latitude.isFinite, longitude.isFinite, (-90...90).contains(latitude), (-180...180).contains(longitude) else { throw WeatherError.invalidData }
        self.latitude = (latitude * 10).rounded() / 10
        self.longitude = (longitude * 10).rounded() / 10
    }
}

enum WeatherError: Error { case invalidData, unavailable }

struct WeatherReading: Equatable {
    let temperature: Double
    let feelsLike: Double
    let code: Int
    let isDay: Bool
    let sampledAt: Date
    let fetchedAt: Date
    var condition: String {
        switch code {
        case 0: return "晴"
        case 1: return "大部晴朗"
        case 2: return "多云"
        case 3: return "阴"
        case 45, 48: return "有雾"
        case 51, 53, 55: return "毛毛雨"
        case 56, 57, 66, 67: return "冻雨"
        case 61: return "小雨"
        case 63: return "中雨"
        case 65: return "大雨"
        case 71, 73, 75, 77: return "有雪"
        case 80, 81, 82: return "阵雨"
        case 85, 86: return "阵雪"
        default: return "雷雨"
        }
    }
    var symbol: String {
        switch code {
        case 0, 1: return isDay ? "sun.max.fill" : "moon.stars.fill"
        case 2: return isDay ? "cloud.sun.fill" : "cloud.moon.fill"
        case 3: return "cloud.fill"
        case 45, 48: return "cloud.fog.fill"
        case 71, 73, 75, 77, 85, 86: return "cloud.snow.fill"
        case 95, 96, 99: return "cloud.bolt.rain.fill"
        default: return "cloud.rain.fill"
        }
    }
    var temperatureText: String { "\(Int(temperature.rounded()))°" }
    func isRecent(at now: Date = .now) -> Bool { now.timeIntervalSince(fetchedAt) < 900 && now.timeIntervalSince(sampledAt) < 3600 }
    func isUsable(at now: Date = .now) -> Bool { (-300...10800).contains(now.timeIntervalSince(sampledAt)) }

    static func decode(_ data: Data, now: Date = .now) throws -> WeatherReading {
        struct Envelope: Decodable {
            struct Current: Decodable {
                let time: Double
                let temperature_2m: Double
                let apparent_temperature: Double
                let weather_code: Int
                let is_day: Int
            }
            let current: Current
        }
        guard data.count <= 65_536 else { throw WeatherError.invalidData }
        let value = try JSONDecoder().decode(Envelope.self, from: data).current
        let validCodes: Set<Int> = [0,1,2,3,45,48,51,53,55,56,57,61,63,65,66,67,71,73,75,77,80,81,82,85,86,95,96,99]
        guard value.time.isFinite, (-90...65).contains(value.temperature_2m), (-100...80).contains(value.apparent_temperature),
              validCodes.contains(value.weather_code), (0...1).contains(value.is_day) else { throw WeatherError.invalidData }
        let reading = WeatherReading(temperature: value.temperature_2m, feelsLike: value.apparent_temperature,
                                     code: value.weather_code, isDay: value.is_day == 1,
                                     sampledAt: Date(timeIntervalSince1970: value.time), fetchedAt: now)
        guard reading.isUsable(at: now) else { throw WeatherError.invalidData }
        return reading
    }
}

private final class WeatherNoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

enum WeatherAPI {
    static func request(for coordinate: WeatherCoordinate) throws -> URLRequest {
        var url = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        url.queryItems = [
            URLQueryItem(name: "latitude", value: String(coordinate.latitude)),
            URLQueryItem(name: "longitude", value: String(coordinate.longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,apparent_temperature,weather_code,is_day"),
            URLQueryItem(name: "timeformat", value: "unixtime"),
            URLQueryItem(name: "temperature_unit", value: "celsius")
        ]
        guard let endpoint = url.url, endpoint.scheme == "https", endpoint.host == "api.open-meteo.com" else { throw WeatherError.invalidData }
        var request = URLRequest(url: endpoint, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }

    static func fetch(_ coordinate: WeatherCoordinate) async throws -> WeatherReading {
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.httpCookieStorage = nil
        config.urlCache = nil
        config.timeoutIntervalForResource = 15
        let session = URLSession(configuration: config, delegate: WeatherNoRedirect(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let (bytes, response) = try await session.bytes(for: request(for: coordinate))
        guard let http = response as? HTTPURLResponse, http.statusCode == 200,
              http.url?.scheme == "https", http.url?.host == "api.open-meteo.com",
              http.mimeType == "application/json", http.expectedContentLength <= 65_536 else { throw WeatherError.unavailable }
        var data = Data()
        for try await byte in bytes {
            try Task.checkCancellation()
            guard data.count < 65_536 else { throw WeatherError.invalidData }
            data.append(byte)
        }
        return try WeatherReading.decode(data)
    }
}

@MainActor
final class WeatherStore: NSObject, ObservableObject, CLLocationManagerDelegate {
    enum Status: Equatable { case idle, locating, loading, ready, unavailable, denied }
    static let enabledKey = "shiyi.weather.enabled"
    @Published private(set) var reading: WeatherReading?
    @Published private(set) var status: Status = .idle
    @Published private(set) var enabled: Bool
    private let defaults: UserDefaults?
    private var manager: CLLocationManager?
    private var task: Task<Void, Never>?
    private var timeout: Task<Void, Never>?
    private var lastAttempt: Date?
    private let preview: Bool
    private var generation = UUID()
    var busy: Bool { status == .locating || status == .loading }
    var usableReading: WeatherReading? { reading.flatMap { $0.isUsable() ? $0 : nil } }

    init(defaults: UserDefaults? = .standard, preview: Bool = PreviewLaunch.screen != nil) {
        self.defaults = preview ? nil : defaults
        self.preview = preview
        enabled = preview ? false : defaults?.bool(forKey: Self.enabledKey) ?? false
        super.init()
        #if DEBUG
        if preview && PreviewLaunch.screen == "weather" {
            enabled = true
            reading = WeatherReading(temperature: 22, feelsLike: 21, code: 2, isDay: true, sampledAt: .now, fetchedAt: .now)
            status = .ready
        }
        if preview && PreviewLaunch.screen == "weather-denied" { status = .denied }
        #endif
    }

    func enable() {
        guard !preview else { return }
        enabled = true
        defaults?.set(true, forKey: Self.enabledKey)
        refresh(force: true, mayAskPermission: true)
    }
    func refresh(force: Bool = false, mayAskPermission: Bool = false) {
        guard enabled, !preview, UIApplication.shared.applicationState == .active, !busy else { return }
        let manager = locationManager()
        switch manager.authorizationStatus {
        case .notDetermined:
            reading = nil
            status = .idle
            if mayAskPermission { manager.requestWhenInUseAuthorization() }
        case .authorizedWhenInUse, .authorizedAlways:
            if !force, let lastAttempt, (0..<900).contains(Date.now.timeIntervalSince(lastAttempt)) { return }
            if !force, reading?.isRecent() == true { return }
            lastAttempt = .now
            status = .locating
            manager.requestLocation()
            timeout?.cancel()
            timeout = Task { [weak self] in
                do { try await Task.sleep(nanoseconds: 15_000_000_000) } catch { return }
                guard let self, self.status == .locating else { return }
                self.manager?.stopUpdatingLocation(); self.status = .unavailable
            }
        case .denied, .restricted:
            suspend(); reading = nil; lastAttempt = nil; status = .denied
        @unknown default: status = .unavailable
        }
    }
    func disable() {
        enabled = false
        defaults?.removeObject(forKey: Self.enabledKey)
        suspend()
        reading = nil
        status = .idle
        lastAttempt = nil
    }
    func suspend() {
        generation = UUID()
        timeout?.cancel(); task?.cancel()
        manager?.stopUpdatingLocation()
        if busy { lastAttempt = nil; status = reading == nil ? .idle : .ready }
    }
    private func locationManager() -> CLLocationManager {
        if let manager { return manager }
        let value = CLLocationManager()
        value.desiredAccuracy = kCLLocationAccuracyThreeKilometers
        value.delegate = self
        manager = value
        return value
    }
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard enabled else { return }
        if manager.authorizationStatus == .denied || manager.authorizationStatus == .restricted {
            suspend(); reading = nil; status = .denied
        } else if manager.authorizationStatus != .notDetermined { refresh(force: true) }
    }
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard enabled, status == .locating else { return }
        timeout?.cancel()
        manager.stopUpdatingLocation()
        guard let location = locations.last, location.horizontalAccuracy >= 0,
              abs(location.timestamp.timeIntervalSinceNow) <= 300,
              let coordinate = try? WeatherCoordinate(latitude: location.coordinate.latitude, longitude: location.coordinate.longitude) else {
            status = .unavailable; return
        }
        status = .loading
        let requestID = UUID()
        generation = requestID
        task = Task { [weak self] in
            do {
                let value = try await WeatherAPI.fetch(coordinate)
                try Task.checkCancellation()
                guard let self, self.enabled, self.generation == requestID else { return }
                self.reading = value; self.status = .ready
            } catch {
                guard let self, !Task.isCancelled, self.enabled, self.generation == requestID else { return }
                self.status = .unavailable
            }
        }
    }
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        guard enabled, status == .locating else { return }
        timeout?.cancel(); manager.stopUpdatingLocation(); status = .unavailable
    }
}
