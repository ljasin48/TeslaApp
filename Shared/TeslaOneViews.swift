import AppIntents
import SwiftUI
import WidgetKit

struct TeslaOneDashboardView: View {
    var snapshot: TeslaOneSnapshot
    var compact: Bool
    var showsRefresh: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 8 : 12) {
            header
            ForEach(TeslaOneLayoutStore.products(from: snapshot)) { product in
                switch product {
                case .vehicle(let vehicle):
                    VehicleRowView(vehicle: vehicle, compact: compact)
                case .solar(let site):
                    SolarRowView(site: site, compact: compact)
                }
            }
            if TeslaOneLayoutStore.products(from: snapshot).isEmpty {
                Text(snapshot.vehicles.isEmpty && snapshot.solar.isEmpty ? "No Tesla products to show." : "All products are hidden.")
                    .font(.subheadline)
                    .foregroundStyle(TeslaOneTheme.muted)
            }
            Spacer(minLength: 0)
            footer
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("TeslaOne")
                .font(compact ? .headline : .title3.weight(.semibold))
                .foregroundStyle(.white)
            Spacer()
            if snapshot.isSample {
                Text("Sample")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(TeslaOneTheme.solar)
            }
            if showsRefresh {
                Button(intent: RefreshTeslaOneIntent()) {
                    Image(systemName: "arrow.clockwise")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var footer: some View {
        Text(TeslaOneFormat.relativeTime(snapshot.updatedAt))
            .font(.caption2)
            .foregroundStyle(TeslaOneTheme.muted)
    }
}

struct VehicleRowView: View {
    var vehicle: VehicleSnapshot
    var compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 4 : 6) {
            HStack {
                Text(vehicle.name)
                    .font(compact ? .subheadline.weight(.semibold) : .headline)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Spacer()
                Text(vehicle.activity.label)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(activityColor)
            }
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(TeslaOneFormat.percent(vehicle.batteryPercent))
                    .font(compact ? .title3.weight(.bold) : .title2.weight(.bold))
                    .foregroundStyle(.white)
                Text(TeslaOneFormat.miles(vehicle.rangeMiles))
                    .font(.subheadline)
                    .foregroundStyle(TeslaOneTheme.muted)
                Spacer()
                Text(TeslaOneFormat.lock(vehicle.locked))
                    .font(.caption)
                    .foregroundStyle(TeslaOneTheme.muted)
            }
            batteryBar
            HStack(spacing: 12) {
                Text(TeslaOneFormat.location(vehicle))
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(TeslaOneFormat.odometer(vehicle.odometerMiles))
            }
            .font(.caption)
            .foregroundStyle(TeslaOneTheme.muted)
            if !compact {
                HStack(spacing: 12) {
                    Text(vehicle.model)
                    if let climate = vehicle.climateOn {
                        Text(climate ? "Climate on" : "Climate off")
                    }
                    Text(TeslaOneFormat.temperature(vehicle.insideTempF))
                    if vehicle.activity == .charging, let power = vehicle.chargingPowerKW {
                        Text(TeslaOneFormat.kilowatts(power))
                    }
                }
                .font(.caption)
                .foregroundStyle(TeslaOneTheme.muted)
            }
        }
        .padding(compact ? 8 : 12)
        .background(TeslaOneTheme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var batteryBar: some View {
        GeometryReader { proxy in
            let fraction = CGFloat(vehicle.batteryPercent ?? 0) / 100
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.12))
                Capsule()
                    .fill(TeslaOneTheme.batteryBar(vehicle.batteryPercent))
                    .frame(width: max(6, proxy.size.width * fraction))
            }
        }
        .frame(height: compact ? 5 : 7)
    }

    private var activityColor: Color {
        switch vehicle.activity {
        case .charging: return TeslaOneTheme.charge
        case .driving: return TeslaOneTheme.solar
        case .asleep, .offline: return TeslaOneTheme.muted
        default: return .white.opacity(0.8)
        }
    }
}

struct SolarRowView: View {
    var site: SolarSnapshot
    var compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 4 : 6) {
            HStack {
                Text(site.name)
                    .font(compact ? .subheadline.weight(.semibold) : .headline)
                    .foregroundStyle(.white)
                Spacer()
                Text("Solar")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(TeslaOneTheme.solar)
            }
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(TeslaOneFormat.kilowatts(site.solarKW))
                    .font(compact ? .title3.weight(.bold) : .title2.weight(.bold))
                    .foregroundStyle(.white)
                Text("now")
                    .font(.subheadline)
                    .foregroundStyle(TeslaOneTheme.muted)
                Spacer()
                Text(TeslaOneFormat.kilowattHours(site.producedTodayKWh))
                    .font(.subheadline)
                    .foregroundStyle(TeslaOneTheme.muted)
            }
            if !compact {
                HStack(spacing: 12) {
                    Text("Home \(TeslaOneFormat.kilowatts(site.homeKW))")
                    Text(gridLabel)
                    if let battery = site.batteryPercent {
                        Text("Battery \(battery)%")
                    }
                }
                .font(.caption)
                .foregroundStyle(TeslaOneTheme.muted)
            }
        }
        .padding(compact ? 8 : 12)
        .background(TeslaOneTheme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var gridLabel: String {
        guard let grid = site.gridKW else { return "Grid —" }
        if grid < 0 {
            return String(format: "Exporting %.1f kW", abs(grid))
        }
        return String(format: "Importing %.1f kW", grid)
    }
}
