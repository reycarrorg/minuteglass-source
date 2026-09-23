import Foundation
import MinuteGlassCore
import WidgetKit

struct MinuteGlassWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: CountdownSnapshot
    let configuration: CountdownConfiguration

    var minuteValue: String {
        let prefix = snapshot.minutesRemaining < 0 ? "+" : ""
        return "\(prefix)\(abs(snapshot.minutesRemaining))"
    }

    var minuteCaption: String {
        switch snapshot.minutesRemaining {
        case ..<0:
            return abs(snapshot.minutesRemaining) == 1 ? "minute over" : "minutes over"
        case 1:
            return "minute left"
        default:
            return "minutes left"
        }
    }

    var progressPercentage: Int {
        Int((snapshot.progress * 100).rounded())
    }

    var usableTimeCaption: String? {
        guard configuration.reservedMinutes > 0, snapshot.minutesRemaining >= 0 else {
            return nil
        }
        return "\(snapshot.usableMinutesRemaining) min usable"
    }
}

extension MinuteGlassWidgetEntry {
    static var placeholder: MinuteGlassWidgetEntry {
        let now = Date()
        let configuration = CountdownConfiguration()
        return MinuteGlassWidgetEntry(
            date: now,
            snapshot: CountdownEngine.snapshot(
                at: now,
                configuration: configuration,
                calendar: .autoupdatingCurrent
            ),
            configuration: configuration
        )
    }
}
