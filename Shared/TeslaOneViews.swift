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

    private var style: TeslaCardStyle {
        TeslaOneAppearanceStore.style(for: vehicle)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 4 : 6) {
            HStack(spacing: 8) {
                Image(systemName: "car.fill")
                    .font(compact ? .subheadline : .body)
                    .foregroundStyle(style.foreground)
                Text(vehicle.name)
                    .font(compact ? .subheadline.weight(.semibold) : .headline)
                    .foregroundStyle(style.foreground)
                    .lineLimit(1)
                Spacer()
                Text(vehicle.activity.label)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(activityColor)
            }
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(TeslaOneFormat.percent(vehicle.batteryPercent))
                    .font(compact ? .title3.weight(.bold) : .title2.weight(.bold))
                    .foregroundStyle(style.foreground)
                Text(TeslaOneFormat.miles(vehicle.rangeMiles))
                    .font(.subheadline)
                    .foregroundStyle(style.muted)
                Spacer()
                Image(systemName: vehicle.locked == false ? "lock.open.fill" : "lock.fill")
                    .font(.caption)
                    .foregroundStyle(style.muted)
                Text(TeslaOneFormat.lock(vehicle.locked))
                    .font(.caption)
                    .foregroundStyle(style.muted)
            }
            batteryBar
            HStack(spacing: 12) {
                Image(systemName: "mappin.and.ellipse")
                Text(TeslaOneFormat.location(vehicle))
                    .lineLimit(1)
                Spacer(minLength: 8)
                Image(systemName: "speedometer")
                Text(TeslaOneFormat.odometer(vehicle.odometerMiles))
            }
            .font(.caption)
            .foregroundStyle(style.muted)
            if !compact {
                HStack(spacing: 12) {
                    Text(vehicle.model)
                    if let climate = vehicle.climateOn {
                        Label(climate ? "Climate on" : "Climate off", systemImage: climate ? "fan.fill" : "fan")
                    }
                    Label(TeslaOneFormat.temperature(vehicle.insideTempF), systemImage: "thermometer.medium")
                    if vehicle.activity == .charging, let power = vehicle.chargingPowerKW {
                        Label(TeslaOneFormat.kilowatts(power), systemImage: "bolt.fill")
                    }
                }
                .font(.caption)
                .foregroundStyle(style.muted)
            }
        }
        .padding(compact ? 8 : 12)
        .background(style.background, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(style.isLight ? Color.black.opacity(0.08) : Color.white.opacity(0.08), lineWidth: 1)
        )
    }

    private var batteryBar: some View {
        GeometryReader { proxy in
            let fraction = CGFloat(vehicle.batteryPercent ?? 0) / 100
            ZStack(alignment: .leading) {
                Capsule().fill(style.track)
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
        case .asleep, .offline: return style.muted
        default: return style.foreground.opacity(0.86)
        }
    }
}

struct SolarRowView: View {
    var site: SolarSnapshot
    var compact: Bool

    private var style: TeslaCardStyle { .solar }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 4 : 6) {
            HStack(spacing: 8) {
                Image(systemName: "house.fill")
                    .font(compact ? .subheadline : .body)
                    .foregroundStyle(TeslaOneTheme.solar)
                Text(site.name)
                    .font(compact ? .subheadline.weight(.semibold) : .headline)
                    .foregroundStyle(style.foreground)
                Spacer()
                Image(systemName: "sun.max.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(TeslaOneTheme.solar)
                Text("Solar")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(TeslaOneTheme.solar)
            }
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(TeslaOneFormat.kilowatts(site.solarKW))
                    .font(compact ? .title3.weight(.bold) : .title2.weight(.bold))
                    .foregroundStyle(style.foreground)
                Text("now")
                    .font(.subheadline)
                    .foregroundStyle(style.muted)
                Spacer()
                Text(TeslaOneFormat.kilowattHours(site.producedTodayKWh))
                    .font(.subheadline)
                    .foregroundStyle(style.muted)
            }
            if !compact {
                HStack(spacing: 12) {
                    Label("Home \(TeslaOneFormat.kilowatts(site.homeKW))", systemImage: "house")
                    Label(gridLabel, systemImage: "bolt.horizontal.fill")
                    if let battery = site.batteryPercent {
                        Label("Battery \(battery)%", systemImage: "battery.100")
                    }
                }
                .font(.caption)
                .foregroundStyle(style.muted)
            }
        }
        .padding(compact ? 8 : 12)
        .background(style.background, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(TeslaOneTheme.solar.opacity(0.28), lineWidth: 1)
        )
    }

    private var gridLabel: String {
        guard let grid = site.gridKW else { return "Grid —" }
        if grid < 0 {
            return String(format: "Exporting %.1f kW", abs(grid))
        }
        return String(format: "Importing %.1f kW", grid)
    }
}
