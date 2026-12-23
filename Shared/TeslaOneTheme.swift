import SwiftUI

enum TeslaOneTheme {
    static let background = Color(red: 0.06, green: 0.07, blue: 0.08)
    static let card = Color(red: 0.12, green: 0.13, blue: 0.15)
    static let widgetBackground = Color(red: 0.07, green: 0.08, blue: 0.09)
    static let accent = Color(red: 0.89, green: 0.22, blue: 0.22)
    static let solar = Color(red: 0.98, green: 0.72, blue: 0.22)
    static let charge = Color(red: 0.32, green: 0.78, blue: 0.48)
    static let batteryLow = Color(red: 0.89, green: 0.22, blue: 0.22)
    static let batteryMid = Color(red: 0.98, green: 0.78, blue: 0.18)
    static let batteryHigh = Color(red: 0.32, green: 0.78, blue: 0.48)

    static func batteryBar(_ percent: Int?) -> Color {
        let value = percent ?? 0
        if value <= 10 { return batteryLow }
        if value <= 20 { return batteryMid }
        return batteryHigh
    }

    static let muted = Color.white.opacity(0.62)
    static let line = Color.white.opacity(0.08)
}
