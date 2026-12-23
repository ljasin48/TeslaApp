import Foundation
import WidgetKit

enum TeslaOneStore {
    static var defaults: UserDefaults {
        UserDefaults(suiteName: TeslaOneConfig.appGroupID) ?? .standard
    }

    static func save(_ snapshot: TeslaOneSnapshot) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(snapshot) {
            defaults.set(data, forKey: TeslaOneConfig.cacheKey)
        }
        _ = TeslaOneLayoutStore.reconciled(with: snapshot)
        WidgetCenter.shared.reloadAllTimelines()
    }

    static func load() -> TeslaOneSnapshot? {
        guard let data = defaults.data(forKey: TeslaOneConfig.cacheKey) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(TeslaOneSnapshot.self, from: data)
    }
}
