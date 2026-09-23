import Foundation
import MinuteGlassCore
import WidgetKit

struct MinuteGlassWidgetProvider: TimelineProvider {
    private let timelineHorizonMinutes = 60

    func placeholder(in context: Context) -> MinuteGlassWidgetEntry {
        .placeholder
    }

    func getSnapshot(
        in context: Context,
        completion: @escaping (MinuteGlassWidgetEntry) -> Void
    ) {
        completion(context.isPreview ? .placeholder : entry(at: Date()))
    }

    func getTimeline(
        in context: Context,
        completion: @escaping (Timeline<MinuteGlassWidgetEntry>) -> Void
    ) {
        let now = Date()
        let calendar = Calendar.autoupdatingCurrent
        let minuteStart = calendar.dateInterval(of: .minute, for: now)?.start ?? now
        let nextMinute = calendar.date(byAdding: .minute, value: 1, to: minuteStart)
            ?? now.addingTimeInterval(60)

        var dates = [now]
        dates.reserveCapacity(timelineHorizonMinutes + 1)

        for offset in 0..<timelineHorizonMinutes {
            let date = calendar.date(byAdding: .minute, value: offset, to: nextMinute)
                ?? nextMinute.addingTimeInterval(TimeInterval(offset * 60))
            dates.append(date)
        }

        let state = sharedState()
        let entries = dates.map { date in
            entry(at: date, state: state, calendar: calendar)
        }

        completion(Timeline(entries: entries, policy: .atEnd))
    }

    private func entry(at date: Date) -> MinuteGlassWidgetEntry {
        entry(
            at: date,
            state: sharedState(),
            calendar: .autoupdatingCurrent
        )
    }

    private func entry(
        at date: Date,
        state: SharedWidgetState,
        calendar: Calendar
    ) -> MinuteGlassWidgetEntry {
        let snapshot = CountdownEngine.snapshot(
            at: date,
            configuration: state.configuration,
            session: state.session,
            anchors: state.anchors,
            calendar: calendar
        )

        return MinuteGlassWidgetEntry(
            date: date,
            snapshot: snapshot,
            configuration: state.configuration
        )
    }

    private func sharedState() -> SharedWidgetState {
        let defaults = SharedStore.defaults()
        let configuration = SharedStore.load(
            CountdownConfiguration.self,
            key: SharedStore.configurationKey,
            defaults: defaults
        ) ?? CountdownConfiguration()
        let session = SharedStore.load(
            FocusSession.self,
            key: SharedStore.focusSessionKey,
            defaults: defaults
        )
        let anchors = SharedStore.load(
            [TimeAnchor].self,
            key: SharedStore.anchorsKey,
            defaults: defaults
        ) ?? []

        return SharedWidgetState(
            configuration: configuration,
            session: session,
            anchors: anchors
        )
    }
}

private struct SharedWidgetState {
    let configuration: CountdownConfiguration
    let session: FocusSession?
    let anchors: [TimeAnchor]
}
