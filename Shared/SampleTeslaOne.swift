import Foundation

enum SampleTeslaOne {
    static func snapshot(now: Date = Date()) -> TeslaOneSnapshot {
        TeslaOneSnapshot(
            source: .sample,
            vehicles: [
                VehicleSnapshot(
                    id: "sample-driveway",
                    name: "Driveway",
                    model: "Model Y",
                    batteryPercent: 72,
                    rangeMiles: 214,
                    activity: .charging,
                    locked: true,
                    climateOn: false,
                    insideTempF: 68,
                    chargeLimitPercent: 80,
                    chargingPowerKW: 7.4,
                    minutesToFull: 38,
                    sentryOn: true,
                    odometerMiles: 18420,
                    latitude: 37.3318,
                    longitude: -122.0312,
                    locationName: "Cupertino, CA",
                    exteriorColor: "PearlWhite",
                    updatedAt: now
                ),
                VehicleSnapshot(
                    id: "sample-garage",
                    name: "Garage",
                    model: "Model 3",
                    batteryPercent: 48,
                    rangeMiles: 141,
                    activity: .parked,
                    locked: true,
                    climateOn: false,
                    insideTempF: 64,
                    chargeLimitPercent: 80,
                    chargingPowerKW: nil,
                    minutesToFull: nil,
                    sentryOn: false,
                    odometerMiles: 27655,
                    latitude: 37.3318,
                    longitude: -122.0312,
                    locationName: "Cupertino, CA",
                    exteriorColor: "DeepBlue",
                    updatedAt: now
                ),
            ],
            solar: [
                SolarSnapshot(
                    id: "sample-solar",
                    name: "Home solar",
                    solarKW: 4.8,
                    homeKW: 1.6,
                    gridKW: -3.2,
                    batteryPercent: nil,
                    producedTodayKWh: 18.2,
                    updatedAt: now
                ),
            ],
            updatedAt: now,
            statusMessage: "Sample data. Connect Tesla in Settings to show your cars and solar."
        )
    }
}
