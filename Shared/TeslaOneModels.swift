import Foundation

enum DataSource: String, Codable {
    case sample
    case live
}

enum VehicleActivity: String, Codable {
    case charging
    case driving
    case parked
    case asleep
    case offline
    case unknown

    var label: String {
        switch self {
        case .charging: return "Charging"
        case .driving: return "Driving"
        case .parked: return "Parked"
        case .asleep: return "Asleep"
        case .offline: return "Offline"
        case .unknown: return "Unknown"
        }
    }
}

struct VehicleSnapshot: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var model: String
    var batteryPercent: Int?
    var rangeMiles: Int?
    var activity: VehicleActivity
    var locked: Bool?
    var climateOn: Bool?
    var insideTempF: Int?
    var chargeLimitPercent: Int?
    var chargingPowerKW: Double?
    var minutesToFull: Int?
    var sentryOn: Bool?
    var odometerMiles: Int?
    var latitude: Double?
    var longitude: Double?
    var locationName: String?
    var exteriorColor: String?
    var updatedAt: Date
}

struct SolarSnapshot: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var solarKW: Double?
    var homeKW: Double?
    var gridKW: Double?
    var batteryPercent: Int?
    var producedTodayKWh: Double?
    var updatedAt: Date
}

struct TeslaOneSnapshot: Codable, Hashable {
    var source: DataSource
    var vehicles: [VehicleSnapshot]
    var solar: [SolarSnapshot]
    var updatedAt: Date
    var statusMessage: String?

    var isSample: Bool { source == .sample }
}

enum TeslaOneFormat {
    static func percent(_ value: Int?) -> String {
        guard let value else { return "—" }
        return "\(value)%"
    }

    static func miles(_ value: Int?) -> String {
        guard let value else { return "—" }
        return "\(value) mi"
    }

    static func odometer(_ value: Int?) -> String {
        guard let value else { return "—" }
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        let miles = formatter.string(from: NSNumber(value: value)) ?? "\(value)"
        return "\(miles) mi"
    }

    static func location(_ vehicle: VehicleSnapshot) -> String {
        if let name = vehicle.locationName, !name.isEmpty { return name }
        guard let latitude = vehicle.latitude, let longitude = vehicle.longitude else { return "—" }
        return String(format: "%.4f, %.4f", latitude, longitude)
    }

    static func kilowatts(_ value: Double?) -> String {
        guard let value else { return "—" }
        return String(format: "%.1f kW", value)
    }

    static func kilowattHours(_ value: Double?) -> String {
        guard let value else { return "—" }
        return String(format: "%.1f kWh", value)
    }

    static func temperature(_ value: Int?) -> String {
        guard let value else { return "—" }
        return "\(value)°"
    }

    static func lock(_ value: Bool?) -> String {
        guard let value else { return "—" }
        return value ? "Locked" : "Unlocked"
    }

    static func relativeTime(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}
