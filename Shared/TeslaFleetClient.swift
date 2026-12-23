import CoreLocation
import Foundation

enum TeslaFleetError: LocalizedError {
    case missingToken
    case badResponse
    case http(Int, String)
    case decoding

    var errorDescription: String? {
        switch self {
        case .missingToken:
            return "Sign in with Tesla."
        case .badResponse:
            return "Tesla returned an unexpected response."
        case .http(let code, let message):
            return "Tesla request failed (\(code)): \(message)"
        case .decoding:
            return "Could not read Tesla's response."
        }
    }
}

struct TeslaFleetClient {
    var token: String
    var region: TeslaRegion
    var session: URLSession = .shared

    func fetchTeslaOne() async throws -> TeslaOneSnapshot {
        let products = try await getJSON(path: "/api/1/products")
        guard let items = products["response"] as? [[String: Any]] else {
            throw TeslaFleetError.decoding
        }

        var vehicles: [VehicleSnapshot] = []
        var solar: [SolarSnapshot] = []
        let previous = TeslaOneStore.load()

        for item in items {
            if let vin = item["vin"] as? String {
                vehicles.append(try await vehicleSnapshot(vin: vin, product: item, previous: previous))
            } else if let siteID = energySiteID(from: item) {
                solar.append(try await solarSnapshot(siteID: siteID, product: item, previous: previous))
            }
        }

        return TeslaOneSnapshot(
            source: .live,
            vehicles: vehicles,
            solar: solar,
            updatedAt: Date(),
            statusMessage: vehicles.isEmpty && solar.isEmpty ? "No Tesla products were returned for this account." : nil
        )
    }

    private func vehicleSnapshot(vin: String, product: [String: Any], previous: TeslaOneSnapshot?) async throws -> VehicleSnapshot {
        let cached = previous?.vehicles.first(where: { $0.id == vin })
        let summary = try await getJSON(path: "/api/1/vehicles/\(vin)")
        let response = summary["response"] as? [String: Any] ?? [:]
        let state = (response["state"] as? String) ?? (product["state"] as? String) ?? "unknown"
        let name = (response["display_name"] as? String)
            ?? (product["display_name"] as? String)
            ?? "Tesla"
        let model = modelName(from: vin)

        // Sleeping or offline cars keep the last snapshot. Waking a car just to
        // refresh a widget is expensive and drains the battery.
        if state != "online" {
            if var cached {
                cached.activity = state == "asleep" ? .asleep : .offline
                cached.name = name
                return cached
            }
            return VehicleSnapshot(
                id: vin,
                name: name,
                model: model,
                batteryPercent: nil,
                rangeMiles: nil,
                activity: state == "asleep" ? .asleep : .offline,
                locked: nil,
                climateOn: nil,
                insideTempF: nil,
                chargeLimitPercent: nil,
                chargingPowerKW: nil,
                minutesToFull: nil,
                sentryOn: nil,
                odometerMiles: cached?.odometerMiles,
                latitude: cached?.latitude,
                longitude: cached?.longitude,
                locationName: cached?.locationName,
                exteriorColor: cached?.exteriorColor,
                updatedAt: Date()
            )
        }

        let endpoints = "charge_state;climate_state;drive_state;location_data;vehicle_config;vehicle_state"
            .addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "charge_state"
        let data = try await getJSON(path: "/api/1/vehicles/\(vin)/vehicle_data?endpoints=\(endpoints)")
        let body = data["response"] as? [String: Any] ?? [:]
        let charge = body["charge_state"] as? [String: Any] ?? [:]
        let climate = body["climate_state"] as? [String: Any] ?? [:]
        let vehicleState = body["vehicle_state"] as? [String: Any] ?? [:]
        let vehicleConfig = body["vehicle_config"] as? [String: Any] ?? [:]
        let drive = body["drive_state"] as? [String: Any] ?? [:]
        let latitude = doubleValue(drive["latitude"]) ?? cached?.latitude
        let longitude = doubleValue(drive["longitude"]) ?? cached?.longitude
        let locationName = await placeName(latitude: latitude, longitude: longitude) ?? cached?.locationName

        let chargingState = (charge["charging_state"] as? String) ?? ""
        let shift = drive["shift_state"] as? String
        let activity: VehicleActivity
        if chargingState == "Charging" || chargingState == "Starting" {
            activity = .charging
        } else if let shift, shift != "P" {
            activity = .driving
        } else {
            activity = .parked
        }

        return VehicleSnapshot(
            id: vin,
            name: (body["display_name"] as? String) ?? name,
            model: model,
            batteryPercent: intValue(charge["battery_level"]),
            rangeMiles: intValue(charge["battery_range"]),
            activity: activity,
            locked: vehicleState["locked"] as? Bool,
            climateOn: climate["is_climate_on"] as? Bool,
            insideTempF: fahrenheit(climate["inside_temp"]),
            chargeLimitPercent: intValue(charge["charge_limit_soc"]),
            chargingPowerKW: doubleValue(charge["charger_power"]),
            minutesToFull: intValue(charge["minutes_to_full_charge"]),
            sentryOn: vehicleState["sentry_mode"] as? Bool,
            odometerMiles: intValue(vehicleState["odometer"]),
            latitude: latitude,
            longitude: longitude,
            locationName: locationName,
            exteriorColor: (vehicleConfig["exterior_color"] as? String) ?? cached?.exteriorColor,
            updatedAt: Date()
        )
    }

    private func placeName(latitude: Double?, longitude: Double?) async -> String? {
        guard let latitude, let longitude else { return nil }
        let geocoder = CLGeocoder()
        let location = CLLocation(latitude: latitude, longitude: longitude)
        guard let placemark = try? await geocoder.reverseGeocodeLocation(location).first else { return nil }
        let city = placemark.locality ?? placemark.subLocality
        let region = placemark.administrativeArea
        if let city, let region { return "\(city), \(region)" }
        return city ?? region ?? placemark.name
    }

    private func solarSnapshot(siteID: String, product: [String: Any], previous: TeslaOneSnapshot?) async throws -> SolarSnapshot {
        let name = (product["site_name"] as? String)
            ?? (product["display_name"] as? String)
            ?? "Home solar"
        do {
            let live = try await getJSON(path: "/api/1/energy_sites/\(siteID)/live_status")
            let body = live["response"] as? [String: Any] ?? [:]
            let today = try? await todayProduction(siteID: siteID)
            return SolarSnapshot(
                id: siteID,
                name: name,
                solarKW: wattsToKW(body["solar_power"]),
                homeKW: wattsToKW(body["load_power"]),
                gridKW: wattsToKW(body["grid_power"]),
                batteryPercent: intValue(body["percentage_charged"]),
                producedTodayKWh: today,
                updatedAt: Date()
            )
        } catch {
            if let cached = previous?.solar.first(where: { $0.id == siteID }) {
                return cached
            }
            throw error
        }
    }

    private func todayProduction(siteID: String) async throws -> Double? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        let end = formatter.string(from: Date())
        let startDate = Calendar.current.startOfDay(for: Date())
        let start = formatter.string(from: startDate)
        let zone = TimeZone.current.identifier.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "UTC"
        let path = "/api/1/energy_sites/\(siteID)/calendar_history?kind=energy&period=day&start_date=\(start)&end_date=\(end)&time_zone=\(zone)"
        let json = try await getJSON(path: path)
        let body = json["response"] as? [String: Any] ?? [:]
        if let series = body["time_series"] as? [[String: Any]] {
            let wattHours = series.compactMap { doubleValue($0["solar_energy_exported"]) ?? doubleValue($0["solar_energy"]) }.reduce(0, +)
            if wattHours > 0 { return wattHours / 1000 }
        }
        if let total = doubleValue(body["solar_energy_exported"]) ?? doubleValue(body["total_solar"]) {
            return total / 1000
        }
        return nil
    }

    func wakeVehicle(vin: String) async throws {
        _ = try await sendJSON(path: "/api/1/vehicles/\(vin)/wake_up", method: "POST", body: [:])
    }

    func sendVehicleCommand(vin: String, command: TeslaVehicleCommand) async throws {
        if command == .wake {
            try await wakeVehicle(vin: vin)
            return
        }
        try await wakeIfNeeded(vin: vin)
        try await TeslaVehicleProtocol.shared.send(
            vin: vin,
            domain: command.domain,
            payload: command.payload,
            token: token,
            region: region
        )
    }

    func setChargeLimit(vin: String, percent: Int) async throws {
        try await wakeIfNeeded(vin: vin)
        try await TeslaVehicleProtocol.shared.send(
            vin: vin,
            domain: .infotainment,
            payload: TeslaCommandPayload.setChargeLimit(percent),
            token: token,
            region: region
        )
    }

    func setCabinTemperature(vin: String, fahrenheit: Int) async throws {
        try await wakeIfNeeded(vin: vin)
        let celsius = Float(fahrenheit - 32) * 5 / 9
        try await TeslaVehicleProtocol.shared.send(
            vin: vin,
            domain: .infotainment,
            payload: TeslaCommandPayload.setTemps(celsius: celsius),
            token: token,
            region: region
        )
    }

    func energySiteInfo(siteID: String) async throws -> [String: Any] {
        let json = try await getJSON(path: "/api/1/energy_sites/\(siteID)/site_info")
        return json["response"] as? [String: Any] ?? [:]
    }

    func setBackupReserve(siteID: String, percent: Int) async throws {
        _ = try await sendJSON(
            path: "/api/1/energy_sites/\(siteID)/backup",
            method: "POST",
            body: ["backup_reserve_percent": percent]
        )
    }

    func setOperationMode(siteID: String, mode: String) async throws {
        _ = try await sendJSON(
            path: "/api/1/energy_sites/\(siteID)/operation",
            method: "POST",
            body: ["default_real_mode": mode]
        )
    }

    func setStormMode(siteID: String, enabled: Bool) async throws {
        _ = try await sendJSON(
            path: "/api/1/energy_sites/\(siteID)/storm_mode",
            method: "POST",
            body: ["enabled": enabled]
        )
    }

    private func wakeIfNeeded(vin: String) async throws {
        let summary = try await getJSON(path: "/api/1/vehicles/\(vin)")
        let state = ((summary["response"] as? [String: Any])?["state"] as? String) ?? ""
        if state != "online" {
            try await wakeVehicle(vin: vin)
            for _ in 0..<10 {
                try await Task.sleep(nanoseconds: 1_500_000_000)
                let again = try await getJSON(path: "/api/1/vehicles/\(vin)")
                let next = ((again["response"] as? [String: Any])?["state"] as? String) ?? ""
                if next == "online" { return }
            }
        }
    }

    private func getJSON(path: String) async throws -> [String: Any] {
        try await sendJSON(path: path, method: "GET", body: nil)
    }

    private func sendJSON(path: String, method: String, body: [String: Any]?) async throws -> [String: Any] {
        guard let url = URL(string: path, relativeTo: region.baseURL) else {
            throw TeslaFleetError.badResponse
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw TeslaFleetError.badResponse }
        if !(200..<300).contains(http.statusCode) {
            let message = String(data: data, encoding: .utf8) ?? "Unknown error"
            throw TeslaFleetError.http(http.statusCode, message)
        }
        if data.isEmpty { return [:] }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw TeslaFleetError.decoding
        }
        return json
    }

    private func energySiteID(from item: [String: Any]) -> String? {
        if let id = item["energy_site_id"] { return stringID(id) }
        let type = (item["resource_type"] as? String) ?? (item["device_type"] as? String) ?? ""
        if type.contains("solar") || type.contains("energy") || type.contains("battery") || item["solar_type"] != nil {
            return stringID(item["id"])
        }
        return nil
    }

    private func stringID(_ value: Any?) -> String? {
        if let string = value as? String { return string }
        if let int = value as? Int { return String(int) }
        if let number = value as? NSNumber { return number.stringValue }
        return nil
    }

    private func intValue(_ value: Any?) -> Int? {
        if let int = value as? Int { return int }
        if let double = value as? Double { return Int(double.rounded()) }
        if let number = value as? NSNumber { return number.intValue }
        return nil
    }

    private func doubleValue(_ value: Any?) -> Double? {
        if let double = value as? Double { return double }
        if let int = value as? Int { return Double(int) }
        if let number = value as? NSNumber { return number.doubleValue }
        return nil
    }

    private func wattsToKW(_ value: Any?) -> Double? {
        guard let watts = doubleValue(value) else { return nil }
        return watts / 1000
    }

    private func fahrenheit(_ celsius: Any?) -> Int? {
        guard let value = doubleValue(celsius) else { return nil }
        return Int((value * 9 / 5 + 32).rounded())
    }

    private func modelName(from vin: String) -> String {
        guard vin.count >= 4 else { return "Tesla" }
        let code = vin[vin.index(vin.startIndex, offsetBy: 3)]
        switch code {
        case "S": return "Model S"
        case "3": return "Model 3"
        case "X": return "Model X"
        case "Y": return "Model Y"
        case "C": return "Cybertruck"
        default: return "Tesla"
        }
    }
}
