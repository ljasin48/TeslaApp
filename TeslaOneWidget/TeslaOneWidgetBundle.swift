import SwiftUI
import WidgetKit

@main
struct TeslaOneWidgetBundle: WidgetBundle {
    var body: some Widget {
        TeslaOneHomeWidget()
    }
}

struct TeslaOneHomeWidget: Widget {
    let kind = "TeslaOneHomeWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: TeslaOneTimelineProvider()) { entry in
            TeslaOneWidgetEntryView(entry: entry)
                .containerBackground(for: .widget) {
                    TeslaOneTheme.widgetBackground
                }
        }
        .configurationDisplayName("TeslaOne")
        .description("Both cars and solar on one large widget.")
        .supportedFamilies(supportedFamilies)
    }

    private var supportedFamilies: [WidgetFamily] {
        if #available(iOS 27.0, *) {
            return [.systemLarge, .systemExtraLargePortrait]
        }
        return [.systemLarge]
    }
}

struct TeslaOneEntry: TimelineEntry {
    let date: Date
    let snapshot: TeslaOneSnapshot
}

struct TeslaOneTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> TeslaOneEntry {
        TeslaOneEntry(date: Date(), snapshot: SampleTeslaOne.snapshot())
    }

    func getSnapshot(in context: Context, completion: @escaping (TeslaOneEntry) -> Void) {
        if context.isPreview {
            completion(TeslaOneEntry(date: Date(), snapshot: SampleTeslaOne.snapshot()))
            return
        }
        completion(TeslaOneEntry(date: Date(), snapshot: TeslaOneStore.load() ?? SampleTeslaOne.snapshot()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TeslaOneEntry>) -> Void) {
        let snapshot = TeslaOneStore.load() ?? SampleTeslaOne.snapshot()
        let entry = TeslaOneEntry(date: Date(), snapshot: snapshot)
        let next = Calendar.current.date(byAdding: .minute, value: 20, to: Date()) ?? Date().addingTimeInterval(1200)
        completion(Timeline(entries: [entry], policy: .after(next)))
    }
}

struct TeslaOneWidgetEntryView: View {
    var entry: TeslaOneEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        TeslaOneDashboardView(snapshot: entry.snapshot, compact: isCompact, showsRefresh: true)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var isCompact: Bool {
        if #available(iOS 27.0, *) {
            return family != .systemExtraLargePortrait
        }
        return true
    }
}
