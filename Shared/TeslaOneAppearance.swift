import SwiftUI
import WidgetKit

enum TeslaCardPaint: String, Codable, CaseIterable, Identifiable {
    case auto
    case gray
    case white
    case black
    case silver
    case red
    case blue

    var id: String { rawValue }

    var title: String {
        switch self {
        case .auto: return "Match paint"
        case .gray: return "Gray"
        case .white: return "White"
        case .black: return "Black"
        case .silver: return "Silver"
        case .red: return "Red"
        case .blue: return "Blue"
        }
    }
}

struct TeslaCardStyle {
    var background: Color
    var foreground: Color
    var muted: Color
    var track: Color
    var isLight: Bool

    static let fallback = TeslaCardStyle(
        background: TeslaOneTheme.card,
        foreground: .white,
        muted: TeslaOneTheme.muted,
        track: Color.white.opacity(0.12),
        isLight: false
    )

    static let solar = TeslaCardStyle(
        background: Color(red: 0.16, green: 0.14, blue: 0.08),
        foreground: .white,
        muted: Color.white.opacity(0.68),
        track: Color.white.opacity(0.12),
        isLight: false
    )
}

enum TeslaOneAppearanceStore {
    static func load() -> [String: TeslaCardPaint] {
        guard let data = TeslaOneStore.defaults.data(forKey: TeslaOneConfig.appearanceKey),
              let paints = try? JSONDecoder().decode([String: TeslaCardPaint].self, from: data) else {
            return [:]
        }
        return paints
    }

    static func paint(for vehicleID: String) -> TeslaCardPaint {
        load()[vehicleID] ?? .auto
    }

    static func setPaint(_ paint: TeslaCardPaint, for vehicleID: String) {
        var paints = load()
        if paint == .auto {
            paints.removeValue(forKey: vehicleID)
        } else {
            paints[vehicleID] = paint
        }
        if let data = try? JSONEncoder().encode(paints) {
            TeslaOneStore.defaults.set(data, forKey: TeslaOneConfig.appearanceKey)
        }
        WidgetCenter.shared.reloadAllTimelines()
    }

    static func style(for vehicle: VehicleSnapshot) -> TeslaCardStyle {
        let override = paint(for: vehicle.id)
        if override != .auto {
            return style(for: override)
        }
        if let mapped = mappedPaint(from: vehicle.exteriorColor) {
            return style(for: mapped)
        }
        return .fallback
    }

    static func style(for paint: TeslaCardPaint) -> TeslaCardStyle {
        switch paint {
        case .auto:
            return .fallback
        case .gray:
            return dark(Color(red: 0.28, green: 0.30, blue: 0.33))
        case .white:
            return light(Color(red: 0.93, green: 0.93, blue: 0.91))
        case .black:
            return dark(Color(red: 0.08, green: 0.08, blue: 0.09))
        case .silver:
            return light(Color(red: 0.72, green: 0.74, blue: 0.76))
        case .red:
            return dark(Color(red: 0.55, green: 0.10, blue: 0.12))
        case .blue:
            return dark(Color(red: 0.12, green: 0.24, blue: 0.48))
        }
    }

    static func mappedPaint(from exteriorColor: String?) -> TeslaCardPaint? {
        guard let exteriorColor else { return nil }
        let value = exteriorColor.lowercased().replacingOccurrences(of: " ", with: "")
        if value.contains("white") || value.contains("pearl") { return .white }
        if value.contains("black") || value.contains("obsidian") { return .black }
        if value.contains("silver") || value.contains("quicksilver") || value.contains("titanium") { return .silver }
        if value.contains("grey") || value.contains("gray") || value.contains("stealth") { return .gray }
        if value.contains("red") || value.contains("cherry") { return .red }
        if value.contains("blue") || value.contains("glacier") { return .blue }
        return nil
    }

    private static func dark(_ background: Color) -> TeslaCardStyle {
        TeslaCardStyle(
            background: background,
            foreground: .white,
            muted: Color.white.opacity(0.72),
            track: Color.white.opacity(0.18),
            isLight: false
        )
    }

    private static func light(_ background: Color) -> TeslaCardStyle {
        TeslaCardStyle(
            background: background,
            foreground: Color(red: 0.10, green: 0.11, blue: 0.12),
            muted: Color.black.opacity(0.55),
            track: Color.black.opacity(0.12),
            isLight: true
        )
    }
}
