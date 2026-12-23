import AppIntents
import WidgetKit

struct RefreshTeslaOneIntent: AppIntent {
    static var title: LocalizedStringResource = "Refresh TeslaOne"
    static var description = IntentDescription("Refresh vehicle and solar status.")

    func perform() async throws -> some IntentResult {
        // The widget only reloads the last snapshot the app saved. Live Tesla
        // refreshes stay in the app so a widget tap cannot wake a sleeping car.
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}
