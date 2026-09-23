import SwiftUI
import WidgetKit

@main
struct MinuteGlassWidgets: WidgetBundle {
    var body: some Widget {
        MinuteGlassCountdownWidget()
    }
}

struct MinuteGlassCountdownWidget: Widget {
    static let kind = "com.bigsby.MinuteGlass.countdown"

    var body: some WidgetConfiguration {
        StaticConfiguration(
            kind: Self.kind,
            provider: MinuteGlassWidgetProvider()
        ) { entry in
            MinuteGlassWidgetView(entry: entry)
        }
        .configurationDisplayName("MinuteGlass")
        .description("See the minutes remaining in your day, focus session, or next anchor.")
        .supportedFamilies(Self.supportedFamilies)
        .contentMarginsDisabled()
    }

    private static var supportedFamilies: [WidgetFamily] {
#if os(macOS)
        [.systemSmall, .systemMedium]
#else
        [.systemSmall, .systemMedium, .accessoryRectangular]
#endif
    }
}
